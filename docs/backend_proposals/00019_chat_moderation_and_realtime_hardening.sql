-- ============================================================================
-- PROPOSED Migration: 00019_chat_moderation_and_realtime_hardening.sql
-- Status: PROPOSAL ONLY — DO NOT APPLY TO PRODUCTION WITHOUT STAGING SIGN-OFF
--
-- Purpose:
--   Safe, idempotent forward migration designed to run on top of the already-
--   applied 00018_chat_management_deletion_and_blocking.sql migration.
--   Preserves 100% of existing rows in user_blocks, message_user_deletions,
--   conversation_user_deletions, and messages, and can be re-run safely.
--
-- Resolves all four confirmed gaps in the applied 00018 migration:
--   1. block_enforced -> TRUE:
--      Integrates public.is_blocked_between() into public.can_communicate()
--      and public.create_direct_conversation(), and hardens messages_insert
--      to check both conversation_members and canonical conversations.direct_user_pair.
--   2. block_check_guarded -> TRUE:
--      Adds an anti-probing auth.uid() guard to public.is_blocked_between()
--      so authenticated callers cannot probe block status between third parties.
--   3. deletions_realtime -> TRUE:
--      Idempotently adds public.message_user_deletions (and ensures messages,
--      conversations, and conversation_members) to supabase_realtime publication.
--   4. conversations_full_identity -> TRUE:
--      Sets REPLICA IDENTITY FULL on public.conversations (and ensures it on
--      public.messages) so Realtime UPDATE payloads carry oldRecord.name cleanly.
--
-- Also aligns the three 00018 tables and all replaced functions with the
-- 00008 / 00010 / 00011 / 00017 conventions (OWNER TO postgres, AS RESTRICTIVE
-- active-user guards, TO authenticated policies, explicit UPDATE WITH CHECK,
-- service_role grants, NULL guards, and PostgREST schema cache reload).
-- ============================================================================

BEGIN;

-- ============================================================================
-- 1. Non-Destructive 00018 Table, Column, Index & Policy Hardening
--    (Preserves all existing rows; creates missing 00018 objects if absent.)
-- ============================================================================

-- 1.1 public.user_blocks
CREATE TABLE IF NOT EXISTS public.user_blocks (
  blocker_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  blocked_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (blocker_id, blocked_id),
  CONSTRAINT check_not_self_block CHECK (blocker_id <> blocked_id)
);

CREATE INDEX IF NOT EXISTS idx_user_blocks_blocked_id
  ON public.user_blocks(blocked_id);

ALTER TABLE public.user_blocks OWNER TO postgres;
ALTER TABLE public.user_blocks ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "user_blocks_active_user_guard" ON public.user_blocks;
CREATE POLICY "user_blocks_active_user_guard" ON public.user_blocks
  AS RESTRICTIVE
  FOR ALL
  TO authenticated
  USING (public.is_active_user())
  WITH CHECK (public.is_active_user());

DROP POLICY IF EXISTS user_blocks_select ON public.user_blocks;
CREATE POLICY user_blocks_select ON public.user_blocks
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND auth.uid() = blocker_id
  );

DROP POLICY IF EXISTS user_blocks_insert ON public.user_blocks;
CREATE POLICY user_blocks_insert ON public.user_blocks
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND auth.uid() = blocker_id
    AND blocker_id <> blocked_id
  );

DROP POLICY IF EXISTS user_blocks_delete ON public.user_blocks;
CREATE POLICY user_blocks_delete ON public.user_blocks
  FOR DELETE
  TO authenticated
  USING (
    public.is_active_user()
    AND auth.uid() = blocker_id
  );

REVOKE ALL ON TABLE public.user_blocks FROM anon, PUBLIC;
GRANT SELECT, INSERT, DELETE ON TABLE public.user_blocks TO authenticated;
GRANT ALL ON TABLE public.user_blocks TO service_role;

