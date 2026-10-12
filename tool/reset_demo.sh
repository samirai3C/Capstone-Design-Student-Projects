#!/usr/bin/env bash
# ============================================================
# Reset the LOCAL BorrowSafe database and load the optional demo data
# (demo accounts, listings, borrowings, chats …) for presentations and
# automated end-to-end tests.
#
#   tool/reset_demo.sh
#
# Safety: this only ever touches the local Docker database of this
# project (container supabase_db_<project_id>). It never uses --linked,
# --db-url or any hosted connection. For a clean database without demo
# data use plain `supabase db reset` instead.
# ============================================================
set -euo pipefail
cd "$(dirname "$0")/.."

PROJECT_ID=$(sed -n 's/^project_id = "\(.*\)"/\1/p' supabase/config.toml)
DB_CONTAINER="supabase_db_${PROJECT_ID}"

if ! docker ps --format '{{.Names}}' | grep -qx "$DB_CONTAINER"; then
  echo "Local Supabase is not running (no container $DB_CONTAINER). Run: supabase start" >&2
  exit 1
fi

echo "1/3 Resetting the LOCAL database (migrations + bootstrap data)..."
supabase db reset --local >/dev/null

echo "2/3 Loading optional demo data..."
docker exec -i -e PGOPTIONS="-c borrowsafe.allow_demo=on" "$DB_CONTAINER" \
  psql -U postgres -d postgres -v ON_ERROR_STOP=1 --single-transaction -q \
  < supabase/demo/demo_data.sql

echo "3/3 Waiting for local Auth to be ready..."
for _ in $(seq 1 60); do
  if curl -fs -o /dev/null http://127.0.0.1:54321/auth/v1/health; then
    echo "Demo data loaded. Accounts: *@borrowsafe.demo, password BorrowSafe123!"
    exit 0
  fi
  sleep 1
done
echo "Auth did not become ready within 60 s; wait a moment before logging in." >&2
