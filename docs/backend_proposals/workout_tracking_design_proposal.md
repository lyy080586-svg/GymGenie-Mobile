# Workout Tracking — Revised Design Proposal (v2)

**Status:** Revised proposal awaiting your approval before staging test & implementation (no app code, no Web patch, and no database changes applied).  
**Approved UX Decision:** **Option B** for per-set reps and weight — one tap completes a set with target reps, with optional quick edits for reps and weight pre-filled from the target reps and last-used weight.  
**Proposed SQL files (separate, unapplied):**
- Forward migration (`00022` v2): [00022_workout_tracking_security_and_rpcs.sql](00022_workout_tracking_security_and_rpcs.sql)
- Non-destructive rollback (`00022` v2): [00022_rollback.sql](00022_rollback.sql)

---

## Direct Answers to Your 8 Review Questions

### 1. Timezone (`Africa/Cairo` / Configurable Gym Timezone & DST Handling)

- **Single source of truth:** `00022` adds `public.gym_timezone() RETURNS TEXT`, returning `COALESCE(NULLIF(current_setting('app.gym_timezone', true), ''), 'Africa/Cairo')`. Every workout & retention function uses `public.gym_timezone()` instead of hardcoded `'UTC'`:
  - `refresh_trainee_monthly_workout_summary`
  - `generate_monthly_workout_summaries`
  - `generate_monthly_nutrition_summaries`
  - `cleanup_detailed_logs`
  - `run_daily_maintenance`
  - `start_workout_session` (stale prior-day auto-abandon date comparison)
  - `finish_workout_session` (target summary year/month)
- **How Egypt DST is handled cleanly:**
  - Egypt uses **EET (`UTC+02:00`)** in winter and **EEST (`UTC+03:00`)** in summer (springs forward on the last Friday of April at `00:00 → 01:00`, falls back on the last Thursday of October at `24:00 → 23:00`).
  - PostgreSQL resolves `'Africa/Cairo'` via the system IANA `tzdata` database, never a hardcoded `+02:00` offset.
  - Month boundaries are computed as:
    ```sql
    v_start_local TIMESTAMP := make_timestamp(p_year, p_month, 1, 0, 0, 0);
    v_start_date  TIMESTAMPTZ := v_start_local AT TIME ZONE v_tz;
    v_end_date    TIMESTAMPTZ := (v_start_local + interval '1 month') AT TIME ZONE v_tz;
    ```
    Why naive `TIMESTAMP + interval '1 month'` *before* `AT TIME ZONE v_tz`: adding `1 month` to a `TIMESTAMPTZ` in Postgres uses the session's `TimeZone` (usually UTC on Supabase), which would be off by 1 hour across April/October DST transitions. Localizing both naive 1st-of-month midnights guarantees exact `00:00:00 Africa/Cairo` boundaries on both ends (e.g., `2026-04-01 00:00 EET = 2026-03-31 22:00Z` and `2026-05-01 00:00 EEST = 2026-04-30 21:00Z`).
  - A trainee working out at `00:15` Cairo time on the 1st of the month (`21:15Z` or `22:15Z` previous UTC day) is counted in the **new** Cairo month and treated as a **new** Cairo calendar day for stale-session auto-abandon.
  - Because `started_at`, `ended_at`, `completed_at`, and `created_at` remain `TIMESTAMPTZ` (absolute UTC instants), elapsed durations (`ended_at - started_at`), 30-day rolling cutoffs (`now() - interval '30 days'`), and rest timer deadlines are unaffected by the repeated fall-back hour in October.
  - **Recommended cron time:** Schedule daily maintenance at **`00:15 UTC`** (`02:15 EET` winter / `03:15 EEST` summer), guaranteeing it always runs safely **after Cairo midnight** year-round.

---

### 2. Owner Access — Complete Audit of Web & Mobile Owner Pages

Every Owner page and service in `GymGenie-Web` and `GymGenie-Mobile` was inspected:

