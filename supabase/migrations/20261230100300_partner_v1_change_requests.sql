-- Partner portal v1 (4/8): café edits that need approval.
--
-- Partners write drafts directly (RLS); every status change goes through a
-- function. `changes` holds field -> new value and `base_values` holds
-- field -> live value when editing of that field began, which is how a later
-- change to the live listing is detected.

BEGIN;

CREATE TABLE IF NOT EXISTS public.cafe_change_requests (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  cafe_id bigint NOT NULL REFERENCES public."Cafe" (id) ON UPDATE CASCADE ON DELETE CASCADE,
  partner_id uuid NOT NULL REFERENCES public.partners (id) ON DELETE CASCADE,
  submitted_by uuid DEFAULT auth.uid() REFERENCES auth.users (id) ON DELETE SET NULL,
  status text NOT NULL DEFAULT 'draft'
    CHECK (status IN ('draft', 'pending', 'approved', 'rejected', 'withdrawn')),
  changes jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(changes) = 'object'),
  base_values jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(base_values) = 'object'),
  resolutions jsonb NOT NULL DEFAULT '{}' CHECK (jsonb_typeof(resolutions) = 'object'),
  note text CHECK (length(note) <= 1000),
  reviewer_id uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  reason text,
  withdrawn_by uuid REFERENCES auth.users (id) ON DELETE SET NULL,
  submitted_at timestamptz,
  decided_at timestamptz,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (status <> 'rejected' OR btrim(reason) <> '')
);
COMMENT ON COLUMN public.cafe_change_requests.resolutions IS
  'How the reviewer settled fields whose live value changed: field -> {"use": "live" | "proposed", "seen": <live value>}.';

CREATE UNIQUE INDEX IF NOT EXISTS cafe_change_requests_one_pending_idx
  ON public.cafe_change_requests (cafe_id) WHERE status = 'pending';
CREATE UNIQUE INDEX IF NOT EXISTS cafe_change_requests_one_draft_idx
  ON public.cafe_change_requests (cafe_id, submitted_by) WHERE status = 'draft';
CREATE INDEX IF NOT EXISTS cafe_change_requests_queue_idx
  ON public.cafe_change_requests (status, submitted_at);
CREATE INDEX IF NOT EXISTS cafe_change_requests_partner_idx
  ON public.cafe_change_requests (partner_id, created_at DESC);

ALTER TABLE public.cafe_change_requests ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.cafe_change_requests FROM anon, authenticated;

-- ---------------------------------------------------------------------------
-- The fields partners can edit, in one place
-- ---------------------------------------------------------------------------
-- photos is the cover ("Cafe".image_url) followed by the gallery ("CafeImages").
CREATE OR REPLACE FUNCTION private.cafe_live_values(p_cafe_id bigint)
RETURNS jsonb LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT jsonb_build_object(
    'time_open', c.time_open::jsonb,
    'amenities', to_jsonb(c.amenities),
    'description', c.description,
    'phone_number', c.phone_number,
    'email', c.email,
    'link', c.link,
    'instagram', c.social_media ->> 'Instagram',
    'photos', COALESCE((
      SELECT jsonb_agg(photo.url ORDER BY photo.n)
      FROM (
        SELECT c.image_url AS url, 0::bigint AS n WHERE NULLIF(c.image_url, '') IS NOT NULL
        UNION ALL
        SELECT g.url, g.n
        FROM public."CafeImages" i, unnest(i.images_url) WITH ORDINALITY AS g (url, n)
        WHERE i.cafe_id = c.id AND g.url IS DISTINCT FROM c.image_url
      ) photo), '[]'),
    'drink_prices', COALESCE((
      SELECT jsonb_object_agg(d.drink_type_id, d.price_ngn)
      FROM public.cafe_drink_prices d
      WHERE d.cafe_id = c.id AND d.source = 'partner' AND d.superseded_at IS NULL), '{}')
  )
  FROM public."Cafe" c WHERE c.id = p_cafe_id;
$$;

CREATE OR REPLACE FUNCTION private.check_cafe_changes(p_cafe_id bigint, p_changes jsonb, p_live jsonb)
RETURNS void LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_field text;
  v jsonb;
  v_text text;
  v_ok boolean;
