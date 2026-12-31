-- Partner portal v1 (2/8): "Claim this café" requests and their review.

BEGIN;

CREATE TABLE IF NOT EXISTS public.cafe_claims (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cafe_id bigint NOT NULL REFERENCES public."Cafe" (id) ON UPDATE CASCADE ON DELETE CASCADE,
  claimant_name text NOT NULL CHECK (btrim(claimant_name) <> '' AND length(claimant_name) <= 120),
  claimant_email text NOT NULL CHECK (claimant_email = lower(btrim(claimant_email)) AND claimant_email LIKE '%_@_%'),
  claimant_phone text NOT NULL CHECK (length(claimant_phone) BETWEEN 7 AND 25),
  claimant_role text NOT NULL CHECK (claimant_role IN ('owner', 'manager')),
  note text CHECK (length(note) <= 1000),
  source text NOT NULL DEFAULT 'web' CHECK (source IN ('app', 'web', 'whatsapp')),
  contact_match text NOT NULL CHECK (contact_match IN ('email', 'phone', 'none')),
  status text NOT NULL DEFAULT 'pending' 
    CHECK (status IN ('pending', 'verified', 'approved', 'rejected', 'withdrawn')),
  email_confirmed_at timestamptz,
  ip_hash text NOT NULL,
  reviewer_id uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  reason text,
  decided_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (status <> 'rejected' OR btrim(reason) <> '')
);
COMMENT ON COLUMN public.cafe_claims.status IS
  'pending, verified (claimant confirmed the email on file), approved, rejected, withdrawn (by the claimant). The first two are open.';

CREATE UNIQUE INDEX IF NOT EXISTS cafe_claims_one_open_per_cafe_idx
  ON public.cafe_claims (cafe_id) WHERE status IN ('pending', 'verified');
CREATE INDEX IF NOT EXISTS cafe_claims_queue_idx ON public.cafe_claims (status, created_at);
CREATE INDEX IF NOT EXISTS cafe_claims_ip_idx ON public.cafe_claims (ip_hash, created_at);

ALTER TABLE public.cafe_claims ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.cafe_claims FROM anon, authenticated;

CREATE OR REPLACE TRIGGER set_cafe_claims_updated_at BEFORE UPDATE ON public.cafe_claims
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
CREATE OR REPLACE TRIGGER audit_cafe_claims AFTER INSERT OR UPDATE ON public.cafe_claims
  FOR EACH ROW EXECUTE FUNCTION private.audit_partner_change();

-- Notes from calls to the café, so the next reviewer can see them. Kept out of
-- the audit log because they can hold phone numbers and must be deletable.
CREATE TABLE IF NOT EXISTS public.cafe_claim_notes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  claim_id uuid NOT NULL REFERENCES public.cafe_claims (id) ON DELETE CASCADE,
  author_id uuid DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE SET NULL,
  body text NOT NULL CHECK (btrim(body) <> '' AND length(body) <= 1000),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS cafe_claim_notes_claim_idx ON public.cafe_claim_notes (claim_id, created_at);
ALTER TABLE public.cafe_claim_notes ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.cafe_claim_notes FROM anon, authenticated;
-- Logs that a note was added or deleted, not what it said.
CREATE OR REPLACE TRIGGER audit_cafe_claim_notes AFTER INSERT OR DELETE ON public.cafe_claim_notes
  FOR EACH ROW EXECUTE FUNCTION private.audit_partner_change();

-- 0803 123 4567, +234 803 123 4567 and 234-803-123-4567 are the same number.
CREATE OR REPLACE FUNCTION private.phone_key(p_phone text)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT CASE WHEN length(d) >= 10 THEN right(d, 10) END
  FROM (SELECT regexp_replace(COALESCE(p_phone, ''), '\D', '', 'g') AS d) x;
$$;

-- Called by the website's server action after the captcha passes. Only
-- service_role may run it: with the public key, anyone could call it directly
-- and skip both the captcha and the per-IP limit.
CREATE OR REPLACE FUNCTION public.submit_cafe_claim(
  p_cafe_id bigint, p_name text, p_email text, p_phone text, p_role text,
  p_ip_hash text, p_note text DEFAULT NULL, p_source text DEFAULT 'web'
)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_cafe public."Cafe"%ROWTYPE;
  v_email text := lower(btrim(p_email));
  v_match text;
  v_id uuid;
