-- Partner portal v1 (8/8): reports and name lookups. Partners never read stamp, reward or saved
-- café rows; these functions return counts only. Dates and weeks are
-- Africa/Lagos, weeks start on Monday (PRD section 6).

BEGIN;

CREATE OR REPLACE FUNCTION public.partner_reward_summary(
  p_partner_id uuid, p_from date, p_to date, p_cafe_id bigint DEFAULT NULL
)
RETURNS jsonb LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
DECLARE
  v_chain uuid;
  v_cafes bigint[];
  v_whole_chain boolean;
  v_start timestamptz := p_from::timestamp AT TIME ZONE 'Africa/Lagos';
  v_end timestamptz := (p_to + 1)::timestamp AT TIME ZONE 'Africa/Lagos';
  v_result jsonb;
BEGIN
  IF NOT public.is_partner_member(p_partner_id) THEN
    RAISE EXCEPTION 'Not available' USING ERRCODE = '42501';
  ELSIF p_from IS NULL OR p_to IS NULL OR p_to < p_from OR p_to - p_from > 731 THEN
    RAISE EXCEPTION 'Pick a date range of up to two years' USING ERRCODE = '22023', HINT = 'invalid_range';
  END IF;

  SELECT chain_id INTO v_chain FROM public.partners WHERE id = p_partner_id;
  SELECT COALESCE(array_agg(id), '{}') INTO v_cafes FROM public."Cafe"
  WHERE chain_id = v_chain AND public.can_access_cafe(id) AND (p_cafe_id IS NULL OR id = p_cafe_id);
  IF p_cafe_id IS NOT NULL AND v_cafes = '{}' THEN
    RAISE EXCEPTION 'Not available' USING ERRCODE = '42501';
  END IF;
  -- Redemptions with no recorded café only appear in an owner's chain totals.
  v_whole_chain := p_cafe_id IS NULL AND public.is_partner_owner(p_partner_id);

  WITH events AS (
    SELECT 'stamp' AS kind, user_id, created_at AS happened_at
    FROM public."RewardTransaction"
    WHERE store_id = ANY (v_cafes) AND created_at >= v_start AND created_at < v_end
    UNION ALL
    SELECT CASE WHEN redeemed_store IS NULL THEN 'unknown' ELSE 'redemption' END, user_id, redeemed_at
    FROM public."Rewards"
    WHERE status = 'redeemed' AND redeemed_at >= v_start AND redeemed_at < v_end
      AND (redeemed_store = ANY (v_cafes)
           OR (v_whole_chain AND redeemed_store IS NULL AND chain_id = v_chain))
  ), weeks AS (
    SELECT w.week::date AS week,
           count(*) FILTER (WHERE e.kind = 'stamp') AS stamps,
           count(*) FILTER (WHERE e.kind IN ('redemption', 'unknown')) AS redemptions
    FROM generate_series(date_trunc('week', p_from::timestamp), p_to::timestamp, interval '7 days') AS w (week)
    LEFT JOIN events e ON date_trunc('week', e.happened_at AT TIME ZONE 'Africa/Lagos') = w.week
    GROUP BY w.week
  )
  SELECT jsonb_build_object(
    'stamps', (SELECT count(*) FROM events WHERE kind = 'stamp'),
    'redemptions', (SELECT count(*) FROM events WHERE kind <> 'stamp'),
    'redemptions_unknown_cafe', (SELECT count(*) FROM events WHERE kind = 'unknown'),
    'customers', (SELECT count(DISTINCT user_id) FROM events),
    'weeks', (SELECT jsonb_agg(jsonb_build_object(
      'week_start', week, 'stamps', stamps, 'redemptions', redemptions) ORDER BY week) FROM weeks)
  ) INTO v_result;
  RETURN v_result;
END;
$$;

