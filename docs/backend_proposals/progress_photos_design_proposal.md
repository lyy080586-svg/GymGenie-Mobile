# Progress Photos — Revised Design & Backend Proposal (v2)

**Status:** Revised proposal awaiting your SQL + Option B compression approval.  
**Live DB / Production:** Untouched — **nothing applied**, and mobile photo upload is **NOT shipped** until `00021` is approved, applied, and verified on staging (due to the `cleanup_progress_photos()` bug in `00002`).  
**Proposed SQL:**
- Forward migration: [00021_progress_photos_monthly_rolling_pair.sql](00021_progress_photos_monthly_rolling_pair.sql)
- Safe non-destructive rollback: [00021_rollback.sql](00021_rollback.sql)
- Coordinated Web patch branch (unmerged): `feat/progress-photos-rolling-pair` in `GymGenie-Web` (`main` untouched).

---

## 1. Direct Answers to Your Review Questions

### Q1. Existing same-month `before` + `after` rows vs. `UNIQUE(trainee_id, year, month)` & Storage Cleanup Queue

Before `00021` adds `UNIQUE (trainee_id, year, month)`, **Step 2 of the migration runs two transactional CTEs** inside the same `BEGIN ... COMMIT` block (lines 52–96):

1. **Same-month deduplication (`duplicate_month_rows`, lines 52–73):**
   - Partitions existing rows by `(trainee_id, year, month)` ordered by `uploaded_at DESC, id DESC`.
   - Keeps `rn = 1` (the most recently uploaded photo in that month) and **deletes all rows with `rn > 1`** (for example, if a month had both an older `before` row and a newer `after` row, the newer row is kept and the older row is deleted).
   - Every deleted row's `(storage_path, trainee_id)` is returned via `DELETE ... RETURNING` and inserted into `public.progress_photo_storage_deletions` (`ON CONFLICT (storage_path) DO NOTHING`).
2. **Max-2-per-trainee cap (`excess_trainee_rows`, lines 75–96):**
   - Partitions remaining rows by `trainee_id` ordered by `year DESC, month DESC, uploaded_at DESC, id DESC`.
   - Keeps the 2 most recent months (`rn <= 2`), deletes `rn > 2`, and inserts their `(storage_path, trainee_id)` into `public.progress_photo_storage_deletions`.
3. **Storage file cleanup for queued legacy files:**
   - Because Postgres migrations cannot directly call Supabase Storage HTTP endpoints, `00021` durably records every pruned `storage_path` in `public.progress_photo_storage_deletions`.
   - The `scheduled-maintenance` Edge Function (running with `service_role`) drains `public.progress_photo_storage_deletions` where `queued_at < now() - INTERVAL '5 minutes'`, calls `supabase.storage.from('progress-photos').remove(paths)` in batches of 100, and deletes the successfully removed rows from the ledger.
4. **Legacy `storage_path` format pre-check (staging step):**
   - Before running `00021` on staging/prod, run a read-only check verifying no legacy row violates `<trainee_id>/<YYYY>/<MM>/<filename>.<ext>`:
     ```sql
     SELECT id, trainee_id, year, month, storage_path
     FROM public.progress_photos
     WHERE storage_path NOT LIKE trainee_id::text || '/' || year::text || '/' || LPAD(month::text, 2, '0') || '/%'
        OR storage_path LIKE '%..%'
        OR storage_path LIKE '%//%'
        OR storage_path !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9]{4}/(0[1-9]|1[0-2])/[0-9a-zA-Z_-]+\.(jpg|jpeg|png|webp)$';
     ```
   - If that query returns 0 rows, `00021` runs cleanly without constraint failures.

---

### Q2. Which Timezone Decides the Month (Egypt Midnight on the 1st)?

**Design choice implemented in `00021` (lines 304–316): Client local `(year, month)` validated against the real-world IANA timezone window `[UTC-12h, UTC+14h]`.**

- The client sends its local device `(p_year, p_month)`.
- The server computes:
  ```sql
  v_min_ym := (EXTRACT(YEAR FROM (v_now_utc - INTERVAL '12 hours'))::INTEGER * 100)
            + EXTRACT(MONTH FROM (v_now_utc - INTERVAL '12 hours'))::INTEGER;
  v_max_ym := (EXTRACT(YEAR FROM (v_now_utc + INTERVAL '14 hours'))::INTEGER * 100)
            + EXTRACT(MONTH FROM (v_now_utc + INTERVAL '14 hours'))::INTEGER;
  ```
