# Phase 1 Backend Proposals — Impact on GymGenie-Web, Staging Tests & Rollback Guide

> **Status:** Proposal files only. Nothing has been applied to any live or staging database, and `GymGenie-Supabase` / `GymGenie-Web` repositories have not been modified.

## 0. Confirmed Live Database Baseline

Database verification confirmed that `00018_chat_management_deletion_and_blocking.sql` (or an equivalent version) is **already applied** on the target database, with four hardening items still missing:

- **Schema check:** `user_blocks = true`, `message_user_deletions = true`, `messages.is_deleted_for_all = true`, `exercises.muscle_group = false`.
- **Hardening check:** `block_enforced = false`, `block_check_guarded = false`, `deletions_realtime = false`, `conversations_full_identity = false`.

Because `00018` is already applied, the old "corrected 00018" proposal has been replaced with a **data-preserving, idempotent forward migration (`00019`)** on top of `00018`, and the conversation summaries RPC migration has been renumbered from `00019` to **`00020`**.

---

## 1. Proposed SQL Files

1. [`00019_chat_moderation_and_realtime_hardening.sql`](./00019_chat_moderation_and_realtime_hardening.sql) — Forward, idempotent migration safe to run (and re-run) on top of the applied `00018` while preserving 100% of existing data. Resolves all four `false` checks:
   - **`block_enforced`:** Integrates `public.is_blocked_between(_caller, _target)` into `public.can_communicate(_caller, _target)`, surfaces an explicit `'Direct communication is blocked between these users'` (`42501`) error in `public.create_direct_conversation(p_user_a, p_user_b)`, and hardens `messages_insert` RLS to check blocking via both `public.conversation_members` and regex-guarded `public.conversations.direct_user_pair`.
   - **`block_check_guarded`:** Replaces `public.is_blocked_between(p_user_a, p_user_b)` in-place with an `auth.uid()` anti-probing guard (`ERRCODE = '42501'` if an authenticated caller probes two third-party UUIDs).
   - **`deletions_realtime`:** Idempotently registers `public.message_user_deletions` (and verifies `messages`, `conversations`, `conversation_members`) in `supabase_realtime`.
   - **`conversations_full_identity`:** Sets `REPLICA IDENTITY FULL` on `public.conversations` (and ensures it on `public.messages`).
   - Also ensures `user_blocks`, `message_user_deletions`, `conversation_user_deletions`, `messages.is_deleted_for_all`, and `messages.deleted_at` exist via `IF NOT EXISTS`, adds `OWNER TO postgres`, `AS RESTRICTIVE` active-user guards, `TO authenticated` policy scoping, explicit `UPDATE WITH CHECK`, `service_role` grants, and `NOTIFY pgrst, 'reload schema';`.
2. [`00019_rollback.sql`](./00019_rollback.sql) — **Non-destructive**, idempotent rollback back to the applied `00018` baseline. **Never** drops `user_blocks`, `message_user_deletions`, `conversation_user_deletions`, `messages.is_deleted_for_all`, `messages.deleted_at`, or any `00018` RPC, and keeps `public.messages` at `REPLICA IDENTITY FULL`.
3. [`00020_chat_conversation_summaries_rpc.sql`](./00020_chat_conversation_summaries_rpc.sql) *(formerly `00019_chat_conversation_summaries_rpc.sql`)* — Additive `SECURITY INVOKER` RPC `public.get_my_conversation_summaries()` eliminating the `3*N` conversation-list N+1 query storm. Returns `unread_count INTEGER` (guaranteed unquoted JSON number in PostgREST) and works on top of applied `00018`, hardened `00019`, and even after `00019_rollback.sql`.
4. [`00020_rollback.sql`](./00020_rollback.sql) — Drops `public.get_my_conversation_summaries()` and reloads PostgREST schema cache.

---

## 1.5 Schema Identifier Cross-Check (`00001`–`00018`)

