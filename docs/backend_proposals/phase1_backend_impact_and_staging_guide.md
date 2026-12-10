# Phase 1 Backend Proposals — Impact on GymGenie-Web, Staging Tests & Rollback Guide

> **Status:** Proposal files only. Nothing has been applied to any live or staging database, and `GymGenie-Supabase` / `GymGenie-Web` repositories have not been modified.

## 1. Proposed SQL Files
1. [`00018_chat_management_deletion_and_blocking_corrected.sql`](./00018_chat_management_deletion_and_blocking_corrected.sql) — Corrected replacement for the unapplied draft `GymGenie-Supabase/supabase/migrations/00018_chat_management_deletion_and_blocking.sql`. Fixes four defects:
   - Adds an `auth.uid()` anti-probing guard to `public.is_blocked_between(p_user_a, p_user_b)` (`ERRCODE = '42501'` if an authenticated caller probes two third-party UUIDs).
   - Integrates `public.is_blocked_between(_caller, _target)` into `public.can_communicate(_caller, _target)` and adds an explicit `'Direct communication is blocked between these users'` error branch in `public.create_direct_conversation(p_user_a, p_user_b)`.
   - Sets `REPLICA IDENTITY FULL` on **both** `public.messages` and `public.conversations`.
   - Adds `public.message_user_deletions` to the `supabase_realtime` publication (alongside `messages`, `conversations`, and `conversation_members`).
2. [`00018_rollback.sql`](./00018_rollback.sql) — Reverts `00018` back to the `00017` baseline.
3. [`00019_chat_conversation_summaries_rpc.sql`](./00019_chat_conversation_summaries_rpc.sql) — Additive `SECURITY INVOKER` RPC `public.get_my_conversation_summaries()` eliminating the `3*N` conversation-list N+1 query storm.
4. [`00019_rollback.sql`](./00019_rollback.sql) — Drops `public.get_my_conversation_summaries()`.

---

## 1.5 Schema Identifier Cross-Check (`00001`–`00017`)

Every existing table, column, enum, view, publication entry, and function signature referenced across the four SQL files was verified against `GymGenie-Supabase/supabase/migrations/00001`–`00017`:

| Category | Verified Identifier | Source Migration | Notes |
| :--- | :--- | :--- | :--- |
| Enum | `public.user_role` (`owner`, `trainer`, `trainee`) | `00001:24` | Used in `can_communicate`, `create_direct_conversation` |
| Enum | `public.conversation_type` (`direct`, `group`) | `00001:42` | Returned by `get_my_conversation_summaries()` |
| Table & Columns | `public.profiles` (`id`, `role`, `is_active`) | `00001:106-116` | FK target for `user_blocks`, `message_user_deletions`, `conversation_user_deletions`; queried in `can_communicate`, `create_direct_conversation` |
| Table & Columns | `public.conversations` (`id`, `type`, `name`, `created_by`, `created_at`, `updated_at`, `direct_user_pair`) | `00001:373-380`, `00004:226`, `00017:92` | `REPLICA IDENTITY FULL` in `00018_corrected`; restored to `DEFAULT` in `00018_rollback` |
| Table & Columns | `public.conversation_members` (`id`, `conversation_id`, `user_id`, `joined_at`, `last_read_at`, `UNIQUE(conversation_id, user_id)`) | `00001:382-389` | Schema uses `conversation_members` (never `conversation_participants`) |
| Table & Columns | `public.messages` (`id`, `conversation_id`, `sender_id`, `content`, `created_at`) + new `00018` (`is_deleted_for_all`, `deleted_at`) | `00001:391-397`, `00018` | `REPLICA IDENTITY FULL` in `00018_corrected`; restored to `DEFAULT` in `00018_rollback` |
| Function | `public.is_active_user()` (0 args) | `00005:26-47` | Zero-arg form (`is_active_user(UUID)` was dropped in `00005:23`) |
| Function | `public.is_trainer_of(p_trainer_id UUID, p_trainee_id UUID)` | `00001:85`, `00004:143-171` | Called inside `can_communicate()` |
| Function | `public.is_conversation_member(_conversation_id UUID, _user_id UUID DEFAULT auth.uid())` | `00017:100-128` | Always called with caller's `auth.uid()` to satisfy anti-probing guard |
| Function (replaced) | `public.can_communicate(_caller UUID, _target UUID)` | `00017:174-243` | Exact parameter names preserved for in-place `CREATE OR REPLACE` (keeps `public.discoverable_profiles` view `00017:926` and `can_add_conversation_member` `00017:255` intact) |
| Function (replaced) | `public.create_direct_conversation(p_user_a UUID, p_user_b UUID)` | `00017:452-573` | Exact parameter names preserved in both `00018_corrected` and `00018_rollback` |
| Publication | `supabase_realtime`: `messages`, `conversations`, `conversation_members`, `message_user_deletions` | `00017:956-980`, `00018_corrected` | `user_blocks` is intentionally NOT added to `supabase_realtime`; `00018_rollback` drops only `message_user_deletions` |

