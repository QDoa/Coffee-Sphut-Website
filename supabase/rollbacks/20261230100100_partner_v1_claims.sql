-- Undo ..._partner_v1_claims.sql. DELETES all claims and call notes.
BEGIN;
DROP FUNCTION IF EXISTS public.submit_cafe_claim(bigint, text, text, text, text, text, text, text),
  public.confirm_cafe_claim_email(uuid), public.approve_cafe_claim(uuid, text, boolean, boolean),
  public.reject_cafe_claim(uuid, text), public.withdraw_cafe_claim(uuid), public.my_cafe_claims();
DROP TABLE IF EXISTS public.cafe_claim_notes, public.cafe_claims;
DROP FUNCTION IF EXISTS private.phone_key(text), private.confirmed_email();
COMMIT;
