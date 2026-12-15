# GymGenie Production Database State, Verification Pack & Live Audit

**Last updated:** 2026-12-16  
**Status:** Production has **no `supabase_migrations.schema_migrations` table** and **no staging project yet**. All applied migration files (`00021`, `00022` v2 as of commit `b59348c`, and `00024` as of commit `b0ebb8e`) are **frozen** and must never be edited retroactively. Every subsequent database change MUST be a new numbered forward migration (`00025+`) with its own rollback, tested first on a staging database created from a Production schema dump.

---

## 1. Current Production Migration State

### Applied on Production (FROZEN — Do Not Edit)
- **`00001`–`00018`** (base schema and security migrations; note `00018` was applied in an earlier variant without blocking enforcement, `is_blocked_between` auth guard, `message_user_deletions` realtime, or `conversations` full replica identity).
- **`00021_progress_photos_monthly_rolling_pair.sql`** — applied directly via SQL editor (frozen). Confirmed present on Production: `upsert_monthly_progress_photo`, `progress_photo_storage_deletions`; `progress_photos` currently has 0 rows.
- **`00022_workout_tracking_security_and_rpcs.sql` (v2, commit `b59348c`)** — applied directly via SQL editor (frozen). Confirmed present on Production: `gym_timezone`, `start_workout_session`, `log_workout_set`, `finish_workout_session`, `workout_mutation_requests`.
- **`00024_progress_photos_dml_lockdown.sql` (commit `b0ebb8e`)** — applied directly via SQL editor (frozen). Revokes direct trainee `INSERT`/`UPDATE` on `public.progress_photos`, installs `trg_progress_photos_queue_storage_delete`, grants `ALL` on `progress_photo_storage_deletions` to `service_role`, and adds the JWT role guard to `cleanup_progress_photos()`.

### NOT Applied on Production (Pending Staging)
- **`00019_chat_moderation_and_realtime_hardening.sql`** — **NOT applied** (blocking is not enforced in `can_communicate`, `is_blocked_between` lacks auth guard, realtime/replica identity fixes not applied).
- **`00020_chat_conversation_summaries_rpc.sql`** — **NOT applied** (`get_my_conversation_summaries` does not exist; Mobile uses Phase 1 fallback).
- **`00023_owner_monthly_workout_summaries_select.sql`** — **NOT applied**; grants active Owners read-only `SELECT` on `public.monthly_workout_summaries`.
- **`00025_progress_photos_storage_hardening.sql`** — **Proposed only (NOT applied)**; fixes `00024`'s `ON DELETE CASCADE` FK conflict on `progress_photo_storage_deletions`, restores `NOT is_owner` + `role = 'trainer'` on `progress_photos_trainer_select`, hardens `storage.objects` policies for `progress-photos` (strict `<uid>/<yyyy>/<mm>/<uuid>.<ext>` regex, allowed extensions, `is_active_user()` on trainee `SELECT`, soft per-folder object cap), and adds `list_orphaned_progress_photo_objects()` for `scheduled-maintenance`.

---

## 2. Manual Applied-Migrations Log

Because `supabase_migrations.schema_migrations` does not exist on Production, record every manual SQL execution here immediately after applying and verifying:

| Migration # | Filename | Git Commit SHA | Target Env | Applied Date (UTC) | Operator | Verification Status | Notes |
| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |
| `00001`–`00017` | `GymGenie-Supabase/supabase/migrations/00001..00017` | *(upstream)* | Production | Pre-2026-12 | DB Owner | Partial | Base schema + security hardening |
| `00018` | `00018_chat_management_deletion_and_blocking.sql` *(earlier variant)* | *(upstream)* | Production | Pre-2026-12 | DB Owner | Verified partial | Tables/columns exist; `00019` hardening pending |
| `00019` | `00019_chat_moderation_and_realtime_hardening.sql` | `redesign/mobile-v2` | — | *Not applied* | — | Pending staging | Requires staging clone verification |
| `00020` | `00020_chat_conversation_summaries_rpc.sql` | `redesign/mobile-v2` | — | *Not applied* | — | Pending staging | Requires staging clone verification |
| `00021` | `00021_progress_photos_monthly_rolling_pair.sql` | `f45218e` | Production | 2026-12-16 | DB Owner | Spot-checked (`progress_photos` = 0 rows) | **FROZEN** — run §3.1 full read-only checks |
| `00022` (v2) | `00022_workout_tracking_security_and_rpcs.sql` | `b59348c` | Production | 2026-12-16 | DB Owner | Spot-checked (functions + table exist) | **FROZEN** — run §3.2 full read-only checks |
| `00023` | `00023_owner_monthly_workout_summaries_select.sql` | `b0ebb8e` | — | *Not applied* | — | Pending staging | Owner read-only `SELECT` on `monthly_workout_summaries` |
| `00024` | `00024_progress_photos_dml_lockdown.sql` | `b0ebb8e` | Production | 2026-12-16 | DB Owner | Pending §3.3 verification | **FROZEN** — run §3.3 full read-only checks; see R9/R10 |
| `00025` | `00025_progress_photos_storage_hardening.sql` | *(this PR)* | — | *Not applied* | — | Pending staging | Storage path regex, active SELECT, cascade fix, orphan helper |

