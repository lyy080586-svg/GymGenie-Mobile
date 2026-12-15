-- =============================================================================
-- GymGenie — Proposed Migration 00023: Owner Read-Only Access to Monthly
-- Workout Summaries
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY TO PRODUCTION BEFORE TESTING ON A
--         STAGING PROJECT BUILT FROM A PRODUCTION SCHEMA DUMP.
--
-- Scope:
--   - Grants active Gym Owners read-only SELECT access to aggregate
--     `public.monthly_workout_summaries` rows.
--   - Does NOT grant INSERT, UPDATE, or DELETE on `monthly_workout_summaries`.
--   - Does NOT grant any access to detailed `workout_sessions`,
--     `workout_exercise_logs`, or `workout_set_logs`.
--   - Repeatable / idempotent on top of Production's applied 00022 v2 state.
-- =============================================================================

BEGIN;

DROP POLICY IF EXISTS monthly_workout_summaries_owner_select
  ON public.monthly_workout_summaries;

CREATE POLICY monthly_workout_summaries_owner_select
  ON public.monthly_workout_summaries
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND public.is_owner(auth.uid())
  );

COMMIT;
