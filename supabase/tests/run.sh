#!/usr/bin/env bash
# Applies the migration to an empty Postgres and runs the tests.
# Usage: PGHOST=... PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=${TEST_DB:-waste_attendance_test}
# تاقیکردنەوەکان کاتی ئێستا بەکاردێنن (شەفتێک کە ٤٠ خولەک پێش ئێستا دەستیپێکردووە).
# لە نێوان ١٢:٠٠ و ١:٠٠ـی شەو (کاتی عێراق) شەفتەکە دەکەوێتە ڕۆژی پێشوو و هەندێک پشکنین هەڵە دەردەچن.
if [ "$(TZ=Asia/Baghdad date +%H)" = "00" ]; then
  echo "⚠ کاتی عێراق 00:xx ـە: تاقیکردنەوەکان دوای کاتژمێر 01:00 بکە (شەفتی تاقیکردنەوە دەکەوێتە دوێنێ)." >&2
  exit 2
fi
psql -v ON_ERROR_STOP=1 -q -d postgres -c "drop database if exists $DB" -c "create database $DB"
run() { psql -v ON_ERROR_STOP=1 -q -d "$DB" "$@"; }
run -f supabase/tests/00_mock_supabase.sql
for f in supabase/migrations/*.sql; do run -1 -f "$f"; run -1 -f "$f"; done   # twice: must be re-runnable
run -f supabase/tests/10_attendance_test.sql
run -f supabase/tests/20_coverage_test.sql
run -f supabase/tests/21_vehicle_swaps_test.sql
run -f supabase/tests/22_store_lots_test.sql
run -f supabase/tests/23_monthly_report_test.sql
run -f supabase/tests/24_people_reports_test.sql
run -f supabase/tests/25_shift_work_test.sql
run -f supabase/tests/26_closed_screens_test.sql
run -f supabase/tests/27_list_lock_offline_test.sql
run -f supabase/tests/28_team_fridays_test.sql
run -f supabase/tests/29_announcements_test.sql
run -f supabase/tests/30_auto_notices_test.sql
run -f supabase/tests/31_once_test.sql
run -f supabase/tests/32_backup_test.sql
run -f supabase/tests/33_supervisor_announcements_test.sql
run -f supabase/tests/34_month_grid_moved_test.sql
run -f supabase/tests/35_staff_import_test.sql
run -f supabase/tests/36_list_imports_test.sql
run -f supabase/tests/37_month_lists_test.sql
run -f supabase/tests/38_same_person_test.sql
run -f supabase/tests/39_round_250_test.sql
run -f supabase/tests/40_track_keep_test.sql
run -f supabase/tests/41_office_me_test.sql
run -f supabase/tests/42_gas_vehicle_only_test.sql
run -f supabase/tests/43_attendance_control_test.sql
