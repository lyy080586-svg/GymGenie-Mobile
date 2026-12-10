-- ============================================================================
-- PROPOSED Rollback: 00020_rollback.sql
-- Removes the additive conversation summary RPC.
-- Safe to run at any time (and safe to re-run); GymGenie-Mobile automatically
-- falls back to batched O(1) client queries when get_my_conversation_summaries()
-- is absent. Does not touch any tables, columns, or data.
-- ============================================================================

BEGIN;

DROP FUNCTION IF EXISTS public.get_my_conversation_summaries();

-- Reload PostgREST schema cache after dropping 00020 RPC
NOTIFY pgrst, 'reload schema';

COMMIT;
