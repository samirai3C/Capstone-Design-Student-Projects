#!/usr/bin/env bash
# Combines all migrations into one file to paste into the Supabase SQL Editor.
set -euo pipefail
cd "$(dirname "$0")"
{
  echo "-- BorrowSafe: complete database setup (generated from supabase/migrations)."
  echo "-- Paste into Supabase Dashboard > SQL Editor > New query > Run. Run ONCE."
  for f in migrations/0*.sql; do
    echo; echo "-- >>> $f"; cat "$f"
  done
} > setup_all.sql
echo "wrote supabase/setup_all.sql"
