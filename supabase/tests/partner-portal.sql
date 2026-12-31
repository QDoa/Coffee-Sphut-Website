-- Partner portal access rules. Run against a disposable database after applying
-- the migrations:
-- psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/partner-portal.sql
-- Plain PostgreSQL assertions; all fixtures and helpers are rolled back.
BEGIN;
SET LOCAL row_security = on;
-- Supabase blocks every direct delete from storage. Lift that here, so the storage
-- checks below test our own policies.
SET LOCAL storage.allow_delete_query = 'true';

CREATE FUNCTION pg_temp.ok(condition boolean, message text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF condition IS DISTINCT FROM true THEN RAISE EXCEPTION 'Partner portal: %', message; END IF;
END;
$$;

CREATE TEMP TABLE ids (key text PRIMARY KEY, val text);
GRANT SELECT ON ids TO anon, authenticated, service_role;
CREATE FUNCTION pg_temp.id(k text) RETURNS text LANGUAGE sql STABLE AS $$ SELECT val FROM ids WHERE key = k $$;

-- Runs one statement as a person ('anon', 'service' or a key in ids) and
-- returns: 'rows:<n>' or 'error:<sqlstate>:<hint>'.
CREATE FUNCTION pg_temp.run(who text, stmt text) RETURNS text LANGUAGE plpgsql AS $$
DECLARE n bigint; h text;
BEGIN
  PERFORM set_config('request.jwt.claim.sub', CASE WHEN who IN ('anon', 'service') THEN '' ELSE pg_temp.id(who) END, true);
  EXECUTE 'SET LOCAL ROLE ' || CASE who WHEN 'anon' THEN 'anon' WHEN 'service' THEN 'service_role' ELSE 'authenticated' END;
  BEGIN
    EXECUTE stmt;
    GET DIAGNOSTICS n = ROW_COUNT;
    RESET ROLE;
    PERFORM set_config('request.jwt.claim.sub', '', true);
    RETURN 'rows:' || n;
  EXCEPTION WHEN raise_exception THEN RAISE;
  WHEN OTHERS THEN
    GET STACKED DIAGNOSTICS h = PG_EXCEPTION_HINT;
    RESET ROLE;
    PERFORM set_config('request.jwt.claim.sub', '', true);
    RETURN 'error:' || SQLSTATE || ':' || COALESCE(h, '');
  END;
END;
$$;
CREATE FUNCTION pg_temp.expect(who text, stmt text, wanted text, message text) RETURNS void LANGUAGE plpgsql AS $$
DECLARE got text := pg_temp.run(who, stmt);
BEGIN
  IF got NOT LIKE wanted THEN
    RAISE EXCEPTION 'Partner portal: % (as %: wanted %, got %)', message, who, wanted, got;
  END IF;
END;
$$;

-- ---------------------------------------------------------------------------
-- Fixtures: partners A (two cafés) and B (one), each with an owner and manager;
-- A also has a manager with no cafés. Plus staff, an app user and a parked café.
-- ---------------------------------------------------------------------------
DO $$
DECLARE k text; v uuid; c bigint;
BEGIN
  FOREACH k IN ARRAY ARRAY['a_owner', 'a_manager', 'a_nocafe', 'b_owner', 'b_manager', 'staff', 'staff2', 'app_user', 'invitee'] LOOP
    v := gen_random_uuid();
    INSERT INTO auth.users (id, email, email_confirmed_at, is_anonymous, raw_user_meta_data)
    VALUES (v, k || '@test.example', now(), false, jsonb_build_object('full_name', 'Name ' || k));
    INSERT INTO ids VALUES (k, v);
  END LOOP;
  INSERT INTO public."AdminUser" (user_id, role) VALUES (pg_temp.id('staff')::uuid, 'editor'), (pg_temp.id('staff2')::uuid, 'admin');

  FOREACH k IN ARRAY ARRAY['chain_a', 'chain_b', 'chain_temp'] LOOP
    INSERT INTO public."Chains" (name, loyalty_threshold, is_placeholder)
    VALUES (k, 2, k = 'chain_temp') RETURNING id INTO v;
    INSERT INTO ids VALUES (k, v);
  END LOOP;
  FOREACH k IN ARRAY ARRAY['a1', 'a2', 'b1', 'parked', 'parked2'] LOOP
    INSERT INTO public."Cafe" (name, chain_id, email, phone_number, reward_code, social_media, image_url, time_open)
    VALUES (k, pg_temp.id(CASE WHEN k LIKE 'a%' THEN 'chain_a' WHEN k LIKE 'b%' THEN 'chain_b' ELSE 'chain_temp' END)::uuid,
            k || '@cafe.example', '+234 803 000 00' || ascii(k) || length(k), CASE WHEN k NOT LIKE 'park%' THEN 'code-' || k END,
            '{"Facebook": "fb", "Instagram": "https://www.instagram.com/old/"}', 'https://x.example/cover.jpg',
            '{"Monday": {"open": "08:00", "close": "18:00"}}')
    RETURNING id INTO c;
    INSERT INTO ids VALUES (k, c);
  END LOOP;
  FOREACH k IN ARRAY ARRAY['a', 'b'] LOOP
    INSERT INTO public.partners (chain_id, display_name) VALUES (pg_temp.id('chain_' || k)::uuid, k) RETURNING id INTO v;
    INSERT INTO ids VALUES ('partner_' || k, v);
    INSERT INTO public.partner_members (partner_id, user_id, role) VALUES (v, pg_temp.id(k || '_owner')::uuid, 'owner');
    WITH m AS (INSERT INTO public.partner_members (partner_id, user_id, role)
      VALUES (v, pg_temp.id(k || '_manager')::uuid, 'manager') RETURNING id)
    INSERT INTO public.partner_member_cafes SELECT id, pg_temp.id(k || '1')::bigint FROM m;
  END LOOP;
  INSERT INTO public.partner_members (partner_id, user_id, role)
  VALUES (pg_temp.id('partner_a')::uuid, pg_temp.id('a_nocafe')::uuid, 'manager');
  INSERT INTO ids SELECT 'm_' || i.key, m.id FROM public.partner_members m JOIN ids i ON i.val = m.user_id::text;
END;
$$;

-- ---------------------------------------------------------------------------
-- 1. Nobody outside the team gets in, on any table
-- ---------------------------------------------------------------------------
DO $$
DECLARE t text; f text; who text;
BEGIN
  -- Give every table a row belonging to partner A.
  PERFORM pg_temp.expect('a_owner', format('INSERT INTO partner_invitations (partner_id, email, role, cafe_ids, token_hash) VALUES (%L, ''x@test.example'', ''manager'', ARRAY[%s]::bigint[], %L)',
    pg_temp.id('partner_a'), pg_temp.id('a1'), repeat('a', 64)), 'rows:1', 'owner can invite');
  PERFORM pg_temp.expect('a_owner', format('INSERT INTO partner_cafe_setup (cafe_id, details_checked_at) VALUES (%s, now())', pg_temp.id('a1')), 'rows:1', 'owner can tick a setup step');
  PERFORM pg_temp.expect('a_owner', format('INSERT INTO cafe_change_requests (cafe_id, changes) VALUES (%s, ''{"description": "new"}'')', pg_temp.id('a1')), 'rows:1', 'owner can start an edit');
  INSERT INTO ids SELECT 'edit_a', id FROM public.cafe_change_requests WHERE cafe_id = pg_temp.id('a1')::bigint;
  INSERT INTO public.cafe_claims (cafe_id, claimant_name, claimant_email, claimant_phone, claimant_role, contact_match, ip_hash)
  VALUES (pg_temp.id('a2')::bigint, 'n', 'n@test.example', '08030000000', 'owner', 'none', 'fixture');

  FOREACH who IN ARRAY ARRAY['b_owner', 'b_manager', 'app_user'] LOOP
    PERFORM pg_temp.expect(who, format('SELECT 1 FROM partners WHERE id = %L', pg_temp.id('partner_a')), 'rows:0', 'partners isolated');
    PERFORM pg_temp.expect(who, format('SELECT 1 FROM partner_members WHERE partner_id = %L', pg_temp.id('partner_a')), 'rows:0', 'team isolated');
    PERFORM pg_temp.expect(who, format('SELECT 1 FROM partner_member_cafes WHERE cafe_id = %s', pg_temp.id('a1')), 'rows:0', 'café access isolated');
    PERFORM pg_temp.expect(who, format('SELECT id FROM partner_invitations WHERE partner_id = %L', pg_temp.id('partner_a')), 'rows:0', 'invitations isolated');
    PERFORM pg_temp.expect(who, 'SELECT id FROM cafe_claims', 'rows:0', 'claims hidden');
    PERFORM pg_temp.expect(who, format('SELECT 1 FROM cafe_change_requests WHERE partner_id = %L', pg_temp.id('partner_a')), 'rows:0', 'edits isolated');
    PERFORM pg_temp.expect(who, format('SELECT 1 FROM partner_cafe_setup WHERE cafe_id = %s', pg_temp.id('a1')), 'rows:0', 'setup isolated');
    PERFORM pg_temp.expect(who, format('INSERT INTO cafe_change_requests (cafe_id, changes) VALUES (%s, ''{}'')', pg_temp.id('a1')), 'error:42501%', 'cannot edit another café');
    PERFORM pg_temp.expect(who, format('UPDATE cafe_change_requests SET note = ''x'' WHERE id = %L', pg_temp.id('edit_a')), 'rows:0', 'cannot change another draft');
    PERFORM pg_temp.expect(who, format('DELETE FROM cafe_change_requests WHERE id = %L', pg_temp.id('edit_a')), 'rows:0', 'cannot delete another draft');
    PERFORM pg_temp.expect(who, format('SELECT submit_cafe_change(%L)', pg_temp.id('edit_a')), 'error:P0002%', 'cannot send another draft');
    PERFORM pg_temp.expect(who, format('INSERT INTO partner_cafe_setup (cafe_id) VALUES (%s)', pg_temp.id('a2')), 'error:42501%', 'cannot set up another café');
    PERFORM pg_temp.expect(who, format('INSERT INTO partner_invitations (partner_id, email, role, token_hash) VALUES (%L, ''y@test.example'', ''owner'', %L)', pg_temp.id('partner_a'), repeat('b', 64)), 'error:42501%', 'cannot invite into another partner');
    PERFORM pg_temp.expect(who, format('DELETE FROM partner_invitations WHERE partner_id = %L', pg_temp.id('partner_a')), 'rows:0', 'cannot revoke another invitation');
    PERFORM pg_temp.expect(who, format('UPDATE partner_members SET role = ''owner'' WHERE partner_id = %L', pg_temp.id('partner_a')), 'rows:0', 'cannot change another team');
    PERFORM pg_temp.expect(who, format('DELETE FROM partner_members WHERE partner_id = %L', pg_temp.id('partner_a')), 'rows:0', 'cannot remove from another team');
    PERFORM pg_temp.expect(who, format('INSERT INTO partner_members (partner_id, user_id, role) VALUES (%L, %L, ''owner'')', pg_temp.id('partner_a'), pg_temp.id(who)), 'error:42501%', 'cannot add yourself');
    PERFORM pg_temp.expect(who, format('INSERT INTO partner_member_cafes (member_id, cafe_id) VALUES (%L, %s)', pg_temp.id('m_a_nocafe'), pg_temp.id('a1')), 'error:42501%', 'cannot grant café access elsewhere');
    PERFORM pg_temp.expect(who, format('UPDATE partners SET features = ''{"inventory": true}'' WHERE id = %L', pg_temp.id('partner_a')), 'error:42501%', 'cannot change features');
    PERFORM pg_temp.expect(who, format('SELECT set_partner_feature(%L, ''inventory'', true, ''r'')', pg_temp.id('partner_a')), 'error:42501%', 'cannot switch features');
    PERFORM pg_temp.expect(who, format('SELECT set_partner_emails(%L, false, false)', pg_temp.id('partner_a')), 'error:42501%', 'email settings isolated');
    PERFORM pg_temp.expect(who, format('SELECT * FROM partner_people(%L)', pg_temp.id('partner_a')), 'error:42501%', 'names isolated');
    PERFORM pg_temp.expect(who, format('SELECT * FROM partner_first_redemptions(%L)', pg_temp.id('partner_a')), 'rows:0', 'first redemptions isolated');
    PERFORM pg_temp.expect(who, 'SELECT 1 FROM cafe_claim_notes', 'rows:0', 'call notes hidden');
    PERFORM pg_temp.expect(who, 'SELECT * FROM my_cafe_claims()', 'rows:0', 'claims by other people hidden');
    PERFORM pg_temp.expect(who, format('SELECT partner_reward_summary(%L, ''2026-01-01'', ''2026-02-01'')', pg_temp.id('partner_a')), 'error:42501%', 'report isolated');
    PERFORM pg_temp.expect(who, format('SELECT * FROM partner_cafe_saves(%L)', pg_temp.id('partner_a')), 'rows:0', 'saves isolated');
    PERFORM pg_temp.expect(who, format('INSERT INTO storage.objects (bucket_id, name) VALUES (''partner-staging'', %L)', pg_temp.id('a1') || '/' || gen_random_uuid() || '.jpg'), 'error:42501%', 'cannot upload to another café');
  END LOOP;

  -- Another owner's café inside your own partner's report or team.
  PERFORM pg_temp.expect('b_owner', format('SELECT partner_reward_summary(%L, ''2026-01-01'', ''2026-02-01'', %s)', pg_temp.id('partner_b'), pg_temp.id('a1')), 'error:42501%', 'report rejects a foreign café id');
  PERFORM pg_temp.expect('b_owner', format('INSERT INTO partner_member_cafes (member_id, cafe_id) VALUES (%L, %s)', pg_temp.id('m_b_manager'), pg_temp.id('a1')), 'error:22023:cafe_not_in_partner', 'cannot assign a foreign café');
  PERFORM pg_temp.expect('b_owner', format('INSERT INTO partner_invitations (partner_id, email, role, cafe_ids, token_hash) VALUES (%L, ''z@test.example'', ''manager'', ARRAY[%s]::bigint[], %L)', pg_temp.id('partner_b'), pg_temp.id('a1'), repeat('c', 64)), 'error:22023:cafe_not_in_partner', 'cannot invite to a foreign café');

  -- Anonymous visitors: no partner tables, no partner functions.
  FOREACH t IN ARRAY ARRAY['partners', 'partner_members', 'partner_member_cafes', 'partner_invitations', 'partner_cafe_setup', 'cafe_claims', 'cafe_claim_notes', 'cafe_change_requests'] LOOP
    PERFORM pg_temp.expect('anon', format('SELECT 1 FROM %I', t), 'error:42501%', 'anonymous read of ' || t);
    PERFORM pg_temp.expect('anon', format('DELETE FROM %I', t), 'error:42501%', 'anonymous write to ' || t);
  END LOOP;
  FOR f IN SELECT p.oid::regprocedure::text FROM pg_proc p JOIN pg_namespace n ON n.oid = p.pronamespace
    WHERE n.nspname = 'private' OR (n.nspname = 'public' AND p.proname ~ 'partner|cafe_claim|cafe_change|access_cafe|staged_photo') LOOP
    PERFORM pg_temp.ok(NOT has_function_privilege('anon', f, 'EXECUTE'), 'anon can run ' || f);
    PERFORM pg_temp.ok(f NOT LIKE 'private.%' OR NOT has_function_privilege('authenticated', f, 'EXECUTE'), 'clients can run ' || f);
  END LOOP;
  PERFORM pg_temp.expect('a_owner', 'SELECT submit_cafe_claim(1, ''a'', ''a@b.co'', ''08030000000'', ''owner'', ''x'')', 'error:42501%', 'claims go through the server');
  PERFORM pg_temp.expect('a_owner', 'SELECT confirm_cafe_claim_email(gen_random_uuid())', 'error:42501%', 'email confirmation goes through the server');
END;
$$;

-- ---------------------------------------------------------------------------
-- 2. Roles inside a team
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  PERFORM pg_temp.expect('a_owner', 'SELECT 1 FROM partner_members', 'rows:3', 'owner sees the team');
  PERFORM pg_temp.expect('a_manager', 'SELECT 1 FROM cafe_change_requests', 'rows:1', 'manager sees edits for an assigned café');
  PERFORM pg_temp.expect('a_nocafe', 'SELECT 1 FROM cafe_change_requests', 'rows:0', 'manager without the café sees no edits');
  PERFORM pg_temp.expect('a_nocafe', format('SELECT partner_reward_summary(%L, ''2026-01-01'', ''2026-02-01'', %s)', pg_temp.id('partner_a'), pg_temp.id('a1')), 'error:42501%', 'manager without the café gets no report');
  PERFORM pg_temp.expect('a_manager', format('SELECT partner_reward_summary(%L, ''2026-01-01'', ''2026-02-01'', %s)', pg_temp.id('partner_a'), pg_temp.id('a2')), 'error:42501%', 'manager gets no report for an unassigned café');
  PERFORM pg_temp.expect('a_manager', format('SELECT * FROM partner_cafe_saves(%L)', pg_temp.id('partner_a')), 'rows:1', 'manager sees saves for the assigned café only');
  PERFORM pg_temp.expect('a_manager', format('INSERT INTO cafe_change_requests (cafe_id, changes) VALUES (%s, ''{}'')', pg_temp.id('a2')), 'error:42501%', 'manager cannot edit an unassigned café');
  PERFORM pg_temp.expect('a_manager', format('UPDATE partner_members SET role = ''owner'' WHERE id = %L', pg_temp.id('m_a_manager')), 'rows:0', 'manager cannot promote themselves');
  PERFORM pg_temp.expect('a_manager', format('INSERT INTO partner_member_cafes (member_id, cafe_id) VALUES (%L, %s)', pg_temp.id('m_a_manager'), pg_temp.id('a2')), 'error:42501%', 'manager cannot give themselves cafés');
  PERFORM pg_temp.expect('a_manager', 'SELECT id FROM partner_invitations', 'rows:0', 'manager cannot see invitations');
  PERFORM pg_temp.expect('a_owner', format('INSERT INTO partner_members (partner_id, user_id, role) VALUES (%L, %L, ''manager'')', pg_temp.id('partner_a'), pg_temp.id('app_user')), 'error:42501%', 'owner cannot add someone without an invitation');
  PERFORM pg_temp.expect('a_owner', 'SELECT token_hash FROM partner_invitations', 'error:42501%', 'token hashes cannot be read');
  PERFORM pg_temp.expect('a_owner', format('INSERT INTO partner_invitations (partner_id, email, role, token_hash, expires_at) VALUES (%L, ''q@test.example'', ''owner'', %L, ''2099-01-01'')', pg_temp.id('partner_a'), repeat('d', 64)), 'error:42501%', 'owner cannot extend the expiry');
  PERFORM pg_temp.expect('a_owner', format('SELECT set_partner_feature(%L, ''inventory'', true, ''please'')', pg_temp.id('partner_a')), 'error:42501%', 'owner cannot switch features on');
  PERFORM pg_temp.expect('staff', format('UPDATE partners SET features = ''{"inventory": true}'' WHERE id = %L', pg_temp.id('partner_a')), 'error:42501%', 'staff cannot skip the reason');
  PERFORM pg_temp.expect('staff', format('SELECT set_partner_feature(%L, ''inventory'', true, '' '')', pg_temp.id('partner_a')), 'error:22023:reason_required', 'a feature switch needs a reason');
  PERFORM pg_temp.expect('staff', format('SELECT set_partner_feature(%L, ''inventroy'', true, ''pilot'')', pg_temp.id('partner_a')), 'error:22023:unknown_feature', 'a misspelt feature is refused');
  PERFORM pg_temp.expect('staff', format('SELECT set_partner_feature(%L, ''inventory'', NULL, ''pilot'')', pg_temp.id('partner_a')), 'error:22023:unknown_feature', 'on or off is required');
  PERFORM pg_temp.expect('staff', 'SELECT set_partner_feature(gen_random_uuid(), ''inventory'', true, ''pilot'')', 'error:P0002%', 'unknown partner');
  PERFORM pg_temp.expect('service', format('UPDATE partners SET features = ''{"inventroy": true}'' WHERE id = %L', pg_temp.id('partner_a')), 'error:23514%', 'the table refuses it too');
  PERFORM pg_temp.expect('staff', format('SELECT set_partner_feature(%L, ''recipes'', false, ''already off'')', pg_temp.id('partner_a')), 'rows:1', 'switching off what is off');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE reason = 'already off'), 'no change, no log entry');
  PERFORM pg_temp.expect('staff', format('SELECT set_partner_feature(%L, ''inventory'', true, ''Founding partner pilot'')', pg_temp.id('partner_a')), 'rows:1', 'staff can switch features on');
  PERFORM pg_temp.ok((SELECT features = '{"inventory": true}' FROM public.partners WHERE id = pg_temp.id('partner_a')::uuid), 'only that feature changed');
  PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE action = 'partners.update' AND partner_id = pg_temp.id('partner_a')::uuid AND actor_id = pg_temp.id('staff')::uuid AND reason = 'Founding partner pilot'), 'feature change is logged with its reason');
  PERFORM pg_temp.expect('a_owner', format('SELECT 1 FROM partners WHERE id = %L AND features = ''{"inventory": true}''', pg_temp.id('partner_a')), 'rows:1', 'owner sees the feature');
  UPDATE public.partners SET display_name = 'a later' WHERE id = pg_temp.id('partner_a')::uuid;
  PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE 'display_name' = ANY (changed_fields) AND partner_id = pg_temp.id('partner_a')::uuid AND reason IS NULL), 'the reason does not leak into the next entry');

  -- Last owner
  PERFORM pg_temp.expect('a_owner', format('DELETE FROM partner_members WHERE id = %L', pg_temp.id('m_a_owner')), 'error:23514:last_owner', 'last owner cannot leave');
  PERFORM pg_temp.expect('a_owner', format('UPDATE partner_members SET role = ''manager'' WHERE id = %L', pg_temp.id('m_a_owner')), 'error:23514:last_owner', 'last owner cannot be downgraded');
  PERFORM pg_temp.expect('staff', format('DELETE FROM partner_members WHERE id = %L', pg_temp.id('m_a_owner')), 'error:23514:last_owner', 'staff cannot remove the last owner either');
  PERFORM pg_temp.expect('a_owner', format('UPDATE partner_members SET role = ''owner'' WHERE id = %L', pg_temp.id('m_a_nocafe')), 'rows:1', 'owner can promote');
  PERFORM pg_temp.expect('a_owner', format('DELETE FROM partner_members WHERE partner_id = %L AND role = ''owner''', pg_temp.id('partner_a')), 'error:23514:last_owner', 'removing every owner in one statement is blocked');
  PERFORM pg_temp.expect('a_owner', format('UPDATE partner_members SET role = ''manager'' WHERE id = %L', pg_temp.id('m_a_nocafe')), 'rows:1', 'owner can downgrade another owner');
