# Workout Tracking — Backend & Offline Sync Design Proposal

**Status:** Proposal awaiting approval (no app code, no Web code, and no database changes applied).  
**Proposed SQL files (separate, unapplied):**
- Forward migration: [00022_workout_tracking_security_and_rpcs.sql](00022_workout_tracking_security_and_rpcs.sql)
- Non-destructive rollback: [00022_rollback.sql](00022_rollback.sql)

---

## 1. Real Current Schema & Role Access (Verified from `00001`, `00002`, `00004`–`00018`, and `docs/stage-2-production-diagnostic-report.md`)

> **Production caveat:** Per `docs/stage-2-production-diagnostic-report.md`, local migrations reflect repository provenance; Production catalog queries confirmed missing lifecycle status, missing active-session uniqueness, missing snapshot table, missing `(exercise_log_id, set_number)` uniqueness, inconsistent authenticated table grants vs. RLS, and `cleanup_detailed_logs` / `run_daily_maintenance` exposed to `anon` and `authenticated`. Run the §12 read-only catalog checks on staging/restore before applying `00022`.

### 1.1 Current Tables (`00001_initial_schema.sql`)

| Table | Current Columns | Missing Invariants / Risks |
| :--- | :--- | :--- |
| `public.workout_sessions` | `id UUID PK`, `trainee_id UUID NOT NULL FK profiles(id) ON DELETE CASCADE`, `workout_plan_id UUID NOT NULL FK workout_plans(id)`, `workout_day_id UUID FK workout_days(id)`, `started_at TIMESTAMPTZ NOT NULL DEFAULT now()`, `completed_at TIMESTAMPTZ`, `created_at TIMESTAMPTZ NOT NULL DEFAULT now()` | No `status` (`in_progress`/`completed`/`abandoned`), no `ended_at`, no partial unique index for one active session per trainee, `workout_plan_id` FK blocks plan deletion instead of `ON DELETE SET NULL`, no plan/day ownership check |
| `public.workout_exercise_logs` | `id UUID PK`, `session_id UUID NOT NULL FK workout_sessions(id) ON DELETE CASCADE`, `exercise_id UUID NOT NULL FK exercises(id)`, `workout_plan_exercise_id UUID FK workout_plan_exercises(id)`, `status exercise_status NOT NULL DEFAULT 'completed'` (`completed` \| `skipped` \| `incomplete`), `skip_reason TEXT`, `incomplete_reason TEXT`, `sort_order INTEGER NOT NULL DEFAULT 0`, `created_at TIMESTAMPTZ NOT NULL DEFAULT now()` | No immutable prescription snapshot (`exercise_name_snapshot`, `prescribed_sets`, `prescribed_repetitions`, `prescribed_rest_seconds`, `prescribed_notes`), no `UNIQUE (session_id, sort_order)`, `workout_plan_exercise_id` FK blocks trainer plan-exercise deletion |
| `public.workout_set_logs` | `id UUID PK`, `exercise_log_id UUID NOT NULL FK workout_exercise_logs(id) ON DELETE CASCADE`, `set_number INTEGER NOT NULL`, `target_repetitions INTEGER NOT NULL`, `actual_repetitions INTEGER`, `weight_kg DECIMAL(6,2)`, `is_completed BOOLEAN NOT NULL DEFAULT false`, `created_at TIMESTAMPTZ NOT NULL DEFAULT now()` | No `UNIQUE (exercise_log_id, set_number)`, no `updated_at`, no bounds check on `set_number`, `actual_repetitions`, or `weight_kg` |
| `public.monthly_workout_summaries` | `id UUID PK`, `trainee_id UUID NOT NULL FK profiles(id) ON DELETE CASCADE`, `month INTEGER CHECK (1..12)`, `year INTEGER`, `total_sessions`, `completed_exercises`, `skipped_exercises`, `incomplete_exercises`, `adherence_percentage DECIMAL(5,2)`, `total_sets`, `total_repetitions`, `created_at`, `updated_at`, `UNIQUE(trainee_id, month, year)` | Only refreshed by `generate_monthly_workout_summaries()` (never live on session finish); Owner currently has `INSERT`/`UPDATE` policies |

### 1.2 Current vs. Target Role Access

