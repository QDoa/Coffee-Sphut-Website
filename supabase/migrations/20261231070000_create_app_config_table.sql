-- Settings the mobile app reads at startup (key -> value), such as ads_enabled.
-- The table was made by hand in production, so this records it for every other
-- database. Where it already exists, no value is overwritten; only the default
-- grants are narrowed to what the policies below allow.
-- No rollback: the table is older than this file and app 2.1 reads it.

BEGIN;

CREATE TABLE IF NOT EXISTS public.app_config (
  key text PRIMARY KEY,
  value jsonb NOT NULL,
  updated_at timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.app_config ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.app_config FROM anon, authenticated;
GRANT SELECT ON TABLE public.app_config TO anon, authenticated;
GRANT INSERT, UPDATE, DELETE ON TABLE public.app_config TO authenticated;  -- admins only, by policy

DROP POLICY IF EXISTS "app_config readable by anyone" ON public.app_config;
CREATE POLICY "app_config readable by anyone" ON public.app_config
  FOR SELECT TO anon, authenticated USING (true);
DROP POLICY IF EXISTS "app_config writable by admins" ON public.app_config;
CREATE POLICY "app_config writable by admins" ON public.app_config
  FOR ALL TO authenticated USING (public.is_admin()) WITH CHECK (public.is_admin());

INSERT INTO public.app_config (key, value) VALUES ('ads_enabled', 'false')
ON CONFLICT (key) DO NOTHING;

NOTIFY pgrst, 'reload schema';

COMMIT;
