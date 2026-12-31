#!/usr/bin/env bash
# Runs every file in supabase/tests. Then rolls back each migration that has a
# rollback, applies them again (twice, to prove that is safe) and repeats the tests.
# Needs a disposable local database without cafés: run `supabase db reset` first.
# Usage: supabase/scripts/test-database.sh
set -euo pipefail
cd "$(dirname "$0")/.."
url="${LOCAL_DATABASE_URL:-postgresql://postgres:postgres@127.0.0.1:54322/postgres}"
if ! [[ "$url" =~ ^postgres(ql)?://[^@/?]*@(127\.0\.0\.1|localhost)(:[0-9]+)?/[^?]*$ ]]; then
  echo "Refusing to run: LOCAL_DATABASE_URL must be a database on this machine." >&2
  exit 2
fi
export PGOPTIONS="-c client_min_messages=warning"

run() { psql "$url" -X -q -v ON_ERROR_STOP=1 -f "$1" >/dev/null; }
run_tests() {
  for file in tests/*.sql; do
    run "$file"
    echo "  passed: $file"
  done
}

echo "Tests"
run_tests

rollbacks=(rollbacks/[0-9]*.sql)
for ((i = ${#rollbacks[@]} - 1; i >= 0; i--)); do run "${rollbacks[i]}"; done
for file in "${rollbacks[@]}"; do
  run "migrations/$(basename "$file")"
  run "migrations/$(basename "$file")"
done
echo "Rolled back and reapplied ${#rollbacks[@]} migrations. Tests again"
run_tests