| Role | Current (`00001` — untouched by `00004`–`00018`) | Target in `00022` |
| :--- | :--- | :--- |
| `anon` | No RLS policies, but `cleanup_detailed_logs` & `run_daily_maintenance` are executable in Production | **Denied** on all tables and all workout/maintenance functions |
| `trainee` (`authenticated`) | Direct `SELECT`, `INSERT`, `UPDATE`, `DELETE` on own sessions/exercise_logs/set_logs; **missing `is_active_user()`**; `SELECT` on own `monthly_workout_summaries` | **`SELECT` only** (requires `is_active_user()`); all writes strictly via the 3 validated RPCs; cannot delete history or mutate finalized sessions |
| `trainer` (`authenticated`) | `SELECT` on assigned trainees' sessions, logs, and summaries via `is_trainer_of(auth.uid(), trainee_id)`; **missing `is_active_user()`** | **`SELECT` only** on currently assigned trainees (requires `is_active_user()`); no writes |
| `owner` (`authenticated`) | `SELECT` on **all** detailed `workout_sessions`, `workout_exercise_logs`, `workout_set_logs` (privacy blocker) + `SELECT`/`INSERT`/`UPDATE` on `monthly_workout_summaries` | **No access** to detailed session/exercise/set rows and no direct writes to `monthly_workout_summaries` (note: no Owner page on Web queries these tables) |
| `service_role` | Full access (used by `scheduled-maintenance` Edge Function) | Full table access + **exclusive** `EXECUTE` on all `00002` maintenance routines |

---

## 2. Diagnostic Report Blockers & Fixes in `00022`

1. **Session lifecycle status (`in_progress`, `completed`, `abandoned`):**
   - Adds `public.workout_session_status` enum, `status` column (`DEFAULT 'in_progress'`), and `ended_at TIMESTAMPTZ`.
   - Backfills existing rows from `completed_at` and enforces a `CHECK` constraint so `completed_at` is non-null **iff** `status = 'completed'` and `ended_at` is non-null **iff** `status IN ('completed', 'abandoned')`. This preserves backward compatibility with `GymGenie-Web`'s `session.completed_at` checks.
2. **One active session per trainee / day:**
   - Reconciles any pre-existing duplicate `in_progress` rows per trainee (marking older ones `abandoned`), creates partial unique index `ux_workout_sessions_one_active_per_trainee ON public.workout_sessions (trainee_id) WHERE status = 'in_progress'`, and serializes `start_workout_session` with `pg_advisory_xact_lock(hashtext('workout_session:' || auth.uid()::text))`.
   - If an `in_progress` session from an **earlier UTC calendar day** exists when starting today's workout (`p_abandon_stale = true`), `start_workout_session` atomically finalizes it as `abandoned` (computing its partial exercise statuses and refreshing its monthly summary) before creating today's session. If an active session already exists **today**, it returns `outcome: 'active_session_exists'` with that canonical session.
3. **Immutable prescription snapshot (Web-compatible):**
   - Stores frozen prescription fields directly on `workout_sessions` (`plan_name_snapshot`, `day_name_snapshot`) and `workout_exercise_logs` (`exercise_name_snapshot`, `prescribed_sets`, `prescribed_repetitions`, `prescribed_rest_seconds`, `prescribed_notes`), with `ON DELETE SET NULL` FKs on `workout_plan_id`, `workout_day_id`, and `workout_plan_exercise_id`.
   - At `start_workout_session`, every exercise in the chosen `workout_day_id` is snapshotted into `workout_exercise_logs` immediately. Subsequent trainer edits or deletions on `workout_plans` / `workout_plan_exercises` never corrupt history, and `GymGenie-Web`'s existing `workout_exercise_logs` nested query works immediately.
