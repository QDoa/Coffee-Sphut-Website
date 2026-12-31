-- Undo ..._write_rewards_through_functions.sql: restores the earlier policies and
-- grants. Only for when stamping or redeeming breaks; a fix is better than leaving
-- this rolled back.
BEGIN;
GRANT INSERT, UPDATE, DELETE, TRUNCATE ON public."RewardTransaction", public."Rewards" TO anon, authenticated;
DROP POLICY IF EXISTS "Enable insert for users based on user_id" ON public."RewardTransaction";
CREATE POLICY "Enable insert for users based on user_id" ON public."RewardTransaction" FOR INSERT WITH CHECK (true);
DROP POLICY IF EXISTS "Enable update access for all users" ON public."Rewards";
CREATE POLICY "Enable update access for all users" ON public."Rewards" FOR UPDATE TO authenticated USING (true) WITH CHECK (true);
COMMIT;
