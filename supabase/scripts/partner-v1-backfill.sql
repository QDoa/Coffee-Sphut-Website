-- Give every café a real chain and every real chain a partner.
-- Run it through scripts/partner-backfill.sh; it rolls back unless commit=1.
-- Safe to run again: a second run changes nothing.
\set ON_ERROR_STOP on
\pset footer off
BEGIN ISOLATION LEVEL REPEATABLE READ;

CREATE TEMP TABLE before_run ON COMMIT DROP AS
SELECT c.id, c.name, c.chain_id,
       (SELECT count(*) FROM public."RewardTransaction" t WHERE t.store_id = c.id) AS stamps
FROM public."Cafe" c;

-- Separate rows in TEMP that are one business, confirmed 30 December 2026. Both
-- the id and the name must match, so on a database where these ids are other
-- cafés (Dev, local) nothing is joined by mistake.
CREATE TEMP TABLE shared (business text, cafe_id bigint) ON COMMIT DROP;
INSERT INTO shared VALUES
  ('Nosta Coffee', 103), ('Nosta Coffee', 113), ('Nosta Coffee', 114),
  ('Junior Cafe', 145), ('Junior Cafe', 161);

\echo
\echo '== 1. Cafés in a placeholder chain get their own chain; one business shares one'
DO $$
DECLARE
  v_business text;
  v_listed bigint[];
  v_found bigint[];
  v_chains uuid[];
  v_cafe bigint;
BEGIN
  FOR v_business, v_listed IN SELECT business, array_agg(cafe_id ORDER BY cafe_id) FROM shared GROUP BY 1 ORDER BY 1 LOOP
    SELECT array_agg(c.id ORDER BY c.id),
           array_agg(DISTINCT ch.id) FILTER (WHERE NOT ch.is_placeholder)
    INTO v_found, v_chains
    FROM public."Cafe" c JOIN public."Chains" ch ON ch.id = c.chain_id
    WHERE c.id = ANY (v_listed) AND lower(btrim(c.name)) = lower(v_business);

    IF v_found IS NULL THEN
      RAISE NOTICE '% is not in this database; skipped', v_business;
      CONTINUE;
    ELSIF v_found <> v_listed THEN
      RAISE EXCEPTION '%: expected cafés %, found %. Update the list at the top of this script', v_business, v_listed, v_found;
    ELSIF cardinality(v_chains) > 1 THEN
      RAISE EXCEPTION '%: its cafés are already in different chains; join them by hand', v_business;
    END IF;
    -- Same rule as ensure_own_chain(): a move would strand customers' stamps.
    IF EXISTS (
      SELECT 1 FROM public."Cafe" c JOIN public."Chains" ch ON ch.id = c.chain_id AND ch.is_placeholder
      WHERE c.id = ANY (v_found)
        AND (EXISTS (SELECT 1 FROM public."RewardTransaction" t WHERE t.store_id = c.id)
             OR EXISTS (SELECT 1 FROM public."Rewards" w WHERE w.earned_store = c.id))
    ) THEN
      RAISE EXCEPTION '%: a café has stamps in a placeholder chain; move it by hand', v_business;
    END IF;

    -- Join the chain one of them already has, or make one from the first café.
    IF v_chains IS NULL THEN
      v_chains := ARRAY[private.ensure_own_chain(v_found[1])];
    END IF;
    UPDATE public."Cafe" c SET chain_id = v_chains[1]
    FROM public."Chains" ch
    WHERE c.id = ANY (v_found) AND ch.id = c.chain_id AND ch.is_placeholder;
  END LOOP;

  FOR v_cafe IN SELECT c.id FROM public."Cafe" c JOIN public."Chains" ch ON ch.id = c.chain_id
                WHERE ch.is_placeholder ORDER BY c.id LOOP
    PERFORM private.ensure_own_chain(v_cafe);
  END LOOP;
END;
$$;
CREATE TEMP TABLE moved ON COMMIT DROP AS
SELECT b.id, b.name, b.chain_id AS old_chain, c.chain_id AS new_chain
FROM before_run b JOIN public."Cafe" c ON c.id = b.id WHERE c.chain_id <> b.chain_id;
INSERT INTO public."AdminAuditLog" (actor_role, action, table_name, record_id, old_data, new_data, changed_fields, reason)
SELECT 'system', 'partner_backfill.chain', 'Cafe', id::text, jsonb_build_object('chain_id', old_chain),
       jsonb_build_object('chain_id', new_chain), ARRAY['chain_id'], 'Partner portal v1 backfill'