BEGIN
  IF NULLIF(btrim(p_ip_hash), '') IS NULL THEN
    RAISE EXCEPTION 'p_ip_hash is required' USING ERRCODE = '22023';
  END IF;

  PERFORM pg_advisory_xact_lock(hashtextextended('cafe_claim:' || p_ip_hash, 0));
  IF (SELECT count(*) FROM public.cafe_claims
      WHERE ip_hash = p_ip_hash AND created_at > now() - interval '1 hour') >= 5 THEN
    RAISE EXCEPTION 'Too many claims; try again in an hour'
      USING ERRCODE = '22023', HINT = 'claim_rate_limited';
  END IF;

  SELECT * INTO v_cafe FROM public."Cafe" WHERE id = p_cafe_id AND is_active;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Café not found' USING ERRCODE = 'P0002', HINT = 'cafe_not_found';
  END IF;
  IF EXISTS (
    SELECT 1 FROM public.partners p JOIN public.partner_members m ON m.partner_id = p.id
    WHERE p.chain_id = v_cafe.chain_id AND m.role = 'owner'
  ) THEN
    RAISE EXCEPTION 'Someone already manages this café'
      USING ERRCODE = '22023', HINT = 'cafe_already_claimed';
  END IF;

  v_match := CASE
    WHEN v_email = lower(btrim(v_cafe.email)) THEN 'email'
    WHEN private.phone_key(p_phone) = private.phone_key(v_cafe.phone_number) THEN 'phone'
    ELSE 'none'
  END;

  BEGIN
    INSERT INTO public.cafe_claims
      (cafe_id, claimant_name, claimant_email, claimant_phone, claimant_role, note, source, contact_match, ip_hash)
    VALUES (p_cafe_id, btrim(p_name), v_email, btrim(p_phone), p_role,
            NULLIF(btrim(p_note), ''), p_source, v_match, p_ip_hash)
    RETURNING id INTO v_id;
  EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'A claim for this café is already under review'
      USING ERRCODE = '22023', HINT = 'claim_pending';
  END;
  RETURN jsonb_build_object('id', v_id, 'contact_match', v_match);
END;
$$;

-- Called by the server once the claimant opens the signed link we emailed.
CREATE OR REPLACE FUNCTION public.confirm_cafe_claim_email(p_claim_id uuid)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  UPDATE public.cafe_claims SET status = 'verified', email_confirmed_at = now()
  WHERE id = p_claim_id AND status = 'pending' AND contact_match = 'email';
  RETURN FOUND OR EXISTS (SELECT 1 FROM public.cafe_claims WHERE id = p_claim_id AND status = 'verified');
END;
$$;

-- Approve: creates the partner if needed and an owner invitation. The caller
-- generates the token, passes only its sha256 and emails the raw value. A chain
-- gets one owner this way; that owner, or staff, can invite others afterwards.
CREATE OR REPLACE FUNCTION public.approve_cafe_claim(
  p_claim_id uuid, p_token_hash text,
  p_confirmed_by_call boolean DEFAULT false, p_speaks_for_chain boolean DEFAULT false
)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_claim public.cafe_claims%ROWTYPE;
  v_chain uuid;
  v_partner uuid;
