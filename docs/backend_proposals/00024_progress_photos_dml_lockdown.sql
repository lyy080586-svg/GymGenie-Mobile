-- =============================================================================
-- GymGenie — Proposed Migration 00024: Lock Down Direct INSERT/UPDATE on
-- `public.progress_photos` & Harden `cleanup_progress_photos()`
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY TO PRODUCTION BEFORE TESTING ON A
--         STAGING PROJECT BUILT FROM A PRODUCTION SCHEMA DUMP.
--
-- Problem addressed:
--   Applied migration 00021 kept trainee direct INSERT and UPDATE policies on
--   `public.progress_photos` (and left authenticated table INSERT/UPDATE grants
--   in place). A trainee calling PostgREST directly could:
--     1. Bypass `upsert_monthly_progress_photo()`'s current-month validation.
--     2. Insert more than 2 rows across months, bypassing the 2-photo cap until
--        the daily maintenance job runs.
--     3. Overwrite `storage_path` without queueing the replaced file in
--        `public.progress_photo_storage_deletions`, leaking orphaned files.
--
-- Fix:
--   1. Revoke direct INSERT and UPDATE privileges on `public.progress_photos`
--      from `authenticated` (and revoke all from `PUBLIC`/`anon`), keeping only
--      SELECT and DELETE. Drop `progress_photos_trainee_insert` and
--      `progress_photos_trainee_update` so every upload/retake MUST go through
--      `public.upsert_monthly_progress_photo(...)`.
--   2. Add a defense-in-depth BEFORE DELETE trigger on `public.progress_photos`
--      that queues any deleted row's `storage_path` into
--      `public.progress_photo_storage_deletions`, so even a direct trainee
--      DELETE never leaks an orphaned file in Storage.
--   3. Explicitly grant `ALL` on `public.progress_photo_storage_deletions` to
--      `service_role` and add the `anon`/`authenticated` JWT role guard inside
--      `public.cleanup_progress_photos()` (matching 00022 v2's pattern).
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Lock down direct INSERT & UPDATE on `public.progress_photos`
--    Keep SELECT (trainee + assigned trainer) and DELETE (active trainee own rows).
-- -----------------------------------------------------------------------------

REVOKE ALL ON TABLE public.progress_photos FROM PUBLIC, anon, authenticated;
GRANT SELECT, DELETE ON TABLE public.progress_photos TO authenticated;
GRANT ALL ON TABLE public.progress_photos TO service_role;

DROP POLICY IF EXISTS progress_photos_trainee_insert ON public.progress_photos;
DROP POLICY IF EXISTS progress_photos_trainee_update ON public.progress_photos;

-- Ensure SELECT policies require active user and deny owners/unassigned trainers.
DROP POLICY IF EXISTS progress_photos_trainee_select ON public.progress_photos;
CREATE POLICY progress_photos_trainee_select ON public.progress_photos
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
    AND trainee_id = auth.uid()
  );

DROP POLICY IF EXISTS progress_photos_trainer_select ON public.progress_photos;
CREATE POLICY progress_photos_trainer_select ON public.progress_photos
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND public.is_trainer_of(auth.uid(), trainee_id)
  );

-- Keep trainee DELETE policy (hardened in 00021) for explicit own-photo removal.
DROP POLICY IF EXISTS progress_photos_trainee_delete ON public.progress_photos;
CREATE POLICY progress_photos_trainee_delete ON public.progress_photos
  FOR DELETE TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
    AND trainee_id = auth.uid()
  );

-- -----------------------------------------------------------------------------
-- 2. Queue deleted `progress_photos` storage paths automatically on DELETE
--    Prevents Storage orphan leaks if a trainee uses direct DELETE.
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.queue_deleted_progress_photo_storage()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF OLD.storage_path IS NOT NULL AND btrim(OLD.storage_path) <> '' THEN
    INSERT INTO public.progress_photo_storage_deletions (storage_path, trainee_id)
    VALUES (OLD.storage_path, OLD.trainee_id)
    ON CONFLICT (storage_path) DO NOTHING;
  END IF;
  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION public.queue_deleted_progress_photo_storage() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.queue_deleted_progress_photo_storage() TO service_role;

DROP TRIGGER IF EXISTS trg_progress_photos_queue_storage_delete ON public.progress_photos;
CREATE TRIGGER trg_progress_photos_queue_storage_delete
  AFTER DELETE ON public.progress_photos
  FOR EACH ROW
  EXECUTE FUNCTION public.queue_deleted_progress_photo_storage();

-- -----------------------------------------------------------------------------
-- 3. Explicit `service_role` grant on cleanup ledger + runtime guard on
--    `public.cleanup_progress_photos()`
-- -----------------------------------------------------------------------------

GRANT ALL ON TABLE public.progress_photo_storage_deletions TO service_role;

CREATE OR REPLACE FUNCTION public.cleanup_progress_photos()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_deleted INTEGER := 0;
BEGIN
  IF v_jwt_role IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'Forbidden: maintenance function requires service_role'
      USING ERRCODE = '42501';
  END IF;

  WITH ranked AS (
    SELECT
      id,
      trainee_id,
      storage_path,
      ROW_NUMBER() OVER (
        PARTITION BY trainee_id
        ORDER BY year DESC, month DESC, uploaded_at DESC, id DESC
      ) AS rn
    FROM public.progress_photos
  ),
  deleted AS (
    DELETE FROM public.progress_photos p
    USING ranked r
    WHERE p.id = r.id
      AND r.rn > 2
    RETURNING p.trainee_id, p.storage_path
  ),
  queued AS (
    INSERT INTO public.progress_photo_storage_deletions (storage_path, trainee_id)
    SELECT storage_path, trainee_id
    FROM deleted
    ON CONFLICT (storage_path) DO NOTHING
    RETURNING 1
  )
  SELECT COUNT(*)::INTEGER INTO v_deleted FROM deleted;

  RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_progress_photos() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_progress_photos() TO service_role;

COMMIT;