| App & Page | Services Called | Tables Queried | Reads Workout Execution or Summary Tables? |
| :--- | :--- | :--- | :--- |
| Web `OwnerDashboardPage.tsx` | `dashboardService.getOwnerStats()`, `subscriptionService.getUpcomingExpirations(7)` | `profiles`, `subscriptions`, `trainer_assignments` | **No** |
| Web `OwnerReportsPage.tsx` | `dashboardService.getOwnerStats()`, `trainerService.getAllTrainers()`, `subscriptionService.getAllSubscriptions()` | `profiles`, `trainer_profiles`, `trainer_assignments`, `subscriptions` | **No** |
| Web `TraineesPage.tsx` | `traineeService.getAllTrainees()`, `trainerService.getAllTrainers()` | `profiles`, `trainee_profiles`, `trainer_assignments`, `subscriptions` | **No** |
| Web `TrainersPage.tsx` | `trainerService.getAllTrainers()` | `profiles`, `trainer_profiles`, `trainer_assignments` | **No** |
| Web `SubscriptionsPage.tsx` | `subscriptionService` | `subscriptions`, `subscription_history`, `profiles` | **No** |
| Mobile Owner tabs (`Overview`, `People`, `Subscriptions`, `Chat`) | `OwnerManagementService`, chat services | `profiles`, `trainer_profiles`, `trainee_profiles`, `trainer_assignments`, `subscriptions`, `subscription_history`, chat tables | **No** |

- **Pages that DO query workout execution/summary tables on Web:** ONLY Trainer pages — `PerformanceReportsPage.tsx` and `MyTraineesPage.tsx` (`workoutService.getRecentWorkoutSessions` and `workoutService.getMonthlySummaries`).
- **Does removing Owner detail-read policies break any existing Web or Mobile page?** **No — zero pages break.**
- **What the Owner can see today in the database (`00001`):**
  - Today, `00001` grants Owner raw PostgREST/SQL `SELECT` on `workout_sessions`, `workout_exercise_logs`, `workout_set_logs`, plus `SELECT`/`INSERT`/`UPDATE` on `monthly_workout_summaries`, even though no Owner UI reads them.
  - Per `docs/stage-2-production-diagnostic-report.md` §1 & §4, Owners must not read individual detailed workout logs (`workout_sessions`, `workout_exercise_logs`, `workout_set_logs`), and summaries must be server-generated only (no Owner `INSERT`/`UPDATE`).
  - **Decision point for you:** In `00022` v2, Owner has **no access** to the 3 detailed tables AND **no access** to `monthly_workout_summaries`. If you want Owners to have read-only `SELECT` on aggregate `monthly_workout_summaries` (counts & monthly adherence %, no session/exercise/set detail) for future gym-wide reporting, say so and I will add that single 3-line `SELECT` policy before staging.

---

### 3. Maintenance Functions — How Maintenance Is Scheduled & Proof It Still Runs After Revoke

- **How maintenance is configured in `GymGenie-Supabase`:**
  1. **Supabase Edge Function (`supabase/functions/scheduled-maintenance/index.ts` + `handler.ts`):**
     - Accepts `POST /functions/v1/scheduled-maintenance` with `Authorization: Bearer <CRON_SECRET>` (constant-time verified in `handler.ts`, fails closed with `503` if `CRON_SECRET` is unset).
     - Connects using `createClient(SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY)` (`index.ts:8-16`) and calls `supabase.rpc('run_daily_maintenance')`.
     - PostgREST executes the RPC under the **`service_role`** PostgreSQL role with `request.jwt.claim.role = 'service_role'`.
  2. **Supabase `pg_cron` (alternative documented in `documentation/data-retention-policy.md` & `documentation/supabase-setup-guide.md`):**
     - `SELECT cron.schedule('daily-gymgenie-maintenance', '15 0 * * *', $$ SELECT public.run_daily_maintenance(); $$);`
     - Executes directly as the job owner (`postgres` superuser), where `request.jwt.claim.role` is `NULL`/empty.
  - **Unverified in Production (honest note):** Neither a `cron.schedule(...)` migration nor a Vercel/GitHub Actions cron workflow is committed in git, so whether a scheduler is actively triggering Production today must be checked via `SELECT * FROM cron.job` and your Supabase/hosting dashboard (Diagnostic Report §15.3).
