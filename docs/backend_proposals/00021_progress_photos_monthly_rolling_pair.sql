-- ============================================================================
-- PROPOSED Migration: 00021_progress_photos_monthly_rolling_pair.sql
--
-- Status: PROPOSAL ONLY — DO NOT APPLY TO ANY LIVE DATABASE WITHOUT APPROVAL.
--         Safe to run on top of applied migrations 00001–00018 (and 00019–00020).
--         Idempotent / re-runnable.
--
-- Purpose:
--   1. Transition `public.progress_photos` to the 1-photo-per-month, max-2-photos
--      rolling pair model (ordered by date: oldest = "Before", newest = "After").
--   2. Preserve the existing `photo_type` column (defaulting to 'after') for
--      rollback safety and transitional compatibility while making date ordering
--      `(year ASC, month ASC, uploaded_at ASC)` authoritative.
--   3. Deduplicate any legacy same-month pairs / >2-photo histories safely before
--      applying `UNIQUE (trainee_id, year, month)`, recording pruned storage paths
--      in `public.progress_photo_storage_deletions` for out-of-band storage cleanup.
--   4. Enforce `storage_path` ownership & traversal protection at the DB level
--      and tighten trainee write RLS policies to `role = 'trainee'`.
--   5. Provide atomic `public.upsert_monthly_progress_photo(...)` and
--      `public.acknowledge_progress_photo_cleanup(...)` RPCs so uploading a new
--      photo can never lose an existing photo on failure or concurrency races.
--   6. Fix `public.cleanup_progress_photos()` (invoked daily by
--      `public.run_daily_maintenance()`) so it NEVER deletes a trainee's 2 most
--      recent progress photos on month rollover.
-- ============================================================================

BEGIN;

-- ----------------------------------------------------------------------------
-- 1. Storage cleanup ledger for orphaned / rotated files
--    Service-role / scheduled-maintenance only; zero authenticated policies.
-- ----------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.progress_photo_storage_deletions (
  storage_path TEXT        PRIMARY KEY,
  trainee_id   UUID        NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  queued_at    TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_progress_photo_storage_deletions_queued_at
  ON public.progress_photo_storage_deletions(queued_at);

ALTER TABLE public.progress_photo_storage_deletions ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.progress_photo_storage_deletions FROM PUBLIC, anon, authenticated;

-- ----------------------------------------------------------------------------
-- 2. Legacy data normalization before adding UNIQUE (trainee_id, year, month)
--    a) Keep at most 1 row per (trainee_id, year, month) — newest `uploaded_at`.
--    b) Keep at most 2 rows per trainee — newest `(year, month, uploaded_at)`.
--    Queue any pruned `storage_path`s so `scheduled-maintenance` deletes them.
-- ----------------------------------------------------------------------------
WITH duplicate_month_rows AS (
  SELECT
    id,
    trainee_id,
    storage_path,
    ROW_NUMBER() OVER (
      PARTITION BY trainee_id, year, month
      ORDER BY uploaded_at DESC, id DESC
    ) AS rn
  FROM public.progress_photos
),
pruned_duplicates AS (
  DELETE FROM public.progress_photos p
  USING duplicate_month_rows d
  WHERE p.id = d.id
    AND d.rn > 1
  RETURNING p.trainee_id, p.storage_path
)
INSERT INTO public.progress_photo_storage_deletions (storage_path, trainee_id)
SELECT storage_path, trainee_id
FROM pruned_duplicates
ON CONFLICT (storage_path) DO NOTHING;