Every existing table, column, enum, view, publication entry, and function signature referenced across the four SQL files was verified against `GymGenie-Supabase/supabase/migrations/00001`–`00018`:

| Category | Verified Identifier | Source Migration | Notes |
| :--- | :--- | :--- | :--- |
| Enum | `public.user_role` (`owner`, `trainer`, `trainee`) | `00001:24` | Used in `can_communicate`, `create_direct_conversation` |
| Enum | `public.conversation_type` (`direct`, `group`) | `00001:42` | Returned by `get_my_conversation_summaries()` |
| Table & Columns | `public.profiles` (`id`, `role`, `is_active`) | `00001:106-116` | FK target for `user_blocks`, `message_user_deletions`, `conversation_user_deletions`; queried in `can_communicate`, `create_direct_conversation` |
| Table & Columns | `public.conversations` (`id`, `type`, `name`, `created_by`, `created_at`, `updated_at`, `direct_user_pair`) | `00001:373-380`, `00004:226`, `00017:92` | `REPLICA IDENTITY FULL` in `00019`; restored to `DEFAULT` in `00019_rollback` |
| Table & Columns | `public.conversation_members` (`id`, `conversation_id`, `user_id`, `joined_at`, `last_read_at`, `UNIQUE(conversation_id, user_id)`) | `00001:382-389` | Schema uses `conversation_members` (never `conversation_participants`) |
| Table & Columns | `public.messages` (`id`, `conversation_id`, `sender_id`, `content`, `created_at`, `is_deleted_for_all`, `deleted_at`) | `00001:391-397`, `00018:169-170` | Remains `REPLICA IDENTITY FULL` in both `00019` and `00019_rollback` |
| Table & Columns | `public.user_blocks` (`blocker_id`, `blocked_id`, `created_at`) | `00018:38-44` | Preserved (never dropped) by `00019` and `00019_rollback` |
| Table & Columns | `public.message_user_deletions` (`message_id`, `user_id`, `deleted_at`) | `00018:173-178` | Preserved (never dropped) by `00019` and `00019_rollback` |
| Table & Columns | `public.conversation_user_deletions` (`conversation_id`, `user_id`, `cleared_at`) | `00018:314-319` | Preserved (never dropped) by `00019` and `00019_rollback` |
| Function | `public.is_active_user()` (0 args) | `00005:26-47` | Zero-arg form (`is_active_user(UUID)` was dropped in `00005:23`) |
| Function | `public.is_trainer_of(p_trainer_id UUID, p_trainee_id UUID)` | `00001:85`, `00004:143-171` | Called inside `can_communicate()` |
| Function | `public.is_conversation_member(_conversation_id UUID, _user_id UUID DEFAULT auth.uid())` | `00017:100-128` | Always called with caller's `auth.uid()` to satisfy anti-probing guard |
| Function (replaced) | `public.can_communicate(_caller UUID, _target UUID)` | `00017:174-243` | Exact parameter names preserved for in-place `CREATE OR REPLACE` (keeps `public.discoverable_profiles` view `00017:926` and `can_add_conversation_member` `00017:255` intact) |
| Function (replaced) | `public.create_direct_conversation(p_user_a UUID, p_user_b UUID)` | `00017:452-573` | Exact parameter names preserved in both `00019` and `00019_rollback` |
| Function (replaced) | `public.is_blocked_between(p_user_a UUID, p_user_b UUID)` | `00018:79-94` | Replaced in-place (`sql` -> `plpgsql` in `00019`, restored in `00019_rollback`); never dropped |
| Publication | `supabase_realtime`: `messages`, `conversations`, `conversation_members`, `message_user_deletions` | `00017:956-980`, `00019` | `user_blocks` is intentionally NOT added to `supabase_realtime`; `00019_rollback` drops only `message_user_deletions` |

---

## 2. Detailed Real Impact on `GymGenie-Web` (Relative to Current Live `00018` Baseline)

