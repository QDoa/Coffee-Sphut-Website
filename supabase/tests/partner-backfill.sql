-- Partner backfill: dry run, commit, second run and undo. The backfill commits by
-- itself, so unlike the other tests this one needs a disposable database with NO
-- cafés, and it removes its fixtures at the end instead of rolling back:
-- psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/partner-backfill.sql
\set ON_ERROR_STOP on
\set QUIET on
DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM public."Cafe") OR EXISTS (SELECT 1 FROM public."Chains") THEN
    RAISE EXCEPTION 'Partner backfill: run this on a disposable database without cafés';
  END IF;
END;
$$;

CREATE FUNCTION pg_temp.ok(condition boolean, message text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'Partner backfill: %', message; END IF;
END;
$$;
-- The names in each chain, e.g. {Junior Cafe x2, Nosta Coffee x3}. COLLATE "C" gives
-- the same order whatever language the database sorts in.
CREATE FUNCTION pg_temp.groups() RETURNS text LANGUAGE sql AS $$
  SELECT string_agg(label, ', ' ORDER BY label COLLATE "C") FROM (
    SELECT min(c.name COLLATE "C") || ' x' || count(*) AS label
    FROM public."Cafe" c JOIN public."Chains" ch ON ch.id = c.chain_id WHERE NOT ch.is_placeholder GROUP BY ch.id) x;
$$;

INSERT INTO public."Chains" (id, name, loyalty_threshold, is_placeholder) VALUES
  ('00000000-0000-4000-8000-000000000001', 'TEMP', 10, true),
  ('00000000-0000-4000-8000-000000000002', 'Real', 6, false);
INSERT INTO public."Cafe" (id, name, chain_id) OVERRIDING SYSTEM VALUE
SELECT id, name, CASE WHEN name = 'Real' THEN '00000000-0000-4000-8000-000000000002' ELSE '00000000-0000-4000-8000-000000000001' END::uuid
FROM (VALUES (103, 'Nosta Coffee'), (113, 'Nosta Coffee '), (114, 'nosta coffee'), (145, 'Junior Cafe'), (161, 'Junior Cafe'),
             (900, 'Solo'), (901, 'Real'), (902, 'Real')) AS v (id, name);

\o /dev/null
\set commit 0
\ir ../scripts/partner-v1-backfill.sql
SELECT pg_temp.ok(pg_temp.groups() = 'Real x2' AND NOT EXISTS (SELECT 1 FROM public.partners), 'a dry run changes nothing');

\set commit 1
\ir ../scripts/partner-v1-backfill.sql
SELECT pg_temp.ok(pg_temp.groups() = 'Junior Cafe x2, Nosta Coffee x3, Real x2, Solo x1', 'one chain per business: ' || pg_temp.groups());
SELECT pg_temp.ok((SELECT count(*) = 4 FROM public.partners), 'one partner per business');
SELECT pg_temp.ok((SELECT name = 'Nosta Coffee' AND loyalty_threshold = 10 FROM public."Chains" WHERE id = (SELECT chain_id FROM public."Cafe" WHERE id = 114)), 'the chain is named after the business');
SELECT pg_temp.ok((SELECT count(*) = 6 FROM public."AdminAuditLog" WHERE action = 'partner_backfill.chain'), 'every moved café is logged');

CREATE TEMP TABLE first_run AS SELECT id, chain_id FROM public."Cafe";
\ir ../scripts/partner-v1-backfill.sql
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."Cafe" c JOIN first_run f USING (id) WHERE c.chain_id <> f.chain_id)
  AND (SELECT count(*) = 4 FROM public.partners) AND (SELECT count(*) = 5 FROM public."Chains"), 'a second run changes nothing');

\ir ../rollbacks/partner_v1_backfill.sql
SELECT pg_temp.ok(pg_temp.groups() = 'Real x2' AND (SELECT count(*) = 2 FROM public."Chains") AND NOT EXISTS (SELECT 1 FROM public.partners), 'undo puts every café back');

-- One café already has its own chain (its claim was approved first): the rest join it.
SELECT private.ensure_own_chain(113) AS early_chain \gset
\ir ../scripts/partner-v1-backfill.sql
SELECT pg_temp.ok((SELECT count(*) = 3 FROM public."Cafe" WHERE chain_id = :'early_chain'), 'the others join the chain that exists');
\ir ../rollbacks/partner_v1_backfill.sql
UPDATE public."Cafe" SET chain_id = '00000000-0000-4000-8000-000000000001' WHERE id = 113;
DELETE FROM public."Chains" WHERE id = :'early_chain';

-- The same ids are other cafés on another database: nothing is joined.
UPDATE public."Cafe" SET name = 'Other ' || id WHERE id IN (103, 113, 114, 145, 161);
\ir ../scripts/partner-v1-backfill.sql
SELECT pg_temp.ok(pg_temp.groups() = 'Other 103 x1, Other 113 x1, Other 114 x1, Other 145 x1, Other 161 x1, Real x2, Solo x1', 'an id alone never joins cafés: ' || pg_temp.groups());

DELETE FROM public.partners;
DELETE FROM public."Cafe";
DELETE FROM public."Chains";
DELETE FROM public."AdminAuditLog" WHERE action = 'partner_backfill.chain' OR table_name = 'partners';
\o
\echo 'Partner backfill: all passed'
