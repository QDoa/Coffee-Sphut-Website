# Schema audit for partner portal v1

Production (`tcxenxliwzykhxzhlien`) and Dev (`mnlgxujbjbuuslaccjtx`), read-only, 30 December 2026, 16:15 (Saskatoon). Everything below is about production unless it says Dev. Row counts and follow-ups are in the Notion task "Audit current schema and old-branch partner tables".

## Old-branch objects

None in production: no `partner_*` tables or functions, and none of the seven old migrations is recorded. No clean-up migration is needed there. `redeem_reward` is the `main` version (`20261025000200`). `reward_available` doesn't exist; the website reads `Rewards.status` instead.

## Dev

- No old-branch objects either.
- It has the schema but no data: 0 cafés, 0 chains, 1 staff user. The backfill and the app smoke test need sample data first.
- It stops at `20261012000000`. Four earlier migrations have to go in before v1: `20261013000000_log_staff_login`, `20261025000000_repair_cafe_id_sequence`, `20261025000100_restore_loyalty_handlers` and `20261025000200_wire_reward_actions`. Stamping and redeeming by café code don't work on Dev until then.
- Its history has nothing this repository lacks, so `supabase db push` can run there.

## Data quality

- **`TEMP` holds 116 cafés** (117 until Coffee and Co got its own chain on 30 December). None has a stamp code, stamps, rewards or cards, so splitting it is safe.
- **69 cafés have no email or phone** (70 have no phone, 80 no email). Their claims always need a call (PRD O-5).
- **Two chains inside `TEMP`, confirmed 30 December 2026:** Nosta Coffee (103, 113, 114) is one business and Junior Cafe (145, 161) is one business. Each needs one shared chain when `TEMP` is split, giving 113 new chains for the 116 cafés. The backfill script does this, and `supabase/tests/partner-backfill.sql` checks it.
- **Captains Cafeteria's stamp threshold is 0 on purpose** (confirmed 30 December 2026). Don't "fix" it in a migration. It has no stamp code; if it gets one, stamping fails until the threshold is above 0.
- 116 cafés have no opening hours. Crumbs & Brew Cafe (162) has no map location. No café is missing a chain, and no stamp codes are duplicated.
- `redeemed_at` was filled in at issue time. Older redemptions may still carry their issue time; the real time is unknown.
- Amenities mix labels and ids (`Wi-Fi` and `wifi`). Edits only accept the ids.
- Four of the five galleries leave out the cover photo, and three have more than 8 photos. Those owners must trim to 8 when they edit photos.

## Tables

| Table | App | Website | Admin | v1 |
| --- | --- | --- | --- | --- |
| `Cafe` | reads | reads | edits | Keep |
| `Chains` | reads | – | edits | Add `is_placeholder` |
| `CafeImages` | reads | – | edits | Keep |
| `CafeMenu` | – | – | edits | Keep; empty, so no prices to import |
| `Rewards` | reads | reads, redeems by function | reads, voids | Add `redeemed_store`, fix `redeemed_at` |
| `RewardTransaction` | – | adds by function | – | Keep, add an index |
| `UserChainLoyalty` | reads | – | reads, adjusts | Keep |
| `SavedCafe` | edits | – | reads | Keep |
| `AdminAuditLog` | – | – | reads | Add `partner_id` |
| 19 old `partner_*` tables | – | – | – | Drop: never applied. The plan says 13; six were added later on the branch |

## Migration history

Updated 31 December 2026. These were in production but not in this repository, which made `supabase db push` refuse to run. They are now:

- `20261128065149_create_push_tokens_table`, copied from production's `supabase_migrations.schema_migrations`
- `20261229062611_add_merge_guest_data_rpc`, copied from the mobile repository. Keep the two copies the same
- `20261231070000_create_app_config_table`, new. The table was made by hand in production; where it already exists, the file only narrows the default grants and changes no value

`20261025000000_repair_cafe_id_sequence` still isn't recorded as applied in production. The sequence is healthy there (162, matching the highest id), so mark it as applied before the first push: `supabase migration repair --linked --status applied 20261025000000`.
