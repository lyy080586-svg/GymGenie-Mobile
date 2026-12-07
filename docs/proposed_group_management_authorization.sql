-- PROPOSAL ONLY. Do not apply until reviewed and approved for Supabase.
-- Inspected against GymGenie-Supabase migration 00017_messaging_system_repair.sql.
-- This tightens authorization without changing table structure or the RPC signature.

BEGIN;

-- The existing create_group_conversation RPC still admits active Trainers.
-- This trigger rejects group inserts unless the authenticated creator is an
-- active Owner. The RPC remains atomic; a rejected insert rolls the transaction
-- back before membership rows are committed.
CREATE OR REPLACE FUNCTION public.require_owner_group_creator()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public
AS $$
BEGIN
  IF NEW.type = 'group' AND (
    auth.uid() IS NULL
    OR NEW.created_by IS DISTINCT FROM auth.uid()
    OR NOT public.is_active_user()
    OR NOT public.is_owner(auth.uid())
  ) THEN
    RAISE EXCEPTION 'Only an active gym owner can create group conversations'
      USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;

REVOKE ALL ON FUNCTION public.require_owner_group_creator() FROM PUBLIC, anon;

DROP TRIGGER IF EXISTS conversations_owner_group_creator_guard
  ON public.conversations;
CREATE TRIGGER conversations_owner_group_creator_guard
  BEFORE INSERT ON public.conversations
  FOR EACH ROW
  EXECUTE FUNCTION public.require_owner_group_creator();

-- Restrictive policy ANDs with the existing member/creator update policy.
-- Ordinary members may still update the permitted read/timestamp fields, but
-- a name change requires the active group creator to still have Owner role.
DROP POLICY IF EXISTS conversations_group_rename_owner_guard
  ON public.conversations;
CREATE POLICY conversations_group_rename_owner_guard
  ON public.conversations
  AS RESTRICTIVE
  FOR UPDATE
  TO authenticated
  USING (
    public.is_active_user()
    AND public.is_conversation_member(public.conversations.id, auth.uid())
  )
  WITH CHECK (
    public.is_active_user()
    AND public.is_conversation_member(public.conversations.id, auth.uid())
    AND (
      name IS NOT DISTINCT FROM (
        SELECT c.name FROM public.conversations AS c
        WHERE c.id = public.conversations.id
      )
      OR (
        type = 'group'
        AND public.is_owner(auth.uid())
        AND public.is_conversation_creator(public.conversations.id, auth.uid())
        AND length(trim(COALESCE(name, ''))) BETWEEN 1 AND 100
      )
    )
  );

-- Existing policy allows a creator to remove any member. This restrictive
-- guard narrows client DELETEs to the caller's own membership row only.
-- The creator can still leave; the conversation and messages are untouched.
DROP POLICY IF EXISTS conversation_members_delete_self_guard
  ON public.conversation_members;
CREATE POLICY conversation_members_delete_self_guard
  ON public.conversation_members
  AS RESTRICTIVE
  FOR DELETE
  TO authenticated
  USING (
    public.is_active_user()
    AND auth.uid() = public.conversation_members.user_id
  );

COMMIT;
