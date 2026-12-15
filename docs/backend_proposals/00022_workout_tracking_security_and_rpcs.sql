-- =============================================================================
-- GymGenie — Proposed Migration 00022 (v2): Workout Tracking Security,
-- Lifecycle, Immutable Prescription Snapshots, Africa/Cairo Timezone,
-- Idempotent RPCs, and Retention Hardening
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY WITHOUT EXPLICIT APPROVAL AND STAGING
--         VERIFICATION (00001..00018 -> 00019..00022).
--
-- Revisions in v2:
--   - Uses configurable gym timezone helper public.gym_timezone() = 'Africa/Cairo'
--     for all month boundaries, monthly summaries, retention boundaries, and
--     stale-session auto-abandon comparisons (DST-safe via PostgreSQL IANA tzdata).
--   - Makes workout_exercise_logs.exercise_id nullable with ON DELETE SET NULL so
--     Exercise Library deletions never fail (23503) or lose exercise_name_snapshot.
--   - Deterministically renumbers any legacy duplicate (session_id, sort_order)
--     rows before creating ux_workout_exercise_logs_session_sort_order (zero row
--     deletions) and backfills prescribed_sets / prescribed_repetitions.
--   - Prefers completed set rows when deduplicating legacy (exercise_log_id,
--     set_number) rows.
--   - Aligns generate_monthly_nutrition_summaries() to public.gym_timezone() and
--     adds the same service_role runtime guard.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 0. Configurable Gym Timezone Helper (Single Source of Truth)
-- -----------------------------------------------------------------------------
-- Defaults to 'Africa/Cairo' (IANA tzdata handles Egypt's EET UTC+2 and
-- summer EEST UTC+3 DST transitions automatically). Can be overridden via
-- database-level setting `ALTER DATABASE postgres SET app.gym_timezone = '...'`
-- or by updating this function in one place.

CREATE OR REPLACE FUNCTION public.gym_timezone()
RETURNS TEXT
LANGUAGE sql
STABLE
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(NULLIF(current_setting('app.gym_timezone', true), ''), 'Africa/Cairo');
$$;

REVOKE ALL ON FUNCTION public.gym_timezone() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.gym_timezone() TO authenticated, service_role;


-- -----------------------------------------------------------------------------
-- 1. Session Lifecycle Enum, Columns, Backfill & Invariants
-- -----------------------------------------------------------------------------

DO $$ BEGIN
  CREATE TYPE public.workout_session_status AS ENUM (
    'in_progress',
    'completed',
    'abandoned'
  );
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

ALTER TABLE public.workout_sessions
  ADD COLUMN IF NOT EXISTS status public.workout_session_status NOT NULL DEFAULT 'in_progress',
  ADD COLUMN IF NOT EXISTS ended_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS plan_name_snapshot TEXT,
  ADD COLUMN IF NOT EXISTS day_name_snapshot TEXT;

-- Allow workout_plan_id to become NULL if a trainer later deletes an old plan,
-- preserving the session's immutable snapshot history.
ALTER TABLE public.workout_sessions
  ALTER COLUMN workout_plan_id DROP NOT NULL;

-- Replace restrictive FKs with ON DELETE SET NULL so plan/day edits or deletions
-- never fail or cascade-erase logged sessions.
DO $$
DECLARE
  v_conname TEXT;
BEGIN
  FOR v_conname IN
    SELECT con.conname
    FROM pg_constraint con
    JOIN pg_class tbl ON tbl.oid = con.conrelid
    JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
    WHERE ns.nspname = 'public'
      AND tbl.relname = 'workout_sessions'
      AND con.contype = 'f'
      AND (
        pg_get_constraintdef(con.oid) LIKE '%(workout_plan_id)%'
        OR pg_get_constraintdef(con.oid) LIKE '%(workout_day_id)%'
      )
  LOOP
    EXECUTE format('ALTER TABLE public.workout_sessions DROP CONSTRAINT IF EXISTS %I', v_conname);
  END LOOP;
END $$;

ALTER TABLE public.workout_sessions
  ADD CONSTRAINT workout_sessions_workout_plan_id_fkey
    FOREIGN KEY (workout_plan_id) REFERENCES public.workout_plans(id) ON DELETE SET NULL,
  ADD CONSTRAINT workout_sessions_workout_day_id_fkey
    FOREIGN KEY (workout_day_id) REFERENCES public.workout_days(id) ON DELETE SET NULL;

-- Backfill lifecycle columns for any pre-existing sessions.
UPDATE public.workout_sessions
SET
  status = CASE
    WHEN completed_at IS NOT NULL THEN 'completed'::public.workout_session_status
    ELSE 'in_progress'::public.workout_session_status
  END,
  ended_at = COALESCE(ended_at, completed_at)
WHERE (completed_at IS NOT NULL AND (status <> 'completed' OR ended_at IS NULL))
   OR (completed_at IS NULL AND status = 'completed');

-- Reconcile any pre-existing duplicate in_progress sessions per trainee:
-- keep the newest in_progress session and mark older ones abandoned (zero deletes).
WITH ranked_active AS (
  SELECT
    id,
    ROW_NUMBER() OVER (PARTITION BY trainee_id ORDER BY started_at DESC, created_at DESC, id DESC) AS rn
  FROM public.workout_sessions
  WHERE status = 'in_progress'
)
UPDATE public.workout_sessions ws
SET
  status = 'abandoned',
  ended_at = COALESCE(ws.ended_at, now()),
  completed_at = NULL
FROM ranked_active ra
WHERE ws.id = ra.id
  AND ra.rn > 1;

-- Backfill snapshot names for pre-existing sessions where possible.
UPDATE public.workout_sessions ws
SET
  plan_name_snapshot = COALESCE(
    ws.plan_name_snapshot,
    (SELECT wp.name FROM public.workout_plans wp WHERE wp.id = ws.workout_plan_id)
  ),
  day_name_snapshot = COALESCE(
    ws.day_name_snapshot,
    (SELECT wd.name FROM public.workout_days wd WHERE wd.id = ws.workout_day_id)
  )
WHERE ws.plan_name_snapshot IS NULL
   OR ws.day_name_snapshot IS NULL;

-- Enforce strict lifecycle timestamp consistency.
ALTER TABLE public.workout_sessions
  DROP CONSTRAINT IF EXISTS chk_workout_sessions_lifecycle_timestamps;

ALTER TABLE public.workout_sessions
  ADD CONSTRAINT chk_workout_sessions_lifecycle_timestamps CHECK (
    (status = 'in_progress' AND completed_at IS NULL AND ended_at IS NULL)
    OR (status = 'completed' AND completed_at IS NOT NULL AND ended_at IS NOT NULL)
    OR (status = 'abandoned' AND completed_at IS NULL AND ended_at IS NOT NULL)
  );

-- Guarantee at most one in_progress session per trainee at the database level.
CREATE UNIQUE INDEX IF NOT EXISTS ux_workout_sessions_one_active_per_trainee
  ON public.workout_sessions (trainee_id)
  WHERE status = 'in_progress';

CREATE INDEX IF NOT EXISTS idx_workout_sessions_trainee_started_at
  ON public.workout_sessions (trainee_id, started_at DESC);


-- -----------------------------------------------------------------------------
-- 2. Immutable Prescription Snapshot on workout_exercise_logs & Set Uniqueness
-- -----------------------------------------------------------------------------