---

## 2. Detailed Real Impact on `GymGenie-Web`

### A. Direct Messages Rejected After a Block (Critical UX Caveat on Web)
- **What happens in the database:** Once `00018_corrected` is applied, the `messages_insert` RLS policy rejects any `INSERT INTO public.messages` in a `type = 'direct'` conversation when `public.is_blocked_between(auth.uid(), cm.user_id)` is `TRUE` (PostgreSQL `42501` / HTTP `403`, `"new row violates row-level security policy for table \"messages\""`).
- **How `GymGenie-Web` behaves right now:**
  - In `GymGenie-Web/src/services/chatService.ts:124-142`, `isUserBlockedByMe()` and `isUserBlocked()` read **only browser `localStorage`** (`gymgenie_chat_blocks_<userId>`) — Web never reads `public.user_blocks` or calls `is_blocked_between()`.
  - Therefore, if **User A blocks User B on Mobile** (or on a different browser/device):
    1. User B's Web browser has no matching `localStorage` entry, so `GymGenie-Web/src/pages/shared/MessagesPage.tsx:388-390` evaluates `isBlockedGeneral = false` and leaves the message composer `<input>` enabled.
    2. When User B submits a message on Web, `chatService.sendMessage()` (`MessagesPage.tsx:400`) hits `messages_insert` RLS and is **authoritatively rejected by Postgres** (the message is NOT persisted and NOT delivered to User A).
    3. `MessagesPage.tsx:403-406` enters `if (error)`, restores the typed draft (`setInputText(text)`), and shows a toast — **known Web bug:** line 404 currently uses the wrong translation key `toast.error(t('chat.groupCreateFailed'))` (*"Failed to create group"*).
  - The same applies if User A blocks User B on Mobile and then opens Web on a second browser: User A's own Web input remains enabled until Web is updated to read `public.user_blocks` / `is_blocked_between()`, and attempting to send is cleanly rejected by RLS.
- **Recommended follow-up for `GymGenie-Web` (separate Web PR):** Update `MessagesPage.tsx:404` to use a send-failure/blocked message key and read block status from `public.user_blocks` + `is_blocked_between()` instead of `localStorage` alone.

### B. Contact Discovery & Starting Direct / Group Chats on Web
- Because `public.can_communicate()` now returns `FALSE` for blocked pairs, `public.discoverable_profiles` (`00017:926-936`) automatically excludes blocked users from Web's contact queries (`chatService.ts:272, 430`).
- **Two Web nuances to note:**
  1. **Fallback when all contacts are blocked (`chatService.ts:434`):** `getEligibleGroupMembers()` checks `if (!error && discoverable && discoverable.length > 0)`. If an Owner/Trainer blocks every discoverable user so `discoverable_profiles` returns `[]`, Web falls back to `getEligibleGroupMembersFallback()` (direct `profiles` query). Even then, calling `create_direct_conversation()` fails cleanly server-side with `'Direct communication is blocked between these users'` (`42501`), surfaced by `MessagesPage.tsx:658` (`toast.error(error)`).
  2. **Group member picker visibility:** Web's "New Group Chat" modal (`chatService.ts:430`) also reads `discoverable_profiles`. If an Owner blocks a member 1-to-1, that member will not appear in Web's group-creation picker while blocked. Existing group conversations are **unaffected** (`messages_insert` checks blocking only for `c.type = 'direct'`).

### C. Positive Fixes for `GymGenie-Web`
- **Resolves Web's current hard crash:** `GymGenie-Web/src/services/chatService.ts:603-607, 714-719, 773-778` unconditionally queries `message_user_deletions` and throws if missing. Applying `00018_corrected` makes Web conversation loading, thread loading, and delete-for-me persistence work without throwing.
- **Fixes Web's live `"Delete for me"` Realtime listener:** Adding `public.message_user_deletions` to `supabase_realtime` enables Web's `chat-deletions:...` subscription (`chatService.ts:1251-1260`) to receive cross-tab/cross-device deletion events.
- **Fixes Web's `conversations` Realtime `UPDATE` payload:** Setting `REPLICA IDENTITY FULL` on `public.conversations` populates `oldRecord` cleanly for Web's `chat-conversation-management:...` channel (`chatService.ts:1111-1120`).
- **Impact of `00019` (`get_my_conversation_summaries`) on Web:** Zero breaking impact — purely additive. Web can adopt it later to remove its own N+1 loop in `chatService.ts:612-674`.

---

## 3. Staging Verification Steps

Run these checks on a **staging** Supabase project (never production first) using two test accounts — e.g., **Owner A** and **Trainer B** (plus a third user **Trainee C** for anti-probing):

1. **Apply proposals on staging in order:**
   - Execute `00018_chat_management_deletion_and_blocking_corrected.sql`.
   - Execute `00019_chat_conversation_summaries_rpc.sql`.
