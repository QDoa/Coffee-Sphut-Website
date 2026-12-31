-- Undo ..._partner_v1_core.sql. Run last. DELETES all partners, teams and
-- invitations: back up first.
-- Kept on purpose: "Chains".is_placeholder and "AdminAuditLog".partner_id. Both
-- are harmless to the old code, and dropping them would lose data.
BEGIN;
DROP FUNCTION IF EXISTS public.set_partner_emails(uuid, boolean, boolean),
  public.set_partner_feature(uuid, text, boolean, text), public.accept_partner_invitation(text);
DROP TABLE IF EXISTS public.partner_cafe_setup, public.partner_invitations,
  public.partner_member_cafes, public.partner_members, public.partners;
DROP FUNCTION IF EXISTS public.can_access_cafe(bigint), public.is_partner_owner(uuid), public.is_partner_member(uuid);
DROP FUNCTION IF EXISTS private.ensure_own_chain(bigint), private.audit_partner_change(),
  private.check_partner_invitation(), private.check_member_cafe(), private.keep_last_owner(),
  private.check_partner_chain(), private.stamp_cafe_setup();
DROP SCHEMA IF EXISTS private;
COMMIT;
