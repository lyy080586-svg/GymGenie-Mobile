-- =============================================================================
-- GymGenie — Safe Non-Destructive Rollback for Proposed Migration 00022 (v2)
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY WITHOUT EXPLICIT APPROVAL.
--
-- Design principles:
--   - NEVER drops workout_sessions, workout_exercise_logs, workout_set_logs, or
--     monthly_workout_summaries tables or deletes recorded workout data.
--   - Drops the new trainee workout RPCs and idempotency ledger table (only holds
--     request UUIDs, never workout data).
--   - Intentionally DOES NOT re-grant EXECUTE on cleanup_detailed_logs or
--     run_daily_maintenance to anon/authenticated because doing so would
--     re-introduce a critical privilege-escalation vulnerability.
--   - Keeps public.gym_timezone() in place while maintenance functions from 00022
--     reference it (or drop after restoring 00002 maintenance definitions if desired).
-- =============================================================================

BEGIN;

-- 1. Drop new trainee workout RPCs and internal payload/summary helpers.
DROP FUNCTION IF EXISTS public.finish_workout_session(UUID, UUID, TEXT, TIMESTAMPTZ);
DROP FUNCTION IF EXISTS public.log_workout_set(UUID, UUID, UUID, INTEGER, BOOLEAN, UUID, INTEGER, INTEGER, NUMERIC);
DROP FUNCTION IF EXISTS public.start_workout_session(UUID, UUID, UUID, UUID, TIMESTAMPTZ, BOOLEAN);
DROP FUNCTION IF EXISTS public._workout_session_payload(UUID);

-- 2. Drop idempotency ledger (holds only request UUIDs, never workout data).
DROP TABLE IF EXISTS public.workout_mutation_requests;

-- 3. Drop newly added indexes and constraints (keep snapshot/lifecycle columns
--    in place so no recorded data is lost on rollback).
DROP INDEX IF EXISTS public.ux_workout_sessions_one_active_per_trainee;
DROP INDEX IF EXISTS public.idx_workout_sessions_trainee_started_at;
DROP INDEX IF EXISTS public.ux_workout_exercise_logs_session_sort_order;
DROP INDEX IF EXISTS public.ux_workout_set_logs_exercise_set_number;

ALTER TABLE public.workout_sessions
  DROP CONSTRAINT IF EXISTS chk_workout_sessions_lifecycle_timestamps;

ALTER TABLE public.workout_exercise_logs
  DROP CONSTRAINT IF EXISTS chk_workout_exercise_logs_prescribed_nonneg;

ALTER TABLE public.workout_set_logs
  DROP CONSTRAINT IF EXISTS chk_workout_set_logs_bounds;

-- Note: Existing SELECT policies for active trainees and assigned trainers
-- remain valid and safe without modification.

COMMIT;