---

## 3. Read-Only Verification Queries (`SELECT` Only — Safe for Production SQL Editor)

### 3.1 Verify Applied Migration `00021` (`progress_photos` & Storage Cleanup Ledger)

```sql
-- 3.1a Tables & Columns
SELECT table_name, ordinal_position, column_name, data_type, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN ('progress_photos', 'progress_photo_storage_deletions')
ORDER BY table_name, ordinal_position;

-- 3.1b Constraints & Indexes
SELECT tbl.relname AS table_name, con.conname, con.contype,
       pg_get_constraintdef(con.oid, true) AS definition
FROM pg_constraint con
JOIN pg_class tbl ON tbl.oid = con.conrelid
JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
WHERE ns.nspname = 'public'
  AND tbl.relname IN ('progress_photos', 'progress_photo_storage_deletions')
ORDER BY tbl.relname, con.contype, con.conname;

SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN ('progress_photos', 'progress_photo_storage_deletions')
ORDER BY tablename, indexname;

-- 3.1c RLS Enabled & Policies (public + storage.objects)
SELECT n.nspname, c.relname, c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS rls_forced
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('progress_photos', 'progress_photo_storage_deletions')
ORDER BY c.relname;

SELECT schemaname, tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE (schemaname = 'public' AND tablename IN ('progress_photos', 'progress_photo_storage_deletions'))
   OR (schemaname = 'storage' AND tablename = 'objects' AND policyname ILIKE '%progress photo%')
ORDER BY schemaname, tablename, policyname;

-- 3.1d Table Grants
WITH t(tbl) AS (VALUES ('progress_photos'), ('progress_photo_storage_deletions')),
     r(role_name) AS (VALUES ('anon'), ('authenticated'), ('service_role'))
SELECT t.tbl, r.role_name,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'SELECT') AS sel,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'INSERT') AS ins,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'UPDATE') AS upd,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'DELETE') AS del
FROM t CROSS JOIN r
ORDER BY t.tbl, r.role_name;

-- 3.1e Functions & Execute ACLs
SELECT p.proname,
       pg_get_function_identity_arguments(p.oid) AS args,
       pg_get_userbyid(p.proowner) AS owner_role,
       p.prosecdef AS security_definer,
       p.proconfig AS config,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_exec,
       has_function_privilege('service_role', p.oid, 'EXECUTE') AS svc_exec
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'upsert_monthly_progress_photo',
    'acknowledge_progress_photo_cleanup',
    'cleanup_progress_photos'
  )
ORDER BY p.proname;
```

### 3.2 Verify Applied Migration `00022` v2 (Workout Tracking, RPCs & Maintenance Hardening)