END;
$$;

-- ---------------------------------------------------------------------------
-- 2b. Setup ticks, email settings, names and the change log
-- ---------------------------------------------------------------------------
DO $$
DECLARE a text := pg_temp.id('partner_a'); a1 text := pg_temp.id('a1');
BEGIN
  -- Who ticked each setup step
  PERFORM pg_temp.ok((SELECT details_checked_by = pg_temp.id('a_owner')::uuid AND counter_card_placed_by IS NULL FROM public.partner_cafe_setup WHERE cafe_id = a1::bigint), 'the first tick records the owner');
  PERFORM pg_temp.expect('a_manager', format('UPDATE partner_cafe_setup SET counter_card_placed_at = now() WHERE cafe_id = %s', a1), 'rows:1', 'manager ticks the second step');
  PERFORM pg_temp.ok((SELECT details_checked_by = pg_temp.id('a_owner')::uuid AND counter_card_placed_by = pg_temp.id('a_manager')::uuid FROM public.partner_cafe_setup WHERE cafe_id = a1::bigint), 'each step keeps its own person');
  PERFORM pg_temp.expect('a_manager', format('UPDATE partner_cafe_setup SET details_checked_by = %L WHERE cafe_id = %s', pg_temp.id('a_manager'), a1), 'error:42501%', 'nobody can write the person directly');
  PERFORM pg_temp.expect('a_manager', format('UPDATE partner_cafe_setup SET counter_card_placed_at = NULL WHERE cafe_id = %s', a1), 'rows:1', 'untick');
  PERFORM pg_temp.ok((SELECT counter_card_placed_by IS NULL FROM public.partner_cafe_setup WHERE cafe_id = a1::bigint), 'unticking clears the person');

  -- Email settings
  PERFORM pg_temp.expect('a_manager', format('SELECT set_partner_emails(%L, p_team_updates => false)', a), 'rows:1', 'own email settings');
  PERFORM pg_temp.ok((SELECT email_review_decisions AND NOT email_team_updates FROM public.partner_members WHERE id = pg_temp.id('m_a_manager')::uuid)
    AND (SELECT bool_and(email_team_updates) FROM public.partner_members WHERE id <> pg_temp.id('m_a_manager')::uuid), 'only your own row, and only what you passed');
  PERFORM pg_temp.expect('a_owner', format('UPDATE partner_members SET email_team_updates = false WHERE id = %L', pg_temp.id('m_a_manager')), 'error:42501%', 'an owner cannot change someone else''s emails');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE table_name = 'partner_members' AND 'email_team_updates' = ANY (changed_fields)), 'email settings are not partner history');

  -- Names and emails
  UPDATE auth.users SET raw_user_meta_data = '{"First Name": " Tunde ", "Last Name": "Bello", "full_name": "x"}' WHERE id = pg_temp.id('a_manager')::uuid;
  PERFORM pg_temp.expect('a_owner', format('SELECT 1 FROM partner_people(%L) WHERE is_member', a), 'rows:3', 'owner sees the team by name');
  PERFORM pg_temp.expect('a_owner', format('SELECT 1 FROM partner_people(%L) WHERE name = ''Tunde Bello'' AND email = ''a_manager@test.example''', a), 'rows:1', 'app name is used first');
  PERFORM pg_temp.expect('a_owner', format('SELECT 1 FROM partner_people(%L) WHERE name = ''Name a_owner''', a), 'rows:1', 'full_name is used otherwise');
  PERFORM pg_temp.expect('a_manager', format('SELECT 1 FROM partner_people(%L) WHERE name IS NOT NULL', a), 'rows:3', 'manager sees names');
  PERFORM pg_temp.expect('a_manager', format('SELECT 1 FROM partner_people(%L) WHERE email IS NOT NULL', a), 'rows:1', 'but only their own email');
  PERFORM pg_temp.expect('staff', format('SELECT 1 FROM partner_people(%L) WHERE email IS NOT NULL', a), 'rows:3', 'staff see emails');
  PERFORM pg_temp.ok(private.person_name(NULL) IS NULL AND private.person_name('{"First Name": "", "name": "N"}') = 'N', 'missing names');

  -- Change log: staff is an editor, staff2 an admin.
  INSERT INTO public."AdminAuditLog" (action, table_name, record_id) VALUES ('test.private', 'AdminUser', '1');
  PERFORM pg_temp.expect('staff', format('SELECT 1 FROM "AdminAuditLog" WHERE action = ''partners.update'' AND reason = ''Founding partner pilot'' AND partner_id = %L', a), 'rows:1', 'editor reads a partner''s change log');
  PERFORM pg_temp.expect('staff', 'SELECT 1 FROM "AdminAuditLog" WHERE partner_id IS NULL', 'rows:0', 'editor reads nothing else in the audit log');
  PERFORM pg_temp.expect('staff2', 'SELECT 1 FROM "AdminAuditLog" WHERE action = ''test.private''', 'rows:1', 'admin still reads everything');
  PERFORM pg_temp.expect('a_owner', 'SELECT 1 FROM "AdminAuditLog"', 'rows:0', 'partners read none of it');
  PERFORM pg_temp.expect('staff', 'DELETE FROM "AdminAuditLog"', 'error:42501%', 'the log stays append-only');
