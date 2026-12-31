#!/usr/bin/env bash
# Fails when types/database.ts doesn't match the local database. Compares only the
# public schema and ignores formatting, which differs between CLI versions and Dev.
# Usage: supabase/scripts/check-types.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

# One word or bracket per line, from the start of the public schema to its end.
words() {
  sed 's://.*::' "$1" | tr -d '"' | grep -oE '[A-Za-z0-9_]+\??|[][{}<>]' |
    awk '$0 == "DatabaseWithoutInternals" { done = 1 } $0 == "public" { on = 1 } on && !done'
}

supabase gen types typescript --local --schema public,graphql_public > "$tmp/generated.ts"
words "$tmp/generated.ts" > "$tmp/generated"
words types/database.ts > "$tmp/committed"
if ! grep -q Tables "$tmp/generated"; then
  echo "Could not read the generated types." >&2
  exit 1
fi
if ! diff -U 6 --label types/database.ts --label "the database" "$tmp/committed" "$tmp/generated" > "$tmp/diff"; then
  head -60 "$tmp/diff"
  echo "types/database.ts is out of date. Regenerate it as docs/database-conventions.md describes." >&2
  exit 1
fi
echo "types/database.ts matches the database."
