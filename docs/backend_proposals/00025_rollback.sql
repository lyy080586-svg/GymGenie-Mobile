-- =============================================================================
-- GymGenie — Rollback for Proposed Migration 00025
-- =============================================================================
-- Non-destructive rollback: drops 00025 helper functions and restores prior
-- `storage.objects` and `progress_photos` policies. Does NOT drop any tables
-- or delete any photo rows.
-- =============================================================================

BEGIN;

DROP FUNCTION IF EXISTS public.list_orphaned_progress_photo_objects(INTERVAL, INTEGER);

-- Restore 00021 storage.objects policies (without strict path regex / soft cap / active SELECT)
DROP POLICY IF EXISTS "Trainees can view their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can view their own progress photos"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND NOT public.is_owner(auth.uid())
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "Assigned trainers can view trainee progress photos" ON storage.objects;
CREATE POLICY "Assigned trainers can view trainee progress photos"
ON storage.objects FOR SELECT
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND (
    CASE
      WHEN (storage.foldername(name))[1] ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      THEN public.is_trainer_of(auth.uid(), ((storage.foldername(name))[1])::UUID)
      ELSE false
    END
  )
);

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
  AND name NOT LIKE '%..%'
);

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
)
WITH CHECK (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
  AND (storage.foldername(name))[1] = auth.uid()::text
  AND name NOT LIKE '%..%'
);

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
);

DROP FUNCTION IF EXISTS public.count_trainee_progress_photo_objects(UUID);
DROP FUNCTION IF EXISTS public.is_valid_progress_photo_storage_path(UUID, TEXT);

-- Restore 00024 trainer SELECT policy
DROP POLICY IF EXISTS progress_photos_trainer_select ON public.progress_photos;
CREATE POLICY progress_photos_trainer_select ON public.progress_photos
  FOR SELECT TO authenticated
  USING (
    public.is_active_user()
    AND public.is_trainer_of(auth.uid(), trainee_id)
  );

-- Restore 00024 trigger body (note: trainee_id remains nullable if NULL rows exist)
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

COMMIT;