END;
$$;

-- Deleting an account must work even for a last owner.
SAVEPOINT account;
DELETE FROM auth.users WHERE id = pg_temp.id('b_owner')::uuid;
SELECT pg_temp.ok(NOT EXISTS (SELECT 1 FROM public.partner_members WHERE user_id = pg_temp.id('b_owner')::uuid), 'account deletion removes membership');
ROLLBACK TO account;

-- ---------------------------------------------------------------------------
-- 3. Partners never see customers' rows directly
-- ---------------------------------------------------------------------------
INSERT INTO public."SavedCafe" (user_id, cafe_id) VALUES (pg_temp.id('app_user')::uuid, pg_temp.id('a1')::bigint);
INSERT INTO public."RewardTransaction" (user_id, store_id) VALUES (pg_temp.id('app_user')::uuid, pg_temp.id('a1')::bigint);
SELECT pg_temp.expect('a_owner', 'SELECT 1 FROM "SavedCafe"', 'rows:0', 'saved cafés stay private');
SELECT pg_temp.expect('a_owner', 'SELECT 1 FROM "RewardTransaction"', 'rows:0', 'stamps stay private');
SELECT pg_temp.expect('a_owner', 'SELECT 1 FROM "AdminAuditLog"', 'rows:0', 'audit log stays private');

