# Progress Photos — Design & Backend Proposal

**Status:** Proposal only — no application code modified and no database changes applied.  
**Proposed SQL:**
- Forward migration: [00021_progress_photos_monthly_rolling_pair.sql](00021_progress_photos_monthly_rolling_pair.sql)
- Safe rollback: [00021_rollback.sql](00021_rollback.sql)

---

## 1. Verification Against Real Migrations (`00001`–`00018`)

### Table `public.progress_photos` (`00001_initial_schema.sql:424-433`)
| Column | Type | Constraints |
|---|---|---|
| `id` | `UUID` | `PRIMARY KEY DEFAULT uuid_generate_v4()` |
| `trainee_id` | `UUID` | `NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE` |
| `photo_type` | `photo_type` (`'before' \| 'after'`) | `NOT NULL` |
| `storage_path` | `TEXT` | `NOT NULL` (no prefix or traversal check today) |
| `month` | `INTEGER` | `NOT NULL CHECK (month BETWEEN 1 AND 12)` |
| `year` | `INTEGER` | `NOT NULL` (no range check today) |
| `uploaded_at` | `TIMESTAMPTZ` | `NOT NULL DEFAULT now()` |

- **Current unique constraint:** `UNIQUE(trainee_id, photo_type, month, year)` (`progress_photos_trainee_id_photo_type_month_year_key`). This allows **2 photos in the same month** and does **not** enforce a 1-photo-per-month or max-2-photos-per-trainee cap.
- **Current indexes:** `idx_progress_photos_trainee_id(trainee_id)`, `idx_progress_photos_trainee_id_month_year(trainee_id, month, year)`.

### Current Table RLS (`00007_v4_8_security_hardening.sql:162-210` & `00008_v4_9_critical_corrections.sql:124-131`)
- **Restrictive guard (`00008`):** `progress_photos_active_user_guard` (`FOR ALL TO authenticated`) requires `public.is_active_user()`.
- **What the trainee can do today:** `SELECT`, `INSERT`, `UPDATE` (`USING` + `WITH CHECK`), and `DELETE` on any row where `trainee_id = auth.uid()` while `is_active_user() AND NOT is_owner(auth.uid())`.
- **What the assigned trainer can do today:** `SELECT` only (`is_active_user() AND NOT is_owner(auth.uid()) AND is_trainer_of(auth.uid(), trainee_id)`).
- **What the owner can do today:** Zero access (`NOT is_owner(auth.uid())` + default deny).
- **Gaps identified:**
  1. Trainee write policies check `NOT is_owner(auth.uid())` instead of `get_user_role(auth.uid()) = 'trainee'`, allowing a trainer to insert/update/delete rows under their own `auth.uid()`.
  2. No database-level validation that `storage_path` begins with `trainee_id::text || '/'` or rejects `..` traversal.
  3. **Critical retention conflict in `00002_automation_and_retention.sql:343-360`:** `public.cleanup_progress_photos()` (called every day by `public.run_daily_maintenance()` via the `scheduled-maintenance` Edge Function) currently executes:
     ```sql
     DELETE FROM public.progress_photos
     WHERE year < v_current_year
        OR (year = v_current_year AND month < v_current_month);
     ```
     Under the rolling 2-photo model ("Before" = previous month, "After" = current month), **this daily cron would wipe out every trainee's "Before" photo on the 1st of every month** and leave its Storage file orphaned.

### Current Storage Bucket & Policies (`00003_storage_policies.sql:18`, `00007:96-156`, `00008:189-205`)
- **Bucket `progress-photos`:** `public = false`, `avif_autodetection = false`, `file_size_limit = 10485760` (10 MB), `allowed_mime_types = ['image/jpeg', 'image/png', 'image/webp']`.
- **Trainee storage permissions:** `SELECT`, `INSERT`, `UPDATE` (`USING` + `WITH CHECK`), and `DELETE` on `storage.objects` where `bucket_id = 'progress-photos' AND is_active_user() AND NOT is_owner(auth.uid()) AND (storage.foldername(name))[1] = auth.uid()::text`.
- **Assigned trainer storage permissions:** `SELECT` only when `(storage.foldername(name))[1]` is a valid UUID and `public.is_trainer_of(auth.uid(), ((storage.foldername(name))[1])::UUID)` is true.
- **Owner storage permissions:** Zero access (`NOT is_owner(auth.uid())`).

