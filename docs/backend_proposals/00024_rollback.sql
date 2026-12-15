-- =============================================================================
-- GymGenie — Safe Non-Destructive Rollback for Proposed Migration 00024
-- =============================================================================
-- STATUS: PROPOSAL ONLY — DO NOT APPLY WITHOUT EXPLICIT APPROVAL.
--
-- Restores the 00021 direct trainee INSERT/UPDATE policies and grants on
-- `public.progress_photos` without dropping any rows or tables, while keeping
-- `cleanup_progress_photos()` restricted to `service_role`.
-- =============================================================================

BEGIN;

DROP TRIGGER IF EXISTS trg_progress_photos_queue_storage_delete ON public.progress_photos;
DROP FUNCTION IF EXISTS public.queue_deleted_progress_photo_storage();

GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public.progress_photos TO authenticated;

DROP POLICY IF EXISTS progress_photos_trainee_insert ON public.progress_photos;
CREATE POLICY progress_photos_trainee_insert ON public.progress_photos
  FOR INSERT TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
    AND trainee_id = auth.uid()
  );

DROP POLICY IF EXISTS progress_photos_trainee_update ON public.progress_photos;
CREATE POLICY progress_photos_trainee_update ON public.progress_photos
  FOR UPDATE TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
    AND trainee_id = auth.uid()
  )
  WITH CHECK (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
    AND trainee_id = auth.uid()
  );

COMMIT;