-- ---------------------------------------------------------------------------
-- 4. Edits: draft, send, conflict, approve
-- ---------------------------------------------------------------------------
DO $$
DECLARE e text := pg_temp.id('edit_a'); a1 text := pg_temp.id('a1'); photo text := pg_temp.id('a1') || '/' || gen_random_uuid() || '.jpg'; r jsonb;
BEGIN
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET status = ''approved'' WHERE id = %L', e), 'error:42501%', 'partner cannot set the status');
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET base_values = ''{}'' WHERE id = %L', e), 'error:42501%', 'partner cannot set the base');
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET changes = ''{"reward_code": "mine"}'' WHERE id = %L', e), 'error:22023:invalid_field', 'only listed fields can be edited');
  PERFORM pg_temp.expect('a_manager', format('UPDATE cafe_change_requests SET note = ''x'' WHERE id = %L', e), 'rows:0', 'only the author changes a draft');

  FOREACH r IN ARRAY ARRAY[
    jsonb_build_object('description', repeat('x', 501)), '{"instagram": "@handle"}', '{"link": "javascript:alert(1)"}',
    '{"amenities": ["pool"]}', '{"amenities": "wifi"}', '{"time_open": {"Monday": {"open": "8:00", "close": "18:00"}}}',
    '{"time_open": {"Funday": {"open": "08:00", "close": "18:00"}}}', '{"time_open": "x"}', '{"drink_prices": {"latte": 3000}}',
    '{"drink_prices": {"latte": 3000, "espresso": 2000, "tea": 1000}}', '{"drink_prices": {"latte": 0, "espresso": 2000, "americano": 1000}}',
    '{"photos": ["https://evil.example/x.jpg"]}', jsonb_build_object('photos', jsonb_build_array(pg_temp.id('b1') || '/x.jpg')),
    '{"photos": "x"}', '{"photos": ["https://x.example/cover.jpg", "https://x.example/cover.jpg"]}'
  ]::jsonb[] LOOP
    PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET changes = %L WHERE id = %L', r, e), 'rows:1', 'draft may be unfinished');
    PERFORM pg_temp.expect('a_owner', format('SELECT submit_cafe_change(%L)', e), 'error:22023:invalid_field', 'invalid value rejected: ' || r::text);
  END LOOP;
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET changes = ''{"email": "a1@cafe.example"}'' WHERE id = %L', e), 'rows:1', 'same value');
  PERFORM pg_temp.expect('a_owner', format('SELECT submit_cafe_change(%L)', e), 'error:22023:no_changes', 'an edit that changes nothing is not sent');

  PERFORM pg_temp.expect('a_owner', format('INSERT INTO storage.objects (bucket_id, name) VALUES (''partner-staging'', %L)', photo), 'rows:1', 'owner can upload');
  PERFORM pg_temp.expect('b_owner', format('SELECT 1 FROM storage.objects WHERE name = %L', photo), 'rows:0', 'staged photo is private');
  PERFORM pg_temp.expect('anon', format('SELECT 1 FROM storage.objects WHERE name = %L', photo), 'rows:0', 'staged photo is not public');

  r := jsonb_build_object('description', 'New words', 'phone_number', '+234 801 111 1111', 'instagram', 'https://www.instagram.com/new/',
    'time_open', '{"Friday": {"open": "07:30", "close": "02:00"}}'::jsonb, 'amenities', '["wifi"]'::jsonb,
    'drink_prices', '{"latte": 3500, "espresso": 2000, "americano": 2500}'::jsonb,
    'photos', jsonb_build_array(photo, 'https://x.example/cover.jpg'));
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET changes = %L WHERE id = %L', r, e), 'rows:1', 'draft saved');

  -- Live phone changes while the owner is editing.
  UPDATE public."Cafe" SET phone_number = '+234 900 000 0000' WHERE id = a1::bigint;
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET changes = %L WHERE id = %L', r, e), 'rows:1', 'autosave keeps the original base');
  PERFORM pg_temp.expect('a_owner', format('SELECT submit_cafe_change(%L)', e), 'error:22023:live_value_changed', 'conflict is caught on send');
  PERFORM pg_temp.expect('a_owner', format('SELECT submit_cafe_change(%L, ''{"phone_number": "stale"}'')', e), 'error:22023:live_value_changed', 'a stale acknowledgement does not count');
  PERFORM pg_temp.expect('a_owner', format('SELECT submit_cafe_change(%L, ''{"phone_number": "+234 900 000 0000"}'')', e), 'rows:1', 'owner keeps their value');
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET note = ''x'' WHERE id = %L', e), 'rows:0', 'a sent edit is frozen');
  PERFORM pg_temp.expect('a_owner', format('DELETE FROM storage.objects WHERE name = %L', photo), 'rows:0', 'a photo under review is frozen');
  PERFORM pg_temp.ok((SELECT description IS NULL FROM public."Cafe" WHERE id = a1::bigint), 'nothing is live before approval');

  -- One pending edit per café
  PERFORM pg_temp.expect('a_manager', format('INSERT INTO cafe_change_requests (cafe_id, changes) VALUES (%s, ''{"description": "m"}'')', a1), 'rows:1', 'a second draft is allowed');
  PERFORM pg_temp.expect('a_manager', format('SELECT submit_cafe_change(id) FROM cafe_change_requests WHERE status = ''draft'' AND cafe_id = %s', a1), 'error:22023:change_pending', 'a second pending edit is not');
  PERFORM pg_temp.expect('a_manager', format('SELECT withdraw_cafe_change(%L)', e), 'error:P0002%', 'a manager cannot withdraw the owner''s edit');

  -- Review
  PERFORM pg_temp.expect('a_owner', format('SELECT approve_cafe_change(%L)', e), 'error:42501%', 'partner cannot approve');
  INSERT INTO public.partner_members (partner_id, user_id, role) VALUES (pg_temp.id('partner_a')::uuid, pg_temp.id('staff2')::uuid, 'manager');
  PERFORM pg_temp.expect('staff2', format('SELECT approve_cafe_change(%L)', e), 'error:42501:self_review', 'staff in the team cannot approve');
  UPDATE public."Cafe" SET description = 'Staff wrote this' WHERE id = a1::bigint;
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_change(%L)', e), 'error:22023:live_value_changed', 'a change during review stops approval');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_change(%L, NULL, ''{"description": {"use": "live", "seen": "older"}}'')', e), 'error:22023:live_value_changed', 'a stale resolution stops approval');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_change(%L, NULL, ''{"description": {"use": "live", "seen": "Staff wrote this"}}'')', e), 'error:22023:photos_not_published', 'staged photos must be published first');
  PERFORM pg_temp.ok((SELECT phone_number = '+234 900 000 0000' FROM public."Cafe" WHERE id = a1::bigint), 'a failed approval changes nothing');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_change(%L, ARRAY[''https://p.supabase.co/storage/v1/object/public/media/cafes/n.jpg'', ''https://x.example/cover.jpg''], ''{"description": {"use": "live", "seen": "Staff wrote this"}}'')', e), 'rows:1', 'approval');
  PERFORM pg_temp.ok((SELECT description = 'Staff wrote this' AND phone_number = '+234 801 111 1111' AND amenities = ARRAY['wifi']
      AND social_media = '{"Facebook": "fb", "Instagram": "https://www.instagram.com/new/"}'
      AND time_open -> 'Friday' ->> 'close' = '02:00' AND image_url LIKE '%/n.jpg'
      AND name = 'a1' AND reward_code = 'code-a1' FROM public."Cafe" WHERE id = a1::bigint), 'approved values are live and other fields untouched');
  PERFORM pg_temp.ok((SELECT images_url = ARRAY['https://x.example/cover.jpg'] FROM public."CafeImages" WHERE cafe_id = a1::bigint), 'gallery is live');
  PERFORM pg_temp.expect('anon', format('SELECT 1 FROM cafe_drink_prices WHERE cafe_id = %s', a1), 'rows:3', 'prices are public');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_change(%L)', e), 'error:22023:already_decided', 'an edit is decided once');
  PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE action = 'cafe_change_requests.approved' AND record_id = e)
    AND EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE table_name = 'Cafe' AND record_id = a1 AND reason = 'Partner edit ' || e), 'approval is logged');

  -- Changing one price and dropping one keeps history.
  PERFORM pg_temp.expect('a_manager', format('UPDATE cafe_change_requests SET changes = ''{"drink_prices": {"latte": 4000, "espresso": 2000, "cappuccino": 3000}}'' WHERE status = ''draft'' AND cafe_id = %s', a1), 'rows:1', 'price draft');
  PERFORM pg_temp.expect('a_manager', format('SELECT submit_cafe_change(id) FROM cafe_change_requests WHERE status = ''draft'' AND cafe_id = %s', a1), 'rows:1', 'price edit sent');
  PERFORM pg_temp.expect('staff', 'SELECT approve_cafe_change(id) FROM cafe_change_requests WHERE status = ''pending''', 'rows:1', 'price edit approved');
  PERFORM pg_temp.ok((SELECT jsonb_object_agg(drink_type_id, price_ngn) = '{"latte": 4000, "espresso": 2000, "cappuccino": 3000}'
    FROM public.cafe_drink_prices WHERE cafe_id = a1::bigint AND superseded_at IS NULL)
    AND (SELECT count(*) = 5 FROM public.cafe_drink_prices WHERE cafe_id = a1::bigint), 'current prices updated, history kept');

  -- Reject and withdraw
  PERFORM pg_temp.expect('a_manager', format('INSERT INTO cafe_change_requests (cafe_id, changes) VALUES (%s, ''{"description": "again"}'')', a1), 'rows:1', 'draft');
  PERFORM pg_temp.expect('a_manager', format('SELECT submit_cafe_change(id) FROM cafe_change_requests WHERE status = ''draft'' AND cafe_id = %s', a1), 'rows:1', 'sent');
  PERFORM pg_temp.expect('staff', 'SELECT reject_cafe_change(id, '' '') FROM cafe_change_requests WHERE status = ''pending''', 'error:22023:reason_required', 'rejection needs a reason');
  PERFORM pg_temp.expect('a_owner', 'SELECT withdraw_cafe_change(id) FROM cafe_change_requests WHERE status = ''pending''', 'rows:1', 'owner can withdraw a manager''s edit');
  PERFORM pg_temp.ok((SELECT submitted_by = pg_temp.id('a_manager')::uuid AND withdrawn_by = pg_temp.id('a_owner')::uuid AND reviewer_id IS NULL
    FROM public.cafe_change_requests WHERE status = 'withdrawn'), 'the withdrawal records the owner, not the author');
  PERFORM pg_temp.expect('a_owner', format('UPDATE cafe_change_requests SET withdrawn_by = %L', pg_temp.id('a_manager')), 'error:42501%', 'nobody can write it directly');