ALTER TABLE public.workout_exercise_logs
  ADD COLUMN IF NOT EXISTS exercise_name_snapshot TEXT,
  ADD COLUMN IF NOT EXISTS prescribed_sets INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS prescribed_repetitions INTEGER NOT NULL DEFAULT 0,
  ADD COLUMN IF NOT EXISTS prescribed_rest_seconds INTEGER NOT NULL DEFAULT 120,
  ADD COLUMN IF NOT EXISTS prescribed_notes TEXT;

-- Allow exercise_id to become NULL if an Owner deletes an exercise from the
-- Exercise Library; exercise_name_snapshot preserves the performed exercise name.
ALTER TABLE public.workout_exercise_logs
  ALTER COLUMN exercise_id DROP NOT NULL;

-- Replace FKs on workout_plan_exercise_id and exercise_id with ON DELETE SET NULL.
DO $$
DECLARE
  v_conname TEXT;
BEGIN
  FOR v_conname IN
    SELECT con.conname
    FROM pg_constraint con
    JOIN pg_class tbl ON tbl.oid = con.conrelid
    JOIN pg_namespace ns ON ns.oid = tbl.relnamespace
    WHERE ns.nspname = 'public'
      AND tbl.relname = 'workout_exercise_logs'
      AND con.contype = 'f'
      AND (
        pg_get_constraintdef(con.oid) LIKE '%(workout_plan_exercise_id)%'
        OR pg_get_constraintdef(con.oid) LIKE '%(exercise_id)%'
      )
  LOOP
    EXECUTE format('ALTER TABLE public.workout_exercise_logs DROP CONSTRAINT IF EXISTS %I', v_conname);
  END LOOP;
END $$;

ALTER TABLE public.workout_exercise_logs
  ADD CONSTRAINT workout_exercise_logs_plan_exercise_id_fkey
    FOREIGN KEY (workout_plan_exercise_id) REFERENCES public.workout_plan_exercises(id) ON DELETE SET NULL,
  ADD CONSTRAINT workout_exercise_logs_exercise_id_fkey
    FOREIGN KEY (exercise_id) REFERENCES public.exercises(id) ON DELETE SET NULL;

-- Backfill exercise_name_snapshot, prescribed_sets, and prescribed_repetitions
-- for any pre-existing logs.
UPDATE public.workout_exercise_logs wel
SET exercise_name_snapshot = COALESCE(
  wel.exercise_name_snapshot,
  (SELECT e.name FROM public.exercises e WHERE e.id = wel.exercise_id),
  'Exercise'
)
WHERE wel.exercise_name_snapshot IS NULL;

UPDATE public.workout_exercise_logs wel
SET
  prescribed_sets = GREATEST(
    wel.prescribed_sets,
    COALESCE((SELECT wpe.sets FROM public.workout_plan_exercises wpe WHERE wpe.id = wel.workout_plan_exercise_id), 0),
    COALESCE((SELECT COUNT(*)::INTEGER FROM public.workout_set_logs wsl WHERE wsl.exercise_log_id = wel.id), 0)
  ),
  prescribed_repetitions = GREATEST(
    wel.prescribed_repetitions,
    COALESCE((SELECT wpe.repetitions FROM public.workout_plan_exercises wpe WHERE wpe.id = wel.workout_plan_exercise_id), 0),
    COALESCE((SELECT MAX(wsl.target_repetitions) FROM public.workout_set_logs wsl WHERE wsl.exercise_log_id = wel.id), 0)
  )
WHERE wel.prescribed_sets = 0 OR wel.prescribed_repetitions = 0;

-- Deterministically renumber sort_order (0, 1, 2, ...) only for sessions that
-- contain duplicate (session_id, sort_order) values — zero rows deleted.
WITH sessions_with_dup_order AS (
  SELECT DISTINCT session_id
  FROM public.workout_exercise_logs
  GROUP BY session_id, sort_order
  HAVING COUNT(*) > 1
),
renumbered AS (
  SELECT
    wel.id,
    (ROW_NUMBER() OVER (
      PARTITION BY wel.session_id
      ORDER BY wel.sort_order ASC, wel.created_at ASC, wel.id ASC
    ) - 1)::INTEGER AS new_sort_order
  FROM public.workout_exercise_logs wel
  JOIN sessions_with_dup_order d ON d.session_id = wel.session_id
)
UPDATE public.workout_exercise_logs wel
SET sort_order = r.new_sort_order
FROM renumbered r
WHERE wel.id = r.id
  AND wel.sort_order IS DISTINCT FROM r.new_sort_order;

ALTER TABLE public.workout_exercise_logs
  ALTER COLUMN exercise_name_snapshot SET NOT NULL,
  DROP CONSTRAINT IF EXISTS chk_workout_exercise_logs_prescribed_nonneg;

ALTER TABLE public.workout_exercise_logs
  ADD CONSTRAINT chk_workout_exercise_logs_prescribed_nonneg CHECK (
    prescribed_sets >= 0
    AND prescribed_repetitions >= 0
    AND prescribed_rest_seconds >= 0
  );

CREATE UNIQUE INDEX IF NOT EXISTS ux_workout_exercise_logs_session_sort_order
  ON public.workout_exercise_logs (session_id, sort_order);

-- Deduplicate any pre-existing duplicate (exercise_log_id, set_number) rows
-- before adding the unique constraint, preferring completed sets then newest.
WITH dup_sets AS (
  SELECT
    id,
    ROW_NUMBER() OVER (
      PARTITION BY exercise_log_id, set_number
      ORDER BY is_completed DESC, created_at DESC, id DESC
    ) AS rn
  FROM public.workout_set_logs
)
DELETE FROM public.workout_set_logs
WHERE id IN (SELECT id FROM dup_sets WHERE rn > 1);

ALTER TABLE public.workout_set_logs
  ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  DROP CONSTRAINT IF EXISTS chk_workout_set_logs_bounds;

ALTER TABLE public.workout_set_logs
  ADD CONSTRAINT chk_workout_set_logs_bounds CHECK (
    set_number >= 1
    AND target_repetitions >= 0
    AND (actual_repetitions IS NULL OR (actual_repetitions >= 0 AND actual_repetitions <= 500))
    AND (weight_kg IS NULL OR (weight_kg >= 0 AND weight_kg <= 1500))
  );

CREATE UNIQUE INDEX IF NOT EXISTS ux_workout_set_logs_exercise_set_number
  ON public.workout_set_logs (exercise_log_id, set_number);


-- -----------------------------------------------------------------------------
-- 3. Idempotency Ledger for Offline Replay Safety
-- -----------------------------------------------------------------------------
-- Internal table accessible ONLY via SECURITY DEFINER RPCs and service_role.
-- RLS is enabled with ZERO policies for anon/authenticated (default-deny), and
-- all table privileges are revoked from PUBLIC, anon, and authenticated.
-- Pruned after 30 rolling days by cleanup_detailed_logs().