WITH excess_trainee_rows AS (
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
pruned_excess AS (
  DELETE FROM public.progress_photos p
  USING excess_trainee_rows e
  WHERE p.id = e.id
    AND e.rn > 2
  RETURNING p.trainee_id, p.storage_path
)
INSERT INTO public.progress_photo_storage_deletions (storage_path, trainee_id)
SELECT storage_path, trainee_id
FROM pruned_excess
ON CONFLICT (storage_path) DO NOTHING;

-- ----------------------------------------------------------------------------
-- 3. Constraints & Indexes on `public.progress_photos`
-- ----------------------------------------------------------------------------
-- Default `photo_type` to 'after' while keeping the column non-null for
-- rollback safety; ordering by `(year, month, uploaded_at)` is authoritative.
ALTER TABLE public.progress_photos
  ALTER COLUMN photo_type SET DEFAULT 'after'::public.photo_type;

-- Replace `(trainee_id, photo_type, month, year)` uniqueness with
-- `(trainee_id, year, month)` (one photo per calendar month per trainee).
ALTER TABLE public.progress_photos
  DROP CONSTRAINT IF EXISTS progress_photos_trainee_id_photo_type_month_year_key;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.progress_photos'::regclass
      AND conname = 'progress_photos_trainee_year_month_key'
  ) THEN
    ALTER TABLE public.progress_photos
      ADD CONSTRAINT progress_photos_trainee_year_month_key
      UNIQUE (trainee_id, year, month);
  END IF;
END $$;

-- Validate `year` bounds and strict `storage_path` isolation (no traversal,
-- must belong to `<trainee_id>/<YYYY>/<MM>/<filename>.<ext>`).
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.progress_photos'::regclass
      AND conname = 'progress_photos_year_check'
  ) THEN
    ALTER TABLE public.progress_photos
      ADD CONSTRAINT progress_photos_year_check
      CHECK (year BETWEEN 2000 AND 2100);
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM pg_constraint
    WHERE conrelid = 'public.progress_photos'::regclass
      AND conname = 'progress_photos_storage_path_check'
  ) THEN
    ALTER TABLE public.progress_photos
      ADD CONSTRAINT progress_photos_storage_path_check
      CHECK (
        storage_path LIKE trainee_id::text || '/' || year::text || '/' || LPAD(month::text, 2, '0') || '/%'
        AND storage_path NOT LIKE '%..%'
        AND storage_path NOT LIKE '%//%'
        AND storage_path ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9]{4}/(0[1-9]|1[0-2])/[0-9a-zA-Z_-]+\.(jpg|jpeg|png|webp)$'
      );
  END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_progress_photos_trainee_chronological
  ON public.progress_photos (trainee_id, year ASC, month ASC, uploaded_at ASC);

-- ----------------------------------------------------------------------------
-- 4. Tighten RLS on `public.progress_photos` and `storage.objects`
--    Explicitly require `get_user_role(auth.uid()) = 'trainee'` on trainee
--    write paths (so trainers cannot insert/update/delete rows under their own
--    UUID, and owners remain strictly denied everywhere).
-- ----------------------------------------------------------------------------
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