### A. Direct Messages Rejected After a Block (UX Caveat on Web)
- **What happens in the database:** The applied `00018` `messages_insert` RLS policy already rejects `INSERT INTO public.messages` in `type = 'direct'` chats when both users are in `conversation_members` and blocked, and `00019` closes the bypass where the counterpart deleted their `conversation_members` row (via `direct_user_pair`). Rejection returns PostgreSQL `42501` / HTTP `403` (`"new row violates row-level security policy for table \"messages\""`).
- **How `GymGenie-Web` behaves right now:**
  - In `GymGenie-Web/src/services/chatService.ts:124-142`, `isUserBlockedByMe()` and `isUserBlocked()` read **only browser `localStorage`** (`gymgenie_chat_blocks_<userId>`) — Web never reads `public.user_blocks` or calls `is_blocked_between()`.
  - Therefore, if **User A blocks User B on Mobile** (or on a different browser/device):
    1. User B's Web browser has no matching `localStorage` entry, so `GymGenie-Web/src/pages/shared/MessagesPage.tsx:388-390` evaluates `isBlockedGeneral = false` and leaves the message composer `<input>` enabled.
    2. When User B submits a message on Web, `chatService.sendMessage()` (`MessagesPage.tsx:400`) hits `messages_insert` RLS and is **authoritatively rejected by Postgres** (the message is NOT persisted and NOT delivered to User A).
    3. `MessagesPage.tsx:403-406` enters `if (error)`, restores the typed draft (`setInputText(text)`), and shows a toast — **known Web bug:** line 404 currently uses the wrong translation key `toast.error(t('chat.groupCreateFailed'))` (*"Failed to create group"*).
  - The same applies if User A blocks User B on Mobile and then opens Web on a second browser: User A's own Web input remains enabled until Web is updated to read `public.user_blocks` / `is_blocked_between()`, and attempting to send is cleanly rejected by RLS.
- **Recommended follow-up for `GymGenie-Web` (separate Web PR):** Update `MessagesPage.tsx:404` to use a send-failure/blocked message key and read block status from `public.user_blocks` + `is_blocked_between()` instead of `localStorage` alone.

### B. Contact Discovery & Starting Direct / Group Chats on Web (New Behavior Added by `00019`)
- Because `00019` integrates `is_blocked_between()` into `public.can_communicate()`, `public.discoverable_profiles` (`00017:926-936`) now excludes blocked users from Web's contact queries (`chatService.ts:272, 430`) and `create_direct_conversation()` rejects blocked pairs server-side with `'Direct communication is blocked between these users'`.
- **Two Web nuances to note:**
  1. **Fallback when all contacts are blocked (`chatService.ts:434`):** `getEligibleGroupMembers()` checks `if (!error && discoverable && discoverable.length > 0)`. If an Owner/Trainer blocks every discoverable user so `discoverable_profiles` returns `[]`, Web falls back to `getEligibleGroupMembersFallback()` (direct `profiles` query). Even then, calling `create_direct_conversation()` fails cleanly server-side with `'Direct communication is blocked between these users'` (`42501`), surfaced by `MessagesPage.tsx:658` (`toast.error(error)`).
  2. **Group member picker visibility:** Web's "New Group Chat" modal (`chatService.ts:430`) also reads `discoverable_profiles`. If an Owner blocks a member 1-to-1, that member will not appear in Web's group-creation picker while blocked. Existing group conversations are **unaffected** (`messages_insert` checks blocking only for `c.type = 'direct'`).

