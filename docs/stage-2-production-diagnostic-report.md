# GymGenie Stage 2 — Supabase Production Read-Only Diagnostic

**Assessment date:** 2026-11-03  
**Supabase project reference supplied by the requester:** `vtnbgglioywcfedfskai`  
**Assessment status:** Production diagnostic **partially completed from requester-supplied query findings**; this session did not connect to Production.  
**Classification key:** **VERIFIED** = confirmed directly from Production; **LOCAL ONLY** = confirmed in local repository artifacts; **UNVERIFIED** = not established; **BLOCKER** = must be resolved before Production integration.

## 1. Executive Summary

**BLOCKER — Production access was not available in this session.** No Supabase connector was exposed and the `supabase` CLI was not installed (`Get-Command supabase` returned no command). No PostgreSQL connection was established, no credentials were inspected or printed, and no SQL, RPC, or live Supabase request was executed. The requester has since supplied summarized results from actual read-only Production queries; those are labeled **VERIFIED — supplied evidence** below. Raw result files were not attached, so scope and exact outputs cannot be independently checked here.

**LOCAL ONLY — The checked-in backend sources conflict about workout execution schema.** Migration `00001_initial_schema.sql` defines a simpler session schema without lifecycle status or prescription snapshots. The database reference describes a different schema with lifecycle state and additional exercise/set fields. Later local migrations do not add the documented workout session lifecycle or session RPCs.

**BLOCKER — Local authorization source conflicts with the stated privacy requirement.** The initial migration grants the Owner policies to select all detailed sessions and exercise/set logs. It also gives Trainees direct insert/update/delete policies over execution rows. This is only local migration evidence; deployed policies and grants remain unknown.

**LOCAL ONLY — Trainer reassignment appears incompatible with the initial full unique constraint.** Migration 00005 adds a partial unique index for active assignments but does not remove the earlier `UNIQUE(trainee_id)`. Its reassignment function deactivates an old row and inserts a new one, which the full unique constraint would reject after an assignment row already exists.

**LOCAL ONLY — Retention source deserves a data-loss review.** The local daily routine calls summary generation before pruning, but the workout summary generator defaults to the current month while the pruner deletes sessions older than 30 days. A daily run can therefore delete prior-month detail without first generating that prior month’s summary. Whether this code is deployed or scheduled is unknown.

**VERIFIED — supplied evidence:** Production exposes `cleanup_detailed_logs` and `run_daily_maintenance` as SECURITY DEFINER functions callable by `anon` and `authenticated`, and the requester reports an inconsistency between authenticated table grants and RLS policies. The function bodies, exact affected tables/privileges, and schedule are still unknown. Treat callable maintenance as a **HIGH, potentially CRITICAL** authorization issue until the function bodies and effective grants are reviewed.

The Mobile production repository intentionally blocks all workout-session operations with `WorkoutBackendUnavailable`; no session Supabase persistence is currently wired. Do not enable integration until Production schema, RLS, table privileges, routine privileges, retention scheduling, and recovery controls are inspected and the local contract conflicts are resolved.

## 2. Evidence and Inspection Method

### Production access and supplied evidence

- **UNVERIFIED:** The project reference is user-supplied; it was not checked against a live project during this session.
- **VERIFIED — supplied evidence:** The requester reports direct Production query results confirming: `trainer_assignments` has full `UNIQUE (trainee_id)`; `workout_sessions` has no explicit lifecycle status or abandoned timestamp; there is no active-session uniqueness constraint; no exercise/set snapshot table and no unique `(exercise_log_id, set_number)` constraint were found; authenticated grants and RLS policies are inconsistent; and `cleanup_detailed_logs` plus `run_daily_maintenance` are `SECURITY DEFINER` and executable by `anon` and `authenticated`.
- **UNVERIFIED:** No raw catalog result or query output was supplied for independent verification. The reported facts are limited to the statements above; no counts, function definitions, scheduled-job data, enum values, view definitions, detailed FK list, or backup evidence were supplied.
- **UNVERIFIED:** No Production catalog, row, role privilege, function, trigger, cron, backup, or PITR query was run by this session.
- The Supabase CLI was not found in PATH. No configured read-only Supabase connector appeared among the available tools.
- No Production operation occurred from this session. In particular, no RPC was called and no data or schema was changed.

### Local artifacts reviewed

- Mobile: `docs/mobile-backend-compatibility.md`, `lib/features/trainee/domain/workout_session_models.dart`, `lib/features/trainee/data/workout_session_repository.dart`, `lib/features/trainee/presentation/providers/workout_execution_controller.dart`, and workout execution/history UI code.
- Backend sibling repository: `D:\projects\GymGenie\GymGenie-Supabase\supabase\migrations\00001_initial_schema.sql` through `00018_chat_management_deletion_and_blocking.sql`, `supabase/schema.sql`, `documentation/supabase-complete-database-reference.md`, `documentation/supabase-rls-policies-reference.md`, and `documentation/data-retention-policy.md`.
- The mobile compatibility document itself states that no live project was queried and describes sibling-repository findings as local source only.

All backend conclusions below are **LOCAL ONLY** unless explicitly marked **VERIFIED — supplied evidence**. Local migrations and documents are not evidence of the deployed Production database.

## 3. Production Schema Findings

**VERIFIED — supplied evidence:** `workout_sessions` lacks an explicit lifecycle status and abandoned timestamp; no active-session uniqueness constraint was found; no exercise/set snapshot table was found; and no unique set-number constraint on `(exercise_log_id, set_number)` was found. The complete deployed columns, types, defaults, keys, FKs, checks, indexes, RLS flags, and existing row compatibility remain **UNVERIFIED** because result rows were not supplied.

**LOCAL ONLY:** The artifacts disagree as follows. The table names and fields shown in the migration column describe `00001_initial_schema.sql`; the second local description is from the consolidated database reference. The differences are unresolved locally and must not be used to guess Production state.

