-- Undo ..._partner_v1_change_requests.sql. DELETES edit history. Edits that
-- were already approved stay live on the cafés.
BEGIN;
DROP FUNCTION IF EXISTS public.submit_cafe_change(uuid, jsonb), public.withdraw_cafe_change(uuid),
  public.approve_cafe_change(uuid, text[], jsonb), public.reject_cafe_change(uuid, text),
  private.lock_change_for_review(uuid);
DROP TABLE IF EXISTS public.cafe_change_requests;
DROP FUNCTION IF EXISTS private.prepare_cafe_change(), private.check_cafe_changes(bigint, jsonb, jsonb),
  private.cafe_live_values(bigint);
COMMIT;