4. **Unsafe `SECURITY DEFINER` grants on `cleanup_detailed_logs` and `run_daily_maintenance`:**
   - `REVOKE ALL ... FROM PUBLIC, anon, authenticated` and `GRANT EXECUTE ... TO service_role` on all 7 maintenance functions from `00002` (`cleanup_detailed_logs`, `run_daily_maintenance`, `generate_monthly_workout_summaries`, `generate_monthly_nutrition_summaries`, `process_subscription_expirations`, `cleanup_progress_photos`, `cleanup_year_end_summaries`).
   - Pins `SET search_path = pg_catalog, public` on all maintenance and RLS helper functions (`get_user_role`, `is_owner`, `is_trainer_of`), and adds an explicit runtime guard rejecting `request.jwt.claim.role IN ('anon', 'authenticated')`.
   - `supabase/functions/scheduled-maintenance/index.ts` already authenticates with `SUPABASE_SERVICE_ROLE_KEY`, so scheduled execution continues uninterrupted.
5. **Note on `trainer_assignments` `UNIQUE(trainee_id)` (Diagnostic Report §6):**
   - `00001` defines full `UNIQUE(trainee_id)` while `00005` adds partial `ux_trainer_assignments_active_trainee`. This is outside workout execution tables and is left out of `00022` to keep the migration narrowly scoped; run Diagnostic Report §12.2–12.3 & §15.4 before fixing trainer reassignment separately.

---

## 3. Idempotent Trainee RPCs

All three RPCs are `SECURITY DEFINER` with `SET search_path = pg_catalog, public`, derive identity exclusively from `auth.uid()`, require `public.is_active_user()` and `public.get_user_role(auth.uid()) = 'trainee'`, and record `p_request_id` in internal table `public.workout_mutation_requests` (inaccessible to `authenticated`).

1. **`public.start_workout_session(p_session_id, p_request_id, p_workout_plan_id, p_workout_day_id, p_started_at, p_abandon_stale) -> JSONB`**
   - Safe to repeat with the same `p_request_id` or `p_session_id` (`outcome: 'replayed'`).
   - Verifies `workout_plans.trainee_id = auth.uid()`, `workout_plans.is_active = true`, and `workout_days.workout_plan_id = p_workout_plan_id`.
   - Snapshots all `workout_plan_exercises` for `p_workout_day_id` into `workout_exercise_logs` ordered by `sort_order` (`0..N-1`).
2. **`public.log_workout_set(p_request_id, p_set_log_id, p_session_id, p_set_number, p_is_completed, p_exercise_log_id, p_sort_order, p_actual_repetitions, p_weight_kg) -> JSONB`**
   - Safe to repeat via `p_request_id` AND `ON CONFLICT (exercise_log_id, set_number) DO UPDATE`.
   - Resolves the exercise log by `p_exercise_log_id` **or** `(p_session_id, p_sort_order)` so offline-started workouts can queue set logs before `start_workout_session` has synced.
   - Validates `session.status = 'in_progress'`, `p_set_number BETWEEN 1 AND GREATEST(prescribed_sets, 1)`, `p_actual_repetitions BETWEEN 0 AND 500`, and `p_weight_kg BETWEEN 0 AND 1500`.
   - Always derives `target_repetitions` from `workout_exercise_logs.prescribed_repetitions` (never trusts client-supplied target reps).
   - Supports **Undo last set** by calling with `p_is_completed = false` and recomputes `workout_exercise_logs.status`.
3. **`public.finish_workout_session(p_request_id, p_session_id, p_final_status, p_ended_at) -> JSONB`**
   - Accepts `p_final_status IN ('completed', 'abandoned')`.
   - Safe to repeat when already in `p_final_status` (`outcome: 'replayed'`); rejects conflicting terminal transitions (`completed` ↔ `abandoned`).
   - Finalizes every exercise log (`completed` if `done_sets >= prescribed_sets > 0`, `skipped` if `done_sets = 0`, `incomplete` with `'Completed X of Y sets'` otherwise), sets `ended_at` and `completed_at`, and calls `refresh_trainee_monthly_workout_summary(...)` immediately.

---

## 4. Offline Queue & Duplicate-Free Sync

1. **Instant local UI:** The guided workout state machine (`GuidedWorkoutEngine`) and local Hive same-day snapshot continue driving the UI and deadline-based rest timer with zero network blocking.
2. **Persistent FIFO Outbox (`workout_sync_outbox` Hive box, scoped by `traineeId`):**
   - When the trainee taps **Start workout**, the app generates a client UUIDv4 `sessionId` and `requestId` and enqueues `start_session`.
   - On every **Complete set** or **Undo last set**, the app generates a UUIDv4 `requestId` (and deterministic/stored `setLogId` per `(sessionId, sortOrder, setNumber)`) and enqueues `log_set` using `p_sort_order` (no round-trip needed to learn server-generated `exercise_log_id`).
   - On workout completion or **End workout** confirmation, the app enqueues `finish_session(completed | abandoned)`.