FROM moved;
SELECT count(*) AS cafes_moved, count(DISTINCT new_chain) AS into_chains FROM moved;
SELECT name, array_agg(id ORDER BY id) AS cafe_ids FROM moved GROUP BY name, new_chain ORDER BY name, 2;

\echo '== 2. One partner per real chain (no members are created)'
SELECT set_config('app.audit_reason', 'Partner portal v1 backfill', true) \g /dev/null
WITH created AS (
  INSERT INTO public.partners (chain_id, display_name)
  SELECT id, name FROM public."Chains" WHERE NOT is_placeholder
  ON CONFLICT (chain_id) DO NOTHING RETURNING 1
) SELECT count(*) AS partners_created FROM created;

\echo '== 3. Checks'
DO $$
BEGIN
  IF (SELECT count(*) FROM public.partners) <> (SELECT count(*) FROM public."Chains" WHERE NOT is_placeholder) THEN
    RAISE EXCEPTION 'partners and chains do not match';
  END IF;
  IF EXISTS (SELECT 1 FROM public."Cafe" c JOIN public."Chains" ch ON ch.id = c.chain_id WHERE ch.is_placeholder) THEN
    RAISE EXCEPTION 'a café is still in a placeholder chain';
  END IF;
  IF EXISTS (
    SELECT 1 FROM shared s JOIN public."Cafe" c ON c.id = s.cafe_id AND lower(btrim(c.name)) = lower(s.business)
    GROUP BY s.business HAVING count(DISTINCT c.chain_id) > 1
  ) THEN
    RAISE EXCEPTION 'one business is split across chains';
  END IF;
  IF (SELECT count(*) FROM before_run) <> (SELECT count(*) FROM public."Cafe") THEN
    RAISE EXCEPTION 'the number of cafés changed';
  END IF;
  IF EXISTS (
    SELECT 1 FROM before_run b
    WHERE b.stamps <> (SELECT count(*) FROM public."RewardTransaction" t WHERE t.store_id = b.id)
  ) THEN
    RAISE EXCEPTION 'stamps per café changed';
  END IF;
  IF EXISTS (SELECT 1 FROM public."Rewards" WHERE status = 'issued' AND redeemed_at IS NOT NULL) THEN
    RAISE EXCEPTION 'issued rewards still have a redeemed_at';
  END IF;
END;
$$;
SELECT (SELECT count(*) FROM public."Cafe") AS cafes,
       (SELECT count(*) FROM public.partners) AS partners,
       (SELECT count(*) FROM public."RewardTransaction") AS stamps,
       (SELECT count(*) FROM public."Rewards" WHERE status = 'redeemed' AND redeemed_store IS NULL) AS redemptions_cafe_unknown;

\echo '== 4. For a person to look at (nothing below is changed)'
\echo 'Same name in different chains: join them by hand if they are one business'
SELECT lower(btrim(name)) AS name, array_agg(id ORDER BY id) AS cafe_ids
FROM public."Cafe" GROUP BY 1 HAVING count(DISTINCT chain_id) > 1 ORDER BY 1;
\echo 'Chains whose stamp threshold is not positive: stamping would fail there'
SELECT id, name, loyalty_threshold FROM public."Chains" WHERE loyalty_threshold <= 0;
\echo 'Contact details on file (no email and no phone means every claim needs a call)'
SELECT count(*) FILTER (WHERE NULLIF(btrim(email), '') IS NOT NULL) AS with_email,
       count(*) FILTER (WHERE NULLIF(btrim(phone_number), '') IS NOT NULL) AS with_phone,
       count(*) FILTER (WHERE NULLIF(btrim(email), '') IS NULL AND NULLIF(btrim(phone_number), '') IS NULL) AS with_neither
FROM public."Cafe" WHERE is_active;

\if :commit
  COMMIT;
  \echo 'COMMITTED'
\else
  ROLLBACK;
  \echo 'DRY RUN: nothing was changed. Add --commit to apply.'
\endif