-- 1.2 public.messages soft-delete columns (idempotent; keeps all existing values)
ALTER TABLE public.messages
  ADD COLUMN IF NOT EXISTS is_deleted_for_all BOOLEAN NOT NULL DEFAULT FALSE;
ALTER TABLE public.messages
  ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ;

-- 1.3 public.message_user_deletions
CREATE TABLE IF NOT EXISTS public.message_user_deletions (
  message_id UUID NOT NULL REFERENCES public.messages(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  deleted_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (message_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_msg_user_del_user
  ON public.message_user_deletions(user_id);

ALTER TABLE public.message_user_deletions OWNER TO postgres;
ALTER TABLE public.message_user_deletions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "message_user_deletions_active_user_guard" ON public.message_user_deletions;
CREATE POLICY "message_user_deletions_active_user_guard" ON public.message_user_deletions
  AS RESTRICTIVE
  FOR ALL
  TO authenticated
  USING (public.is_active_user())
  WITH CHECK (public.is_active_user());

DROP POLICY IF EXISTS message_user_deletions_select ON public.message_user_deletions;
CREATE POLICY message_user_deletions_select ON public.message_user_deletions
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND auth.uid() = user_id
  );

DROP POLICY IF EXISTS message_user_deletions_insert ON public.message_user_deletions;
CREATE POLICY message_user_deletions_insert ON public.message_user_deletions
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND auth.uid() = user_id
  );

REVOKE ALL ON TABLE public.message_user_deletions FROM anon, PUBLIC;
GRANT SELECT, INSERT ON TABLE public.message_user_deletions TO authenticated;
GRANT ALL ON TABLE public.message_user_deletions TO service_role;

-- 1.4 public.conversation_user_deletions
CREATE TABLE IF NOT EXISTS public.conversation_user_deletions (
  conversation_id UUID NOT NULL REFERENCES public.conversations(id) ON DELETE CASCADE,
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  cleared_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  PRIMARY KEY (conversation_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_conv_user_del_user
  ON public.conversation_user_deletions(user_id);

ALTER TABLE public.conversation_user_deletions OWNER TO postgres;
ALTER TABLE public.conversation_user_deletions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS "conversation_user_deletions_active_user_guard" ON public.conversation_user_deletions;
CREATE POLICY "conversation_user_deletions_active_user_guard" ON public.conversation_user_deletions
  AS RESTRICTIVE
  FOR ALL
  TO authenticated
  USING (public.is_active_user())
  WITH CHECK (public.is_active_user());

DROP POLICY IF EXISTS conversation_user_deletions_select ON public.conversation_user_deletions;
CREATE POLICY conversation_user_deletions_select ON public.conversation_user_deletions
  FOR SELECT
  TO authenticated
  USING (
    public.is_active_user()
    AND auth.uid() = user_id
  );

DROP POLICY IF EXISTS conversation_user_deletions_insert ON public.conversation_user_deletions;
CREATE POLICY conversation_user_deletions_insert ON public.conversation_user_deletions
  FOR INSERT
  TO authenticated
  WITH CHECK (
    public.is_active_user()
    AND auth.uid() = user_id
  );

DROP POLICY IF EXISTS conversation_user_deletions_update ON public.conversation_user_deletions;
CREATE POLICY conversation_user_deletions_update ON public.conversation_user_deletions
  FOR UPDATE
  TO authenticated
  USING (
    public.is_active_user()
    AND auth.uid() = user_id
  )
  WITH CHECK (
    public.is_active_user()
    AND auth.uid() = user_id
  );

REVOKE ALL ON TABLE public.conversation_user_deletions FROM anon, PUBLIC;
GRANT SELECT, INSERT, UPDATE ON TABLE public.conversation_user_deletions TO authenticated;
GRANT ALL ON TABLE public.conversation_user_deletions TO service_role;

-- ============================================================================
-- 2. Anti-Probing Guard & Hardened 00018 RPCs (In-Place CREATE OR REPLACE)
-- ============================================================================

-- 2.1 public.is_blocked_between: replaces 00018 unguarded SQL function in-place
--     with an auth.uid() anti-probing guard.
CREATE OR REPLACE FUNCTION public.is_blocked_between(
  p_user_a UUID,
  p_user_b UUID
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
STABLE
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF p_user_a IS NULL OR p_user_b IS NULL THEN
    RETURN FALSE;
  END IF;

  -- ANTI-PROBING GUARD:
  -- Authenticated callers may only query block status for pairs that include auth.uid().
  IF auth.uid() IS NOT NULL AND auth.uid() <> p_user_a AND auth.uid() <> p_user_b THEN
    RAISE EXCEPTION 'Access denied: cannot probe block status between other users'
      USING ERRCODE = '42501';
  END IF;

  RETURN EXISTS (
    SELECT 1
    FROM public.user_blocks
    WHERE (blocker_id = p_user_a AND blocked_id = p_user_b)
       OR (blocker_id = p_user_b AND blocked_id = p_user_a)
  );
END;
$$;

ALTER FUNCTION public.is_blocked_between(UUID, UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.is_blocked_between(UUID, UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_blocked_between(UUID, UUID) TO authenticated, service_role;

-- 2.2 public.block_user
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
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  IF p_target_user_id IS NULL OR _caller = p_target_user_id THEN
    RAISE EXCEPTION 'Cannot block yourself or null user' USING ERRCODE = '22023';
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

-- 2.3 public.unblock_user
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
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  DELETE FROM public.user_blocks
  WHERE blocker_id = _caller AND blocked_id = p_target_user_id;

  RETURN TRUE;
END;
$$;

ALTER FUNCTION public.unblock_user(UUID) OWNER TO postgres;
REVOKE ALL ON FUNCTION public.unblock_user(UUID) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.unblock_user(UUID) TO authenticated, service_role;

-- 2.4 public.delete_message_for_me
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
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  IF p_message_id IS NULL THEN
    RAISE EXCEPTION 'Message ID cannot be null' USING ERRCODE = '22023';
  END IF;

  SELECT conversation_id INTO _conv_id
  FROM public.messages
  WHERE id = p_message_id;

  IF _conv_id IS NULL THEN
    RAISE EXCEPTION 'Message not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.is_conversation_member(_conv_id, _caller) THEN
    RAISE EXCEPTION 'Access denied: not a conversation member' USING ERRCODE = '42501';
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

-- 2.5 public.delete_message_for_everyone (Sender ONLY)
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
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  IF p_message_id IS NULL THEN
    RAISE EXCEPTION 'Message ID cannot be null' USING ERRCODE = '22023';
  END IF;

  SELECT sender_id, conversation_id INTO _sender, _conv_id
  FROM public.messages
  WHERE id = p_message_id;

  IF _sender IS NULL THEN
    RAISE EXCEPTION 'Message not found' USING ERRCODE = 'P0002';
  END IF;

  IF NOT public.is_conversation_member(_conv_id, _caller) THEN
    RAISE EXCEPTION 'Access denied: not a conversation member' USING ERRCODE = '42501';
  END IF;

  IF _caller <> _sender THEN
    RAISE EXCEPTION 'Access denied: only the sender can delete a message for everyone'
      USING ERRCODE = '42501';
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

-- 2.6 public.delete_conversation_for_user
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
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  IF p_conversation_id IS NULL THEN
    RAISE EXCEPTION 'Conversation ID cannot be null' USING ERRCODE = '22023';
  END IF;

  IF NOT public.is_conversation_member(p_conversation_id, _caller) THEN
    RAISE EXCEPTION 'Access denied: not a conversation member' USING ERRCODE = '42501';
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

-- ============================================================================
-- 3. Blocking Enforcement in Core Communication Functions & messages_insert RLS
-- ============================================================================

-- 3.1 Integrate directional blocking into public.can_communicate()
--     Exact 00017 parameter names (_caller, _target) preserved for in-place replace
--     so public.discoverable_profiles and public.can_add_conversation_member stay intact.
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

  -- ANTI-PROBING GUARD
  IF auth.uid() IS NOT NULL AND _caller <> auth.uid() THEN
    RAISE EXCEPTION 'Access denied: cannot probe communication permissions for another user'
      USING ERRCODE = '42501';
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

  -- Reject direct communication if either participant has blocked the other.
  IF public.is_blocked_between(_caller, _target) THEN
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

-- 3.2 Surface an explicit blocked-pair error in public.create_direct_conversation()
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
    RAISE EXCEPTION 'Not authenticated' USING ERRCODE = '28000';
  END IF;

  IF NOT public.is_active_user() THEN
    RAISE EXCEPTION 'User account is inactive' USING ERRCODE = '42501';
  END IF;

  IF p_user_a IS NULL OR p_user_b IS NULL THEN
    RAISE EXCEPTION 'Participant user IDs cannot be null' USING ERRCODE = '22023';
  END IF;

  IF p_user_a = p_user_b THEN
    RAISE EXCEPTION 'Cannot create direct conversation with self' USING ERRCODE = '22023';
  END IF;

  IF _caller <> p_user_a AND _caller <> p_user_b THEN
    RAISE EXCEPTION 'Caller must be a participant in the conversation' USING ERRCODE = '42501';
  END IF;

  _other := CASE WHEN _caller = p_user_a THEN p_user_b ELSE p_user_a END;

  IF NOT public.can_communicate(_caller, _other) THEN
    SELECT is_active, role INTO _other_active, _other_role
    FROM public.profiles WHERE id = _other;

    IF _other_active IS NOT TRUE THEN
      RAISE EXCEPTION 'Target user does not exist or is inactive';
    END IF;

    IF public.is_blocked_between(_caller, _other) THEN
      RAISE EXCEPTION 'Direct communication is blocked between these users'
        USING ERRCODE = '42501';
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

-- 3.3 Harden messages_insert to reject blocked direct messages even if the
--     counterpart deleted their conversation_members row under 00017:837-845.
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
      WHERE c.id = public.messages.conversation_id
        AND c.type = 'direct'
        AND (
          EXISTS (
            SELECT 1
            FROM public.conversation_members cm
            WHERE cm.conversation_id = c.id
              AND cm.user_id <> auth.uid()
              AND public.is_blocked_between(auth.uid(), cm.user_id)
          )
          OR (
            CASE
              WHEN c.direct_user_pair ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
              THEN (
                (
                  split_part(c.direct_user_pair, ':', 1)::uuid <> auth.uid()
                  AND public.is_blocked_between(auth.uid(), split_part(c.direct_user_pair, ':', 1)::uuid)
                )
                OR (
                  split_part(c.direct_user_pair, ':', 2)::uuid <> auth.uid()
                  AND public.is_blocked_between(auth.uid(), split_part(c.direct_user_pair, ':', 2)::uuid)
                )
              )
              ELSE FALSE
            END
          )
        )
    )
  );

-- ============================================================================
-- 4. Realtime Publication & Replica Identity (Idempotent)
-- ============================================================================

-- Full old-row payloads for message tombstones and conversation renames
ALTER TABLE public.messages REPLICA IDENTITY FULL;
ALTER TABLE public.conversations REPLICA IDENTITY FULL;

DO $$
DECLARE
  _tbl TEXT;
BEGIN
  IF EXISTS (SELECT 1 FROM pg_publication WHERE pubname = 'supabase_realtime') THEN
    FOREACH _tbl IN ARRAY ARRAY[
      'messages',
      'conversations',
      'conversation_members',
      'message_user_deletions'
    ] LOOP
      IF NOT EXISTS (
        SELECT 1
        FROM pg_publication_tables
        WHERE pubname = 'supabase_realtime'
          AND schemaname = 'public'
          AND tablename = _tbl
      ) THEN
        EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', _tbl);
      END IF;
    END LOOP;
  END IF;
END;
$$;

-- ============================================================================
-- 5. Reload PostgREST Schema Cache
-- ============================================================================
NOTIFY pgrst, 'reload schema';

COMMIT;
