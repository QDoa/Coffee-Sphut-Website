-- Partner portal v1 (6/8): who can read and write each table.
-- Column-level grants limit what a permitted write can touch; anything not
-- granted here (statuses, reviewers, base values, token hashes) is only
-- reachable through the functions in the earlier files.
-- anon gets nothing except published drink prices.

BEGIN;

-- partners: members and staff read, staff manage
GRANT SELECT ON public.partners TO authenticated;
-- features only changes through set_partner_feature(), which needs a reason
GRANT INSERT (chain_id, display_name, founding_partner),
      UPDATE (display_name, founding_partner) ON public.partners TO authenticated;
DROP POLICY IF EXISTS "Members and staff can view partners" ON public.partners;
CREATE POLICY "Members and staff can view partners" ON public.partners
  FOR SELECT TO authenticated USING (public.is_partner_member(id) OR public.is_staff());
DROP POLICY IF EXISTS "Staff can insert partners" ON public.partners;
CREATE POLICY "Staff can insert partners" ON public.partners
  FOR INSERT TO authenticated WITH CHECK (public.is_staff());
DROP POLICY IF EXISTS "Staff can update partners" ON public.partners;
CREATE POLICY "Staff can update partners" ON public.partners
  FOR UPDATE TO authenticated USING (public.is_staff()) WITH CHECK (public.is_staff());

-- partner_members: owners join people by invitation only, never by user id
GRANT SELECT, DELETE ON public.partner_members TO authenticated;
GRANT INSERT (partner_id, user_id, role), UPDATE (role) ON public.partner_members TO authenticated;
DROP POLICY IF EXISTS "Team and staff can view members" ON public.partner_members;
CREATE POLICY "Team and staff can view members" ON public.partner_members
  FOR SELECT TO authenticated USING (public.is_partner_member(partner_id) OR public.is_staff());
DROP POLICY IF EXISTS "Staff can insert members" ON public.partner_members;
CREATE POLICY "Staff can insert members" ON public.partner_members
  FOR INSERT TO authenticated WITH CHECK (public.is_staff());
DROP POLICY IF EXISTS "Owners and staff can change roles" ON public.partner_members;
CREATE POLICY "Owners and staff can change roles" ON public.partner_members
  FOR UPDATE TO authenticated USING (public.is_partner_owner(partner_id) OR public.is_staff())
  WITH CHECK (public.is_partner_owner(partner_id) OR public.is_staff());
DROP POLICY IF EXISTS "Owners and staff can remove members" ON public.partner_members;
CREATE POLICY "Owners and staff can remove members" ON public.partner_members
  FOR DELETE TO authenticated USING (public.is_partner_owner(partner_id) OR public.is_staff());

-- partner_member_cafes: the subquery is itself filtered by partner_members RLS
GRANT SELECT, DELETE ON public.partner_member_cafes TO authenticated;
GRANT INSERT (member_id, cafe_id) ON public.partner_member_cafes TO authenticated;
DROP POLICY IF EXISTS "Team and staff can view café access" ON public.partner_member_cafes;
CREATE POLICY "Team and staff can view café access" ON public.partner_member_cafes
  FOR SELECT TO authenticated
  USING (EXISTS (SELECT 1 FROM public.partner_members m WHERE m.id = member_id));
DROP POLICY IF EXISTS "Owners and staff can give café access" ON public.partner_member_cafes;
CREATE POLICY "Owners and staff can give café access" ON public.partner_member_cafes
  FOR INSERT TO authenticated
  WITH CHECK (EXISTS (SELECT 1 FROM public.partner_members m WHERE m.id = member_id
    AND (public.is_partner_owner(m.partner_id) OR public.is_staff())));
DROP POLICY IF EXISTS "Owners and staff can remove café access" ON public.partner_member_cafes;
CREATE POLICY "Owners and staff can remove café access" ON public.partner_member_cafes
  FOR DELETE TO authenticated
  USING (EXISTS (SELECT 1 FROM public.partner_members m WHERE m.id = member_id
    AND (public.is_partner_owner(m.partner_id) OR public.is_staff())));

