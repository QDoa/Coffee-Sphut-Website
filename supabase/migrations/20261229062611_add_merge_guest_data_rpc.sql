-- Merges anonymous guest user data into a registered user's account when
-- upgrading in place wasn't possible (for example, when signing in to an
-- existing account or when manual identity linking is disabled).
--
-- Ownership: while still signed in as the guest, the client calls
-- create_guest_merge_claim() and keeps the returned secret. After switching to
-- the registered account it passes that secret to merge_guest_data(), which
-- only merges when the secret matches a live claim for that guest. Knowing a
-- guest's user id alone is not enough to take their data.

-- Drop the earlier single-argument version if it was ever applied.
DROP FUNCTION IF EXISTS public.merge_guest_data(uuid);

CREATE TABLE IF NOT EXISTS public.guest_merge_claims (
  guest_user_id uuid PRIMARY KEY REFERENCES auth.users (id) ON DELETE CASCADE,
  secret uuid NOT NULL DEFAULT gen_random_uuid(),
  created_at timestamptz NOT NULL DEFAULT now()
);

-- Only the SECURITY DEFINER functions below touch this table.
ALTER TABLE public.guest_merge_claims ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.guest_merge_claims FROM PUBLIC;
REVOKE ALL ON TABLE public.guest_merge_claims FROM anon;
REVOKE ALL ON TABLE public.guest_merge_claims FROM authenticated;

-- Called by the anonymous guest before switching sessions. Returns a fresh
-- single-use secret that proves the caller owned this guest account.
CREATE OR REPLACE FUNCTION public.create_guest_merge_claim()
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_guest_id uuid := auth.uid();
  v_secret uuid := gen_random_uuid();
BEGIN
  IF v_guest_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM auth.users
    WHERE id = v_guest_id AND is_anonymous = true
  ) THEN
    RAISE EXCEPTION 'Only anonymous guest users can create a merge claim' USING ERRCODE = '42501';
  END IF;

  INSERT INTO public.guest_merge_claims (guest_user_id, secret, created_at)
  VALUES (v_guest_id, v_secret, now())
  ON CONFLICT (guest_user_id) DO UPDATE
  SET secret = EXCLUDED.secret,
      created_at = EXCLUDED.created_at;

  RETURN v_secret::text;
END;
$$;

REVOKE ALL ON FUNCTION public.create_guest_merge_claim() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.create_guest_merge_claim() FROM anon;
GRANT EXECUTE ON FUNCTION public.create_guest_merge_claim() TO authenticated;