| Area | Initial migration `00001` | Consolidated database reference | Production |
|---|---|---|---|
| `trainer_assignments` | `id UUID PK`, `trainer_id UUID NOT NULL FK profiles`, `trainee_id UUID NOT NULL FK profiles`, `assigned_at TIMESTAMPTZ NOT NULL DEFAULT now()`, `assigned_by UUID NULL FK profiles`, `is_active BOOLEAN NOT NULL DEFAULT true`, full `UNIQUE(trainee_id)` | Same identity fields but documents `assigned_by` as NOT NULL and both a partial active unique index and ordinary `idx_trainer_assignments_active` | **VERIFIED — supplied:** full `UNIQUE(trainee_id)`. Other columns and indexes **UNVERIFIED** |
| `workout_plans` | `id UUID PK`, `trainee_id UUID NOT NULL FK profiles ON DELETE CASCADE`, `trainer_id UUID NOT NULL FK profiles`, `name TEXT NOT NULL`, `duration_type TEXT NOT NULL CHECK weekly/monthly`, `is_active BOOLEAN NOT NULL DEFAULT true`, nullable `start_date DATE`, `end_date DATE`, `created_at/updated_at TIMESTAMPTZ NOT NULL DEFAULT now()` | Substantially the same named fields and types | **UNVERIFIED** |
| `workout_days` | `id UUID PK`, `workout_plan_id UUID NOT NULL FK cascade`, `day_of_week INTEGER NOT NULL CHECK 0..6`, nullable `name TEXT`, `sort_order INTEGER NOT NULL DEFAULT 0`, `created_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `day_number INTEGER NOT NULL CHECK 1..7`, required name, `created_at`, `updated_at`; no `day_of_week` or `sort_order` documented | **UNVERIFIED** |
| `workout_plan_exercises` | `id UUID PK`, `workout_day_id UUID NOT NULL FK cascade`, `exercise_id UUID NOT NULL FK exercises`, `sets INTEGER NOT NULL DEFAULT 3`, `repetitions INTEGER NOT NULL DEFAULT 10`, `sort_order INTEGER NOT NULL DEFAULT 0`, nullable `notes TEXT`, `created_at TIMESTAMPTZ NOT NULL DEFAULT now()` | `order_in_day`, `target_sets`, `target_repetitions`, `target_rest_seconds DEFAULT 120`, nullable notes; the doc does not match migration column names and describes rest seconds absent from migration | **UNVERIFIED** |
| `workout_sessions` | `id UUID PK`, `trainee_id UUID NOT NULL FK profiles ON DELETE CASCADE`, `workout_plan_id UUID NOT NULL FK plans`, nullable `workout_day_id UUID FK days`, `started_at TIMESTAMPTZ NOT NULL DEFAULT now()`, nullable `completed_at TIMESTAMPTZ`, `created_at TIMESTAMPTZ NOT NULL DEFAULT now()`; no status or end/abandon state | nullable plan/day FKs with `ON DELETE SET NULL`, `started_at`, nullable `ended_at`, `status TEXT NOT NULL DEFAULT 'in_progress' CHECK in_progress/completed/abandoned`, nullable notes, `created_at` | **VERIFIED — supplied:** no explicit lifecycle status or abandoned timestamp; no active-session unique constraint. Other fields **UNVERIFIED** |
| `workout_exercise_logs` | `id UUID PK`, `session_id UUID NOT NULL FK sessions ON DELETE CASCADE`, `exercise_id UUID NOT NULL FK exercises`, nullable `workout_plan_exercise_id UUID FK`, `status exercise_status NOT NULL DEFAULT completed`, nullable `skip_reason`, nullable `incomplete_reason`, `sort_order INTEGER NOT NULL DEFAULT 0`, `created_at` | no `workout_plan_exercise_id` shown; `reason_incomplete` spelling differs; `order_in_session`; status and timestamps | **VERIFIED — supplied:** no exercise/set snapshot table found. Detailed log columns **UNVERIFIED** |
| `workout_set_logs` | `id UUID PK`, `exercise_log_id UUID NOT NULL FK logs ON DELETE CASCADE`, `set_number INTEGER NOT NULL`, `target_repetitions INTEGER NOT NULL`, nullable actual reps and `weight_kg DECIMAL(6,2)`, `is_completed BOOLEAN NOT NULL DEFAULT false`, `created_at` | nullable target reps, nullable actual reps/weight, `is_completed DEFAULT true`, nullable `rest_seconds_taken`; no matching non-null prescribed set count/order snapshot | **VERIFIED — supplied:** no unique `(exercise_log_id, set_number)` constraint and no snapshot table found. Other columns **UNVERIFIED** |

### Constraint and ordering implications in local sources

- **LOCAL ONLY:** `00001` adds indexes for plan/session foreign-key lookup but no unique active-session index, request idempotency constraint, unique exercise-log-per-prescription constraint, or unique `(exercise_log_id, set_number)` constraint.
- **LOCAL ONLY:** The `00001` foreign keys do not prove that a session’s `trainee_id` owns its referenced `workout_plan_id`, or that `workout_day_id` belongs to that plan. Likewise, the optional `workout_plan_exercise_id` is not constrained to the session’s day/plan.
- **LOCAL ONLY:** No immutable session prescription snapshot table or snapshot columns are defined in the initial migration. A live FK to a plan exercise is not an immutable snapshot.
- **LOCAL ONLY:** Initial migration enables RLS on the listed tables but does not issue `FORCE ROW LEVEL SECURITY` for them. Production RLS state is **UNVERIFIED**.
- The later migration search through `00018` found no migration altering the workout-session table to add the documented lifecycle fields and no workout start/set/status/complete/abandon RPC implementation. Production may differ; this is not direct Production evidence.

## 4. RLS Policies and Grants

### Production status

Deployed policies, role grants, inherited/effective privileges, and RLS flags were not independently inspected in this session.

**VERIFIED — supplied evidence:** The requester reports inconsistencies between Production authenticated table grants and RLS policies. The exact tables, privileges, and policy expressions were not included, so their direction and affected operations are **UNVERIFIED**. No attempt was made to reconstruct missing details.

### Local policy source and risks

**LOCAL ONLY:** `00001_initial_schema.sql` enables RLS on `workout_sessions`, `workout_exercise_logs`, and `workout_set_logs` and defines policies that:

- Let Trainees select/insert/update/delete their own session rows and exercise/set logs based on `auth.uid()` relationship checks.
- Let Trainers select execution records for trainees accepted by `public.is_trainer_of(auth.uid(), trainee_id)`.
- Let Owners select all detailed session rows and all exercise/set logs using `public.is_owner(auth.uid())`.
- Do not prevent direct deletion of a Trainee’s own records in these local policies.

| Principal as represented by policies | Local `00001` policy behavior | Production status |
|---|---|---|
| `anon` | No anon-specific policy identified for the execution tables in the inspected initial migration; effective grants and any later policy are unknown | **UNVERIFIED** |
| Trainee (`authenticated`) | Own-row select/insert/update/delete policies on sessions and logs, based on caller UUID joins | **UNVERIFIED** |
| Trainer (`authenticated`) | Select policies for sessions/logs where `is_trainer_of(auth.uid(), trainee_id)` succeeds | **UNVERIFIED** |
| Owner (`authenticated`) | Select-all policies on sessions and exercise/set logs | **UNVERIFIED; conflicts with product privacy requirement** |
| `service_role` | Not established by these RLS policies; role-level bypass and grants need catalog inspection | **UNVERIFIED** |

This local policy design conflicts with the requested product boundary that Owners have no direct access to detailed individual performance. Policy expressions alone do not prove access is possible or impossible; table grants and the deployed policy set must be checked together. The inspected migrations do not explicitly grant/revoke session-table privileges, so effective grants must not be inferred from the policies or from missing grant statements. Direct Trainee DML would bypass a controlled session lifecycle if effective table grants permit it.

**BLOCKER:** Before integration, verify Production policies and effective grants for `anon`, `authenticated`, and `service_role` on all seven tables. The desired boundary is: Trainee reads/mutates only own permitted session data while active; Trainer can read detailed performance only for currently assigned trainees and cannot mutate it; Owner receives no detail-row access; anon denied. Do not rely on RLS alone if role grants expose a broad operation.

## 5. Function and Trigger Audit

### Production status

**VERIFIED:** None. Deployed signatures, owners, security mode, `search_path`, ACLs, and trigger attachments are unknown.

**VERIFIED — supplied evidence:** `cleanup_detailed_logs` and `run_daily_maintenance` are reported as `SECURITY DEFINER` and executable by both `anon` and `authenticated`. Whether `service_role` can execute them was not supplied. Their Production bodies, owners, function `search_path`/configuration, exact grants, and authorization checks are **UNVERIFIED**.

**Severity: HIGH pending body review; potentially CRITICAL.** `SECURITY DEFINER` means a function runs with its owner’s privileges. If either Production body performs retention deletion, profile/subscription updates, or other privileged work without a caller authorization gate, an unauthenticated caller with `anon` EXECUTE could trigger those operations; `authenticated` can also invoke it. The local migration body for `cleanup_detailed_logs` deletes records and the local `run_daily_maintenance` calls it, but that is **LOCAL ONLY** and does not establish Production implementation. Do not invoke either function while reviewing.

### Local findings

- **LOCAL ONLY:** Search of migrations `00001`–`00018` found no workout lifecycle RPC for starting, resuming, logging a set, changing exercise status, completing, abandoning, or loading history. The Mobile interface requires all of these operations.
- **LOCAL ONLY:** `00001` defines `public.is_trainer_of(...)` as a `SECURITY DEFINER` helper. The exact deployed owner, effective ACL, and definition are **UNVERIFIED**.
- **LOCAL ONLY:** `00002_automation_and_retention.sql` defines `generate_monthly_workout_summaries(integer, integer)`, `cleanup_detailed_logs()`, and `run_daily_maintenance()` as `SECURITY DEFINER`. The migration does not establish the Production owner or current execute grants.
- **LOCAL ONLY:** `run_daily_maintenance()` orders subscription processing, monthly summary generation, detailed-data pruning, photo rotation, then prior-year summary pruning. It calls summary functions before cleanup in the same function body. Whether a deployed transaction invocation rolls back all preceding work on failure, and how the external scheduler reports/retries failures, were not verified.
- **LOCAL ONLY:** Local SQL migrations include policies and helper routines; a targeted search found no workout-specific trigger implementing lifecycle, snapshot, or data-integrity rules. Trigger attachments and all Production triggers remain **UNVERIFIED**.
- **LOCAL ONLY:** The maintenance Edge Function `supabase/functions/scheduled-maintenance/index.ts` calls `supabase.rpc('run_daily_maintenance')`; this does not establish a deployed function, secure scheduler, or Production cron schedule.

**BLOCKER:** Review every deployed `SECURITY DEFINER` routine for `auth.uid()` derivation, authorization before data access, fixed safe `search_path`, minimum privileges, explicit grants/revokes, and absence of caller-controlled trainee identity. No existing local routine satisfies the Mobile session-operation contract because none was found.

## 6. Trainer Assignment Integrity

**VERIFIED — supplied evidence:** Production has full `UNIQUE (trainee_id)` on `trainer_assignments`, which can prevent a new assignment row from being inserted after a historical row exists. The actual reassignment RPC behavior and any workaround are **UNVERIFIED**. Active/inactive row counts, trainees with history, and duplicate-active count were not supplied.

**LOCAL ONLY:** Migration 00001 creates `UNIQUE(trainee_id)` across all assignment rows. Migration 00005 adds `ux_trainer_assignments_active_trainee` on `trainee_id WHERE is_active = true`, but the migration search found no `DROP CONSTRAINT` removing the original full unique constraint. The 00005 `assign_trainer_to_trainee` function deactivates the active row and inserts a new row. Under both constraints, the insert still conflicts with the trainee’s existing inactive row. This undermines reassignment and retention of inactive assignment history in the local migration sequence.

No duplicate-active assignment query was executed against Production. Use the SELECT diagnostics in §12 after confirming table presence. **BLOCKER:** inspect deployed constraints/indexes and test the exact reassignment behavior in an isolated restore or approved non-production environment before a Production change.

## 7. Retention and Scheduled Jobs

### Production status

**VERIFIED:** No Production job definition, run history, summary records, deleted-row counts, or backup retention was inspected.

### Local retention behavior

- **LOCAL ONLY:** `cleanup_detailed_logs()` deletes messages older than 30 days, meal logs older than 30 days, and workout sessions with `created_at < now() - interval '30 days'`. Session deletion cascades to exercise and set logs under the initial migration FKs. The routine does not filter by session status, so abandoned sessions are also within its deletion scope.
- **LOCAL ONLY:** `run_daily_maintenance()` calls monthly summary generation before pruning. However, `generate_monthly_workout_summaries()` defaults to the *current* year and month. On a daily run it aggregates only sessions whose `started_at` falls in that current month, while cleanup deletes any session older than 30 rolling days. Consequently, prior-month sessions can cross the 30-day cutoff before the generator processes that prior month. This is a local logic risk, not proof of Production data loss.
- **LOCAL ONLY:** `data-retention-policy.md` describes a daily 00:05 UTC `pg_cron` schedule or a Vercel/Edge Function schedule as setup options. The migration search found no `cron.schedule(...)` statement. The Edge Function exists locally, but external scheduling is not established by source.
- If summary generation raises an error inside a single PostgreSQL function call, the normal PostgreSQL statement transaction should roll back that call’s database work; this is a database behavior inference, not verified Production operational behavior. A scheduler’s retry/logging policy and any independently committed execution path are unknown.
- The documented policy retains detailed workout records for 30 rolling days only and summary records through the calendar year. This retention policy is local documentation, not verified user/product approval or deployed behavior.

**BLOCKER:** Verify Production job schedule, active flag, command, timezone, run history and failures; verify summary coverage around month boundaries; verify whether abandoned history is expected to be deleted after 30 days. Do not change the retention period in this diagnostic.

## 8. Local Sources Versus Production

| Area | Local source expectation | Actual Production state | Difference / risk |
|---|---|---|---|
| Core workout table definitions | `00001` definitions above; docs disagree on day/order/status/snapshot-related fields | **UNVERIFIED** | **BLOCKER:** integration may use nonexistent or differently typed columns |
| Session lifecycle | Initial migration has `completed_at` but no status/abandoned state; reference documents `status` and `ended_at` | **UNVERIFIED** | Cannot safely transition or parse sessions from local sources alone |
| Active-session uniqueness | No unique active session constraint/index in `00001` | **UNVERIFIED** | Concurrent starts can create duplicate sessions unless Production has a later rule |
| Prescription snapshots | No snapshot schema in initial migration; reference says plans/sessions but does not specify immutable prescription rows | **UNVERIFIED** | Trainer edits may alter session meaning/history |
| Idempotency | No request id column/constraint or workout RPC in local migrations | **UNVERIFIED** | Client retry IDs alone cannot guarantee server-side idempotency |
| RLS and grants | Initial migration permits Owner detail reads and Trainee direct CRUD; later migrations globally harden grants but local exact final grants require reading all relevant ACL changes | **UNVERIFIED** | Owner privacy and direct DML are blockers to resolve from deployed policy+privilege evidence |
| Assignment uniqueness | Full unique plus partial active unique; no removal found | **UNVERIFIED** | Reassignment insert appears to conflict with historical row |
| Retention | 30-day session delete; summary maintenance logic described; local schedule example only | **UNVERIFIED** | Detail-loss risk and no proof of scheduled job |
| Routine security | Local `SECURITY DEFINER` routines exist; deployed owner/ACL/search_path not inspected | **UNVERIFIED** | Potential privilege escalation if deployed definitions/grants are unsafe |
| Backups / PITR | No local source can establish service plan, enabled status, or recovery window | **UNVERIFIED** | Cannot establish recovery readiness |

## 9. Mobile-to-Backend Contract

### Current implementation boundary

**LOCAL ONLY:** `WorkoutSessionRepository` exposes `findActiveSession`, `startSession`, `saveSet`, `setExerciseStatus`, `completeSession`, `abandonSession`, and `sessionHistory`. The production provider returns `BackendBlockedWorkoutSessionRepository`; each operation throws `WorkoutBackendUnavailable`. This is an intentional no-fake-success boundary. The controller passes request IDs for start and mutations. Local Hive persists start/mutation IDs for retry and stores rest-timer deadlines; Hive state does not provide server authorization or idempotency.

The backend must derive trainee identity from the verified authenticated request (`auth.uid()`), and must reject inactive accounts. A client-supplied trainee ID must not authorize access. No Supabase request should be added until the deployed contract is reviewed.

| Operation | Mobile inputs today / intended RPC input | Expected response | Server checks and transactional needs | Status |
|---|---|---|---|---|
| Start workout | Client request UUID; selected `planId` and `dayId` (current domain object also carries plan/day names and exercise prescriptions, which must not be trusted as authority) | `created` or `activeSessionExists` plus canonical session and immutable prescription snapshot | Derive trainee from `auth.uid()`; require active account and plan/day ownership; atomically serialize per trainee, check existing active session, insert session+snapshots, persist idempotency result | **BLOCKER — no backend implementation found** |
| Resume active | No arbitrary trainee identifier; authenticated caller context | Existing in-progress session and all snapshots/logs, or no session | Scope by caller; return at most caller’s active session; only one active session per trainee | **BLOCKER** |
| Load detail/snapshots | Session ID | Canonical session state, prescribed snapshot values, exercise status and set logs | Verify ownership; immutable snapshot from start time; reject other trainee IDs/records | **BLOCKER** |
| Record exercise status | Request UUID, session ID, snapshot exercise ID, status, optional reason | Updated canonical session/exercise | Verify owner, active session, exercise belongs to snapshot/session; incomplete needs trimmed non-empty reason; skipped reason optional; idempotent write and no edits after terminal state | **BLOCKER** |
| Record set | Request UUID, session ID, snapshot exercise ID, set number, actual reps, optional weight, completed flag | Updated set/session | Verify owner and in-progress state; derive prescribed reps from snapshot, never trust submitted target; positive and in-range set number; unique `(exercise snapshot, set number)`; idempotent upsert | **BLOCKER** |
| Complete | Request UUID and session ID | Terminal session with `completed` and end timestamp | Verify ownership and active status; require every prescribed exercise to be resolved and completed exercises to have all prescribed valid sets; atomic transition; terminal state immutable | **BLOCKER** |
| Abandon | Request UUID and session ID | Terminal session with `abandoned` and end timestamp; performance preserved | Verify ownership and active status; atomic transition; retain logs subject to an explicit retention policy; terminal state immutable | **BLOCKER** |
| History | Authenticated caller, optional paging/time filters | Caller’s canonical session history and detailed logs permitted by privacy policy | Scope to caller; disclose only intended retention window and owner/trainer rules; stable ordering and paging | **BLOCKER** |

All write operations need transaction boundaries. Start must be atomic and concurrency-safe. Each write must be retry-safe using a persisted client request UUID plus a unique server-side idempotency record/constraint keyed to caller and operation. A network timeout should retry the same request UUID; the server should return the original result. Mutation idempotency key retention must exceed the client retry window. The current local UUID persistence is a client-side prerequisite only.

## 10. Security and Data Integrity Risks

1. **BLOCKER — No Production authorization evidence.** Owner detail access, cross-trainee reads/writes, inactive-account behavior, and anon access remain unknown.
2. **BLOCKER — Local Owner access contradicts the stated privacy rule.** Initial migration grants Owner select policies on sessions/exercise/set rows.
3. **BLOCKER — Local policies include Trainee direct DML, including deletion.** Effective table grants are not established by the inspected migration snippets. If granted, this permits bypassing a controlled lifecycle and deletion of history; verify grants and narrow the deployed API before integration.
4. **BLOCKER — Local schema lacks or disagrees on lifecycle/snapshots/idempotency constraints.** UI/model validation is not a database integrity boundary.
5. **BLOCKER — Local assignment constraints conflict.** The full unique key appears to prevent reassignments from appending history.
6. **BLOCKER — Local retention may prune prior-month details before a matching monthly summary exists.** The deployed schedule and operational outcome are unknown.
7. **UNVERIFIED — Production `SECURITY DEFINER` routines.** Need signature, owner, ACL, `search_path`, and authorization inspection.
8. **UNVERIFIED — Data compatibility.** Existing session/log statuses, duplicate active sessions, duplicate set numbers, orphan/cross-linked plan/day/exercise references, and incomplete reasons were not queried.

## 11. Backup and Recovery Assessment

- **Recent backup:** **UNVERIFIED.** No Supabase dashboard or backup metadata access was available.
- **PITR enabled and recovery window:** **UNVERIFIED.** Not exposed by local source; no dashboard inspection occurred.
- **Restore/recovery test:** **UNVERIFIED.** No restore was initiated.
- **Isolated database restore for SQL tests:** **UNVERIFIED / BLOCKER** before a production migration; user has stated there is no staging project, so an isolated verified restore or another approved safe test target must be arranged without changing the live database.
- **Rollback/forward fix:** **UNVERIFIED** for Production. Local rollback files do not prove that deployed data or current schema can be restored. For a future production migration, require a verified backup/PITR recovery point, forward-fix plan, and pre/post checks. Do not assume destructive rollback is safe after writes begin.

## 12. Read-Only SQL Diagnostics for Authorized Manual Review

**No SQL query was executed in this diagnostic.** The following are exact proposed `SELECT`-only catalog/data diagnostics for a database operator with approved read-only access. Run the catalog checks first. Run data queries only after confirming the corresponding deployed columns. These queries do not write data, but catalog/data outputs may contain internal identifiers and should be handled as production information.

### 12.1 Columns and table presence

```sql
SELECT table_schema, table_name, ordinal_position, column_name, data_type,
       udt_name, is_nullable, column_default
