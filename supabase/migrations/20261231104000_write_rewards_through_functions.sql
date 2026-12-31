-- Stamps and rewards are written only by database functions: add_reward_stamp,
-- redeem_reward, admin_void_reward and merge_guest_data. The website and every
-- supported app version (2.0.3 and later) already work this way, so clients don't
-- need to write to these tables themselves. Reading is unchanged.

BEGIN;

DROP POLICY IF EXISTS "Enable insert for users based on user_id" ON public."RewardTransaction";
DROP POLICY IF EXISTS "Enable update access for all users" ON public."Rewards";
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public."RewardTransaction", public."Rewards" FROM anon, authenticated;

COMMIT;