---

## 2. Data Model — Date-Ordered Rolling Pair (No Row Rewrites on Rotation)

**Decision:** Order each trainee's stored rows chronologically by `(year ASC, month ASC, uploaded_at ASC)`.
- When **0 photos** exist: empty state.
- When **1 photo** exists: shown as the trainee's baseline / **Before** photo (labeled with its `month/year`, e.g. *Nov 2026*), with an empty **After** slot for the next month.
- When **2 photos** exist: `rows[0]` (oldest) = **Before**, `rows[1]` (newest) = **After**, each displaying its actual `month/year`.

### Why date ordering instead of mutating `photo_type`
1. **Zero row updates on month rollover:** When Month 1 and Month 2 exist and Month 3 is uploaded, the DB only `INSERT`s Month 3 and `DELETE`s Month 1. Month 2 is untouched and naturally becomes the oldest (**Before**) while Month 3 is the newest (**After**).
2. **Simpler uniqueness constraint:** Replacing `UNIQUE(trainee_id, photo_type, month, year)` with `UNIQUE(trainee_id, year, month)` directly enforces the product rule ("one photo per month; retaking in the same month replaces that month's photo").
3. **Safe rollback & transitional compatibility:** We **keep** the existing `photo_type` column (`DEFAULT 'after'::public.photo_type`) rather than dropping it, so rolling back `00021` requires zero destructive DDL and preserves every existing row.

---

## 3. Crash-Safe Order of Operations, Retries & Orphan Cleanup

To guarantee **no existing photo is ever lost on failure** (network drop, app crash, RLS error, or double-tap):

```mermaid
sequenceDiagram
  participant Client as Mobile Client
  participant Storage as Supabase Storage (progress-photos)
  participant DB as Postgres RPC (upsert_monthly_progress_photo)
  participant Cron as scheduled-maintenance

  Client->>Client: 1. Validate MIME, compress (<=1440px, JPEG q80), strip EXIF
  Client->>Storage: 2. upload(traineeId/YYYY/MM/uuid.jpg, upsert: false)
  alt Upload fails
    Storage-->>Client: Error (DB & old photos completely untouched; safe to retry)
  end
  Client->>DB: 3. RPC upsert_monthly_progress_photo(newPath, year, month)
  Note over DB: pg_advisory_xact_lock per trainee<br/>Same month: UPDATE path<br/>New month: INSERT + DELETE rn > 2<br/>INSERT obsolete paths into deletion ledger
  alt RPC fails
    DB-->>Client: Rollback (old photos intact in DB & Storage)
    Client->>Storage: Best-effort remove([newPath])
  else RPC succeeds
    DB-->>Client: { savedRow, obsolete_storage_paths }
    Client->>Storage: 4. remove(obsolete_storage_paths) [idempotent]
    alt Storage remove succeeds
      Client->>DB: 5. RPC acknowledge_progress_photo_cleanup(obsolete_storage_paths)
    else Client crashes / offline before step 4-5
      Cron->>Storage: Daily sweep deletes queued paths > 5 min old & clears ledger
    end
  end
```

### Failure & Retry Matrix
| Failure Point | User-Visible Photo State | Cleanup / Recovery |
|---|---|---|
| **Step 2 (Storage upload fails)** | Existing Before/After photos 100% intact | Nothing written; user simply taps Retry. |
| **Step 3 (DB RPC fails)** | Transaction rolls back; existing photos 100% intact | Client runs best-effort `storage.remove([newPath])`. If that also fails (app killed), an orphan storage sweep in `scheduled-maintenance` removes any `progress-photos` object older than 24h not referenced by `public.progress_photos`. |
| **Step 4 (Old file deletion fails)** | New photo is already active & visible; no photo lost | Old path was durably recorded in `public.progress_photo_storage_deletions` inside Step 3's transaction. `scheduled-maintenance` deletes queued objects older than 5 minutes and removes them from the ledger. |
| **Concurrent double-upload** | Serialized per trainee via `pg_advisory_xact_lock` | Second upload becomes a clean same-month replacement; the first upload's file is returned in `obsolete_storage_paths` and deleted. |

