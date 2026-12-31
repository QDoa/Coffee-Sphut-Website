-- What installed app versions and the public site need from the database. Run
-- against a disposable database after applying the migrations:
-- psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/app-compatibility.sql
--
-- It uses the names in the shipped code, so it passes both today and after a
-- table is renamed with a view under its old name (docs/database-conventions.md).
-- Never remove a line because a migration breaks it: remove it only once the
-- oldest supported app version no longer needs it.
-- Plain PostgreSQL assertions; all fixtures and helpers are rolled back.
BEGIN;
SET LOCAL row_security = on;
SET LOCAL search_path = '';

CREATE FUNCTION pg_temp.ok(condition boolean, message text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'App compatibility: %', message; END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Tables and columns, by the role that uses them. App 2.0.3 (the oldest
--    supported version) needs all of these except the ones marked 2.1.
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE needs (relation text, privilege text, roles text[], columns text[]);
INSERT INTO needs VALUES
  ('Cafe', 'SELECT', '{anon,authenticated}', '{id,name,address,latitude,longitude,image_url,description,phone_number,email,social_media,amenities,rating,time_open,link,show_details,reward_code}'),
  ('Cafe', 'SELECT', '{anon,authenticated}', '{chain_id,loyalty_threshold_override}'),  -- 2.1
  ('CafeImages', 'SELECT', '{anon,authenticated}', '{cafe_id,images_url}'),
  ('Chains', 'SELECT', '{anon,authenticated}', '{id,name,loyalty_threshold}'),
  ('UserChainLoyalty', 'SELECT', '{authenticated}', '{id,created_at,user_id,chain_id,punch_count,reward_count,last_reset_at,updated_at}'),
  ('Rewards', 'SELECT', '{anon,authenticated}', '{id,chain_id,user_id,status,earned_store}'),  -- app and /redeem_reward
  ('SavedCafe', 'SELECT', '{authenticated}', '{user_id,cafe_id}'),
  ('SavedCafe', 'INSERT', '{authenticated}', '{user_id,cafe_id,created_at}'),
  ('Bookmark', 'SELECT', '{authenticated}', '{user_id,post_id}'),
  ('Bookmark', 'INSERT', '{authenticated}', '{user_id,post_id,created_at}'),
  ('Profile', 'SELECT', '{authenticated}', '{id,onboarding_completed,onboarding_responses}'),
  ('Profile', 'INSERT', '{authenticated}', '{id,onboarding_completed,onboarding_responses}'),
  ('Profile', 'UPDATE', '{authenticated}', '{onboarding_completed,onboarding_responses}'),
  ('Post', 'SELECT', '{anon,authenticated}', '{id,title,summary,body,main_image_url,author_id,published_at}'),
  ('Author', 'SELECT', '{anon,authenticated}', '{id,name}'),
  ('PostCategory', 'SELECT', '{anon,authenticated}', '{post_id,category_id}'),
  ('Category', 'SELECT', '{anon,authenticated}', '{id,title}'),
  ('Recipe', 'SELECT', '{anon,authenticated}', '{id,slug,title,description,image_url,servings,prep_time_minutes,cook_time_minutes,difficulty,ingredients,instructions,published_at,created_at}'),
  ('Event', 'SELECT', '{anon,authenticated}', '{id,slug,title,description,image_url,start_time,end_time,cafe_id,address,link,is_featured,published_at,created_at}'),
  ('OnboardingQuestion', 'SELECT', '{anon,authenticated}', '{id,question,options,priority,multi_select,active}'),
  ('app_config', 'SELECT', '{anon,authenticated}', '{key,value}'),  -- 2.1, as are the rest
  ('push_tokens', 'SELECT', '{authenticated}', '{user_id,token}'),
  ('push_tokens', 'INSERT', '{authenticated}', '{user_id,token,platform,app_version,updated_at}'),
  ('push_tokens', 'UPDATE', '{authenticated}', '{user_id,token,platform,app_version,updated_at}');

DO $$
DECLARE n record; v_role text; v_column text; v_rel regclass; v_table text;
BEGIN
  FOR n IN SELECT * FROM needs LOOP
    v_rel := to_regclass(format('public.%I', n.relation));
    PERFORM pg_temp.ok(v_rel IS NOT NULL, format('"%s" is gone', n.relation));
    FOREACH v_column IN ARRAY n.columns LOOP
      PERFORM pg_temp.ok(EXISTS (
        SELECT 1 FROM pg_catalog.pg_attribute
        WHERE attrelid = v_rel AND attname = v_column AND attnum > 0 AND NOT attisdropped),
        format('"%s".%s is gone', n.relation, v_column));
      FOREACH v_role IN ARRAY n.roles LOOP
        PERFORM pg_temp.ok(has_column_privilege(v_role, v_rel, v_column, n.privilege),
          format('%s lost %s on "%s".%s', v_role, n.privilege, n.relation, v_column));
      END LOOP;
    END LOOP;
  END LOOP;

  FOREACH v_table IN ARRAY ARRAY['SavedCafe', 'Bookmark', 'push_tokens'] LOOP
    PERFORM pg_temp.ok(has_table_privilege('authenticated', format('public.%I', v_table), 'DELETE'),
      format('authenticated lost DELETE on "%s"', v_table));
  END LOOP;

  -- A view skips row-level security unless it runs as the caller.
  SELECT c.oid::regclass INTO v_rel FROM pg_catalog.pg_class c
  WHERE c.relnamespace = 'public'::regnamespace AND c.relkind = 'v'
    AND c.relname IN (SELECT relation FROM needs)
    AND NOT COALESCE(c.reloptions, '{}') && ARRAY['security_invoker=true', 'security_invoker=on', 'security_invoker=1'];
  PERFORM pg_temp.ok(v_rel IS NULL, format('view %s needs security_invoker = true', v_rel));
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Embedded selects, e.g. from('Event').select('*, Cafe(name, address)').
--    The API finds these through foreign keys, on the table behind a view too.
-- ---------------------------------------------------------------------------
CREATE FUNCTION pg_temp.table_behind(p_name text) RETURNS oid LANGUAGE sql STABLE AS $$
  SELECT CASE WHEN c.relkind <> 'v' THEN c.oid ELSE (
    SELECT min(d.refobjid::bigint)::oid FROM pg_catalog.pg_rewrite r
    JOIN pg_catalog.pg_depend d ON d.classid = 'pg_catalog.pg_rewrite'::regclass AND d.objid = r.oid
      AND d.refclassid = 'pg_catalog.pg_class'::regclass AND d.refobjid <> c.oid
    WHERE r.ev_class = c.oid) END
  FROM pg_catalog.pg_class c WHERE c.oid = to_regclass(format('public.%I', p_name));
$$;
DO $$
DECLARE e record;
BEGIN
  FOR e IN SELECT * FROM (VALUES
    ('Event', 'Cafe'), ('Cafe', 'Chains'), ('Post', 'Author'),
    ('PostCategory', 'Post'), ('PostCategory', 'Category')) AS x (child, parent)
  LOOP
    PERFORM pg_temp.ok((
      SELECT count(*) = 1 FROM pg_catalog.pg_constraint
      WHERE contype = 'f' AND conrelid = pg_temp.table_behind(e.child) AND confrelid = pg_temp.table_behind(e.parent)),
      format('"%s" needs exactly one foreign key to "%s"', e.child, e.parent));
  END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 3. Functions, by the argument names the callers send
-- ---------------------------------------------------------------------------
DO $$
DECLARE f record; v_role text;
BEGIN
  FOR f IN SELECT * FROM (VALUES
    ('get_closest_cafes', '{user_lat,user_long,search_term,max_results,has_reward,amenity_ids}'::text[], '{anon,authenticated}'::text[]),
    ('add_reward_stamp', '{p_user_id,p_cafe_code}', '{anon,authenticated}'),
    ('redeem_reward', '{p_reward_id,p_cafe_code}', '{anon,authenticated}'),
    ('create_guest_merge_claim', '{}', '{authenticated}'),  -- 2.1
    ('merge_guest_data', '{old_user_id,merge_secret}', '{authenticated}')) AS x (name, args, roles)  -- 2.1
  LOOP
    PERFORM pg_temp.ok((
      SELECT count(*) = 1 FROM pg_catalog.pg_proc
      WHERE pronamespace = 'public'::regnamespace AND proname = f.name),
      format('%s must exist exactly once (the API cannot choose between overloads)', f.name));
    FOREACH v_role IN ARRAY f.roles LOOP
      PERFORM pg_temp.ok((
        SELECT COALESCE(p.proargnames[1:cardinality(f.args)], '{}') = f.args AND p.pronargs = cardinality(f.args)
               AND has_function_privilege(v_role, p.oid, 'EXECUTE')
        FROM pg_catalog.pg_proc p WHERE pronamespace = 'public'::regnamespace AND proname = f.name),
        format('%s changed its arguments or %s cannot run it', f.name, v_role));
    END LOOP;
  END LOOP;
END;
$$;

-- ---------------------------------------------------------------------------
-- 4. The journeys: browse signed out, then save, bookmark, stamp and redeem.
--    Since 2.1: push tokens, and moving a guest's data into a real account.
-- ---------------------------------------------------------------------------
CREATE TEMP TABLE ids (key text PRIMARY KEY, val text);
GRANT SELECT ON ids TO anon, authenticated;
CREATE FUNCTION pg_temp.id(k text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT val FROM pg_temp.ids WHERE key = k $$;
CREATE FUNCTION pg_temp.act_as(k text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  PERFORM set_config('request.jwt.claim.sub', COALESCE(pg_temp.id(k), ''), true);
  EXECUTE 'SET LOCAL ROLE ' || CASE k WHEN 'anon' THEN 'anon' ELSE 'authenticated' END;
END;
$$;

DO $$
DECLARE v uuid; c bigint;
BEGIN
  FOR i IN 1..2 LOOP
    v := gen_random_uuid();
    INSERT INTO auth.users (id, email) VALUES (v, 'compat-' || i || '@test.example');
    INSERT INTO ids VALUES ('user' || i, v);
  END LOOP;
  v := gen_random_uuid();
  INSERT INTO auth.users (id, is_anonymous) VALUES (v, true);
  INSERT INTO ids VALUES ('guest', v);
  INSERT INTO public."Chains" (name, loyalty_threshold) VALUES ('Compat', 2) RETURNING id INTO v;
  INSERT INTO ids VALUES ('chain', v);
  INSERT INTO public."Cafe" (name, chain_id, reward_code, latitude, longitude, amenities, show_details)
  VALUES ('Compat Café', v, 'compat-code', 6.5, 3.4, '{wifi}', true) RETURNING id INTO c;
  INSERT INTO ids VALUES ('cafe', c);
  INSERT INTO public."Event" (title, slug, start_time, cafe_id, published_at)
  VALUES ('Compat', 'compat-event', now(), c, now());
END;
$$;

SELECT pg_temp.act_as('anon');
DO $$
DECLARE r record;
BEGIN
  SELECT * INTO r FROM public.get_closest_cafes(
    user_lat => 6.5, user_long => 3.4, search_term => 'Compat', max_results => 5,
    has_reward => true, amenity_ids => '{wifi}');
  PERFORM pg_temp.ok(r.id::text = pg_temp.id('cafe') AND r.distance_meters < 1, 'get_closest_cafes should find the café');
  -- Every key the app reads from a result
  PERFORM pg_temp.ok(to_jsonb(r) ?& ARRAY['id', 'name', 'address', 'image_url', 'description', 'phone_number', 'email',
    'social_media', 'amenities', 'rating', 'time_open', 'link', 'show_details', 'reward_code', 'latitude',
    'longitude', 'distance_meters', 'images_url'], 'get_closest_cafes lost a result column');
  PERFORM pg_temp.ok(EXISTS (
    SELECT 1 FROM public."Event" e JOIN public."Cafe" c ON c.id = e.cafe_id WHERE e.slug = 'compat-event'),
    'signed-out visitors should see an event and its café');
  -- Read at startup, before anyone signs in
  PERFORM pg_temp.ok((SELECT value IN ('true', 'false') FROM public.app_config WHERE key = 'ads_enabled'),
    'the app should be able to read ads_enabled');
END;
$$;
RESET ROLE;

SELECT pg_temp.act_as('user1');
DO $$
DECLARE v_me uuid := pg_temp.id('user1')::uuid; v_cafe bigint := pg_temp.id('cafe')::bigint; n bigint;
BEGIN
  INSERT INTO public."Profile" (id, onboarding_completed) VALUES (v_me, false);
  UPDATE public."Profile" SET onboarding_completed = true, onboarding_responses = '{"q": "a"}' WHERE id = v_me;
  GET DIAGNOSTICS n = ROW_COUNT;
  PERFORM pg_temp.ok(n = 1, 'a person should be able to update their profile');
  INSERT INTO public."SavedCafe" (user_id, cafe_id, created_at) VALUES (v_me, v_cafe, now());
  INSERT INTO public."Bookmark" (user_id, post_id, created_at) VALUES (v_me, gen_random_uuid(), now());
  -- The app saves its token at every start, so the second time must update the row.
  FOR i IN 1..2 LOOP
    INSERT INTO public.push_tokens AS t (user_id, token, platform, app_version, updated_at)
    VALUES (v_me, 'compat-token', 'android', '2.1.' || i, now())
    ON CONFLICT (user_id, token) DO UPDATE SET user_id = EXCLUDED.user_id, token = EXCLUDED.token,
      platform = EXCLUDED.platform, app_version = EXCLUDED.app_version, updated_at = EXCLUDED.updated_at;
  END LOOP;
  PERFORM pg_temp.ok((SELECT array_agg(app_version) = '{2.1.2}' FROM public.push_tokens), 'a push token should be saved once and kept up to date');
END;
$$;
RESET ROLE;

SELECT pg_temp.act_as('user2');
DO $$
BEGIN
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."SavedCafe" WHERE user_id::text = pg_temp.id('user1')), 'saved cafés leaked to someone else');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."Bookmark" WHERE user_id::text = pg_temp.id('user1')), 'bookmarks leaked to someone else');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."Profile" WHERE id::text = pg_temp.id('user1')), 'a profile leaked to someone else');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public.push_tokens), 'push tokens leaked to someone else');
END;
$$;
RESET ROLE;