BEGIN
  FOR v_field, v IN SELECT * FROM jsonb_each(p_changes) LOOP
    v_text := v #>> '{}';
    v_ok := CASE
      WHEN v_field IN ('description', 'phone_number', 'email', 'link', 'instagram') THEN
        v = 'null' OR (jsonb_typeof(v) = 'string' AND CASE v_field
          WHEN 'description' THEN length(v_text) <= 500
          WHEN 'phone_number' THEN v_text ~ '^\+?[0-9 ()-]{7,20}$'
          WHEN 'email' THEN v_text ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'
          WHEN 'link' THEN v_text ~ '^https?://[^\s]+$'
          -- The app opens this value directly, so it is stored as a full URL.
          ELSE v_text ~ '^https://(www\.)?instagram\.com/[A-Za-z0-9._]+/?$'
        END)
      WHEN v_field = 'amenities' THEN
        jsonb_typeof(v) = 'array'
        -- Same list as AmenityConstants in the mobile app.
        AND v <@ '["wifi", "sitting_area", "work_station", "delivery_service", "disability_access"]'
      WHEN v_field = 'time_open' THEN
        -- A missing day is closed. A close earlier than the open is the next day.
        jsonb_typeof(v) = 'object' AND NOT EXISTS (
          SELECT 1 FROM jsonb_each(CASE WHEN jsonb_typeof(v) = 'object' THEN v ELSE '{}' END) AS day (name, hours)
          WHERE day.name NOT IN ('Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday')
             OR COALESCE(day.hours ->> 'open', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
             OR COALESCE(day.hours ->> 'close', '') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
             OR day.hours ->> 'open' = day.hours ->> 'close')
      WHEN v_field = 'drink_prices' THEN
        jsonb_typeof(v) = 'object'
        AND (SELECT count(*) BETWEEN 3 AND 5 FROM jsonb_object_keys(CASE WHEN jsonb_typeof(v) = 'object' THEN v ELSE '{}' END))
        AND NOT EXISTS (
          SELECT 1 FROM jsonb_each(CASE WHEN jsonb_typeof(v) = 'object' THEN v ELSE '{}' END) AS price (drink, ngn)
          WHERE NOT EXISTS (SELECT 1 FROM public.drink_types t WHERE t.id = price.drink AND t.is_active)
             OR price.ngn::text !~ '^[1-9][0-9]{0,5}$')
      WHEN v_field = 'photos' THEN
        -- Each photo is already live or was uploaded to this café's staging folder.
        jsonb_typeof(v) = 'array' AND jsonb_array_length(CASE WHEN jsonb_typeof(v) = 'array' THEN v ELSE '[]' END) <= 8
        AND NOT EXISTS (
          SELECT 1 FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v) = 'array' THEN v ELSE '[]' END) AS photo (value)
          WHERE jsonb_typeof(photo.value) <> 'string'
             OR NOT (p_live -> 'photos' @> photo.value OR (
               photo.value #>> '{}' LIKE p_cafe_id || '/%' AND EXISTS (
                 SELECT 1 FROM storage.objects o
                 WHERE o.bucket_id = 'partner-staging' AND o.name = photo.value #>> '{}'))))
        AND (SELECT count(*) = count(DISTINCT value)
             FROM jsonb_array_elements(CASE WHEN jsonb_typeof(v) = 'array' THEN v ELSE '[]' END))
      ELSE false
    END;
    IF v_ok IS NOT TRUE THEN
      RAISE EXCEPTION 'Invalid value for %', v_field
        USING ERRCODE = '22023', HINT = 'invalid_field', DETAIL = jsonb_build_array(v_field)::text;
    END IF;
  END LOOP;
END;
$$;

-- Fills in partner_id and base_values so a client can never supply them.
CREATE OR REPLACE FUNCTION private.prepare_cafe_change()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_live jsonb;
  v_unknown text;
BEGIN
  IF TG_OP = 'INSERT' THEN
    SELECT p.id INTO NEW.partner_id
    FROM public.partners p JOIN public."Cafe" c ON c.chain_id = p.chain_id WHERE c.id = NEW.cafe_id;
    IF NEW.partner_id IS NULL THEN
      RAISE EXCEPTION 'This café has no partner' USING ERRCODE = '42501';
    END IF;
  END IF;

  v_live := private.cafe_live_values(NEW.cafe_id);
  SELECT k INTO v_unknown FROM jsonb_object_keys(NEW.changes) AS k WHERE NOT v_live ? k LIMIT 1;
  IF v_unknown IS NOT NULL THEN
    RAISE EXCEPTION 'Partners cannot edit %', v_unknown
      USING ERRCODE = '22023', HINT = 'invalid_field', DETAIL = jsonb_build_array(v_unknown)::text;
  END IF;

  -- Keep the original base for fields already being edited; removing a field and
  -- adding it again starts from the live value.
  SELECT COALESCE(jsonb_object_agg(k, CASE
           WHEN TG_OP = 'UPDATE' AND OLD.base_values ? k THEN OLD.base_values -> k
           ELSE v_live -> k END), '{}')
  INTO NEW.base_values
  FROM jsonb_object_keys(NEW.changes) AS k;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER prepare_cafe_change
  BEFORE INSERT OR UPDATE OF changes ON public.cafe_change_requests
  FOR EACH ROW EXECUTE FUNCTION private.prepare_cafe_change();
CREATE OR REPLACE TRIGGER set_cafe_change_requests_updated_at
  BEFORE UPDATE ON public.cafe_change_requests
  FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();
-- Autosaved drafts would flood the log, so only status changes are recorded.
CREATE OR REPLACE TRIGGER audit_cafe_change_requests
  AFTER UPDATE ON public.cafe_change_requests
  FOR EACH ROW WHEN (OLD.status IS DISTINCT FROM NEW.status)
  EXECUTE FUNCTION private.audit_partner_change();

-- ---------------------------------------------------------------------------
-- Partner actions
-- ---------------------------------------------------------------------------
-- p_seen: for fields whose live value changed since editing began, the live
-- value the partner was shown when they chose to keep their own.
CREATE OR REPLACE FUNCTION public.submit_cafe_change(p_request_id uuid, p_seen jsonb DEFAULT '{}')
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_request public.cafe_change_requests%ROWTYPE;
  v_live jsonb;
  v_changes jsonb;
  v_base jsonb;
  v_conflicts jsonb;
BEGIN
  SELECT * INTO v_request FROM public.cafe_change_requests
  WHERE id = p_request_id AND submitted_by = auth.uid() FOR UPDATE;
  IF NOT FOUND OR NOT public.can_access_cafe(v_request.cafe_id)
     OR NOT public.is_partner_member(v_request.partner_id) THEN
    RAISE EXCEPTION 'Edit not found' USING ERRCODE = 'P0002';
  ELSIF v_request.status <> 'draft' THEN
    RAISE EXCEPTION 'This edit was already sent' USING ERRCODE = '22023', HINT = 'not_a_draft';
  END IF;

  v_live := private.cafe_live_values(v_request.cafe_id);
  SELECT COALESCE(jsonb_object_agg(key, value), '{}'), COALESCE(jsonb_object_agg(key, v_live -> key), '{}'),
         jsonb_agg(key ORDER BY key) FILTER (WHERE
           v_live -> key IS DISTINCT FROM v_request.base_values -> key
           AND v_live -> key IS DISTINCT FROM COALESCE(p_seen, '{}') -> key)
  INTO v_changes, v_base, v_conflicts
  FROM jsonb_each(v_request.changes)
  WHERE value IS DISTINCT FROM v_live -> key;  -- drops fields that match the live listing

  IF v_changes = '{}' THEN
    RAISE EXCEPTION 'Nothing to send' USING ERRCODE = '22023', HINT = 'no_changes';
  ELSIF v_conflicts IS NOT NULL THEN
    RAISE EXCEPTION 'The live listing changed since you started editing'
      USING ERRCODE = '22023', HINT = 'live_value_changed', DETAIL = v_conflicts::text;
  END IF;
  PERFORM private.check_cafe_changes(v_request.cafe_id, v_changes, v_live);

  BEGIN
    UPDATE public.cafe_change_requests SET changes = v_changes WHERE id = p_request_id;
    UPDATE public.cafe_change_requests
    SET base_values = v_base, status = 'pending', submitted_at = now() WHERE id = p_request_id;
  EXCEPTION WHEN unique_violation THEN
    RAISE EXCEPTION 'Another edit for this café is waiting for review'
      USING ERRCODE = '22023', HINT = 'change_pending';
  END;
END;
$$;

CREATE OR REPLACE FUNCTION public.withdraw_cafe_change(p_request_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  UPDATE public.cafe_change_requests 
  SET status = 'withdrawn', withdrawn_by = auth.uid(), decided_at = now()
  WHERE id = p_request_id AND status = 'pending'
    AND public.can_access_cafe(cafe_id) AND public.is_partner_member(partner_id)
    AND (submitted_by = auth.uid() OR public.is_partner_owner(partner_id));
  IF NOT FOUND THEN
    RAISE EXCEPTION 'No pending edit to withdraw' USING ERRCODE = 'P0002', HINT = 'not_pending';
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- Staff actions
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION private.lock_change_for_review(p_request_id uuid)
RETURNS public.cafe_change_requests LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE v_request public.cafe_change_requests%ROWTYPE;
BEGIN
  IF NOT public.is_staff() THEN
    RAISE EXCEPTION 'Staff only' USING ERRCODE = '42501';
  END IF;
  SELECT * INTO v_request FROM public.cafe_change_requests WHERE id = p_request_id FOR UPDATE;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'Edit not found' USING ERRCODE = 'P0002';
  ELSIF v_request.status <> 'pending' THEN
    RAISE EXCEPTION 'This edit was already decided' USING ERRCODE = '22023', HINT = 'already_decided';
  ELSIF v_request.submitted_by = auth.uid() OR public.is_partner_member(v_request.partner_id) THEN
    RAISE EXCEPTION 'You cannot review your own team''s edits' USING ERRCODE = '42501', HINT = 'self_review';
  END IF;
  RETURN v_request;
END;
$$;

-- Applies every field in one transaction.
-- p_photos: when the edit adds photos, the final list in the same order, with
--   each staged file replaced by its URL in the public media bucket. The server
--   copies the files first because SQL cannot move Storage objects.
-- p_resolutions: one entry per field whose live value changed, as described on
--   cafe_change_requests.resolutions. `seen` must still match, so a change made
--   while the reviewer is reading stops the approval.
CREATE OR REPLACE FUNCTION public.approve_cafe_change(
  p_request_id uuid, p_photos text[] DEFAULT NULL, p_resolutions jsonb DEFAULT '{}'
)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_request public.cafe_change_requests%ROWTYPE;
  v_resolutions jsonb := COALESCE(p_resolutions, '{}');
  v_used jsonb := '{}';
  v_live jsonb;
  v_apply jsonb := '{}';
  v_conflicts jsonb := '[]';
  v_field text;
  v_value jsonb;
  v_photos text[];
BEGIN
  v_request := private.lock_change_for_review(p_request_id);
  PERFORM 1 FROM public."Cafe" WHERE id = v_request.cafe_id FOR UPDATE;
  PERFORM 1 FROM public."CafeImages" WHERE cafe_id = v_request.cafe_id FOR UPDATE;
  IF NOT EXISTS (
    SELECT 1 FROM public."Cafe" c JOIN public.partners p ON p.chain_id = c.chain_id
    WHERE c.id = v_request.cafe_id AND p.id = v_request.partner_id
  ) THEN
    RAISE EXCEPTION 'This café no longer belongs to that partner; reject the edit instead'
      USING ERRCODE = '22023', HINT = 'cafe_not_in_partner';
  END IF;
  v_live := private.cafe_live_values(v_request.cafe_id);

  FOR v_field, v_value IN SELECT * FROM jsonb_each(v_request.changes) LOOP
    IF v_live -> v_field IS NOT DISTINCT FROM v_request.base_values -> v_field THEN
      v_apply := v_apply || jsonb_build_object(v_field, v_value);
    ELSIF v_resolutions -> v_field -> 'seen' IS DISTINCT FROM v_live -> v_field
       OR COALESCE(v_resolutions -> v_field ->> 'use', '') NOT IN ('live', 'proposed') THEN
      v_conflicts := v_conflicts || to_jsonb(v_field);
    ELSE
      v_used := v_used || jsonb_build_object(v_field, v_resolutions -> v_field);
      IF v_resolutions -> v_field ->> 'use' = 'proposed' THEN
        v_apply := v_apply || jsonb_build_object(v_field, v_value);
      END IF;
    END IF;
  END LOOP;
  IF v_conflicts <> '[]' THEN
    RAISE EXCEPTION 'The live listing changed; choose which value to keep'
      USING ERRCODE = '22023', HINT = 'live_value_changed', DETAIL = v_conflicts::text;
  END IF;

  PERFORM set_config('app.audit_reason', 'Partner edit ' || p_request_id, true);

  UPDATE public."Cafe" SET
    time_open = CASE WHEN v_apply ? 'time_open' THEN (v_apply -> 'time_open')::json ELSE time_open END,
    amenities = CASE WHEN v_apply ? 'amenities'
      THEN ARRAY(SELECT jsonb_array_elements_text(v_apply -> 'amenities')) ELSE amenities END,
    description = CASE WHEN v_apply ? 'description' THEN v_apply ->> 'description' ELSE description END,
    phone_number = CASE WHEN v_apply ? 'phone_number' THEN v_apply ->> 'phone_number' ELSE phone_number END,
    email = CASE WHEN v_apply ? 'email' THEN v_apply ->> 'email' ELSE email END,
    link = CASE WHEN v_apply ? 'link' THEN v_apply ->> 'link' ELSE link END,
    -- Other social links (Facebook, TikTok, X) are left as they are.
    social_media = CASE
      WHEN NOT v_apply ? 'instagram' THEN social_media
      WHEN v_apply ->> 'instagram' IS NULL THEN social_media - 'Instagram'
      ELSE COALESCE(social_media, '{}') || jsonb_build_object('Instagram', v_apply ->> 'instagram') END
  WHERE id = v_request.cafe_id;

  IF v_apply ? 'photos' THEN
    SELECT COALESCE(array_agg(COALESCE(final.url, proposed.url) ORDER BY proposed.n), '{}')
    INTO v_photos
    FROM jsonb_array_elements_text(v_apply -> 'photos') WITH ORDINALITY AS proposed (url, n)
    LEFT JOIN unnest(p_photos) WITH ORDINALITY AS final (url, n) USING (n);
    IF (p_photos IS NOT NULL AND cardinality(p_photos) <> cardinality(v_photos)) OR EXISTS (
      SELECT 1
      FROM jsonb_array_elements_text(v_apply -> 'photos') WITH ORDINALITY AS proposed (url, n)
      JOIN unnest(v_photos) WITH ORDINALITY AS final (url, n) USING (n)
      WHERE CASE WHEN proposed.url LIKE v_request.cafe_id || '/%'
        THEN final.url NOT LIKE 'https://%/storage/v1/object/public/media/cafes/%'
        ELSE final.url <> proposed.url END
    ) THEN
      RAISE EXCEPTION 'Copy the new photos to the media bucket first'
        USING ERRCODE = '22023', HINT = 'photos_not_published';
    END IF;
    UPDATE public."Cafe" SET image_url = v_photos[1] WHERE id = v_request.cafe_id;
    INSERT INTO public."CafeImages" (cafe_id, images_url) VALUES (v_request.cafe_id, v_photos[2:])
    ON CONFLICT (cafe_id) DO UPDATE SET images_url = EXCLUDED.images_url;
  END IF;

  IF v_apply ? 'drink_prices' THEN
    UPDATE public.cafe_drink_prices SET superseded_at = now()
    WHERE cafe_id = v_request.cafe_id AND source = 'partner' AND superseded_at IS NULL
      AND v_apply -> 'drink_prices' -> drink_type_id IS DISTINCT FROM to_jsonb(price_ngn);
    INSERT INTO public.cafe_drink_prices (cafe_id, drink_type_id, price_ngn, source, observed_at)
    SELECT v_request.cafe_id, p.key, p.value::integer, 'partner', COALESCE(v_request.submitted_at, now())
    FROM jsonb_each_text(v_apply -> 'drink_prices') p
    WHERE v_live -> 'drink_prices' -> p.key IS DISTINCT FROM to_jsonb(p.value::integer);
  END IF;

  UPDATE public.cafe_change_requests
  SET status = 'approved', resolutions = v_used, reviewer_id = auth.uid(), decided_at = now()
  WHERE id = p_request_id;
  PERFORM set_config('app.audit_reason', '', true);
END;
$$;

CREATE OR REPLACE FUNCTION public.reject_cafe_change(p_request_id uuid, p_reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = '' AS $$
BEGIN
  PERFORM private.lock_change_for_review(p_request_id);
  IF NULLIF(btrim(p_reason), '') IS NULL THEN
    RAISE EXCEPTION 'A reason is required' USING ERRCODE = '22023', HINT = 'reason_required';
  END IF;
  UPDATE public.cafe_change_requests
  SET status = 'rejected', reason = btrim(p_reason), reviewer_id = auth.uid(), decided_at = now()
  WHERE id = p_request_id;
END;
$$;

REVOKE ALL ON FUNCTION public.submit_cafe_change(uuid, jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.withdraw_cafe_change(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.approve_cafe_change(uuid, text[], jsonb) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.reject_cafe_change(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.submit_cafe_change(uuid, jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.withdraw_cafe_change(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.approve_cafe_change(uuid, text[], jsonb) TO authenticated;
GRANT EXECUTE ON FUNCTION public.reject_cafe_change(uuid, text) TO authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated;

COMMIT;
