-- ============================================================================
-- PROPOSED Rollback: 00018_rollback.sql
-- Reverts 00018_chat_management_deletion_and_blocking_corrected.sql back to
-- the 00017_messaging_system_repair.sql baseline.
--
-- WARNING:
--   1. Execute 00019_rollback.sql FIRST if 00019_chat_conversation_summaries_rpc.sql
--      was applied (00019 depends on 00018 columns and tables).
--   2. Dropping user_blocks, message_user_deletions, conversation_user_deletions,
--      and messages.is_deleted_for_all / deleted_at permanently discards block
--      relationships and per-user deletion/clear state. Messages previously purged
--      by delete_message_for_everyone will remain empty strings.
--   3. Note that GymGenie-Web (src/services/chatService.ts) currently queries
--      message_user_deletions unconditionally; rolling back 00018 will cause Web
--      chat reads to fail unless Web also ships a fallback. GymGenie-Mobile's
--      Phase 1 fallback automatically degrades to 00017 behavior after rollback.
-- ============================================================================

BEGIN;

-- 1. Remove message_user_deletions from supabase_realtime publication
DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM pg_publication_tables
    WHERE pubname = 'supabase_realtime'
      AND schemaname = 'public'
      AND tablename = 'message_user_deletions'
  ) THEN
    ALTER PUBLICATION supabase_realtime DROP TABLE public.message_user_deletions;
  END IF;
END;
$$;

-- 2. Restore default replica identity on messages and conversations
ALTER TABLE public.conversations REPLICA IDENTITY DEFAULT;
ALTER TABLE public.messages REPLICA IDENTITY DEFAULT;

-- 3. Restore 00017 messages_insert policy (without blocking check)
DROP POLICY IF EXISTS messages_insert ON public.messages;
CREATE POLICY messages_insert ON public.messages
  FOR INSERT
  WITH CHECK (
    public.is_active_user()
    AND sender_id = auth.uid()
    AND public.is_conversation_member(public.messages.conversation_id, auth.uid())
  );