-- The QR pages on the website stamp and redeem without a session.
SELECT pg_temp.act_as('anon');
SELECT public.add_reward_stamp(p_user_id => pg_temp.id('user1')::uuid, p_cafe_code => 'compat-code');
SELECT public.add_reward_stamp(p_user_id => pg_temp.id('user1')::uuid, p_cafe_code => 'compat-code');
RESET ROLE;

SELECT pg_temp.act_as('user1');
DO $$
DECLARE r record; v_reward uuid; n bigint;
BEGIN
  SELECT * INTO r FROM public."UserChainLoyalty" WHERE user_id::text = pg_temp.id('user1');
  -- 2.0.3 crashes on a null in any of these.
  PERFORM pg_temp.ok(r.punch_count = 0 AND r.reward_count = 1 AND r.created_at IS NOT NULL
    AND r.last_reset_at IS NOT NULL AND r.updated_at IS NOT NULL, 'two stamps should fill the card and give a reward');
  SELECT id INTO v_reward FROM public."Rewards"
  WHERE user_id::text = pg_temp.id('user1') AND chain_id::text = pg_temp.id('chain') AND status = 'issued';
  PERFORM public.redeem_reward(p_reward_id => v_reward, p_cafe_code => 'compat-code');
  PERFORM pg_temp.ok((SELECT status = 'redeemed' FROM public."Rewards" WHERE id = v_reward), 'the reward should be redeemed');

  DELETE FROM public."SavedCafe" WHERE user_id::text = pg_temp.id('user1') AND cafe_id::text = pg_temp.id('cafe');
  GET DIAGNOSTICS n = ROW_COUNT;
  PERFORM pg_temp.ok(n = 1, 'a person should be able to unsave a café');
  DELETE FROM public.push_tokens WHERE user_id::text = pg_temp.id('user1') AND token = 'compat-token';
  GET DIAGNOSTICS n = ROW_COUNT;
  PERFORM pg_temp.ok(n = 1, 'signing out should remove the push token');
END;
$$;
RESET ROLE;

-- A guest saves a café, then signs in to an account that already exists.
SELECT pg_temp.act_as('guest');
DO $$
BEGIN
  INSERT INTO public."SavedCafe" (user_id, cafe_id, created_at) VALUES (pg_temp.id('guest')::uuid, pg_temp.id('cafe')::bigint, now());
  PERFORM set_config('compat.secret', public.create_guest_merge_claim(), true);
END;
$$;
RESET ROLE;

SELECT pg_temp.act_as('user2');
DO $$
DECLARE r jsonb;
BEGIN
  r := public.merge_guest_data(old_user_id => pg_temp.id('guest')::uuid, merge_secret => current_setting('compat.secret')::uuid);
  PERFORM pg_temp.ok(r->'merged' = 'true', 'the guest''s data should move to their account');
  PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM public."SavedCafe" WHERE user_id::text = pg_temp.id('user2')), 'the guest''s saved café should move with them');
END;
$$;
RESET ROLE;

ROLLBACK;
