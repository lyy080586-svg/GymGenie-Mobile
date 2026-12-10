-- ============================================================================
-- PROPOSED Rollback: 00019_rollback.sql
-- Removes the additive conversation summary RPC.
-- Safe to run at any time; GymGenie-Mobile automatically falls back to batched
-- O(1) client queries when get_my_conversation_summaries() is absent.
-- ============================================================================

BEGIN;

DROP FUNCTION IF EXISTS public.get_my_conversation_summaries();

-- Reload PostgREST schema cache after dropping 00019 RPC
NOTIFY pgrst, 'reload schema';

COMMIT;