FROM information_schema.columns
WHERE table_schema = 'public'
  AND table_name = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY table_name, ordinal_position;
```

### 12.2 Constraints, foreign keys, unique/check definitions

```sql
SELECT tbl.relname AS table_name, con.conname, con.contype,
       pg_get_constraintdef(con.oid, true) AS definition
FROM pg_constraint con
JOIN pg_class tbl ON tbl.oid = con.conrelid
JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
WHERE ns.nspname = 'public'
  AND tbl.relname = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY tbl.relname, con.contype, con.conname;
```

### 12.3 Indexes and active-assignment uniqueness

```sql
SELECT schemaname, tablename, indexname, indexdef
FROM pg_indexes
WHERE schemaname = 'public'
  AND tablename = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY tablename, indexname;
```

### 12.4 RLS enabled/forced and deployed policies

```sql
SELECT n.nspname AS schema_name, c.relname AS table_name,
       c.relrowsecurity AS rls_enabled,
       c.relforcerowsecurity AS rls_forced
FROM pg_class c
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE n.nspname = 'public'
  AND c.relkind IN ('r', 'p')
  AND c.relname = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY c.relname;
```

```sql
SELECT schemaname, tablename, policyname, permissive, roles,
       cmd, qual, with_check
FROM pg_policies
WHERE schemaname = 'public'
  AND tablename = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY tablename, policyname;
