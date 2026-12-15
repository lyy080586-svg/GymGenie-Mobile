# Proposal: `scheduled-maintenance` Progress Photo Storage Cleanup & Orphan Sweep

**Status:** PROPOSAL ONLY — DO NOT DEPLOY OR APPLY BEFORE STAGING VERIFICATION.  
**Target function:** `GymGenie-Supabase/supabase/functions/scheduled-maintenance/index.ts`  
**Prerequisite migration:** `00025_progress_photos_storage_hardening.sql` (adds `public.list_orphaned_progress_photo_objects`).

---

## 1. Why Both Passes Are Needed

1. **Pass A — Drain `public.progress_photo_storage_deletions` (queued deletions):**
   - Populated by `upsert_monthly_progress_photo()` (retakes & >2-month rotations), `cleanup_progress_photos()` (daily DB cap enforcement), and `00024`'s `trg_progress_photos_queue_storage_delete` (direct trainee `DELETE` or cascading user delete).
   - If the client crashes or loses network before removing the obsolete Storage object (or after `admin-delete-user` / daily DB cleanup), the path stays in `progress_photo_storage_deletions`.
   - Pass A removes those paths from bucket `progress-photos` via the official Supabase Storage API (`supabase.storage.from('progress-photos').remove(...)`) and deletes the acknowledged ledger rows.
2. **Pass B — Sweep unreferenced orphans older than 24 hours:**
   - Covers the failure case where a client uploads a file to Storage (`storage.from('progress-photos').upload(...)`), then crashes, loses network, or aborts **before** calling `upsert_monthly_progress_photo()`, OR where a malicious client uploads files directly to Storage without ever calling the RPC.
   - Because no `public.progress_photos` row was ever created for those files, they are NOT in `progress_photo_storage_deletions`.
   - Pass B calls `public.list_orphaned_progress_photo_objects(p_older_than => '24 hours', p_limit => 100)` (`service_role` only) to find objects in `storage.objects` (`bucket_id = 'progress-photos'`) with `created_at < now() - interval '24 hours'` and no matching `public.progress_photos.storage_path`, then removes them via the official Storage API.
   - **Why SQL lists and Storage API deletes:** Never run raw `DELETE FROM storage.objects` in SQL — that leaves the underlying S3/R2 blobs leaked. Using `list_orphaned_progress_photo_objects` avoids `O(trainees × months)` recursive `storage.list()` HTTP calls while still letting Supabase Storage delete both metadata and blobs cleanly.
   - **Why 24 hours:** Protects legitimate in-flight uploads across slow connections and retry windows so a freshly uploaded file is never deleted while the client is about to call `upsert_monthly_progress_photo()`.

---

## 2. Proposed Changes to `scheduled-maintenance/index.ts`

Keep `handler.ts` unchanged (constant-time `CRON_SECRET` Bearer auth, `POST` only, `Cache-Control: no-store`). Extract a testable helper module `progressPhotoStorageCleanup.ts` called immediately after `supabase.rpc('run_daily_maintenance')` in `index.ts`.

### 2.1 Proposed `progressPhotoStorageCleanup.ts`

```ts
import type { SupabaseClient } from 'https://esm.sh/@supabase/supabase-js@2'

const BUCKET_ID = 'progress-photos'
const BATCH_SIZE = 100
const MAX_BATCHES_PER_PASS = 10 // Bound each run to <= 1,000 objects per pass
const ORPHAN_AGE_INTERVAL = '24 hours'

export interface ProgressPhotoStorageCleanupSummary {
  ledgerRowsDrained: number
  orphanObjectsRemoved: number
  errors: string[]
}

export async function runProgressPhotoStorageCleanup(
  supabase: SupabaseClient
): Promise<ProgressPhotoStorageCleanupSummary> {
  const summary: ProgressPhotoStorageCleanupSummary = {
    ledgerRowsDrained: 0,
    orphanObjectsRemoved: 0,
    errors: [],
  }

  // Pass A: Drain `public.progress_photo_storage_deletions` in FIFO batches
  for (let batch = 0; batch < MAX_BATCHES_PER_PASS; batch += 1) {
    const { data: rows, error: selectError } = await supabase
      .from('progress_photo_storage_deletions')
      .select('storage_path')
      .order('queued_at', { ascending: true })
      .limit(BATCH_SIZE)

    if (selectError) {
      summary.errors.push(`ledger_select_failed:${selectError.code ?? 'unknown'}`)
      break
    }

    const paths = (rows ?? [])
      .map((r: { storage_path: string }) => r.storage_path)
      .filter((p) => typeof p === 'string' && p.length > 0 && !p.includes('..'))

    if (paths.length === 0) break

    // Supabase Storage `.remove()` succeeds idempotently even if an object
    // was already removed by the client or `admin-delete-user`.
    const { error: removeError } = await supabase.storage
      .from(BUCKET_ID)
      .remove(paths)

    if (removeError) {
      summary.errors.push(`ledger_storage_remove_failed:${removeError.message}`)
      // Leave ledger rows intact so the next scheduled run retries them.
      break
    }

    const { error: deleteLedgerError } = await supabase
      .from('progress_photo_storage_deletions')
      .delete()
      .in('storage_path', paths)

    if (deleteLedgerError) {
      summary.errors.push(`ledger_ack_failed:${deleteLedgerError.code ?? 'unknown'}`)
      break
    }

    summary.ledgerRowsDrained += paths.length
    if (paths.length < BATCH_SIZE) break
  }

  // Pass B: Sweep unreferenced objects in `progress-photos` older than 24h
  for (let batch = 0; batch < MAX_BATCHES_PER_PASS; batch += 1) {
    const { data: orphans, error: listError } = await supabase.rpc(
      'list_orphaned_progress_photo_objects',
      {
        p_older_than: ORPHAN_AGE_INTERVAL,
        p_limit: BATCH_SIZE,
      }
    )

    if (listError) {
      summary.errors.push(`orphan_list_failed:${listError.code ?? 'unknown'}`)
      break
    }

    const orphanPaths = ((orphans ?? []) as Array<{ storage_path: string }>)
      .map((row) => row.storage_path)
      .filter((p) => typeof p === 'string' && p.length > 0 && !p.includes('..'))

    if (orphanPaths.length === 0) break

    const { error: removeError } = await supabase.storage
      .from(BUCKET_ID)
      .remove(orphanPaths)

    if (removeError) {
      summary.errors.push(`orphan_storage_remove_failed:${removeError.message}`)
      break
    }

    // Best-effort cleanup of any matching ledger rows if they overlapped.
    await supabase
      .from('progress_photo_storage_deletions')
      .delete()
      .in('storage_path', orphanPaths)

    summary.orphanObjectsRemoved += orphanPaths.length
    if (orphanPaths.length < BATCH_SIZE) break
  }

  return summary
}
```