CREATE TABLE IF NOT EXISTS public.workout_mutation_requests (
  request_id  UUID        PRIMARY KEY,
  trainee_id  UUID        NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  session_id  UUID        NOT NULL,
  operation   TEXT        NOT NULL CHECK (operation IN ('start', 'log_set', 'finish')),
  created_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_workout_mutation_requests_created_at
  ON public.workout_mutation_requests (created_at);

ALTER TABLE public.workout_mutation_requests ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.workout_mutation_requests FROM PUBLIC;
REVOKE ALL ON TABLE public.workout_mutation_requests FROM anon;
REVOKE ALL ON TABLE public.workout_mutation_requests FROM authenticated;
GRANT ALL ON TABLE public.workout_mutation_requests TO service_role;


-- -----------------------------------------------------------------------------
-- 4. Table Grants & RLS Hardening (Privacy Boundary + No Direct Trainee DML)
-- -----------------------------------------------------------------------------

REVOKE ALL ON TABLE public.workout_sessions FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.workout_exercise_logs FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.workout_set_logs FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.monthly_workout_summaries FROM PUBLIC, anon, authenticated;

GRANT SELECT ON TABLE public.workout_sessions TO authenticated;
GRANT SELECT ON TABLE public.workout_exercise_logs TO authenticated;
GRANT SELECT ON TABLE public.workout_set_logs TO authenticated;
GRANT SELECT ON TABLE public.monthly_workout_summaries TO authenticated;

GRANT ALL ON TABLE public.workout_sessions TO service_role;
GRANT ALL ON TABLE public.workout_exercise_logs TO service_role;
GRANT ALL ON TABLE public.workout_set_logs TO service_role;
GRANT ALL ON TABLE public.monthly_workout_summaries TO service_role;

-- Drop unsafe Owner detail-read policies and direct Trainee write/delete policies.
DROP POLICY IF EXISTS workout_sessions_owner_select ON public.workout_sessions;
DROP POLICY IF EXISTS workout_sessions_trainer_select ON public.workout_sessions;
DROP POLICY IF EXISTS workout_sessions_trainee_select ON public.workout_sessions;
DROP POLICY IF EXISTS workout_sessions_trainee_insert ON public.workout_sessions;
DROP POLICY IF EXISTS workout_sessions_trainee_update ON public.workout_sessions;
DROP POLICY IF EXISTS workout_sessions_trainee_delete ON public.workout_sessions;

CREATE POLICY workout_sessions_trainee_select ON public.workout_sessions
  FOR SELECT TO authenticated
  USING (public.is_active_user() AND auth.uid() = trainee_id);

CREATE POLICY workout_sessions_trainer_select ON public.workout_sessions
  FOR SELECT TO authenticated
  USING (public.is_active_user() AND public.is_trainer_of(auth.uid(), trainee_id));

DROP POLICY IF EXISTS workout_exercise_logs_owner_select ON public.workout_exercise_logs;
DROP POLICY IF EXISTS workout_exercise_logs_trainer_select ON public.workout_exercise_logs;
DROP POLICY IF EXISTS workout_exercise_logs_trainee_select ON public.workout_exercise_logs;
DROP POLICY IF EXISTS workout_exercise_logs_trainee_insert ON public.workout_exercise_logs;
DROP POLICY IF EXISTS workout_exercise_logs_trainee_update ON public.workout_exercise_logs;
DROP POLICY IF EXISTS workout_exercise_logs_trainee_delete ON public.workout_exercise_logs;

CREATE POLICY workout_exercise_logs_trainee_select ON public.workout_exercise_logs
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND EXISTS (
      SELECT 1 FROM public.workout_sessions ws
      WHERE ws.id = session_id AND ws.trainee_id = auth.uid()
    )
  );

CREATE POLICY workout_exercise_logs_trainer_select ON public.workout_exercise_logs
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND EXISTS (
      SELECT 1 FROM public.workout_sessions ws
      WHERE ws.id = session_id AND public.is_trainer_of(auth.uid(), ws.trainee_id)
    )
  );

DROP POLICY IF EXISTS workout_set_logs_owner_select ON public.workout_set_logs;
DROP POLICY IF EXISTS workout_set_logs_trainer_select ON public.workout_set_logs;
DROP POLICY IF EXISTS workout_set_logs_trainee_select ON public.workout_set_logs;
DROP POLICY IF EXISTS workout_set_logs_trainee_insert ON public.workout_set_logs;
DROP POLICY IF EXISTS workout_set_logs_trainee_update ON public.workout_set_logs;
DROP POLICY IF EXISTS workout_set_logs_trainee_delete ON public.workout_set_logs;

CREATE POLICY workout_set_logs_trainee_select ON public.workout_set_logs
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND EXISTS (
      SELECT 1
      FROM public.workout_exercise_logs wel
      JOIN public.workout_sessions ws ON ws.id = wel.session_id
      WHERE wel.id = exercise_log_id AND ws.trainee_id = auth.uid()
    )
  );

CREATE POLICY workout_set_logs_trainer_select ON public.workout_set_logs
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND EXISTS (
      SELECT 1
      FROM public.workout_exercise_logs wel
      JOIN public.workout_sessions ws ON ws.id = wel.session_id
      WHERE wel.id = exercise_log_id AND public.is_trainer_of(auth.uid(), ws.trainee_id)
    )
  );

-- Monthly workout summaries: read-only for active trainee & assigned trainer;
-- remove Owner direct INSERT/UPDATE so summaries are server-generated only.
-- (If you choose to allow Owner read-only aggregate summary visibility, add
--  `CREATE POLICY monthly_workout_summaries_owner_select ... USING (public.is_active_user() AND public.is_owner(auth.uid()));`.)
DROP POLICY IF EXISTS monthly_workout_summaries_owner_select ON public.monthly_workout_summaries;
DROP POLICY IF EXISTS monthly_workout_summaries_owner_insert ON public.monthly_workout_summaries;
DROP POLICY IF EXISTS monthly_workout_summaries_owner_update ON public.monthly_workout_summaries;
DROP POLICY IF EXISTS monthly_workout_summaries_trainer_select ON public.monthly_workout_summaries;
DROP POLICY IF EXISTS monthly_workout_summaries_trainee_select ON public.monthly_workout_summaries;

CREATE POLICY monthly_workout_summaries_trainee_select ON public.monthly_workout_summaries
  FOR SELECT TO authenticated
  USING (public.is_active_user() AND auth.uid() = trainee_id);

CREATE POLICY monthly_workout_summaries_trainer_select ON public.monthly_workout_summaries
  FOR SELECT TO authenticated
  USING (public.is_active_user() AND public.is_trainer_of(auth.uid(), trainee_id));


-- -----------------------------------------------------------------------------
-- 5. Harden Helper & Maintenance SECURITY DEFINER Functions (Africa/Cairo DST-Safe)
-- -----------------------------------------------------------------------------

ALTER FUNCTION public.get_user_role(UUID) SET search_path = pg_catalog, public;
ALTER FUNCTION public.is_owner(UUID) SET search_path = pg_catalog, public;
ALTER FUNCTION public.is_trainer_of(UUID, UUID) SET search_path = pg_catalog, public;

