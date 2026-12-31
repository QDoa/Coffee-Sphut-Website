-- Undo ..._rewards_redeemed_store.sql: restores redeem_reward() from
-- 20261025000200. Kept on purpose: "Rewards".redeemed_store (dropping it would
-- lose data) and the redeemed_at fix (the old function works with it).
BEGIN;
DROP TRIGGER IF EXISTS protect_redeemed_store ON public."Rewards";
DROP FUNCTION IF EXISTS private.protect_redeemed_store();

CREATE OR REPLACE FUNCTION public.redeem_reward(p_reward_id uuid, p_cafe_code text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_chain_id uuid;
  v_reward_id uuid;
BEGIN
  IF p_reward_id IS NULL OR NULLIF(btrim(p_cafe_code), '') IS NULL THEN
    RAISE EXCEPTION 'A reward and cafe code are required' USING ERRCODE = '22023';
  END IF;

  SELECT chain_id INTO v_chain_id
  FROM public."Cafe"
  WHERE reward_code = btrim(p_cafe_code);

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid cafe code' USING ERRCODE = '22023';
  END IF;

  -- Fires on_reward_redemeed -> handle_reward_redeemed. The conditional UPDATE
  -- also prevents simultaneous/repeated requests from consuming two credits.
  UPDATE public."Rewards"
  SET status = 'redeemed', redeemed_at = now()
  WHERE id = p_reward_id AND chain_id = v_chain_id AND status = 'issued'
  RETURNING id INTO v_reward_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Reward is unavailable at this cafe' USING ERRCODE = '22023';
  END IF;

  RETURN v_reward_id;
END;
$$;

NOTIFY pgrst, 'reload schema';
COMMIT;