-- 4. Restore 00017 can_communicate() (without blocking check)
CREATE OR REPLACE FUNCTION public.can_communicate(
  _caller UUID,
  _target UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller_active BOOLEAN;
  _caller_role public.user_role;
  _target_active BOOLEAN;
  _target_role public.user_role;
BEGIN
  IF _caller IS NULL OR _target IS NULL OR _caller = _target THEN
    RETURN FALSE;
  END IF;

  IF auth.uid() IS NOT NULL AND _caller <> auth.uid() THEN
    RAISE EXCEPTION 'Access denied: cannot probe communication permissions for another user';
  END IF;

  SELECT is_active, role INTO _caller_active, _caller_role
  FROM public.profiles WHERE id = _caller;

  IF _caller_active IS NOT TRUE OR _caller_role IS NULL THEN
    RETURN FALSE;
  END IF;

  SELECT is_active, role INTO _target_active, _target_role
  FROM public.profiles WHERE id = _target;

  IF _target_active IS NOT TRUE OR _target_role IS NULL THEN
    RETURN FALSE;
  END IF;

  IF _caller_role = 'owner' THEN
    RETURN _target_role IN ('trainer', 'trainee');
  END IF;

  IF _caller_role = 'trainer' THEN
    IF _target_role = 'owner' THEN
      RETURN TRUE;
    ELSIF _target_role = 'trainee' THEN
      RETURN public.is_trainer_of(_caller, _target);
    ELSE
      RETURN FALSE;
    END IF;
  END IF;

  IF _caller_role = 'trainee' THEN
    IF _target_role = 'owner' THEN
      RETURN TRUE;
    ELSIF _target_role = 'trainer' THEN
      RETURN public.is_trainer_of(_target, _caller);
    ELSE
      RETURN FALSE;
    END IF;
  END IF;

  RETURN FALSE;
END;
$$;

ALTER FUNCTION public.can_communicate(UUID, UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.can_communicate(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_communicate(UUID, UUID) TO authenticated, service_role;

-- 5. Restore 00017 create_direct_conversation() (without is_blocked_between reference)
CREATE OR REPLACE FUNCTION public.create_direct_conversation(
  p_user_a UUID,
  p_user_b UUID
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller UUID := auth.uid();
  _other UUID;
  _pair TEXT;
  _conv_id UUID;
  _caller_role public.user_role;
  _other_role public.user_role;
  _other_active BOOLEAN;
  _existing_count INTEGER;
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive';
  END IF;

  IF p_user_a IS NULL OR p_user_b IS NULL THEN
    RAISE EXCEPTION 'Participant user IDs cannot be null';
  END IF;

  IF p_user_a = p_user_b THEN
    RAISE EXCEPTION 'Cannot create direct conversation with self';
  END IF;

  IF _caller <> p_user_a AND _caller <> p_user_b THEN
    RAISE EXCEPTION 'Caller must be a participant in the conversation';
  END IF;

  _other := CASE WHEN _caller = p_user_a THEN p_user_b ELSE p_user_a END;

  IF NOT public.can_communicate(_caller, _other) THEN
    SELECT is_active, role INTO _other_active, _other_role
    FROM public.profiles WHERE id = _other;

    IF _other_active IS NOT TRUE THEN
      RAISE EXCEPTION 'Target user does not exist or is inactive';
    END IF;

    SELECT role INTO _caller_role FROM public.profiles WHERE id = _caller;

    IF _caller_role = 'trainer' AND _other_role = 'trainee' THEN
      RAISE EXCEPTION 'Trainer is not assigned to this trainee';
    ELSIF _caller_role = 'trainee' AND _other_role = 'trainer' THEN
      RAISE EXCEPTION 'Trainee is not assigned to this trainer';
    ELSIF _caller_role = 'trainee' AND _other_role = 'trainee' THEN
      RAISE EXCEPTION 'Direct messaging between trainees is not permitted';
    ELSIF _caller_role = 'trainer' AND _other_role = 'trainer' THEN
      RAISE EXCEPTION 'Direct messaging between trainers is not permitted';
    ELSE
      RAISE EXCEPTION 'Unauthorized communication between users';
    END IF;
  END IF;

  _pair := concat_ws(':', LEAST(p_user_a::text, p_user_b::text), GREATEST(p_user_a::text, p_user_b::text));

  PERFORM pg_advisory_xact_lock(hashtext('direct_conv:' || _pair)::bigint);

  SELECT id INTO _conv_id
  FROM public.conversations
  WHERE direct_user_pair = _pair
    AND type = 'direct'
  LIMIT 1;

  IF _conv_id IS NOT NULL THEN
    SELECT COUNT(*) INTO _existing_count
    FROM public.conversation_members
    WHERE conversation_id = _conv_id;

    IF _existing_count > 2 THEN
      RAISE EXCEPTION 'Integrity error: direct conversation has invalid membership count';
    END IF;

    IF EXISTS (
      SELECT 1 FROM public.conversation_members
      WHERE conversation_id = _conv_id
        AND user_id <> _caller
        AND user_id <> _other
    ) THEN
      RAISE EXCEPTION 'Integrity error: direct conversation contains unauthorized participants';
    END IF;

    INSERT INTO public.conversation_members (conversation_id, user_id)
    VALUES (_conv_id, _caller), (_conv_id, _other)
    ON CONFLICT (conversation_id, user_id) DO NOTHING;

    RETURN _conv_id;
  END IF;

  INSERT INTO public.conversations (type, direct_user_pair, created_by)
  VALUES ('direct', _pair, _caller)
  RETURNING id INTO _conv_id;

  INSERT INTO public.conversation_members (conversation_id, user_id)
  VALUES (_conv_id, _caller), (_conv_id, _other)
  ON CONFLICT (conversation_id, user_id) DO NOTHING;

  RETURN _conv_id;
END;
$$;

ALTER FUNCTION public.create_direct_conversation(UUID, UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.create_direct_conversation(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.create_direct_conversation(UUID, UUID) TO authenticated, service_role;

-- 6. Drop 00018 RPCs
DROP FUNCTION IF EXISTS public.delete_conversation_for_user(UUID);
DROP FUNCTION IF EXISTS public.delete_message_for_everyone(UUID);
DROP FUNCTION IF EXISTS public.delete_message_for_me(UUID);
DROP FUNCTION IF EXISTS public.unblock_user(UUID);
DROP FUNCTION IF EXISTS public.block_user(UUID);
DROP FUNCTION IF EXISTS public.is_blocked_between(UUID, UUID);

-- 7. Drop 00018 tables and message columns
DROP TABLE IF EXISTS public.conversation_user_deletions;
DROP TABLE IF EXISTS public.message_user_deletions;
DROP TABLE IF EXISTS public.user_blocks;

ALTER TABLE public.messages DROP COLUMN IF EXISTS deleted_at;
ALTER TABLE public.messages DROP COLUMN IF EXISTS is_deleted_for_all;

-- Reload PostgREST schema cache after dropping 00018 objects
NOTIFY pgrst, 'reload schema';

COMMIT;