END;
$$;

-- A café that moves away takes its access with it.
DO $$
BEGIN
  PERFORM pg_temp.expect('a_manager', format('INSERT INTO cafe_change_requests (cafe_id, changes) VALUES (%s, ''{"description": "late"}'')', pg_temp.id('a1')), 'rows:1', 'draft');
  PERFORM pg_temp.expect('a_manager', 'SELECT submit_cafe_change(id) FROM cafe_change_requests WHERE status = ''draft''', 'rows:1', 'sent');
  UPDATE public."Cafe" SET chain_id = pg_temp.id('chain_b')::uuid WHERE id = pg_temp.id('a1')::bigint;
  PERFORM pg_temp.expect('b_owner', 'SELECT 1 FROM cafe_change_requests', 'rows:0', 'new partner cannot read the old partner''s edits');
  PERFORM pg_temp.expect('a_manager', 'SELECT 1 FROM cafe_change_requests', 'rows:0', 'old manager loses access');
  PERFORM pg_temp.expect('staff', 'SELECT approve_cafe_change(id) FROM cafe_change_requests WHERE status = ''pending''', 'error:22023:cafe_not_in_partner', 'an edit from the old partner cannot go live');
  PERFORM pg_temp.expect('staff', 'SELECT reject_cafe_change(id, ''Café moved'') FROM cafe_change_requests WHERE status = ''pending''', 'rows:1', 'but can be rejected');
  UPDATE public."Cafe" SET chain_id = pg_temp.id('chain_a')::uuid WHERE id = pg_temp.id('a1')::bigint;