- **Proof that maintenance still runs after `00022` revokes `PUBLIC`, `anon`, and `authenticated`:**
  - `00022` explicitly grants `GRANT EXECUTE ON FUNCTION ... TO service_role;` on all 7 maintenance routines (and `postgres` superuser/owner always retains execute privilege).
  - The defense-in-depth guard inside `run_daily_maintenance()`, `cleanup_detailed_logs()`, `generate_monthly_workout_summaries()`, and `generate_monthly_nutrition_summaries()` rejects **only** `COALESCE(current_setting('request.jwt.claim.role', true), '') IN ('anon', 'authenticated')`:
    - `scheduled-maintenance` Edge Function (`service_role` JWT) → `v_jwt_role = 'service_role'` → **PASSES**.
    - `pg_cron` (`postgres` superuser) → `v_jwt_role = ''` → **PASSES**.
    - Browser/mobile `anon` or `authenticated` JWT → **BLOCKED** at both PostgreSQL ACL level (`permission denied`) and function-body guard (`42501`).
  - Both positive (`service_role` + `postgres` + Edge Function) and negative (`anon` + `authenticated`) calls are explicitly tested in the Staging Test Plan (§8).

---

### 4. `workout_mutation_requests` — RLS, Retention, Cleanup, and Growth Rate

- **RLS & Privileges:**
  - `ALTER TABLE public.workout_mutation_requests ENABLE ROW LEVEL SECURITY;`
  - `REVOKE ALL ON TABLE public.workout_mutation_requests FROM PUBLIC, anon, authenticated;`
  - `GRANT ALL ON TABLE public.workout_mutation_requests TO service_role;`
  - **Zero RLS policies** for `anon` or `authenticated` (strict default-deny even if a grant were ever accidentally added). Only `SECURITY DEFINER` RPCs (`start_workout_session`, `log_workout_set`, `finish_workout_session`, `cleanup_detailed_logs`) and `service_role` access it.
- **Retention & Cleanup:**
  - Pruned daily by `cleanup_detailed_logs()` via `DELETE FROM public.workout_mutation_requests WHERE created_at < now() - interval '30 days';` (backed by `idx_workout_mutation_requests_created_at`).
  - `trainee_id REFERENCES public.profiles(id) ON DELETE CASCADE` also purges rows automatically on account deletion.
- **Growth Rate (Bounded Steady State):**
  - ~20–25 rows per workout session (1 `start` + ~18–22 `log_set`/undo ops + 1 `finish`), ~170–200 bytes/row including PK and `created_at` B-tree indexes.
  - Assuming 4 workouts/week (~17 sessions / 30 days) per active trainee:
    - **1 active trainee:** ~400 rows ≈ **~80 KB**
    - **100 active trainees:** ~40,000 rows ≈ **~8 MB**
    - **1,000 active trainees:** ~400,000 rows ≈ **~80 MB**
  - Table size plateaus after 30 days because daily maintenance deletes rows older than 30 days.

---

### 5. Snapshots & `ON DELETE SET NULL` — Exact `GymGenie-Web` Handling

- **Schema in `00022` v2:**
  - `workout_sessions.workout_plan_id` (nullable, `ON DELETE SET NULL`), `workout_sessions.workout_day_id` (`ON DELETE SET NULL`), `workout_exercise_logs.workout_plan_exercise_id` (`ON DELETE SET NULL`), **and** `workout_exercise_logs.exercise_id` (nullable, `ON DELETE SET NULL`).
  - Previously `workout_exercise_logs.exercise_id` was `NOT NULL` with `NO ACTION`, which would block Owner from deleting an exercise in `GymGenie-Web/src/services/exerciseService.ts:80` if any trainee logged it in the last 30 days. Making it `ON DELETE SET NULL` while storing `exercise_name_snapshot TEXT NOT NULL` prevents deletion errors and preserves history.