3. **Sync worker:**
   - Single-flight mutex drains the outbox strictly in FIFO order whenever a mutation is enqueued, when `connectivity_plus` reports connectivity restored, and on app resume.
   - Network / `5xx` errors keep the item at the head of the queue with exponential backoff; permanent `4xx` errors (e.g., deactivated account) mark the entry failed and show a non-blocking sync notice.
   - Server-side `workout_mutation_requests(request_id)`, `workout_sessions(id)`, and `UNIQUE (exercise_log_id, set_number)` guarantee zero duplicates even if a response drops after commit.

---

## 5. Adherence, 30-Day Detail Retention, and Monthly Summaries

- **Adherence formula (aligned with Web `PerformanceReportsPage.tsx:66-82` & `00002`):**
  - Because every prescribed exercise of the day is snapshotted at session start, `assigned = completed + skipped + incomplete`.
  - `adherence_percentage = ROUND((completed_exercises / NULLIF(assigned, 0)) * 100, 2)`.
  - Only **finalized** sessions (`status IN ('completed', 'abandoned')`) are aggregated into `monthly_workout_summaries`, so opening a workout never temporarily drops adherence to 0%.
- **Live + Scheduled Summaries & Month-Boundary Fix:**
  - `finish_workout_session` updates the trainee's `(year, month)` row in `monthly_workout_summaries` immediately, so Web's **Monthly Adherence** chart updates right away instead of waiting for midnight maintenance.
  - `run_daily_maintenance()` is updated to refresh **both the prior UTC month and the current UTC month** before running `cleanup_detailed_logs()`.
  - `cleanup_detailed_logs()` only prunes sessions where `created_at < now() - interval '30 days'` **AND** `started_at < date_trunc('month', now() AT TIME ZONE 'UTC')` **AND** `status <> 'in_progress'`. This guarantees a 31-day calendar month never loses day-1 rows before its final summary is computed.

---

## 6. Product Decision Needed: Per-Set Reps & Weight vs. Completed Sets Only

`workout_set_logs` already has nullable `actual_repetitions` and `weight_kg`, and Web's `PerformanceReportsPage.tsx:75` already computes `totalReps += sl.actual_repetitions || sl.target_repetitions || 0`. Please choose one:

| Option | Trainee UX in Guided Flow | Data Stored in `workout_set_logs` | Trade-off |
| :--- | :--- | :--- | :--- |
| **Option A — Completed sets only** | Existing 1-tap **Complete set** button, zero inputs | `is_completed = true`, `actual_repetitions = prescribed_repetitions`, `weight_kg = NULL` | Fastest UX; Web shows sessions, adherence, sets, and target reps, but no weight progression or missed-rep tracking |
| **Option B (Recommended) — 1-tap default + optional quick reps/weight chips** | Same 1-tap **Complete set** button; compact optional chips pre-filled with target reps and last-used weight (remembered locally per exercise) | `actual_repetitions` (default = target, editable), `weight_kg` (optional, nullable) | Zero extra taps when trainee hits prescribed reps, while enabling real strength/weight tracking when desired |
| **Option C — Required reps & weight per set** | Must enter reps & weight before completing each set | Always populated | High friction mid-workout; not recommended |

---

## 7. Impact on `GymGenie-Web`

- **Immediate compatibility (zero breaking changes required to start seeing real data):**
  - `PerformanceReportsPage.tsx` and `MyTraineesPage.tsx` call `workoutService.getRecentWorkoutSessions(traineeId, 30)` and `workoutService.getMonthlySummaries(traineeId, year)`. Both use `SELECT` queries permitted by the hardened `trainer_select` RLS policies and read `workout_sessions`, `workout_exercise_logs`, `workout_set_logs`, and `monthly_workout_summaries` directly.
  - Sessions, adherence %, total sets, total reps, donut breakdown, monthly adherence bar chart, and the 30-day timeline will populate automatically as soon as mobile starts syncing.
  - No Owner page on Web queries `workout_sessions`, `workout_exercise_logs`, `workout_set_logs`, or `monthly_workout_summaries`, so removing Owner detail access has zero Web impact.
  - `workoutService.startSession`, `completeSession`, and `deleteSession` in `GymGenie-Web/src/services/workoutService.ts` are unused by any Web page today.