END;
$$;

-- ---------------------------------------------------------------------------
-- 5. Claims and invitations
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  claim text := 'SELECT submit_cafe_claim(%s, ''N'', %L, %L, ''owner'', %L)';
  parked text := pg_temp.id('parked'); parked2 text := pg_temp.id('parked2');
  c text; p text; h text := encode(sha256('tok-1'::bytea), 'hex'); i int;
BEGIN
  DELETE FROM public.cafe_claims;
  PERFORM pg_temp.expect('service', format(claim, pg_temp.id('a2'), 'n@test.example', '08030000000', 'ip1'), 'error:22023:cafe_already_claimed', 'a managed café cannot be claimed');
  PERFORM pg_temp.expect('service', format(claim, parked, 'PARKED@cafe.example ', '08030000000', 'ip1'), 'rows:1', 'claim sent');
  SELECT id, contact_match INTO c, p FROM public.cafe_claims WHERE cafe_id = parked::bigint;
  PERFORM pg_temp.ok(p = 'email', 'email match ignores case and spaces');
  PERFORM pg_temp.expect('service', format(claim, parked, 'other@test.example', '08030000000', 'ip2'), 'error:22023:claim_pending', 'one open claim per café');
  PERFORM pg_temp.ok(private.phone_key('0803 123 4567') = private.phone_key('+234-803-123-4567') AND private.phone_key('123') IS NULL, 'phone formats match');

  PERFORM pg_temp.expect('app_user', format('SELECT approve_cafe_claim(%L, %L)', c, h), 'error:42501%', 'only staff approve claims');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_claim(%L, %L)', c, h), 'error:22023:confirmation_required', 'an unconfirmed claim needs a call');
  PERFORM pg_temp.expect('service', format('SELECT confirm_cafe_claim_email(%L)', c), 'rows:1', 'email confirmed');
  UPDATE public.cafe_claims SET claimant_email = 'invitee@test.example' WHERE id = c::uuid;
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_claim(%L, %L)', c, h), 'rows:1', 'claim approved');
  PERFORM pg_temp.expect('staff', format('SELECT reject_cafe_claim(%L, ''no'')', c), 'error:22023:already_decided', 'a claim is decided once');

  -- The parked café got its own chain; the other parked café did not come along.
  SELECT pa.id INTO p FROM public.partners pa JOIN public."Cafe" ca ON ca.chain_id = pa.chain_id WHERE ca.id = parked::bigint;
  PERFORM pg_temp.ok(p IS NOT NULL AND (SELECT chain_id::text = pg_temp.id('chain_temp') FROM public."Cafe" WHERE id = parked2::bigint), 'only the claimed café is split out');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE COALESCE(new_data, old_data)::text ~ (h || '|invitee@test.example|08030000000') AND table_name = 'cafe_claims')
    AND NOT EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE COALESCE(new_data::text, '') || COALESCE(old_data::text, '') LIKE '%' || h || '%'), 'no token hash or claimant details in the audit log');
  PERFORM pg_temp.expect('staff', format('INSERT INTO partners (chain_id, display_name) VALUES (%L, ''x'')', pg_temp.id('chain_temp')), 'error:22023:placeholder_chain', 'a parking chain can never have a partner');

  -- Accepting
  PERFORM pg_temp.expect('app_user', 'SELECT accept_partner_invitation(''tok-1'')', 'error:42501:invitation_wrong_email', 'bound to the invited email');
  PERFORM pg_temp.expect('invitee', 'SELECT accept_partner_invitation(''nope'')', 'error:22023:invitation_invalid', 'unknown token');
  UPDATE auth.users SET email_confirmed_at = NULL WHERE id = pg_temp.id('invitee')::uuid;
  PERFORM pg_temp.expect('invitee', 'SELECT accept_partner_invitation(''tok-1'')', 'error:42501:invitation_wrong_email', 'email must be confirmed');
  UPDATE auth.users SET email_confirmed_at = now() WHERE id = pg_temp.id('invitee')::uuid;
  UPDATE public.partner_invitations SET expires_at = now() WHERE token_hash = h;
  PERFORM pg_temp.expect('invitee', 'SELECT accept_partner_invitation(''tok-1'')', 'error:22023:invitation_expired', 'expired');
  UPDATE public.partner_invitations SET expires_at = now() + interval '1 day' WHERE token_hash = h;
  PERFORM pg_temp.expect('invitee', 'SELECT accept_partner_invitation(''tok-1'')', 'rows:1', 'accepted');
  PERFORM pg_temp.expect('invitee', 'SELECT accept_partner_invitation(''tok-1'')', 'error:22023:invitation_used', 'single use');
  PERFORM pg_temp.expect('invitee', 'SELECT 1 FROM partners', 'rows:1', 'new owner sees exactly one partner');
  PERFORM pg_temp.expect('invitee', format('INSERT INTO cafe_change_requests (cafe_id) VALUES (%s)', parked2), 'error:42501%', 'and not the other parked café');

  -- Manager invitation carries its cafés.
  PERFORM pg_temp.expect('b_owner', format('INSERT INTO partner_invitations (partner_id, email, role, cafe_ids, token_hash) VALUES (%L, ''app_user@test.example'', ''manager'', ARRAY[%s]::bigint[], %L)', pg_temp.id('partner_b'), pg_temp.id('b1'), encode(sha256('tok-2'::bytea), 'hex')), 'rows:1', 'manager invited');
  PERFORM pg_temp.expect('app_user', 'SELECT accept_partner_invitation(''tok-2'')', 'rows:1', 'manager joined');
  PERFORM pg_temp.expect('app_user', format('SELECT * FROM partner_cafe_saves(%L)', pg_temp.id('partner_b')), 'rows:1', 'manager has the café');
  PERFORM pg_temp.expect('b_owner', format('DELETE FROM partner_members WHERE user_id = %L', pg_temp.id('app_user')), 'rows:1', 'owner removes the manager');
  PERFORM pg_temp.expect('app_user', 'SELECT 1 FROM partners', 'rows:0', 'access ends immediately');

  -- People who left keep their name on past edits, without an email.
  PERFORM pg_temp.ok((SELECT count(*) = 1 FROM public.partner_invitations WHERE partner_id = p::uuid AND invited_by = pg_temp.id('staff')::uuid), 'staff sent the owner invitation');
  PERFORM pg_temp.expect('invitee', format('SELECT 1 FROM partner_people(%L) WHERE user_id = %L AND name = ''Coffee Sphut'' AND email IS NULL AND NOT is_member', p, pg_temp.id('staff')), 'rows:1', 'reviewers are not named to partners');
  PERFORM pg_temp.expect('staff2', format('SELECT 1 FROM partner_people(%L) WHERE name = ''Name staff''', p), 'rows:1', 'but are to staff');
  DELETE FROM public.partner_members WHERE id = pg_temp.id('m_a_manager')::uuid;
  PERFORM pg_temp.expect('a_owner', format('SELECT 1 FROM partner_people(%L) WHERE name = ''Tunde Bello'' AND email IS NULL AND NOT is_member', pg_temp.id('partner_a')), 'rows:1', 'a former manager keeps a name in the history');
  -- So does whoever ticked a setup step, for people who can open that café.
  PERFORM set_config('request.jwt.claim.sub', pg_temp.id('app_user'), true);
  INSERT INTO public.partner_cafe_setup (cafe_id, details_checked_at) VALUES (pg_temp.id('a2')::bigint, now())
  ON CONFLICT (cafe_id) DO UPDATE SET details_checked_at = clock_timestamp();
  PERFORM set_config('request.jwt.claim.sub', '', true);
  PERFORM pg_temp.expect('a_owner', format('SELECT 1 FROM partner_people(%L) WHERE name = ''Name app_user'' AND email IS NULL AND NOT is_member', pg_temp.id('partner_a')), 'rows:1', 'whoever ticked a setup step keeps a name');
  PERFORM pg_temp.expect('a_nocafe', format('SELECT 1 FROM partner_people(%L) WHERE name = ''Name app_user''', pg_temp.id('partner_a')), 'rows:0', 'but not for a manager without that café');
  WITH m AS (INSERT INTO public.partner_members (partner_id, user_id, role) VALUES (pg_temp.id('partner_a')::uuid, pg_temp.id('a_manager')::uuid, 'manager') RETURNING id)
  INSERT INTO public.partner_member_cafes SELECT id, pg_temp.id('a1')::bigint FROM m;

  -- Call notes
  PERFORM pg_temp.expect('service', format(claim, parked2, 'app_user@test.example', '08030000000', 'ip3'), 'rows:1', 'claim sent');
  SELECT id INTO c FROM public.cafe_claims WHERE cafe_id = parked2::bigint;
  PERFORM pg_temp.expect('app_user', format('INSERT INTO cafe_claim_notes (claim_id, body) VALUES (%L, ''x'')', c), 'error:42501%', 'claimant cannot write notes');
  PERFORM pg_temp.expect('staff', format('INSERT INTO cafe_claim_notes (claim_id, body) VALUES (%L, ''Called +234 915 555 0100'')', c), 'rows:1', 'staff can add a call note');
  PERFORM pg_temp.expect('staff', format('INSERT INTO cafe_claim_notes (claim_id, body) VALUES (%L, '' '')', c), 'error:23514%', 'a note cannot be blank');
  PERFORM pg_temp.expect('staff', format('INSERT INTO cafe_claim_notes (claim_id, body, author_id) VALUES (%L, ''x'', %L)', c, pg_temp.id('staff2')), 'error:42501%', 'a note cannot be signed as someone else');
  PERFORM pg_temp.ok((SELECT author_id = pg_temp.id('staff')::uuid FROM public.cafe_claim_notes), 'the author is recorded');
  PERFORM pg_temp.expect('staff2', 'SELECT 1 FROM cafe_claim_notes', 'rows:1', 'the next reviewer sees it');
  PERFORM pg_temp.expect('app_user', 'SELECT 1 FROM cafe_claim_notes', 'rows:0', 'the claimant does not');
  PERFORM pg_temp.ok(EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE action = 'cafe_claim_notes.insert')
    AND NOT EXISTS (SELECT 1 FROM public."AdminAuditLog" WHERE new_data::text LIKE '%915 555 0100%'), 'the note is logged without its text');
  PERFORM pg_temp.expect('staff2', 'DELETE FROM cafe_claim_notes', 'rows:1', 'an admin can delete it');
  INSERT INTO public.cafe_claim_notes (claim_id, author_id, body) VALUES (c::uuid, pg_temp.id('staff2')::uuid, 'by staff2');
  PERFORM pg_temp.expect('staff', 'DELETE FROM cafe_claim_notes', 'rows:0', 'an editor cannot delete someone else''s');

  -- The claimant's own claim
  PERFORM pg_temp.expect('app_user', format('SELECT 1 FROM my_cafe_claims() WHERE id = %L AND cafe_name = ''parked2'' AND status = ''pending''', c), 'rows:1', 'claimant sees their claim');
  PERFORM pg_temp.expect('b_owner', format('SELECT withdraw_cafe_claim(%L)', c), 'error:P0002:not_open', 'someone else cannot withdraw it');
  UPDATE auth.users SET email_confirmed_at = NULL WHERE id = pg_temp.id('app_user')::uuid;
  PERFORM pg_temp.expect('app_user', 'SELECT * FROM my_cafe_claims()', 'rows:0', 'an unconfirmed email shows nothing');
  PERFORM pg_temp.expect('app_user', format('SELECT withdraw_cafe_claim(%L)', c), 'error:P0002:not_open', 'and withdraws nothing');
  UPDATE auth.users SET email_confirmed_at = now() WHERE id = pg_temp.id('app_user')::uuid;
  PERFORM pg_temp.expect('app_user', format('SELECT withdraw_cafe_claim(%L)', c), 'rows:1', 'claimant withdraws');
  PERFORM pg_temp.expect('app_user', format('SELECT withdraw_cafe_claim(%L)', c), 'error:P0002:not_open', 'once');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_claim(%L, %L, true)', c, repeat('f', 64)), 'error:22023:already_decided', 'a withdrawn claim cannot be approved');
  PERFORM pg_temp.expect('service', format('SELECT confirm_cafe_claim_email(%L)', c), 'rows:1', 'a late email link');
  PERFORM pg_temp.ok((SELECT status = 'withdrawn' FROM public.cafe_claims WHERE id = c::uuid), 'does not reopen it');
  PERFORM pg_temp.expect('service', format(claim, parked2, 'other@test.example', '08030000000', 'ip4'), 'rows:1', 'the café can be claimed again');
  DELETE FROM public.cafe_claims WHERE cafe_id = parked2::bigint;
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public.cafe_claim_notes), 'notes go with the claim');

  -- Whole-chain confirmation and rate limit
  FOR i IN 1..5 LOOP
    INSERT INTO public.cafe_claims (cafe_id, claimant_name, claimant_email, claimant_phone, claimant_role, contact_match, ip_hash, status, reason)
    VALUES (parked2::bigint, 'n', 'n@test.example', '08030000000', 'owner', 'none', 'busy', 'rejected', 'r');
  END LOOP;
  PERFORM pg_temp.expect('service', format(claim, parked2, 'n@test.example', '08030000000', 'busy'), 'error:22023:claim_rate_limited', 'five claims an hour per IP');
