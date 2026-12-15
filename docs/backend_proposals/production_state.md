# GymGenie Production Database State, Verification Pack & Live Audit

**Last updated:** 2026-12-16  
**Status:** Production has **no `supabase_migrations.schema_migrations` table** and **no staging project yet**. All applied migration files (`00021` and `00022` v2 as of commit `b59348c`) are **frozen** and must never be edited retroactively. Every subsequent database change MUST be a new numbered forward migration (`00023+`) with its own rollback, tested first on a staging database created from a Production schema dump.

---

## 1. Current Production Migration State

### Applied on Production
- **`00001`–`00018`** (base schema and security migrations; note `00018` was applied in an earlier variant without blocking enforcement, `is_blocked_between` auth guard, `message_user_deletions` realtime, or `conversations` full replica identity).
- **`00021_progress_photos_monthly_rolling_pair.sql`** — applied directly via SQL editor (frozen). Confirmed present on Production: `upsert_monthly_progress_photo`, `progress_photo_storage_deletions`; `progress_photos` currently has 0 rows.
- **`00022_workout_tracking_security_and_rpcs.sql` (v2, commit `b59348c`)** — applied directly via SQL editor (frozen). Confirmed present on Production: `gym_timezone`, `start_workout_session`, `log_workout_set`, `finish_workout_session`, `workout_mutation_requests`.

### NOT Applied on Production
- **`00019_chat_moderation_and_realtime_hardening.sql`** — **NOT applied** (blocking is not enforced in `can_communicate`, `is_blocked_between` lacks auth guard, realtime/replica identity fixes not applied).
- **`00020_chat_conversation_summaries_rpc.sql`** — **NOT applied** (`get_my_conversation_summaries` does not exist; Mobile uses Phase 1 fallback).
- **`00023_owner_monthly_workout_summaries_select.sql`** — **Proposed only (NOT applied)**; grants active Owners read-only `SELECT` on `public.monthly_workout_summaries`.
- **`00024_progress_photos_dml_lockdown.sql`** — **Proposed only (NOT applied)**; revokes direct trainee `INSERT`/`UPDATE` on `public.progress_photos` so uploads cannot bypass `upsert_monthly_progress_photo` or the 2-photo cap.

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
| `00023` | `00023_owner_monthly_workout_summaries_select.sql` | *(this PR)* | — | *Not applied* | — | Pending staging | Owner read-only `SELECT` on `monthly_workout_summaries` |
| `00024` | `00024_progress_photos_dml_lockdown.sql` | *(this PR)* | — | *Not applied* | — | Pending staging | Closes direct `INSERT`/`UPDATE` bypass on `progress_photos` |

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
SELECT n.nspname, c.relname, c.relrowsecurity AS rls_enabled
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relname IN ('progress_photos', 'progress_photo_storage_deletions')
ORDER BY c.relname;

SELECT schemaname, tablename, policyname, roles, cmd, qual, with_check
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

---

## 4. Live-Production Risk Audit of Applied `00021` & `00022` v2

Reviewed against `GymGenie-Web` (`main`), `GymGenie-Mobile` (`redesign/mobile-v2`), and `GymGenie-Supabase` (`scheduled-maintenance`):

