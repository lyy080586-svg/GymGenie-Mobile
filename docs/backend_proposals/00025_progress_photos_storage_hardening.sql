-- =============================================================================
-- GymGenie — Proposed Migration 00025: Progress Photos Storage Hardening,
-- Cascade-Delete Fix & Orphan-Discovery Helper
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY TO PRODUCTION BEFORE TESTING ON A
--         STAGING PROJECT BUILT FROM A PRODUCTION SCHEMA DUMP.
--
-- Builds cleanly on top of frozen Production migrations 00021, 00022 v2, 00024.
-- Re-runnable / idempotent.
--
-- Changes:
--   1. Fix LIVE 00024 bug (R9): make `progress_photo_storage_deletions.trainee_id`
--      nullable with `ON DELETE SET NULL` and guard `queue_deleted_progress_photo_storage()`
--      so cascading deletes from `admin-delete-user` never fail with 23503 and
--      never drop queued Storage paths before `scheduled-maintenance` drains them.
--   2. Restore defense-in-depth `NOT is_owner` + `role = 'trainer'` on
--      `progress_photos_trainer_select` (R10).
--   3. Harden `storage.objects` RLS policies for bucket `progress-photos` (R11):
--      - Require strict path pattern `<uid>/<yyyy>/<mm>/<uuid>.<ext>` and
--        allowed extensions (`jpg`, `jpeg`, `png`, `webp`) on INSERT and UPDATE.
--      - Add `public.is_active_user()`, `NOT public.is_owner(auth.uid())`, and
--        `role = 'trainee'` to trainee SELECT (blocks deactivated trainees from
--        generating new signed URLs or downloading via JWT).
--      - Add `public.is_active_user()`, `NOT public.is_owner(auth.uid())`, and
--        `role = 'trainer'` to assigned trainer SELECT.
--      - Enforce a soft per-trainee Storage folder ceiling (< 6 objects) via a
--        SECURITY DEFINER counter helper so bulk flooding is blocked while
--        leaving headroom for atomic upload-before-replace (3 live objects)
--        plus transient client cleanup failures before 24h maintenance runs.
--   4. Add `service_role`-only `public.list_orphaned_progress_photo_objects(...)`
--      so `scheduled-maintenance` can find objects in `progress-photos` older
--      than 24 hours with no `public.progress_photos` row in O(1) queries and
--      delete them through the official Supabase Storage API.
-- =============================================================================

BEGIN;

-- -----------------------------------------------------------------------------
-- 1. Fix R9 (00024 ON DELETE CASCADE 23503 failure on user deletion)
-- -----------------------------------------------------------------------------

ALTER TABLE public.progress_photo_storage_deletions
  ALTER COLUMN trainee_id DROP NOT NULL;

ALTER TABLE public.progress_photo_storage_deletions
  DROP CONSTRAINT IF EXISTS progress_photo_storage_deletions_trainee_id_fkey;

ALTER TABLE public.progress_photo_storage_deletions
  ADD CONSTRAINT progress_photo_storage_deletions_trainee_id_fkey
  FOREIGN KEY (trainee_id)
  REFERENCES public.profiles(id)
  ON DELETE SET NULL;

CREATE OR REPLACE FUNCTION public.queue_deleted_progress_photo_storage()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_trainee_id UUID;
BEGIN
  IF OLD.storage_path IS NOT NULL AND btrim(OLD.storage_path) <> '' THEN
    -- During ON DELETE CASCADE from `public.profiles` (admin-delete-user),
    -- the parent profile row is already gone when this AFTER DELETE trigger
    -- runs. Store NULL for trainee_id so the FK never raises 23503 and the
    -- storage_path still gets drained by scheduled-maintenance.
    IF EXISTS (SELECT 1 FROM public.profiles p WHERE p.id = OLD.trainee_id) THEN
      v_trainee_id := OLD.trainee_id;
    ELSE
      v_trainee_id := NULL;
    END IF;

    INSERT INTO public.progress_photo_storage_deletions (storage_path, trainee_id)
    VALUES (OLD.storage_path, v_trainee_id)
    ON CONFLICT (storage_path) DO NOTHING;
  END IF;
  RETURN OLD;
END;
$$;

REVOKE ALL ON FUNCTION public.queue_deleted_progress_photo_storage() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.queue_deleted_progress_photo_storage() TO service_role;

-- -----------------------------------------------------------------------------
-- 2. Fix R10: Restore defense-in-depth owner block & trainer role check on
--    `public.progress_photos` trainer SELECT policy
-- -----------------------------------------------------------------------------

DROP POLICY IF EXISTS progress_photos_trainer_select ON public.progress_photos;
CREATE POLICY progress_photos_trainer_select ON public.progress_photos
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainer'::public.user_role
    AND public.is_trainer_of(auth.uid(), trainee_id)
  );

-- -----------------------------------------------------------------------------
-- 3. Soft per-folder Storage object counter & strict path helper
-- -----------------------------------------------------------------------------
-- Note on per-folder object limits:
--   - A strict cap of 2 breaks atomic upload-before-replace (which requires 3
--     objects momentarily: Before + After + new upload before RPC runs).
--   - A trigger on `storage.objects` is not practical in managed Supabase
--     because `storage.objects` is owned by `supabase_storage_admin`.
--   - A soft cap of < 6 objects inside `<uid>/%` evaluated in `WITH CHECK` is
--     lightweight (uses the `(bucket_id, name)` prefix index) and blocks bulk
--     storage flooding, while 24-hour orphan cleanup in `scheduled-maintenance`
--     guarantees convergence back to <= 2 objects.

