# Database conventions

For everything created from December 2026 on. Older tables keep their names.

## Naming

- **New tables:** `snake_case`, plural (`partners`, `cafe_claims`). Columns are lowercase `snake_case`.
- **Legacy tables** (`"Cafe"`, `"RewardTransaction"`, …) are not renamed or dropped, and neither are their columns. Installed app versions read them directly. A later rename takes two steps: create the new name with a view under the old one, wait until at least 95% of active users (PostHog) run a version that uses the new name, then drop the view.
- **Functions:** `snake_case` verbs (`approve_cafe_claim`). Trigger functions and internal helpers go in the `private` schema, which the API does not expose.
- **Migrations:** `YYYYMMDDHHMMSS_what_it_does.sql`, one topic each, safe to run twice, with a rollback of the same name in `supabase/rollbacks/`.

## Tables

- `created_at` on every table; `updated_at` (with the `set_updated_at` trigger) wherever rows change.
- Fixed sets of values are `text` with a `CHECK`, not Postgres enums.
- Money is whole naira in an `integer` column ending in `_ngn`.

## Access

Supabase's default privileges here **grant every new public table and function to `anon` and `authenticated`**. So each migration must:

1. `ENABLE ROW LEVEL SECURITY` and `REVOKE ALL … FROM anon, authenticated` in the same file that creates a table.
2. `REVOKE ALL ON FUNCTION … FROM PUBLIC, anon, authenticated`, then grant only what is needed. Revoking from `PUBLIC` alone is not enough.
3. Grant writes by column when a client may only touch some of them.

`SECURITY DEFINER` only when a function must see past RLS, always with `SET search_path = ''` and schema-qualified names. Staff checks use the existing `is_staff()` / `is_admin()`.

## Errors

Functions raise a readable message, a standard `ERRCODE`, and a stable `HINT` such as `invitation_expired`. App code should branch on `error.hint`, never on the message.

## Types

Run `supabase gen types typescript --local --schema public,graphql_public > types/database.ts` after a schema change.