### C. Positive Realtime Fixes for `GymGenie-Web` (and Zero Impact of `00020`)
- **Existing Web `message_user_deletions` queries:** Already succeed on the live `00018` DB, and remain working after `00019` and even after `00019_rollback.sql`.
- **Fixes Web's currently broken `"Delete for me"` Realtime listener (`deletions_realtime: false -> true`):** Adding `public.message_user_deletions` to `supabase_realtime` enables Web's `chat-deletions:...` subscription (`chatService.ts:1251-1260`) to receive live cross-tab/cross-device deletion events.
- **Fixes Web's `conversations` Realtime `UPDATE` payload (`conversations_full_identity: false -> true`):** Setting `REPLICA IDENTITY FULL` on `public.conversations` populates `oldRecord` cleanly for Web's `chat-conversation-management:...` channel (`chatService.ts:1111-1120`).
- **Impact of `00020` (`get_my_conversation_summaries`) on Web:** Zero breaking impact — purely additive. Web can adopt it later to remove its own N+1 loop in `chatService.ts:612-674`.

---

## 3. Staging Verification Steps

Run these checks on a **staging** Supabase project (cloned from the live `00018` schema, never production first) using two test accounts — e.g., **Owner A** and **Trainer B** (plus a third user **Trainee C** for anti-probing):

1. **Seed pre-existing `00018` rows before applying `00019` (data-preservation check):**
   - Create at least 1 row in `public.user_blocks`, 1 row in `public.message_user_deletions`, 1 row in `public.conversation_user_deletions`, and 1 soft-deleted message (`is_deleted_for_all = true`) in `public.messages`, and record row counts.
2. **Apply `00019` twice (forward + idempotency check) and apply `00020`:**
   - Execute `00019_chat_moderation_and_realtime_hardening.sql`.
   - Execute `00019_chat_moderation_and_realtime_hardening.sql` a **second time** to verify clean re-runnability with zero errors.
   - Verify row counts in `user_blocks`, `message_user_deletions`, `conversation_user_deletions`, and `messages` are **unchanged**.
   - Execute `00020_chat_conversation_summaries_rpc.sql`.
3. **Re-run the 4-boolean hardening verification query (SQL):**
   ```sql
   SELECT
     (pg_get_functiondef('public.can_communicate(uuid,uuid)'::regprocedure) ILIKE '%is_blocked_between%')
       AS block_enforced,
     (pg_get_functiondef('public.is_blocked_between(uuid,uuid)'::regprocedure) ILIKE '%auth.uid()%')
       AS block_check_guarded,
     EXISTS (
       SELECT 1
       FROM pg_publication_tables
       WHERE pubname = 'supabase_realtime'
         AND schemaname = 'public'
         AND tablename = 'message_user_deletions'
     ) AS deletions_realtime,
     EXISTS (
       SELECT 1
       FROM pg_class c
       JOIN pg_namespace n ON n.oid = c.relnamespace
       WHERE n.nspname = 'public'
         AND c.relname = 'conversations'
         AND c.relreplident = 'f'
     ) AS conversations_full_identity;
   ```
   - **Expected:** `block_enforced = true`, `block_check_guarded = true`, `deletions_realtime = true`, `conversations_full_identity = true`.
4. **Verify anti-probing guard on `is_blocked_between` (as Trainee C authenticated JWT):**
   - Call `supabase.rpc('is_blocked_between', { p_user_a: ownerA_id, p_user_b: trainerB_id })`.
   - **Expected:** Rejected with PostgreSQL error `42501` (`Access denied: cannot probe block status between other users`).
5. **Verify blocking + Web/Mobile cross-client rejection:**
   - Sign in as Owner A on Mobile and Trainer B on Web; open their direct conversation and send 1 message each way to confirm baseline delivery.
   - On Mobile, Owner A taps **Chat options → Block user**.
   - On Web (without refreshing `localStorage`), Trainer B tries to send a message in the direct chat.
   - **Expected:** Postgres RLS rejects the `INSERT` (`42501`); message does NOT appear for Owner A; Trainer B's draft is preserved in the Web input.
   - On Web/Mobile, verify Trainer B is absent from Owner A's `discoverable_profiles` and calling `create_direct_conversation(ownerA_id, trainerB_id)` fails with `'Direct communication is blocked between these users'`.
   - Verify group chat messages between Owner A and Trainer B in a shared group still succeed.
   - On Mobile, Owner A taps **Unblock**; verify direct messaging resumes immediately on both Mobile and Web.