-- partner_invitations: token_hash can be written but never read back
GRANT SELECT (id, partner_id, email, role, cafe_ids, expires_at, accepted_at, accepted_by,
              invited_by, created_at, updated_at), DELETE ON public.partner_invitations TO authenticated;
GRANT INSERT (partner_id, email, role, cafe_ids, token_hash) ON public.partner_invitations TO authenticated;
DROP POLICY IF EXISTS "Owners and staff can view invitations" ON public.partner_invitations;
CREATE POLICY "Owners and staff can view invitations" ON public.partner_invitations
  FOR SELECT TO authenticated USING (public.is_partner_owner(partner_id) OR public.is_staff());
DROP POLICY IF EXISTS "Owners and staff can invite" ON public.partner_invitations;
CREATE POLICY "Owners and staff can invite" ON public.partner_invitations
  FOR INSERT TO authenticated WITH CHECK (public.is_partner_owner(partner_id) OR public.is_staff());
DROP POLICY IF EXISTS "Owners and staff can revoke open invitations" ON public.partner_invitations;
CREATE POLICY "Owners and staff can revoke open invitations" ON public.partner_invitations
  FOR DELETE TO authenticated
  USING (accepted_at IS NULL AND (public.is_partner_owner(partner_id) OR public.is_staff()));

-- partner_cafe_setup
GRANT SELECT ON public.partner_cafe_setup TO authenticated;
GRANT INSERT (cafe_id, details_checked_at, counter_card_placed_at),
      UPDATE (cafe_id, details_checked_at, counter_card_placed_at) ON public.partner_cafe_setup TO authenticated;
DROP POLICY IF EXISTS "Café team and staff can view setup" ON public.partner_cafe_setup;
CREATE POLICY "Café team and staff can view setup" ON public.partner_cafe_setup
  FOR SELECT TO authenticated USING (public.can_access_cafe(cafe_id) OR public.is_staff());
DROP POLICY IF EXISTS "Café team can start setup" ON public.partner_cafe_setup;
CREATE POLICY "Café team can start setup" ON public.partner_cafe_setup
  FOR INSERT TO authenticated WITH CHECK (public.can_access_cafe(cafe_id));
DROP POLICY IF EXISTS "Café team can update setup" ON public.partner_cafe_setup;
CREATE POLICY "Café team can update setup" ON public.partner_cafe_setup
  FOR UPDATE TO authenticated USING (public.can_access_cafe(cafe_id)) WITH CHECK (public.can_access_cafe(cafe_id));

-- cafe_claims: staff read; writes only through functions
GRANT SELECT (id, cafe_id, claimant_name, claimant_email, claimant_phone, claimant_role, note, source,
              contact_match, status, email_confirmed_at, reviewer_id, reason, decided_at, created_at,
              updated_at) ON public.cafe_claims TO authenticated;
DROP POLICY IF EXISTS "Staff can view claims" ON public.cafe_claims;
CREATE POLICY "Staff can view claims" ON public.cafe_claims
  FOR SELECT TO authenticated USING (public.is_staff());

-- cafe_claim_notes: staff only. The author or an admin can delete a note.
GRANT SELECT, DELETE ON public.cafe_claim_notes TO authenticated;
GRANT INSERT (claim_id, body) ON public.cafe_claim_notes TO authenticated;
DROP POLICY IF EXISTS "Staff can view claim notes" ON public.cafe_claim_notes;
CREATE POLICY "Staff can view claim notes" ON public.cafe_claim_notes
  FOR SELECT TO authenticated USING (public.is_staff());
DROP POLICY IF EXISTS "Staff can add claim notes" ON public.cafe_claim_notes;
CREATE POLICY "Staff can add claim notes" ON public.cafe_claim_notes
  FOR INSERT TO authenticated WITH CHECK (public.is_staff() AND author_id = (SELECT auth.uid()));
