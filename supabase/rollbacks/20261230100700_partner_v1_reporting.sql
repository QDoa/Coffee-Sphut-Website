-- Undo ..._partner_v1_reporting.sql. No data is affected.
BEGIN;
DROP FUNCTION IF EXISTS public.partner_reward_summary(uuid, date, date, bigint), public.partner_cafe_saves(uuid),
  public.partner_first_redemptions(uuid), public.partner_people(uuid), private.person_name(jsonb);
COMMIT;