```sql
-- 3.2a Enum & Columns
SELECT t.typname AS enum_name, e.enumsortorder, e.enumlabel
FROM pg_type t
JOIN pg_namespace n ON n.oid = t.typnamespace
JOIN pg_enum e ON e.enumtypid = t.oid
WHERE n.nspname = 'public'
  AND t.typname IN ('workout_session_status', 'exercise_status')
ORDER BY t.typname, e.enumsortorder;

SELECT table_name, ordinal_position, column_name, data_type, udt_name, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name IN (
    'workout_sessions', 'workout_exercise_logs', 'workout_set_logs',
    'monthly_workout_summaries', 'workout_mutation_requests'
  )
ORDER BY table_name, ordinal_position;

-- 3.2b Constraints & Unique Indexes
SELECT tbl.relname AS table_name, con.conname, con.contype,
       pg_get_constraintdef(con.oid, true) AS definition
FROM pg_constraint con
JOIN pg_class tbl ON tbl.oid = con.conrelid
JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
WHERE ns.nspname = 'public'
  AND tbl.relname IN (
    'workout_sessions', 'workout_exercise_logs', 'workout_set_logs',
    'monthly_workout_summaries', 'workout_mutation_requests'
  )
ORDER BY tbl.relname, con.contype, con.conname;

SELECT tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename IN (
    'workout_sessions', 'workout_exercise_logs', 'workout_set_logs',
    'monthly_workout_summaries', 'workout_mutation_requests'
  )
ORDER BY tablename, indexname;

-- 3.2c Table Grants & RLS Policies
WITH t(tbl) AS (
  VALUES ('workout_sessions'), ('workout_exercise_logs'), ('workout_set_logs'),
         ('monthly_workout_summaries'), ('workout_mutation_requests')
),
r(role_name) AS (VALUES ('anon'), ('authenticated'), ('service_role'))
SELECT t.tbl, r.role_name,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'SELECT') AS sel,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'INSERT') AS ins,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'UPDATE') AS upd,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'DELETE') AS del
FROM t CROSS JOIN r
ORDER BY t.tbl, r.role_name;

SELECT tablename, policyname, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN (
    'workout_sessions', 'workout_exercise_logs', 'workout_set_logs',
    'monthly_workout_summaries', 'workout_mutation_requests'
  )
ORDER BY tablename, policyname;

-- 3.2d Workout RPCs, Timezone Helper & Maintenance Functions (ACLs + search_path)
SELECT p.proname,
       pg_get_function_identity_arguments(p.oid) AS args,
       pg_get_userbyid(p.proowner) AS owner_role,
       p.prosecdef AS security_definer,
       p.proconfig AS config,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_exec,
       has_function_privilege('service_role', p.oid, 'EXECUTE') AS svc_exec
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname IN (
    'gym_timezone',
    'start_workout_session',
    'log_workout_set',
    'finish_workout_session',
    '_workout_session_payload',
    'refresh_trainee_monthly_workout_summary',
    'generate_monthly_workout_summaries',
    'generate_monthly_nutrition_summaries',
    'cleanup_detailed_logs',
    'cleanup_progress_photos',
    'cleanup_year_end_summaries',
    'process_subscription_expirations',
    'run_daily_maintenance',
    'get_user_role',
    'is_owner',
    'is_trainer_of'
  )
ORDER BY p.proname;

-- 3.2e Check live timezone output
SELECT public.gym_timezone() AS configured_gym_timezone;
```

### 3.3 Verify Applied Migration `00024` (`progress_photos` DML Lockdown, Delete Trigger & Owners)