### Client Path Validation Fix (Existing Bug)
In `lib/features/progress_photos/data/services/progress_photo_service.dart`, `getPhotoSignedUrl` currently checks only `cleanPath.startsWith('$traineeId/')`:
- It **blocks trainers** from generating signed URLs for assigned trainees' photos (since the trainer's `auth.uid()` != `traineeId`).
- It does **not** reject path traversal (`..`, `//`) or validate the `<uuid>/<YYYY>/<MM>/<uuid>.<ext>` format.
- **Planned client fix (after approval):** Validate strict regex `^[0-9a-f-]{36}/[0-9]{4}/(0[1-9]|1[0-2])/[0-9a-zA-Z_-]+\.(jpg|jpeg|png|webp)$` with no `..`/`//`, allow trainee paths matching own `auth.uid()`, and allow trainer read-only signed URLs when fetching for an assigned trainee (with Supabase Storage RLS remaining the authoritative gate).

---

## 4. Client-Side Compression & Storage Budget

| Setting | Proposed Value | Rationale |
|---|---|---|
| **Max dimensions** | **1440 × 1440 px** (preserve aspect ratio) | Crisp full-screen zoom on modern phones/tablets without storing 12–48 MP camera originals (4–12 MB each). |
| **Output format & quality** | **JPEG, quality 80** (fallback re-encode at quality 70 if > 1 MB) | Universal decode/encode across Android, iOS, and Web; strips EXIF (GPS coordinates, device serial/model) on re-encode. |
| **Hard client upload limit** | **1 MB** compressed | Keeps uploads fast on cellular networks. Server bucket `file_size_limit` can stay at 10 MB during transition and later tighten to 2 MB. |
| **Expected size per photo** | **150–350 KB** (~250 KB average) | Typical 1080×1440 portrait JPEG at q80. |
| **Storage per trainee (max 2 photos)** | **~500 KB avg** (**2 MB worst-case**) | 1,000 active trainees ≈ **0.5 GB** total bucket storage (2 GB worst-case). |

**Implementation choice for your approval:**
- **Option A (Zero new dependencies):** Use `image_picker: ^1.2.1` (already installed) with `maxWidth: 1440, maxHeight: 1440, imageQuality: 80` — works out of the box on Android/iOS, but does not allow re-encoding a second pass if a photo still exceeds 1 MB or compressing on Web.
- **Option B (Recommended for deterministic size + guaranteed EXIF stripping):** Add `flutter_image_compress: ^2.5.1` (widely used, actively maintained) to guarantee max 1440px, JPEG q80/q70 second-pass fallback, and complete EXIF metadata stripping on Android/iOS (with `image_picker` resize fallback on Web).

---

## 5. Signed URL Lifetime & Client Privacy Rules

- **Signed URL TTL:** Reduce from `3600s` (1 hour) to **`300s` (5 minutes)** in both Mobile and Web (`maxSignedUrlExpirySeconds = 300`).
- **No unencrypted disk cache:** Render progress photos via memory-only `Image.network` (never `CachedNetworkImage` disk cache) and evict Flutter's `PaintingBinding.instance.imageCache` on sign-out so sensitive body photos are never persisted in app cache directories.
- **Transparent re-signing:** If a trainee or trainer backgrounds the app for > 5 minutes and a signed URL expires, re-request a fresh 300s signed URL on pull-to-refresh or image load 400/403 error.
- **Owner isolation:** Owners never see a Progress Photos entry in UI and remain blocked at both table RLS and `storage.objects` RLS.

---

## 6. Impact on `GymGenie-Web`

`GymGenie-Web` currently assumes both photos live in the **current calendar month** and splits them by `photo_type`:
- `GymGenie-Web/src/services/progressPhotoService.ts:5-26` filters `.eq('month', currentMonth).eq('year', currentYear)` and assigns `result.before` / `result.after` by `p.photo_type`.
- `GymGenie-Web/src/pages/trainer/ProgressPhotosPage.tsx:125-175` displays `"Current month only"`, `"Before (Start of month)"`, `"After (End of month)"`, and requests 3600s signed URLs.

### What breaks on Web if `00021` + Mobile ship without updating Web
1. **Before photo disappears on Web:** Because "Before" is from a previous month (e.g. Nov 2026) and Web filters to `month = currentMonth AND year = currentYear`, Web will never return the "Before" row.
2. **Blank screen at the start of every month:** On the 1st of a new month before the trainee uploads a new photo, Web will display **0 photos** even though 2 valid photos exist in DB.
3. **`photo_type` mismatch:** Because date-ordered rows default `photo_type` to `'after'`, Web's `p.photo_type === 'before'` branch will stay empty.

