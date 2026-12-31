-- Partner portal v1 (1/8): partners, team, invitations and the helper functions
-- every later policy depends on. See docs/partner-portal/erd.md.
--
-- Supabase's default privileges grant every new public table and function to
-- anon and authenticated, so each object below is locked first and opened
-- deliberately. RLS policies are added in ..._partner_v1_rls.sql; until then the
-- tables deny all client access.

BEGIN;

-- Internal helpers live outside the API-exposed schema.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated;

-- ---------------------------------------------------------------------------
-- Placeholder chains
-- ---------------------------------------------------------------------------
-- "Cafe".chain_id is NOT NULL, so cafés without a real chain are parked in one
-- called TEMP (117 of 128 cafés in Dec 2026). A partner owns every café in its
-- chain, so a partner must never be attached to a parking chain.
ALTER TABLE public."Chains"
  ADD COLUMN IF NOT EXISTS is_placeholder boolean NOT NULL DEFAULT false;

COMMENT ON COLUMN public."Chains".is_placeholder IS
  'Parking chain for cafés with no chain of their own. Can never have a partner.';

UPDATE public."Chains" SET is_placeholder = true WHERE name = 'TEMP' AND NOT is_placeholder;

-- ---------------------------------------------------------------------------
-- Tables
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.partners (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  chain_id uuid NOT NULL UNIQUE REFERENCES public."Chains" (id) ON UPDATE CASCADE,
  display_name text NOT NULL CHECK (btrim(display_name) <> ''),
  -- The known features, also listed in set_partner_feature().
  features jsonb NOT NULL DEFAULT '{}'
    CHECK (jsonb_typeof(features) = 'object' AND features - ARRAY['inventory', 'recipes'] = '{}'),
  founding_partner boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
COMMENT ON TABLE public.partners IS
  'One partner per real chain. Kept apart from "Chains" because that table is publicly readable.';

CREATE TABLE IF NOT EXISTS public.partner_members (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.partners (id) ON DELETE CASCADE,
  user_id uuid NOT NULL REFERENCES auth.users (id) ON DELETE CASCADE,
  role text NOT NULL CHECK (role IN ('owner', 'manager')),
  email_review_decisions boolean NOT NULL DEFAULT true,
  email_team_updates boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (partner_id, user_id)
);
CREATE INDEX IF NOT EXISTS partner_members_user_id_idx ON public.partner_members (user_id);

CREATE TABLE IF NOT EXISTS public.partner_member_cafes (
  member_id uuid NOT NULL REFERENCES public.partner_members (id) ON DELETE CASCADE,
  cafe_id bigint NOT NULL REFERENCES public."Cafe" (id) ON UPDATE CASCADE ON DELETE CASCADE,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (member_id, cafe_id)
);
CREATE INDEX IF NOT EXISTS partner_member_cafes_cafe_id_idx ON public.partner_member_cafes (cafe_id);
COMMENT ON TABLE public.partner_member_cafes IS 'Cafés a manager can open. Owners get every café without rows here.';

CREATE TABLE IF NOT EXISTS public.partner_invitations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  partner_id uuid NOT NULL REFERENCES public.partners (id) ON DELETE CASCADE,
  email text NOT NULL CHECK (email = lower(btrim(email)) AND email LIKE '%_@_%'),
  role text NOT NULL CHECK (role IN ('owner', 'manager')),
  cafe_ids bigint[] NOT NULL DEFAULT '{}',
  token_hash text NOT NULL UNIQUE CHECK (token_hash ~ '^[0-9a-f]{64}$'),
  expires_at timestamptz NOT NULL DEFAULT now() + interval '7 days',
  accepted_at timestamptz,
  accepted_by uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  invited_by uuid DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX IF NOT EXISTS partner_invitations_open_email_idx
  ON public.partner_invitations (partner_id, email) WHERE accepted_at IS NULL;
COMMENT ON COLUMN public.partner_invitations.token_hash IS
  'sha256 hex of the emailed token. The raw token is never stored or logged.';

CREATE TABLE IF NOT EXISTS public.partner_cafe_setup (
  cafe_id bigint PRIMARY KEY REFERENCES public."Cafe" (id) ON UPDATE CASCADE ON DELETE CASCADE,
  details_checked_at timestamptz,
  details_checked_by uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  counter_card_placed_at timestamptz,
  counter_card_placed_by uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);
COMMENT ON TABLE public.partner_cafe_setup IS
  'The two onboarding steps an owner ticks off by hand. The other two (stamp code, first redemption) come from data.';

-- Partner history shares the existing staff audit log.
ALTER TABLE public."AdminAuditLog" ADD COLUMN IF NOT EXISTS partner_id uuid;
CREATE INDEX IF NOT EXISTS admin_audit_log_partner_idx
  ON public."AdminAuditLog" (partner_id, created_at DESC) WHERE partner_id IS NOT NULL;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['partners', 'partner_members', 'partner_member_cafes',
                           'partner_invitations', 'partner_cafe_setup'] LOOP
    EXECUTE format('ALTER TABLE public.%I ENABLE ROW LEVEL SECURITY', t);
    EXECUTE format('REVOKE ALL ON TABLE public.%I FROM anon, authenticated', t);
  END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- Access helpers (used by RLS). Staff checks reuse the existing is_staff().
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.is_partner_member(p_partner_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.partner_members
    WHERE partner_id = p_partner_id AND user_id = auth.uid()
  );
$$;

CREATE OR REPLACE FUNCTION public.is_partner_owner(p_partner_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.partner_members
    WHERE partner_id = p_partner_id AND user_id = auth.uid() AND role = 'owner'
  );
$$;

-- Always goes through the café's current chain, so moving a café to another
-- chain ends the old partner's access even if manager rows are left behind.
CREATE OR REPLACE FUNCTION public.can_access_cafe(p_cafe_id bigint)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT EXISTS (
    SELECT 1
    FROM public."Cafe" c
    JOIN public.partners p ON p.chain_id = c.chain_id
    JOIN public.partner_members m ON m.partner_id = p.id AND m.user_id = auth.uid()
    WHERE c.id = p_cafe_id
      AND (m.role = 'owner' OR EXISTS (
        SELECT 1 FROM public.partner_member_cafes mc
        WHERE mc.member_id = m.id AND mc.cafe_id = c.id
      ))
  );
$$;

REVOKE ALL ON FUNCTION public.is_partner_member(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.is_partner_owner(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_access_cafe(bigint) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.is_partner_member(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.is_partner_owner(uuid) TO authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.can_access_cafe(bigint) TO authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Integrity rules
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.check_partner_chain()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF (SELECT is_placeholder FROM public."Chains" WHERE id = NEW.chain_id) THEN
    RAISE EXCEPTION 'A placeholder chain cannot have a partner'
      USING ERRCODE = '22023', HINT = 'placeholder_chain';
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER check_partner_chain
  BEFORE INSERT OR UPDATE OF chain_id ON public.partners
  FOR EACH ROW EXECUTE FUNCTION private.check_partner_chain();

-- A partner always keeps one owner. Deleting the person's account (or the
-- partner itself) is still allowed: the parent row is already gone by then.
CREATE OR REPLACE FUNCTION private.keep_last_owner()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF OLD.role = 'owner' AND (TG_OP = 'DELETE' OR NEW.role <> 'owner') THEN
    -- Serialises two owners removing each other at the same time.
    PERFORM 1 FROM public.partners WHERE id = OLD.partner_id FOR UPDATE;
    IF FOUND
       AND EXISTS (SELECT 1 FROM auth.users WHERE id = OLD.user_id)
       AND NOT EXISTS (
         SELECT 1 FROM public.partner_members
         WHERE partner_id = OLD.partner_id AND role = 'owner' AND id <> OLD.id
       ) THEN
      RAISE EXCEPTION 'The last owner cannot be removed or changed to manager'
        USING ERRCODE = '23514', HINT = 'last_owner';
    END IF;
  END IF;
  RETURN CASE WHEN TG_OP = 'DELETE' THEN OLD ELSE NEW END;
END;
$$;
CREATE OR REPLACE TRIGGER keep_last_owner
  BEFORE DELETE OR UPDATE OF role ON public.partner_members
  FOR EACH ROW EXECUTE FUNCTION private.keep_last_owner();

CREATE OR REPLACE FUNCTION private.check_member_cafe()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT EXISTS (
    SELECT 1
    FROM public.partner_members m
    JOIN public.partners p ON p.id = m.partner_id
    JOIN public."Cafe" c ON c.chain_id = p.chain_id
    WHERE m.id = NEW.member_id AND c.id = NEW.cafe_id
  ) THEN
    RAISE EXCEPTION 'That café does not belong to this partner'
      USING ERRCODE = '22023', HINT = 'cafe_not_in_partner';
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER check_member_cafe
  BEFORE INSERT OR UPDATE ON public.partner_member_cafes
  FOR EACH ROW EXECUTE FUNCTION private.check_member_cafe();

CREATE OR REPLACE FUNCTION private.check_partner_invitation()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NEW.role = 'owner' AND cardinality(NEW.cafe_ids) > 0 THEN
    RAISE EXCEPTION 'Owners get every café; leave the café list empty' USING ERRCODE = '22023';
  END IF;
  IF NEW.role = 'manager' AND cardinality(NEW.cafe_ids) = 0 THEN
    RAISE EXCEPTION 'Pick at least one café for a manager' USING ERRCODE = '22023', HINT = 'cafes_required';
  END IF;
  IF EXISTS (
    SELECT 1 FROM unnest(NEW.cafe_ids) AS wanted (id)
    WHERE NOT EXISTS (
      SELECT 1 FROM public."Cafe" c JOIN public.partners p ON p.chain_id = c.chain_id
      WHERE c.id = wanted.id AND p.id = NEW.partner_id
    )
  ) THEN
    RAISE EXCEPTION 'That café does not belong to this partner'
      USING ERRCODE = '22023', HINT = 'cafe_not_in_partner';
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER check_partner_invitation
  BEFORE INSERT ON public.partner_invitations
  FOR EACH ROW EXECUTE FUNCTION private.check_partner_invitation();

-- Records who ticked a setup step, so a client can never name someone else.
CREATE OR REPLACE FUNCTION private.stamp_cafe_setup()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF TG_OP = 'INSERT' OR NEW.details_checked_at IS DISTINCT FROM OLD.details_checked_at THEN
    NEW.details_checked_by := CASE WHEN NEW.details_checked_at IS NOT NULL THEN auth.uid() END;
  END IF;
  IF TG_OP = 'INSERT' OR NEW.counter_card_placed_at IS DISTINCT FROM OLD.counter_card_placed_at THEN
    NEW.counter_card_placed_by := CASE WHEN NEW.counter_card_placed_at IS NOT NULL THEN auth.uid() END;
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER stamp_cafe_setup
  BEFORE INSERT OR UPDATE ON public.partner_cafe_setup
  FOR EACH ROW EXECUTE FUNCTION private.stamp_cafe_setup();

CREATE OR REPLACE TRIGGER set_partners_updated_at BEFORE UPDATE ON public.partners
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE OR REPLACE TRIGGER set_partner_members_updated_at BEFORE UPDATE ON public.partner_members
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE OR REPLACE TRIGGER set_partner_invitations_updated_at BEFORE UPDATE ON public.partner_invitations
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE OR REPLACE TRIGGER set_partner_cafe_setup_updated_at BEFORE UPDATE ON public.partner_cafe_setup
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

-- ---------------------------------------------------------------------------
-- Audit: the existing audit_log_change() only records staff. Partner tables need
-- owners' and managers' actions too. Token/IP hashes, claimants' contact details
-- and call notes are never copied into the log.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.audit_partner_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_hidden constant text[] := ARRAY['token_hash', 'ip_hash', 'claimant_name', 'claimant_email', 'claimant_phone', 'note', 'body'];
  v_old jsonb := CASE WHEN TG_OP <> 'INSERT' THEN to_jsonb(OLD) - v_hidden END;
  v_new jsonb := CASE WHEN TG_OP <> 'DELETE' THEN to_jsonb(NEW) - v_hidden END;
  v_row jsonb := COALESCE(v_new, v_old);
  v_partner uuid;
  v_action text := TG_TABLE_NAME || '.' || lower(TG_OP);
  v_changed text[];
BEGIN
  IF TG_OP = 'UPDATE' THEN
    SELECT array_agg(k ORDER BY k) INTO v_changed
    FROM jsonb_object_keys(v_new) AS k
    WHERE k <> 'updated_at' AND v_old -> k IS DISTINCT FROM v_new -> k;
    IF v_changed IS NULL THEN RETURN NULL; END IF;
    IF 'status' = ANY (v_changed) THEN
      v_action := TG_TABLE_NAME || '.' || (v_new ->> 'status');
    END IF;
  END IF;

  v_partner := CASE TG_TABLE_NAME
    WHEN 'partners' THEN (v_row ->> 'id')::uuid
    WHEN 'partner_member_cafes' THEN
      (SELECT partner_id FROM public.partner_members WHERE id = (v_row ->> 'member_id')::uuid)
    WHEN 'cafe_claims' THEN
      (SELECT p.id FROM public.partners p JOIN public."Cafe" c ON c.chain_id = p.chain_id
       WHERE c.id = (v_row ->> 'cafe_id')::bigint)
    WHEN 'cafe_claim_notes' THEN
      (SELECT p.id FROM public.cafe_claims cl JOIN public."Cafe" c ON c.id = cl.cafe_id
       JOIN public.partners p ON p.chain_id = c.chain_id
       WHERE cl.id = (v_row ->> 'claim_id')::uuid)
    ELSE (v_row ->> 'partner_id')::uuid
  END;

  INSERT INTO public."AdminAuditLog"
    (actor_id, actor_email, actor_role, action, table_name, record_id,
     old_data, new_data, changed_fields, reason, partner_id)
  VALUES (
    (SELECT id FROM auth.users WHERE id = auth.uid()),
    (SELECT email FROM auth.users WHERE id = auth.uid()),
    COALESCE(
      public.staff_role(),
      (SELECT 'partner_' || role FROM public.partner_members
       WHERE partner_id = v_partner AND user_id = auth.uid()),
      CASE WHEN auth.uid() IS NULL THEN 'system' ELSE 'user' END),
    v_action, TG_TABLE_NAME,
    COALESCE(v_row ->> 'id', (v_row ->> 'member_id') || ':' || (v_row ->> 'cafe_id'), v_row ->> 'cafe_id'),
    v_old, v_new, v_changed,
    COALESCE(NULLIF(btrim(v_new ->> 'reason'), ''), NULLIF(btrim(current_setting('app.audit_reason', true)), '')),
    v_partner);
  RETURN NULL;
END;
$$;

CREATE OR REPLACE TRIGGER audit_partners AFTER INSERT OR UPDATE OR DELETE ON public.partners
  FOR EACH ROW EXECUTE FUNCTION private.audit_partner_change();
-- Role changes only: people's own email settings are not partner history.
CREATE OR REPLACE TRIGGER audit_partner_members AFTER INSERT OR UPDATE OF role OR DELETE ON public.partner_members
  FOR EACH ROW EXECUTE FUNCTION private.audit_partner_change();
CREATE OR REPLACE TRIGGER audit_partner_member_cafes AFTER INSERT OR DELETE ON public.partner_member_cafes
  FOR EACH ROW EXECUTE FUNCTION private.audit_partner_change();
CREATE OR REPLACE TRIGGER audit_partner_invitations AFTER INSERT OR UPDATE OR DELETE ON public.partner_invitations
  FOR EACH ROW EXECUTE FUNCTION private.audit_partner_change();

-- ---------------------------------------------------------------------------
-- Give a parked café its own chain. Shared by claim approval and the backfill.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.ensure_own_chain(p_cafe_id bigint)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cafe public."Cafe"%ROWTYPE;
  v_chain public."Chains"%ROWTYPE;
  v_new_chain uuid;
BEGIN
  SELECT * INTO v_cafe FROM public."Cafe" WHERE id = p_cafe_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Café % not found', p_cafe_id USING ERRCODE = 'P0002';
  END IF;
  SELECT * INTO STRICT v_chain FROM public."Chains" WHERE id = v_cafe.chain_id;
  IF NOT v_chain.is_placeholder THEN
    RETURN v_chain.id;
  END IF;

  -- Stamp cards and rewards are kept per chain, so moving a café that already
  -- has some would strand customers' balances.
  IF EXISTS (SELECT 1 FROM public."RewardTransaction" WHERE store_id = p_cafe_id)
     OR EXISTS (SELECT 1 FROM public."Rewards" WHERE earned_store = p_cafe_id) THEN
    RAISE EXCEPTION 'Café % has stamps in a placeholder chain; move it by hand', p_cafe_id
      USING ERRCODE = '22023', HINT = 'placeholder_has_loyalty';
  END IF;

  INSERT INTO public."Chains" (name, loyalty_threshold)
  VALUES (v_cafe.name, CASE WHEN v_chain.loyalty_threshold > 0 THEN v_chain.loyalty_threshold ELSE 10 END)
  RETURNING id INTO v_new_chain;
  UPDATE public."Cafe" SET chain_id = v_new_chain WHERE id = p_cafe_id;
  RETURN v_new_chain;
END;
$$;

-- ---------------------------------------------------------------------------
-- Accept an invitation (signed in, with the invited email address)
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.accept_partner_invitation(p_token text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_invite public.partner_invitations%ROWTYPE;
  v_member uuid;
BEGIN
  IF auth.uid() IS NULL THEN
    RAISE EXCEPTION 'Sign in to accept this invitation' USING ERRCODE = '42501', HINT = 'sign_in_required';
  END IF;

  SELECT * INTO v_invite FROM public.partner_invitations
  WHERE token_hash = encode(sha256(convert_to(COALESCE(p_token, ''), 'UTF8')), 'hex')
  FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This invitation is not valid' USING ERRCODE = '22023', HINT = 'invitation_invalid';
  ELSIF v_invite.accepted_at IS NOT NULL THEN
    RAISE EXCEPTION 'This invitation was already used' USING ERRCODE = '22023', HINT = 'invitation_used';
  ELSIF v_invite.expires_at <= now() THEN
    RAISE EXCEPTION 'This invitation has expired' USING ERRCODE = '22023', HINT = 'invitation_expired';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM auth.users
    WHERE id = auth.uid() AND NOT is_anonymous AND email_confirmed_at IS NOT NULL
      AND lower(email) = v_invite.email
  ) THEN
    RAISE EXCEPTION 'This invitation is for another email address'
      USING ERRCODE = '42501', HINT = 'invitation_wrong_email';
  END IF;

  INSERT INTO public.partner_members (partner_id, user_id, role)
  VALUES (v_invite.partner_id, auth.uid(), v_invite.role)
  ON CONFLICT (partner_id, user_id) DO NOTHING
  RETURNING id INTO v_member;
  IF v_member IS NULL THEN
    RAISE EXCEPTION 'You are already in this team' USING ERRCODE = '22023', HINT = 'already_member';
  END IF;

  IF v_invite.role = 'manager' THEN
    -- Skip cafés that left the partner after the invitation was sent.
    INSERT INTO public.partner_member_cafes (member_id, cafe_id)
    SELECT DISTINCT v_member, c.id
    FROM public."Cafe" c JOIN public.partners p ON p.chain_id = c.chain_id
    WHERE p.id = v_invite.partner_id AND c.id = ANY (v_invite.cafe_ids);
  END IF;

  UPDATE public.partner_invitations
  SET accepted_at = now(), accepted_by = auth.uid() WHERE id = v_invite.id;
  RETURN v_invite.partner_id;
END;
$$;
REVOKE ALL ON FUNCTION public.accept_partner_invitation(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.accept_partner_invitation(text) TO authenticated;

-- ---------------------------------------------------------------------------
-- Feature switches (staff). The only way for a client to change
-- partners.features, so the change log always has a reason.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_partner_feature(
  p_partner_id uuid, p_feature text, p_on boolean, p_reason text
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.is_staff() THEN
    RAISE EXCEPTION 'Staff only' USING ERRCODE = '42501';
  ELSIF p_feature IS NULL OR p_feature NOT IN ('inventory', 'recipes') OR p_on IS NULL THEN
    RAISE EXCEPTION 'Unknown feature' USING ERRCODE = '22023', HINT = 'unknown_feature';
  ELSIF NULLIF(btrim(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'A reason is required' USING ERRCODE = '22023', HINT = 'reason_required';
  END IF;
  PERFORM 1 FROM public.partners WHERE id = p_partner_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Partner not found' USING ERRCODE = 'P0002';
  END IF;

  PERFORM set_config('app.audit_reason', btrim(p_reason), true);
  -- Nothing is written or logged when the switch is already where it should be.
  UPDATE public.partners SET features = features || jsonb_build_object(p_feature, p_on)
  WHERE id = p_partner_id AND COALESCE((features ->> p_feature)::boolean, false) <> p_on;
  PERFORM set_config('app.audit_reason', '', true);
END;
$$;
REVOKE ALL ON FUNCTION public.set_partner_feature(uuid, text, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_partner_feature(uuid, text, boolean, text) TO authenticated;

-- ---------------------------------------------------------------------------
-- "Emails from us" on the Settings screen: your own choices, per partner. Leave
-- an argument out to keep it as it is.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.set_partner_emails(
  p_partner_id uuid, p_review_decisions boolean DEFAULT NULL, p_team_updates boolean DEFAULT NULL
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  UPDATE public.partner_members
  SET email_review_decisions = COALESCE(p_review_decisions, email_review_decisions),
      email_team_updates = COALESCE(p_team_updates, email_team_updates)
  WHERE partner_id = p_partner_id AND user_id = auth.uid();
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Not available' USING ERRCODE = '42501';
  END IF;
END;
$$;
REVOKE ALL ON FUNCTION public.set_partner_emails(uuid, boolean, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_partner_emails(uuid, boolean, boolean) TO authenticated;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated;

COMMIT;