```sql
-- 3.3a Policies on public.progress_photos
-- Expected: NO INSERT or UPDATE policies; only progress_photos_trainee_select,
-- progress_photos_trainer_select, progress_photos_trainee_delete, and
-- progress_photos_active_user_guard (RESTRICTIVE).
SELECT tablename, policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename IN ('progress_photos', 'progress_photo_storage_deletions')
ORDER BY tablename, cmd, policyname;

-- 3.3b Table privileges & RLS flags
-- Expected:
--   progress_photos:                  authenticated = (sel=t, ins=f, upd=f, del=t), anon = all false, service_role = all true
--   progress_photo_storage_deletions: authenticated = all false, anon = all false, service_role = all true
--   rls_enabled = true, rls_forced = false (both tables)
WITH t(tbl) AS (VALUES ('progress_photos'), ('progress_photo_storage_deletions')),
     r(role_name) AS (VALUES ('anon'), ('authenticated'), ('service_role'))
SELECT t.tbl,
       r.role_name,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'SELECT') AS sel,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'INSERT') AS ins,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'UPDATE') AS upd,
       has_table_privilege(r.role_name, 'public.' || t.tbl, 'DELETE') AS del,
       c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS rls_forced,
       pg_get_userbyid(c.relowner) AS table_owner
FROM t
CROSS JOIN r
JOIN pg_class c ON c.relname = t.tbl
JOIN pg_namespace n ON n.oid = c.relnamespace AND n.nspname = 'public'
ORDER BY t.tbl, r.role_name;

-- 3.3c Trigger on public.progress_photos
-- Expected: trg_progress_photos_queue_storage_delete, enabled='O', AFTER DELETE FOR EACH ROW,
--           calling public.queue_deleted_progress_photo_storage()
SELECT tg.tgname AS trigger_name,
       tg.tgenabled AS enabled_mode,
       pg_get_triggerdef(tg.oid, true) AS trigger_definition,
       p.proname AS trigger_function,
       p.prosecdef AS fn_security_definer,
       pg_get_userbyid(p.proowner) AS fn_owner,
       r.rolsuper AS owner_is_superuser,
       r.rolbypassrls AS owner_bypassrls
FROM pg_trigger tg
JOIN pg_class c ON c.oid = tg.tgrelid
JOIN pg_namespace cn ON cn.oid = c.relnamespace
JOIN pg_proc p ON p.oid = tg.tgfoid
JOIN pg_roles r ON r.oid = p.proowner
WHERE cn.nspname = 'public'
  AND c.relname = 'progress_photos'
  AND NOT tg.tgisinternal
ORDER BY tg.tgname;

-- 3.3d SECURITY DEFINER, owner, BYPASSRLS & execute ACLs for all progress_photos functions
-- Expected:
--   queue_deleted_progress_photo_storage: owner=postgres (rolbypassrls=true), prosecdef=true, auth_exec=false, svc_exec=true
--   upsert_monthly_progress_photo:        owner=postgres (rolbypassrls=true), prosecdef=true, auth_exec=true,  svc_exec=true (or false)
--   acknowledge_progress_photo_cleanup:   owner=postgres (rolbypassrls=true), prosecdef=true, auth_exec=true
--   cleanup_progress_photos:              owner=postgres (rolbypassrls=true), prosecdef=true, auth_exec=false, svc_exec=true
SELECT p.proname,
       pg_get_function_identity_arguments(p.oid) AS args,
       pg_get_userbyid(p.proowner) AS owner_role,
       r.rolsuper AS owner_is_superuser,
       r.rolbypassrls AS owner_bypassrls,
       p.prosecdef AS security_definer,
       p.proconfig AS config,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_exec,
       has_function_privilege('service_role', p.oid, 'EXECUTE') AS svc_exec,
       (pg_get_functiondef(p.oid) ILIKE '%request.jwt.claim.role%') AS has_jwt_role_guard
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
JOIN pg_roles r ON r.oid = p.proowner
WHERE n.nspname = 'public'
  AND p.proname IN (
    'queue_deleted_progress_photo_storage',
    'upsert_monthly_progress_photo',
    'acknowledge_progress_photo_cleanup',
    'cleanup_progress_photos'
  )
ORDER BY p.proname;

-- 3.3e Current storage.objects policies & bucket settings for progress-photos (baseline before 00025)
SELECT id, name, public, file_size_limit, allowed_mime_types
FROM storage.buckets
WHERE id = 'progress-photos';

SELECT policyname, permissive, roles, cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'storage'
  AND tablename = 'objects'
  AND (
    policyname ILIKE '%progress photo%'
    OR qual ILIKE '%progress-photos%'
    OR with_check ILIKE '%progress-photos%'
  )
ORDER BY cmd, policyname;
```

---

## 4. Live-Production Risk Audit (`00021`, `00022` v2 & `00024`)

Reviewed against `GymGenie-Web` (`main`), `GymGenie-Mobile` (`redesign/mobile-v2`), and `GymGenie-Supabase` (`scheduled-maintenance` & migrations `00001`–`00017`):