### 2.2 Proposed `index.ts` Integration

```ts
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2'
import { createScheduledMaintenanceHandler } from './handler.ts'
import { runProgressPhotoStorageCleanup } from './progressPhotoStorageCleanup.ts'

Deno.serve(
  createScheduledMaintenanceHandler({
    getCronSecret: () => Deno.env.get('CRON_SECRET'),
    runMaintenance: async () => {
      const supabaseUrl = Deno.env.get('SUPABASE_URL')
      const serviceRoleKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')

      if (!supabaseUrl || !serviceRoleKey) {
        throw new Error('Missing backend configuration')
      }

      const supabase = createClient(supabaseUrl, serviceRoleKey)
      const { data, error } = await supabase.rpc('run_daily_maintenance')
      if (error) throw error

      const progressPhotoStorage = await runProgressPhotoStorageCleanup(supabase)
      return {
        ...(typeof data === 'object' && data !== null ? data : { maintenance: data }),
        progress_photo_storage_cleanup: progressPhotoStorage,
      }
    },
  })
)
```

---

## 3. Safety & Edge-Case Analysis

- **Failure isolation:** `run_daily_maintenance()` runs first and commits DB summaries/pruning independently. If Storage experiences a transient outage, `progress_photo_storage_cleanup.errors` records the failure and leaves `progress_photo_storage_deletions` untouched for the next daily run (zero silent loss, zero DB rollback).
- **No PII in logs/responses:** Errors report only error codes/generic messages and integer counts — never trainee IDs or filenames.
- **No active-photo deletion race:** `list_orphaned_progress_photo_objects` requires BOTH `p.id IS NULL` (no matching `progress_photos` row) AND `o.created_at < now() - interval '24 hours'`. Even if a trainee uploads a photo right as the cron runs, its `created_at` is seconds old and is skipped.
- **Bounded execution time:** Both passes cap at `10 × 100 = 1,000` objects per invocation so the Edge Function stays well within Deno wall-clock limits even during a backlog spike.

---

## 4. Staging Test Plan (Before Any Deployment)

1. Apply `00025_progress_photos_storage_hardening.sql` on staging.
2. Seed 3 Storage objects in `progress-photos`:
   - Object A: referenced by an active `public.progress_photos` row (backdated `created_at = now() - 48h`).
   - Object B: unreferenced in `progress_photos`, queued in `progress_photo_storage_deletions` (`created_at = now() - 5m`).
   - Object C: unreferenced in `progress_photos`, NOT in ledger, backdated `created_at = now() - 25h`.
   - Object D: unreferenced in `progress_photos`, NOT in ledger, `created_at = now() - 1h`.
3. Invoke staging `scheduled-maintenance` with `Authorization: Bearer <CRON_SECRET>`.
4. Verify:
   - Object A remains intact in Storage and `progress_photos`.
   - Object B is removed from Storage AND deleted from `progress_photo_storage_deletions` (`ledgerRowsDrained = 1`).
   - Object C is removed from Storage (`orphanObjectsRemoved = 1`).
   - Object D remains intact in Storage (younger than 24h).
5. Verify `authenticated` / `anon` calling `list_orphaned_progress_photo_objects()` gets `42501`.