- **How `GymGenie-Web` handles `null` joins today (verified in code):**
  - `PerformanceReportsPage.tsx:268`: `{el.exercise?.name || t('performance.exerciseFallback')}` — **does not crash**, falls back to generic `"Exercise"`.
  - `MyTraineesPage.tsx:514`: `{el.exercise?.name || t('performance.exerciseFallback')}` — **does not crash**, falls back to generic `"Exercise"`.
  - Neither page reads `session.workout_plan_id` or `session.workout_day_id`, so those becoming `null` on plan deletion cannot crash Web.
- **Planned `GymGenie-Web` patch (separate unmerged branch after approval):**
  1. Update both `PerformanceReportsPage.tsx:268` and `MyTraineesPage.tsx:514` to prefer the frozen snapshot name first:
     `{el.exercise_name_snapshot || el.exercise?.name || t('performance.exerciseFallback')}`.
  2. Display `el.prescribed_sets || el.set_logs.length` as the denominator for sets completed, surface per-set `actual_repetitions` and `weight_kg` (Option B), and render distinct badges for `completed` / `abandoned` / `in_progress` (excluding `in_progress` sessions from 30-day adherence KPIs).

---

### 6. Existing Data — Exact Migration Treatment of Pre-Existing Rows

| Table / Condition | Exact Behavior in `00022` v2 | Data Loss? |
| :--- | :--- | :--- |
| `workout_sessions` without `status` / `ended_at` | `completed_at IS NOT NULL` → `status = 'completed'`, `ended_at = completed_at`; `completed_at IS NULL` → `status = 'in_progress'`, `ended_at = NULL`. | None |
| Multiple `in_progress` sessions for the same `trainee_id` | Ranked by `started_at DESC, created_at DESC, id DESC`; newest (`rn = 1`) stays `in_progress`, older (`rn > 1`) transition to `status = 'abandoned'`, `ended_at = now()`, `completed_at = NULL`. | None (0 rows deleted) |
| `workout_sessions` missing `plan_name_snapshot` / `day_name_snapshot` | Backfilled via correlated scalar subqueries from `workout_plans.name` and `workout_days.name` where linked. | None |
| `workout_exercise_logs` missing `exercise_name_snapshot`, `prescribed_sets`, `prescribed_repetitions` | `exercise_name_snapshot` backfilled from `exercises.name` (fallback `'Exercise'`). `prescribed_sets` and `prescribed_repetitions` backfilled from `workout_plan_exercises` or existing `workout_set_logs` counts/targets. | None |
| Duplicate `(session_id, sort_order)` in `workout_exercise_logs` (e.g., legacy rows all defaulting to `sort_order = 0`) | Sessions with duplicate `sort_order` are deterministically renumbered `0, 1, 2, ...` ordered by `sort_order ASC, created_at ASC, id ASC` before creating `ux_workout_exercise_logs_session_sort_order`. | None (0 rows deleted) |
| Duplicate `(exercise_log_id, set_number)` in `workout_set_logs` | Partitioned by `(exercise_log_id, set_number)` ordered by `is_completed DESC, created_at DESC, id DESC` (preferring completed sets, then newest); `rn = 1` kept, duplicate `rn > 1` deleted before creating `ux_workout_set_logs_exercise_set_number`. | Removes duplicate set rows only |
| Out-of-bounds legacy `workout_set_logs` (`set_number < 1`, negative reps/weight, reps > 500, weight > 1500) | Checked by preflight `SELECT` in the Staging Test Plan before running `00022` so any corrupt legacy rows are inspected explicitly rather than silently altered. | None |

---

### 7. Undo Last Set — Exact Rule During Workout vs. After Saved/Finished

A **saved/finalized session is strictly immutable** — Undo can **never** mutate a saved session:

1. **While `status = 'in_progress'` (performing a set, resting, OR on the pre-save Review/Summary screen *before* tapping "Save workout"):**
   - **Undo last set IS allowed.**
   - Calls (or queues offline) `log_workout_set(..., p_is_completed: false)` and returns the trainee to that exact set with their previous reps & weight pre-filled so they can adjust or re-complete it.
   - Completing the very last set opens a **Pre-Save Review / Summary** while the session is still `in_progress`, so an accidental tap on the final set can still be undone before saving!