| # | Severity | Migration | Finding & Impact on Web / Mobile / Maintenance | Safe Fix (Proposed — Do Not Apply Until Staging) |
| :--- | :--- | :--- | :--- | :--- |
| **R1** | **HIGH** | `00021` | **Direct trainee `INSERT`/`UPDATE` bypasses `upsert_monthly_progress_photo` & 2-photo cap:** `00021` kept `progress_photos_trainee_insert` & `progress_photos_trainee_update` and left `INSERT`/`UPDATE` grants on `public.progress_photos` for `authenticated`. A trainee calling PostgREST directly can bypass the current-month check, insert >2 rows across months (until midnight maintenance prunes them), and overwrite `storage_path` without queueing old Storage files in `progress_photo_storage_deletions`. Neither Web (`SELECT`-only) nor current Mobile relies on direct `INSERT`/`UPDATE`. | Apply proposed **[00024_progress_photos_dml_lockdown.sql](00024_progress_photos_dml_lockdown.sql)** after staging tests: revokes `INSERT`/`UPDATE` from `authenticated`, drops those 2 policies (keeping `SELECT` + `DELETE`), and adds an `AFTER DELETE` trigger to queue removed paths in `progress_photo_storage_deletions`. |
| **R2** | **MEDIUM** | `00021` | **`GymGenie-Web` `main` still queries `progress_photos` by current `(month, year)` and `photo_type = 'before'/'after'`:** `progressPhotoService.ts:10-25` expects a same-month `'before'` and `'after'` row. Under `00021`, `upsert_monthly_progress_photo` stores 1 photo per month with `photo_type = 'after'` (oldest = Before, newest = After). **Zero breakage today** because `progress_photos` has 0 rows and Mobile upload is not shipped, but Web's "Before" slot will stay empty once trainees upload unless Web is updated. | Merge and deploy the prepared `GymGenie-Web` branch `feat/progress-photos-rolling-pair` before enabling Mobile progress photo upload. |
| **R3** | **MEDIUM** | `00021` | **Orphaned Storage files in `progress_photo_storage_deletions` are not drained yet:** `scheduled-maintenance` currently only calls `run_daily_maintenance()`, which deletes DB rows and queues `storage_path`s, but does not call `storage.from('progress-photos').remove(...)` yet. Also `00021` did not add an explicit `GRANT ALL ... TO service_role` on `progress_photo_storage_deletions` or the `anon`/`authenticated` JWT role guard inside `cleanup_progress_photos()`. | `00024` adds the explicit `service_role` grant and `cleanup_progress_photos()` runtime guard; update `scheduled-maintenance` Edge Function before shipping Mobile progress photo upload. |
| **R4** | **MEDIUM** | `00022` v2 | **Owner `SELECT` on `monthly_workout_summaries` removed:** No current Web or Mobile Owner page breaks (verified across all 5 Web Owner pages and Mobile Owner tabs), but if you want Owners to read aggregate monthly workout metrics, it is currently blocked. | Apply proposed **[00023_owner_monthly_workout_summaries_select.sql](00023_owner_monthly_workout_summaries_select.sql)** after staging verification. |
| **R5** | **LOW** | `00022` v2 | **Web `PerformanceReportsPage` & `MyTraineesPage` display quirks once Mobile starts writing sessions:** (a) While a workout is `in_progress`, `getRecentWorkoutSessions` returns it and temporarily lowers the 30-day adherence %; (b) `abandoned` sessions (`completed_at IS NULL`) render as `"Incomplete"` on `PerformanceReportsPage` and `"In Progress"` on `MyTraineesPage`; (c) if an Owner deletes an exercise from the Exercise Library (`exercise_id` becomes `NULL`), Web shows generic `"Exercise"` instead of `exercise_name_snapshot`. None of these crash Web. | Address in a small `GymGenie-Web` patch branch once Mobile persistence is enabled on staging. |
| **R6** | **LOW** | `00022` v2 | **Unused `workoutService.startSession`/`completeSession`/`deleteSession` in `GymGenie-Web`:** Direct `INSERT`/`UPDATE`/`DELETE` on `workout_sessions` will now fail with `42501` if ever called by Web. **Zero live impact** because no Web page calls them. | Migrate or remove those unused helpers if Web ever adds trainee workout execution. |
| **R7** | **LOW** | `00002` + `00022` v2 | **Timezone mismatch in untouched `00002` functions (`process_subscription_expirations`, `cleanup_year_end_summaries`) & `00021` (`UTC-12..UTC+14`):** `00022` v2 aligned workout/nutrition summaries, `cleanup_detailed_logs`, and `run_daily_maintenance` to `Africa/Cairo`, whereas `process_subscription_expirations` and `cleanup_year_end_summaries` still use database `CURRENT_DATE` (UTC). Running the daily scheduler at `00:15 UTC` (`02:15`/`03:15` Cairo) keeps UTC and Cairo on the exact same calendar date. | Schedule daily maintenance at `00:15 UTC` (`15 0 * * *`) and align `CURRENT_DATE` in `process_subscription_expirations` / `cleanup_year_end_summaries` in a future maintenance migration if needed. |
| **R8** | **INFO** | `00019` / `00020` | **Chat hardening (`00019`) & batch summaries RPC (`00020`) are NOT applied on Production:** User blocking is not enforced server-side in `can_communicate` and `get_my_conversation_summaries` does not exist. Mobile's Phase 1 fallback prevents crashes, and Web is unaffected. | Apply `00019` and `00020` after validating on a staging clone built from a Production schema dump. |
