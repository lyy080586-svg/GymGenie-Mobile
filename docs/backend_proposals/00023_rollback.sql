-- =============================================================================
-- GymGenie — Safe Non-Destructive Rollback for Proposed Migration 00023
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY WITHOUT EXPLICIT APPROVAL.
--
-- Removes Owner read-only SELECT policy on `public.monthly_workout_summaries`,
-- restoring 00022 v2's trainee + assigned-trainer-only read posture.
-- =============================================================================

BEGIN;

DROP POLICY IF EXISTS monthly_workout_summaries_owner_select
  ON public.monthly_workout_summaries;

COMMIT;