DROP POLICY IF EXISTS "Authors and admins can delete claim notes" ON public.cafe_claim_notes;
CREATE POLICY "Authors and admins can delete claim notes" ON public.cafe_claim_notes
  FOR DELETE TO authenticated
  USING (public.is_admin() OR (public.is_staff() AND author_id = (SELECT auth.uid())));

-- cafe_change_requests: checking partner_id as well as the café keeps an old
-- partner's edits private if the café later moves to another partner
GRANT SELECT, DELETE ON public.cafe_change_requests TO authenticated;
GRANT INSERT (cafe_id, changes, note), UPDATE (changes, note) ON public.cafe_change_requests TO authenticated;
DROP POLICY IF EXISTS "Café team and staff can view edits" ON public.cafe_change_requests;
CREATE POLICY "Café team and staff can view edits" ON public.cafe_change_requests
  FOR SELECT TO authenticated
  USING ((public.is_partner_member(partner_id) AND public.can_access_cafe(cafe_id)) OR public.is_staff());
DROP POLICY IF EXISTS "Café team can start an edit" ON public.cafe_change_requests;
CREATE POLICY "Café team can start an edit" ON public.cafe_change_requests
  FOR INSERT TO authenticated
  WITH CHECK (public.can_access_cafe(cafe_id) AND submitted_by = (SELECT auth.uid()) AND status = 'draft');
DROP POLICY IF EXISTS "Authors can change their draft" ON public.cafe_change_requests;
CREATE POLICY "Authors can change their draft" ON public.cafe_change_requests
  FOR UPDATE TO authenticated
  USING (status = 'draft' AND submitted_by = (SELECT auth.uid()) AND public.can_access_cafe(cafe_id))
  WITH CHECK (status = 'draft' AND submitted_by = (SELECT auth.uid()) AND public.can_access_cafe(cafe_id));
DROP POLICY IF EXISTS "Authors can discard their draft" ON public.cafe_change_requests;
CREATE POLICY "Authors can discard their draft" ON public.cafe_change_requests
  FOR DELETE TO authenticated
  USING (status = 'draft' AND submitted_by = (SELECT auth.uid()) AND public.can_access_cafe(cafe_id));

-- Drinks. Individual user-reported prices stay private: the app promises that
-- only totals across many check-ins are published.
GRANT SELECT ON public.drink_types, public.cafe_drink_prices TO anon, authenticated;
GRANT INSERT, UPDATE ON public.drink_types TO authenticated;
DROP POLICY IF EXISTS "Everyone can view drink types" ON public.drink_types;
CREATE POLICY "Everyone can view drink types" ON public.drink_types FOR SELECT USING (true);
DROP POLICY IF EXISTS "Staff can insert drink types" ON public.drink_types;
CREATE POLICY "Staff can insert drink types" ON public.drink_types
  FOR INSERT TO authenticated WITH CHECK (public.is_staff());
DROP POLICY IF EXISTS "Staff can update drink types" ON public.drink_types;
CREATE POLICY "Staff can update drink types" ON public.drink_types
  FOR UPDATE TO authenticated USING (public.is_staff()) WITH CHECK (public.is_staff());
DROP POLICY IF EXISTS "Everyone can view partner prices" ON public.cafe_drink_prices;
CREATE POLICY "Everyone can view partner prices" ON public.cafe_drink_prices
  FOR SELECT USING (source = 'partner');
DROP POLICY IF EXISTS "Staff can view all prices" ON public.cafe_drink_prices;
CREATE POLICY "Staff can view all prices" ON public.cafe_drink_prices
  FOR SELECT TO authenticated USING (public.is_staff());

-- Change log: editors can read partners' history. Everything else in the audit
-- log stays admin-only under the existing policy.
DROP POLICY IF EXISTS "Staff can view partner history" ON public."AdminAuditLog";
CREATE POLICY "Staff can view partner history" ON public."AdminAuditLog"
  FOR SELECT TO authenticated USING (partner_id IS NOT NULL AND public.is_staff());

COMMIT;