2. **Once the trainee taps "Save workout" (or confirms "End workout early"):**
   - The app calls `finish_workout_session(..., 'completed' | 'abandoned')` (or enqueues `finish_session` in the local Hive outbox if offline).
   - **Client rule:** The moment `finish_session` is initiated/enqueued, the UI transitions to the read-only **Saved Summary** and **removes/disables "Undo last set"** so no post-finish `log_set(is_completed: false)` can ever be enqueued after `finish_session`.
   - **Server rule (`00022`):** `log_workout_set` enforces `IF v_session.status <> 'in_progress' THEN RAISE EXCEPTION 'Cannot modify sets on a finalized workout session' USING ERRCODE = '22023';`. Even a replayed, stale, or tampered client request cannot alter a `completed` or `abandoned` session.

---

### 8. Staging Test Plan (Clean `00001`–`00018` → `00019`–`00022` + Web Performance Smoke Test)

Run this entire sequence on a **fresh or isolated staging Supabase project** (never directly on Production):

#### Phase A — Clean Migration Chain (`00001` → `00022`)
1. Apply all existing repository migrations in strict numerical order from `GymGenie-Supabase/supabase/migrations/`:
   - `00001_initial_schema.sql` through `00018_chat_management_deletion_and_blocking.sql`.
2. Seed baseline fixtures (1 owner, 1 active trainer, 1 active trainee assigned to that trainer, 1 inactive trainee, 1 exercise in `exercises`, 1 active `workout_plan` with 1 `workout_day` and 2 `workout_plan_exercises`).
3. Run preflight legacy-data checks (if testing on a staging clone with existing rows):
   - Duplicate `(exercise_log_id, set_number)`, duplicate `(session_id, sort_order)`, duplicate `in_progress` sessions, and out-of-bounds `workout_set_logs` (`set_number < 1 OR target_repetitions < 0 OR actual_repetitions < 0 OR actual_repetitions > 500 OR weight_kg < 0 OR weight_kg > 1500`).
4. Apply the proposed migrations in strict order from `GymGenie-Mobile/docs/backend_proposals/`:
   1. `00019_chat_moderation_and_realtime_hardening.sql`
   2. `00020_chat_conversation_summaries_rpc.sql`
   3. `00021_progress_photos_monthly_rolling_pair.sql`
   4. `00022_workout_tracking_security_and_rpcs.sql`
5. **Idempotency check:** Re-run `00022_workout_tracking_security_and_rpcs.sql` a second time and verify it succeeds with zero errors.

#### Phase B — Authorization & Privilege Verification
6. Verify with **`anon` JWT**: `SELECT` on all 4 workout tables + `workout_mutation_requests` denied; RPCs `cleanup_detailed_logs`, `run_daily_maintenance`, `start_workout_session` fail with permission denied / `42501`.
7. Verify with **`owner` JWT**: `SELECT` on `workout_sessions`, `workout_exercise_logs`, `workout_set_logs`, `workout_mutation_requests` returns 0 rows / denied; `INSERT`/`UPDATE` on `monthly_workout_summaries` fails; `run_daily_maintenance` fails.
8. Verify with **`trainer` JWT**: `SELECT` sees only assigned trainees' sessions/logs/summaries; calling `start_workout_session` / `log_workout_set` / `finish_workout_session` fails with `42501`.
9. Verify with **inactive `trainee` JWT** (`is_active = false`): all `SELECT`s return 0 rows and all 3 workout RPCs fail with `42501`.
10. Verify with **active `trainee` JWT**: direct `INSERT`/`UPDATE`/`DELETE` on `workout_sessions`, `workout_exercise_logs`, `workout_set_logs` fail with permission denied; cannot access `workout_mutation_requests`.

