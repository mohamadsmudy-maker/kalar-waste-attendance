#!/usr/bin/env bash
# Applies the migration to an empty Postgres and runs the tests.
# Usage: PGHOST=... PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=${TEST_DB:-waste_attendance_test}
psql -v ON_ERROR_STOP=1 -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
run() { psql -v ON_ERROR_STOP=1 -q -d "$DB" "$@"; }
run -f supabase/tests/00_mock_supabase.sql
for f in supabase/migrations/*.sql; do run -1 -f "$f"; run -1 -f "$f"; done   # twice: must be re-runnable
run -f supabase/tests/10_attendance_test.sql
