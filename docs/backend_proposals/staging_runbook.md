# GymGenie Staging Environment & Migration Verification Runbook

**Audience:** Project owner / operator (written step by step, no DevOps background assumed).  
**Last updated:** 2026-12-16  
**Golden rule:** **Never run untested SQL, Edge Function deploys, or test scripts against Production.** Every change must pass completely on a separate **Staging** Supabase project built from the **current Production schema** (which already includes frozen migrations `00021`, `00022` v2, and `00024`), using **fake test accounts only**.

> **Honesty notice on `[Unverified]` items:** Anything that depends on live Production Dashboard settings, external schedulers, or your local Supabase CLI / Docker setup (which cannot be inspected from git) is explicitly marked **`[Unverified]`** with the exact check to run yourself.

---

## Quick Reference: Placeholders Used in This Runbook

Before you start, open a temporary local scratch note (outside git — **never commit secrets**) and record these values as you create Staging:

| Placeholder | Meaning | Where to find it |
| :--- | :--- | :--- |
| `<PROD_REF>` | Production Supabase project ref (20-char ID) | Production Dashboard → Project Settings → General *(never use for writes!)* |
| `<PROD_DB_URL>` | Production Postgres connection URI (read-only dump only) | Production Dashboard → **Connect** → URI *(use Session Pooler on IPv4 networks if Direct fails)* |
| `<STAGING_REF>` | Staging Supabase project ref | Staging Dashboard → Project Settings → General |
| `<STAGING_URL>` | `https://<STAGING_REF>.supabase.co` | Staging Dashboard → Project Settings → API |
| `<STAGING_ANON_KEY>` | Staging `anon` / publishable key | Staging Dashboard → Project Settings → API |
| `<STAGING_SERVICE_ROLE_KEY>` | Staging `service_role` secret key *(never put in Mobile/Web!)* | Staging Dashboard → Project Settings → API |
| `<STAGING_DB_URL>` | Staging Postgres connection URI | Staging Dashboard → **Connect** → URI |
| `<STAGING_CRON_SECRET>` | Random 32+ char secret for Staging `scheduled-maintenance` | Generate fresh; **must differ from Production** |

---

## 1. Create a Separate Supabase Staging Project & Point Apps to Staging

### 1.1 Create the Staging Project
1. Sign in to the Supabase Dashboard and click **New Project** *(menu labels `[Unverified]` — Supabase updates Dashboard labels periodically)*.
2. Name it **`gymgenie-staging`** (pick a distinct name so you can never confuse it with Production).
3. Choose the **same AWS region** as Production *(check Production → Project Settings → General)* so latency and timezone behavior match.
4. Generate and save a strong database password in your password manager (not in any repo).
5. Wait until project provisioning finishes, then copy `<STAGING_REF>`, `<STAGING_URL>`, `<STAGING_ANON_KEY>`, and `<STAGING_DB_URL>` into your scratch note.

### 1.2 Point `GymGenie-Mobile` to Staging
> **Important verified behavior (`lib/main.dart:26` & `lib/core/config/env_config.dart`):**
> - Today (before Phase 4), `GymGenie-Mobile` loads `SUPABASE_URL`, `SUPABASE_ANON_KEY`, and `HUGGING_FACE_FOOD_PARSER_URL` from **`.env`** via `flutter_dotenv` — **not** from `--dart-define-from-file`.
> - Putting `SUPABASE_URL` into `--dart-define-from-file` today will **be ignored**, and the app would still connect to whatever is in `.env`!
> - Meanwhile, the new workout persistence flag **`ENABLE_WORKOUT_PERSISTENCE`** (`lib/features/trainee/data/workout_tracking_remote.dart`) **does** use `--dart-define` / `--dart-define-from-file` and defaults to `false`.

Follow these steps in `d:\dev\GymGenie\GymGenie-Mobile`:
1. Back up your current Production `.env` **outside the git repo** (for example to a private folder or password manager). Both `.env` and `.env.*` are gitignored (`.gitignore:20-21`), but keeping backups outside the repo is safest.
2. Edit `d:\dev\GymGenie\GymGenie-Mobile\.env` so it points ONLY to Staging:
   ```env
   SUPABASE_URL=https://<STAGING_REF>.supabase.co
   SUPABASE_ANON_KEY=<STAGING_ANON_KEY>
   HUGGING_FACE_FOOD_PARSER_URL=<your-parser-url-or-placeholder>
   ```
3. To test the new off-by-default workout persistence on Staging, create a **temporary, untracked** file `dart_defines.staging.json` outside git (or in a scratch folder, e.g. `D:\dev\GymGenie\dart_defines.staging.json` so you cannot accidentally commit it):
   ```json
   {
     "ENABLE_WORKOUT_PERSISTENCE": true
   }
   ```
4. Launch Mobile against Staging:
   ```powershell
   Set-Location 'd:\dev\GymGenie\GymGenie-Mobile'
   # Default mode (workout persistence OFF):
   flutter run -d edge

   # Workout persistence ON (Staging ONLY):
   flutter run -d edge --dart-define-from-file='D:\dev\GymGenie\dart_defines.staging.json'
   ```
   *(Future note: After Phase 4 migrates `EnvConfig` away from `flutter_dotenv`, `SUPABASE_URL` and `SUPABASE_ANON_KEY` will also move into `dart_defines.staging.json`.)*

### 1.3 Point `GymGenie-Web` to Staging (Without Touching Production `.env.local`)
`GymGenie-Web` reads `VITE_SUPABASE_URL` and `VITE_SUPABASE_ANON_KEY` (`src/lib/supabase.ts:25-26`), and `.env.*` is gitignored (`.gitignore:4`).
1. Create `d:\dev\GymGenie\GymGenie-Web\.env.staging`:
   ```env
   VITE_SUPABASE_URL=https://<STAGING_REF>.supabase.co
   VITE_SUPABASE_ANON_KEY=<STAGING_ANON_KEY>
   ```