6. **Verify message deletion & Realtime sync:**
   - Send 2 messages from Owner A.
   - Delete message 1 **"Delete for me"** on Mobile → verify it disappears immediately on Mobile AND via Realtime on Web (`message_user_deletions`), while remaining visible to Trainer B.
   - Delete message 2 **"Delete for everyone"** on Mobile → verify `content` is purged to `''` and `is_deleted_for_all = true` in DB, and both Mobile and Web render *"This message was deleted"*.
   - Confirm Trainer B calling `delete_message_for_everyone` on Owner A's message fails with `42501`.
7. **Verify `00020` summary RPC (`get_my_conversation_summaries`):**
   - Call `supabase.rpc('get_my_conversation_summaries')` as Owner A → verify `unread_count` (as JSON integer) and `last_message_*` match visible messages (excluding deleted-for-me messages).
   - Owner A taps **Delete conversation** → verify `get_my_conversation_summaries()` omits the cleared conversation until Trainer B sends a fresh message, after which only the fresh message appears.
8. **Verify non-destructive rollback on staging:**
   - Run `00019_rollback.sql`, confirm all seeded `00018` rows still exist, confirm `get_my_conversation_summaries()` (`00020`) still executes cleanly, confirm Web chat reads still succeed, then re-apply `00019_chat_moderation_and_realtime_hardening.sql` to verify clean forward recovery.

---

## 4. Rollback Steps (Non-Destructive)

Because [`00019_rollback.sql`](./00019_rollback.sql) **never drops** any `00018` table, column, index, or RPC, `00019` and `00020` can be rolled back **independently** with zero data loss:

1. **To roll back `00020` only** (remove `get_my_conversation_summaries()`):
   - Run [`00020_rollback.sql`](./00020_rollback.sql).
   - `GymGenie-Mobile` automatically falls back to batched O(1) client queries.
2. **To roll back `00019` back to the applied `00018` baseline** (with or without rolling back `00020`):
   - Run [`00019_rollback.sql`](./00019_rollback.sql).
   - Reverts `message_user_deletions` Realtime registration, restores `conversations` replica identity to `DEFAULT` (keeps `messages` at `FULL`), restores `00018` `messages_insert` + `00018` RPC bodies + `00017` `can_communicate` / `create_direct_conversation`, and drops only the three `AS RESTRICTIVE` policies added by `00019`.
   - **All `00018` tables (`user_blocks`, `message_user_deletions`, `conversation_user_deletions`), columns (`messages.is_deleted_for_all`, `messages.deleted_at`), existing rows, `00018` RPCs, `GymGenie-Web` reads, and `00020` (`get_my_conversation_summaries()`) remain intact.**
3. **Verify post-rollback state (SQL):**
   ```sql
   -- Confirm 00018 tables and columns were NOT dropped (should return 3 tables and 2 columns)
   SELECT table_name FROM information_schema.tables
   WHERE table_schema = 'public'
     AND table_name IN ('user_blocks', 'message_user_deletions', 'conversation_user_deletions');

   SELECT column_name FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'messages'
     AND column_name IN ('is_deleted_for_all', 'deleted_at');

   -- Confirm 00019 hardening reverted while messages stays REPLICA IDENTITY FULL ('f')
   SELECT relname, relreplident
   FROM pg_class
   WHERE relname IN ('messages', 'conversations');

   -- Confirm 00020 RPC was dropped (only if 00020_rollback.sql was run; expect 0 rows)
   SELECT proname FROM pg_proc
   WHERE pronamespace = 'public'::regnamespace
     AND proname = 'get_my_conversation_summaries';
   ```