- **Egypt midnight trace (`Africa/Cairo` = `UTC+2` standard, `UTC+3` summer DST):**
  - Suppose a trainee in Egypt uploads at **00:01 local on Dec 1, 2026**:
    - Server UTC clock is `2026-11-30 22:01 UTC` (or `21:01 UTC` during DST).
    - `v_now_utc - 12h` = `2026-11-30 10:01 UTC` → `v_min_ym = 202611`.
    - `v_now_utc + 14h` = `2026-12-01 12:01 UTC` → `v_max_ym = 202612`.
    - Trainee sends `(2026, 12)` (`v_target_ym = 202612`) → **Accepted** and saved cleanly under **Dec 2026**!
  - Suppose the same trainee uploads at **23:59 local on Nov 30, 2026**:
    - Server UTC clock is `2026-11-30 21:59 UTC`, trainee sends `(2026, 11)` → **Accepted** under **Nov 2026**!
  - Suppose a tampered client tries to backdate to **Oct 2026** (`202610`) or future-date to **Jan 2027** (`202701`) → **Rejected** (`ERRCODE = '22023'`).
- **Why this over a single hardcoded server timezone:** It handles Egypt (`UTC+2` and `UTC+3` DST) accurately AND keeps working if a trainee travels abroad or a gym operates outside Egypt.
- **Alternative if you prefer strict Egypt-only server time:** If you want the server to ignore the client clock completely, we can remove `p_year`/`p_month` parameters and compute `EXTRACT(YEAR/MONTH FROM now() AT TIME ZONE 'Africa/Cairo')` inside the RPC. Let me know if you prefer fixed `Africa/Cairo` over the validated client-local window.

---

### Q3. `SECURITY DEFINER` Audit of `upsert_monthly_progress_photo` & `acknowledge_progress_photo_cleanup`

Every security invariant is explicitly enforced inside `00021_progress_photos_monthly_rolling_pair.sql`:

| Security Requirement | `upsert_monthly_progress_photo` (lines 257–412) | `acknowledge_progress_photo_cleanup` (lines 419–457) |
|---|---|---|
| **Fixed `search_path`** | `SET search_path = pg_catalog, public` (line 273) | `SET search_path = pg_catalog, public` (line 425) |
| **`auth.uid()` check** | `v_caller UUID := auth.uid(); IF v_caller IS NULL THEN RAISE EXCEPTION ... '28000'` (lines 276, 286–288) | `v_caller UUID := auth.uid(); IF v_caller IS NULL THEN RAISE EXCEPTION ... '28000'` (lines 428, 431–433) |
| **Active trainee role check** | `NOT public.is_active_user() OR public.is_owner(v_caller) OR public.get_user_role(v_caller) <> 'trainee'::public.user_role` → `'42501'` (lines 290–294) | `NOT public.is_active_user() OR public.is_owner(v_caller) OR public.get_user_role(v_caller) <> 'trainee'::public.user_role` → `'42501'` (lines 435–439) |
| **`storage_path` matches `(trainee, year, month)` + traversal guard** | `p_storage_path LIKE v_caller::text \|\| '/' \|\| p_year::text \|\| '/' \|\| LPAD(p_month::text, 2, '0') \|\| '/%'`, rejects `%..%` and `%//%`, and enforces full `<uuid>/<YYYY>/<MM>/<uuid>.(jpg\|png\|webp)` regex (lines 318–324); table `CHECK` mirrors ownership + `year`/`month` prefix (lines 146–154) | Only deletes rows matching `WHERE d.trainee_id = v_caller AND d.storage_path = ANY(p_storage_paths)` (lines 446–449) |
| **Function execute grants** | `REVOKE ALL ... FROM PUBLIC, anon; GRANT EXECUTE ... TO authenticated;` (lines 411–412) | `REVOKE ALL ... FROM PUBLIC, anon; GRANT EXECUTE ... TO authenticated;` (lines 456–457) |

---

### Q4. Access Control on `progress_photo_storage_deletions` & Safe Client Acknowledgment

- **Who can read/write `public.progress_photo_storage_deletions` directly:**
  - `ALTER TABLE public.progress_photo_storage_deletions ENABLE ROW LEVEL SECURITY;` (line 42) with **zero RLS policies** defined on the table.
  - `REVOKE ALL ON TABLE public.progress_photo_storage_deletions FROM PUBLIC, anon, authenticated;` (line 44).
  - Result: **No `anon` or `authenticated` user (trainee, trainer, or owner) can directly `SELECT`, `INSERT`, `UPDATE`, or `DELETE` any row.** Only `postgres` / `service_role` (used by `scheduled-maintenance` and `admin-delete-user`) and the two `SECURITY DEFINER` RPCs can access the table.
