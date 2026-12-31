-- Fails when a new table or function breaks docs/database-conventions.md. Run
-- against a disposable database after applying the migrations:
-- psql "$LOCAL_DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/tests/database-conventions.sql
DO $$
DECLARE
  -- Tables from before the conventions. Never add to this list.
  v_legacy constant text[] := ARRAY[
    'AdminAuditLog', 'AdminUser', 'Author', 'Bookmark', 'Cafe', 'CafeImages', 'CafeMenu', 'Category',
    'Chains', 'Event', 'OnboardingQuestion', 'Post', 'PostCategory', 'Profile', 'Recipe', 'Rewards',
    'RewardTransaction', 'SavedCafe', 'UserChainLoyalty', 'Waitlist', 'app_config', 'push_tokens'];
  v_problems text;
BEGIN
  WITH own AS (  -- leaves out anything an extension such as PostGIS created
    SELECT c.oid, c.relname::text AS name, c.relkind, c.relrowsecurity, c.reloptions
    FROM pg_catalog.pg_class c
    WHERE c.relnamespace = 'public'::regnamespace AND c.relkind IN ('r', 'p', 'v')
      AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d
                      WHERE d.classid = 'pg_catalog.pg_class'::regclass AND d.objid = c.oid AND d.deptype = 'e')
  ), new_tables AS (
    SELECT * FROM own WHERE relkind IN ('r', 'p') AND name <> ALL (v_legacy)
  ), functions AS (
    SELECT p.oid, p.oid::regprocedure::text AS name, p.proname, p.prosecdef, p.proconfig
    FROM pg_catalog.pg_proc p
    WHERE p.pronamespace IN (SELECT oid FROM pg_catalog.pg_namespace WHERE nspname IN ('public', 'private'))
      AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_depend d
                      WHERE d.classid = 'pg_catalog.pg_proc'::regclass AND d.objid = p.oid AND d.deptype = 'e')
  ), problems AS (
    SELECT name || ': table names are snake_case' AS problem FROM new_tables WHERE name !~ '^[a-z][a-z0-9_]*$'
    UNION ALL
    SELECT t.name || '.' || a.attname || ': column names are snake_case'
    FROM new_tables t JOIN pg_catalog.pg_attribute a ON a.attrelid = t.oid AND a.attnum > 0 AND NOT a.attisdropped
    WHERE a.attname !~ '^[a-z][a-z0-9_]*$'
    UNION ALL
    SELECT name || ': needs created_at' FROM new_tables t
    WHERE NOT EXISTS (SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid = t.oid AND attname = 'created_at')
    UNION ALL
    SELECT name || ': updated_at needs the set_updated_at trigger' FROM new_tables t
    WHERE EXISTS (SELECT 1 FROM pg_catalog.pg_attribute WHERE attrelid = t.oid AND attname = 'updated_at')
      AND NOT EXISTS (SELECT 1 FROM pg_catalog.pg_trigger
                      WHERE tgrelid = t.oid AND tgfoid = 'public.set_updated_at()'::regprocedure)
    UNION ALL
    SELECT name || ': needs row-level security' FROM own WHERE relkind IN ('r', 'p') AND NOT relrowsecurity
    UNION ALL
    -- TRUNCATE ignores RLS and only ever comes from the default grants. app_config
    -- keeps its old shape, but its migration does revoke them.
    SELECT t.name || ': default grants to ' || r.name || ' were not revoked'
    FROM (SELECT oid, name FROM new_tables UNION ALL SELECT oid, name FROM own WHERE name = 'app_config') t
    CROSS JOIN (VALUES ('anon'), ('authenticated')) AS r (name)
    WHERE has_table_privilege(r.name, t.oid, 'TRUNCATE')
    UNION ALL
    SELECT name || ': views need security_invoker = true' FROM own
    WHERE relkind = 'v' AND NOT COALESCE(reloptions, '{}')
      && ARRAY['security_invoker=true', 'security_invoker=on', 'security_invoker=1']
    UNION ALL
    SELECT typname || ': use text with a CHECK, not an enum' FROM pg_catalog.pg_type
    WHERE typtype = 'e' AND typnamespace = 'public'::regnamespace
    UNION ALL
    SELECT name || ': function names are snake_case' FROM functions WHERE proname !~ '^[a-z][a-z0-9_]*$'
    UNION ALL
    SELECT name || ': SECURITY DEFINER needs SET search_path = ''''' FROM functions
    WHERE prosecdef AND NOT COALESCE(proconfig, '{}') @> ARRAY['search_path=""']
  )
  SELECT string_agg(problem, E'\n' ORDER BY problem) INTO v_problems FROM problems;
  IF v_problems IS NOT NULL THEN
    RAISE EXCEPTION E'Database conventions:\n%', v_problems;
  END IF;
END;
$$;