2. Run Web in `staging` mode so `.env.local` (if any) is left untouched:
   ```powershell
   Set-Location 'd:\dev\GymGenie\GymGenie-Web'
   npm run dev -- --mode staging
   ```
   > **Note on Vite env precedence:** Vite loads `.env.staging.local` > `.env.staging` > `.env.local` > `.env` when `--mode staging` is passed, **except** if `.env.local` defines the same variable, `.env.local` takes precedence over `.env.staging` in some Vite versions. To be 100% certain `.env.local` cannot override Staging, name the file **`.env.staging.local`** (highest precedence in `--mode staging`, and still gitignored by `.env.*`)!

### 1.4 How to Verify Which Supabase Project an App Is Using (Mandatory Check Before Testing)
Never assume an app switched projects — verify every time:
1. **Browser (Web or Flutter Web on Edge/Chrome):**
   - Press `F12` → **Network** tab → filter by `supabase.co`.
   - Trigger any login or reload and click a request → confirm the Request URL starts with **`https://<STAGING_REF>.supabase.co`** (and **NOT** `<PROD_REF>.supabase.co`).
   - Clear old sessions when switching environments: `F12` → **Application → Local Storage** → delete any `sb-<PROD_REF>-auth-token` key.
2. **Android / iOS (or extra certainty on Web):**
   - Try signing in with a **Staging-only fake account** (`staging.trainee@example.test`) that does **not** exist in Production. If the app accidentally points at Production, sign-in fails immediately with *"Invalid email or password."*
   - Open **Staging Dashboard → Logs → Auth** and confirm your login request appears there within a few seconds.
   - *(Note: `initializeSupabase()` in `lib/core/services/supabase_client_provider.dart:15-24` does not log the Supabase URL to console, so do not rely on Flutter console logs alone.)*

---

## 2. Build Staging From the CURRENT Production Schema (No User Data)

**Why you cannot just replay `00001`–`00018`:** Production already has an earlier variant of `00018`, plus **`00021`**, **`00022` v2**, and **`00024`** applied directly through the SQL Editor, and has no `supabase_migrations.schema_migrations` table. Dumping the **schema without data** from Production guarantees Staging starts from the exact real Production state.

### 2.1 Check Your Local Tools First
```powershell
supabase --version
docker info
psql --version
pg_dump --version
```
- **Does `supabase db dump` require Docker?** **Yes** — the Supabase CLI runs `pg_dump` inside a local Docker container (`[Unverified on your machine]` — confirm `docker info` succeeds if using Option A).
- If you do **not** have Docker installed, use **Option B** (PostgreSQL client tools `pg_dump` + `psql`, or EDB/Homebrew/winget PostgreSQL CLI).
- **Safety tip:** Always pass `--db-url` for the read-only Production dump instead of running `supabase link --project-ref <PROD_REF>`, so your local directory is **never** linked to Production.

### 2.2 Dump the Production Schema (Schema Only — Zero Data)

Create a temporary working folder **outside git**, e.g. `D:\tmp\gymgenie-staging-clone`:
```powershell
New-Item -ItemType Directory -Force 'D:\tmp\gymgenie-staging-clone' | Out-Null
Set-Location 'D:\tmp\gymgenie-staging-clone'
```

**Option A — Using Supabase CLI (requires Docker Desktop running):**
```powershell
# Dump ONLY the public schema (DDL, functions, triggers, RLS policies, grants — NO table data)
supabase db dump --db-url "<PROD_DB_URL>" --schema public -f prod_public_schema.sql
```

**Option B — Using `pg_dump` directly (NO Docker needed):**
```powershell
pg_dump "<PROD_DB_URL>" --schema=public --schema-only --no-owner -f prod_public_schema.sql
```
*(Note: `--schema-only` guarantees zero rows of user data are exported. Inspect `prod_public_schema.sql` quickly with `Select-String -Path prod_public_schema.sql -Pattern '^COPY |^INSERT '` — it must return **0 matches**!)*

### 2.3 Restore the `public` Schema Into Staging
Before restoring, enable the `uuid-ossp` extension on Staging (already enabled on most Supabase projects, harmless if present) and restore:
```powershell
psql "<STAGING_DB_URL>" -v ON_ERROR_STOP=1 -c 'CREATE EXTENSION IF NOT EXISTS "uuid-ossp";'
psql "<STAGING_DB_URL>" -v ON_ERROR_STOP=1 -f prod_public_schema.sql
```
*(If `psql` reports errors about `CREATE SCHEMA public` already existing, remove or comment out only the `CREATE SCHEMA public;` line at the top of `prod_public_schema.sql` and re-run — `[Unverified]` exact header emitted depends on your `pg_dump` version.)*

### 2.4 What the `public` Schema Dump Does NOT Include (And How to Carry Each Over)

A `public` schema-only dump **never** copies objects outside `public`, data rows in `storage.buckets`, Supabase Dashboard settings, Edge Functions, or secrets. Carry each item over explicitly:

| Item NOT in `public` Dump | How to Inspect Production (Read-Only) | How to Carry Over to Staging |
| :--- | :--- | :--- |
| **1. `auth.users` trigger (`on_auth_user_created`)** (`00015:121-123`) | Run on Production SQL Editor:<br>`SELECT tgname, pg_get_triggerdef(oid, true) FROM pg_trigger WHERE tgrelid = 'auth.users'::regclass AND NOT tgisinternal;` | Run in **Staging SQL Editor**:<br>`DROP TRIGGER IF EXISTS on_auth_user_created ON auth.users;`<br>`CREATE TRIGGER on_auth_user_created AFTER INSERT ON auth.users FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();` |
| **2. Storage buckets (`avatars`, `progress-photos`)** (`storage.buckets` rows are data, not DDL) | Run on Production SQL Editor:<br>`SELECT id, name, public, avif_autodetection, file_size_limit, allowed_mime_types FROM storage.buckets ORDER BY id;` | Run in **Staging SQL Editor** (match Production's exact output; repo baseline from `00003:15-22` is shown below in §2.5). |
| **3. `storage.objects` RLS policies** (live in schema `storage`) | Run on Production SQL Editor:<br>`SELECT policyname, permissive, roles, cmd, qual, with_check FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects' ORDER BY policyname;` | Recreate the exact Production `storage.objects` policies on Staging SQL Editor (see §2.5 — do **not** skip this, or Storage uploads/downloads will fail or diverge from Production). |
| **4. Realtime publication (`supabase_realtime`)** (`[Unverified]` whether your `pg_dump` version exports publication memberships) | Run on Production SQL Editor:<br>`SELECT schemaname, tablename FROM pg_publication_tables WHERE pubname = 'supabase_realtime' ORDER BY schemaname, tablename;` | For any missing table on Staging, run:<br>`ALTER PUBLICATION supabase_realtime ADD TABLE public.<table_name>;` |
| **5. Extensions** (`uuid-ossp`, plus check if `pg_cron` / `pg_net` exist `[Unverified]`) | Run on Production SQL Editor:<br>`SELECT extname, extversion FROM pg_extension ORDER BY extname;` | Enable any missing extension on Staging Dashboard → **Database → Extensions** (or `CREATE EXTENSION IF NOT EXISTS ...`). |
| **6. Auth settings** (password min length = 8, complexity, leaked-password check, email confirm, Site URL, Redirect URLs, SMTP, JWT expiry) `[Unverified live values]` | Open Production Dashboard → **Authentication → Providers / Sign In / URL Configuration / Emails** and note every setting. | Configure the **same** auth settings on Staging Dashboard (with Staging's own Site URL / localhost Redirect URLs for local dev). |
| **7. Edge Functions (7 functions) & Secrets** | Check Production Dashboard → **Edge Functions** and **Project Settings → Edge Functions Secrets** (`[Unverified]` whether any extra secrets exist beyond `CRON_SECRET`). | Deploy all 7 functions from `GymGenie-Supabase` to **`--project-ref <STAGING_REF>`** (see §2.6 & §6), and set `CRON_SECRET` on Staging to a **new Staging-only secret**. (`SUPABASE_URL`, `SUPABASE_ANON_KEY`, `SUPABASE_SERVICE_ROLE_KEY` are auto-provided.) |
| **8. Scheduled jobs (`pg_cron` / external cron)** `[Unverified]` | Run on Production SQL Editor (if `pg_cron` enabled):<br>`SELECT jobid, jobname, schedule, command FROM cron.job;` | **Do NOT enable automatic cron on Staging** unless explicitly testing cron — trigger `scheduled-maintenance` manually (§6) so tests are deterministic. |
| **9. Custom DB settings (`app.gym_timezone`)** `[Unverified]` | Run on Production SQL Editor:<br>`SELECT public.gym_timezone(), current_setting('app.gym_timezone', true);` | Defaults to `'Africa/Cairo'` in `00022` v2; only set `ALTER DATABASE postgres SET app.gym_timezone = '...'` if Production differs. |

### 2.5 Carry Over Storage Buckets & Baseline `storage.objects` Policies to Staging
First run the Production read-only `storage.buckets` and `pg_policies` queries from §2.4 to confirm Production matches the repo baseline. Then run the buckets snippet on **Staging SQL Editor**:
```sql
INSERT INTO storage.buckets (id, name, public, avif_autodetection, file_size_limit, allowed_mime_types)
VALUES
  ('avatars', 'avatars', true, false, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']),
  ('progress-photos', 'progress-photos', false, false, 10485760, ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO UPDATE SET
  public = EXCLUDED.public,
  file_size_limit = EXCLUDED.file_size_limit,
  allowed_mime_types = EXCLUDED.allowed_mime_types;
```
Then apply the exact `storage.objects` policies currently active on Production (the `avatars` policies from `00003` + `00007` + `00008`, and the `progress-photos` policies from `00003` + `00007` + `00021` — matching Production's live `pg_policies` output from §2.4).

### 2.6 Deploy Existing Edge Functions to Staging
From `d:\dev\GymGenie\GymGenie-Supabase` (log in once with `supabase login`):
```powershell
Set-Location 'd:\dev\GymGenie\GymGenie-Supabase'

# Set a Staging-only CRON_SECRET (different from Production!)
supabase secrets set CRON_SECRET="<STAGING_CRON_SECRET>" --project-ref <STAGING_REF>

# Deploy the 6 authenticated Edge Functions to STAGING ONLY
supabase functions deploy admin-delete-user --project-ref <STAGING_REF>
supabase functions deploy admin-reset-password --project-ref <STAGING_REF>
supabase functions deploy complete-mandatory-password-change --project-ref <STAGING_REF>
supabase functions deploy create-coach --project-ref <STAGING_REF>
supabase functions deploy create-staff-account --project-ref <STAGING_REF>
supabase functions deploy toggle-account-status --project-ref <STAGING_REF>

# Deploy scheduled-maintenance with --no-verify-jwt (uses Bearer CRON_SECRET, not user JWT)
supabase functions deploy scheduled-maintenance --project-ref <STAGING_REF> --no-verify-jwt
```
*(Note: If any of the 6 user-facing functions rely on `--no-verify-jwt` because they verify the user token manually inside `index.ts` via `auth.getUser()`, check Production's **Edge Functions → Details → Enforce JWT Verification** toggle `[Unverified]` and match it on Staging.)*

### 2.7 Compare Staging With Production Before Applying New Migrations
Run this **read-only** comparison query on **both Production and Staging** SQL Editors and verify every row matches (ignoring row counts of user data, which must be `0` on Staging):
```sql
-- 1. Summary counts
SELECT
  (SELECT COUNT(*) FROM information_schema.tables WHERE table_schema = 'public' AND table_type = 'BASE TABLE') AS public_tables,
  (SELECT COUNT(*) FROM pg_policies WHERE schemaname = 'public') AS public_policies,
  (SELECT COUNT(*) FROM pg_policies WHERE schemaname = 'storage' AND tablename = 'objects') AS storage_policies,
  (SELECT COUNT(*) FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace WHERE n.nspname = 'public') AS public_functions,
  (SELECT COUNT(*) FROM pg_trigger t JOIN pg_class c ON c.oid = t.tgrelid JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND NOT t.tgisinternal) AS public_triggers,
  (SELECT COUNT(*) FROM pg_trigger WHERE tgrelid = 'auth.users'::regclass AND NOT tgisinternal) AS auth_user_triggers,
  (SELECT COUNT(*) FROM storage.buckets) AS storage_buckets,
  (SELECT COUNT(*) FROM pg_publication_tables WHERE pubname = 'supabase_realtime') AS realtime_tables;

-- 2. Verify frozen migrations 00021, 00022 v2, and 00024 are present on Staging
-- Also run §3.1, §3.2, and §3.3 from docs/backend_proposals/production_state.md on Staging!
```
Do **not** proceed to Section 3 until Staging matches Production's schema counts, policies, triggers, and `production_state.md` §3.1–§3.3 checks.

---

## 3. Create Fake Test Users & Trainer-Trainee Assignment (Never Copy Real Data)

**Privacy rule:** Never copy real profiles, emails, phone numbers, chat messages, or photos from Production. Create fresh fake accounts on Staging using `@example.test`.

### 3.1 Create 4 Fake Accounts in Staging Dashboard
Open **Staging Dashboard → Authentication → Users → Add user → Create new user** (check **Auto Confirm User** for each, and use a staging-only 8+ char password like `StagingPass!123`):
1. `staging.owner@example.test` (Owner)
2. `staging.trainer@example.test` (Trainer)
3. `staging.trainee1@example.test` (Trainee 1 — assigned to Trainer)
4. `staging.trainee2@example.test` (Trainee 2 — **unassigned**, for negative RLS & anti-probing tests)

### 3.2 Assign Roles, Assignment & Sample Workout Plan (Staging SQL Editor ONLY)
Run this idempotent setup script in **Staging SQL Editor** (it looks up the 4 `@example.test` users by email and refuses to run if any is missing):
```sql
DO $$
DECLARE
  v_owner_id    UUID;
  v_trainer_id  UUID;
  v_trainee1_id UUID;
  v_trainee2_id UUID;
  v_ex1_id      UUID;
  v_ex2_id      UUID;
  v_plan_id     UUID;
  v_day_id      UUID;
BEGIN
  SELECT id INTO v_owner_id    FROM auth.users WHERE email = 'staging.owner@example.test';
  SELECT id INTO v_trainer_id  FROM auth.users WHERE email = 'staging.trainer@example.test';
  SELECT id INTO v_trainee1_id FROM auth.users WHERE email = 'staging.trainee1@example.test';
  SELECT id INTO v_trainee2_id FROM auth.users WHERE email = 'staging.trainee2@example.test';

  IF v_owner_id IS NULL OR v_trainer_id IS NULL OR v_trainee1_id IS NULL OR v_trainee2_id IS NULL THEN
    RAISE EXCEPTION 'Create all 4 staging @example.test accounts in Authentication -> Users first.';
  END IF;

  -- Set roles and active status on public.profiles
  UPDATE public.profiles SET full_name = 'Staging Owner',     role = 'owner',   is_active = true, must_change_password = false WHERE id = v_owner_id;
  UPDATE public.profiles SET full_name = 'Staging Trainer',   role = 'trainer', is_active = true, must_change_password = false WHERE id = v_trainer_id;
  UPDATE public.profiles SET full_name = 'Staging Trainee 1', role = 'trainee', is_active = true, must_change_password = false WHERE id = v_trainee1_id;
  UPDATE public.profiles SET full_name = 'Staging Trainee 2', role = 'trainee', is_active = true, must_change_password = false WHERE id = v_trainee2_id;

  INSERT INTO public.trainer_profiles (id, specialization, bio)
  VALUES (v_trainer_id, 'Strength & Conditioning', 'Staging test trainer')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.trainee_profiles (id, goal)
  VALUES (v_trainee1_id, 'Build strength'), (v_trainee2_id, 'General fitness')
  ON CONFLICT (id) DO NOTHING;

  -- Assign Staging Trainer -> Staging Trainee 1 (leave Trainee 2 unassigned)
  IF NOT EXISTS (
    SELECT 1 FROM public.trainer_assignments
    WHERE trainer_id = v_trainer_id AND trainee_id = v_trainee1_id AND is_active = true
  ) THEN
    INSERT INTO public.trainer_assignments (trainer_id, trainee_id, assigned_by, is_active)
    VALUES (v_trainer_id, v_trainee1_id, v_owner_id, true);
  END IF;

  -- Seed 2 fake exercises + 1 active workout plan for Trainee 1 (for guided workout & Web Performance tests)
  INSERT INTO public.exercises (name, description, created_by)
  VALUES ('Staging Bench Press', 'Fake test exercise 1', v_owner_id)
  RETURNING id INTO v_ex1_id;

  INSERT INTO public.exercises (name, description, created_by)
  VALUES ('Staging Squat', 'Fake test exercise 2', v_owner_id)
  RETURNING id INTO v_ex2_id;

  INSERT INTO public.workout_plans (name, trainee_id, trainer_id, duration_type, is_active)
  VALUES ('Staging Push & Legs Plan', v_trainee1_id, v_trainer_id, 'weekly', true)
  RETURNING id INTO v_plan_id;

  -- Set day_of_week to today's weekday in Cairo (0=Sun..6=Sat; adjust if your app uses 1..7)
  INSERT INTO public.workout_days (workout_plan_id, day_of_week, name, sort_order)
  VALUES (v_plan_id, EXTRACT(DOW FROM (now() AT TIME ZONE 'Africa/Cairo'))::INTEGER, 'Staging Day 1', 0)
  RETURNING id INTO v_day_id;

  INSERT INTO public.workout_plan_exercises (workout_day_id, exercise_id, sets, repetitions, sort_order)
  VALUES
    (v_day_id, v_ex1_id, 2, 10, 0),
    (v_day_id, v_ex2_id, 2, 12, 1);
END $$;
```
*(Optional: `GymGenie-Supabase/supabase/staging_tests/01_staging_fixtures_setup.sql` through `06_staging_fixtures_cleanup.sql` also exist if you want to run the v5.6.2 SQL-only RLS regression harness.)*

---

## 4. Apply Proposed Migrations on Staging in Order (`00019` → `00020` → `00023` → `00025`)

All files live under `d:\dev\GymGenie\GymGenie-Mobile\docs\backend_proposals\`.  
**Rule for each migration:** Run the **Preflight** query → run the **Migration SQL once** → run it a **second time** (to verify idempotency) → run the **Verification** query → run the matching **Section 5 tests**.

### Step 4.1 — Migration `00019` (`00019_chat_moderation_and_realtime_hardening.sql`)
1. **Preflight (Staging SQL Editor):**
   - Confirm `00018` tables exist (`user_blocks`, `message_user_deletions`, `conversation_user_deletions`, `messages.is_deleted_for_all`) and record the 4 booleans (expected `false` before `00019`):
   ```sql
   SELECT
     (pg_get_functiondef('public.can_communicate(uuid,uuid)'::regprocedure) ILIKE '%is_blocked_between%') AS block_enforced,
     (pg_get_functiondef('public.is_blocked_between(uuid,uuid)'::regprocedure) ILIKE '%auth.uid()%') AS block_check_guarded,
     EXISTS (SELECT 1 FROM pg_publication_tables WHERE pubname = 'supabase_realtime' AND schemaname = 'public' AND tablename = 'message_user_deletions') AS deletions_realtime,
     EXISTS (SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace WHERE n.nspname = 'public' AND c.relname = 'conversations' AND c.relreplident = 'f') AS conversations_full_identity;
   ```
   - Seed 1 fake row in `user_blocks` (or block once via app) and 1 soft-deleted message so you can verify `00019` preserves existing rows.
2. **Apply:** Paste and run `00019_chat_moderation_and_realtime_hardening.sql` in Staging SQL Editor. Then run it a **second time** — must complete with 0 errors.
3. **Verify:** Re-run the 4-boolean query above.
   - **Expected:** `block_enforced = true`, `block_check_guarded = true`, `deletions_realtime = true`, `conversations_full_identity = true`, and seeded row counts unchanged.

### Step 4.2 — Migration `00020` (`00020_chat_conversation_summaries_rpc.sql`)
1. **Preflight (Staging SQL Editor):**
   ```sql
   SELECT proname FROM pg_proc
   WHERE pronamespace = 'public'::regnamespace
     AND proname = 'get_my_conversation_summaries';
   -- Expected before 00020: 0 rows
   ```
2. **Apply:** Run `00020_chat_conversation_summaries_rpc.sql` twice in Staging SQL Editor.
3. **Verify:**
   ```sql
   SELECT p.proname, p.prosecdef AS security_definer, p.proconfig AS config,
          has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
          has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_exec
   FROM pg_proc p
   JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public' AND p.proname = 'get_my_conversation_summaries';
   -- Expected: security_definer = false (SECURITY INVOKER), anon_exec = false, auth_exec = true
   ```

### Step 4.3 — Migration `00023` (`00023_owner_monthly_workout_summaries_select.sql`)
1. **Preflight (Staging SQL Editor):**
   ```sql
   SELECT policyname, cmd, roles, qual
   FROM pg_policies
   WHERE schemaname = 'public' AND tablename = 'monthly_workout_summaries'
   ORDER BY policyname;
   -- Expected before 00023: only trainee_select and trainer_select (no owner_select)
   ```
2. **Apply:** Run `00023_owner_monthly_workout_summaries_select.sql` twice in Staging SQL Editor.
3. **Verify:** Re-run the preflight query above.
   - **Expected:** `monthly_workout_summaries_owner_select` appears with `cmd = 'SELECT'`, `roles = {authenticated}`, and `qual` checking `is_active_user()` and `is_owner(auth.uid())`. Confirm NO Owner `INSERT`/`UPDATE`/`DELETE` policies exist, and NO Owner policies exist on `workout_sessions`, `workout_exercise_logs`, or `workout_set_logs`.

### Step 4.4 — Migration `00025` (`00025_progress_photos_storage_hardening.sql`)
1. **Preflight (Staging SQL Editor):**
   - Run `production_state.md` §3.3a–§3.3e on Staging to confirm `00024` baseline (`owner_role = 'postgres'`, `owner_bypassrls = true`, `progress_photo_storage_deletions.trainee_id` currently `is_nullable = 'NO'`).
2. **Apply:** Run `00025_progress_photos_storage_hardening.sql` twice in Staging SQL Editor.
3. **Verify:**
   ```sql
   -- 1. progress_photo_storage_deletions.trainee_id is now nullable with ON DELETE SET NULL
   SELECT is_nullable FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'progress_photo_storage_deletions' AND column_name = 'trainee_id';
   -- Expected: YES

   SELECT conname, pg_get_constraintdef(oid, true)
   FROM pg_constraint
   WHERE conrelid = 'public.progress_photo_storage_deletions'::regclass AND contype = 'f';
   -- Expected: ON DELETE SET NULL

   -- 2. New helpers & ACLs
   SELECT p.proname, p.prosecdef AS secdef, pg_get_userbyid(p.proowner) AS owner_role,
          has_function_privilege('anon', p.oid, 'EXECUTE') AS anon_exec,
          has_function_privilege('authenticated', p.oid, 'EXECUTE') AS auth_exec,
          has_function_privilege('service_role', p.oid, 'EXECUTE') AS svc_exec
   FROM pg_proc p
   JOIN pg_namespace n ON n.oid = p.pronamespace
   WHERE n.nspname = 'public'
     AND p.proname IN (
       'queue_deleted_progress_photo_storage',
       'is_valid_progress_photo_storage_path',
       'count_trainee_progress_photo_objects',
       'list_orphaned_progress_photo_objects'
     )
   ORDER BY p.proname;
   -- Expected:
   --   list_orphaned_progress_photo_objects: auth_exec=false, svc_exec=true, secdef=true
   --   queue_deleted_progress_photo_storage: auth_exec=false, svc_exec=true, secdef=true
   --   count_trainee_progress_photo_objects: auth_exec=true,  secdef=true
   --   is_valid_progress_photo_storage_path: auth_exec=true,  secdef=false

   -- 3. Hardened storage.objects policies & trainer SELECT defense-in-depth
   SELECT schemaname, tablename, policyname, cmd, qual, with_check
   FROM pg_policies
   WHERE (schemaname = 'storage' AND tablename = 'objects' AND policyname ILIKE '%progress photo%')
      OR (schemaname = 'public' AND tablename = 'progress_photos' AND policyname = 'progress_photos_trainer_select')
   ORDER BY schemaname, tablename, cmd, policyname;
   -- Expected:
   --   Trainee SELECT includes is_active_user() + role='trainee'
   --   Trainee INSERT includes is_valid_progress_photo_storage_path + count_trainee_progress_photo_objects < 6
   --   Trainer SELECT (both tables) includes NOT is_owner + role='trainer'
   ```

---

## 5. End-to-End Staging Tests

### 5.1 Chat Blocking, Deletion & Summaries Tests (After `00019` & `00020`)
*(Based on `phase1_backend_impact_and_staging_guide.md` §3)*
1. **2-account chat block test (`staging.owner@example.test` on Mobile, `staging.trainer@example.test` on Web):**
   - Open their direct chat and send 1 message each way → verify both arrive.
   - On Mobile, Owner opens **Chat options → Block user**.
   - On Web (without refreshing browser `localStorage`), Trainer tries to send a message in the direct chat → **Expected:** rejected by Postgres RLS (`42501`), message does **not** save or appear for Owner, Trainer's typed draft stays in the input. *(Known Web UI quirk: Web currently displays the `chat.groupCreateFailed` toast on send error until a separate Web chat PR updates it.)*
   - Verify Trainer is hidden from Owner's new-chat contact list (`discoverable_profiles`) and `create_direct_conversation` fails with `'Direct communication is blocked between these users'`.
   - Create/use a shared group chat with Owner + Trainer → verify group messages **still work** while blocked 1-to-1.
   - **Anti-probing check:** Signed in as `staging.trainee2@example.test`, call `is_blocked_between(owner_id, trainer_id)` (via browser console or test client) → **Expected:** rejected with `42501`.
   - On Mobile, Owner taps **Unblock** → verify direct messages work again in both directions.
2. **Deletion & Realtime test:**
   - Send 2 messages from Owner.
   - **Delete for me** on message 1 (Mobile) → disappears on Mobile and immediately on Owner's Web tab via `message_user_deletions` Realtime, still visible to Trainer.
   - **Delete for everyone** on message 2 (Mobile) → `content` becomes `''`, `is_deleted_for_all = true`, both clients show *"This message was deleted"*.
3. **`00020` summaries RPC check:**
   - Open Mobile Chat tab as Owner → verify unread badge counts and last message previews match visible messages (and no N+1 query storm in Network tab — single `rpc/get_my_conversation_summaries` call).

### 5.2 Owner Read-Only Monthly Summary Test (After `00023`)
Run a quick check using `staging.owner@example.test`'s JWT (or Staging SQL Editor via `SET LOCAL ROLE authenticated; SET LOCAL request.jwt.claims = ...`):
- `SELECT * FROM public.monthly_workout_summaries` → **succeeds**.
- `INSERT` / `UPDATE` / `DELETE` on `public.monthly_workout_summaries` → **rejected (`42501`)**.
- `SELECT * FROM public.workout_sessions` / `workout_exercise_logs` / `workout_set_logs` → **0 rows** (detail privacy intact).

### 5.3 Storage Hardening & R9 Delete-Trainee-With-Photos Test (After `00025`)
1. **Storage path & extension rejections (as active `staging.trainee1@example.test`):**
   - Valid upload to `<trainee1_uid>/2026/12/<valid-uuid>.jpg` → **succeeds**.
   - Invalid paths — `<trainee1_uid>/photo.jpg`, `<trainee1_uid>/2026/12/<uuid>.svg`, `<trainee1_uid>/../other.jpg`, `<trainee2_uid>/2026/12/<uuid>.jpg` → **all rejected (`42501`)**.
   - Upload valid UUID `.jpg` files until `<trainee1_uid>/` has 6 objects → 7th upload **rejected (`42501`)** by `< 6` soft cap. Delete the extra test files afterwards.
2. **Inactive trainee Storage `SELECT` block:**
   - Temporarily set `is_active = false` for `staging.trainee2@example.test`, attempt `supabase.storage.from('progress-photos').createSignedUrl('<trainee2_uid>/...', 300)` as Trainee 2 → **rejected**. Restore `is_active = true`.
3. **CRITICAL — R9 Delete Test (Trainee Who Has Progress Photos):**
   - Create a disposable fake trainee `staging.delete-me@example.test` in Staging Dashboard (auto-confirmed, `role = 'trainee'`, `is_active = true`).
   - Upload 1 small JPG to `<delete_me_uid>/<yyyy>/<mm>/<uuid>.jpg` in bucket `progress-photos` as that trainee, and call `upsert_monthly_progress_photo(p_storage_path, <yyyy>, <mm>)`.
   - Verify in Staging SQL Editor: `SELECT id, storage_path FROM public.progress_photos WHERE trainee_id = '<delete_me_uid>';` returns **1 row**.
   - Now sign in as `staging.owner@example.test` on Staging Web (or call `admin-delete-user` for `<delete_me_uid>`).
   - **Expected (PASS criteria):**
     - `admin-delete-user` succeeds (`200 OK`) — **NO `23503 foreign_key_violation`**!
     - `SELECT * FROM public.progress_photos WHERE trainee_id = '<delete_me_uid>';` returns **0 rows**.
     - `SELECT storage_path, trainee_id FROM public.progress_photo_storage_deletions WHERE storage_path LIKE '<delete_me_uid>/%';` returns the deleted path with **`trainee_id IS NULL`** (queued cleanly for `scheduled-maintenance`).

### 5.4 Guided Workout Persistence + Web Performance Page Smoke Test
1. **Start Staging Web Preview on the patch branch (do NOT merge to `main`!):**
   ```powershell
   Set-Location 'd:\dev\GymGenie\GymGenie-Web'
   git checkout patch/web-workout-and-progress-photos
   npm run dev -- --mode staging
   ```
   *(Verify in browser DevTools Network tab that requests go to `<STAGING_REF>.supabase.co`! When done testing, switch back with `git checkout main`.)*
2. **Start Mobile pointed at Staging with persistence enabled:**
   ```powershell
   Set-Location 'd:\dev\GymGenie\GymGenie-Mobile'
   flutter run -d edge --dart-define-from-file='D:\dev\GymGenie\dart_defines.staging.json'
   ```
3. **Run the end-to-end workout flow as `staging.trainee1@example.test`:**
   - Start today's workout (`Staging Push & Legs Plan`).
   - Complete Set 1 with 1 tap (target reps = 10).
   - Tap the **Weight** chip, enter `40` kg (and edit reps to `11`), tap **Apply**, complete Set 2 → verify next set pre-fills `40 kg`.
   - Complete remaining sets → arrive at **Pre-Save Review** → verify **Undo last set** works, re-complete last set, tap **Save workout** → verify **Undo last set** disappears and banner says **"Workout saved to your history."**
   - *(Offline test)* Turn on DevTools Network → **Offline**, complete & tap **Save workout** on a second day/session → verify **"Saved on this device..."** banner → turn **Online** and tap **Retry sync** → verify **"Workout saved to your history."** with no duplicate sets in DB.
   - *(Abandoned test)* Start another workout, complete 1 set, tap **End** → confirm → verify status is `abandoned` in `public.workout_sessions`.
4. **Verify Web Trainer Views as `staging.trainer@example.test`:**
   - Open **Performance Reports**: verify Total Completed Sessions, Adherence %, Total Sets, Total Reps, Monthly Adherence bar chart, and Detailed Log show your completed (`COMPLETED`) and early-ended (`ENDED EARLY`) sessions accurately.
   - Start a new workout on Mobile and leave it mid-set (`in_progress`) → reload Web Performance Reports → verify the `in_progress` workout does **NOT** appear or lower adherence.
   - Delete `Staging Squat` from the Exercise Library (as Owner) → reload Web Performance Reports → verify historical log still shows **`Staging Squat`** (from `exercise_name_snapshot`), NOT generic `"Exercise"`.
   - Open **My Trainees → Staging Trainee 1 → Performance tab** and **Progress Photos tab**, plus **Progress Photos** page → verify rolling Before/After month labels and 5-minute signed URLs display cleanly.

---

## 6. Deploy & Manually Trigger `scheduled-maintenance` on Staging ONLY

> **Prerequisite:** Migration `00025` must already be applied on Staging (provides `public.list_orphaned_progress_photo_objects`).

### 6.1 Apply the Proposed Cleanup Patch Locally (On a Temporary Staging Branch in `GymGenie-Supabase`, Never Main)
1. Copy the proposed `progressPhotoStorageCleanup.ts` and `index.ts` from `docs/backend_proposals/scheduled_maintenance_orphan_cleanup.md` into `GymGenie-Supabase/supabase/functions/scheduled-maintenance/` on a separate test branch (e.g. `git checkout -b staging/maintenance-orphan-cleanup`).
2. Deploy **explicitly to Staging only** with **`--no-verify-jwt`** (verified required because `handler.ts:26-69` authenticates `Authorization: Bearer <CRON_SECRET>` rather than a Supabase user JWT):
   ```powershell
   Set-Location 'd:\dev\GymGenie\GymGenie-Supabase'
   supabase secrets set CRON_SECRET="<STAGING_CRON_SECRET>" --project-ref <STAGING_REF>
   supabase functions deploy scheduled-maintenance --project-ref <STAGING_REF> --no-verify-jwt
   ```
   **Double-check `<STAGING_REF>` before pressing Enter!**

### 6.2 Seed the 4-Object Orphan Test on Staging
Upload 4 tiny test JPGs to Staging bucket `progress-photos` under `<trainee1_uid>/2026/12/<uuid>.jpg`:
- **Object A:** Referenced by an active `public.progress_photos` row (backdate `storage.objects.created_at = now() - interval '48 hours'` via Staging SQL Editor if needed).
- **Object B:** Unreferenced in `progress_photos`, **present** in `public.progress_photo_storage_deletions` (e.g. from the R9 delete test in §5.3).
- **Object C:** Unreferenced in `progress_photos`, **NOT** in `progress_photo_storage_deletions`, backdated `storage.objects.created_at = now() - interval '25 hours'`.
- **Object D:** Unreferenced in `progress_photos`, **NOT** in `progress_photo_storage_deletions`, freshly uploaded (`created_at` < 1 hour old).

*(Note: Updating `storage.objects.created_at` directly in SQL Editor to simulate a 25-hour-old object may require `postgres` role permissions — `[Unverified]` in managed Supabase; if `UPDATE storage.objects` is denied due to `supabase_storage_admin` ownership, test Pass B by waiting 24h on Staging or temporarily passing `p_older_than: '1 minute'` during a Staging-only test.)*

### 6.3 Trigger `scheduled-maintenance` By Hand (PowerShell)
```powershell
$headers = @{
  "Authorization" = "Bearer <STAGING_CRON_SECRET>"
  "Content-Type"  = "application/json"
}
$response = Invoke-RestMethod `
  -Method Post `
  -Uri "https://<STAGING_REF>.supabase.co/functions/v1/scheduled-maintenance" `
  -Headers $headers

$response | ConvertTo-Json -Depth 6
```
**Expected JSON result:**
- `success: true`
- `result.status: "success"`, `result.timezone: "Africa/Cairo"`
- `result.progress_photo_storage_cleanup.errors: []`
- `ledgerRowsDrained >= 1` (Object B removed from Storage AND deleted from `progress_photo_storage_deletions`)
- `orphanObjectsRemoved >= 1` (Object C removed from Storage)
- **Verify in Staging Storage UI / SQL:** Object A (active) and Object D (< 24h old) are **still present**.
- **Negative auth test:** Calling the same URL with a wrong Bearer token must return **`401 Unauthorized`**.

---

## 7. Production Go / No-Go Checklist & Per-Migration Rollback Plan

### 7.1 Production Go / No-Go Checklist (ALL Must Be YES Before Touching Production)

- [ ] **Production §3.3 check passed:** Ran `docs/backend_proposals/production_state.md` §3.3 on Production and confirmed `queue_deleted_progress_photo_storage` and `upsert_monthly_progress_photo` have `owner_role = 'postgres'`, `owner_bypassrls = true`, and `rls_forced = false`.
- [ ] **Staging parity confirmed:** Staging was built from Production's schema dump (including `00021`, `00022` v2, `00024`) and matched §2.7 comparison counts.
- [ ] **All 4 migrations applied twice on Staging with 0 errors:** `00019`, `00020`, `00023`, `00025` all passed preflight, idempotency, and verification queries.
- [ ] **Rollback drill passed on Staging:** Each rollback script (`00025_rollback` → `00023_rollback` → `00020_rollback` → `00019_rollback`) ran cleanly on Staging with zero data loss, and forward migrations re-applied cleanly afterwards.
- [ ] **R9 delete test passed on Staging:** Deleting a trainee who has `progress_photos` succeeded with no `23503` error and queued their `storage_path` with `trainee_id IS NULL`.
- [ ] **Chat block + anti-probing + Realtime tests passed on Staging** (§5.1).
- [ ] **Web Performance & Progress Photos smoke tests passed on Staging** using `GymGenie-Web` branch `patch/web-workout-and-progress-photos` (§5.4).
- [ ] **`scheduled-maintenance` orphan cleanup tested manually on Staging** with 0 errors and all 4 object cases verified (§6.3).
- [ ] **Fresh Production backup taken:** Confirm a recent Supabase backup exists (Dashboard → Database → Backups `[Unverified plan tier]`) AND save a fresh schema dump (`prod_pre_release_schema.sql`) right before applying.
- [ ] **Release coordination ready:**
  - Merge & deploy `GymGenie-Web` `patch/web-workout-and-progress-photos` **before** shipping Mobile progress photo upload or turning on `ENABLE_WORKOUT_PERSISTENCE=true`.
  - Keep `production_state.md` §2 manual applied-migrations log updated immediately after every Production SQL run.
  - Remember to switch your local `.env` / Web mode back after Staging testing!

### 7.2 Rollback Plan (Per Migration — Non-Destructive)

If any issue appears on Staging or Production, roll back in **reverse order** (each migration can also be rolled back independently without dropping tables or user data):

| Order | Rollback File (`docs/backend_proposals/`) | What It Reverts | Data Preserved | Post-Rollback Check |
| :--- | :--- | :--- | :--- | :--- |
| **1** | `00025_rollback.sql` | Drops `list_orphaned_progress_photo_objects`, `count_trainee_progress_photo_objects`, `is_valid_progress_photo_storage_path`; restores `00021` `storage.objects` policies, `00024` trainer SELECT policy, and `00024` trigger body. *(Warning: re-exposes R9 cascade-delete bug if `progress_photos` has rows and user is deleted.)* | Keeps `progress_photos` rows, `progress_photo_storage_deletions` rows, and nullable `trainee_id` column. | Check `pg_policies` on `storage.objects` (`progress-photos`) and confirm `list_orphaned_progress_photo_objects` no longer exists. |
| **2** | `00023_rollback.sql` | Drops `monthly_workout_summaries_owner_select`. | All `monthly_workout_summaries` rows and trainee/trainer policies intact. | Confirm `monthly_workout_summaries_owner_select` is absent in `pg_policies`. |
| **3** | `00020_rollback.sql` | Drops `public.get_my_conversation_summaries()` and reloads PostgREST schema cache. Mobile automatically falls back to batched queries. | Zero table/data changes. | Confirm `get_my_conversation_summaries` returns 0 rows in `pg_proc`. |
| **4** | `00019_rollback.sql` | Removes `message_user_deletions` from `supabase_realtime`, reverts `conversations` replica identity to `DEFAULT`, restores `00018` `messages_insert` / RPCs and `00017` `can_communicate` / `create_direct_conversation`, drops the 3 `AS RESTRICTIVE` policies added by `00019`. | **Never drops** `user_blocks`, `message_user_deletions`, `conversation_user_deletions`, `messages.is_deleted_for_all`, `messages.deleted_at`, or any rows. Keeps `messages` at `REPLICA IDENTITY FULL` and keeps `00020` working if still installed. | Run `phase1_backend_impact_and_staging_guide.md` §4 post-rollback SQL checks. |
| **Edge Fn** | Revert `scheduled-maintenance` | Redeploy previous `scheduled-maintenance/index.ts` from `GymGenie-Supabase` `main` with `--no-verify-jwt`. | `run_daily_maintenance()` keeps running; ledger rows stay safely queued in `progress_photo_storage_deletions`. | Trigger manually once and verify `success: true`. |

---

## 8. Summary of `[Unverified]` Items to Confirm Yourself

1. **Exact Supabase Dashboard menu/button labels** (Supabase periodically renames Dashboard navigation items).
2. **Local Docker & CLI availability** on your machine (`supabase --version`, `docker info`, `pg_dump --version`, `psql --version`) and exact header lines emitted by your `pg_dump` version.
3. **Production's live Auth settings** (minimum password length, leaked-password protection, Redirect URLs, SMTP) and **live Edge Function JWT enforcement toggles** on the 6 user-facing functions.
4. **Whether `pg_cron` or an external cron scheduler is currently enabled on Production** (check `SELECT * FROM cron.job;` and your hosting dashboard).
5. **Whether `UPDATE storage.objects SET created_at = ...` is permitted in Staging SQL Editor** (depends on managed `supabase_storage_admin` ownership; fallback is testing Pass B with `p_older_than: '1 minute'` or waiting 24h).
6. **Production backup retention tier** in Supabase Dashboard → Database → Backups.