DROP POLICY IF EXISTS progress_photos_trainee_delete ON public.progress_photos;
CREATE POLICY progress_photos_trainee_delete ON public.progress_photos
  FOR DELETE TO authenticated
  USING (
    public.is_active_user()
    AND NOT public.is_owner(auth.uid())
    AND public.get_user_role(auth.uid()) = 'trainee'::public.user_role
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

-- ----------------------------------------------------------------------------
-- 5. Atomic Upload / Rotation RPC: `public.upsert_monthly_progress_photo`
--    Called AFTER the new file has been uploaded to Storage (`upsert: false`).
--    - Locks per trainee (`pg_advisory_xact_lock`) to serialize concurrent uploads.
--    - Same month: replaces that month's `storage_path` and queues old path.
--    - New month: inserts row, deletes any rows ranked > 2 chronologically,
--      and queues deleted `storage_path`s.
--    - Returns the saved row plus `obsolete_storage_paths` for immediate
--      client-side Storage deletion.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.upsert_monthly_progress_photo(
  p_storage_path TEXT,
  p_year         INTEGER,
  p_month        INTEGER
)
RETURNS TABLE (
  photo_id               UUID,
  trainee_id             UUID,
  storage_path           TEXT,
  month                  INTEGER,
  year                   INTEGER,
  uploaded_at            TIMESTAMPTZ,
  obsolete_storage_paths TEXT[]
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_caller        UUID := auth.uid();
  v_now_utc       TIMESTAMPTZ := now();
  v_min_ym        INTEGER;
  v_max_ym        INTEGER;
  v_target_ym     INTEGER;
  v_existing      RECORD;
  v_saved         RECORD;
  v_obsolete      TEXT[] := ARRAY[]::TEXT[];
  v_pruned_paths  TEXT[] := ARRAY[]::TEXT[];
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user()
     OR public.is_owner(v_caller)
     OR public.get_user_role(v_caller) <> 'trainee'::public.user_role THEN
    RAISE EXCEPTION 'Only active trainees can upload progress photos' USING ERRCODE = '42501';
  END IF;

  IF p_month IS NULL OR p_month < 1 OR p_month > 12 THEN
    RAISE EXCEPTION 'Month must be between 1 and 12' USING ERRCODE = '22023';
  END IF;

  IF p_year IS NULL OR p_year < 2000 OR p_year > 2100 THEN
    RAISE EXCEPTION 'Year is out of valid range' USING ERRCODE = '22023';
  END IF;

  -- Allow the exact real-world IANA timezone span (UTC-12 to UTC+14) around
  -- server UTC time so trainees in Egypt (UTC+2 / UTC+3 DST) uploading at
  -- 00:01 on the 1st land cleanly in their local month without allowing
  -- arbitrary backdating or future-dating.
  v_min_ym := (EXTRACT(YEAR FROM (v_now_utc - INTERVAL '12 hours'))::INTEGER * 100)
            + EXTRACT(MONTH FROM (v_now_utc - INTERVAL '12 hours'))::INTEGER;
  v_max_ym := (EXTRACT(YEAR FROM (v_now_utc + INTERVAL '14 hours'))::INTEGER * 100)
            + EXTRACT(MONTH FROM (v_now_utc + INTERVAL '14 hours'))::INTEGER;
  v_target_ym := (p_year * 100) + p_month;

  IF v_target_ym < v_min_ym OR v_target_ym > v_max_ym THEN
    RAISE EXCEPTION 'Progress photos may only be uploaded for the current month' USING ERRCODE = '22023';
  END IF;

  IF p_storage_path IS NULL
     OR p_storage_path NOT LIKE (v_caller::text || '/' || p_year::text || '/' || LPAD(p_month::text, 2, '0') || '/%')
     OR p_storage_path LIKE '%..%'
     OR p_storage_path LIKE '%//%'
     OR p_storage_path !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9]{4}/(0[1-9]|1[0-2])/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\.(jpg|png|webp)$' THEN
    RAISE EXCEPTION 'Invalid progress photo storage path' USING ERRCODE = '22023';
  END IF;

  -- Serialize concurrent uploads for the same trainee within this transaction.
  PERFORM pg_advisory_xact_lock(hashtext('progress_photos:' || v_caller::text));

  SELECT p.id, p.storage_path
  INTO v_existing
  FROM public.progress_photos p
  WHERE p.trainee_id = v_caller
    AND p.year = p_year
    AND p.month = p_month
  FOR UPDATE;

  IF FOUND THEN
    -- Same-month retake: update existing row in place and schedule old file deletion.
    IF v_existing.storage_path <> p_storage_path THEN
      v_obsolete := array_append(v_obsolete, v_existing.storage_path);
    END IF;

    UPDATE public.progress_photos p
    SET storage_path = p_storage_path,
        uploaded_at  = v_now_utc
    WHERE p.id = v_existing.id
    RETURNING p.id, p.trainee_id, p.storage_path, p.month, p.year, p.uploaded_at
    INTO v_saved;
  ELSE
    -- New month: insert new row, then prune any rows beyond the 2 newest months.
    INSERT INTO public.progress_photos (
      trainee_id,
      photo_type,
      storage_path,
      month,
      year,
      uploaded_at
    ) VALUES (
      v_caller,
      'after'::public.photo_type,
      p_storage_path,
      p_month,
      p_year,
      v_now_utc
    )
    RETURNING id, trainee_id, storage_path, month, year, uploaded_at
    INTO v_saved;

    WITH ranked AS (
      SELECT
        p.id,
        p.storage_path,
        ROW_NUMBER() OVER (
          ORDER BY p.year DESC, p.month DESC, p.uploaded_at DESC, p.id DESC
        ) AS rn
      FROM public.progress_photos p
      WHERE p.trainee_id = v_caller
    ),
    deleted_rows AS (
      DELETE FROM public.progress_photos p
      USING ranked r
      WHERE p.id = r.id
        AND r.rn > 2
      RETURNING p.storage_path
    )
    SELECT COALESCE(array_agg(d.storage_path), ARRAY[]::TEXT[])
    INTO v_pruned_paths
    FROM deleted_rows d;

    v_obsolete := v_obsolete || v_pruned_paths;
  END IF;

  -- Record obsolete paths in the durable cleanup ledger so a client crash
  -- before Storage deletion never leaks files permanently.
  IF array_length(v_obsolete, 1) IS NOT NULL THEN
    INSERT INTO public.progress_photo_storage_deletions (storage_path, trainee_id)
    SELECT DISTINCT unnest(v_obsolete), v_caller
    ON CONFLICT (storage_path) DO NOTHING;
  END IF;

  RETURN QUERY
  SELECT
    v_saved.id,
    v_saved.trainee_id,
    v_saved.storage_path,
    v_saved.month,
    v_saved.year,
    v_saved.uploaded_at,
    v_obsolete;
END;
$$;

REVOKE ALL ON FUNCTION public.upsert_monthly_progress_photo(TEXT, INTEGER, INTEGER) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.upsert_monthly_progress_photo(TEXT, INTEGER, INTEGER) TO authenticated;

-- ----------------------------------------------------------------------------
-- 6. Client cleanup acknowledgment RPC
--    Called after the trainee successfully removes `obsolete_storage_paths`
--    from Supabase Storage so `scheduled-maintenance` does not retry them.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.acknowledge_progress_photo_cleanup(
  p_storage_paths TEXT[]
)
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_caller  UUID := auth.uid();
  v_removed INTEGER := 0;
BEGIN
  IF v_caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user()
     OR public.is_owner(v_caller)
     OR public.get_user_role(v_caller) <> 'trainee'::public.user_role THEN
    RAISE EXCEPTION 'Forbidden' USING ERRCODE = '42501';
  END IF;

  IF p_storage_paths IS NULL OR array_length(p_storage_paths, 1) IS NULL THEN
    RETURN 0;
  END IF;

  WITH deleted AS (
    DELETE FROM public.progress_photo_storage_deletions d
    WHERE d.trainee_id = v_caller
      AND d.storage_path = ANY(p_storage_paths)
    RETURNING 1
  )
  SELECT COUNT(*)::INTEGER INTO v_removed FROM deleted;

  RETURN v_removed;
END;
$$;

REVOKE ALL ON FUNCTION public.acknowledge_progress_photo_cleanup(TEXT[]) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.acknowledge_progress_photo_cleanup(TEXT[]) TO authenticated;

-- ----------------------------------------------------------------------------
-- 7. Fix `public.cleanup_progress_photos()` called by `run_daily_maintenance()`
--    CRITICAL: Previously (00002) deleted all rows where (year, month) < current
--    month, which would wipe out every trainee's "Before" photo on the 1st of
--    every month! Now enforces the rolling max-2-photos invariant instead and
--    queues any pruned paths for Storage deletion.
-- ----------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.cleanup_progress_photos()
RETURNS INTEGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  v_deleted INTEGER := 0;
BEGIN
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

COMMIT;
