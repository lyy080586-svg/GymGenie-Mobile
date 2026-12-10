-- ============================================================================
-- PROPOSED Migration: 00020_chat_conversation_summaries_rpc.sql
-- (Previously numbered 00019_chat_conversation_summaries_rpc.sql; renumbered
--  to 00020 because 00018 is already applied and 00019 is now the forward
--  moderation & realtime hardening migration on top of 00018.)
--
-- Status: PROPOSAL ONLY — Safe to run on top of applied 00018 + 00019, and
--         continues to work even if 00019_rollback.sql is executed because
--         00019_rollback.sql preserves all 00018 tables and columns.
--
-- Purpose:
--   Replaces the 3*N per-conversation N+1 query storm in Mobile (and optionally
--   Web) with a single set-based RPC returning each visible conversation's
--   metadata, latest visible message (respecting per-user cleared_at and
--   delete-for-me), and accurate unread count.
--
-- Security Model:
--   SECURITY INVOKER — executes with the caller's privileges so all RLS policies
--   on conversation_members, conversations, messages, conversation_user_deletions,
--   and message_user_deletions remain strictly enforced.
-- ============================================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.get_my_conversation_summaries()
RETURNS TABLE (
  conversation_id UUID,
  type public.conversation_type,
  name TEXT,
  created_by UUID,
  created_at TIMESTAMPTZ,
  updated_at TIMESTAMPTZ,
  last_message_id UUID,
  last_message_sender_id UUID,
  last_message_content TEXT,
  last_message_created_at TIMESTAMPTZ,
  last_message_is_deleted_for_all BOOLEAN,
  unread_count INTEGER
)
LANGUAGE plpgsql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
#variable_conflict use_column
DECLARE
  _caller UUID := auth.uid();
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  RETURN QUERY
  SELECT
    c.id AS conversation_id,
    c.type,
    c.name,
    c.created_by,
    c.created_at,
    c.updated_at,
    lm.id AS last_message_id,
    lm.sender_id AS last_message_sender_id,
    CASE WHEN lm.is_deleted_for_all THEN '' ELSE lm.content END AS last_message_content,
    lm.created_at AS last_message_created_at,
    COALESCE(lm.is_deleted_for_all, FALSE) AS last_message_is_deleted_for_all,
    COALESCE(uc.unread_total, 0) AS unread_count
  FROM public.conversation_members cm
  JOIN public.conversations c
    ON c.id = cm.conversation_id
  LEFT JOIN public.conversation_user_deletions cud
    ON cud.conversation_id = c.id
   AND cud.user_id = _caller
  LEFT JOIN LATERAL (
    SELECT
      m.id,
      m.sender_id,
      m.content,
      m.created_at,
      m.is_deleted_for_all
    FROM public.messages m
    WHERE m.conversation_id = c.id
      AND (cud.cleared_at IS NULL OR m.created_at > cud.cleared_at)
      AND NOT EXISTS (
        SELECT 1
        FROM public.message_user_deletions mud
        WHERE mud.message_id = m.id
          AND mud.user_id = _caller
      )
    ORDER BY m.created_at DESC
    LIMIT 1
  ) lm ON TRUE
  LEFT JOIN LATERAL (
    SELECT COUNT(*)::INTEGER AS unread_total
    FROM public.messages m
    WHERE m.conversation_id = c.id
      AND m.sender_id <> _caller
      AND (
        GREATEST(
          COALESCE(cm.last_read_at, '-infinity'::timestamptz),
          COALESCE(cud.cleared_at, '-infinity'::timestamptz)
        ) = '-infinity'::timestamptz
        OR m.created_at > GREATEST(
          COALESCE(cm.last_read_at, '-infinity'::timestamptz),
          COALESCE(cud.cleared_at, '-infinity'::timestamptz)
        )
      )
      AND NOT EXISTS (
        SELECT 1
        FROM public.message_user_deletions mud
        WHERE mud.message_id = m.id
          AND mud.user_id = _caller
      )
  ) uc ON TRUE
  WHERE cm.user_id = _caller
    -- Hide cleared conversations until a newer visible message arrives
    AND (cud.cleared_at IS NULL OR lm.id IS NOT NULL)
  ORDER BY COALESCE(lm.created_at, c.updated_at) DESC;
END;
$$;

ALTER FUNCTION public.get_my_conversation_summaries() OWNER TO postgres;
REVOKE ALL ON FUNCTION public.get_my_conversation_summaries() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.get_my_conversation_summaries() TO authenticated, service_role;

-- Reload PostgREST schema cache so the new RPC is immediately visible
NOTIFY pgrst, 'reload schema';

COMMIT;
