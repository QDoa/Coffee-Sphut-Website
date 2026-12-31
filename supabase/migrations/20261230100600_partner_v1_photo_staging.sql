-- Partner portal v1 (7/8): private bucket for photos waiting for approval.
-- The media bucket is public and staff-only for uploads, so pending photos
-- cannot go there. Path: <cafe_id>/<uuid>.<jpg|jpeg|png|webp>

BEGIN;

INSERT INTO storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
VALUES ('partner-staging', 'partner-staging', false, 5242880, ARRAY['image/jpeg', 'image/png', 'image/webp'])
ON CONFLICT (id) DO UPDATE
SET public = EXCLUDED.public, file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

CREATE OR REPLACE FUNCTION public.can_access_staged_photo(p_name text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT CASE WHEN p_name ~ '^[0-9]{1,18}/[0-9a-f-]{36}\.(jpg|jpeg|png|webp)$'
    THEN public.can_access_cafe(split_part(p_name, '/', 1)::bigint) ELSE false END;
$$;

-- A photo in a pending edit is frozen, so it cannot be swapped between the
-- reviewer looking at it and approving it.
CREATE OR REPLACE FUNCTION public.can_delete_staged_photo(p_name text)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = '' AS $$
  SELECT public.can_access_staged_photo(p_name) AND NOT EXISTS (
    SELECT 1 FROM public.cafe_change_requests
    WHERE status = 'pending' AND changes -> 'photos' ? p_name);
$$;
REVOKE ALL ON FUNCTION public.can_access_staged_photo(text) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.can_delete_staged_photo(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.can_access_staged_photo(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.can_delete_staged_photo(text) TO authenticated;

-- No UPDATE policy: uploads never overwrite.
DROP POLICY IF EXISTS "Café team can upload staged photos" ON storage.objects;
CREATE POLICY "Café team can upload staged photos" ON storage.objects
  FOR INSERT TO authenticated
  WITH CHECK (bucket_id = 'partner-staging' AND public.can_access_staged_photo(name));
DROP POLICY IF EXISTS "Café team and staff can view staged photos" ON storage.objects;
CREATE POLICY "Café team and staff can view staged photos" ON storage.objects
  FOR SELECT TO authenticated
  USING (bucket_id = 'partner-staging' AND (public.can_access_staged_photo(name) OR public.is_staff()));
DROP POLICY IF EXISTS "Café team and staff can delete staged photos" ON storage.objects;
CREATE POLICY "Café team and staff can delete staged photos" ON storage.objects
  FOR DELETE TO authenticated
  USING (bucket_id = 'partner-staging' AND (public.can_delete_staged_photo(name) OR public.is_staff()));

COMMIT;
