# Partner portal v1: database rollout and rollback

The portal isn't built yet and nothing on the site or app reads the new tables, so the database can ship, or roll back, on its own.

## Order

1. **Staging.** Apply the migrations to Dev.
2. Check that CI passes. It runs every file in `supabase/tests/` on a new database, rolls the v1 migrations back and applies them again. To do the same on your machine, run `supabase db reset`, then `supabase/scripts/test-database.sh`. Never run the tests on staging or production.
3. Backfill staging: `DATABASE_URL=… supabase/scripts/partner-backfill.sh`, read the report, then add `--commit`.
4. Smoke-test the current app and the site against staging: map and search, café page, stamp, redeem, saved cafés, admin café edit. `supabase/tests/app-compatibility.sql` covers what 2.0.3 needs.
5. **Production**, early morning Lagos time. Follow the steps below.

## Production steps

Keep `--linked` on every command: newer versions of the Supabase CLI use the local database without it.

1. Run `supabase migration list --linked` and check that it shows production.
2. Take a [backup](#backup).
3. Record the migration production doesn't need (see [schema-audit.md](schema-audit.md)): `supabase migration repair --linked --status applied 20261025000000`
4. Preview: `supabase db push --linked --include-all --dry-run`. It should list nine files and nothing else: `20261230100000` to `20261230100700`, and `20261231070000`.
5. Apply: `supabase db push --linked --include-all`
6. Preview the backfill: `DATABASE_URL=… supabase/scripts/partner-backfill.sh`. Read the report, then run it again with `--commit`.
7. Check that the app's map and search load, then stamp and redeem once at a real café.

`--include-all` is needed because `20261231104000_write_rewards_through_functions` was released on its own on 31 December 2026, ahead of these earlier-dated files. Without it, `db push` stops.

## Backup

Take one just before production: `supabase db dump --linked -f schema.sql` and `supabase db dump --linked --data-only -f data.sql`. Confirm both files are complete and note in the release whether the Supabase plan includes point-in-time recovery. To restore, load `schema.sql` then `data.sql` into a new project and check it before switching over.

## When to roll back

Within 15 minutes of any of these after the change:

- stamping or redeeming fails for a valid code
- `get_closest_cafes` errors or returns no cafés
- the app's error rate in PostHog is clearly above the day before

## How

| Situation | Do this |
| --- | --- |
| Partners see something they shouldn't | Run `rollbacks/20261230100500_partner_v1_rls.sql`. It closes the partner tables to clients and deletes nothing. For the report and name functions, also run `…100700…` |
| Redeeming is broken | Run `rollbacks/20261230100400_rewards_redeemed_store.sql` on its own |
| Undo everything | `rollbacks/partner_v1_backfill.sql`, then the numbered files **newest first** |

After running numbered rollbacks, record it: `supabase migration repair --linked --status reverted <version>`.

A full rollback **deletes** partners, teams, invitations, claims, edits and drink prices, so export them first once real partners exist. It keeps `Rewards.redeemed_store`, the `redeemed_at` fix, `Chains.is_placeholder` and `AdminAuditLog.partner_id`, which the old code ignores. The backfill undo leaves alone any café whose partner has a team, invitation or edit, or whose new chain has stamp cards.

The website rolls back separately with Vercel Instant Rollback.