| # | Severity | Migration | Finding & Impact on Web / Mobile / Maintenance | Safe Fix (Proposed — Do Not Apply Until Staging) |
| :--- | :--- | :--- | :--- | :--- |
| **R1** | ~~HIGH~~ **MITIGATED** | `00021` → `00024` | Direct trainee `INSERT`/`UPDATE` bypass on `public.progress_photos` has been closed by applied migration `00024` (`authenticated` now has only `SELECT` and `DELETE`). | Verify with §3.3a and §3.3b on Production. |
| **R2** | **MEDIUM** | `00021` | **`GymGenie-Web` `main` still queries `progress_photos` by current `(month, year)` and `photo_type = 'before'/'after'`:** Zero breakage today because `progress_photos` has 0 rows, but Web's "Before" slot will stay empty once trainees upload unless Web is updated. | Review & merge the prepared `GymGenie-Web` patch branch (`patch/web-workout-and-progress-photos`) before enabling Mobile progress photo upload. |
| **R3** | **MEDIUM** | `00021` / `00024` | **Orphaned Storage files in `progress_photo_storage_deletions` (and unreferenced uploads >24h old) are not drained by `scheduled-maintenance` yet:** `00024` added the explicit `service_role` grant and `cleanup_progress_photos()` runtime guard, but `scheduled-maintenance/index.ts` still only calls `run_daily_maintenance()`. | Apply `00025` (adds `list_orphaned_progress_photo_objects`) on staging and deploy the proposed `scheduled-maintenance` update ([scheduled_maintenance_orphan_cleanup.md](scheduled_maintenance_orphan_cleanup.md)) before enabling Mobile photo uploads. |
| **R4** | **MEDIUM** | `00022` v2 | **Owner `SELECT` on `monthly_workout_summaries` removed:** No current Web or Mobile Owner page breaks, but Owner aggregate summary access is blocked until `00023` is applied. | Apply proposed **[00023_owner_monthly_workout_summaries_select.sql](00023_owner_monthly_workout_summaries_select.sql)** after staging verification. |
| **R5** | **LOW** | `00022` v2 | **Web `PerformanceReportsPage` & `MyTraineesPage` display quirks once Mobile writes sessions:** `in_progress` sessions skew 30-day adherence, `abandoned` sessions render inconsistently as `"Incomplete"` / `"In Progress"`, and deleted library exercises (`exercise_id IS NULL`) fall back to `"Exercise"` instead of `exercise_name_snapshot`. | Fixed in the prepared `GymGenie-Web` patch branch (`patch/web-workout-and-progress-photos`). |
| **R6** | **LOW** | `00022` v2 | **Unused `workoutService.startSession`/`completeSession`/`deleteSession` in `GymGenie-Web`:** Direct DML on `workout_sessions` fails with `42501` if ever called. Zero live impact because no Web page calls them. | Migrate to `00022` RPCs or remove if Web ever adds trainee workout execution. |
| **R7** | **LOW** | `00002` + `00022` v2 | **Timezone mismatch in untouched `00002` functions (`process_subscription_expirations`, `cleanup_year_end_summaries`):** Still use database UTC `CURRENT_DATE`. Running daily cron at `00:15 UTC` (`02:15`/`03:15` Cairo) keeps UTC and Cairo aligned. | Schedule daily maintenance at `00:15 UTC` (`15 0 * * *`). |
| **R8** | **INFO** | `00019` / `00020` | **Chat hardening (`00019`) & batch summaries RPC (`00020`) are NOT applied on Production:** Blocking is not enforced server-side and `get_my_conversation_summaries` does not exist. Mobile Phase 1 fallback is active. | Apply `00019` and `00020` after validating on staging. |
| **R9** | **HIGH** | **`00024` (LIVE)** | **Cascading user deletion (`admin-delete-user`) will FAIL with `23503 foreign_key_violation` for any trainee who has >= 1 row in `public.progress_photos`:** Deleting a user cascades `DELETE FROM public.profiles` → `DELETE FROM public.progress_photos`, which fires `00024`'s `AFTER DELETE` trigger `trg_progress_photos_queue_storage_delete`. That trigger inserts `(OLD.storage_path, OLD.trainee_id)` into `progress_photo_storage_deletions`, whose FK `trainee_id NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE` fails because the `profiles` row is already deleted during `RI_FKey_cascade_del`! Currently masked only because `progress_photos` has 0 rows. | Fixed in proposed **[00025_progress_photos_storage_hardening.sql](00025_progress_photos_storage_hardening.sql)**: drops `NOT NULL` on `progress_photo_storage_deletions.trainee_id`, switches its FK to `ON DELETE SET NULL`, and updates `queue_deleted_progress_photo_storage()` to insert `NULL` for `trainee_id` when the `profiles` row no longer exists (preserving the queued `storage_path` for `scheduled-maintenance` cleanup!). |
| **R10** | **MEDIUM** | **`00024` (LIVE)** | **Defense-in-depth gap on `progress_photos_trainer_select`:** `00024` dropped `AND NOT public.is_owner(auth.uid())` from `progress_photos_trainer_select`, relying solely on `public.is_trainer_of(auth.uid(), trainee_id)`. However, `00001`'s `is_trainer_of()` checks only `public.trainer_assignments` without checking `role = 'trainer'`. If a trainer were ever promoted to `owner` without deactivating old `trainer_assignments` rows, they could read `progress_photos`. | Fixed in proposed **[00025_progress_photos_storage_hardening.sql](00025_progress_photos_storage_hardening.sql)**: restores `AND NOT public.is_owner(auth.uid()) AND public.get_user_role(auth.uid()) = 'trainer'::public.user_role` on both `progress_photos_trainer_select` and the `storage.objects` trainer `SELECT` policy. |
| **R11** | **HIGH** | `00003` / `00021` (`storage.objects`) | **Unrestricted filenames, extensions, object count & missing `is_active_user()` on `storage.objects` (`progress-photos`):** Production's trainee `INSERT` policy on `storage.objects` allows any path/extension inside `<uid>/` and unlimited files (not enforcing the 2-photo cap on Storage), and the trainee `SELECT` policy lacks `public.is_active_user()`, allowing deactivated trainees to request signed URLs or download previously uploaded paths. | Fixed in proposed **[00025_progress_photos_storage_hardening.sql](00025_progress_photos_storage_hardening.sql)** + **[scheduled_maintenance_orphan_cleanup.md](scheduled_maintenance_orphan_cleanup.md)**. |

