#!/usr/bin/env bash
# Rebuilds a local test database from the migrations + seed and runs
# the SQL tests. Requires a local PostgreSQL (brew install postgresql@17).
#   PGHOST=/tmp PGPORT=54329 supabase/tests/run_db_tests.sh
set -euo pipefail
cd "$(dirname "$0")/.."

PSQL_BIN="${PSQL_BIN:-/opt/homebrew/opt/postgresql@17/bin/psql}"
export PGHOST="${PGHOST:-/tmp}" PGPORT="${PGPORT:-54329}" PGUSER="${PGUSER:-postgres}"
psql() { "$PSQL_BIN" -v ON_ERROR_STOP=1 -q "$@"; }

psql -d postgres -c "drop database if exists bs_test" -c "create database bs_test"
for f in tests/supabase_stub.sql migrations/0*.sql seed.sql; do
  echo "== applying $f"
  psql -d bs_test -f "$f"
done
# The SQL tests use the optional demo dataset (throw-away local database).
echo "== applying demo/demo_data.sql"
PGOPTIONS="-c borrowsafe.allow_demo=on" psql -d bs_test --single-transaction -f demo/demo_data.sql

for t in tests/test_*.sql; do
  echo "== running $t"
  psql -d bs_test -t -A -f "$t" | grep -v '^$'
done
echo "ALL DATABASE TESTS PASSED"