END;
$$;
-- Claiming one café of a real chain needs the whole-chain confirmation.
DO $$
DECLARE v_chain uuid; v_cafe bigint; v_cafe2 bigint; v_claim uuid; v_claim2 uuid; v_partner uuid;
  approve constant text := 'SELECT approve_cafe_claim(%L, %L, true, true)';
BEGIN
  INSERT INTO public."Chains" (name) VALUES ('chain_c') RETURNING id INTO v_chain;
  INSERT INTO public."Cafe" (name, chain_id) VALUES ('c1', v_chain) RETURNING id INTO v_cafe;
  INSERT INTO public."Cafe" (name, chain_id) VALUES ('c2', v_chain) RETURNING id INTO v_cafe2;
  INSERT INTO public.cafe_claims (cafe_id, claimant_name, claimant_email, claimant_phone, claimant_role, contact_match, ip_hash)
  VALUES (v_cafe, 'n', 'c@test.example', '08030000000', 'owner', 'none', 'c') RETURNING id INTO v_claim;
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_claim(%L, %L, true)', v_claim, repeat('e', 64)), 'error:22023:chain_confirmation_required', 'chain confirmation');
  PERFORM pg_temp.expect('staff', format('SELECT approve_cafe_claim(%L, %L, true, true)', v_claim, repeat('e', 64)), 'rows:1', 'approved for the chain');

  -- One owner per chain: a claim on its other café can't bring in a second one.
  INSERT INTO public.cafe_claims (cafe_id, claimant_name, claimant_email, claimant_phone, claimant_role, contact_match, ip_hash)
  VALUES (v_cafe2, 'n', 'd@test.example', '08030000000', 'owner', 'none', 'd') RETURNING id INTO v_claim2;
  PERFORM pg_temp.expect('staff', format(approve, v_claim2, repeat('d', 64)), 'error:22023:cafe_already_claimed', 'someone else is already invited');
  PERFORM pg_temp.ok((SELECT status = 'pending' FROM public.cafe_claims WHERE id = v_claim2), 'the refused claim stays open');
  UPDATE public.cafe_claims SET claimant_email = 'c@test.example' WHERE id = v_claim2;
  PERFORM pg_temp.expect('staff', format(approve, v_claim2, repeat('d', 64)), 'rows:1', 'the same person may claim both cafés');
  SELECT id INTO v_partner FROM public.partners WHERE chain_id = v_chain;
  PERFORM pg_temp.ok((SELECT count(*) = 1 FROM public.partner_invitations WHERE partner_id = v_partner), 'with one invitation');
  UPDATE public.cafe_claims SET status = 'pending', claimant_email = 'd@test.example' WHERE id = v_claim2;
  UPDATE public.partner_invitations SET expires_at = now() WHERE partner_id = v_partner;
  PERFORM pg_temp.expect('staff', format(approve, v_claim2, repeat('c', 64)), 'rows:1', 'an expired invitation holds nobody up');

  -- Claims sent before the owner joined, and one by a current manager.
  UPDATE public.cafe_claims SET status = 'pending' WHERE id = v_claim2;
  INSERT INTO public.partner_members (partner_id, user_id, role) VALUES (v_partner, pg_temp.id('app_user')::uuid, 'manager');
  UPDATE public.cafe_claims SET claimant_email = 'app_user@test.example' WHERE id = v_claim2;
  DELETE FROM public.partner_invitations WHERE partner_id = v_partner;
  PERFORM pg_temp.expect('staff', format(approve, v_claim2, repeat('b', 64)), 'error:22023:already_member', 'an invitation they could never accept is not sent');
  UPDATE public.partner_members SET role = 'owner' WHERE partner_id = v_partner;
  UPDATE public.cafe_claims SET claimant_email = 'd@test.example' WHERE id = v_claim2;
  PERFORM pg_temp.expect('staff', format(approve, v_claim2, repeat('b', 64)), 'error:22023:cafe_already_claimed', 'the chain has an owner by now');
  PERFORM pg_temp.ok(NOT EXISTS (SELECT 1 FROM public.partner_invitations WHERE partner_id = v_partner), 'and no invitation is left behind');