- **How the client acknowledges cleanup without touching other users' rows:**
  - After `upsert_monthly_progress_photo` returns `obsolete_storage_paths`, the trainee client deletes those exact paths from Supabase Storage (gated by `storage.objects` RLS: `(storage.foldername(name))[1] = auth.uid()::text`) and then calls `public.acknowledge_progress_photo_cleanup(obsolete_storage_paths)`.
  - Inside the RPC (lines 445–451), the deletion is strictly scoped:
    ```sql
    DELETE FROM public.progress_photo_storage_deletions d
    WHERE d.trainee_id = v_caller
      AND d.storage_path = ANY(p_storage_paths)
    ```
  - Because `v_caller := auth.uid()` is never taken from client input, passing another user's `storage_path` affects **0 rows** and leaks nothing.

---

## 2. Image Compression & GPS EXIF Audit (Option A Failed Verification → Proposing Option B)

Per your instructions, we audited the installed `image_picker: ^1.2.1` platform implementations in the pub cache to verify whether Option A (`maxWidth` / `imageQuality`) can guarantee output size and GPS EXIF removal.

### Finding: Option A (`image_picker`) **CANNOT** guarantee GPS EXIF removal
1. **Android (`image_picker_android-0.8.13+1/.../ExifDataCopier.java`, lines 100–120):**
   - After resizing/re-encoding a JPEG, Android's `ImageResizer` explicitly invokes `ExifDataCopier.copyExif(...)`, which **copies GPS and camera identifying metadata onto the resized image**, including:
     - `TAG_GPS_LATITUDE`, `TAG_GPS_LATITUDE_REF`, `TAG_GPS_LONGITUDE`, `TAG_GPS_LONGITUDE_REF`
     - `TAG_GPS_ALTITUDE`, `TAG_GPS_ALTITUDE_REF`, `TAG_GPS_TIMESTAMP`, `TAG_GPS_DATESTAMP`
     - `TAG_CAMERA_OWNER_NAME`, `TAG_BODY_SERIAL_NUMBER`, `TAG_MAKE`, `TAG_MODEL`
2. **iOS (`image_picker_ios-0.8.13/.../FLTImagePickerMetaDataUtil.m`, lines 44–73):**
   - `getMetaDataFromImageData:` extracts the full ImageIO metadata dictionary (including `{GPS}`), and `imageFromImage:withMetaData:` re-attaches it to the resized JPEG.
3. **Web (`image_picker_for_web-3.1.0/lib/src/image_resizer.dart`, lines 88–105):**
   - Only re-encodes via HTML Canvas when resize criteria trigger, and does not enforce a byte-size ceiling or second-pass compression.

Because progress photos are sensitive private body photos, preserving home/gym GPS coordinates in uploaded files is a privacy defect.

### Formal Proposal: **Option B** (Awaiting Your Approval)
- **Dependency:** `flutter_image_compress: ^2.5.1` (BSD/MIT, actively maintained by FlutterCandies, supports Android, iOS, macOS, Web).
- **Behavior:**
  - Native resize to max `1440 × 1440 px`, JPEG quality `80`, **`keepExif: false`** (explicitly drops all EXIF/GPS/camera tags while baking orientation into pixels via `autoCorrectionAngle: true`).
  - Automatic second pass at quality `70` if output exceeds `1 MB` (target average **150–350 KB**; ~500 KB per trainee for 2 photos).
  - Plus a **pure-Dart JPEG APP1/EXIF stripping & size verification guard** in unit tests so we can prove in CI that **0 GPS/EXIF bytes** remain and compressed output stays under the `1 MB` cap across all platforms (including Web).

---

## 3. Verification Against Real Migrations (`00001`–`00018`)

- **Table `public.progress_photos` (`00001:424-433`):** `id`, `trainee_id`, `photo_type`, `storage_path`, `month`, `year`, `uploaded_at`; currently `UNIQUE(trainee_id, photo_type, month, year)`.
- **Current RLS (`00007:162-210`, `00008:124-131`):** Active-user guard + trainee `SELECT/INSERT/UPDATE/DELETE` (currently checked via `NOT is_owner` instead of `role = 'trainee'`, fixed in `00021`), assigned trainer `SELECT` only, owner denied everywhere.
- **Critical retention bug (`00002:343-360`):** `public.cleanup_progress_photos()` (invoked daily by `run_daily_maintenance()`) currently deletes every row with `(year, month) < current month`, which would delete every trainee's **Before** photo on the 1st of each month. `00021` replaces it with a rolling `rn > 2` cleanup that queues pruned paths into `progress_photo_storage_deletions`.
- **Storage bucket `progress-photos` (`00003:18`, `00007:96-156`, `00008:189-205`):** Private (`public = false`), `10 MB` limit, `['image/jpeg', 'image/png', 'image/webp']`, owner blocked, assigned trainer `SELECT` only, trainee CRUD under `<auth.uid()>/`.