CREATE OR REPLACE FUNCTION public.partner_cafe_saves(p_partner_id uuid)
RETURNS TABLE (cafe_id bigint, saves bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT c.id, count(s.user_id)
  FROM public.partners p
  JOIN public."Cafe" c ON c.chain_id = p.chain_id
  LEFT JOIN public."SavedCafe" s ON s.cafe_id = c.id
  WHERE p.id = p_partner_id AND public.can_access_cafe(c.id)
  GROUP BY c.id ORDER BY c.id;
$$;

-- "First free drink on Mon 2 Nov": one row per café the caller can open.
CREATE OR REPLACE FUNCTION public.partner_first_redemptions(p_partner_id uuid)
RETURNS TABLE (cafe_id bigint, first_redeemed_at timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT c.id, min(r.redeemed_at)
  FROM public.partners p
  JOIN public."Cafe" c ON c.chain_id = p.chain_id
  LEFT JOIN public."Rewards" r ON r.redeemed_store = c.id AND r.status = 'redeemed'
  WHERE p.id = p_partner_id AND public.can_access_cafe(c.id)
  GROUP BY c.id ORDER BY c.id;
$$;

-- The app saves "First Name" and "Last Name"; Google and the website full_name.
CREATE OR REPLACE FUNCTION private.person_name(p_meta jsonb)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = '' AS $$
  SELECT COALESCE(
    NULLIF(btrim(concat_ws(' ', btrim(p_meta ->> 'First Name'), btrim(p_meta ->> 'Last Name'))), ''),
    NULLIF(btrim(p_meta ->> 'full_name'), ''),
    NULLIF(btrim(p_meta ->> 'name'), ''));
$$;

-- Names behind the ids partners can see: the team, whoever sent or withdrew an
-- edit, ticked a setup step or sent an invitation. Emails are for owners and staff (and your
-- own), and only for current members. Reviewers show as "Coffee Sphut".
CREATE OR REPLACE FUNCTION public.partner_people(p_partner_id uuid)
RETURNS TABLE (user_id uuid, name text, email text, is_member boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = '' AS $$
#variable_conflict use_column
DECLARE
  v_staff boolean := public.is_staff();
  v_owner boolean := public.is_partner_owner(p_partner_id);
BEGIN
  IF NOT (v_staff OR public.is_partner_member(p_partner_id)) THEN
    RAISE EXCEPTION 'Not available' USING ERRCODE = '42501';
  END IF;
  RETURN QUERY
  WITH refs (id, member) AS (
    SELECT m.user_id, true FROM public.partner_members m WHERE m.partner_id = p_partner_id
    UNION ALL
    SELECT person.id, false
    FROM public.cafe_change_requests r
    CROSS JOIN LATERAL (VALUES (r.submitted_by), (r.withdrawn_by)) AS person (id)
    WHERE r.partner_id = p_partner_id AND (v_staff OR public.can_access_cafe(r.cafe_id))
    UNION ALL
    SELECT person.id, false
    FROM public.partner_cafe_setup s
    JOIN public."Cafe" c ON c.id = s.cafe_id
    JOIN public.partners p ON p.chain_id = c.chain_id
    CROSS JOIN LATERAL (VALUES (s.details_checked_by), (s.counter_card_placed_by)) AS person (id)
    WHERE p.id = p_partner_id AND (v_staff OR public.can_access_cafe(s.cafe_id))
    UNION ALL
    SELECT i.invited_by, false FROM public.partner_invitations i WHERE i.partner_id = p_partner_id
  ), people AS (
    SELECT id, bool_or(member) AS member FROM refs WHERE id IS NOT NULL GROUP BY id
  )
  SELECT u.id,
         CASE WHEN NOT v_staff AND NOT pe.member
                   AND EXISTS (SELECT 1 FROM public."AdminUser" a WHERE a.user_id = u.id)
              THEN 'Coffee Sphut' ELSE private.person_name(u.raw_user_meta_data) END,
         CASE WHEN pe.member AND (v_staff OR v_owner OR u.id = auth.uid()) THEN u.email::text END,
         pe.member
  FROM people pe JOIN auth.users u ON u.id = pe.id
  ORDER BY 4 DESC, 2;
END;
$$;

REVOKE ALL ON FUNCTION public.partner_reward_summary(uuid, date, date, bigint) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.partner_cafe_saves(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.partner_reward_summary(uuid, date, date, bigint) TO authenticated;
GRANT EXECUTE ON FUNCTION public.partner_cafe_saves(uuid) TO authenticated;
REVOKE ALL ON FUNCTION public.partner_first_redemptions(uuid) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.partner_people(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.partner_first_redemptions(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.partner_people(uuid) TO authenticated;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA private FROM PUBLIC, anon, authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;