```

### 12.5 Effective table privileges

```sql
WITH target_tables(table_name) AS (
  SELECT unnest(ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
), target_roles(role_name) AS (
  SELECT unnest(ARRAY['anon', 'authenticated', 'service_role'])
)
SELECT t.table_name, r.role_name,
       has_table_privilege(r.role_name, format('public.%I', t.table_name), 'SELECT') AS can_select,
       has_table_privilege(r.role_name, format('public.%I', t.table_name), 'INSERT') AS can_insert,
       has_table_privilege(r.role_name, format('public.%I', t.table_name), 'UPDATE') AS can_update,
       has_table_privilege(r.role_name, format('public.%I', t.table_name), 'DELETE') AS can_delete
FROM target_tables t CROSS JOIN target_roles r
ORDER BY t.table_name, r.role_name;
```

### 12.6 Relevant routine signatures, security mode, owner and execute rights

```sql
SELECT n.nspname AS schema_name, p.proname AS routine_name,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_get_function_result(p.oid) AS result_type,
       p.prosecdef AS security_definer,
       pg_get_userbyid(p.proowner) AS owner_name,
       p.proconfig AS function_settings,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_can_execute,
       has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role_can_execute
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname = ANY (ARRAY[
    'is_trainer_of', 'generate_monthly_workout_summaries',
    'cleanup_detailed_logs', 'run_daily_maintenance',
    'start_workout_session', 'record_workout_set',
    'set_workout_exercise_status', 'complete_workout_session',
    'abandon_workout_session'
  ])
ORDER BY p.proname, identity_arguments;
```

### 12.7 Relevant triggers

```sql
SELECT n.nspname AS schema_name, c.relname AS table_name,
       t.tgname AS trigger_name, pg_get_triggerdef(t.oid, true) AS definition
FROM pg_trigger t
JOIN pg_class c ON c.oid = t.tgrelid
JOIN pg_namespace n ON n.oid = c.relnamespace
WHERE NOT t.tgisinternal
  AND n.nspname = 'public'
  AND c.relname = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY c.relname, t.tgname;
```

### 12.8 Assignment duplicates and workout state counts

```sql
SELECT trainee_id, count(*) AS active_assignment_count
FROM public.trainer_assignments
WHERE is_active IS TRUE
GROUP BY trainee_id
HAVING count(*) > 1
ORDER BY active_assignment_count DESC;
```

Run only if the deployed `workout_sessions.status` column exists:

```sql
SELECT status, count(*) AS session_count
FROM public.workout_sessions
GROUP BY status
ORDER BY status;
```

Run only if the deployed lifecycle columns exist:

```sql
SELECT count(*) AS active_sessions,
       count(DISTINCT trainee_id) AS trainees_with_active_sessions
FROM public.workout_sessions
WHERE status = 'in_progress';
```

Run only if Production has the named relationship columns (`workout_plan_id`, `workout_day_id`, `trainee_id`):

```sql
SELECT ws.id AS session_id, ws.trainee_id,
       ws.workout_plan_id, wp.trainee_id AS plan_trainee_id
FROM public.workout_sessions ws
JOIN public.workout_plans wp ON wp.id = ws.workout_plan_id
WHERE ws.trainee_id <> wp.trainee_id;
```

```sql
SELECT ws.id AS session_id, ws.workout_plan_id,
       ws.workout_day_id, wd.workout_plan_id AS day_plan_id
FROM public.workout_sessions ws
JOIN public.workout_days wd ON wd.id = ws.workout_day_id
WHERE ws.workout_plan_id <> wd.workout_plan_id;
```

Run only if `workout_plan_exercise_id` is present on exercise logs and the plan exercise has `workout_day_id`:

```sql
SELECT wel.id AS exercise_log_id, wel.session_id,
       ws.workout_plan_id AS session_plan_id,
       ws.workout_day_id AS session_day_id,
       wpe.workout_day_id AS prescribed_day_id
FROM public.workout_exercise_logs wel
JOIN public.workout_sessions ws ON ws.id = wel.session_id
JOIN public.workout_plan_exercises wpe ON wpe.id = wel.workout_plan_exercise_id
WHERE ws.workout_day_id <> wpe.workout_day_id;
```

Run only if `set_number` exists:

```sql
SELECT exercise_log_id, set_number, count(*) AS duplicate_count
FROM public.workout_set_logs
GROUP BY exercise_log_id, set_number
HAVING count(*) > 1
ORDER BY duplicate_count DESC;
```

Run only if `status` and `incomplete_reason` exist; change the reason column to the deployed spelling if catalog inspection shows otherwise:

```sql
SELECT count(*) AS incomplete_without_reason
FROM public.workout_exercise_logs
WHERE status = 'incomplete'
  AND nullif(btrim(incomplete_reason), '') IS NULL;
```

### 12.9 Maintenance schedule and run history

First check whether the optional catalog views exist:

```sql
SELECT to_regclass('cron.job') AS cron_job_view,
       to_regclass('cron.job_run_details') AS cron_job_run_details_view;
```

Only if the returned relation exists and the role is permitted to read it:

```sql
SELECT jobid, schedule,
       CASE
         WHEN command ~* '(password|secret|token|api[_-]?key|apikey|service[_-]?role|authorization|bearer|jwt)'
           THEN '[REDACTED: credential-like marker in command]'
         ELSE command
       END AS command_review,
       active
FROM cron.job
WHERE command ILIKE '%run_daily_maintenance%'
ORDER BY jobid;
```

```sql
SELECT jobid, runid, status,
       CASE
         WHEN return_message ~* '(password|secret|token|api[_-]?key|apikey|service[_-]?role|authorization|bearer|jwt)'
           THEN '[REDACTED: credential-like marker in return message]'
         ELSE left(return_message, 1000)
       END AS return_message_review,
       start_time, end_time
FROM cron.job_run_details
WHERE command ILIKE '%run_daily_maintenance%'
ORDER BY start_time DESC
LIMIT 50;
```

Catalog visibility does not prove the remote scheduler ran successfully; compare schedule and run records with the actual Supabase dashboard/job configuration and logs.

## 13. Blockers, Open Questions, and Recommended Sequence

### Blockers / questions

1. **BLOCKER:** Obtain the raw, sanitized Production catalog/function/job query outputs and query timestamps for the supplied findings, or enable a permitted read-only inspection path. Do not place credentials in Mobile or this report.
2. **BLOCKER:** Resolve the canonical schema discrepancy between migration 00001 and the consolidated database reference, then verify Production independently.
3. **BLOCKER:** Confirm whether any workout lifecycle, snapshot, idempotency, or integrity constraints already exist in Production.
4. **BLOCKER:** Confirm deployed RLS and effective grants satisfy Trainee-only writes, currently assigned Trainer read-only visibility, Owner detail denial, and anon denial.
5. **BLOCKER:** Resolve the assignment full-unique/partial-unique conflict and inspect actual active duplicates before any remediation.
6. **BLOCKER:** Verify 30-day retention scheduling, month-boundary summary coverage, and the product’s retention expectation for abandoned sessions.
7. **BLOCKER:** Verify backup recency, PITR status/window, restore procedure, and a safe isolated SQL test target before approving a production migration.
8. **UNVERIFIED:** Which exact RPC contract and response JSON will Production expose, including conflict response for an existing active session and idempotency replay semantics?
9. **UNVERIFIED:** Should incomplete/abandoned sessions remain detailed beyond 30 days, or follow the currently documented 30-day deletion policy?

### Recommended sequence

1. Securely enable read-only Production catalog inspection and run the §12 diagnostics; redact identifiers where possible and retain timestamps/role context.
2. Compare the resulting catalog with all deployed migration history/status and the local SQL source. Treat the catalog as current truth and migration history as provenance only.
3. Resolve the canonical schema and policy contract, including Owner detail denial, assignment history, one active session, immutable snapshots, idempotent writes, terminal-state immutability, and retention.
4. Verify recovery controls and test any proposed migration against an isolated restore; run negative authorization, concurrency, retry, and data-integrity cases there.
5. Prepare a reviewed migration/runbook with preflight checks and post-migration SELECT verification. Do not apply it without separate explicit approval.
6. Only after backend authorization and RPC contracts are verified, replace `BackendBlockedWorkoutSessionRepository` with an authenticated adapter, add contract parsing and integration tests against the approved non-production target, and keep Owner performance-detail access blocked.

## 14. Completion Statement

This is a **partial Production diagnostic** based on the requester’s summarized read-only query results and local source review. The reported Production facts are explicitly labeled **VERIFIED — supplied evidence**; raw outputs were not provided for independent validation. All other Production state remains **UNVERIFIED**. No Supabase connection, SQL, RPC, data mutation, migration, deployment, or Mobile/Web code change was made in this session.

Production readiness remains **NOT READY FOR MOBILE INTEGRATION**. In particular, public execution of privileged SECURITY DEFINER maintenance functions, inconsistent grants/policies, absent lifecycle and snapshot guarantees, missing uniqueness protections, and the assignment uniqueness conflict must be resolved and verified before integration.

## 15. Phase 2 — Supplied Production Findings and Remaining Read-Only Query Pack

### 15.1 Confirmed findings supplied by the requester

Raw query result files were not attached. The table below records only the result statements supplied in the request; no other values or counts are inferred.

| Finding | Classification | Severity | Remaining evidence |
|---|---|---|---|
| `trainer_assignments` has full `UNIQUE (trainee_id)` | **VERIFIED — supplied evidence** | **HIGH** — can prevent historical reassignment when assignment logic inserts a new row | Exact index/constraint definition, row counts/history, duplicate-active count, and deployed reassignment behavior |
| `workout_sessions` has no explicit lifecycle status or abandoned timestamp | **VERIFIED — supplied evidence** | **HIGH** — Mobile cannot safely persist or distinguish terminal lifecycle states | Full column/default/check catalog and values represented by `completed_at` |
| No active-session uniqueness constraint | **VERIFIED — supplied evidence** | **CRITICAL** — concurrent or retried starts are not shown to be atomically limited to one active session | Full index/constraint catalog and any server-side locking/transaction logic |
| No exercise/set snapshot table found | **VERIFIED — supplied evidence** | **HIGH** — trainer plan edits may change prescribed values/history unless equivalent immutable snapshot fields exist elsewhere | Complete table/column listing and actual session-to-exercise relationships |
| No unique `(exercise_log_id, set_number)` constraint found | **VERIFIED — supplied evidence** | **HIGH** — duplicate set rows are not database-prevented by this constraint | Full unique index/constraint catalog and duplicate-row count |
| Authenticated table grants and RLS policies are inconsistent | **VERIFIED — supplied evidence** | **CRITICAL** — effective authorization cannot be established from either layer alone | Exact table/role/operation grant matrix and all deployed policy expressions |
| `cleanup_detailed_logs` and `run_daily_maintenance` are SECURITY DEFINER and executable by `anon` and `authenticated` | **VERIFIED — supplied evidence** | **HIGH; potentially CRITICAL** — public invocation may execute the function owner’s privileges | Full Production definitions, owner, `search_path`, config, service-role privilege, authorization checks, and scheduler evidence |

### 15.2 Function definitions and privilege review — SELECT only

Run this query to return every overload of the four named functions, including complete definitions. Function bodies can contain credentials if someone hard-coded them; inspect the result only in an authorized secure console and redact secrets before sharing. This query reads catalog metadata and **does not invoke** the target functions.

```sql
SELECT n.nspname AS schema_name,
       p.proname AS function_name,
       pg_get_function_identity_arguments(p.oid) AS identity_arguments,
       pg_get_function_result(p.oid) AS result_type,
       pg_get_functiondef(p.oid) AS complete_definition,
       CASE WHEN p.prosecdef THEN 'SECURITY DEFINER'
            ELSE 'SECURITY INVOKER' END AS security_mode,
       pg_get_userbyid(p.proowner) AS owner_name,
       p.proconfig AS function_configuration,
       has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_can_execute,
       has_function_privilege('authenticated', p.oid, 'EXECUTE') AS authenticated_can_execute,
       has_function_privilege('service_role', p.oid, 'EXECUTE') AS service_role_can_execute
FROM pg_proc p
JOIN pg_namespace n ON n.oid = p.pronamespace
WHERE n.nspname = 'public'
  AND p.proname = ANY (ARRAY[
    'cleanup_detailed_logs',
    'run_daily_maintenance',
    'generate_monthly_workout_summaries',
    'is_trainer_of'
  ])
ORDER BY p.proname, identity_arguments;
```

`p.proconfig` contains function-level settings, including a configured `search_path` when one exists. For functions without one, inspect the complete definition and deployment security posture; a SECURITY DEFINER routine should use a safe fixed search path and schema-qualified references. `has_function_privilege` reports effective execute rights for the named roles; compare it with the explicit ACL and inherited roles if any result is surprising.

For review, inspect each body without executing it:

1. Does it test `auth.uid()` and the caller’s role/active state before privileged reads or writes?
2. Does it derive the trainee identity from the authenticated caller instead of accepting a caller-selected trainee ID?
3. Does it perform `DELETE`, `UPDATE`, `INSERT`, dynamic SQL, or call other privileged functions?
4. Does it constrain all rows affected and reject anonymous or unauthorized callers?
5. Is `search_path` pinned and are all non-catalog objects schema-qualified?
6. Are PUBLIC/anon grants revoked unless explicitly required? For maintenance, prefer a private scheduler credential/path, not public RPC execute.

### 15.3 Cron jobs, commands, run history, and summary order — SELECT only

First confirm whether the optional catalog relations exist:

```sql
SELECT to_regclass('cron.job') AS cron_job_relation,
       to_regclass('cron.job_run_details') AS cron_run_details_relation;
```

If `cron.job` exists and the read-only role can inspect it, list relevant schedules. The query suppresses the command text entirely when it contains common credential markers. Do not copy raw unsanitized job commands into tickets or reports.

```sql
SELECT jobid,
       schedule,
       active,
       CASE
         WHEN command ~* '(password|secret|token|api[_-]?key|apikey|service[_-]?role|authorization|bearer|jwt)'
           THEN '[REDACTED: credential-like marker in command]'
         ELSE command
       END AS command_review
FROM cron.job
WHERE command ILIKE '%cleanup_detailed_logs%'
   OR command ILIKE '%run_daily_maintenance%'
   OR command ILIKE '%generate_monthly_workout_summaries%'
ORDER BY jobid;
```

If `cron.job_run_details` exists, this reports recent outcome/time and only returns an error message if it contains no common credential marker. This avoids returning most obvious secret-bearing messages; it is not a substitute for handling database output securely.

```sql
SELECT jobid,
       runid,
       status,
       start_time,
       end_time,
       CASE
         WHEN return_message ~* '(password|secret|token|api[_-]?key|apikey|service[_-]?role|authorization|bearer|jwt)'
           THEN '[REDACTED: credential-like marker in return message]'
         ELSE left(return_message, 1000)
       END AS return_message_review
FROM cron.job_run_details
WHERE command ILIKE '%cleanup_detailed_logs%'
   OR command ILIKE '%run_daily_maintenance%'
   OR command ILIKE '%generate_monthly_workout_summaries%'
ORDER BY start_time DESC
LIMIT 100;
```

The following static catalog query checks whether the master routine body text contains the summary routine before cleanup. It does not execute either function and does not prove runtime success; review the complete definitions from §15.2 as well.

```sql
WITH f AS (
  SELECT p.proname, pg_get_functiondef(p.oid) AS definition
  FROM pg_proc p
  JOIN pg_namespace n ON n.oid = p.pronamespace
  WHERE n.nspname = 'public'
    AND p.proname IN ('run_daily_maintenance',
                      'generate_monthly_workout_summaries',
                      'cleanup_detailed_logs')
)
SELECT
  position('generate_monthly_workout_summaries' IN
    (SELECT definition FROM f WHERE proname = 'run_daily_maintenance'))
      AS summary_call_text_position,
  position('cleanup_detailed_logs' IN
    (SELECT definition FROM f WHERE proname = 'run_daily_maintenance'))
      AS cleanup_call_text_position,
  (SELECT count(*) FROM f WHERE proname = 'generate_monthly_workout_summaries')
      AS summary_function_overload_count,
  (SELECT count(*) FROM f WHERE proname = 'cleanup_detailed_logs')
      AS cleanup_function_overload_count;
```

If `cron.job` shows no matching job, that only establishes that no visible pg_cron job matched the query. It does **not** rule out Supabase Scheduled Edge Functions, external Vercel/CI schedulers, or another operator. Verify those separately through authorized platform configuration and logs. Do not invoke the maintenance routines to test them.

### 15.4 Existing data integrity — aggregate-only SELECTs

These queries intentionally return aggregate counts rather than trainee identity/contact data. Run them only after the Production catalog confirms the referenced columns. No such query was executed in this session.

Assignment counts and trainees with more than one historical assignment row:

```sql
SELECT count(*) AS total_assignment_rows,
       count(*) FILTER (WHERE is_active IS TRUE) AS active_assignment_rows,
       count(*) FILTER (WHERE is_active IS FALSE) AS inactive_assignment_rows,
       count(DISTINCT trainee_id) AS distinct_trainees,
       count(DISTINCT trainee_id) FILTER (WHERE is_active IS TRUE)
         AS trainees_with_active_assignment
FROM public.trainer_assignments;
```

```sql
WITH per_trainee AS (
  SELECT trainee_id, count(*) AS assignment_rows
  FROM public.trainer_assignments
  GROUP BY trainee_id
)
SELECT count(*) FILTER (WHERE assignment_rows > 1)
         AS trainees_with_historical_multiple_rows,
       coalesce(sum(assignment_rows - 1) FILTER (WHERE assignment_rows > 1), 0)
         AS assignment_rows_beyond_first
FROM per_trainee;
```

Duplicate active assignments, without returning trainee IDs:

```sql
WITH duplicates AS (
  SELECT trainee_id, count(*) AS active_rows
  FROM public.trainer_assignments
  WHERE is_active IS TRUE
  GROUP BY trainee_id
  HAVING count(*) > 1
)
SELECT count(*) AS trainees_with_duplicate_active_assignments,
       coalesce(sum(active_rows - 1), 0) AS excess_active_rows
FROM duplicates;
```

Session completion timestamp population:

```sql
SELECT CASE WHEN completed_at IS NULL THEN 'completed_at_null'
            ELSE 'completed_at_non_null' END AS completion_timestamp_group,
       count(*) AS session_count
FROM public.workout_sessions
GROUP BY 1
ORDER BY 1;
```

Session plan/day relationship checks. This distinguishes absent optional references from non-null references that do not resolve and mismatched day-to-plan links:

```sql
SELECT count(*) AS total_sessions,
       count(*) FILTER (WHERE ws.workout_plan_id IS NULL) AS null_plan_id,
       count(*) FILTER (WHERE ws.workout_plan_id IS NOT NULL AND wp.id IS NULL)
         AS unmatched_plan_reference,
       count(*) FILTER (WHERE ws.workout_day_id IS NULL) AS null_day_id,
       count(*) FILTER (WHERE ws.workout_day_id IS NOT NULL AND wd.id IS NULL)
         AS unmatched_day_reference,
       count(*) FILTER (
         WHERE wp.id IS NOT NULL AND wd.id IS NOT NULL
           AND wd.workout_plan_id <> wp.id
       ) AS day_belongs_to_different_plan
FROM public.workout_sessions ws
LEFT JOIN public.workout_plans wp ON wp.id = ws.workout_plan_id
LEFT JOIN public.workout_days wd ON wd.id = ws.workout_day_id;
```

Exercise log session and plan-exercise consistency. Run only if `workout_exercise_logs.workout_plan_exercise_id` exists; adapt the reference column names only after catalog inspection:

```sql
SELECT count(*) AS total_exercise_logs,
       count(*) FILTER (WHERE ws.id IS NULL) AS logs_without_session,
       count(*) FILTER (WHERE wel.workout_plan_exercise_id IS NOT NULL
                          AND wpe.id IS NULL) AS unmatched_plan_exercise_reference,
       count(*) FILTER (
         WHERE ws.id IS NOT NULL AND wpe.id IS NOT NULL
           AND (wd.id IS NULL
                OR ws.workout_plan_id IS DISTINCT FROM wd.workout_plan_id
                OR ws.workout_day_id IS DISTINCT FROM wpe.workout_day_id
                OR wel.exercise_id IS DISTINCT FROM wpe.exercise_id)
       ) AS log_plan_or_day_mismatch
FROM public.workout_exercise_logs wel
LEFT JOIN public.workout_sessions ws ON ws.id = wel.session_id
LEFT JOIN public.workout_plan_exercises wpe
       ON wpe.id = wel.workout_plan_exercise_id
LEFT JOIN public.workout_days wd ON wd.id = wpe.workout_day_id;
```

Duplicate set-number rows, returning counts only:

```sql
WITH duplicates AS (
  SELECT exercise_log_id, set_number, count(*) AS duplicate_rows
  FROM public.workout_set_logs
  GROUP BY exercise_log_id, set_number
  HAVING count(*) > 1
)
SELECT count(*) AS duplicate_exercise_set_groups,
       coalesce(sum(duplicate_rows - 1), 0) AS excess_set_rows
FROM duplicates;
```

Incomplete exercises with blank/missing reasons. The local initial migration spells the field `incomplete_reason`, but Production spelling must first be confirmed from §12.1:

```sql
SELECT count(*) AS incomplete_rows,
       count(*) FILTER (
         WHERE nullif(btrim(incomplete_reason), '') IS NULL
       ) AS incomplete_rows_without_reason
FROM public.workout_exercise_logs
WHERE status::text = 'incomplete';
```

Orphan checks independent of FK enforcement:

```sql
SELECT
  (SELECT count(*) FROM public.trainer_assignments ta
   LEFT JOIN public.profiles p ON p.id = ta.trainer_id
   WHERE p.id IS NULL) AS assignments_without_trainer_profile,
  (SELECT count(*) FROM public.trainer_assignments ta
   LEFT JOIN public.profiles p ON p.id = ta.trainee_id
   WHERE p.id IS NULL) AS assignments_without_trainee_profile,
  (SELECT count(*) FROM public.workout_plans wp
   LEFT JOIN public.profiles trainee ON trainee.id = wp.trainee_id
   LEFT JOIN public.profiles trainer ON trainer.id = wp.trainer_id
   WHERE trainee.id IS NULL OR trainer.id IS NULL) AS plans_without_owner_profiles,
  (SELECT count(*) FROM public.workout_sessions ws
   LEFT JOIN public.profiles p ON p.id = ws.trainee_id
   WHERE p.id IS NULL) AS sessions_without_trainee_profile,
  (SELECT count(*) FROM public.workout_exercise_logs wel
   LEFT JOIN public.workout_sessions ws ON ws.id = wel.session_id
   WHERE ws.id IS NULL) AS exercise_logs_without_session,
  (SELECT count(*) FROM public.workout_exercise_logs wel
   LEFT JOIN public.exercises e ON e.id = wel.exercise_id
   WHERE e.id IS NULL) AS exercise_logs_without_exercise,
  (SELECT count(*) FROM public.workout_set_logs wsl
   LEFT JOIN public.workout_exercise_logs wel ON wel.id = wsl.exercise_log_id
   WHERE wel.id IS NULL) AS set_logs_without_exercise_log,
  (SELECT count(*) FROM public.workout_days wd
   LEFT JOIN public.workout_plans wp ON wp.id = wd.workout_plan_id
   WHERE wp.id IS NULL) AS workout_days_without_plan,
  (SELECT count(*) FROM public.workout_plan_exercises wpe
   LEFT JOIN public.workout_days wd ON wd.id = wpe.workout_day_id
   LEFT JOIN public.exercises e ON e.id = wpe.exercise_id
   WHERE wd.id IS NULL OR e.id IS NULL) AS plan_exercises_without_day_or_exercise;
```

If IDs are needed to investigate a nonzero aggregate, use opaque UUIDs only in a restricted operator session. Do not include names, email addresses, phone numbers, or raw trainee IDs in the diagnostic report.

### 15.5 Enum values, performance views, and foreign-key integrity — SELECT only

Exact enum labels for `exercise_status` and other workout-related enum types:

```sql
SELECT n.nspname AS type_schema,
       t.typname AS enum_name,
       e.enumsortorder,
       e.enumlabel
FROM pg_type t
JOIN pg_namespace n ON n.oid = t.typnamespace
JOIN pg_enum e ON e.enumtypid = t.oid
WHERE n.nspname = 'public'
  AND (t.typname = 'exercise_status'
       OR t.typname ILIKE '%workout%'
       OR t.typname ILIKE '%exercise%'
       OR t.typname ILIKE '%session%')
ORDER BY t.typname, e.enumsortorder;
```

Views whose definitions reference workout/session/performance relations. This returns view definitions but not row data; inspect any definition securely and redact any literal secrets before sharing:

```sql
WITH candidate_views AS (
  SELECT c.oid, n.nspname, c.relname, c.relowner, c.reloptions,
         pg_get_viewdef(c.oid, true) AS definition
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind IN ('v', 'm')
)
SELECT nspname AS schema_name,
       relname AS view_name,
       pg_get_userbyid(relowner) AS owner_name,
       reloptions,
       has_table_privilege('anon', oid, 'SELECT') AS anon_can_select,
       has_table_privilege('authenticated', oid, 'SELECT') AS authenticated_can_select,
       has_table_privilege('service_role', oid, 'SELECT') AS service_role_can_select,
       definition
FROM candidate_views
WHERE definition ILIKE '%workout_session%'
   OR definition ILIKE '%workout_exercise_log%'
   OR definition ILIKE '%workout_set_log%'
ORDER BY relname;
```

Foreign keys and validation/deferrability. Individual FKs do not necessarily enforce that a session’s day belongs to the same plan or that an exercise log belongs to the session’s plan/day; inspect the complete definitions and compare with the relationship aggregate query above.

```sql
SELECT tbl.relname AS table_name,
       con.conname,
       pg_get_constraintdef(con.oid, true) AS definition,
       con.convalidated AS is_validated,
       con.condeferrable AS is_deferrable,
       con.condeferred AS initially_deferred
FROM pg_constraint con
JOIN pg_class tbl ON tbl.oid = con.conrelid
JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
WHERE ns.nspname = 'public'
  AND con.contype = 'f'
  AND tbl.relname = ANY (ARRAY[
    'trainer_assignments', 'workout_plans', 'workout_days',
    'workout_plan_exercises', 'workout_sessions',
    'workout_exercise_logs', 'workout_set_logs'
  ])
ORDER BY tbl.relname, con.conname;
```

### 15.6 Remaining implementation blockers

1. **CRITICAL:** Review the complete Production definitions and effective ACLs of the two SECURITY DEFINER maintenance functions before any Mobile work. Confirm whether unauthorized callers can run their privileged body. Do not execute them during review.
2. **CRITICAL:** Resolve the Production grants/RLS mismatch. The precise unsafe operation is not known until the supplied grants and policies are enumerated per table/role/command.
3. **CRITICAL:** Establish an atomic one-active-session invariant and idempotent transactional start contract before enabling retries from Mobile.
4. **HIGH:** Add/verify immutable exercise prescription snapshots and database-enforced set uniqueness and reason checks before persisting performance.
5. **HIGH:** Determine the intended assignment-history behavior and reconcile the full unique constraint conflict before reassignment is relied upon.
6. **HIGH:** Inspect job configuration/run history and verify summary-before-prune behavior; do not infer a schedule from a function or Edge Function existing.
7. **HIGH:** Complete read-only counts/relationship checks and confirm FK definitions plus enum values before defining client parsing.
8. **UNVERIFIED:** Backup/PITR and isolated restore status from §11 remain unresolved; verify recovery readiness before a Production migration.

No migration or executable backend change is proposed in this report. Stop here pending explicit approval for any Production modification.
