# Database conventions

For everything created from December 2026 on, by the website or the mobile app: they share one database. Older tables keep their names.

`supabase/tests/database-conventions.sql` checks most of these rules, and `supabase/tests/app-compatibility.sql` checks that installed apps still work. CI runs both, and every other database test, on each pull request. When the app or site starts using something new, add it to `app-compatibility.sql`.

## Naming

- **New tables:** `snake_case`, plural (`partners`, `cafe_claims`). A table with exactly one row per parent may be singular (`partner_cafe_setup`). Columns are lowercase `snake_case`.
- **Legacy tables** (`"Cafe"`, `"RewardTransaction"`, …) keep their names, and so do their columns. New columns on them are `snake_case`. See [Compatibility](#compatibility) before changing one.
- **Functions:** `snake_case`. Actions are verbs (`approve_cafe_claim`), yes/no checks start with `is_` or `can_`, and read-only lookups may be nouns (`partner_reward_summary`). Arguments start with `p_`. Trigger functions and internal helpers go in the `private` schema, which the API does not expose.
- **Migrations:** `YYYYMMDDHHMMSS_what_it_does.sql`, one topic each, safe to run twice, with a rollback of the same name in `supabase/rollbacks/`.

## Tables

- `created_at` on every table; `updated_at` (with the `set_updated_at` trigger) wherever rows are edited. Rows that are only ever closed can record that instead (`cafe_drink_prices.superseded_at`).
- Fixed sets of values are `text` with a `CHECK`, not Postgres enums.
- Money is whole naira in an `integer` column ending in `_ngn`.

## Access

Supabase's default privileges here **grant every new public table and function to `anon` and `authenticated`**. So each migration must:

1. `ENABLE ROW LEVEL SECURITY` and `REVOKE ALL … FROM anon, authenticated` in the same file that creates a table.
2. `REVOKE ALL ON FUNCTION … FROM PUBLIC, anon, authenticated`, then grant only what is needed. Revoking from `PUBLIC` alone is not enough.
3. Grant writes by column when a client may only touch some of them.

`SECURITY DEFINER` only when a function must see past RLS, always with `SET search_path = ''` and schema-qualified names. Staff checks use the existing `is_staff()` / `is_admin()`.

## Compatibility

Phones keep old app versions and we can't force an update. The oldest supported version is **2.0.3**. The website deploys with its code, so it only needs care between a migration and the deploy.

**v1 rule: only add.** No legacy table or column is renamed, dropped or narrowed, so v1 needs no compatibility views.

| Change to something the app uses | Safe? |
| --- | --- |
| New table, new function, new nullable or defaulted column | Yes |
| New optional argument on a function | Only if the same migration drops the old signature. Two overloads break API calls |
| New foreign key between two tables that are already linked | Only if no installed version embeds one in the other. Name the key when you embed: `Cafe!Rewards_earned_store_fkey(name)` |
| Drop, rename or change the type of a column; let a value be null that wasn't | No. Add a new column and keep the old one filled |
| Remove a grant or tighten a policy | Only after checking what 2.0.3 calls |

### Renaming a table later

**Step 1. Rename, with a view under the old name**, in one transaction:

```sql
BEGIN;
ALTER TABLE public."SavedCafe" RENAME TO saved_cafes;
REVOKE ALL ON public.saved_cafes FROM anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public.saved_cafes TO authenticated;  -- what clients really use

CREATE VIEW public."SavedCafe" WITH (security_invoker = true) AS SELECT * FROM public.saved_cafes;
REVOKE ALL ON public."SavedCafe" FROM anon, authenticated;
GRANT SELECT, INSERT, DELETE ON public."SavedCafe" TO authenticated;
NOTIFY pgrst, 'reload schema';
COMMIT;
```

- `security_invoker = true` is essential. Without it the view ignores row-level security and shows everyone's rows to everyone. The same grants are needed on the table and the view.
- Policies, triggers, indexes and foreign keys stay with the table. Existing functions keep working through the view; switch them to the new name in the same migration.
- `SELECT *` is fixed when the view is created. After adding a column, run `CREATE OR REPLACE VIEW` again.
- `AdminAuditLog.table_name` records the new name from then on, so update any filter or test that expects the old one.
- Realtime does not work on views. Nothing uses it today.
- Rename one table at a time, run `app-compatibility.sql`, then try the installed app against staging. The SQL test can't check the API's embedded selects through a view (`Event` with `Cafe`, `Cafe` with `Chains`).

**Step 2. Drop the view** once both are true:

- Every caller uses the new name: a released app version, the website, and all database functions.
- At least 95% of the people active in the last 30 days are on that version or newer. Use PostHog's own `$app_version`, unique users. While the app has few active people, look at the actual number left behind too, because 5% may be one person.

Don't use the app's custom `app_version` property or `push_tokens.app_version` for builds up to `2.1.0+11`. They sent `2.0.3+10` whatever was installed.

## Errors

Functions raise a readable message, a standard `ERRCODE`, and a stable `HINT` such as `invitation_expired`. App code should branch on `error.hint`, never on the message.

## Types

Run `supabase gen types typescript --local --schema public,graphql_public > types/database.ts` after a schema change, or generate it from Dev once the migration is there. Don't edit the file by hand: CI compares it with the migrations (`supabase/scripts/check-types.sh`, which ignores formatting).
