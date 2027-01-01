-- 🎛 سویچی «شەممە هەینی دەبات» (بنەڕەت: هەڵکراو)
--   هەڵکراو: شەممە نەهات ← هەینییەکەی پێشووشی غیابە و پارەی نادرێت (20270225، 20270401).
--   کوژاوە: نەهاتنی شەممە تەنها خودی شەممەکەیە؛ هەینییەکە وەک پشووی ئاسایی بە پارەیە و ✗ وەرناگرێت.
--   هاتنی شەممە لە هەردوو دۆخدا هەینییەکەی پێشووی دەکات بە ✓ (پارە ناگۆڕێت).
--   لەو مانگانە کار دەکات کە دانەخراون. مانگی داخراو ئەو دۆخە هەڵدەگرێت کە لە کاتی داخستندا هەبووە،
--   بۆ ئەوەی لیستەکەی هەمیشە لەگەڵ مووچە داخراوەکەی یەک بێت.

create or replace function public.features()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
           'supervisor_duty_first',  true,
           'one_start',              true,
           'saturday_takes_friday',  true)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
end;$function$;

-- دۆخی سویچەکە لە کاتی داخستنی مانگەکەدا (مانگە داخراوەکانی ئێستا: هەڵکراو بووە)
alter table public.closed_months
  add column if not exists saturday_takes_friday boolean not null default public.feature_on('saturday_takes_friday');

-- بۆ ئەو مانگەی [p_day] (شەممەکە)ی تێدایە
create or replace function public.saturday_takes_friday(p_day date)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select c.saturday_takes_friday from public.closed_months c where c.month = date_trunc('month', p_day)::date),
                  public.feature_on('saturday_takes_friday'));
$$;
revoke all on function public.saturday_takes_friday(date) from public, anon, authenticated;

-- ئەم کەسە هەینی کار دەکات؟ تیمی خۆی لەم شەفتەدا (نەک ئەو تیمەی ڕۆژێک بۆی نێردراوە)، یان چاودێری تیمێک کە هەینی کار دەکات
create or replace function public.friday_own(p_worker bigint, p_shift text, p_day date)
returns boolean language sql stable security definer set search_path = public as $$
  select extract(isodow from p_day) = 5
     and exists (select 1 from public.workers w
                   left join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
                  where w.id = p_worker
                    and (public.friday_work(coalesce(ws.team, w.team), p_day)
                         or (w.job = 'supervisor'
                             and exists (select 1 from public.profiles p
                                           join public.supervisor_teams st on st.user_id = p.id
                                          where p.worker_id = w.id and public.friday_work(st.team, p_day)))));
$$;
revoke all on function public.friday_own(bigint, text, date) from public, anon, authenticated;

-- ئایا شەممە ناتوانێت ئەم هەینییە ببات؟ (هەینی ڕۆژی کاری خۆیەتی، یان سویچەکە کوژاوەیە)
-- report_rows و my_unpaid_days ئەمە بەکاردەهێنن، بۆیە خۆیان ناگۆڕدرێن
create or replace function public.friday_person(p_worker bigint, p_shift text, p_day date)
returns boolean language sql stable security definer set search_path = public as $$
  select extract(isodow from p_day) = 5
     and (not public.saturday_takes_friday(p_day + 1) or public.friday_own(p_worker, p_shift, p_day));
$$;
revoke all on function public.friday_person(bigint, text, date) from public, anon, authenticated;

create or replace function public.friday_marks(p_from date, p_to date, p_worker bigint default null)
returns table (worker_id bigint, shift text, day date, present boolean)
language sql stable security definer set search_path = public as $$
  with o as materialized (
    select * from public.rest_days_out(p_from, p_to + 1, p_worker)
  ),
  since as materialized (
    select coalesce(max(s.value #>> '{}'), '2000-01-01')::date as d from public.app_settings s where s.key = 'friday_marks_since'
  )
  select a.worker_id, a.shift, a.work_date - 1, a.present
    from public.attendance a, since
   where a.work_date between p_from + 1 and p_to + 1
     and a.work_date > since.d
     and extract(isodow from a.work_date) = 6
     and (p_worker is null or a.worker_id = p_worker)
     and (a.present or public.rest_day(a.work_date) is null)
     and not public.on_leave(a.worker_id, a.shift, a.work_date)
     and not public.friday_own(a.worker_id, a.shift, a.work_date - 1)
     -- سویچەکە کوژاوە: شەممەی نەهاتوو دەست لە هەینی نادات (هاتوو هەر ✓)
     and (a.present or public.saturday_takes_friday(a.work_date))
     and not exists (select 1 from public.attendance f
                      where f.worker_id = a.worker_id and f.shift = a.shift and f.work_date = a.work_date - 1 and f.present)
     and not exists (select 1 from public.shift_work f
                      where f.worker_id = a.worker_id
                        and (f.work_date = a.work_date - 1 or (f.work_date = a.work_date and f.shift = a.shift)))
     and not exists (select 1 from o
                      where o.worker_id = a.worker_id and o.shift = a.shift and o.day = a.work_date - 1);
$$;
revoke all on function public.friday_marks(date, date, bigint) from public, anon, authenticated;