---

## 4. Data Model, Crash-Safe Flow, Signed URLs & `admin-delete-user` Fix

- **Date-ordered rolling pair:** Query ordered by `(year ASC, month ASC, uploaded_at ASC) LIMIT 2`. `1` photo → baseline **Before**; `2` photos → oldest is **Before**, newest is **After**. Zero row rewrites on month rotation.
- **Crash-safe sequence:**
  1. Compress (`<=1440px`, JPEG q80/q70, `<=1 MB`) & strip EXIF/GPS.
  2. Upload new file (`<trainee_id>/<YYYY>/<MM>/<uuid>.jpg`, `upsert: false`). Failure leaves existing photos untouched.
  3. Call `upsert_monthly_progress_photo(newPath, year, month)`. Atomic per-trainee `pg_advisory_xact_lock`, updates/inserts row, deletes `rn > 2`, queues obsolete paths in `progress_photo_storage_deletions`. On failure, client removes `newPath`.
  4. Delete `obsolete_storage_paths` from Storage, then call `acknowledge_progress_photo_cleanup`. Any client crash before step 4 is healed by `scheduled-maintenance`.
- **Signed URL TTL:** Lowered from `3600s` to **`300s` (5 minutes)** on both Mobile and Web; memory-only rendering on Mobile (no disk cache, evicted on sign-out).
- **Client path validation fix:** Strict regex `^[0-9a-f-]{36}/[0-9]{4}/(0[1-9]|1[0-2])/[0-9a-zA-Z_-]+\.(jpg|jpeg|png|webp)$`, rejecting `..`/`//`, allowing assigned trainers read-only signed URLs (with Storage RLS authoritative).
- **`admin-delete-user` nested folder fix (`GymGenie-Supabase/supabase/functions/admin-delete-user/index.ts:181-193`):** Replace non-recursive `.list(targetUserId)` with paginated recursive listing + DB `progress_photos` & `progress_photo_storage_deletions` path union, deleting in batches of 100.

---

## 5. Coordinated `GymGenie-Web` Patch (Unmerged Branch)

Prepared on branch **`feat/progress-photos-rolling-pair`** in `GymGenie-Web` (`main` untouched):
- `src/services/progressPhotoService.ts`: queries latest 2 photos ordered chronologically `(year ASC, month ASC, uploaded_at ASC)` instead of filtering to the current month, maps oldest → `before` / newest → `after`, and lowers signed URL expiry to `300s`.
- `src/pages/trainer/ProgressPhotosPage.tsx` & `src/locales/{en,ar}/common.json`: removes `"Current month only"` / `"Start of month"` / `"End of month"` labels and renders each photo's actual localized `Month Year` (e.g., *Nov 2026* / *Dec 2026*).

---

## 6. Staging Verification & Rollback Checklist

1. Run the legacy `storage_path` pre-check query on staging.
2. Apply `00021_progress_photos_monthly_rolling_pair.sql` on staging only.
3. Verify:
   - Month 1 upload → 1 row, 300s signed URL, assigned trainer read-only access, owner 0 rows & Storage 403.
   - Same-month retake → 1 row updated, old file deleted & acknowledged.
   - Month 2 upload → 2 rows (Before = Month 1, After = Month 2).
   - Month 3 upload → 2 rows (Before = Month 2, After = Month 3); Month 1 row & file deleted.
   - Egypt `00:01` boundary test (`p_month` = next month within `+14h` UTC window succeeds; `-2 months` rejected).
   - Direct `SELECT`/`DELETE` on `progress_photo_storage_deletions` as authenticated user fails with permission denied; calling `acknowledge_progress_photo_cleanup` with another user's path returns `0`.
   - `SELECT public.run_daily_maintenance();` leaves both photos intact.
   - Updated `admin-delete-user` removes all nested `<uid>/<YYYY>/<MM>/*` files.
4. Rollback verification: run `00021_rollback.sql` on staging and confirm existing `progress_photos` rows remain intact.