- **Recommended non-blocking Web follow-up polish (separate branch after approval):**
  1. Exclude `status === 'in_progress'` sessions from 30-day KPI aggregates (or show a distinct `In Progress` badge; today `PerformanceReportsPage.tsx:246` labels any `completed_at == null` session as `Incomplete` and `MyTraineesPage.tsx:495` labels abandoned sessions as `In Progress`).
  2. Display `el.exercise_name_snapshot` as fallback if `el.exercise?.name` is null, and show `completedSets / el.prescribed_sets` (plus `weight_kg` / `actual_repetitions` if Option B is chosen).

---

## 8. Staging Test Plan (Before Any Production Apply)

1. **Preflight read-only audit:** Run `docs/stage-2-production-diagnostic-report.md` §12.1–12.6 and §15.4 on the isolated staging/restore target to record baseline columns, grants, policies, and duplicate counts.
2. **Apply `00022_workout_tracking_security_and_rpcs.sql` twice** on staging to confirm full re-runnability without errors.
3. **Negative authorization matrix (via PostgREST JWTs):**
   - `anon`: `SELECT` on all 4 tables returns empty/denied; `RPC cleanup_detailed_logs`, `run_daily_maintenance`, `start_workout_session` fail with `42501`.
   - `owner`: `SELECT` on `workout_sessions`, `workout_exercise_logs`, `workout_set_logs` returns 0 rows; `INSERT`/`UPDATE` on `monthly_workout_summaries` denied.
   - `trainer`: `SELECT` returns only currently assigned trainees' rows; `start_workout_session` / `log_workout_set` / `finish_workout_session` fail with `42501`.
   - Inactive `trainee` (`is_active = false`): all `SELECT`s return 0 rows and all 3 RPCs fail with `42501`.
   - Active `trainee`: direct `INSERT`/`UPDATE`/`DELETE` on `workout_sessions`, `workout_exercise_logs`, `workout_set_logs` fail with permission denied; cannot start another trainee's plan or log sets on another trainee's session.
4. **Functional & concurrency tests:**
   - Start session twice with the same `p_request_id` → second call returns `outcome = 'replayed'` and creates only 1 row.
   - Start a second session with a new `p_request_id` on the same day → returns `outcome = 'active_session_exists'`.
   - Start a new session when an `in_progress` session exists from yesterday → yesterday's session auto-transitions to `abandoned` and today's session is `created`.
   - Log set with `set_number = 0` or `set_number = prescribed_sets + 1` → rejected (`22023`).
   - Log set 1 (`is_completed = true`), undo set 1 (`is_completed = false`), re-log set 1 (`is_completed = true`) → single row in `workout_set_logs`, no duplicates.
   - Edit/delete a `workout_plan_exercises` row mid-session → `workout_exercise_logs` snapshot remains intact.
   - Finish session as `completed` → `completed_at` and `ended_at` set, `monthly_workout_summaries` immediately updated; subsequent `log_workout_set` or `finish_workout_session(..., 'abandoned')` rejected (`22023`); replay of `finish_workout_session(..., 'completed')` returns `outcome = 'replayed'`.
5. **Retention & Web verification:**
   - Call `run_daily_maintenance()` with `service_role` on staging with a 35-day-old prior-month session and a 30.5-day-old current-month session (if testing on day 31): confirm prior-month summary is written BEFORE pruning, current-month session is preserved, and `workout_mutation_requests` > 30 days are pruned.
   - Open `GymGenie-Web` as the assigned Trainer → verify `PerformanceReportsPage` and `MyTraineesPage` display the recorded sessions, adherence %, sets, reps, monthly bar chart, and detailed log.
6. **Rollback dry-run:** Run `00022_rollback.sql` on staging and verify all recorded workout rows remain intact and `cleanup_detailed_logs` / `run_daily_maintenance` remain blocked for `anon`/`authenticated`.
