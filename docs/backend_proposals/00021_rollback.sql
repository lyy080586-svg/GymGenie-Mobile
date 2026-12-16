-- ============================================================================
-- PROPOSED Rollback: 00021_rollback.sql
--
-- Status: PROPOSAL ONLY — Safe non-destructive rollback for
--         00021_progress_photos_monthly_rolling_pair.sql.
--         Preserves `public.progress_photos` and all existing user rows!
-- ============================================================================

BEGIN;

-- 1. Drop new RPCs and storage cleanup ledger
DROP FUNCTION IF EXISTS public.acknowledge_progress_photo_cleanup(TEXT[]);
DROP FUNCTION IF EXISTS public.upsert_monthly_progress_photo(TEXT, INTEGER, INTEGER);
DROP TABLE IF EXISTS public.progress_photo_storage_deletions;

-- 2. Restore original `public.cleanup_progress_photos()` (from 00002)
CREATE OR REPLACE FUNCTION public.cleanup_progress_photos()
RETURNS INTEGER AS $$
DECLARE
  v_current_month INTEGER := EXTRACT(MONTH FROM CURRENT_DATE)::INTEGER;
  v_current_year  INTEGER := EXTRACT(YEAR FROM CURRENT_DATE)::INTEGER;
  v_deleted       INTEGER := 0;
BEGIN
  WITH deleted AS (
    DELETE FROM public.progress_photos
    WHERE year < v_current_year
       OR (year = v_current_year AND month < v_current_month)
    RETURNING id
  )
  SELECT COUNT(*)::INTEGER INTO v_deleted FROM deleted;

  RETURN v_deleted;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 3. Restore original constraints & indexes on `public.progress_photos`
DROP INDEX IF EXISTS public.idx_progress_photos_trainee_chronological;

ALTER TABLE public.progress_photos
  DROP CONSTRAINT IF EXISTS progress_photos_storage_path_check;

ALTER TABLE public.progress_photos
  DROP CONSTRAINT IF EXISTS progress_photos_year_check;

ALTER TABLE public.progress_photos
  DROP CONSTRAINT IF EXISTS progress_photos_trainee_year_month_key;

ALTER TABLE public.progress_photos
  ALTER COLUMN photo_type DROP DEFAULT;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.progress_photos'::regclass
      AND conname = 'progress_photos_trainee_id_photo_type_month_year_key'
  ) THEN
    ALTER TABLE public.progress_photos
      ADD CONSTRAINT progress_photos_trainee_id_photo_type_month_year_key
      UNIQUE (trainee_id, photo_type, month, year);
  END IF;
END $$;

-- 4. Restore `00007` + `00008` RLS policies on `public.progress_photos` and `storage.objects`
DROP POLICY IF EXISTS progress_photos_trainee_insert ON public.progress_photos;
CREATE POLICY progress_photos_trainee_insert ON public.progress_photos
  FOR INSERT TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND trainee_id = auth.uid()
  );

DROP POLICY IF EXISTS progress_photos_trainee_update ON public.progress_photos;
CREATE POLICY progress_photos_trainee_update ON public.progress_photos
  FOR UPDATE TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND trainee_id = auth.uid()
  )
  WITH CHECK (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND trainee_id = auth.uid()
  );

DROP POLICY IF EXISTS progress_photos_trainee_delete ON public.progress_photos;
CREATE POLICY progress_photos_trainee_delete ON public.progress_photos
  FOR DELETE TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND trainee_id = auth.uid()
  );

DROP POLICY IF EXISTS "Trainees can upload their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can upload their own progress photos"
ON storage.objects FOR INSERT
TO authenticated
WITH CHECK (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "Trainees can update their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can update their own progress photos"
ON storage.objects FOR UPDATE
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND (storage.foldername(name))[1] = auth.uid()::text
)
WITH CHECK (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND (storage.foldername(name))[1] = auth.uid()::text
);

DROP POLICY IF EXISTS "Trainees can delete their own progress photos" ON storage.objects;
CREATE POLICY "Trainees can delete their own progress photos"
ON storage.objects FOR DELETE
TO authenticated
USING (
  bucket_id = 'progress-photos'
  AND public.is_active_user()
  AND NOT public.is_owner(auth.uid())
  AND (storage.foldername(name))[1] = auth.uid()::text
);

COMMIT;