#### Phase C — RPC Lifecycle, Option B Reps/Weight, Cairo Timezone, Undo & Maintenance
11. **Start + idempotency:** Call `start_workout_session` twice with the same `p_request_id` → first returns `created`, second returns `replayed` (1 session row, 2 `workout_exercise_logs` snapshot rows).
12. **Option B set logging + validation + Undo:**
    - Call `log_workout_set` for Set 1 with `p_actual_repetitions = NULL, p_weight_kg = NULL` → stores `target_repetitions = prescribed`, `actual_repetitions = prescribed`, `is_completed = true`.
    - Call `log_workout_set` for Set 2 via `p_sort_order` (simulating offline queue) with `p_actual_repetitions = 10, p_weight_kg = 62.5` → stores `actual_repetitions = 10, weight_kg = 62.5`.
    - Call `log_workout_set` with `p_set_number = 0` and `p_set_number = prescribed_sets + 1` → both rejected (`22023`).
    - Call `log_workout_set` for Set 2 with `p_is_completed = false` (Undo while `in_progress`) → updates Set 2 to `is_completed = false` without creating a duplicate row.
    - Re-complete remaining sets of Exercise 1; leave Exercise 2 with 0 sets.
13. **Snapshot & `ON DELETE SET NULL`:** Edit/delete the `workout_plan_exercises` row and delete a test `exercises` row → confirm deletion succeeds without `23503` and `workout_exercise_logs.exercise_name_snapshot` remains intact.
14. **Finish + immutability:** Call `finish_workout_session(..., 'completed')` → Exercise 1 finalized as `completed`, Exercise 2 as `skipped`, `completed_at` & `ended_at` populated, `monthly_workout_summaries` immediately upserted for the **Africa/Cairo** `(year, month)`. Verify:
    - Replaying `finish_workout_session(..., 'completed')` returns `replayed`.
    - Calling `finish_workout_session(..., 'abandoned')` or `log_workout_set` (Undo) on the finished session fails with `22023`.
15. **Cairo timezone & DST boundary check:** Insert (as `service_role` in staging) a finished session at `2026-04-30 21:15:00+00` (`2026-05-01 00:15:00 Africa/Cairo` EEST) and run `generate_monthly_workout_summaries(2026, 5)` → verify it is counted in **May 2026**, not April 2026. Verify an `in_progress` session started at `2026-04-30 20:50:00+00` (`23:50` Cairo April 30) is auto-abandoned when starting a new session at `2026-04-30 21:15:00+00` (`00:15` Cairo May 1).
16. **Maintenance execution proof:**
    - Invoke `run_daily_maintenance()` as `service_role` (and via deployed `scheduled-maintenance` Edge Function with `Bearer <CRON_SECRET>`, plus direct `postgres` SQL simulating `pg_cron`) → succeeds (`status: 'success'`, `timezone: 'Africa/Cairo'`), refreshes prior + current Cairo months before pruning, preserves current-month sessions, and prunes >30-day `workout_mutation_requests`.

#### Phase D — `GymGenie-Web` Trainer Performance Smoke Test
17. Point `GymGenie-Web` (local dev build) at the staging project, sign in as the assigned **Trainer**, and open:
    - **Performance Reports (`/trainer/performance`):** Select the test trainee and verify:
      - `Total Sessions` shows `1` (not `0`).
      - `Adherence` shows `50%` (1 completed / 2 assigned exercises).
      - `Total Sets` and `Total Reps` reflect the logged sets (including the edited `actual_repetitions = 10` on Set 2).
      - Execution Breakdown donut shows `1 Completed`, `1 Skipped`.
      - Monthly Adherence bar chart shows the current Cairo month bar immediately (no midnight wait).
      - Detailed 30-day timeline lists the session with `Completed` badge and both exercises.
    - **My Trainees → Performance tab:** Confirm the same session and exercise rows appear.
    - Sign in as **Owner** and open `OwnerDashboardPage`, `OwnerReportsPage`, `TraineesPage`, `TrainersPage`, `SubscriptionsPage` → confirm **zero errors** and all Owner charts/KPIs load cleanly.

#### Phase E — Rollback Dry-Run
18. Apply `00022_rollback.sql` on staging and verify: all recorded rows in `workout_sessions`, `workout_exercise_logs`, `workout_set_logs`, and `monthly_workout_summaries` remain intact, and `cleanup_detailed_logs` / `run_daily_maintenance` remain blocked for `anon` and `authenticated`.