2. **Verify catalog objects, replica identity, and Realtime publication (SQL):**
   ```sql
   -- Confirm tables and columns exist
   SELECT table_name FROM information_schema.tables
   WHERE table_schema = 'public'
     AND table_name IN ('user_blocks', 'message_user_deletions', 'conversation_user_deletions');

   SELECT column_name FROM information_schema.columns
   WHERE table_schema = 'public' AND table_name = 'messages'
     AND column_name IN ('is_deleted_for_all', 'deleted_at');

   -- Confirm REPLICA IDENTITY FULL ('f') on messages and conversations
   SELECT relname, relreplident
   FROM pg_class
   WHERE relname IN ('messages', 'conversations');

   -- Confirm supabase_realtime publication includes all 4 chat tables
   SELECT tablename FROM pg_publication_tables
   WHERE pubname = 'supabase_realtime' AND schemaname = 'public'
     AND tablename IN ('messages', 'conversations', 'conversation_members', 'message_user_deletions');
   ```
3. **Verify anti-probing guard on `is_blocked_between` (as Trainee C authenticated JWT):**
   - Call `supabase.rpc('is_blocked_between', { p_user_a: ownerA_id, p_user_b: trainerB_id })`.
   - **Expected:** Rejected with PostgreSQL error `42501` (`Access denied: cannot probe block status between other users`).
4. **Verify blocking + Web/Mobile cross-client rejection:**
   - Sign in as Owner A on Mobile and Trainer B on Web; open their direct conversation and send 1 message each way to confirm baseline delivery.
   - On Mobile, Owner A taps **Chat options → Block user**.
   - On Web (without refreshing `localStorage`), Trainer B tries to send a message in the direct chat.
   - **Expected:** Postgres RLS rejects the `INSERT` (`42501`); message does NOT appear for Owner A; Trainer B's draft is preserved in the Web input.
   - On Web/Mobile, verify Trainer B is absent from Owner A's `discoverable_profiles` and calling `create_direct_conversation(ownerA_id, trainerB_id)` fails with `'Direct communication is blocked between these users'`.
   - Verify group chat messages between Owner A and Trainer B in a shared group still succeed.
   - On Mobile, Owner A taps **Unblock**; verify direct messaging resumes immediately on both Mobile and Web.
5. **Verify message deletion & Realtime sync:**
   - Send 2 messages from Owner A.
   - Delete message 1 **"Delete for me"** on Mobile → verify it disappears immediately on Mobile AND via Realtime on Web (`message_user_deletions`), while remaining visible to Trainer B.
   - Delete message 2 **"Delete for everyone"** on Mobile → verify `content` is purged to `''` and `is_deleted_for_all = true` in DB, and both Mobile and Web render *"This message was deleted"*.
   - Confirm Trainer B calling `delete_message_for_everyone` on Owner A's message fails with `42501`.
6. **Verify conversation clear & `00019` summary RPC:**
   - Call `supabase.rpc('get_my_conversation_summaries')` as Owner A → verify `unread_count` and `last_message_*` match visible messages (excluding deleted-for-me messages).
   - Owner A taps **Delete conversation** → verify `get_my_conversation_summaries()` omits the cleared conversation until Trainer B sends a fresh message, after which only the fresh message appears.
7. **Verify Mobile `00018` fallback (before applying `00018` or after rollback):**
   - Run Mobile against a `00017`-only staging DB: confirm conversations load, direct messages send/receive cleanly, and **Block user / Delete conversation / Delete for me / Delete for everyone** controls are hidden (not simulated).

---

## 4. Rollback Steps

If staging or deployment encounters issues, roll back in **strict reverse order**:

1. Run [`00019_rollback.sql`](./00019_rollback.sql) first (drops `public.get_my_conversation_summaries()`).
2. Run [`00018_rollback.sql`](./00018_rollback.sql) second (restores `00017` `messages_insert`, `can_communicate`, `create_direct_conversation`, default replica identities, removes `message_user_deletions` from `supabase_realtime`, and drops `00018` RPCs/tables/columns).
3. Verify post-rollback state:
   ```sql
   -- Should return 0 rows
   SELECT table_name FROM information_schema.tables
   WHERE table_schema = 'public'
     AND table_name IN ('user_blocks', 'message_user_deletions', 'conversation_user_deletions');

   -- Should return 0 rows
   SELECT proname FROM pg_proc
   WHERE pronamespace = 'public'::regnamespace
     AND proname IN (
       'get_my_conversation_summaries',
       'is_blocked_between',
       'block_user',
       'unblock_user',
       'delete_message_for_me',
       'delete_message_for_everyone',
       'delete_conversation_for_user'
     );
   ```
4. **Post-rollback client note:** `GymGenie-Mobile` (with Phase 1 applied) automatically detects the missing `00018`/`00019` schema and falls back to `00017` messaging with moderation UI hidden. `GymGenie-Web` will require a matching client fallback if `00018` is rolled back.
