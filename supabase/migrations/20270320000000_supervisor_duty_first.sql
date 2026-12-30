-- 20270320000000_supervisor_duty_first.sql
--
-- ⏱ سویچی «سەرەتا دەوامی چاودێر»: وەک ئەپی شۆفێر، چاودێر تا دەوامی خۆی دەست پێ نەکات
-- لیستی ئامادەبوونی کرێکاران لە ئەپەکەدا ناکرێتەوە. تەنها کلیلێکی نوێ لە features()؛
-- set_features() هەر کلیلێکی features() وەردەگرێت، بۆیە ناگۆڕێت.

create or replace function public.features()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
begin
  return jsonb_build_object(
           'self_attendance',        false,
           'pay_by_days',            true,
           'location_tracking',      true,
           'location_interval',      20,
           'checkin_selfie',         true,
           'random_checks',          true,
           'random_checks_count',    2,
           'random_check_window',    10,
           'absence_deadline',       true,
           'together_alerts',        true,
           'mismatch_alerts',        true,
           'supervisor_requests',    true,
           'supervisor_adjustments', true,
           'supervisor_map',         true,
           'worker_sees_money',      true,
           'worker_sees_fines',      true,
           'signup',                 true,
           'device_lock',            true,
           'leave_requests',         true,
           'leave_password',         true,
           'face_reference',         true,
           'liveness',               true,
           'rest_day_overtime',      false,
           'block_mock_location',    true,
           'stationary_check',       true,
           'stationary_minutes',     20,
           'detailed_tracking',      true,
           'detailed_seconds',       45,
           'track_keep_days',        30,
           'stop_radius',            15,
           'supervisor_tracking',    true,
           'face_match',             true,
           'face_match_min',         50,
           'phone_auto_attendance',  false,
           'late_minutes',           30,
           'late_is_absent',         true,
           'outage_guard',           true,
           'outage_percent',         50,
           'new_phone_wait',         true,
           'auto_end',               true,
           'start_reminders',        true,
           'start_by_supervisor',    true,
           'start_by_driver',        true,
           'attendance_point',       false,
           'selfie_keep_days',       60,
           'leave_via_supervisor',   true,
           'leave_monthly',          2,
           'absence_fine',           true,
           'absence_fine_days',      3,
           'absence_fine_amount',    5000)
         -- jsonb_build_object زیاتر لە ١٠٠ ئارگومێنت وەرناگرێت، بۆیە دوو بەشە
         || jsonb_build_object(
           'staff_complaints',       true,
           'complaint_voice',        true,
           'complaint_photo',        true,
           'complaints_per_day',     5,
           'pickup_qr',              true,
           'pickup_qr_days',         30,
           'supervisor_duty_first',  true)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
end;$$;
