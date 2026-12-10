-- ============================================================================
-- PROPOSED Rollback: 00019_rollback.sql
-- Reverts 00019_chat_moderation_and_realtime_hardening.sql back to the
-- already-applied 00018_chat_management_deletion_and_blocking.sql baseline.
--
-- NON-DESTRUCTIVE GUARANTEE:
--   - NEVER drops public.user_blocks, public.message_user_deletions, or
--     public.conversation_user_deletions.
--   - NEVER drops public.messages.is_deleted_for_all or public.messages.deleted_at.
--   - NEVER drops any 00018 RPC (is_blocked_between, block_user, unblock_user,
--     delete_message_for_me, delete_message_for_everyone, delete_conversation_for_user).
--   - Preserves 100% of existing moderation data, keeps public.messages at
--     REPLICA IDENTITY FULL (as set by 00018), keeps GymGenie-Web working,
--     and keeps 00020_chat_conversation_summaries_rpc.sql (get_my_conversation_summaries)
--     working without needing to roll back 00020 first.
--   - Safe to re-run (idempotent).
-- ============================================================================

BEGIN;

-- 1. Remove message_user_deletions from supabase_realtime publication
--    (keeps messages, conversations, and conversation_members registered)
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

-- 2. Restore public.conversations replica identity to DEFAULT
--    (leaves public.messages at REPLICA IDENTITY FULL as set by applied 00018)
ALTER TABLE public.conversations REPLICA IDENTITY DEFAULT;

-- 3. Restore applied 00018 messages_insert policy (conversation_members check only)
DROP POLICY IF EXISTS messages_insert ON public.messages;
CREATE POLICY messages_insert ON public.messages
  FOR INSERT
  WITH CHECK (
    public.is_active_user()
    AND sender_id = auth.uid()
    AND public.is_conversation_member(public.messages.conversation_id, auth.uid())
    AND NOT EXISTS (
      SELECT 1
      FROM public.conversations c
      JOIN public.conversation_members cm ON cm.conversation_id = c.id
      WHERE c.id = public.messages.conversation_id
        AND c.type = 'direct'
        AND cm.user_id <> auth.uid()
        AND public.is_blocked_between(auth.uid(), cm.user_id)
    )
  );

-- 4. Restore 00017 can_communicate() (active on applied 00018 baseline)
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

-- 5. Restore 00017 create_direct_conversation() (active on applied 00018 baseline)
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

-- 6. Restore applied 00018 RPC definitions via CREATE OR REPLACE (never DROP)
CREATE OR REPLACE FUNCTION public.is_blocked_between(
  p_user_a UUID,
  p_user_b UUID
)
RETURNS BOOLEAN
LANGUAGE sql
SECURITY DEFINER
STABLE
SET search_path = pg_catalog, public
AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.user_blocks
    WHERE (blocker_id = p_user_a AND blocked_id = p_user_b)
       OR (blocker_id = p_user_b AND blocked_id = p_user_a)
  );
$$;

ALTER FUNCTION public.is_blocked_between(UUID, UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.is_blocked_between(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_blocked_between(UUID, UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.block_user(
  p_target_user_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller UUID := auth.uid();
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive';
  END IF;

  IF p_target_user_id IS NULL OR _caller = p_target_user_id THEN
    RAISE EXCEPTION 'Cannot block yourself or null user';
  END IF;

  INSERT INTO public.user_blocks (blocker_id, blocked_id)
  VALUES (_caller, p_target_user_id)
  ON CONFLICT (blocker_id, blocked_id) DO NOTHING;

  RETURN TRUE;
END;
$$;

ALTER FUNCTION public.block_user(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.block_user(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.block_user(UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.unblock_user(
  p_target_user_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller UUID := auth.uid();
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive';
  END IF;

  DELETE FROM public.user_blocks
  WHERE blocker_id = _caller AND blocked_id = p_target_user_id;

  RETURN TRUE;
END;
$$;

ALTER FUNCTION public.unblock_user(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.unblock_user(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unblock_user(UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.delete_message_for_me(
  p_message_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller UUID := auth.uid();
  _conv_id UUID;
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive';
  END IF;

  IF p_message_id IS NULL THEN
    RAISE EXCEPTION 'Message ID cannot be null';
  END IF;

  SELECT conversation_id INTO _conv_id
  FROM public.messages
  WHERE id = p_message_id;

  IF _conv_id IS NULL THEN
    RAISE EXCEPTION 'Message not found';
  END IF;

  IF NOT public.is_conversation_member(_conv_id, _caller) THEN
    RAISE EXCEPTION 'Access denied: not a conversation member';
  END IF;

  INSERT INTO public.message_user_deletions (message_id, user_id)
  VALUES (p_message_id, _caller)
  ON CONFLICT (message_id, user_id) DO NOTHING;

  RETURN TRUE;
END;
$$;

ALTER FUNCTION public.delete_message_for_me(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.delete_message_for_me(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_message_for_me(UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.delete_message_for_everyone(
  p_message_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller UUID := auth.uid();
  _sender UUID;
  _conv_id UUID;
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive';
  END IF;

  IF p_message_id IS NULL THEN
    RAISE EXCEPTION 'Message ID cannot be null';
  END IF;

  SELECT sender_id, conversation_id INTO _sender, _conv_id
  FROM public.messages
  WHERE id = p_message_id;

  IF _sender IS NULL THEN
    RAISE EXCEPTION 'Message not found';
  END IF;

  IF NOT public.is_conversation_member(_conv_id, _caller) THEN
    RAISE EXCEPTION 'Access denied: not a conversation member';
  END IF;

  IF _caller <> _sender THEN
    RAISE EXCEPTION 'Access denied: only the sender can delete a message for everyone';
  END IF;

  UPDATE public.messages
  SET is_deleted_for_all = TRUE,
      deleted_at = now(),
      content = ''
  WHERE id = p_message_id;

  RETURN TRUE;
END;
$$;

ALTER FUNCTION public.delete_message_for_everyone(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.delete_message_for_everyone(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_message_for_everyone(UUID) TO authenticated, service_role;

CREATE OR REPLACE FUNCTION public.delete_conversation_for_user(
  p_conversation_id UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
DECLARE
  _caller UUID := auth.uid();
BEGIN
  IF _caller IS NULL THEN
    RAISE EXCEPTION 'Not authenticated';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive';
  END IF;

  IF NOT public.is_conversation_member(p_conversation_id, _caller) THEN
    RAISE EXCEPTION 'Access denied: not a conversation member';
  END IF;

  INSERT INTO public.conversation_user_deletions (conversation_id, user_id, cleared_at)
  VALUES (p_conversation_id, _caller, now())
  ON CONFLICT (conversation_id, user_id)
  DO UPDATE SET cleared_at = EXCLUDED.cleared_at;

  RETURN TRUE;
END;
$$;

ALTER FUNCTION public.delete_conversation_for_user(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.delete_conversation_for_user(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.delete_conversation_for_user(UUID) TO authenticated, service_role;

-- 7. Remove only the AS RESTRICTIVE guard policies introduced by 00019
--    (keeps all permissive 00018 RLS policies and all 00018 tables/columns/rows intact)
DROP POLICY IF EXISTS "user_blocks_active_user_guard" ON public.user_blocks;
DROP POLICY IF EXISTS "message_user_deletions_active_user_guard" ON public.message_user_deletions;
DROP POLICY IF EXISTS "conversation_user_deletions_active_user_guard" ON public.conversation_user_deletions;

-- Reload PostgREST schema cache
NOTIFY pgrst, 'reload schema';

COMMIT;
