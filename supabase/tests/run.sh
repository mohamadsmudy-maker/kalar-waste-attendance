#!/usr/bin/env bash
# Applies the migration to an empty Postgres and runs the tests.
# Usage: PGHOST=... PGUSER=postgres supabase/tests/run.sh
set -euo pipefail
cd "$(dirname "$0")/../.."
DB=${TEST_DB:-waste_attendance_test}
# تاقیکردنەوەکان کاتی ئێستا بەکاردێنن (دەوامێک کە ٣ کاتژمێر پێش ئێستا دەستیپێکردووە).
# لە نێوان ١٢:٠٠ و ٣:٠٠ـی شەو (کاتی عێراق) ئەوە دوێنێیە و هەندێک پشکنین هەڵە دەردەچن.
case "$(TZ=Asia/Baghdad date +%H)" in 00|01|02)
  echo "⚠ کاتی عێراق نێوان 00:00 و 03:00 ـە: تاقیکردنەوەکان دوای کاتژمێر 03:00 بکە (دەوامی تاقیکردنەوە دەکەوێتە دوێنێ)." >&2
  exit 2;;
esac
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
run -f supabase/tests/44_phase_two_test.sql
run -f supabase/tests/45_leave_fines_purge_test.sql
run -f supabase/tests/46_staff_complaints_test.sql
run -f supabase/tests/47_pickup_qr_test.sql
run -f supabase/tests/48_complaint_pickup_switches_test.sql
run -f supabase/tests/49_precise_pin_test.sql
run -f supabase/tests/50_send_places_test.sql
run -f supabase/tests/51_end_places_test.sql
run -f supabase/tests/52_readiness_links_test.sql
run -f supabase/tests/53_roster_replaces_id_test.sql
run -f supabase/tests/54_street_substitutes_test.sql
run -f supabase/tests/55_moved_notice_test.sql
run -f supabase/tests/56_one_start_test.sql
run -f supabase/tests/57_no_auto_password_test.sql
run -f supabase/tests/58_friday_with_saturday_test.sql
run -f supabase/tests/59_saturday_friday_switch_test.sql
run -f supabase/tests/60_friday_same_place_test.sql
run -f supabase/tests/61_month_end_friday_test.sql
run -f supabase/tests/62_full_month_pay_test.sql