BEGIN
  IF NOT public.is_staff() THEN
    RAISE EXCEPTION 'Staff only' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_claim FROM public.cafe_claims WHERE id = p_claim_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Claim not found' USING ERRCODE = 'P0002';
  ELSIF v_claim.status NOT IN ('pending', 'verified') THEN
    RAISE EXCEPTION 'This claim was already decided' USING ERRCODE = '22023', HINT = 'already_decided';
  ELSIF EXISTS (SELECT 1 FROM auth.users WHERE id = auth.uid() AND lower(email) = v_claim.claimant_email) THEN
    RAISE EXCEPTION 'You cannot review your own claim' USING ERRCODE = '42501', HINT = 'self_review';
  ELSIF v_claim.status = 'pending' AND NOT COALESCE(p_confirmed_by_call, false) THEN
    RAISE EXCEPTION 'Call the café to confirm this claim first'
      USING ERRCODE = '22023', HINT = 'confirmation_required';
  END IF;

  v_chain := private.ensure_own_chain(v_claim.cafe_id);
  IF (SELECT count(*) FROM public."Cafe" WHERE chain_id = v_chain) > 1
     AND NOT COALESCE(p_speaks_for_chain, false) THEN
    RAISE EXCEPTION 'Confirm the claimant speaks for the whole chain'
      USING ERRCODE = '22023', HINT = 'chain_confirmation_required';
  END IF;

  INSERT INTO public.partners (chain_id, display_name)
  SELECT id, name FROM public."Chains" WHERE id = v_chain
  ON CONFLICT (chain_id) DO NOTHING;
  -- The lock makes a second approval, or an owner accepting right now, wait its
  -- turn, so the checks below can't both pass.
  SELECT id INTO STRICT v_partner FROM public.partners WHERE chain_id = v_chain FOR UPDATE;

  -- submit_cafe_claim checks this too, but a claim on another café of the chain
  -- may have been sent before the owner joined.
  IF EXISTS (SELECT 1 FROM public.partner_members WHERE partner_id = v_partner AND role = 'owner') THEN
    RAISE EXCEPTION 'Someone already manages this café'
      USING ERRCODE = '22023', HINT = 'cafe_already_claimed';
  ELSIF EXISTS (
    SELECT 1 FROM public.partner_invitations
    WHERE partner_id = v_partner AND role = 'owner' AND email <> v_claim.claimant_email
      AND accepted_at IS NULL AND expires_at > now()
  ) THEN
    RAISE EXCEPTION 'Another owner was already invited for this café'
      USING ERRCODE = '22023', HINT = 'cafe_already_claimed';
  ELSIF EXISTS (
    SELECT 1 FROM public.partner_members m JOIN auth.users u ON u.id = m.user_id
    WHERE m.partner_id = v_partner AND lower(u.email) = v_claim.claimant_email
  ) THEN
    RAISE EXCEPTION 'This person is already in the team; change their role instead'
      USING ERRCODE = '22023', HINT = 'already_member';
  END IF;

  DELETE FROM public.partner_invitations
  WHERE partner_id = v_partner AND email = v_claim.claimant_email AND accepted_at IS NULL;
  INSERT INTO public.partner_invitations (partner_id, email, role, token_hash)
  VALUES (v_partner, v_claim.claimant_email, 'owner', p_token_hash);

  UPDATE public.cafe_claims
  SET status = 'approved', reviewer_id = auth.uid(), decided_at = now() WHERE id = p_claim_id;
  RETURN v_partner;
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_cafe_claim(p_claim_id uuid, p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  IF NOT public.is_staff() THEN
    RAISE EXCEPTION 'Staff only' USING ERRCODE = '42501';
  ELSIF NULLIF(btrim(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'A reason is required' USING ERRCODE = '22023', HINT = 'reason_required';
  END IF;
  UPDATE public.cafe_claims
  SET status = 'rejected', reason = btrim(p_reason), reviewer_id = auth.uid(), decided_at = now()
  WHERE id = p_claim_id AND status IN ('pending', 'verified');
  IF NOT FOUND THEN
    RAISE EXCEPTION 'This claim was already decided' USING ERRCODE = '22023', HINT = 'already_decided';
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- The claimant's own claims, once signed in. Claims are sent without an account,
-- so they are matched on the person's confirmed email address.
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.confirmed_email()
RETURNS text LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT lower(email) FROM auth.users
  WHERE id = auth.uid() AND NOT is_anonymous AND email_confirmed_at IS NOT NULL;
$$;

CREATE OR REPLACE FUNCTION public.my_cafe_claims()
RETURNS TABLE (id uuid, cafe_id bigint, cafe_name text, status text, contact_match text,
               created_at timestamptz, email_confirmed_at timestamptz, decided_at timestamptz, reason text)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT cl.id, cl.cafe_id, c.name, cl.status, cl.contact_match,
         cl.created_at, cl.email_confirmed_at, cl.decided_at, cl.reason
  FROM public.cafe_claims cl JOIN public."Cafe" c ON c.id = cl.cafe_id
  WHERE cl.claimant_email = private.confirmed_email()
  ORDER BY cl.created_at DESC;
$$;

CREATE OR REPLACE FUNCTION public.withdraw_cafe_claim(p_claim_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  UPDATE public.cafe_claims SET status = 'withdrawn', decided_at = now()
  WHERE id = p_claim_id AND status IN ('pending', 'verified')
    AND claimant_email = private.confirmed_email();
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No open claim to withdraw' USING ERRCODE = 'P0002', HINT = 'not_open';
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.my_cafe_claims() FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.withdraw_cafe_claim(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.my_cafe_claims() TO authenticated;
GRANT EXECUTE ON FUNCTION public.withdraw_cafe_claim(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.submit_cafe_claim(bigint, text, text, text, text, text, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.confirm_cafe_claim_email(uuid) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.approve_cafe_claim(uuid, text, boolean, boolean) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_cafe_claim(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_cafe_claim(bigint, text, text, text, text, text, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.confirm_cafe_claim_email(uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.approve_cafe_claim(uuid, text, boolean, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_cafe_claim(uuid, text) TO authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated;

COMMIT;