REVOKE ALL ON FUNCTION public.get_user_role(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_owner(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_trainer_of(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_user_role(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_owner(UUID) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_trainer_of(UUID, UUID) TO authenticated, service_role;

-- Internal single-trainee monthly workout summary refresher (DST-safe in gym_timezone).
CREATE OR REPLACE FUNCTION public.refresh_trainee_monthly_workout_summary(
  p_trainee_id UUID,
  p_year INTEGER,
  p_month INTEGER
)
RETURNS VOID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_tz TEXT := public.gym_timezone();
  -- Compute naive local 1st-of-month timestamps first, then localize with AT TIME ZONE
  -- so April/October Africa/Cairo DST transitions never cause a 1-hour drift.
  v_start_local TIMESTAMP := make_timestamp(p_year, p_month, 1, 0, 0, 0);
  v_start_date TIMESTAMPTZ := v_start_local AT TIME ZONE v_tz;
  v_end_date TIMESTAMPTZ := (v_start_local + interval '1 month') AT TIME ZONE v_tz;
  v_total_sessions INTEGER := 0;
  v_completed_ex INTEGER := 0;
  v_skipped_ex INTEGER := 0;
  v_incomplete_ex INTEGER := 0;
  v_total_sets INTEGER := 0;
  v_total_reps INTEGER := 0;
  v_total_ex INTEGER := 0;
  v_adherence NUMERIC(5,2) := 0;
BEGIN
  -- Count only finalized sessions so in_progress workouts never skew metrics.
  SELECT COUNT(*)::INTEGER
  INTO v_total_sessions
  FROM public.workout_sessions ws
  WHERE ws.trainee_id = p_trainee_id
    AND ws.status IN ('completed', 'abandoned')
    AND ws.started_at >= v_start_date
    AND ws.started_at < v_end_date;

  IF v_total_sessions = 0 THEN
    RETURN;
  END IF;

  SELECT
    COALESCE(COUNT(*) FILTER (WHERE wel.status = 'completed'), 0)::INTEGER,
    COALESCE(COUNT(*) FILTER (WHERE wel.status = 'skipped'), 0)::INTEGER,
    COALESCE(COUNT(*) FILTER (WHERE wel.status = 'incomplete'), 0)::INTEGER
  INTO v_completed_ex, v_skipped_ex, v_incomplete_ex
  FROM public.workout_exercise_logs wel
  JOIN public.workout_sessions ws ON ws.id = wel.session_id
  WHERE ws.trainee_id = p_trainee_id
    AND ws.status IN ('completed', 'abandoned')
    AND ws.started_at >= v_start_date
    AND ws.started_at < v_end_date;

  SELECT
    COALESCE(COUNT(*), 0)::INTEGER,
    COALESCE(SUM(COALESCE(wsl.actual_repetitions, wsl.target_repetitions, 0)), 0)::INTEGER
  INTO v_total_sets, v_total_reps
  FROM public.workout_set_logs wsl
  JOIN public.workout_exercise_logs wel ON wel.id = wsl.exercise_log_id
  JOIN public.workout_sessions ws ON ws.id = wel.session_id
  WHERE ws.trainee_id = p_trainee_id
    AND ws.status IN ('completed', 'abandoned')
    AND wsl.is_completed = true
    AND ws.started_at >= v_start_date
    AND ws.started_at < v_end_date;

  v_total_ex := v_completed_ex + v_skipped_ex + v_incomplete_ex;
  IF v_total_ex > 0 THEN
    v_adherence := ROUND((v_completed_ex::NUMERIC / v_total_ex::NUMERIC) * 100, 2);
  END IF;

  INSERT INTO public.monthly_workout_summaries (
    trainee_id, month, year,
    total_sessions, completed_exercises, skipped_exercises, incomplete_exercises,
    adherence_percentage, total_sets, total_repetitions, updated_at
  ) VALUES (
    p_trainee_id, p_month, p_year,
    v_total_sessions, v_completed_ex, v_skipped_ex, v_incomplete_ex,
    v_adherence, v_total_sets, v_total_reps, now()
  )
  ON CONFLICT (trainee_id, month, year)
  DO UPDATE SET
    total_sessions = EXCLUDED.total_sessions,
    completed_exercises = EXCLUDED.completed_exercises,
    skipped_exercises = EXCLUDED.skipped_exercises,
    incomplete_exercises = EXCLUDED.incomplete_exercises,
    adherence_percentage = EXCLUDED.adherence_percentage,
    total_sets = EXCLUDED.total_sets,
    total_repetitions = EXCLUDED.total_repetitions,
    updated_at = now();
END;
$$;

REVOKE ALL ON FUNCTION public.refresh_trainee_monthly_workout_summary(UUID, INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.refresh_trainee_monthly_workout_summary(UUID, INTEGER, INTEGER) TO service_role;

-- Monthly workout summary batch generator (DST-safe in gym_timezone, service_role only).
CREATE OR REPLACE FUNCTION public.generate_monthly_workout_summaries(
  p_year INTEGER DEFAULT EXTRACT(YEAR FROM (now() AT TIME ZONE public.gym_timezone()))::INTEGER,
  p_month INTEGER DEFAULT EXTRACT(MONTH FROM (now() AT TIME ZONE public.gym_timezone()))::INTEGER
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_tz TEXT := public.gym_timezone();
  v_start_local TIMESTAMP := make_timestamp(p_year, p_month, 1, 0, 0, 0);
  v_start_date TIMESTAMPTZ := v_start_local AT TIME ZONE v_tz;
  v_end_date TIMESTAMPTZ := (v_start_local + interval '1 month') AT TIME ZONE v_tz;
  v_count INTEGER := 0;
  r RECORD;
BEGIN
  IF v_jwt_role IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'Forbidden: maintenance function requires service_role'
      USING ERRCODE = '42501';
  END IF;

  FOR r IN
    SELECT DISTINCT trainee_id
    FROM public.workout_sessions
    WHERE status IN ('completed', 'abandoned')
      AND started_at >= v_start_date
      AND started_at < v_end_date
  LOOP
    PERFORM public.refresh_trainee_monthly_workout_summary(r.trainee_id, p_year, p_month);
    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

-- Monthly nutrition summary batch generator aligned to gym_timezone + service_role guard.
CREATE OR REPLACE FUNCTION public.generate_monthly_nutrition_summaries(
  p_year INTEGER DEFAULT EXTRACT(YEAR FROM (now() AT TIME ZONE public.gym_timezone()))::INTEGER,
  p_month INTEGER DEFAULT EXTRACT(MONTH FROM (now() AT TIME ZONE public.gym_timezone()))::INTEGER
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_tz TEXT := public.gym_timezone();
  v_start_local TIMESTAMP := make_timestamp(p_year, p_month, 1, 0, 0, 0);
  v_end_local TIMESTAMP := v_start_local + interval '1 month';
  v_start_date TIMESTAMPTZ := v_start_local AT TIME ZONE v_tz;
  v_end_date TIMESTAMPTZ := v_end_local AT TIME ZONE v_tz;
  v_days_in_month INTEGER := EXTRACT(DAY FROM (v_end_local - interval '1 day'))::INTEGER;
  v_count INTEGER := 0;
  v_days_with_meals INTEGER;
  v_avg_calories NUMERIC(8,2);
  v_avg_protein NUMERIC(8,2);
  v_avg_carbs NUMERIC(8,2);
  v_adherence NUMERIC(5,2);
  r RECORD;
BEGIN
  IF v_jwt_role IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'Forbidden: maintenance function requires service_role'
      USING ERRCODE = '42501';
  END IF;

  FOR r IN
    SELECT DISTINCT trainee_id
    FROM public.meal_logs
    WHERE logged_at >= v_start_date AND logged_at < v_end_date
  LOOP
    SELECT COUNT(DISTINCT (logged_at AT TIME ZONE v_tz)::DATE)::INTEGER
    INTO v_days_with_meals
    FROM public.meal_logs
    WHERE trainee_id = r.trainee_id
      AND logged_at >= v_start_date AND logged_at < v_end_date;

    SELECT
      COALESCE(ROUND(SUM(calories) / NULLIF(v_days_with_meals, 0), 2), 0),
      COALESCE(ROUND(SUM(protein) / NULLIF(v_days_with_meals, 0), 2), 0),
      COALESCE(ROUND(SUM(carbs) / NULLIF(v_days_with_meals, 0), 2), 0)
    INTO v_avg_calories, v_avg_protein, v_avg_carbs
    FROM public.meal_logs
    WHERE trainee_id = r.trainee_id
      AND logged_at >= v_start_date AND logged_at < v_end_date;

    IF v_days_in_month > 0 THEN
      v_adherence := ROUND((v_days_with_meals::NUMERIC / v_days_in_month::NUMERIC) * 100, 2);
    ELSE
      v_adherence := 0;
    END IF;

    INSERT INTO public.monthly_nutrition_summaries (
      trainee_id, month, year,
      avg_daily_calories, avg_daily_protein, avg_daily_carbs,
      days_with_meals, adherence_percentage, updated_at
    ) VALUES (
      r.trainee_id, p_month, p_year,
      v_avg_calories, v_avg_protein, v_avg_carbs,
      v_days_with_meals, v_adherence, now()
    )
    ON CONFLICT (trainee_id, month, year)
    DO UPDATE SET
      avg_daily_calories = EXCLUDED.avg_daily_calories,
      avg_daily_protein = EXCLUDED.avg_daily_protein,
      avg_daily_carbs = EXCLUDED.avg_daily_carbs,
      days_with_meals = EXCLUDED.days_with_meals,
      adherence_percentage = EXCLUDED.adherence_percentage,
      updated_at = now();

    v_count := v_count + 1;
  END LOOP;

  RETURN v_count;
END;
$$;

-- 30-day detailed log pruner (DST-safe gym_timezone month boundary, service_role only):
--   - Rejects anon/authenticated callers even if mis-granted.
--   - Never prunes workout_sessions belonging to the still-open current Cairo month
--     (so 31-day months never lose day-1 data before the month closes).
--   - Never prunes currently in_progress sessions.
--   - Prunes workout_mutation_requests older than 30 days.
CREATE OR REPLACE FUNCTION public.cleanup_detailed_logs()
RETURNS TABLE(
  deleted_messages INTEGER,
  deleted_meal_logs INTEGER,
  deleted_workout_logs INTEGER
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_tz TEXT := public.gym_timezone();
  v_cutoff TIMESTAMPTZ := now() - interval '30 days';
  v_current_month_start TIMESTAMPTZ := date_trunc('month', now() AT TIME ZONE v_tz) AT TIME ZONE v_tz;
  v_msgs INTEGER := 0;
  v_meals INTEGER := 0;
  v_workouts INTEGER := 0;
BEGIN
  IF v_jwt_role IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'Forbidden: maintenance function requires service_role'
      USING ERRCODE = '42501';
  END IF;

  WITH deleted AS (
    DELETE FROM public.messages
    WHERE created_at < v_cutoff
    RETURNING id
  )
  SELECT COUNT(*)::INTEGER INTO v_msgs FROM deleted;

  WITH deleted AS (
    DELETE FROM public.meal_logs
    WHERE logged_at < v_cutoff
      AND logged_at < v_current_month_start
    RETURNING id
  )
  SELECT COUNT(*)::INTEGER INTO v_meals FROM deleted;

  WITH deleted AS (
    DELETE FROM public.workout_sessions
    WHERE created_at < v_cutoff
      AND started_at < v_current_month_start
      AND status <> 'in_progress'
    RETURNING id
  )
  SELECT COUNT(*)::INTEGER INTO v_workouts FROM deleted;

  DELETE FROM public.workout_mutation_requests
  WHERE created_at < v_cutoff;

  RETURN QUERY SELECT v_msgs, v_meals, v_workouts;
END;
$$;

-- Master daily maintenance routine (DST-safe gym_timezone, service_role / pg_cron only):
-- Refreshes BOTH prior Cairo month AND current Cairo month BEFORE pruning!
CREATE OR REPLACE FUNCTION public.run_daily_maintenance()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_tz TEXT := public.gym_timezone();
  v_now_local TIMESTAMP := now() AT TIME ZONE v_tz;
  v_prev_month_local TIMESTAMP := date_trunc('month', v_now_local) - interval '1 month';
  v_expired_subs INTEGER;
  v_prev_workout_sums INTEGER;
  v_curr_workout_sums INTEGER;
  v_prev_nutrition_sums INTEGER;
  v_curr_nutrition_sums INTEGER;
  v_pruned_records RECORD;
  v_rotated_photos INTEGER;
  v_year_end RECORD;
BEGIN
  IF v_jwt_role IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'Forbidden: maintenance function requires service_role'
      USING ERRCODE = '42501';
  END IF;

  v_expired_subs := public.process_subscription_expirations();

  -- Summarize prior Cairo calendar month AND current Cairo calendar month BEFORE pruning.
  v_prev_workout_sums := public.generate_monthly_workout_summaries(
    EXTRACT(YEAR FROM v_prev_month_local)::INTEGER,
    EXTRACT(MONTH FROM v_prev_month_local)::INTEGER
  );
  v_curr_workout_sums := public.generate_monthly_workout_summaries(
    EXTRACT(YEAR FROM v_now_local)::INTEGER,
    EXTRACT(MONTH FROM v_now_local)::INTEGER
  );
  v_prev_nutrition_sums := public.generate_monthly_nutrition_summaries(
    EXTRACT(YEAR FROM v_prev_month_local)::INTEGER,
    EXTRACT(MONTH FROM v_prev_month_local)::INTEGER
  );
  v_curr_nutrition_sums := public.generate_monthly_nutrition_summaries(
    EXTRACT(YEAR FROM v_now_local)::INTEGER,
    EXTRACT(MONTH FROM v_now_local)::INTEGER
  );

  SELECT * INTO v_pruned_records FROM public.cleanup_detailed_logs();
  v_rotated_photos := public.cleanup_progress_photos();
  SELECT * INTO v_year_end FROM public.cleanup_year_end_summaries();

  RETURN jsonb_build_object(
    'status', 'success',
    'timezone', v_tz,
    'timestamp', now(),
    'expired_subscriptions', v_expired_subs,
    'workout_summaries_updated', v_prev_workout_sums + v_curr_workout_sums,
    'nutrition_summaries_updated', v_prev_nutrition_sums + v_curr_nutrition_sums,
    'deleted_messages', v_pruned_records.deleted_messages,
    'deleted_meal_logs', v_pruned_records.deleted_meal_logs,
    'deleted_workout_logs', v_pruned_records.deleted_workout_logs,
    'rotated_progress_photos', v_rotated_photos,
    'pruned_previous_year_workout_summaries', v_year_end.deleted_workout_summaries,
    'pruned_previous_year_nutrition_summaries', v_year_end.deleted_nutrition_summaries
  );
END;
$$;

-- Lock down ALL 00002 maintenance functions to service_role only and pin search_path.
-- Note: cleanup_progress_photos() body from 00021 is preserved untouched.
ALTER FUNCTION public.process_subscription_expirations() SET search_path = pg_catalog, public;
ALTER FUNCTION public.cleanup_progress_photos() SET search_path = pg_catalog, public;
ALTER FUNCTION public.cleanup_year_end_summaries() SET search_path = pg_catalog, public;

REVOKE ALL ON FUNCTION public.process_subscription_expirations() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.generate_monthly_workout_summaries(INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.generate_monthly_nutrition_summaries(INTEGER, INTEGER) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cleanup_detailed_logs() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cleanup_progress_photos() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.cleanup_year_end_summaries() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.run_daily_maintenance() FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.process_subscription_expirations() TO service_role;
GRANT EXECUTE ON FUNCTION public.generate_monthly_workout_summaries(INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.generate_monthly_nutrition_summaries(INTEGER, INTEGER) TO service_role;
GRANT EXECUTE ON FUNCTION public.cleanup_detailed_logs() TO service_role;
GRANT EXECUTE ON FUNCTION public.cleanup_progress_photos() TO service_role;
GRANT EXECUTE ON FUNCTION public.cleanup_year_end_summaries() TO service_role;
GRANT EXECUTE ON FUNCTION public.run_daily_maintenance() TO service_role;


-- -----------------------------------------------------------------------------
-- 6. Trainee Workout Tracking RPCs (Idempotent, Validated, Concurrency-Safe)
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public._workout_session_payload(p_session_id UUID)
RETURNS JSONB
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
  SELECT jsonb_build_object(
    'id', ws.id,
    'trainee_id', ws.trainee_id,
    'workout_plan_id', ws.workout_plan_id,
    'workout_day_id', ws.workout_day_id,
    'plan_name_snapshot', ws.plan_name_snapshot,
    'day_name_snapshot', ws.day_name_snapshot,
    'status', ws.status,
    'started_at', ws.started_at,
    'completed_at', ws.completed_at,
    'ended_at', ws.ended_at,
    'created_at', ws.created_at,
    'exercise_logs', COALESCE((
      SELECT jsonb_agg(
        jsonb_build_object(
          'id', wel.id,
          'session_id', wel.session_id,
          'exercise_id', wel.exercise_id,
          'workout_plan_exercise_id', wel.workout_plan_exercise_id,
          'exercise_name_snapshot', wel.exercise_name_snapshot,
          'prescribed_sets', wel.prescribed_sets,
          'prescribed_repetitions', wel.prescribed_repetitions,
          'prescribed_rest_seconds', wel.prescribed_rest_seconds,
          'prescribed_notes', wel.prescribed_notes,
          'status', wel.status,
          'skip_reason', wel.skip_reason,
          'incomplete_reason', wel.incomplete_reason,
          'sort_order', wel.sort_order,
          'set_logs', COALESCE((
            SELECT jsonb_agg(
              jsonb_build_object(
                'id', wsl.id,
                'exercise_log_id', wsl.exercise_log_id,
                'set_number', wsl.set_number,
                'target_repetitions', wsl.target_repetitions,
                'actual_repetitions', wsl.actual_repetitions,
                'weight_kg', wsl.weight_kg,
                'is_completed', wsl.is_completed,
                'created_at', wsl.created_at,
                'updated_at', wsl.updated_at
              ) ORDER BY wsl.set_number ASC
            )
            FROM public.workout_set_logs wsl
            WHERE wsl.exercise_log_id = wel.id
          ), '[]'::jsonb)
        ) ORDER BY wel.sort_order ASC
      )
      FROM public.workout_exercise_logs wel
      WHERE wel.session_id = ws.id
    ), '[]'::jsonb)
  )
  FROM public.workout_sessions ws
  WHERE ws.id = p_session_id;
$$;

REVOKE ALL ON FUNCTION public._workout_session_payload(UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public._workout_session_payload(UUID) TO service_role;

-- RPC 1: Start a workout session (idempotent on p_request_id & p_session_id).
CREATE OR REPLACE FUNCTION public.start_workout_session(
  p_session_id UUID,
  p_request_id UUID,
  p_workout_plan_id UUID,
  p_workout_day_id UUID,
  p_started_at TIMESTAMPTZ DEFAULT now(),
  p_abandon_stale BOOLEAN DEFAULT true
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_caller UUID := auth.uid();
  v_tz TEXT := public.gym_timezone();
  v_existing_session_id UUID;
  v_active_session RECORD;
  v_plan RECORD;
  v_day RECORD;
  v_effective_started_at TIMESTAMPTZ := COALESCE(p_started_at, now());
  v_now TIMESTAMPTZ := now();
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user()
     OR public.get_user_role(v_caller) <> 'trainee'::public.user_role THEN
    RAISE EXCEPTION 'Only active trainees can start workout sessions'
      USING ERRCODE = '42501';
  END IF;

  IF p_session_id IS NULL OR p_request_id IS NULL
     OR p_workout_plan_id IS NULL OR p_workout_day_id IS NULL THEN
    RAISE EXCEPTION 'session_id, request_id, workout_plan_id, and workout_day_id are required'
      USING ERRCODE = '22023';
  END IF;

  IF v_effective_started_at < v_now - interval '7 days'
     OR v_effective_started_at > v_now + interval '15 minutes' THEN
    v_effective_started_at := v_now;
  END IF;

  PERFORM pg_advisory_xact_lock(hashtext('workout_session:' || v_caller::text));

  -- 1. Idempotent replay by request_id or session_id owned by caller.
  SELECT wmr.session_id INTO v_existing_session_id
  FROM public.workout_mutation_requests wmr
  WHERE wmr.request_id = p_request_id
    AND wmr.trainee_id = v_caller;

  IF v_existing_session_id IS NOT NULL THEN
    RETURN jsonb_build_object(
      'outcome', 'replayed',
      'session', public._workout_session_payload(v_existing_session_id)
    );
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.workout_sessions ws
    WHERE ws.id = p_session_id AND ws.trainee_id = v_caller
  ) THEN
    INSERT INTO public.workout_mutation_requests (request_id, trainee_id, session_id, operation)
    VALUES (p_request_id, v_caller, p_session_id, 'start')
    ON CONFLICT (request_id) DO NOTHING;

    RETURN jsonb_build_object(
      'outcome', 'replayed',
      'session', public._workout_session_payload(p_session_id)
    );
  END IF;

  -- 2. Verify plan & day ownership and active status.
  SELECT wp.id, wp.name, wp.trainee_id, wp.is_active
  INTO v_plan
  FROM public.workout_plans wp
  WHERE wp.id = p_workout_plan_id;

  IF NOT FOUND OR v_plan.trainee_id <> v_caller THEN
    RAISE EXCEPTION 'Workout plan not found for trainee' USING ERRCODE = '42501';
  END IF;

  IF NOT v_plan.is_active THEN
    RAISE EXCEPTION 'Cannot start a session for an inactive workout plan' USING ERRCODE = '22023';
  END IF;

  SELECT wd.id, wd.name, wd.workout_plan_id
  INTO v_day
  FROM public.workout_days wd
  WHERE wd.id = p_workout_day_id;

  IF NOT FOUND OR v_day.workout_plan_id <> v_plan.id THEN
    RAISE EXCEPTION 'Workout day does not belong to the selected plan' USING ERRCODE = '22023';
  END IF;

  -- 3. Check for an existing in_progress session using Africa/Cairo calendar date.
  SELECT ws.id, ws.started_at
  INTO v_active_session
  FROM public.workout_sessions ws
  WHERE ws.trainee_id = v_caller
    AND ws.status = 'in_progress'
  LIMIT 1;

  IF FOUND THEN
    IF p_abandon_stale
       AND (v_active_session.started_at AT TIME ZONE v_tz)::DATE
           < (v_effective_started_at AT TIME ZONE v_tz)::DATE THEN
      UPDATE public.workout_exercise_logs wel
      SET
        status = CASE
          WHEN stats.done_sets >= wel.prescribed_sets AND wel.prescribed_sets > 0
            THEN 'completed'::public.exercise_status
          WHEN stats.done_sets = 0
            THEN 'skipped'::public.exercise_status
          ELSE 'incomplete'::public.exercise_status
        END,
        skip_reason = CASE
          WHEN stats.done_sets = 0 THEN COALESCE(wel.skip_reason, 'Session abandoned on next day')
          ELSE wel.skip_reason
        END,
        incomplete_reason = CASE
          WHEN stats.done_sets > 0 AND (wel.prescribed_sets = 0 OR stats.done_sets < wel.prescribed_sets)
            THEN COALESCE(wel.incomplete_reason, format('Completed %s of %s sets', stats.done_sets, wel.prescribed_sets))
          ELSE NULL
        END
      FROM (
        SELECT
          wel_inner.id AS exercise_log_id,
          COALESCE(COUNT(wsl.id) FILTER (WHERE wsl.is_completed = true), 0)::INTEGER AS done_sets
        FROM public.workout_exercise_logs wel_inner
        LEFT JOIN public.workout_set_logs wsl ON wsl.exercise_log_id = wel_inner.id
        WHERE wel_inner.session_id = v_active_session.id
        GROUP BY wel_inner.id
      ) stats
      WHERE wel.id = stats.exercise_log_id;

      UPDATE public.workout_sessions
      SET status = 'abandoned', completed_at = NULL, ended_at = v_now
      WHERE id = v_active_session.id;

      PERFORM public.refresh_trainee_monthly_workout_summary(
        v_caller,
        EXTRACT(YEAR FROM (v_active_session.started_at AT TIME ZONE v_tz))::INTEGER,
        EXTRACT(MONTH FROM (v_active_session.started_at AT TIME ZONE v_tz))::INTEGER
      );
    ELSE
      RETURN jsonb_build_object(
        'outcome', 'active_session_exists',
        'session', public._workout_session_payload(v_active_session.id)
      );
    END IF;
  END IF;

  -- 4. Insert session and freeze all prescribed exercises as immutable snapshots.
  INSERT INTO public.workout_sessions (
    id, trainee_id, workout_plan_id, workout_day_id,
    plan_name_snapshot, day_name_snapshot,
    status, started_at, completed_at, ended_at
  ) VALUES (
    p_session_id, v_caller, v_plan.id, v_day.id,
    v_plan.name, v_day.name,
    'in_progress', v_effective_started_at, NULL, NULL
  );

  INSERT INTO public.workout_exercise_logs (
    session_id,
    exercise_id,
    workout_plan_exercise_id,
    exercise_name_snapshot,
    prescribed_sets,
    prescribed_repetitions,
    prescribed_rest_seconds,
    prescribed_notes,
    status,
    incomplete_reason,
    sort_order
  )
  SELECT
    p_session_id,
    wpe.exercise_id,
    wpe.id,
    COALESCE(e.name, 'Exercise'),
    GREATEST(COALESCE(wpe.sets, 0), 0),
    GREATEST(COALESCE(wpe.repetitions, 0), 0),
    120,
    wpe.notes,
    'incomplete'::public.exercise_status,
    'Session in progress',
    ROW_NUMBER() OVER (ORDER BY wpe.sort_order ASC, wpe.created_at ASC, wpe.id ASC) - 1
  FROM public.workout_plan_exercises wpe
  JOIN public.exercises e ON e.id = wpe.exercise_id
  WHERE wpe.workout_day_id = v_day.id;

  INSERT INTO public.workout_mutation_requests (request_id, trainee_id, session_id, operation)
  VALUES (p_request_id, v_caller, p_session_id, 'start');

  RETURN jsonb_build_object(
    'outcome', 'created',
    'session', public._workout_session_payload(p_session_id)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.start_workout_session(UUID, UUID, UUID, UUID, TIMESTAMPTZ, BOOLEAN) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.start_workout_session(UUID, UUID, UUID, UUID, TIMESTAMPTZ, BOOLEAN) TO authenticated;

-- RPC 2: Log or undo a set while session is in_progress (Option B: supports target-rep default + optional reps/weight edits).
CREATE OR REPLACE FUNCTION public.log_workout_set(
  p_request_id UUID,
  p_set_log_id UUID,
  p_session_id UUID,
  p_set_number INTEGER,
  p_is_completed BOOLEAN DEFAULT true,
  p_exercise_log_id UUID DEFAULT NULL,
  p_sort_order INTEGER DEFAULT NULL,
  p_actual_repetitions INTEGER DEFAULT NULL,
  p_weight_kg NUMERIC(6,2) DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_caller UUID := auth.uid();
  v_session RECORD;
  v_ex_log RECORD;
  v_max_sets INTEGER;
  v_completed_sets INTEGER;
  v_effective_reps INTEGER;
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user()
     OR public.get_user_role(v_caller) <> 'trainee'::public.user_role THEN
    RAISE EXCEPTION 'Only active trainees can log workout sets'
      USING ERRCODE = '42501';
  END IF;

  IF p_request_id IS NULL OR p_set_log_id IS NULL OR p_session_id IS NULL OR p_set_number IS NULL THEN
    RAISE EXCEPTION 'request_id, set_log_id, session_id, and set_number are required'
      USING ERRCODE = '22023';
  END IF;

  IF p_exercise_log_id IS NULL AND p_sort_order IS NULL THEN
    RAISE EXCEPTION 'Either exercise_log_id or sort_order must be supplied'
      USING ERRCODE = '22023';
  END IF;

  IF p_actual_repetitions IS NOT NULL AND (p_actual_repetitions < 0 OR p_actual_repetitions > 500) THEN
    RAISE EXCEPTION 'actual_repetitions must be between 0 and 500' USING ERRCODE = '22023';
  END IF;

  IF p_weight_kg IS NOT NULL AND (p_weight_kg < 0 OR p_weight_kg > 1500) THEN
    RAISE EXCEPTION 'weight_kg must be between 0 and 1500' USING ERRCODE = '22023';
  END IF;

  -- 1. Idempotent replay check.
  IF EXISTS (
    SELECT 1 FROM public.workout_mutation_requests wmr
    WHERE wmr.request_id = p_request_id AND wmr.trainee_id = v_caller
  ) THEN
    RETURN jsonb_build_object(
      'outcome', 'replayed',
      'session', public._workout_session_payload(p_session_id)
    );
  END IF;

  -- 2. Verify session ownership & active lifecycle state (blocks post-finish Undo/edits).
  SELECT ws.id, ws.trainee_id, ws.status
  INTO v_session
  FROM public.workout_sessions ws
  WHERE ws.id = p_session_id
  FOR UPDATE;

  IF NOT FOUND OR v_session.trainee_id <> v_caller THEN
    RAISE EXCEPTION 'Workout session not found for trainee' USING ERRCODE = '42501';
  END IF;

  IF v_session.status <> 'in_progress' THEN
    RAISE EXCEPTION 'Cannot modify sets on a finalized workout session' USING ERRCODE = '22023';
  END IF;

  -- 3. Resolve target exercise snapshot by ID or sort_order (supports offline-started sessions).
  IF p_exercise_log_id IS NOT NULL THEN
    SELECT * INTO v_ex_log
    FROM public.workout_exercise_logs wel
    WHERE wel.id = p_exercise_log_id
      AND wel.session_id = p_session_id;
  ELSE
    SELECT * INTO v_ex_log
    FROM public.workout_exercise_logs wel
    WHERE wel.session_id = p_session_id
      AND wel.sort_order = p_sort_order;
  END IF;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Exercise log not found in session' USING ERRCODE = '22023';
  END IF;

  -- 4. Validate set_number against immutable prescribed_sets.
  v_max_sets := GREATEST(v_ex_log.prescribed_sets, 1);
  IF p_set_number < 1 OR p_set_number > v_max_sets THEN
    RAISE EXCEPTION 'set_number % is out of prescribed range 1..%', p_set_number, v_max_sets
      USING ERRCODE = '22023';
  END IF;

  -- Target repetitions always come from the immutable snapshot, never client input.
  v_effective_reps := CASE
    WHEN COALESCE(p_is_completed, true) THEN COALESCE(p_actual_repetitions, v_ex_log.prescribed_repetitions)
    ELSE p_actual_repetitions
  END;

  -- 5. Upsert set row idempotently.
  INSERT INTO public.workout_set_logs (
    id, exercise_log_id, set_number, target_repetitions,
    actual_repetitions, weight_kg, is_completed, updated_at
  ) VALUES (
    p_set_log_id, v_ex_log.id, p_set_number, v_ex_log.prescribed_repetitions,
    v_effective_reps, p_weight_kg, COALESCE(p_is_completed, true), now()
  )
  ON CONFLICT (exercise_log_id, set_number)
  DO UPDATE SET
    target_repetitions = EXCLUDED.target_repetitions,
    actual_repetitions = EXCLUDED.actual_repetitions,
    weight_kg = EXCLUDED.weight_kg,
    is_completed = EXCLUDED.is_completed,
    updated_at = now();

  -- 6. Recompute exercise log status from completed sets.
  SELECT COUNT(*)::INTEGER
  INTO v_completed_sets
  FROM public.workout_set_logs wsl
  WHERE wsl.exercise_log_id = v_ex_log.id
    AND wsl.is_completed = true;

  UPDATE public.workout_exercise_logs
  SET
    status = CASE
      WHEN v_ex_log.prescribed_sets > 0 AND v_completed_sets >= v_ex_log.prescribed_sets
        THEN 'completed'::public.exercise_status
      ELSE 'incomplete'::public.exercise_status
    END,
    incomplete_reason = CASE
      WHEN v_ex_log.prescribed_sets > 0 AND v_completed_sets >= v_ex_log.prescribed_sets
        THEN NULL
      ELSE 'Session in progress'
    END
  WHERE id = v_ex_log.id;

  INSERT INTO public.workout_mutation_requests (request_id, trainee_id, session_id, operation)
  VALUES (p_request_id, v_caller, p_session_id, 'log_set');

  RETURN jsonb_build_object(
    'outcome', 'saved',
    'session', public._workout_session_payload(p_session_id)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.log_workout_set(UUID, UUID, UUID, INTEGER, BOOLEAN, UUID, INTEGER, INTEGER, NUMERIC) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.log_workout_set(UUID, UUID, UUID, INTEGER, BOOLEAN, UUID, INTEGER, INTEGER, NUMERIC) TO authenticated;

-- RPC 3: Finish (complete or abandon) a workout session and refresh Africa/Cairo monthly summary.
CREATE OR REPLACE FUNCTION public.finish_workout_session(
  p_request_id UUID,
  p_session_id UUID,
  p_final_status TEXT,
  p_ended_at TIMESTAMPTZ DEFAULT now()
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_caller UUID := auth.uid();
  v_tz TEXT := public.gym_timezone();
  v_session RECORD;
  v_target_status public.workout_session_status;
  v_effective_ended_at TIMESTAMPTZ := COALESCE(p_ended_at, now());
  v_now TIMESTAMPTZ := now();
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user()
     OR public.get_user_role(v_caller) <> 'trainee'::public.user_role THEN
    RAISE EXCEPTION 'Only active trainees can finish workout sessions'
      USING ERRCODE = '42501';
  END IF;

  IF p_request_id IS NULL OR p_session_id IS NULL
     OR p_final_status NOT IN ('completed', 'abandoned') THEN
    RAISE EXCEPTION 'Valid request_id, session_id, and final_status (completed|abandoned) are required'
      USING ERRCODE = '22023';
  END IF;

  v_target_status := p_final_status::public.workout_session_status;

  SELECT * INTO v_session
  FROM public.workout_sessions ws
  WHERE ws.id = p_session_id
  FOR UPDATE;

  IF NOT FOUND OR v_session.trainee_id <> v_caller THEN
    RAISE EXCEPTION 'Workout session not found for trainee' USING ERRCODE = '42501';
  END IF;

  -- Idempotent replay when already in the requested terminal status.
  IF v_session.status = v_target_status THEN
    INSERT INTO public.workout_mutation_requests (request_id, trainee_id, session_id, operation)
    VALUES (p_request_id, v_caller, p_session_id, 'finish')
    ON CONFLICT (request_id) DO NOTHING;

    RETURN jsonb_build_object(
      'outcome', 'replayed',
      'session', public._workout_session_payload(p_session_id)
    );
  END IF;

  -- Terminal states are immutable across conflicting transitions.
  IF v_session.status <> 'in_progress' THEN
    RAISE EXCEPTION 'Session is already finalized as %', v_session.status
      USING ERRCODE = '22023';
  END IF;

  IF v_effective_ended_at < v_session.started_at OR v_effective_ended_at > v_now + interval '15 minutes' THEN
    v_effective_ended_at := GREATEST(v_now, v_session.started_at);
  END IF;

  -- Finalize per-exercise statuses based on completed sets vs prescribed sets.
  UPDATE public.workout_exercise_logs wel
  SET
    status = CASE
      WHEN wel.prescribed_sets > 0 AND stats.done_sets >= wel.prescribed_sets
        THEN 'completed'::public.exercise_status
      WHEN stats.done_sets = 0
        THEN 'skipped'::public.exercise_status
      ELSE 'incomplete'::public.exercise_status
    END,
    skip_reason = CASE
      WHEN stats.done_sets = 0 THEN
        CASE
          WHEN v_target_status = 'abandoned' THEN 'Session ended early'
          ELSE 'Not performed'
        END
      ELSE NULL
    END,
    incomplete_reason = CASE
      WHEN stats.done_sets > 0 AND (wel.prescribed_sets = 0 OR stats.done_sets < wel.prescribed_sets) THEN
        format('Completed %s of %s sets', stats.done_sets, wel.prescribed_sets)
      ELSE NULL
    END
  FROM (
    SELECT
      wel_inner.id AS exercise_log_id,
      COALESCE(COUNT(wsl.id) FILTER (WHERE wsl.is_completed = true), 0)::INTEGER AS done_sets
    FROM public.workout_exercise_logs wel_inner
    LEFT JOIN public.workout_set_logs wsl ON wsl.exercise_log_id = wel_inner.id
    WHERE wel_inner.session_id = p_session_id
    GROUP BY wel_inner.id
  ) stats
  WHERE wel.id = stats.exercise_log_id;

  UPDATE public.workout_sessions
  SET
    status = v_target_status,
    completed_at = CASE WHEN v_target_status = 'completed' THEN v_effective_ended_at ELSE NULL END,
    ended_at = v_effective_ended_at
  WHERE id = p_session_id;

  INSERT INTO public.workout_mutation_requests (request_id, trainee_id, session_id, operation)
  VALUES (p_request_id, v_caller, p_session_id, 'finish')
  ON CONFLICT (request_id) DO NOTHING;

  -- Refresh trainee's Africa/Cairo monthly summary immediately so Web Performance updates live.
  PERFORM public.refresh_trainee_monthly_workout_summary(
    v_caller,
    EXTRACT(YEAR FROM (v_session.started_at AT TIME ZONE v_tz))::INTEGER,
    EXTRACT(MONTH FROM (v_session.started_at AT TIME ZONE v_tz))::INTEGER
  );

  RETURN jsonb_build_object(
    'outcome', 'finalized',
    'session', public._workout_session_payload(p_session_id)
  );
END;
$$;

REVOKE ALL ON FUNCTION public.finish_workout_session(UUID, UUID, TEXT, TIMESTAMPTZ) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.finish_workout_session(UUID, UUID, TEXT, TIMESTAMPTZ) TO authenticated;

COMMIT;
