#!/usr/bin/env bash
# Usage: DATABASE_URL=postgres://... supabase/scripts/partner-backfill.sh [--commit]
# Prints what it would change and rolls back unless --commit is given.
set -euo pipefail
commit=0
case "${1:-}" in
  "") ;;
  --commit) commit=1 ;;
  *) echo "Unknown option: $1 (only --commit is accepted)" >&2; exit 2 ;;
esac
psql "${DATABASE_URL:?Set DATABASE_URL to the database to backfill}" -X -v commit="$commit" \
  -f "$(dirname "$0")/partner-v1-backfill.sql"