END;
$$;

-- ---------------------------------------------------------------------------
-- 6. Rewards and the report
-- ---------------------------------------------------------------------------
DO $$
DECLARE u uuid := pg_temp.id('app_user')::uuid; v_reward uuid; r jsonb; a uuid := pg_temp.id('partner_a')::uuid;
BEGIN
  DELETE FROM public."RewardTransaction" WHERE user_id = u;
  DELETE FROM public."UserChainLoyalty" WHERE user_id = u;
  PERFORM pg_temp.expect('anon', format('SELECT add_reward_stamp(%L, ''code-a1''), add_reward_stamp(%L, ''code-a1'')', u, u), 'rows:1', 'stamping still works anonymously');
  SELECT id INTO STRICT v_reward FROM public."Rewards" WHERE user_id = u;
  PERFORM pg_temp.ok((SELECT redeemed_at IS NULL FROM public."Rewards" WHERE id = v_reward), 'an issued reward has no redeemed_at');
  PERFORM pg_temp.expect('b_owner', format('UPDATE "Rewards" SET redeemed_store = %s WHERE id = %L', pg_temp.id('b1'), v_reward), 'error:42501%', 'clients cannot credit a café');
  PERFORM pg_temp.expect('anon', format('SELECT redeem_reward(%L, ''code-a2'')', v_reward), 'rows:1', 'redeeming at a sibling café');
  PERFORM pg_temp.ok((SELECT redeemed_store = pg_temp.id('a2')::bigint AND redeemed_at = now() FROM public."Rewards" WHERE id = v_reward), 'the redeeming café is recorded, not the earning one');

  -- Lagos is UTC+1: 23:30 UTC on Sunday 4 Jan is Monday 5 Jan there.
  UPDATE public."RewardTransaction" SET created_at = '2026-01-04 23:30+00' WHERE user_id = u;
  UPDATE public."Rewards" SET redeemed_at = '2026-01-04 22:30+00' WHERE id = v_reward;
  INSERT INTO public."Rewards" (user_id, chain_id, earned_store, status, redeemed_at)
  VALUES (pg_temp.id('invitee')::uuid, pg_temp.id('chain_a')::uuid, pg_temp.id('a1')::bigint, 'redeemed', '2026-01-06 12:00+00');

  PERFORM set_config('request.jwt.claim.sub', pg_temp.id('a_owner'), true);
  r := public.partner_reward_summary(a, '2026-01-04', '2026-01-06');
  PERFORM pg_temp.ok(r - 'weeks' = '{"stamps": 2, "redemptions": 2, "redemptions_unknown_cafe": 1, "customers": 2}', 'owner totals: ' || r::text);
  PERFORM pg_temp.ok(r -> 'weeks' = '[{"week_start": "2025-12-29", "stamps": 0, "redemptions": 1}, {"week_start": "2026-01-05", "stamps": 2, "redemptions": 1}]', 'Lagos weeks: ' || (r ->> 'weeks'));
  r := public.partner_reward_summary(a, '2026-01-04', '2026-01-04');
  PERFORM pg_temp.ok((r ->> 'stamps')::int = 0 AND (r ->> 'redemptions')::int = 1, 'the last day ends at Lagos midnight: ' || r::text);
  PERFORM pg_temp.ok((SELECT jsonb_object_agg(cafe_id, first_redeemed_at IS NOT NULL) FROM public.partner_first_redemptions(a))
    = jsonb_build_object(pg_temp.id('a1'), false, pg_temp.id('a2'), true), 'first redemption counts where it was redeemed, never where it is unknown');
  r := public.partner_reward_summary(a, '2026-01-01', '2026-01-31', pg_temp.id('a1')::bigint);
  PERFORM pg_temp.ok((r ->> 'stamps')::int = 2 AND (r ->> 'redemptions')::int = 0, 'one café never includes unknown redemptions: ' || r::text);
  PERFORM set_config('request.jwt.claim.sub', pg_temp.id('a_manager'), true);
  PERFORM pg_temp.ok((SELECT count(*) = 1 FROM public.partner_first_redemptions(a)), 'a manager gets assigned cafés only');
  r := public.partner_reward_summary(a, '2026-01-01', '2026-01-31');
  PERFORM pg_temp.ok((r ->> 'stamps')::int = 2 AND (r ->> 'redemptions')::int = 0, 'a manager''s total covers assigned cafés only: ' || r::text);
  PERFORM set_config('request.jwt.claim.sub', '', true);

  -- What installed apps read must still work for signed-out and signed-in users.
  PERFORM pg_temp.expect('anon', 'SELECT * FROM get_closest_cafes(6.45, 3.4, '''', 5)', 'rows:%', 'get_closest_cafes works');
  PERFORM pg_temp.expect('app_user', 'SELECT "Cafe".id, loyalty_threshold FROM "Cafe" JOIN "Chains" ON "Chains".id = chain_id LIMIT 1', 'rows:1', 'direct café and chain reads work');
  PERFORM pg_temp.expect('app_user', format('SELECT id, chain_id FROM "Rewards" WHERE user_id = %L', u), 'rows:1', 'reward reads work');
END;
$$;

ROLLBACK;
\echo 'Partner portal access rules: all passed'
