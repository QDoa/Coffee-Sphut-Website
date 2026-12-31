-- Undo ..._partner_v1_photo_staging.sql. The empty private bucket stays: Supabase
-- buckets must be deleted through the dashboard or Storage API, never SQL.
BEGIN;
DROP POLICY IF EXISTS "Café team can upload staged photos" ON storage.objects;
DROP POLICY IF EXISTS "Café team and staff can view staged photos" ON storage.objects;
DROP POLICY IF EXISTS "Café team and staff can delete staged photos" ON storage.objects;
DROP FUNCTION IF EXISTS public.can_delete_staged_photo(text), public.can_access_staged_photo(text);
COMMIT;
