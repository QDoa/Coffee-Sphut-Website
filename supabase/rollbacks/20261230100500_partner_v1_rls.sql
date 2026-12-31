-- Undo ..._partner_v1_rls.sql: closes the partner tables to every client. Useful on
-- its own as an off switch: no data is deleted and the app and site are unaffected.
BEGIN;
DROP POLICY IF EXISTS "Members and staff can view partners" ON public.partners;
DROP POLICY IF EXISTS "Staff can insert partners" ON public.partners;
DROP POLICY IF EXISTS "Staff can update partners" ON public.partners;
DROP POLICY IF EXISTS "Team and staff can view members" ON public.partner_members;
DROP POLICY IF EXISTS "Staff can insert members" ON public.partner_members;
DROP POLICY IF EXISTS "Owners and staff can change roles" ON public.partner_members;
DROP POLICY IF EXISTS "Owners and staff can remove members" ON public.partner_members;
DROP POLICY IF EXISTS "Team and staff can view café access" ON public.partner_member_cafes;
DROP POLICY IF EXISTS "Owners and staff can give café access" ON public.partner_member_cafes;
DROP POLICY IF EXISTS "Owners and staff can remove café access" ON public.partner_member_cafes;
DROP POLICY IF EXISTS "Owners and staff can view invitations" ON public.partner_invitations;
DROP POLICY IF EXISTS "Owners and staff can invite" ON public.partner_invitations;
DROP POLICY IF EXISTS "Owners and staff can revoke open invitations" ON public.partner_invitations;
DROP POLICY IF EXISTS "Café team and staff can view setup" ON public.partner_cafe_setup;
DROP POLICY IF EXISTS "Café team can start setup" ON public.partner_cafe_setup;
DROP POLICY IF EXISTS "Café team can update setup" ON public.partner_cafe_setup;
DROP POLICY IF EXISTS "Staff can view claims" ON public.cafe_claims;
DROP POLICY IF EXISTS "Café team and staff can view edits" ON public.cafe_change_requests;
DROP POLICY IF EXISTS "Café team can start an edit" ON public.cafe_change_requests;
DROP POLICY IF EXISTS "Authors can change their draft" ON public.cafe_change_requests;
DROP POLICY IF EXISTS "Authors can discard their draft" ON public.cafe_change_requests;
DROP POLICY IF EXISTS "Everyone can view drink types" ON public.drink_types;
DROP POLICY IF EXISTS "Staff can insert drink types" ON public.drink_types;
DROP POLICY IF EXISTS "Staff can update drink types" ON public.drink_types;
DROP POLICY IF EXISTS "Everyone can view partner prices" ON public.cafe_drink_prices;
DROP POLICY IF EXISTS "Staff can view all prices" ON public.cafe_drink_prices;
DROP POLICY IF EXISTS "Staff can view claim notes" ON public.cafe_claim_notes;
DROP POLICY IF EXISTS "Staff can add claim notes" ON public.cafe_claim_notes;
DROP POLICY IF EXISTS "Authors and admins can delete claim notes" ON public.cafe_claim_notes;
DROP POLICY IF EXISTS "Staff can view partner history" ON public."AdminAuditLog";
REVOKE ALL ON public.partners, public.partner_members, public.partner_member_cafes, public.partner_invitations,
  public.partner_cafe_setup, public.cafe_claims, public.cafe_claim_notes, public.cafe_change_requests, public.drink_types,
  public.cafe_drink_prices FROM anon, authenticated;
COMMIT;
