-- Undo a committed partner backfill. Run BEFORE the migration rollbacks.
-- Puts cafés back in the chain recorded in the audit log and removes the chains
-- the backfill made, unless a customer has started a stamp card there since.
BEGIN;
DELETE FROM public.partners p WHERE NOT EXISTS (SELECT 1 FROM public.partner_members m WHERE m.partner_id = p.id)
  AND NOT EXISTS (SELECT 1 FROM public.partner_invitations i WHERE i.partner_id = p.id)
  AND NOT EXISTS (SELECT 1 FROM public.cafe_change_requests r WHERE r.partner_id = p.id);

CREATE TEMP TABLE undo ON COMMIT DROP AS
SELECT c.id AS cafe_id, (l.old_data ->> 'chain_id')::uuid AS old_chain, c.chain_id AS new_chain
FROM public."AdminAuditLog" l JOIN public."Cafe" c ON c.id::text = l.record_id  -- other actions store uuids here
WHERE l.action = 'partner_backfill.chain'
  AND c.chain_id = (l.new_data ->> 'chain_id')::uuid
  AND NOT EXISTS (SELECT 1 FROM public.partners p WHERE p.chain_id = c.chain_id)
  AND NOT EXISTS (SELECT 1 FROM public."UserChainLoyalty" u WHERE u.chain_id = c.chain_id)
  AND NOT EXISTS (SELECT 1 FROM public."Rewards" r WHERE r.chain_id = c.chain_id);
UPDATE public."Cafe" c SET chain_id = u.old_chain FROM undo u WHERE c.id = u.cafe_id;
DELETE FROM public."Chains" ch USING undo u
WHERE ch.id = u.new_chain AND NOT EXISTS (SELECT 1 FROM public."Cafe" c WHERE c.chain_id = ch.id);
SELECT count(*) AS cafes_put_back FROM undo;
COMMIT;