CREATE OR REPLACE FUNCTION public.merge_guest_data(
  old_user_id uuid,
  merge_secret uuid
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = ''
AS $$
DECLARE
  v_new_user_id uuid := auth.uid();
  v_saved_cafes_moved integer := 0;
  v_bookmarks_moved integer := 0;
  v_loyalty_merged integer := 0;
  v_rewards_moved integer := 0;
  v_old_profile public."Profile"%ROWTYPE;
  v_loyalty record;
  v_threshold integer;
  v_existing_punch integer;
  v_existing_reward integer;
  v_total_punch integer;
  v_total_reward integer;
BEGIN
  IF v_new_user_id IS NULL THEN
    RAISE EXCEPTION 'Authentication required' USING ERRCODE = '42501';
  END IF;

  IF old_user_id IS NULL OR old_user_id = v_new_user_id THEN
    RETURN jsonb_build_object(
      'merged', false,
      'saved_cafes_moved', 0,
      'bookmarks_moved', 0,
      'loyalty_merged', 0,
      'rewards_moved', 0
    );
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM auth.users
    WHERE id = v_new_user_id AND is_anonymous = false
  ) THEN
    RAISE EXCEPTION 'Target account must be a registered user' USING ERRCODE = '42501';
  END IF;

  -- Consume the single-use claim. Without a matching secret the caller has not
  -- proven it owned the guest account, so nothing is merged. The delete rolls
  -- back with the rest of the transaction if a later step fails.
  DELETE FROM public.guest_merge_claims
  WHERE guest_user_id = old_user_id
    AND secret = merge_secret
    AND created_at > now() - interval '30 days';

  IF NOT FOUND OR NOT EXISTS (
    SELECT 1
    FROM auth.users
    WHERE id = old_user_id AND is_anonymous = true
  ) THEN
    RETURN jsonb_build_object(
      'merged', false,
      'reason', 'invalid_claim',
      'saved_cafes_moved', 0,
      'bookmarks_moved', 0,
      'loyalty_merged', 0,
      'rewards_moved', 0
    );
  END IF;

  -- 1. Move SavedCafe rows, skipping duplicates already saved by target user.
  INSERT INTO public."SavedCafe" (user_id, cafe_id, created_at)
  SELECT v_new_user_id, cafe_id, created_at
  FROM public."SavedCafe"
  WHERE user_id = old_user_id
  ON CONFLICT (user_id, cafe_id) DO NOTHING;

  GET DIAGNOSTICS v_saved_cafes_moved = ROW_COUNT;

  DELETE FROM public."SavedCafe"
  WHERE user_id = old_user_id;

  -- 2. Move Bookmark rows (articles & recipes), skipping duplicates.
  INSERT INTO public."Bookmark" (user_id, post_id, created_at)
  SELECT v_new_user_id, post_id, created_at
  FROM public."Bookmark"
  WHERE user_id = old_user_id
  ON CONFLICT (user_id, post_id) DO NOTHING;

  GET DIAGNOSTICS v_bookmarks_moved = ROW_COUNT;

  DELETE FROM public."Bookmark"
  WHERE user_id = old_user_id;

  -- 3. Merge loyalty stamps & rewards. Combined stamps wrap at the chain's
  -- loyalty threshold: every full card becomes one more reward.
  FOR v_loyalty IN
    SELECT id, chain_id, COALESCE(punch_count, 0) AS punch_count,
           COALESCE(reward_count, 0) AS reward_count, last_reset_at
    FROM public."UserChainLoyalty"
    WHERE user_id = old_user_id
  LOOP
    SELECT loyalty_threshold INTO v_threshold
    FROM public."Chains"
    WHERE id = v_loyalty.chain_id;

    SELECT COALESCE(punch_count, 0), COALESCE(reward_count, 0)
    INTO v_existing_punch, v_existing_reward
    FROM public."UserChainLoyalty"
    WHERE user_id = v_new_user_id AND chain_id = v_loyalty.chain_id
    FOR UPDATE;

    v_total_punch := COALESCE(v_existing_punch, 0) + v_loyalty.punch_count;
    v_total_reward := COALESCE(v_existing_reward, 0) + v_loyalty.reward_count;

    IF COALESCE(v_threshold, 0) > 0 THEN
      v_total_reward := v_total_reward + (v_total_punch / v_threshold);
      v_total_punch := v_total_punch % v_threshold;
    END IF;

    INSERT INTO public."UserChainLoyalty" (
      user_id, chain_id, punch_count, reward_count, last_reset_at, updated_at
    )
    VALUES (
      v_new_user_id,
      v_loyalty.chain_id,
      v_total_punch,
      v_total_reward,
      v_loyalty.last_reset_at,
      now()
    )
    ON CONFLICT (user_id, chain_id) DO UPDATE
    SET punch_count = EXCLUDED.punch_count,
        reward_count = EXCLUDED.reward_count,
        updated_at = now();

    v_loyalty_merged := v_loyalty_merged + 1;
  END LOOP;

  DELETE FROM public."UserChainLoyalty"
  WHERE user_id = old_user_id;

  UPDATE public."Rewards"
  SET user_id = v_new_user_id
  WHERE user_id = old_user_id;

  GET DIAGNOSTICS v_rewards_moved = ROW_COUNT;

  UPDATE public."RewardTransaction"
  SET user_id = v_new_user_id
  WHERE user_id = old_user_id;

  -- 4. Merge Profile onboarding_responses (existing account answers take
  -- precedence). Runs last so no child rows still point at the guest Profile
  -- when it is deleted.
  SELECT * INTO v_old_profile
  FROM public."Profile"
  WHERE id = old_user_id;

  IF FOUND THEN
    INSERT INTO public."Profile" (id, onboarding_completed, onboarding_responses)
    VALUES (
      v_new_user_id,
      COALESCE(v_old_profile.onboarding_completed, false),
      v_old_profile.onboarding_responses
    )
    ON CONFLICT (id) DO UPDATE
    SET onboarding_responses = CASE
          WHEN public."Profile".onboarding_responses IS NULL THEN EXCLUDED.onboarding_responses
          WHEN EXCLUDED.onboarding_responses IS NULL THEN public."Profile".onboarding_responses
          ELSE EXCLUDED.onboarding_responses || public."Profile".onboarding_responses
        END,
        onboarding_completed = public."Profile".onboarding_completed OR EXCLUDED.onboarding_completed;

    DELETE FROM public."Profile"
    WHERE id = old_user_id;
  END IF;

  RETURN jsonb_build_object(
    'merged', true,
    'saved_cafes_moved', v_saved_cafes_moved,
    'bookmarks_moved', v_bookmarks_moved,
    'loyalty_merged', v_loyalty_merged,
    'rewards_moved', v_rewards_moved
  );
END;
$$;

REVOKE ALL ON FUNCTION public.merge_guest_data(uuid, uuid) FROM PUBLIC;
REVOKE ALL ON FUNCTION public.merge_guest_data(uuid, uuid) FROM anon;
GRANT EXECUTE ON FUNCTION public.merge_guest_data(uuid, uuid) TO authenticated;
