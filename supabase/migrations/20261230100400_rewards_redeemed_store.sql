-- Partner portal v1 (5/8): record which café redeemed a reward, and stop
-- issued rewards from looking redeemed.
--
-- Safe for installed app versions: redeem_reward keeps its signature, return
-- value and errors, and no app or website code reads redeemed_at.

BEGIN;

ALTER TABLE public."Rewards"
  ADD COLUMN IF NOT EXISTS redeemed_store bigint REFERENCES public."Cafe" (id);
COMMENT ON COLUMN public."Rewards".redeemed_store IS
  'Café that redeemed the reward. NULL on redeemed rows means it was redeemed before this was recorded.';
CREATE INDEX IF NOT EXISTS rewards_redeemed_store_idx
  ON public."Rewards" (redeemed_store, redeemed_at) WHERE status = 'redeemed';
CREATE INDEX IF NOT EXISTS reward_transaction_store_idx
  ON public."RewardTransaction" (store_id, created_at);

-- redeemed_at was NOT NULL DEFAULT now(), so it was filled in at issue time.
ALTER TABLE public."Rewards" ALTER COLUMN redeemed_at DROP DEFAULT;
ALTER TABLE public."Rewards" ALTER COLUMN redeemed_at DROP NOT NULL;
UPDATE public."Rewards" SET redeemed_at = NULL WHERE status <> 'redeemed' AND redeemed_at IS NOT NULL;

-- Same as 20261025000200 plus redeemed_store.
CREATE OR REPLACE FUNCTION public.redeem_reward(p_reward_id uuid, p_cafe_code text)
RETURNS uuid
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_cafe_id bigint;
  v_chain_id uuid;
  v_reward_id uuid;
BEGIN
  IF p_reward_id IS NULL OR NULLIF(btrim(p_cafe_code), '') IS NULL THEN
    RAISE EXCEPTION 'A reward and cafe code are required' USING ERRCODE = '22023';
  END IF;

  SELECT id, chain_id INTO v_cafe_id, v_chain_id
  FROM public."Cafe"
  WHERE reward_code = btrim(p_cafe_code);

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Invalid cafe code' USING ERRCODE = '22023';
  END IF;

  -- Fires on_reward_redemeed -> handle_reward_redeemed. The conditional UPDATE
  -- also prevents simultaneous/repeated requests from consuming two credits.
  UPDATE public."Rewards"
  SET status = 'redeemed', redeemed_at = now(), redeemed_store = v_cafe_id
  WHERE id = p_reward_id AND chain_id = v_chain_id AND status = 'issued'
  RETURNING id INTO v_reward_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Reward is unavailable at this cafe' USING ERRCODE = '22023';
  END IF;

  RETURN v_reward_id;
END;
$$;

-- Only redeem_reward() may set the redeeming café.
CREATE OR REPLACE FUNCTION private.protect_redeemed_store()
RETURNS trigger LANGUAGE plpgsql SET search_path = '' AS $$
BEGIN
  IF current_user IN ('anon', 'authenticated') THEN
    RAISE EXCEPTION 'redeemed_store is set by redeem_reward()' USING ERRCODE = '42501';
  END IF;
  RETURN NEW;
END;
$$;
CREATE OR REPLACE TRIGGER protect_redeemed_store
  BEFORE UPDATE ON public."Rewards"
  FOR EACH ROW WHEN (OLD.redeemed_store IS DISTINCT FROM NEW.redeemed_store)
  EXECUTE FUNCTION private.protect_redeemed_store();
REVOKE ALL ON FUNCTION private.protect_redeemed_store() FROM PUBLIC, anon, authenticated;

NOTIFY pgrst, 'reload schema';

COMMIT;