### Required Coordinated Web Update (small, 2 files)
1. **`GymGenie-Web/src/services/progressPhotoService.ts`:**
   - Replace the current-month filter with:
     ```ts
     const { data, error } = await supabase
       .from('progress_photos')
       .select('*')
       .eq('trainee_id', traineeId)
       .order('year', { ascending: true })
       .order('month', { ascending: true })
       .order('uploaded_at', { ascending: true })
       .limit(2)
     ```
   - Map `data.length === 2` → `{ before: data[0], after: data[1] }`, `data.length === 1` → `{ before: data[0] }`, `0` → `{}`.
   - Lower `createSignedUrl(storagePath, 300)` (5 minutes).
2. **`GymGenie-Web/src/pages/trainer/ProgressPhotosPage.tsx`:**
   - Replace `"Current month only"` / `"Start of month"` / `"End of month"` labels with each photo's actual formatted `month` & `year` (e.g., *Before · Nov 2026*, *After · Dec 2026*).

---

## 7. Fix for `admin-delete-user` (Nested Folder Storage Cleanup)

### Root Cause (`GymGenie-Supabase/supabase/functions/admin-delete-user/index.ts:181-193`)
```ts
const { data: photoFiles } = await adminSupabase.storage
  .from('progress-photos')
  .list(targetUserId, { limit: 100 })
if (photoFiles && photoFiles.length > 0) {
  const filePaths = photoFiles.map((f) => `${targetUserId}/${f.name}`)
  await adminSupabase.storage.from('progress-photos').remove(filePaths)
}
```
Supabase Storage's `.list(prefix)` is **non-recursive**. Because progress photos live in nested folders `<targetUserId>/<YYYY>/<MM>/<uuid>.<ext>`, `.list(targetUserId)` returns only virtual folder placeholders (`{ name: '2026', id: null }`). Calling `.remove(['<uid>/2026'])` is a no-op, leaving **all nested progress photos permanently orphaned** after account deletion.

### Proposed Fix (to apply to `admin-delete-user/index.ts` upon approval)
1. Add a paginated recursive helper `listAllBucketObjectPaths(adminSupabase, bucket, prefix)`:
   - Calls `.list(prefix, { limit: 100, offset })` in a loop until fewer than 100 items are returned.
   - For every entry with `item.id === null` (virtual subfolder), recurses into `prefix ? `${prefix}/${item.name}` : item.name` (capped at a safe max depth of 6).
   - For every entry with `item.id !== null` (actual object), appends the full object path.
2. **Defense-in-depth:** Before deleting DB rows, also query `public.progress_photos` and `public.progress_photo_storage_deletions` for `trainee_id = targetUserId`, merge those `storage_path`s with the recursive bucket listing into a deduplicated `Set<string>`, and call `.storage.from('progress-photos').remove(chunk)` in batches of 100.
3. Also delete any pending rows in `public.progress_photo_storage_deletions` (already covered by `ON DELETE CASCADE`, plus explicit cleanup for consistency) and run the same recursive helper for `avatars` under `targetUserId` if nested avatar folders exist.

---

## 8. Staging Test & Rollback Steps

1. **Pre-check on staging:** Confirm whether any existing `progress_photos` rows exist and snapshot their count.
2. **Apply `00021_progress_photos_monthly_rolling_pair.sql`** on staging only.
3. **Verify:**
   - Trainee uploads Month 1 → 1 row exists, signed URL expires in 300s, assigned trainer can SELECT row & sign URL, owner gets 0 rows and Storage 403.
   - Trainee retakes Month 1 → still 1 row, `storage_path` updated, old Storage object deleted (and ledger empty after acknowledge).
   - Trainee uploads Month 2 → 2 rows exist (Month 1 = Before, Month 2 = After).
   - Trainee uploads Month 3 → 2 rows exist (Month 2 = Before, Month 3 = After); Month 1 row and Storage object are deleted.
   - Run `SELECT public.run_daily_maintenance();` → verify **0** of the trainee's 2 photos are deleted.
   - Delete a test trainee via updated `admin-delete-user` → verify `progress-photos/<uid>/...` has 0 remaining objects at all nesting depths.
4. **Rollback:** Run `00021_rollback.sql` on staging and verify existing `progress_photos` rows remain intact.