CREATE OR REPLACE FUNCTION public.is_valid_progress_photo_storage_path(
  p_owner_id UUID,
  p_object_name TEXT
)
RETURNS BOOLEAN
LANGUAGE sql
IMMUTABLE
SET search_path = pg_catalog, public
AS $$
  SELECT p_owner_id IS NOT NULL
    AND p_object_name IS NOT NULL
    AND p_object_name NOT LIKE '%..%'
    AND p_object_name NOT LIKE '%//%'
    AND p_object_name LIKE (lower(p_owner_id::text) || '/%')
    AND p_object_name ~* (
      '^'
      || lower(p_owner_id::text)
      || '/20[0-9]{2}/(0[1-9]|1[0-2])/'
      || '[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}'
      || '\.(jpg|jpeg|png|webp)$'
    );
$$;

REVOKE ALL ON FUNCTION public.is_valid_progress_photo_storage_path(UUID, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_valid_progress_photo_storage_path(UUID, TEXT) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.count_trainee_progress_photo_objects(
  p_trainee_id UUID
)
RETURNS INTEGER
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, storage
AS $$
DECLARE
  v_caller UUID := auth.uid();
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_count INTEGER := 0;
BEGIN
  -- Prevent callers from enumerating another user's object count.
  IF v_jwt_role IN ('anon', 'authenticated')
     AND (v_caller IS NULL OR v_caller <> p_trainee_id) THEN
    RAISE EXCEPTION 'Forbidden' USING ERRCODE = '42501';
  END IF;

  SELECT COUNT(*)::INTEGER
  INTO v_count
  FROM storage.objects o
  WHERE o.bucket_id = 'progress-photos'
    AND o.name LIKE (lower(p_trainee_id::text) || '/%');

  RETURN v_count;
END;
$$;

REVOKE ALL ON FUNCTION public.count_trainee_progress_photo_objects(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.count_trainee_progress_photo_objects(UUID) TO authenticated, service_role;

-- -----------------------------------------------------------------------------
-- 4. Hardened `storage.objects` RLS policies for `progress-photos`
-- -----------------------------------------------------------------------------

-- 4a. Trainee SELECT: add is_active_user() + role='trainee' + NOT is_owner
DROP POLICY IF EXISTS "Trainees can view their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can view their own progress photos"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
  AND (storage.foldername(name))[1] = auth.uid()::text
  AND name NOT LIKE '%..%'
);

-- 4b. Assigned trainer SELECT: enforce active trainer + NOT is_owner
DROP POLICY IF EXISTS "Assigned trainers can view trainee progress photos" ON storage.objects;
CREATE POLICY "Assigned trainers can view trainee progress photos"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainer'::public.user_role
  AND name NOT LIKE '%..%'
  AND (
    CASE
      WHEN (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      THEN public.is_trainer_of(auth.uid(), ((storage.foldername(name))[1])::UUID)
      ELSE false
    END
  )
);

-- 4c. Trainee INSERT: strict `<uid>/<yyyy>/<mm>/<uuid>.<ext>` + soft folder cap (< 6)
DROP POLICY IF EXISTS "Trainees can upload their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can upload their own progress photos"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
  AND (storage.foldername(name))[1] = auth.uid()::text
  AND public.is_valid_progress_photo_storage_path(auth.uid(), name)
  AND public.count_trainee_progress_photo_objects(auth.uid()) < 6
);

-- 4d. Trainee UPDATE: keep locked to the exact same path pattern (or drop if upsert is never needed)
DROP POLICY IF EXISTS "Trainees can update their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can update their own progress photos"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
  AND (storage.foldername(name))[1] = auth.uid()::text
  AND public.is_valid_progress_photo_storage_path(auth.uid(), name)
)
WITH CHECK (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
  AND (storage.foldername(name))[1] = auth.uid()::text
  AND public.is_valid_progress_photo_storage_path(auth.uid(), name)
);

-- 4e. Trainee DELETE: active trainee own folder only
DROP POLICY IF EXISTS "Trainees can delete their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can delete their own progress photos"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
  AND (storage.foldername(name))[1] = auth.uid()::text
  AND name NOT LIKE '%..%'
);

-- -----------------------------------------------------------------------------
-- 5. Service-role-only orphan discovery helper for `scheduled-maintenance`
--    Lists objects in `progress-photos` with no `public.progress_photos` row
--    older than `p_older_than` (default 24 hours). SQL ONLY reads; the Edge
--    Function deletes objects via the official Storage API (`storage.remove`).
-- -----------------------------------------------------------------------------

CREATE OR REPLACE FUNCTION public.list_orphaned_progress_photo_objects(
  p_older_than INTERVAL DEFAULT INTERVAL '24 hours',
  p_limit      INTEGER  DEFAULT 100
)
RETURNS TABLE (
  storage_path TEXT,
  created_at   TIMESTAMPTZ
)
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, storage
AS $$
DECLARE
  v_jwt_role TEXT := COALESCE(current_setting('request.jwt.claim.role', true), '');
  v_limit    INTEGER := LEAST(GREATEST(COALESCE(p_limit, 100), 1), 500);
  v_cutoff   TIMESTAMPTZ := now() - COALESCE(p_older_than, INTERVAL '24 hours');
BEGIN
  IF v_jwt_role IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'Forbidden: maintenance function requires service_role'
      USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT o.name::TEXT AS storage_path,
         o.created_at
  FROM storage.objects o
  LEFT JOIN public.progress_photos p
    ON p.storage_path = o.name
  WHERE o.bucket_id = 'progress-photos'
    AND o.created_at < v_cutoff
    AND p.id IS NULL
  ORDER BY o.created_at ASC
  LIMIT v_limit;
END;
$$;

REVOKE ALL ON FUNCTION public.list_orphaned_progress_photo_objects(INTERVAL, INTEGER) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.list_orphaned_progress_photo_objects(INTERVAL, INTEGER) TO service_role;

COMMIT;