### 4.1 Live Audit Summary of `00024` — Can a Trainee `DELETE` Fail?

1. **Direct trainee `DELETE FROM public.progress_photos WHERE id = ...` (active trainee deleting own photo):**
   - **Table grants:** `authenticated` has `SELECT` and `DELETE` (`00024` line 41). ✅
   - **RLS policies:** `progress_photos_trainee_delete` + `00008`'s restrictive `progress_photos_active_user_guard` both pass for an active trainee deleting their own row (`trainee_id = auth.uid()`). ✅
   - **`REVOKE EXECUTE` on `queue_deleted_progress_photo_storage()` (`00024` line 98):** Does **NOT** break trainee `DELETE`. In PostgreSQL, `EXECUTE` permission on a trigger function is checked only at `CREATE TRIGGER` time, never when DML fires the trigger. ✅
   - **`SECURITY DEFINER` function owner & RLS bypass (MUST VERIFY WITH §3.3c & §3.3d):** `progress_photo_storage_deletions` has `ENABLE ROW LEVEL SECURITY` with zero policies. The trigger's `INSERT` succeeds **only if** `queue_deleted_progress_photo_storage()` is owned by a role with `rolbypassrls = true` (e.g. `postgres`, the default SQL Editor role) and `relforcerowsecurity = false`. If it were ever created under a non-`BYPASSRLS` role, **every trainee `DELETE` (and every `upsert_monthly_progress_photo` rotation) would fail with `42501`**. Run §3.3c & §3.3d to confirm `owner_role = 'postgres'` and `owner_bypassrls = true`.
   - **`ON CONFLICT (storage_path) DO NOTHING`:** Prevents duplicate-key errors when `upsert_monthly_progress_photo()` or `cleanup_progress_photos()` also inserts the deleted path into `progress_photo_storage_deletions`. ✅
2. **Cascade `DELETE` when deleting a trainee account (`admin-delete-user`):**
   - **WILL FAIL with `23503 foreign_key_violation`** once the trainee has any row in `public.progress_photos` (see **R9** above). Must be fixed via `00025` before enabling Mobile progress photo uploads.
3. **Minor non-functional documentation note in `00024`:** Line 24 header comment says `BEFORE DELETE trigger`, whereas line 103 creates `AFTER DELETE` (`AFTER DELETE` is the right choice so failed deletes never queue paths; `RETURN OLD` is valid in `AFTER DELETE`).
