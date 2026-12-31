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

\echo
\echo '== 1. Cafés in a placeholder chain get their own chain'
CREATE TEMP TABLE moved ON COMMIT DROP AS
SELECT b.id, b.name, b.chain_id AS old_chain, private.ensure_own_chain(b.id) AS new_chain
FROM before_run b JOIN public."Chains" ch ON ch.id = b.chain_id AND ch.is_placeholder;
INSERT INTO public."AdminAuditLog" (actor_role, action, table_name, record_id, old_data, new_data, changed_fields, reason)
SELECT 'system', 'partner_backfill.chain', 'Cafe', id::text, jsonb_build_object('chain_id', old_chain),
       jsonb_build_object('chain_id', new_chain), ARRAY['chain_id'], 'Partner portal v1 backfill'
FROM moved;
SELECT count(*) AS cafes_moved FROM moved;
SELECT id, name FROM moved ORDER BY name, id;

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
