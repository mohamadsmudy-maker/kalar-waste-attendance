-- 20270314000000_phase_two.sql
--
-- 🚦 قۆناغی ٢: هەموو کەس خۆی دەست بە کار دەکات. ئەمانە زیاد دەکرێن، و هەر یەکەیان سویچی خۆی هەیە:
--   ١. ⏰ یاسای ٣٠ خولەک: دوای ئەوە دەستپێکردن وەرناگیرێت و ئەو کەسە ئامادەنەبووە. هیچ «درەنگ»ێک نامێنێتەوە.
--      تەنها کرێکار و شۆفێر. ئەوانەی ناگرێتەوە: پێشتر لەم شەفتەدا دەستی پێکردووە، بڕیار دراوە کە هاتووە، پێش
--      تەواوبوونی کاتەکە داوای مۆبایلی نوێی کردووە، سەیارەکەی گۆڕدراوە یان لە تیمێکی ترەوە هێنراوە (کاتی نوێ).
--   ٢. 🛟 پاراستن لە وەستان: ئەگەر کەمتر لە نیوەی خەڵکەکە دەستیان پێ کردبێت (ئینتەرنێت، سێرڤەر، کەشوهەوا)،
--      کەس خۆکار نانووسرێت؛ سەرپەرشتیار بڕیار دەدات.
--   ٣. 📱 مۆبایلی نوێ: کەسێک کە چاوەڕێی ڕێگەپێدانی مۆبایلە نوێیەکەیەتی خۆکار ئامادەنەبوو نییە؛ لە لیستی چاودێردایە.
--   ٤. 🏁 سێرڤەر دەوامی دانەخراو لە کۆتایی شەفتدا دادەخات.
--   ٥. 🎚 ئامادەبوونی خۆکار بۆ هەر تیمێک بە جیا.
--   ٦. 🤝 چاودێر یان شۆفێر بۆ کەسێکی بێ مۆبایل دەستی پێ دەکات (وێنەی خۆی + شوێن).
--   ٧. ⏳ پێش تەواوبوونی کاتەکە بە چاودێر دەوترێت کێ هێشتا دەستی پێ نەکردووە.
--   ٨. 👥 کەسێک لە دوو تیمدا: دوگمەکە بۆ ئەو شەفتانەیە کە تیمەکەیان لە قۆناغی ٢ـدایە.

-- ── ٠. سویچەکان ──────────────────────────────────────────────────────

-- ⚡ plpgsql: پلانەکەیان لە پەیوەندییەکەدا دەمێنێتەوە (بۆ هەر کەسێکی لیستێک چەند جارێک بانگ دەکرێن)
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
           'selfie_keep_days',       60)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
end;$$;
create or replace function public.feature_on(p_key text)
returns boolean
language plpgsql stable set search_path = public
as $$ begin return p_key <> 'supervisor_map' and coalesce((public.features()->>p_key)::boolean, false); end; $$;
create or replace function public.set_features(p_values jsonb)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_clean jsonb := '{}';
  k text;
  v jsonb;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  for k, v in select * from jsonb_each(coalesce(p_values, '{}')) loop
    if not (public.features() ? k) or jsonb_typeof(v) <> jsonb_typeof(public.features()->k) then
      continue;
    end if;
    if k = 'location_interval' then v := to_jsonb(least(greatest(v::int, 5), 120)); end if;
    if k = 'random_checks_count' then v := to_jsonb(least(greatest(v::int, 1), 5)); end if;
    if k = 'random_check_window' then v := to_jsonb(least(greatest(v::int, 3), 60)); end if;
    if k = 'selfie_keep_days' then v := to_jsonb(least(greatest(v::int, 14), 365)); end if;
    if k = 'stationary_minutes' then v := to_jsonb(least(greatest(v::int, 10), 120)); end if;
    if k = 'detailed_seconds' then v := to_jsonb(least(greatest(v::int, 15), 300)); end if;
    if k = 'track_keep_days' then v := to_jsonb(least(greatest(v::int, 7), 90)); end if;
    if k = 'stop_radius' then v := to_jsonb(least(greatest(v::int, 3), 100)); end if;
    if k = 'late_minutes' then v := to_jsonb(least(greatest(v::int, 5), 240)); end if;
    if k = 'outage_percent' then v := to_jsonb(least(greatest(v::int, 10), 90)); end if;
    if k = 'face_match_min' then v := to_jsonb(least(greatest(v::int, 20), 95)); end if;
    v_clean := v_clean || jsonb_build_object(k, v);
  end loop;
  insert into public.app_settings (key, value) values ('features', v_clean)
  on conflict (key) do update set value = public.app_settings.value || excluded.value, updated_at = now();
  return 'ok';
end;$$;

insert into public.notice_settings (type) values ('not_started'), ('holds') on conflict do nothing;

-- ── ١. یاسای ٣٠ خولەک ────────────────────────────────────────────────

-- دەستپێک و کۆتایی شەفتێک لە ڕۆژێکی دیاریکراودا (شەفتی شەو: کۆتایی لە ڕۆژی دواتردایە)؛ null = کاتی نییە
create or replace function public.shift_span(p_team text, p_shift text, p_date date, out start_at timestamptz, out end_at timestamptz)
language sql stable security definer set search_path = public
as $$
  select (p_date + h.start_time) at time zone 'Asia/Baghdad',
         (p_date + h.end_time + case when h.end_time <= h.start_time then interval '1 day' else interval '0' end) at time zone 'Asia/Baghdad'
    from public.team_shift_hours h
   where h.team = p_team and h.shift = p_shift and h.start_time is not null and h.end_time is not null;
$$;
revoke all on function public.shift_span(text, text, date) from public, anon, authenticated;

-- ئەم کاتە لە شەفتی کام ڕۆژدایە؟ (دوای نیوەشەویش هەر ڕۆژی دەستپێکەکەیە)؛ null = کاتی کار نییە. هەمان سنووری in_work_hours
create or replace function public.shift_day(p_team text, p_shift text, p_at timestamptz)
returns date
language sql stable security definer set search_path = public
as $$
  select g.d
    from (select (p_at at time zone 'Asia/Baghdad')::date + x as d from generate_series(-1, 0) x) g
   cross join lateral public.shift_span(p_team, p_shift, g.d) s
   where p_at between s.start_at - interval '60 minutes' and s.end_at + interval '5 minutes'
   order by g.d desc limit 1;
$$;
revoke all on function public.shift_day(text, text, timestamptz) from public, anon, authenticated;

create or replace function public.late_minutes()
returns int
language sql stable security definer set search_path = public
as $$ select (public.features()->>'late_minutes')::int; $$;
revoke all on function public.late_minutes() from public, anon, authenticated;

-- ڕۆژێک کە ئەم تیمە کاری تێدایە (پشوو و هەینی نا، مەگەر هەینی کار بکات)
create or replace function public.work_day(p_team text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$ select public.rest_day(p_date) is null or public.friday_due(p_team, p_date); $$;
revoke all on function public.work_day(text, date) from public, anon, authenticated;

-- دوا کاتی دەستپێکردن بۆ شەفتەکە (بێ جیاوازیی کەسەکان)؛ یاساکە کوژاوە بێت: کۆتایی شەفت
create or replace function public.start_limit(p_team text, p_shift text, p_date date)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select case when public.feature_on('late_is_absent') then s.start_at + make_interval(mins => public.late_minutes()) else s.end_at end
    from public.shift_span(p_team, p_shift, p_date) s;
$$;
revoke all on function public.start_limit(text, text, date) from public, anon, authenticated;

-- کاری ئەم کەسە لە کەیەوە دەست پێ دەکات؟ بە زۆری دەستپێکی شەفتەکەیە
create or replace function public.start_base(p_worker bigint, p_team text, p_shift text, p_date date)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select case when s.start_at is not null then greatest(s.start_at,
           -- 🚛 سەیارەکەی گۆڕدراوە و کاتی دەرچوونی نوێی بۆ دانراوە
           (select max((p_date + x.start_at) at time zone 'Asia/Baghdad') from public.vehicle_swaps x
             where x.driver_id = p_worker and x.work_date = p_date and x.status in ('pending', 'approved') and x.start_at is not null),
           -- 🔄 دوای دەستپێکی شەفت لە تیمێکی ترەوە هێنراوە
           (select max(a.created_at) from public.assignments a
             where a.worker_id = p_worker and a.work_date = p_date and a.to_team = p_team and (a.shift is null or a.shift = p_shift)),
           -- 🖼 لە کاتی خۆیدا وێنەکەی ناردووە و چاوەڕێی پەسەندکردن بووە
           (select w.face_reviewed_at from public.workers w
             where w.id = p_worker and w.face_status = 'approved' and public.feature_on('face_reference')
               and w.face_submitted_at <= s.start_at + make_interval(mins => public.late_minutes()))) end
    from public.shift_span(p_team, p_shift, p_date) s;
$$;
revoke all on function public.start_base(bigint, text, text, date) from public, anon, authenticated;

-- 📱 پێش تەواوبوونی کاتەکە هەوڵی دا بە مۆبایلێکی نوێ
create or replace function public.new_phone_try(p_worker bigint, p_team text, p_shift text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$
  select coalesce((select min(a.at) from public.start_attempts a
                    where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date and a.reason = 'new_phone')
                  <= public.start_limit(p_team, p_shift, p_date), false)
     and public.feature_on('new_phone_wait');
$$;
revoke all on function public.new_phone_try(bigint, text, text, date) from public, anon, authenticated;

-- تۆماری مۆبایل: کێ ئامادەیە؟ (بێ گوێدان بە داوای مۆبایلی نوێ)
create or replace function public.phone_base(p_worker bigint)
returns text
language plpgsql stable security definer set search_path = public
as $$
begin
  return (select case
           when not w.has_phone then 'no_phone'
           when p.id is null then 'no_account'
           when w.job in ('worker', 'driver') and public.feature_on('device_lock') and p.device_id is null then 'no_login'
           when w.job in ('worker', 'driver') and public.feature_on('face_reference')
                and w.face_status is distinct from 'approved' then 'no_photo'
           else 'ready' end
    from public.workers w
    left join public.profiles p on p.worker_id = w.id and p.role in ('worker', 'supervisor')
   where w.id = p_worker);
end;$$;
revoke all on function public.phone_base(bigint) from public, anon, authenticated;

-- no_phone | no_account | no_login | no_photo | new_phone (چاوەڕێی ڕێگەپێدانی مۆبایلی نوێیە) | ready
create or replace function public.phone_state(p_worker bigint)
returns text
language sql stable security definer set search_path = public
as $$
  select case when x.st <> 'ready' then x.st
              when not exists (select 1 from public.profiles p where p.worker_id = p_worker and p.role = 'worker'
                                  and p.device_id is not null and p.device_request_at is not null) then x.st
              when public.feature_on('new_phone_wait') and public.feature_on('device_lock') then 'new_phone'
              else x.st end
    from (select public.phone_base(p_worker) as st) x;
$$;
revoke all on function public.phone_state(bigint) from public, anon, authenticated;

create or replace function public.phone_ready_since(p_worker bigint)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select greatest('-infinity'::timestamptz, p.device_bound_at, case when public.feature_on('face_reference') then w.face_reviewed_at end)
    from public.workers w join public.profiles p on p.worker_id = w.id and p.role in ('worker', 'supervisor')
   where w.id = p_worker and w.job in ('worker', 'driver') and public.phone_base(w.id) = 'ready'
   limit 1;
$$;
revoke all on function public.phone_ready_since(bigint) from public, anon, authenticated;

-- 📱 لەم شەفتەدا خۆی دەست پێ دەکات؟ پێش دەستپێکی شەفت ئامادە بووە، و چاوەڕێی مۆبایلی نوێ نەبووە
create or replace function public.phone_ready_for(p_worker bigint, p_team text, p_shift text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$
  select case
           when not coalesce(public.phone_ready_since(p_worker) <= s.start_at, false) then false
           -- زۆربەی کەسەکان: هیچ داوایەکیان نییە (هەرزان؛ ئەم فەنکشنە بۆ هەموو تیمێک هەر ١٠ خولەک جارێک دەکرێت)
           when not exists (select 1 from public.profiles p where p.worker_id = p_worker and p.role = 'worker' and p.device_request_at is not null)
                and not exists (select 1 from public.start_attempts a
                                 where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date and a.reason = 'new_phone') then true
           when public.new_phone_try(p_worker, p_team, p_shift, p_date) then false
           else not (public.feature_on('new_phone_wait')
                     and exists (select 1 from public.profiles p where p.worker_id = p_worker and p.role = 'worker'
                                    and p.device_request_at <= public.start_limit(p_team, p_shift, p_date))) end
    from public.shift_span(p_team, p_shift, p_date) s;
$$;
revoke all on function public.phone_ready_for(bigint, text, text, date) from public, anon, authenticated;

-- ⏰ ئەم کەسە تا کەی دەتوانێت دەست پێ بکات؟ null = سنووری نییە
create or replace function public.start_until(p_worker bigint, p_team text, p_shift text, p_date date)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select case
           when not public.feature_on('late_is_absent') or not public.phase2(p_team) or not public.work_day(p_team, p_date) then null
           -- چاودێر دوگمەی نییە
           when not exists (select 1 from public.workers w where w.id = p_worker and w.job in ('worker', 'driver')) then null
           -- مۆڵەتی هەیە و هەر هاتووە: چاوەڕێ نەدەکرا
           when public.on_leave(p_worker, p_shift, p_date) then null
           -- پێشتر لەم شەفتەدا دەستی پێکردووە (وەستاوە و دووبارە دەست پێ دەکاتەوە)
           when exists (select 1 from public.duty_sessions d
                         where d.worker_id = p_worker and d.work_date = p_date and (d.shift = p_shift or d.shift is null)) then null
           -- بڕیار دراوە کە هاتووە. ناردنی لیست بەس نییە بۆ کەسێک کە دەیتوانی خۆی دەست پێ بکات:
           -- لیستەکە هەر کەسێک نیشانە نەکرێت بە «ئامادە» دادەنێت
           when exists (select 1 from public.attendance a
                         where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date and a.present
                           and (public.phone_shift_start(p_team, p_shift, p_date) is not null
                                or not public.phone_ready_for(p_worker, p_team, p_shift, p_date)
                                or exists (select 1 from public.duty_reviews r
                                            where r.worker_id = p_worker and r.shift = p_shift and r.work_date = p_date and r.verdict = 'present')
                                or exists (select 1 from public.attendance_corrections c
                                            where c.worker_id = p_worker and c.shift = p_shift and c.work_date = p_date
                                              and c.status = 'approved' and c.present))) then null
           when public.new_phone_try(p_worker, p_team, p_shift, p_date) then null
           else public.start_base(p_worker, p_team, p_shift, p_date) + make_interval(mins => public.late_minutes()) end;
$$;
revoke all on function public.start_until(bigint, text, text, date) from public, anon, authenticated;

-- دوای کاتەکە هات؟ ٥ خولەک لێخۆشبوون: دوگمەکە لە کاتی خۆیدا دادەگیرێت، سێلفی و GPS چەند خولەکێکیان دەوێت
create or replace function public.start_too_late(p_worker bigint, p_team text, p_shift text, p_at timestamptz)
returns boolean
language sql stable security definer set search_path = public
as $$
  select coalesce(p_at > public.start_until(p_worker, p_team, p_shift, public.shift_day(p_team, p_shift, p_at)) + interval '5 minutes', false);
$$;
revoke all on function public.start_too_late(bigint, text, text, timestamptz) from public, anon, authenticated;

-- دوای کەی دەتوانرێت خۆکار بە ئامادەنەبوو بنووسرێت؟
create or replace function public.absent_after(p_worker bigint, p_team text, p_shift text, p_date date)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select case when public.feature_on('late_is_absent') then b.at + make_interval(mins => public.late_minutes() + 5)
              else greatest(s.end_at, case when b.at > s.start_at then b.at + interval '2 hours' end) end
    from public.shift_span(p_team, p_shift, p_date) s
   cross join lateral (select public.start_base(p_worker, p_team, p_shift, p_date) as at) b;
$$;
revoke all on function public.absent_after(bigint, text, text, date) from public, anon, authenticated;

create or replace function public.auto_absent_note()
returns text
language sql immutable set search_path = public
as $$ select 'لە کاتی خۆیدا دەستی بە کار نەکرد'::text $$;

create or replace function public.hold_absent_note()
returns text
language sql immutable set search_path = public
as $$ select 'سەرپەرشتیار بڕیاری دا: ئامادە نەبوو'::text $$;

-- هەوڵێک کە تۆمار نەکرا: دوو هۆکاری نوێ (late، new_phone)
alter table public.start_attempts drop constraint if exists start_attempts_reason_check;
alter table public.start_attempts add constraint start_attempts_reason_check
  check (reason in ('mock', 'hours', 'no_hours', 'too_old', 'other_session', 'error', 'late', 'new_phone'));

-- تیمێک کە خۆکار نییە: دوای کاتەکە هات ← لە لیستی چاودێردا پێشوەخت «ئامادەنەبوو»ە (چاودێر دەتوانێت لایببات).
-- لە تیمی خۆکاردا کارە خۆکارەکە بڕیار دەدات (پاراستن لە وەستان).
create or replace function public._late_absent(p_worker bigint, p_team text, p_shift text, p_date date)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  if not public.work_day(p_team, p_date) or public.month_closed(p_date) or public.on_leave(p_worker, p_shift, p_date)
     or public.phone_auto_on(p_worker, p_team, p_shift, p_date) then
    return;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  values (p_worker, p_shift, p_date, p_team, false, public.auto_absent_note(), now())
  on conflict (worker_id, shift, work_date) do nothing;
exception when others then
  raise warning '_late_absent: %', sqlerrm;
end;
$$;
revoke all on function public._late_absent(bigint, text, text, date) from public, anon, authenticated;

-- ── ٢. ئامادەبوونی خۆکار بۆ هەر تیمێک ───────────────────────────────

alter table public.teams add column if not exists phone_auto boolean not null default false;
alter table public.teams add column if not exists auto_since timestamp;
comment on column public.teams.phone_auto is 'ئامادەبوونی خۆکار تەنها بۆ ئەم تیمە (سویچی گشتی: features.phone_auto_attendance)';

-- ئایا ئەم تیمە لە ئامادەبوونی خۆکاردایە؟ (سویچی گشتی یان هی تیمەکە، و قۆناغی ٢)
create or replace function public.auto_team(p_team text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select public.phase2(p_team)
     and (public.feature_on('phone_auto_attendance')
          or coalesce((select t.phone_auto from public.teams t where t.key = p_team), false));
$$;
revoke all on function public.auto_team(text) from public, anon, authenticated;

create or replace function public.phone_auto(p_worker bigint, p_team text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select public.auto_team(p_team)
     and exists (select 1 from public.workers w
                  where w.id = p_worker and w.has_phone and w.job in ('worker', 'driver'))
     and public.phone_state(p_worker) = 'ready';
$$;
revoke all on function public.phone_auto(bigint, text) from public, anon, authenticated;

-- لە کەیەوە؟ دواترینی دوو کاتەکە: قۆناغی ٢ و سویچی خۆکار (هەر یەکەیان بە سویچی گشتی یان هی تیمەکە، کامیان زووتر بووە)
create or replace function public.phone_auto_from(p_team text)
returns timestamp
language sql stable security definer set search_path = public
as $$
  with g as (select (select (s.value #>> '{}')::timestamp from public.app_settings s where s.key = 'phone_auto_since') as at)
  select coalesce((select greatest(
             least(case when public.feature_on('self_attendance') then coalesce(g.at, '-infinity') end,
                   case when t.self_attendance then coalesce(t.self_since, '-infinity') end),
             least(case when public.feature_on('phone_auto_attendance') then coalesce(g.at, '-infinity') end,
                   case when t.phone_auto then coalesce(t.auto_since, '-infinity') end))
           from g, public.teams t where t.key = p_team), '-infinity'::timestamp);
$$;
revoke all on function public.phone_auto_from(text) from public, anon, authenticated;

create or replace function public.phone_shift_start(p_team text, p_shift text, p_date date)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select (p_date + h.start_time) at time zone 'Asia/Baghdad'
    from public.team_shift_hours h
   where h.team = p_team and h.shift = p_shift and h.start_time is not null and h.end_time is not null
     and public.auto_team(p_team)
     and (p_date + h.start_time) >= public.phone_auto_from(p_team);
$$;
revoke all on function public.phone_shift_start(text, text, date) from public, anon, authenticated;

-- 📱 ئەم کەسە لەم شەفتەدا خۆکارە؟
create or replace function public.phone_auto_on(p_worker bigint, p_team text, p_shift text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$
  select public.phone_shift_start(p_team, p_shift, p_date) is not null
     and coalesce(public.phone_ready_for(p_worker, p_team, p_shift, p_date), false);
$$;
revoke all on function public.phone_auto_on(bigint, text, text, date) from public, anon, authenticated;

create or replace function public.phase_since_trg()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_old jsonb := '{}';
  k text;
begin
  if tg_table_name = 'teams' then
    if new.self_attendance and (tg_op = 'INSERT' or not old.self_attendance) then
      new.self_since := public.iraq_now();
    end if;
    if new.phone_auto and (tg_op = 'INSERT' or not old.phone_auto) then
      new.auto_since := public.iraq_now();
    end if;
    return new;
  end if;
  if new.key <> 'features' then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    v_old := coalesce(old.value, '{}');
  end if;
  foreach k in array array['self_attendance', 'phone_auto_attendance'] loop
    if coalesce((new.value->>k)::boolean, false) and not coalesce((v_old->>k)::boolean, false) then
      insert into public.app_settings (key, value) values ('phone_auto_since', to_jsonb(public.iraq_now()))
      on conflict (key) do update set value = excluded.value, updated_at = now();
      exit;
    end if;
  end loop;
  return new;
end;
$$;
revoke all on function public.phase_since_trg() from public, anon, authenticated;
drop trigger if exists phase_since on public.teams;
create trigger phase_since before insert or update of self_attendance, phone_auto on public.teams
  for each row execute function public.phase_since_trg();

create or replace function public.duty_auto_present()
returns trigger
language plpgsql security definer set search_path = public
as $$
declare
  v_shift text := new.shift;
  v_team  text;
begin
  if v_shift is null then
    -- شەفتی نەناردووە: ئەگەر تەنها یەک شەفتی هەبێت، ئەوە
    select min(ws.shift) into v_shift from public.worker_shifts ws where ws.worker_id = new.worker_id
    having count(*) = 1;
  end if;
  if v_shift is null then
    return new;
  end if;
  v_team := public.effective_team(new.worker_id, v_shift, new.work_date);
  -- دەوامەکە خۆی بەڵگەیە کە توانیویەتی دەست پێ بکات: ئامادەیی (phone_state) ناپشکنرێتەوە
  if v_team is null or not public.auto_team(v_team)
     or not exists (select 1 from public.workers w
                     where w.id = new.worker_id and (w.has_phone or new.started_by is not null) and w.job in ('worker', 'driver'))
     or public.on_leave(new.worker_id, v_shift, new.work_date) then
    return new;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, marked_at)
  values (new.worker_id, v_shift, new.work_date, v_team, true, now())
  on conflict (worker_id, shift, work_date) do update
    set present = true, note = null, marked_at = now()
    -- تەنها ئامادەنەبوونی خۆکار و شەفتی ڕاگیراو دەگۆڕێت (ڕووداوەکان دواتر گەیشتن)، نەک نیشانەی چاودێر
    where not public.attendance.present and public.attendance.note in (public.auto_absent_note(), public.hold_absent_note());
  return new;
end;$$;
revoke all on function public.duty_auto_present() from public, anon, authenticated;

-- ── ٣. پاراستن لە وەستان، و ئامادەنەبوونی خۆکار ───────────────────────

-- شەفتێک کە کەم کەسی تێدا دەستی پێکردووە: هەتا سەرپەرشتیار بڕیار نەدات کەس بە ئامادەنەبوو نانووسرێت
create table if not exists public.auto_holds (
  team            text not null references public.teams(key) on update cascade on delete cascade,
  shift           text not null references public.shifts(key) on update cascade on delete cascade,
  work_date       date not null,
  expected        int not null,
  started         int not null,
  people          bigint[] not null default '{}',   -- هەموو ئەوانەی چاوەڕێ دەکران
  created_at      timestamptz not null default now(),
  decision        text check (decision in ('decided', 'released')),   -- released: دواتر گەیشتن، بڕیار پێویست نەما
  decided_by      uuid,
  decided_by_name text,
  decided_at      timestamptz,
  primary key (team, shift, work_date)
);
create index if not exists auto_holds_open_idx on public.auto_holds (work_date) where decision is null;
create index if not exists auto_holds_shift_idx on public.auto_holds (shift);
alter table public.auto_holds enable row level security;   -- تەنها بە فەنکشن
revoke all on public.auto_holds from anon, authenticated;

-- 👥 کەسانی خۆکاری شەفتێک: کێ دەستی پێکردووە، کێ تۆمارێکی هەیە، و کەی دەتوانرێت بە ئامادەنەبوو بنووسرێت
create or replace function public._auto_people(p_team text, p_shift text, p_date date)
returns table (worker_id bigint, started boolean, marked boolean, due_at timestamptz)
language sql stable security definer set search_path = public
as $$
  -- سەرەتا تیمەکە (هەرزان)، پاشان پشکنینەکانی هەر کەسێک
  with t as materialized (
    select w.id
      from public.worker_shifts ws
      join public.workers w on w.id = ws.worker_id and w.active and w.has_phone and w.job in ('worker', 'driver')
     where ws.shift = p_shift
       and (coalesce(ws.team, w.team) = p_team
            or exists (select 1 from public.assignments g where g.worker_id = w.id and g.work_date = p_date and g.to_team = p_team))
  ), r as materialized (
    select t.id from t where public.effective_team(t.id, p_shift, p_date) = p_team and not public.on_leave(t.id, p_shift, p_date)
  ), k as materialized (
    select r.id from r
     where (select public.phone_shift_start(p_team, p_shift, p_date)) is not null and public.phone_ready_for(r.id, p_team, p_shift, p_date)
  )
  select k.id,
         coalesce(a.present, false)
           or exists (select 1 from public.duty_sessions d
                       where d.worker_id = k.id and d.work_date = p_date and (d.shift = p_shift or d.shift is null)),
         a.worker_id is not null,
         case when a.worker_id is null then public.absent_after(k.id, p_team, p_shift, p_date) end
    from k
    left join public.attendance a on a.worker_id = k.id and a.shift = p_shift and a.work_date = p_date;
$$;
revoke all on function public._auto_people(text, text, date) from public, anon, authenticated;

-- دەستپێکردنەکان دواتر گەیشتن: بڕیاری سەرپەرشتیار پێویست نەما
create or replace function public._hold_release(p_team text, p_shift text, p_date date, p_started int)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  update public.auto_holds h set decision = 'released', decided_at = now(), started = p_started
   where h.team = p_team and h.shift = p_shift and h.work_date = p_date and h.decision is null;
  delete from public.staff_notices n where n.key = 'hold-' || p_date || '-' || p_team || '-' || p_shift;
end;
$$;
revoke all on function public._hold_release(text, text, date, int) from public, anon, authenticated;

-- لە هەر ١٠ خولەکدا: ئەوانەی خۆکارن و لە کاتی خۆیاندا دەستیان پێ نەکرد ← ئامادەنەبوو (وەڵام: ژمارەیان)
create or replace function public.phone_auto_absent(p_date date default null)
returns integer
language plpgsql security definer set search_path = public
as $$
declare
  v_today date := public.iraq_now()::date;
  v_guard boolean := public.feature_on('outage_guard');
  v_pct   int := (public.features()->>'outage_percent')::int;
  v_n     int := 0;
  v_k     int;
  v_ok    int;   -- دەستیان پێکردووە
  v_all2  int;   -- بۆ ڕێژەکە (شەفتی بچووک: لەگەڵ شەفتەکانی هەمان کات)
  v_ok2   int;
  v_ids   bigint[];
  v_due   bigint[];
  v_open  boolean;
  g       record;
begin
  perform pg_advisory_xact_lock(hashtextextended('phone_auto_absent', 0));
  for g in
    -- بێ ڕۆژ: ئەو شەفتانەی لە ٢٤ کاتژمێری ڕابردوودا دەستیان پێکردووە (شەفتی شەویش)، و ئەوانەی ڕاگیراون
    select x.d as day, h.team, h.shift, s.at, t.name as team_name, sh.name as shift_name
      from (select p_date as d where p_date is not null
            union select v_today - i from generate_series(0, 1) i where p_date is null
            union select o.work_date from public.auto_holds o where p_date is null and o.decision is null and o.work_date >= v_today - 7) x
     cross join public.team_shift_hours h
      join public.teams t on t.key = h.team
      join public.shifts sh on sh.key = h.shift
     cross join lateral (select public.phone_shift_start(h.team, h.shift, x.d) as at) s
     where s.at is not null and s.at <= now()
       and (p_date is not null or s.at > now() - interval '24 hours'
            or exists (select 1 from public.auto_holds o where o.team = h.team and o.shift = h.shift and o.work_date = x.d and o.decision is null))
       and public.work_day(h.team, x.d) and not public.month_closed(x.d)   -- تیمێک کە هەینی کار دەکات: هەینیش
     order by s.at, h.team, h.shift
  loop
    -- ئەوانەی کاتیان هاتووە (سەیارە گۆڕدراو یان هێنراو لەوانەیە کاتی خۆیان هەبێت)
    select count(*) filter (where p.started), coalesce(array_agg(p.worker_id), '{}'),
           coalesce(array_agg(p.worker_id) filter (where not p.started and not p.marked), '{}')
      into v_ok, v_ids, v_due
      from public._auto_people(g.team, g.shift, g.day) p where p.started or p.marked or p.due_at <= now();
    select h.decision is null into v_open from public.auto_holds h
     where h.team = g.team and h.shift = g.shift and h.work_date = g.day;
    if cardinality(v_due) = 0 then
      if v_open then
        perform public._hold_release(g.team, g.shift, g.day, v_ok);
      end if;
      continue;
    end if;
    -- 🛟 کەم کەس دەستی پێکردووە: لەوانەیە ئینتەرنێت یان سێرڤەر وەستابێت (بڕیار دراوە ← ئاسایی)
    if coalesce(v_open, v_guard) then
      v_all2 := cardinality(v_ids);
      v_ok2 := v_ok;
      if v_all2 < 4 then
        -- شەفتێکی بچووک بە تەنها هیچ نیشان نادات: لەگەڵ ئەو شەفتانەی لە هەمان کاتدا دەست پێ دەکەن
        select coalesce(sum(y.n), 0), coalesce(sum(y.ok), 0) into v_all2, v_ok2
          from public.team_shift_hours h
         cross join lateral (select public.phone_shift_start(h.team, h.shift, g.day) as at) s
         cross join lateral (select count(*) as n, count(*) filter (where p.started) as ok
                               from public._auto_people(h.team, h.shift, g.day) p where p.started or p.marked or p.due_at <= now()) y
         where s.at between g.at - interval '60 minutes' and g.at + interval '60 minutes';
      end if;
      if v_guard and v_all2 >= 4 and v_ok2 * 100 < v_all2 * v_pct then
        insert into public.auto_holds (team, shift, work_date, expected, started, people)
        values (g.team, g.shift, g.day, cardinality(v_ids), v_ok, v_ids)
        on conflict (team, shift, work_date) do update
          set expected = excluded.expected, started = excluded.started, people = excluded.people
          where public.auto_holds.decision is null;
        if v_open is null then
          perform public.notify_user(p.id, 'holds', 'hold-' || g.day || '-' || g.team || '-' || g.shift,
            g.team_name || ' — ' || g.shift_name || ' (' || public.notice_day(g.day) || '): ' || cardinality(v_due)
              || ' کەس دەستیان بە کار نەکردووە. لەوانەیە ئینتەرنێت یان سێرڤەر وەستابێت، بۆیە کەس بە ئامادەنەبوو نەنووسرا. بڕیار لای تۆیە.', true, 48)
            from public.profiles p where p.role = 'admin';
        end if;
        continue;
      end if;
      if v_open then
        perform public._hold_release(g.team, g.shift, g.day, v_ok);
      end if;
    end if;

    insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
    select x, g.shift, g.day, g.team, false, public.auto_absent_note(), now() from unnest(v_due) x
    on conflict (worker_id, shift, work_date) do nothing;
    get diagnostics v_k = row_count;
    v_n := v_n + v_k;
  end loop;
  return v_n;
end;
$$;
revoke all on function public.phone_auto_absent(date) from public, anon, authenticated;

-- ئەوانەی شەفتە ڕاگیراوەکە کە هێشتا بڕیاریان لەسەر نەدراوە (نە دەستی پێکردووە، نە تۆماری هەیە، نە لە مۆڵەتە)
create or replace function public._hold_people(p_team text, p_shift text, p_date date)
returns setof bigint
language sql stable security definer set search_path = public
as $$
  select w.id
    from public.auto_holds h, unnest(h.people) x
    join public.workers w on w.id = x
   where h.team = p_team and h.shift = p_shift and h.work_date = p_date
     and not exists (select 1 from public.attendance a where a.worker_id = x and a.shift = p_shift and a.work_date = p_date)
     and not exists (select 1 from public.duty_sessions d
                      where d.worker_id = x and d.work_date = p_date and (d.shift = p_shift or d.shift is null))
     and not public.on_leave(x, p_shift, p_date);
$$;
revoke all on function public._hold_people(text, text, date) from public, anon, authenticated;

-- 🛟 شەفتە ڕاگیراوەکان کە چاوەڕێی بڕیارن (تەنها سەرپەرشتیار)
create or replace function public.auto_holds_open()
returns jsonb
language sql stable security definer set search_path = public
as $$
  select case when not public.is_admin() then '[]'::jsonb else coalesce((
    select jsonb_agg(jsonb_build_object(
             'team', h.team, 'team_name', t.name, 'shift', h.shift, 'shift_name', s.name, 'day', h.work_date,
             'start', (select x.start_at from public.shift_span(h.team, h.shift, h.work_date) x),
             'expected', cardinality(h.people),
             'closed', public.month_closed(h.work_date),
             'people', coalesce((select jsonb_agg(jsonb_build_object('id', w.id, 'name', w.name, 'job', w.job) order by w.name)
                                   from public._hold_people(h.team, h.shift, h.work_date) p join public.workers w on w.id = p), '[]'::jsonb))
             order by h.work_date desc, t.sort, s.sort)
      from public.auto_holds h join public.teams t on t.key = h.team join public.shifts s on s.key = h.shift
     where h.decision is null), '[]'::jsonb) end;
$$;
revoke all on function public.auto_holds_open() from public, anon;
grant execute on function public.auto_holds_open() to authenticated;

-- بڕیاری سەرپەرشتیار: p_absent نەهاتوون، ئەوانی تری لیستەکە هاتوون → ok | forbidden | not_found | done | closed
create or replace function public.auto_hold_decide(p_team text, p_shift text, p_date date, p_absent bigint[])
returns text
language plpgsql security definer set search_path = public
as $$
declare
  h public.auto_holds%rowtype;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('phone_auto_absent', 0));
  select * into h from public.auto_holds x where x.team = p_team and x.shift = p_shift and x.work_date = p_date for update;
  if not found then
    return 'not_found';
  end if;
  if h.decision is not null then
    return 'done';
  end if;
  if public.month_closed(p_date) then
    return 'closed';
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  select x, p_shift, p_date, p_team, not (x = any (coalesce(p_absent, '{}'::bigint[]))),
         case when x = any (coalesce(p_absent, '{}'::bigint[])) then public.hold_absent_note() end, now()
    from public._hold_people(p_team, p_shift, p_date) x
  on conflict (worker_id, shift, work_date) do nothing;
  update public.auto_holds x set decision = 'decided', decided_by = auth.uid(), decided_by_name = public.my_name(), decided_at = now()
   where x.team = p_team and x.shift = p_shift and x.work_date = p_date;
  delete from public.staff_notices n where n.key = 'hold-' || p_date || '-' || p_team || '-' || p_shift;
  return 'ok';
end;
$$;
revoke all on function public.auto_hold_decide(text, text, date, bigint[]) from public, anon;
grant execute on function public.auto_hold_decide(text, text, date, bigint[]) to authenticated;

-- ── ٤. مۆبایلی نوێ ───────────────────────────────────────────────────

-- لە کاتی شەفتدا داوای مۆبایلی نوێی کرد: وەک «هەوڵ» دەمێنێتەوە (یەک جار بۆ هەر شەفتێک)، چونکە دوای
-- ڕێگەپێدان داواکە لە پرۆفایلەکەدا نامێنێت
create or replace function public._log_new_phone(p_worker bigint, p_at timestamptz)
returns void
language plpgsql security definer set search_path = public
as $$
declare r record;
begin
  for r in
    select ws.shift, x.day, greatest(p_at, s.start_at - interval '60 minutes') as at
      from public.workers w
      join public.worker_shifts ws on ws.worker_id = w.id
     cross join lateral (select public.effective_team(w.id, ws.shift, public.iraq_now()::date) as team) e
     cross join lateral (select public.shift_day(e.team, ws.shift, now()) as day) x
     cross join lateral public.shift_span(e.team, ws.shift, x.day) s
     where w.id = p_worker and w.active and w.job in ('worker', 'driver') and x.day is not null and public.phase2(e.team)
  loop
    update public.start_attempts a set at = least(a.at, r.at)
     where a.worker_id = p_worker and a.shift = r.shift and a.work_date = r.day and a.reason = 'new_phone';
    if not found then
      insert into public.start_attempts (id, worker_id, shift, work_date, at, reason)
      values (gen_random_uuid(), p_worker, r.shift, r.day, r.at, 'new_phone');
    end if;
  end loop;
exception when others then
  raise warning '_log_new_phone: %', sqlerrm;
end;
$$;
revoke all on function public._log_new_phone(bigint, timestamptz) from public, anon, authenticated;

create or replace function public.request_new_device()
returns text
language plpgsql security definer
set search_path = public
as $$
declare v_dev text; v_worker bigint; v_at timestamptz;
begin
  select device_id, worker_id into v_dev, v_worker from profiles where id = auth.uid();
  if not found then return 'not_found'; end if;
  if v_dev is null then return 'not_bound'; end if;
  update profiles set device_request_at = coalesce(device_request_at, now()) where id = auth.uid() returning device_request_at into v_at;
  perform public._log_new_phone(v_worker, v_at);
  return 'ok';
end;
$$;
revoke all on function public.request_new_device() from public, anon;
grant execute on function public.request_new_device() to authenticated;

create or replace function public.reset_device(p_user uuid)
returns text
language plpgsql security definer
set search_path = public
as $$
declare v_worker bigint; v_at timestamptz;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  -- 📱 پێشتر داوای کردبوو: شەفتەکەی ئێستای ناسووتێت (دوای ڕێگەپێدان دەتوانێت دەست پێ بکات)
  select p.worker_id, p.device_request_at into v_worker, v_at from public.profiles p where p.id = p_user;
  if v_at is not null then
    perform public._log_new_phone(v_worker, v_at);
  end if;
  update public.profiles set device_id = null, device_bound_at = null, device_blocked_at = null,
                             device_request_at = null where id = p_user;
  return 'ok';
end;
$$;
revoke all on function public.reset_device(uuid) from public, anon;
grant execute on function public.reset_device(uuid) to authenticated;

-- ── ٥. دەوام: کێ دەستی پێکرد، و داخستن لە کۆتایی شەفتدا ───────────────

alter table public.duty_sessions add column if not exists end_auto boolean not null default false;   -- سێرڤەر دایخست (مۆبایلەکە کۆتایی نەنارد)
alter table public.duty_sessions add column if not exists started_by uuid;                            -- کەسێکی تر بە مۆبایلی خۆی دەستی پێکرد
alter table public.duty_sessions add column if not exists started_by_name text;
create index if not exists duty_sessions_open_idx on public.duty_sessions (work_date) where ended_at is null;

-- لە هەر ١٠ خولەکدا: دەوامی دانەخراو، ١٠ خولەک دوای کۆتایی شەفتەکە (وەڵام: ژمارەیان)
create or replace function public.duty_auto_end()
returns integer
language plpgsql security definer set search_path = public
as $$
declare v_n int;
begin
  update public.duty_sessions d
     set ended_at = greatest(x.started_at, x.at), end_auto = true
    from (select s.id, s.started_at,
                 -- شەفتی بێ کات: دوایین نیشانەی ژیان
                 coalesce(z.end_at, (select max(l.recorded_at) from public.locations l where l.session_id = s.id), s.started_at) as at
            from public.duty_sessions s
           cross join lateral public.shift_span(public.effective_team(s.worker_id, s.shift, s.work_date), s.shift, s.work_date) z
           where s.ended_at is null
             -- ئەوەی کەسێکی تر دەستی پێکردووە مۆبایلێکی نییە کە دایبخات
             and (public.feature_on('auto_end') or s.started_by is not null)
             and now() > coalesce(z.end_at + interval '10 minutes', s.started_at + interval '20 hours')) x
   where d.id = x.id and d.ended_at is null;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke all on function public.duty_auto_end() from public, anon, authenticated;

create or replace function public.post_events_detail(p_events jsonb, p_device text default null)
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare
  -- کرێکار یان چاودێر (پرۆفایلی ستافەکەی)
  v_worker bigint := public.my_staff_id();
  e        jsonb;
  v_at     timestamptz;
  v_n      int := 0;
  v_src    text;
  v_team   text;
  v_shift  text;
  v_exists boolean;
  v_day    date;
  v_why    text;
  v_skip   jsonb := '[]';   -- ئەوەی تۆمار نەکرا، بە هۆکارەوە (ئەپ بە کرێکار دەڵێت)
begin
  if v_worker is null then
    return jsonb_build_object('n', -1, 'skipped', v_skip);
  end if;
  -- مۆبایلێکی تر: هیچ وەرناگیرێت
  if not public.device_ok(p_device) then
    update public.profiles set device_blocked_at = now() where id = auth.uid();
    return jsonb_build_object('n', -2, 'skipped', v_skip);
  end if;
  -- وێنەی سەرەکی هێشتا پەسەند نەکراوە
  if public.feature_on('face_reference')
     and exists (select 1 from public.profiles where id = auth.uid() and role = 'worker')
     and (select face_status from public.workers where id = v_worker) <> 'approved' then
    return jsonb_build_object('n', -3, 'skipped', v_skip);
  end if;
  if jsonb_typeof(p_events) <> 'array' then
    return jsonb_build_object('n', 0, 'skipped', v_skip);
  end if;
  select team into v_team from public.workers where id = v_worker;
  for e in select * from jsonb_array_elements(p_events) loop
    begin
      v_why := null;
      v_at := null;
      -- کات: ئەپ کاتی سێرڤەری بەکارهێناوە (trusted)، یان کاتی مۆبایل (device).
      -- هەرگیز لە داهاتوودا نییە. مۆبایلێک دەکرێت چەند ڕۆژ بێ ئینتەرنێت بێت: تا ٧ ڕۆژ وەردەگیرێت؛
      -- کۆنتر پشتگوێ دەخرێت (پێشتر دەخرایە سەر ڕۆژێکی هەڵە).
      v_at := least((e->>'at')::timestamptz, now() + interval '2 minutes');
      if v_at < now() - interval '7 days' then
        v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'too_old');
        perform public._start_refused(v_worker, e, v_at, 'too_old');
        continue;
      end if;
      -- 🛰 هەوڵی دەستپێکردن بە GPSی ساختە: دەوام دروست ناکات، بەڵام سەرپەرشتیار دەیبینێت
      if e->>'kind' = 'mock' then
        perform public._start_refused(v_worker, e, v_at, 'mock');
        v_n := v_n + 1;
        continue;
      end if;
      v_src := case when coalesce((e->>'trusted')::boolean, false) then 'server' else 'device' end;
      -- تەنها لە کاتی کاردا: لە دەرەوەی کاتی کار هیچ شوێنێک وەرناگیرێت
      select d.shift, true into v_shift, v_exists
        from public.duty_sessions d where d.id = (e->>'session')::uuid and d.worker_id = v_worker;
      if v_exists is null then
        v_shift := (select key from public.shifts where key = e->>'shift');
      end if;
      v_team := public.effective_team(v_worker, v_shift, (v_at at time zone 'Asia/Baghdad')::date);
      if not public.in_work_hours(v_team, v_shift, v_at) then
        if coalesce(v_exists, false) and e->>'kind' = 'end' then
          -- داخستنی دەوام دوای کاتی کار: بەبێ شوێن
          update public.duty_sessions
             set ended_at = case when end_auto then greatest(started_at, v_at) else coalesce(ended_at, greatest(started_at, v_at)) end, end_auto = false
           where id = (e->>'session')::uuid;
          v_n := v_n + 1;
        else
          v_why := case when exists (select 1 from public.team_shift_hours h
                                      where h.team = v_team and h.shift = v_shift
                                        and h.start_time is not null and h.end_time is not null)
                        then 'hours' else 'no_hours' end;
          v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', v_why);
          perform public._start_refused(v_worker, e, v_at, v_why);
        end if;
        v_exists := null;
        continue;
      end if;
      -- قۆناغی ١: دەوامی نوێ وەرناگیرێت (تەنها چاودێر ئامادەنەبوون دەنێرێت)؛ دەوامێکی کراوە دەتوانێت تەواو ببێت
      --   جگە لە چاودێر (supervisor_tracking): دوای ناردنی غیابات ڕێڕەوەکەی تۆمار دەکرێت
      if not public.phase2(v_team) and not coalesce(v_exists, false)
         and not (public.feature_on('supervisor_tracking')
                  and exists (select 1 from public.workers sw where sw.id = v_worker and sw.job = 'supervisor')) then
        v_exists := null;
        v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'phase1');
        continue;
      end if;
      -- ڕۆژی شەفتەکە (شەفتی شەو: دوای نیوەشەویش هەر ڕۆژی دەستپێکەکەیە)
      v_day := coalesce(public.shift_day(v_team, v_shift, v_at), (v_at at time zone 'Asia/Baghdad')::date);
      -- ⏰ دوای کاتەکە هات: دەوام دروست نابێت، ئەو کەسە ئامادەنەبووە
      if not coalesce(v_exists, false) and public.start_too_late(v_worker, v_team, v_shift, v_at) then
        v_exists := null;
        v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'late');
        perform public._start_refused(v_worker, e, v_at, 'late');
        if e->>'kind' = 'start' then
          perform public._late_absent(v_worker, v_team, v_shift, v_day);
        end if;
        continue;
      end if;
      v_exists := null;
      -- دەوامەکە دروست دەکرێت (ئەگەر «start» هێشتا نەگەیشتبێت، یەکەم ڕووداو دروستی دەکات)
      insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, time_source)
      values ((e->>'session')::uuid, v_worker,
              (select key from public.shifts where key = e->>'shift'),
              v_day, v_at, v_src)
      on conflict (id) do nothing;
      if not exists (select 1 from public.duty_sessions d
                      where d.id = (e->>'session')::uuid and d.worker_id = v_worker) then
        -- دەوامی کەسێکی تر
        v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'other_session');
        perform public._start_refused(v_worker, e, v_at, 'other_session');
        continue;
      end if;
      update public.duty_sessions d
         set photo = coalesce(d.photo,
                              case when e->>'photo' like v_worker::text || '/%' then e->>'photo' end),
             time_source = case when e->>'kind' = 'start' then v_src else d.time_source end,
             mocked = d.mocked or coalesce((e->>'mock')::boolean, false),
             liveness = case when e->>'kind' = 'start' and e ? 'liveness'
                             then (e->>'liveness')::boolean else d.liveness end,
             face_score = case when e->>'kind' = 'start' and public.face_of(e) is not null
                               then public.face_of(e) else d.face_score end,
             start_battery = case when e->>'kind' = 'start' and public.battery_of(e) is not null
                                  then public.battery_of(e) else d.start_battery end,
             started_at = least(d.started_at, v_at),
             -- سێرڤەر دایخستبوو (end_auto): کۆتاییە ڕاستەقینەکە جێی دەگرێتەوە
             ended_at = case when e->>'kind' <> 'end' then d.ended_at
                             when d.end_auto then greatest(d.started_at, v_at)
                             else greatest(coalesce(d.ended_at, v_at), v_at) end,
             end_auto = d.end_auto and e->>'kind' <> 'end',
             ended_early = case when e->>'kind' = 'end' and e->>'reason' in ('sick', 'personal', 'other')
                                then true else d.ended_early end,
             end_reason = case when e->>'kind' = 'end' and e->>'reason' in ('sick', 'personal', 'other')
                               then e->>'reason' else d.end_reason end,
             end_note = case when e->>'kind' = 'end' and e ? 'note'
                             then left(nullif(btrim(e->>'note'), ''), 300) else d.end_note end
       where d.id = (e->>'session')::uuid;
      -- وەڵامی «ئێستا لە کوێیە؟» ی ئەدمین/چاودێر (شوێنەکەش وەک خاڵێکی ئاسایی تۆمار دەکرێت)
      if e->>'kind' = 'locate' and e ? 'lat' then
        update public.locate_requests r
           set answered_at = v_at, lat = (e->>'lat')::double precision, lng = (e->>'lng')::double precision,
               accuracy = (e->>'acc')::real
         where r.id = (e->>'request')::bigint and r.worker_id = v_worker and r.answered_at is null;
      end if;
      -- لۆکەیشن کوژایەوە / هەڵکرایەوە
      if e->>'kind' in ('gps_off', 'gps_on') then
        insert into public.gps_events (id, session_id, worker_id, kind, at, battery)
        values ((e->>'id')::uuid, (e->>'session')::uuid, v_worker,
                case when e->>'kind' = 'gps_off' then 'off' else 'on' end, v_at, public.battery_of(e))
        on conflict (id) do nothing;
        v_n := v_n + 1;
        continue;
      end if;
      -- پشکنینی لەناکاو: داواکردن (کاتی خۆی) و وەڵام (سێلفی)
      if e->>'kind' = 'check_request' then
        insert into public.presence_checks (id, session_id, worker_id, requested_at, window_minutes, reason, still_minutes)
        values ((e->>'check')::uuid, (e->>'session')::uuid, v_worker, v_at,
                least(greatest(coalesce((e->>'window')::int, 10), 1), 120),
                case when exists (select 1 from public.remote_checks rc
                                   where rc.id = (e->>'check')::uuid and rc.worker_id = v_worker) then 'together'
                     when e->>'reason' = 'stationary' then 'stationary' else 'random' end,
                case when e->>'reason' = 'stationary' then least(greatest(coalesce((e->>'still')::int, 0), 0), 1440) end)
        on conflict (id) do nothing;
        v_n := v_n + 1;
        continue;
      end if;
      if e->>'kind' = 'check_reply' then
        update public.presence_checks c
           set answered_at = coalesce(c.answered_at, v_at),
               photo = coalesce(c.photo, case when e->>'photo' like v_worker::text || '/%' then e->>'photo' end),
               liveness = coalesce(c.liveness, (e->>'liveness')::boolean),
               face_score = coalesce(c.face_score, public.face_of(e))
         where c.id = (e->>'check')::uuid and c.worker_id = v_worker;
      end if;
      if e ? 'lat' and e ? 'lng' and e->>'lat' is not null and e->>'lng' is not null then
        insert into public.locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy, time_source, mocked, battery)
        values ((e->>'id')::uuid, (e->>'session')::uuid, v_worker,
                case when e->>'kind' in ('start', 'end') then e->>'kind'
                     when e->>'kind' = 'check_reply' then 'check' else 'track' end, v_at,
                (e->>'lat')::double precision, (e->>'lng')::double precision, (e->>'acc')::real, v_src,
                coalesce((e->>'mock')::boolean, false), public.battery_of(e))
        on conflict (id) do nothing;
      end if;
      v_n := v_n + 1;
    exception when others then
      raise warning 'post_events: skipped bad event %: %', e, sqlerrm;
      v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'error');
      perform public._start_refused(v_worker, e, v_at, 'error');
    end;
  end loop;
  return jsonb_build_object('n', v_n, 'skipped', v_skip);
end;$$;
revoke all on function public.post_events_detail(jsonb, text) from public, anon;
grant execute on function public.post_events_detail(jsonb, text) to authenticated;

create or replace function public.submit_attendance(p_team text, p_shift text, p_absent bigint[], p_date date default null,
  p_lat double precision default null, p_lng double precision default null, p_acc real default null,
  p_at timestamptz default null, p_trusted boolean default true)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_admin    boolean := public.is_admin();
  v_at       timestamptz := public.action_time(p_at);   -- کاتی ڕاستەقینەی ناردن (بێ ئینتەرنێت: لە ئەپەوە)
  v_now      timestamp := v_at at time zone 'Asia/Baghdad';
  v_date     date := coalesce(p_date, v_now::date);
  v_sent     public.submissions%rowtype;
  v_deadline time;
  v_total    int;
  v_absent   int;
  v_point    text;
  v_start    timestamptz;   -- دەستپێکی شەفت ئەگەر خۆکار بێت (null: هەموو کەس لە لیستی چاودێردایە)
begin
  if not public.can_team(p_team) then
    return 'forbidden';
  end if;
  if not exists (select 1 from public.shifts s where s.key = p_shift) then
    return 'invalid';
  end if;
  if v_at is null then
    return 'too_old';
  end if;
  if not v_admin and p_at is not null then
    v_date := v_now::date;
  end if;
  -- دوو ناردن لە هەمان کاتدا: یەکەمیان دەبڕێتەوە
  perform pg_advisory_xact_lock(hashtextextended('submit/' || p_team || '/' || p_shift || '/' || v_date, 0));
  select h.deadline into v_deadline from public.team_shift_hours h where h.team = p_team and h.shift = p_shift;
  if not v_admin then
    if v_date <> v_now::date then
      return 'forbidden';
    end if;
    -- 🔒 یەک جار دەنێردرێت
    select * into v_sent from public.submissions sb
     where sb.team = p_team and sb.shift = p_shift and sb.work_date = v_date;
    if found then
      -- هەمان ناردن کە وەڵامەکەی نەگەیشتبووە مۆبایل
      return case when p_at is not null and v_sent.submitted_by = auth.uid()
                       and abs(extract(epoch from v_sent.submitted_at - v_at)) < 300 then 'ok' else 'sent' end;
    end if;
    if public.month_closed(v_date) then
      return 'month_closed';
    end if;
    if v_deadline is not null and v_now::time > v_deadline and public.feature_on('absence_deadline') then
      return 'closed';
    end if;
    v_point := public.point_check(public.my_staff_id(), p_lat, p_lng, p_acc);
    if v_point <> 'ok' then
      return v_point;
    end if;
  end if;

  v_start := public.phone_shift_start(p_team, p_shift, v_date);
  create temporary table if not exists _roster (worker_id bigint primary key) on commit drop;
  truncate _roster;
  insert into _roster
  select w.id
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where public.effective_team(w.id, p_shift, v_date) = p_team
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and not public.on_leave(w.id, p_shift, v_date)
     and (v_start is null or not coalesce(public.phone_ready_for(w.id, p_team, p_shift, v_date), false) or w.id = any (coalesce(p_absent, '{}'::bigint[])))
     and (w.active or exists (select 1 from public.attendance a
                               where a.worker_id = w.id and a.shift = p_shift and a.work_date = v_date));

  select count(*) into v_total from _roster;
  if v_total = 0 and not public.phase2(p_team) then
    return 'empty';
  end if;

  update public.attendance a set present = true, note = null, marked_at = now()
   where a.work_date = v_date and a.shift = p_shift and a.team = p_team and not a.present
     and v_start is not null and public.phone_ready_for(a.worker_id, p_team, p_shift, v_date)
     and a.note is distinct from public.review_absent_note()   -- بڕیاری سەرپەرشتیار دەمێنێتەوە
     and not (a.worker_id = any (coalesce(p_absent, '{}'::bigint[])))
     and exists (select 1 from public.duty_sessions d
                  where d.worker_id = a.worker_id and d.work_date = v_date and (d.shift = p_shift or d.shift is null));

  insert into public.attendance (worker_id, shift, work_date, team, present)
  select r.worker_id, p_shift, v_date, p_team,
         not (r.worker_id = any (coalesce(p_absent, '{}'::bigint[])))
    from _roster r
  on conflict (worker_id, shift, work_date)
    do update set present = excluded.present, team = excluded.team,
                  marked_at = case when public.attendance.present is distinct from excluded.present
                                   then now() else public.attendance.marked_at end,
                  note = case when excluded.present then null else public.attendance.note end;

  select count(*) into v_absent
    from public.attendance a
   where a.team = p_team and a.shift = p_shift and a.work_date = v_date and not a.present;

  if p_lat is null or p_lng is null or abs(p_lat) > 90 or abs(p_lng) > 180 then
    p_lat := null; p_lng := null; p_acc := null;
  end if;
  insert into public.submissions (team, shift, work_date, submitted_by, submitted_by_name, submitted_at, absent_count, total_count,
                                  lat, lng, accuracy, received_at, device_time)
  values (p_team, p_shift, v_date, auth.uid(), public.my_name(), v_at, v_absent, v_total, p_lat, p_lng, p_acc,
          case when p_at is not null then now() end, p_at is not null and not coalesce(p_trusted, false))
  on conflict (team, shift, work_date)
    do update set submitted_by = excluded.submitted_by, submitted_by_name = excluded.submitted_by_name,
                  submitted_at = excluded.submitted_at,
                  received_at = excluded.received_at, device_time = excluded.device_time,
                  lat = excluded.lat, lng = excluded.lng, accuracy = excluded.accuracy,
                  absent_count = excluded.absent_count, total_count = excluded.total_count;
  if v_date = v_now::date and public.my_staff_id() is not null
     and exists (select 1 from public.workers w where w.id = public.my_staff_id() and w.job = 'supervisor' and w.active)
     and exists (select 1 from public.worker_shifts ws where ws.worker_id = public.my_staff_id() and ws.shift = p_shift)
     and not public.on_leave(public.my_staff_id(), p_shift, v_date) then
    insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
    values (public.my_staff_id(), p_shift, v_date, 'supervisors', true, null, now())
    on conflict (worker_id, shift, work_date) do nothing;
  end if;
  return 'ok';
end;$$;
revoke all on function public.submit_attendance(text, text, bigint[], date, double precision, double precision, real, timestamptz, boolean) from public, anon;
grant execute on function public.submit_attendance(text, text, bigint[], date, double precision, double precision, real, timestamptz, boolean) to authenticated;

-- ── ٦. دەستپێکردن بۆ کەسێکی تر ────────────────────────────────────────

-- ئایا من دەتوانم لەم شەفت و ڕۆژەدا بۆ ئەم کەسە دەست پێ بکەم؟
create or replace function public._can_start_for(p_worker bigint, p_shift text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
                  where w.id = p_worker and w.active and w.job in ('worker', 'driver'))
     and p_worker is distinct from public.my_staff_id()
     and (public.is_admin()
          -- چاودێری تیمەکە (تیمی ئەو ڕۆژەی، نەک تەنها تیمی خۆی)
          or (public.feature_on('start_by_supervisor') and public.is_supervisor() and public.can_team(public.effective_team(p_worker, p_shift, p_date)))
          -- شۆفێری هەمان تیم و هەمان شەفت
          or (public.feature_on('start_by_driver')
              and exists (select 1 from public.workers me join public.worker_shifts ms on ms.worker_id = me.id and ms.shift = p_shift
                           where me.id = public.my_staff_id() and me.active and me.job = 'driver'
                             and public.effective_team(me.id, p_shift, p_date) = public.effective_team(p_worker, p_shift, p_date))));
$$;
revoke all on function public._can_start_for(bigint, text, date) from public, anon, authenticated;

-- بۆ بارکردنی وێنەکە: لە هەر شەفتێکی ئەم هەفتەیەدا (بێ ئینتەرنێت: وێنەکە لەوانەیە دوای ڕۆژێک بگات)
create or replace function public.can_start_for(p_worker bigint)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.worker_shifts ws, generate_series(0, 7) i
                  where ws.worker_id = p_worker and public._can_start_for(p_worker, ws.shift, public.iraq_now()::date - i));
$$;
revoke all on function public.can_start_for(bigint) from public, anon;
grant execute on function public.can_start_for(bigint) to authenticated;

drop policy if exists selfies_upload on storage.objects;
create policy selfies_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'selfies'
              and ((public.my_staff_id() is not null and (storage.foldername(objects.name))[1] = public.my_staff_id()::text)
                   or ((storage.foldername(objects.name))[1] ~ '^\d{1,18}$'
                       and public.can_start_for(((storage.foldername(objects.name))[1])::bigint))));

-- 🤝 چاودێر یان شۆفێر بۆ کەسێک دەست پێ دەکات (p_id لە مۆبایلەکەوە دێت: ناردنی دووبارە هەمان دەوامە)
-- → ok | started (پێشتر دەستی پێکردووە) | late | hours | no_hours | phase1 | leave | closed | no_photo | forbidden | too_old | other_device | invalid
create or replace function public.start_for(p_id uuid, p_worker bigint, p_shift text, p_at timestamptz default null, p_trusted boolean default true,
    p_lat double precision default null, p_lng double precision default null, p_acc real default null,
    p_photo text default null, p_mock boolean default false, p_device text default null)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_at   timestamptz := public.action_time(p_at);
  v_day  date;
  v_team text;
  v_src  text := case when p_at is null or coalesce(p_trusted, false) then 'server' else 'device' end;
begin
  if p_id is null or p_worker is null or p_shift is null then
    return 'invalid';
  end if;
  if exists (select 1 from public.duty_sessions d where d.id = p_id) then
    return case when exists (select 1 from public.duty_sessions d where d.id = p_id and d.worker_id = p_worker and d.started_by = auth.uid())
                then 'ok' else 'invalid' end;
  end if;
  if v_at is null then
    return 'too_old';
  end if;
  if not public.device_ok(p_device) then
    return 'other_device';
  end if;
  v_day := (v_at at time zone 'Asia/Baghdad')::date;
  v_team := public.effective_team(p_worker, p_shift, v_day);
  if not public._can_start_for(p_worker, p_shift, v_day) then
    return 'forbidden';
  end if;
  if not public.phase2(v_team) then
    return 'phase1';
  end if;
  if not public.in_work_hours(v_team, p_shift, v_at) then
    return case when exists (select 1 from public.team_shift_hours h
                              where h.team = v_team and h.shift = p_shift and h.start_time is not null and h.end_time is not null)
                then 'hours' else 'no_hours' end;
  end if;
  v_day := coalesce(public.shift_day(v_team, p_shift, v_at), v_day);
  if public.month_closed(v_day) then
    return 'closed';
  end if;
  if public.on_leave(p_worker, p_shift, v_day) then
    return 'leave';
  end if;
  -- دوو کەس لە هەمان کاتدا: یەکەمیان دەبڕێتەوە
  perform pg_advisory_xact_lock(hashtextextended('start/' || p_worker || '/' || p_shift || '/' || v_day, 0));
  if exists (select 1 from public.duty_sessions d
              where d.worker_id = p_worker and d.work_date = v_day and (d.shift = p_shift or d.shift is null)
                and (d.ended_at is null or d.end_auto)) then
    return 'started';
  end if;
  if public.feature_on('checkin_selfie') and coalesce(p_photo, '') not like p_worker::text || '/%' then
    return 'no_photo';
  end if;
  if public.start_too_late(p_worker, v_team, p_shift, v_at) then
    insert into public.start_attempts (id, worker_id, shift, work_date, at, reason, lat, lng, accuracy)
    values (p_id, p_worker, p_shift, v_day, v_at, 'late', p_lat, p_lng, p_acc) on conflict (id) do nothing;
    perform public._late_absent(p_worker, v_team, p_shift, v_day);
    return 'late';
  end if;
  insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, time_source, photo, mocked, started_by, started_by_name)
  values (p_id, p_worker, p_shift, v_day, v_at, v_src, case when p_photo like p_worker::text || '/%' then p_photo end, coalesce(p_mock, false),
          auth.uid(), coalesce((select w.name from public.workers w where w.id = public.my_staff_id()), public.my_name()));
  if abs(p_lat) <= 90 and abs(p_lng) <= 180 then
    insert into public.locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy, time_source, mocked)
    values (gen_random_uuid(), p_id, p_worker, 'start', v_at, p_lat, p_lng, p_acc, v_src, coalesce(p_mock, false));
  end if;
  return 'ok';
end;
$$;
revoke all on function public.start_for(uuid, bigint, text, timestamptz, boolean, double precision, double precision, real, text, boolean, text) from public, anon;
grant execute on function public.start_for(uuid, bigint, text, timestamptz, boolean, double precision, double precision, real, text, boolean, text) to authenticated;

-- 🚛 شۆفێر: کێ لە تیمەکەم لەم شەفتەدا هێشتا دەستی پێ نەکردووە؟ (ئەوانەی خۆیان ناتوانن سەرەتا)
create or replace function public.start_people()
returns table (worker_id bigint, name text, job text, shift text, shift_name text, phone_state text, start_until timestamptz)
language sql stable security definer set search_path = public
as $$
  with mine as (
    select ws.shift, e.team, x.day
      from public.workers me
      join public.worker_shifts ws on ws.worker_id = me.id
     cross join lateral (select public.effective_team(me.id, ws.shift, public.iraq_now()::date) as team) e
     cross join lateral (select public.shift_day(e.team, ws.shift, now()) as day) x
     where me.id = public.my_staff_id() and me.active and me.job = 'driver'
       and public.feature_on('start_by_driver') and x.day is not null and public.phase2(e.team)
  )
  select w.id, w.name, w.job, m.shift, s.name, public.phone_state(w.id), public.start_until(w.id, m.team, m.shift, m.day)
    from mine m
    join public.shifts s on s.key = m.shift
    join public.worker_shifts ws on ws.shift = m.shift
    join public.workers w on w.id = ws.worker_id and w.active and w.job in ('worker', 'driver') and w.id <> public.my_staff_id()
   where public.effective_team(w.id, m.shift, m.day) = m.team
     and not public.on_leave(w.id, m.shift, m.day)
     and not exists (select 1 from public.duty_sessions d
                      where d.worker_id = w.id and d.work_date = m.day and (d.shift = m.shift or d.shift is null))
   order by s.sort, public.phone_state(w.id) = 'ready', w.name;
$$;
revoke all on function public.start_people() from public, anon;
grant execute on function public.start_people() to authenticated;

-- ── ٧. ئەوەی کرێکار، چاودێر و سەرپەرشتیار دەیبینن ─────────────────────

create or replace function public.me()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'id', p.id, 'name', p.name, 'phone', p.phone, 'role', p.role,
           'teams', coalesce((select jsonb_agg(t.key order by t.sort)
                                from public.teams t where public.can_team(t.key)), '[]'::jsonb),
           'staff', (select jsonb_build_object('id', w.id, 'name', w.name, 'photo', w.photo, 'job', w.job)
                       from public.workers w where w.id = p.worker_id and p.role in ('worker', 'supervisor')),
           'worker', (select jsonb_build_object(
                               'id', w.id, 'name', w.name, 'team', w.team, 'active', w.active, 'phone', w.phone,
                               'job', w.job, 'title', btrim(coalesce(w.title, '')), 'photo', w.photo,
                               'face_ref', w.face_ref, 'face_status', w.face_status,
                               -- پشکنینی مۆبایلی وەستاو نییە: شۆفێری کابیسە (چاوەڕێی زبڵدان دەکات) و پاسەوان
                               'no_still_check', (w.job = 'driver' and (w.team = 'compactor' or coalesce(w.title, '') like '%کابیسە%'))
                                                 or coalesce(w.title, '') like '%پاسەوان%',
                               -- ڕێڕەوی ورد: کرێکار و چاودێر لە تیمێکی detailed_tracking (شۆفێر نا)
                               'detailed', public.feature_on('detailed_tracking') and w.job in ('worker', 'supervisor')
                                           and coalesce((select t.detailed_tracking from public.teams t where t.key = w.team), true),
                               -- ستافی ئیدارە تیمی نییە (تیمەکەی تەنها جێگرەوەیە): شوێنەکەی ئیدارەیە
                               'team_name', case when w.job = 'staff'
                                                 then 'ئیدارە' || coalesce(' — ' || nullif(btrim(w.payroll_group), ''), '')
                                                 else (select t.name from public.teams t where t.key = w.team) end,
                               -- 🚦 قۆناغی ٢: خۆی دوگمەی کار دادەگرێت
                               'self_attendance', coalesce((select bool_or(public.phase2(public.effective_team(w.id, ws.shift, public.iraq_now()::date)))
                                                              from public.worker_shifts ws where ws.worker_id = w.id), public.phase2(w.team)),
                               -- کاتەکان و 'self' هی ئەو تیمەیە کە ئەمڕۆ ئەم شەفتەی تێدایە (کەسێک دەکرێت لە دوو تیمدا بێت)
                               'shifts', coalesce((select jsonb_agg(jsonb_build_object(
                                                     'key', s.key, 'name', s.name,
                                                     'start', to_char(h.start_time, 'HH24:MI'),
                                                     'end', to_char(h.end_time, 'HH24:MI'),
                                                     'self', public.phase2(e.team)) order by s.sort)
                                                    from public.worker_shifts ws
                                                    join public.shifts s on s.key = ws.shift
                                                   cross join lateral (select public.effective_team(w.id, ws.shift, public.iraq_now()::date) as team) e
                                                    left join public.team_shift_hours h on h.team = e.team and h.shift = ws.shift
                                                   where ws.worker_id = w.id), '[]'::jsonb))
                        from public.workers w
                       where w.id = p.worker_id and p.role in ('worker', 'supervisor')))
    from public.profiles p where p.id = auth.uid();
$$;
revoke all on function public.me() from public, anon;
grant execute on function public.me() to authenticated;

drop function if exists public.my_teams();
create or replace function public.my_teams()
returns table (key text, name text, self_attendance boolean, phone_auto boolean)
language sql stable security definer set search_path = public
as $$
  select t.key, t.name, public.phase2(t.key), public.auto_team(t.key) from public.teams t where public.can_team(t.key) order by t.sort, t.key;
$$;
revoke all on function public.my_teams() from public, anon;
grant execute on function public.my_teams() to authenticated;

-- ئەمڕۆی من: day و start_until (تا کەی دەتوانم دەست پێ بکەم؛ null = سنووری نییە)، started_at/started_by
drop function if exists public.my_today();
create or replace function public.my_today()
returns table (shift text, shift_name text, status text, note text, day date, start_until timestamptz, started_at timestamptz, started_by text)
language sql stable security definer set search_path = public
as $$
  select ws.shift, s.name,
         case when public.on_leave(w.id, ws.shift, d.day) then 'leave'
              when a.present then 'present'
              when a.present = false then 'absent'
              else 'pending' end,
         case when a.present = false then a.note end,
         d.day, public.start_until(w.id, public.effective_team(w.id, ws.shift, d.day), ws.shift, d.day),
         x.started_at, x.started_by_name
    from public.workers w
   cross join (select public.iraq_now()::date as day) d
    join public.worker_shifts ws on ws.worker_id = w.id
    join public.shifts s on s.key = ws.shift
    left join public.attendance a
           on a.worker_id = w.id and a.shift = ws.shift and a.work_date = d.day
    left join lateral (select ds.started_at, ds.started_by_name from public.duty_sessions ds
                        where ds.worker_id = w.id and ds.work_date = d.day and (ds.shift = ws.shift or ds.shift is null)
                        order by ds.started_at limit 1) x on true
   where w.id = public.my_staff_id()
   order by s.sort;
$$;
revoke all on function public.my_today() from public, anon;
grant execute on function public.my_today() to authenticated;

-- ⏰ ئەو شەفتانەی لە هەفتەی داهاتوودا خۆم دەستیان پێ دەکەم. مۆبایلەکە داخستنی دوگمەکە و بیرخستنەوەکانی لەمەوە
-- دادەنێت (بێ ئینتەرنێتیش). ڕۆژی پشوو و مۆڵەت تێیدا نین؛ until = null: سنووری نییە
create or replace function public.my_starts()
returns jsonb
language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
           'from', d.day - 1, 'to', d.day + 7, 'late', public.late_minutes(),
           'starts', coalesce((
             select jsonb_agg(jsonb_build_object('day', x.day, 'shift', ws.shift, 'name', s.name, 'at', h.start_at, 'end', h.end_at,
                                                 'until', public.start_until(w.id, x.team, ws.shift, x.day),
                                                 'started', exists (select 1 from public.duty_sessions ds
                                                                     where ds.worker_id = w.id and ds.work_date = x.day
                                                                       and (ds.shift = ws.shift or ds.shift is null)))
                              order by h.start_at, s.sort)
               from public.workers w
               join public.worker_shifts ws on ws.worker_id = w.id
               join public.shifts s on s.key = ws.shift
              cross join generate_series(-1, 7) i
              cross join lateral (select d.day + i as day, public.effective_team(w.id, ws.shift, d.day + i) as team) x
              cross join lateral public.shift_span(x.team, ws.shift, x.day) h
              where w.id = public.my_staff_id() and w.active and w.job in ('worker', 'driver')
                and h.end_at > now() and public.phase2(x.team) and public.work_day(x.team, x.day)
                and not public.on_leave(w.id, ws.shift, x.day)), '[]'::jsonb))
    from (select public.iraq_now()::date as day) d;
$$;
revoke all on function public.my_starts() from public, anon;
grant execute on function public.my_starts() to authenticated;

drop function if exists public.roster(text, text, date);   -- ستوونێکی نوێ لە وەڵامەکەدا
create or replace function public.roster(p_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, phone text, present boolean, started_at timestamptz, on_leave boolean,
               has_phone boolean, ended_early_at timestamptz, end_reason text, borrowed_from text, lent_to text,
               replaces_name text, assignment_id bigint, absent_note text, job text, phone_state text, started_by text, start_until timestamptz)
language sql stable security definer set search_path = public
as $$
  with f as (
    select public.phase2(p_team) as two, public.auto_team(p_team) as auto,
           public.phone_shift_start(p_team, p_shift, coalesce(p_date, public.iraq_now()::date)) as at
  ), x as (
    select w.*, public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) as eff,
           public.shift_team(w.id, p_shift) as home
      from public.workers w
  )
  select w.id, w.name, w.phone, a.present,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
             and (d.shift = p_shift or d.shift is null)),
         public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)),
         -- 📱 لە قۆناغی ٢ـدا: ئایا خۆی دەستپێکردن تۆمار دەکات؟ ئەگەر نا، چاودێر دەینێرێت (ئەپی کۆنیش وای دەبینێت)
         case when w.job = 'supervisor' or not f.two then w.has_phone
              when f.auto then f.at is not null and coalesce(public.phone_ready_for(w.id, p_team, p_shift, coalesce(p_date, public.iraq_now()::date)), false)
              else ps.st = 'ready' end,
         ee.ended_at, ee.end_reason,
         -- جێگرەوە: لە تیمێکی ترەوە هاتووە / ئەمڕۆ لە تیمێکی ترە (ناوی تیم)
         case when w.home <> p_team then (select t.name from public.teams t where t.key = w.home) end,
         case when w.home = p_team and w.eff <> p_team then (select t.name from public.teams t where t.key = w.eff) end,
         asg.replaces_name, asg.id, case when not a.present then a.note end,
         w.job,
         ps.st,
         -- 🤝 کەسێکی تر بە مۆبایلی خۆی دەستی پێکردووە
         (select d.started_by_name from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date) and (d.shift = p_shift or d.shift is null)
           order by d.started_at limit 1),
         -- ⏰ ئەمڕۆ: دوا کاتی دەستپێکردن (null = سنووری نییە)
         case when f.two and w.eff = p_team and coalesce(p_date, public.iraq_now()::date) = public.iraq_now()::date
              then public.start_until(w.id, p_team, p_shift, public.iraq_now()::date) end
    from x w
   cross join f
   cross join lateral (select case when w.job <> 'supervisor' then public.phone_state(w.id) end as st) ps
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
    left join lateral (
           select g.id, r.name as replaces_name from public.assignments g
             left join public.workers r on r.id = g.replaces_worker
            where g.worker_id = w.id and g.work_date = coalesce(p_date, public.iraq_now()::date)
              and (g.shift is null or g.shift = p_shift)
            order by g.created_at desc limit 1) asg on true
    left join public.attendance a
           on a.worker_id = w.id and a.shift = p_shift
          and a.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select d.ended_at, d.end_reason from public.duty_sessions d
            where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
              and (d.shift = p_shift or d.shift is null) and d.ended_early
            order by d.ended_at desc limit 1) ee on true
   where (w.home = p_team or w.eff = p_team)
     and public.can_team(p_team)
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and (w.active or a.worker_id is not null)
   order by (w.home <> p_team), w.name;$$;
revoke all on function public.roster(text, text, date) from public, anon;
grant execute on function public.roster(text, text, date) to authenticated;

drop function if exists public.duty_overview(text, date);
create or replace function public.duty_overview(p_team text, p_date date default null)
returns TABLE(worker_id bigint, name text, started_at timestamptz, ended_at timestamptz, points integer, last_at timestamptz, last_lat double precision, last_lng double precision, photo text, face_ref text, liveness boolean, device_time boolean, end_reason text, end_note text, has_phone boolean, on_leave boolean, job text, home_team text, mocked integer, start_battery integer, last_battery integer, last_battery_at timestamptz, face_score real, last_acc real, phone_state text, started_by text)
language sql stable security definer set search_path = public
as $$
  select w.id, w.name,
         min(d.started_at), max(d.ended_at),
         (select count(*)::int from public.locations l
           join public.duty_sessions d2 on d2.id = l.session_id
          where l.worker_id = w.id and d2.work_date = coalesce(p_date, public.iraq_now()::date)),
         last.recorded_at, last.lat, last.lng,
         (array_agg(d.photo order by d.started_at) filter (where d.photo is not null))[1],
         w.face_ref,
         (array_agg(d.liveness order by d.started_at) filter (where d.photo is not null))[1],
         -- هیچ کاتێک بە کاتی مۆبایل تۆمار کراوە؟
         coalesce(bool_or(d.time_source = 'device'), false)
           or exists (select 1 from public.locations l2
                       join public.duty_sessions d4 on d4.id = l2.session_id
                      where l2.worker_id = w.id and l2.time_source = 'device'
                        and d4.work_date = coalesce(p_date, public.iraq_now()::date)),
         (array_agg(d.end_reason order by d.ended_at desc) filter (where d.ended_early))[1],
         (array_agg(d.end_note order by d.ended_at desc) filter (where d.ended_early))[1],
         case when w.job = 'supervisor' or not public.phase2(p_team) then w.has_phone
              else public.phone_state(w.id) = 'ready' end,
         public.on_leave(w.id, null, coalesce(p_date, public.iraq_now()::date))
           or exists (select 1 from public.worker_shifts x
                       where x.worker_id = w.id and public.on_leave(w.id, x.shift, coalesce(p_date, public.iraq_now()::date))),
         w.job,
         -- تیمی خۆی: ئەگەر یەکێک لە شەفتەکانی سەر بەم تیمە بێت، جێگرەوە نییە
         case when exists (select 1 from public.worker_shifts x where x.worker_id = w.id and coalesce(x.team, w.team) = p_team)
              then p_team else w.team end,
         -- چەند خاڵ بە GPSی ساختە نێردراوە
         (select count(*)::int from public.locations l5
           join public.duty_sessions d5 on d5.id = l5.session_id
          where l5.worker_id = w.id and l5.mocked and d5.work_date = coalesce(p_date, public.iraq_now()::date))
           + case when bool_or(d.mocked) then 1 else 0 end,
         -- 🔋 باتری لە دەستپێکردن و دوایین باتری ناردراو
         (array_agg(d.start_battery order by d.started_at) filter (where d.start_battery is not null))[1]::int,
         bat.battery::int, bat.recorded_at,
         -- 🤖 نمرەی بەراوردی سێلفیی دەستپێکردن
         (array_agg(d.face_score order by d.started_at) filter (where d.photo is not null))[1],
         -- 🎯 وردی دوایین شوێن (±مەتر)
         last.accuracy,
         case when w.job <> 'supervisor' then public.phone_state(w.id) end,
         -- 🤝 کەسێکی تر بە مۆبایلی خۆی دەستی پێکردووە
         (array_agg(d.started_by_name order by d.started_at) filter (where d.started_by is not null))[1]
    from public.workers w
    left join public.duty_sessions d
           on d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select l.recorded_at, l.lat, l.lng, l.accuracy
             from public.locations l
             join public.duty_sessions d3 on d3.id = l.session_id
            where l.worker_id = w.id and d3.work_date = coalesce(p_date, public.iraq_now()::date)
            order by l.recorded_at desc limit 1) last on true
    left join lateral (
           select l.battery, l.recorded_at
             from public.locations l
             join public.duty_sessions d6 on d6.id = l.session_id
            where l.worker_id = w.id and l.battery is not null
              and d6.work_date = coalesce(p_date, public.iraq_now()::date)
            order by l.recorded_at desc limit 1) bat on true
   where (public.effective_team(w.id, null, coalesce(p_date, public.iraq_now()::date)) = p_team
          or exists (select 1 from public.worker_shifts x where x.worker_id = w.id
                       and public.effective_team(w.id, x.shift, coalesce(p_date, public.iraq_now()::date)) = p_team)
          -- چاودێری ئەم تیمە لەسەر نەخشەی تیمەکەشی
          or (w.job = 'supervisor' and exists (select 1 from public.supervisor_teams st
                                                 join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                                                where p.worker_id = w.id and st.team = p_team)))
     and w.active and public.can_team(p_team) and w.job <> 'staff'
     and (public.is_admin() or public.feature_on('supervisor_map'))
   group by w.id, w.name, w.face_ref, w.has_phone, w.job, w.team, last.recorded_at, last.lat, last.lng, last.accuracy,
            bat.battery, bat.recorded_at
   order by min(d.started_at) nulls last, w.name;$$;
revoke all on function public.duty_overview(text, date) from public, anon;
grant execute on function public.duty_overview(text, date) to authenticated;

create or replace function public.request_locate(p_worker bigint)
returns bigint
language plpgsql security definer
set search_path = public
as $$
declare v_id bigint;
begin
  if not (public.is_admin() or (public.can_worker(p_worker) and public.feature_on('supervisor_map'))) then
    return -1;
  end if;
  if not exists (select 1 from public.duty_sessions d
                  where d.worker_id = p_worker and d.ended_at is null and d.started_by is null
                    and d.work_date = public.iraq_now()::date) then
    return -2;
  end if;
  insert into public.locate_requests (worker_id, requested_by_name) values (p_worker, public.my_name())
  returning id into v_id;
  return v_id;
end;
$$;
revoke all on function public.request_locate(bigint) from public, anon;
grant execute on function public.request_locate(bigint) to authenticated;

create or replace function public.location_gaps_all(p_date date default null)
returns table (worker_id bigint, name text, team text, kind text, from_at timestamptz, to_at timestamptz, minutes int, battery int)
language sql stable security definer set search_path = public
as $$
  with day as (select coalesce(p_date, public.iraq_now()::date) as d,
                      2 * coalesce((public.features()->>'location_interval')::int, 20) + 5 as quiet),
  sess as (
    select ds.*, w.name as wname, t.team as wteam,
           (ds.work_date + h.end_time + case when h.end_time <= h.start_time then interval '1 day' else interval '0' end)
             at time zone 'Asia/Baghdad' as shift_end
      from day
      join public.duty_sessions ds on ds.work_date = day.d and ds.started_by is null   -- بە مۆبایلی کەسێکی تر: شوێنی بەردەوامی نییە
      join public.workers w on w.id = ds.worker_id
     cross join lateral (select public.effective_team(w.id, ds.shift, ds.work_date) as team) t
      left join public.team_shift_hours h on h.team = t.team and h.shift = ds.shift
                                         and h.start_time is not null and h.end_time is not null
  ),
  offs as (
    select s.id, s.worker_id, s.wname, s.wteam, g.at as from_at,
           -- 🔋 باتری کاتی کوژاندنەوە (یان دوایین باتری پێش ئەوە)
           coalesce(g.battery::int, (select l.battery from public.locations l
                                      where l.session_id = g.session_id and l.recorded_at <= g.at and l.battery is not null
                                      order by l.recorded_at desc limit 1)::int) as battery,
           coalesce(b.at, s.ended_at) as to_at,
           -- هێشتا هەڵنەکراوەتەوە (سێرڤەر دایخستبێت: مۆبایلەکە هیچی نەناردووە)
           b.at is null and (s.ended_at is null or s.end_auto) as open
      from public.gps_events g join sess s on s.id = g.session_id
     cross join lateral (select min(g2.at) as at from public.gps_events g2
                          where g2.session_id = g.session_id and g2.kind = 'on' and g2.at > g.at) b
     where g.kind = 'off'
  ),
  silent as (
    select s.worker_id, s.wname, s.wteam, s.shift_end,
           coalesce((select max(l.recorded_at) from public.locations l where l.session_id = s.id), s.started_at) as last_at,
           -- 🔋 دوایین باتری پێش پچڕانی ئینتەرنێت/شوێن
           coalesce((select l.battery from public.locations l
                      where l.session_id = s.id and l.battery is not null order by l.recorded_at desc limit 1)::int,
                    s.start_battery::int) as battery
      from sess s
     where (s.ended_at is null or s.end_auto) and s.shift_end is not null
       and public.feature_on('location_tracking')
       -- ئەگەر لۆکەیشنی کوژاوە بێت پێشتر وەک gps_off دەردەکەوێت
       and not exists (select 1 from offs o where o.id = s.id and o.open)
  )
  select o.worker_id, o.wname, o.wteam, 'gps_off', o.from_at, o.to_at,
         greatest(1, round(extract(epoch from coalesce(o.to_at, now()) - o.from_at) / 60))::int, o.battery
    from offs o
  union all
  -- لە کاتی کاردا: تا ئێستا؛ دوای کۆتایی شەفت (یان ڕۆژی پێشوو): تا کۆتایی شەفتەکە
  select x.worker_id, x.wname, x.wteam, 'silent', x.last_at, u.to_at,
         round(extract(epoch from coalesce(u.to_at, now()) - x.last_at) / 60)::int, x.battery
    from silent x cross join day
   cross join lateral (select case when now() > x.shift_end + interval '5 minutes' then x.shift_end end as to_at) u
   where coalesce(u.to_at, now()) - x.last_at > make_interval(mins => day.quiet)
   order by 5 desc;
$$;
revoke all on function public.location_gaps_all(date) from public, anon, authenticated;

create or replace function public._duty_issues(p_from date, p_to date)
returns table (worker_id bigint, shift text, work_date date, team text, started_at timestamptz, ended_at timestamptz,
               photo text, face_score real, liveness boolean, issues jsonb)
language sql stable security definer set search_path = public
as $$
  with f as materialized (
    select (x.v->>'late_minutes')::int as late_min, (x.v->>'face_match_min')::real as face_min,
           (x.v->>'checkin_selfie')::boolean as selfie, (x.v->>'liveness')::boolean as live,
           (x.v->>'face_match')::boolean as face, (x.v->>'location_tracking')::boolean as track,
           (x.v->>'late_is_absent')::boolean as strict,   -- ⏰ دوای کاتەکە = ئامادەنەبوو: «درەنگ» نییە
           now() as t
      from (select public.features() as v) x
  ),
  s as materialized (
    select d.* from public.duty_sessions d
      join public.workers w on w.id = d.worker_id and w.job in ('worker', 'driver')
     where d.work_date between p_from and p_to and d.shift is not null
  ),
  g as (
    select s.worker_id, s.shift, s.work_date, min(s.started_at) as started_at,
           (array_agg(s.ended_at order by s.started_at desc))[1] as ended_at,
           -- کۆتاییەک کە مۆبایلەکە ناردوویەتی (نەک ئەوەی سێرڤەر دایخستووە)
           (array_agg(case when not s.end_auto then s.ended_at end order by s.started_at desc))[1] as real_end,
           -- 🤝 هەموو دەوامەکانی ڕۆژەکە بە مۆبایلی کەسێکی ترن: شوێنی بەردەوامی نییە
           bool_and(s.started_by is not null) as other_only,
           (array_agg(s.started_by_name order by s.started_at) filter (where s.started_by is not null))[1] as other_name,
           (array_agg(s.end_reason order by s.started_at desc))[1] as end_reason,
           (array_agg(s.photo order by s.started_at) filter (where s.photo is not null))[1] as photo,
           min(s.face_score)::real as face_score,
           coalesce(bool_and(s.liveness), true) as liveness,
           bool_or(s.mocked) or exists (select 1 from public.locations l where l.session_id = any (array_agg(s.id)) and l.mocked) as mocked,
           (array_agg(s.time_source order by s.started_at))[1] as src,
           (array_agg(s.created_at order by s.started_at))[1] as created_at,
           sum(coalesce(s.ended_at, s.started_at) - s.started_at) as worked,
           (select count(*) from public.presence_checks c
             where c.session_id = any (array_agg(s.id)) and c.answered_at is null
               and now() > c.requested_at + make_interval(mins => c.window_minutes)) as missed
      from s group by 1, 2, 3
  ),
  -- نیشانەکانی ڕۆژەکە: دەستپێکردن، شوێنەکان، کۆتایی
  sign as (
    select s.worker_id, s.shift, s.work_date, s.started_at as at from s
    union all
    select s.worker_id, s.shift, s.work_date, l.recorded_at from s join public.locations l on l.session_id = s.id
    union all
    select s.worker_id, s.shift, s.work_date, s.ended_at from s where s.ended_at is not null and not s.end_auto
  ),
  hole as (
    select x.worker_id, x.shift, x.work_date, max(x.at) as last_at, max(x.at - x.prev) as gap,
           (array_agg(x.prev order by x.at - x.prev desc nulls last))[1] as gap_from
      from (select q.*, lag(q.at) over (partition by q.worker_id, q.shift, q.work_date order by q.at) as prev from sign q) x
     group by 1, 2, 3
  ),
  -- یەکەم شوێن لە نیو کاتژمێری یەکەمدا
  place as (
    select distinct on (s.worker_id, s.shift, s.work_date) s.worker_id, s.shift, s.work_date, l.lat, l.lng, l.accuracy
      from s join public.locations l on l.session_id = s.id and l.recorded_at <= s.started_at + interval '30 minutes'
     order by s.worker_id, s.shift, s.work_date, l.recorded_at
  ),
  tries as (
    select a.worker_id, a.shift, a.work_date,
           count(*) filter (where a.reason = 'mock') as mock_n, max(a.at) filter (where a.reason = 'mock') as mock_at,
           count(*) filter (where a.reason <> 'mock') as ref_n, max(a.at) filter (where a.reason <> 'mock') as ref_at,
           (array_agg(a.reason order by a.at desc) filter (where a.reason <> 'mock'))[1] as ref_why
      from public.start_attempts a
     where a.work_date between p_from and p_to and a.shift is not null
       -- دوای کاتەکە هات: ئامادەنەبووە، بڕیاری تر پێویست نییە
       and a.reason <> 'late'
       -- مۆبایلی نوێ: تەنها ئەگەر کەس هێشتا هیچی لەسەر تۆمار نەکردبێت
       and (a.reason <> 'new_phone' or not exists (select 1 from public.attendance t
                                                    where t.worker_id = a.worker_id and t.shift = a.shift and t.work_date = a.work_date))
     group by 1, 2, 3
  ),
  k as materialized (
    select z.*, public.effective_team(z.worker_id, z.shift, z.work_date) as team,
           -- شوێنەکان دوای ماوەیەک دەسڕدرێنەوە: دوای ئەوە «بێ شوێن» ناتوانرێت بزانرێت
           z.work_date > public.iraq_now()::date - public.track_keep_days(z.worker_id) as kept
      from (select worker_id, shift, work_date from g union select worker_id, shift, work_date from tries) z
  ),
  h as materialized (
    select k.*, (k.work_date + th.start_time) at time zone 'Asia/Baghdad' as s_at,
           least(case when th.end_time > th.start_time then th.end_time - th.start_time
                      else th.end_time - th.start_time + interval '24 hours' end, interval '8 hours') as len
      from k left join public.team_shift_hours th on th.team = k.team and th.shift = k.shift
  )
  select h.worker_id, h.shift, h.work_date, h.team, g.started_at, g.ended_at, g.photo, g.face_score, g.liveness, i.list
    from h
   cross join f
    left join g on (g.worker_id, g.shift, g.work_date) = (h.worker_id, h.shift, h.work_date)
    left join hole o on (o.worker_id, o.shift, o.work_date) = (h.worker_id, h.shift, h.work_date)
    left join place p on (p.worker_id, p.shift, p.work_date) = (h.worker_id, h.shift, h.work_date)
    left join tries r on (r.worker_id, r.shift, r.work_date) = (h.worker_id, h.shift, h.work_date)
    left join public.attendance_points ap on ap.worker_id = h.worker_id
    left join public.team_areas ta on ta.team = h.team and ap.worker_id is null
   cross join lateral (
     -- چەند مەتر لە دەرەوەی شوێنی کارە (شوێنی خۆی، یان ناوچەی تیمەکەی)؛ null = نازانرێت
     select case when p.lat is null then null
                 when ap.shape = 'line' then public.path_distance_m(ap.path, p.lat, p.lng) - ap.buffer
                 when ap.worker_id is not null then public.geo_km(ap.lat, ap.lng, p.lat, p.lng) * 1000 - ap.radius
                 when ta.team is null then null
                 when public.point_in_area(ta.points, p.lat, p.lng) then 0
                 else public.path_distance_m(jsonb_build_array(ta.points || jsonb_build_array(ta.points->0)), p.lat, p.lng)
            end as m
     offset 0   -- یەک جار ژمێردراو
   ) off
   cross join lateral (
     select coalesce(jsonb_agg(x.j order by x.o), '[]') as list from (values
       (1, case when g.mocked then jsonb_build_object('k', 'mock') end),
       (2, case when f.face and g.face_score < f.face_min then jsonb_build_object('k', 'face', 'n', round(g.face_score::numeric)) end),
       (3, case when off.m > 100 + least(coalesce(p.accuracy, 0), 200) then jsonb_build_object('k', 'far', 'n', round(off.m::numeric)) end),
       (4, case when r.ref_n > 0 and g.started_at is null
                then jsonb_build_object('k', 'refused', 'r', r.ref_why, 'n', r.ref_n, 'at', r.ref_at) end),
       (5, case when r.mock_n > 0 then jsonb_build_object('k', 'mock_try', 'n', r.mock_n, 'at', r.mock_at) end),
       (6, case when f.selfie and g.started_at is not null and g.photo is null and f.t > g.started_at + interval '30 minutes'
                then jsonb_build_object('k', 'no_photo') end),
       (7, case when not f.strict and g.started_at > h.s_at + make_interval(mins => f.late_min)
                then jsonb_build_object('k', 'late', 'n', round(extract(epoch from g.started_at - h.s_at) / 60)) end),
       (8, case when g.real_end is not null and g.worked < h.len / 2
                then jsonb_strip_nulls(jsonb_build_object('k', 'short', 'n', round(extract(epoch from g.worked) / 60),
                       'of', round(extract(epoch from h.len) / 60), 'r', g.end_reason)) end),
       (9, case when f.track and h.kept and g.started_at is not null and g.real_end is null and not g.other_only
                     and f.t > h.s_at + h.len + interval '5 minutes' and o.last_at < h.s_at + h.len - interval '60 minutes'
                then jsonb_build_object('k', 'lost', 'at', o.last_at) end),
       (10, case when f.track and h.kept and g.started_at is not null and p.lat is null
                      and coalesce(g.ended_at, f.t) > g.started_at + interval '30 minutes'
                 then jsonb_build_object('k', 'no_place') end),
       (11, case when f.track and h.kept and o.gap >= interval '120 minutes'
                 then jsonb_build_object('k', 'gap', 'n', round(extract(epoch from o.gap) / 60), 'at', o.gap_from) end),
       (12, case when f.live and not g.liveness then jsonb_build_object('k', 'live') end),
       (13, case when (g.created_at at time zone 'Asia/Baghdad')::date > g.work_date
                      or (g.src = 'device' and g.created_at > g.started_at + interval '60 minutes')
                      -- کاتژمێری مۆبایل دەڵێت لە کاتی خۆیدا، بەڵام دوای تەواوبوونی کاتەکە گەیشتووە
                      or (f.strict and g.src = 'device' and g.started_at <= h.s_at + make_interval(mins => f.late_min + 5)
                          and g.created_at > greatest(h.s_at + make_interval(mins => f.late_min + 5), g.started_at + interval '10 minutes'))
                 then jsonb_build_object('k', 'sent_late', 'n', greatest(1, round(extract(epoch from g.created_at - g.started_at) / 3600)),
                                         'dev', g.src = 'device') end),
       (14, case when g.missed > 0 then jsonb_build_object('k', 'missed', 'n', g.missed) end),
       -- مۆبایلی خۆی کار دەکات، بەڵام کەسێکی تر دەستی بۆ پێکردووە: وێنەکە ببینە
       (15, case when g.other_name is not null then case when public.phone_state(h.worker_id) = 'ready'
                      then jsonb_build_object('k', 'other_phone', 'by', g.other_name) end end)
     ) x(o, j) where x.j is not null
   ) i;
$$;
revoke all on function public._duty_issues(date, date) from public, anon, authenticated;

create or replace function public.admin_alerts_data()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  t time := public.iraq_now()::time;
begin
  return jsonb_build_object(
    -- 🪪 بەڵگەنامەی بەسەرچوو یان لە ماوەی ٣٠ ڕۆژدا بەسەردەچێت (کرێکاری چالاک)
    -- هەردوو ڕووی یەک کارت یەک دەژمێردرێن (وەک لیستەکەی ئەپ)
    'expiring', (select count(distinct (wd.worker_id, wd.relation, wd.person,
                                        replace(replace(wd.title, ' - پێشەوە', ''), ' - پشتەوە', ''), wd.expires_on))
                   from public.worker_documents wd join public.workers w on w.id = wd.worker_id
                  where w.active and wd.expires_on is not null and wd.expires_on <= d + 30)
                + (select count(*) from public.vehicle_documents vd join public.vehicles v on v.id = vd.vehicle_id
                    where v.active and vd.expires_on is not null and vd.expires_on <= d + 30),
    -- 🗺️ کرێکاری سەر کار کە ئێستا لە دەرەوەی ناوچەی تیمەکەیەتی
    'outside', public.outside_now_count(),
    'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
    -- 👤 ئەکاونتی نوێ کە چاوەڕێی پەسەندکردنن
    'accounts', (select count(*) from public.profiles where role = 'pending'),
    -- 📱 کرێکار مۆبایلی گۆڕیوە و داوای ڕێگەپێدانی کردووە
    'devices', (select count(*) from public.profiles where device_request_at is not null and device_id is not null),
    'leaves', (select count(*) from public.leaves where status = 'pending'),
    'overtime', (select count(*) from public.adjustments where status = 'pending'),
    'faces', (select count(*) from public.workers where face_status = 'pending'),
    'complaints', (select count(*) from public.complaints where status = 'open'),
    'repairs', (select count(*) from public.vehicle_repairs where status = 'open'),
    -- 🚛 گۆڕینی سەیارەی چاوەڕوانی پەسەندکردن (ئەمڕۆ)
    'swaps', (select count(*) from public.vehicle_swaps where status = 'pending' and work_date >= d),
    -- 📦 بەشی کەرەستە کە زیاتر لە ٣ ڕۆژە لای چاودێرە و دابەش نەکراوە
    'lots', (select count(*) from public.store_lots
              where closed_at is null and qty > given and at < now() - interval '3 days'),
    -- 🛰 شوێنی ساختە لە دەوامدا، یان هەوڵی دەستپێکردن بە GPSی ساختە
    'mocked', (select count(*) from (
                 select d2.worker_id from public.duty_sessions d2
                  where d2.work_date = d
                    and (d2.mocked or exists (select 1 from public.locations l where l.session_id = d2.id and l.mocked))
                 union
                 select sa.worker_id from public.start_attempts sa where sa.work_date = d and sa.reason = 'mock') mk),
    'gps_off', (select count(distinct g.worker_id) from public.location_gaps_all(d) g where g.kind = 'gps_off'),
    -- تەنها ئەوانەی ئێستا لە کاتی کاردان
    'silent', (select count(*) from public.location_gaps_all(d) g where g.kind = 'silent' and g.to_at is null),
    -- 👁 هاتنی گومانلێکراو کە هێشتا بڕیاری لەسەر نەدراوە (ئەمڕۆ و دوو ڕۆژی پێشوو)
    'review', (select count(*) from public._duty_issues(d - 2, d) i
                where jsonb_array_length(i.issues) > 0
                  and not exists (select 1 from public.duty_reviews r
                                   where r.worker_id = i.worker_id and r.shift = i.shift and r.work_date = i.work_date)),
    -- 🛟 شەفتێک کە کەم کەسی تێدا دەستی پێکردووە و چاوەڕێی بڕیارە
    'holds', (select count(*) from public.auto_holds ah where ah.decision is null),
    'together', (select count(*) from public.together_events e where e.work_date = d),
    'missed_checks', (select count(*) from public.presence_checks c
                       join public.duty_sessions d3 on d3.id = c.session_id
                      where d3.work_date = d and c.answered_at is null
                        and now() > c.requested_at + make_interval(mins => c.window_minutes)),
    -- تیم/شەفتێک کە کۆتا کاتی ئامادەنەبوونی تێپەڕیوە و نەنێردراوە (هەینی و پشوو نا)
    'not_submitted', (select coalesce(jsonb_agg(tm.name || ' — ' || s.name), '[]')
                        from public.team_shift_hours h
                        join public.teams tm on tm.key = h.team
                        join public.shifts s on s.key = h.shift
                       where h.deadline is not null and t > h.deadline and (public.rest_day(d) is null or public.friday_due(h.team, d))
                         and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                      where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                         and not exists (select 1 from public.submissions sb
                                          where sb.team = h.team and sb.shift = h.shift and sb.work_date = d)));
end;$$;
revoke all on function public.admin_alerts_data() from public, anon, authenticated;
grant execute on function public.admin_alerts_data() to service_role;

create or replace function public.launch_readiness()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
declare
  r jsonb := '[]'::jsonb;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  -- کرێکار و شۆفێری بێ ئەکاونت (کە مۆبایلیان هەیە)
  r := r || (select jsonb_build_object('key', 'workers_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.has_phone and w.job in ('worker', 'driver')
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- چاودێری بێ ئەکاونت
  r := r || (select jsonb_build_object('key', 'supervisors_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job = 'supervisor'
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- ستافی بێ ئەکاونت
  r := r || (select jsonb_build_object('key', 'staff_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job = 'staff'
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- ژمارەی مۆبایلی هەڵە (کەسێک کە دەڵێت مۆبایلی هەیە)
  r := r || (select jsonb_build_object('key', 'bad_phone', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.has_phone
                        and regexp_replace(coalesce(w.phone, ''), '\D', '', 'g') !~ '^(964|0)?7\d{9}$') x);
  -- 📱 ئەکاونتی هەیە بەڵام هێشتا لە مۆبایلەکەیەوە نەچووەتە ژوورەوە
  r := r || (select jsonb_build_object('key', 'workers_no_login', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name as name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job in ('worker', 'driver') and public.phone_state(w.id) = 'no_login') x);
  -- 🤳 وێنەی سەرەکیی پەسەندکراوی نییە: ناتوانێت دەست بە کار بکات
  r := r || (select jsonb_build_object('key', 'workers_no_photo', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name as name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job in ('worker', 'driver') and public.phone_state(w.id) = 'no_photo') x);
  -- 🕒 شەفتێک کە کرێکاری تێدایە بەڵام کاتی دەستپێک/کۆتایی نییە: دەستپێکردن تۆمار ناکرێت
  r := r || (select jsonb_build_object('key', 'shifts_no_hours', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select (t.name || ' — ' || s.name) as name, row_number() over (order by (t.name || ' — ' || s.name)) rn from public.teams t cross join public.shifts s
                       left join public.team_shift_hours h on h.team = t.key and h.shift = s.key
                      where (h.start_time is null or h.end_time is null)
                        and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                     where w.active and w.job in ('worker', 'driver')
                                       and coalesce(ws.team, w.team) = t.key and ws.shift = s.key)) x);
  -- ⏱ شەفتێکی زۆر درێژ: کاتی دەستپێک یان کۆتایی بە هەڵە نووسراوە (دوا کاتی دەستپێکردن و داخستنی دەوام بەم کاتانەیە)
  r := r || (select jsonb_build_object('key', 'shifts_long', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select (t.name || ' — ' || s.name || ' (' || to_char(h.start_time, 'HH24:MI') || '–' || to_char(h.end_time, 'HH24:MI') || ')') as name,
                            row_number() over (order by (t.name || ' — ' || s.name)) rn
                       from public.team_shift_hours h join public.teams t on t.key = h.team join public.shifts s on s.key = h.shift
                      where h.team <> 'supervisors'
                        and (case when h.end_time <= h.start_time then interval '24 hours' else interval '0' end + (h.end_time - h.start_time)) > interval '12 hours'
                        and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                     where w.active and w.job in ('worker', 'driver')
                                       and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)) x);
  -- 🗺 تیمی بێ ناوچە: ناتوانرێت بزانرێت لە شوێنی خۆی دەستی پێکردووە
  r := r || (select jsonb_build_object('key', 'teams_no_area', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select t.name as name, row_number() over (order by t.name) rn from public.teams t
                      where not exists (select 1 from public.team_areas a where a.team = t.key)
                        and exists (select 1 from public.workers w
                                     where w.active and w.job in ('worker', 'driver') and w.team = t.key
                                       and not exists (select 1 from public.attendance_points ap where ap.worker_id = w.id))) x);
  -- سەیارەی بێ شۆفێر
  r := r || (select jsonb_build_object('key', 'vehicles_no_driver', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select v.name, row_number() over (order by v.name) rn from public.vehicles v
                      where v.active and v.driver_id is null) x);
  -- سەیارەی بێ گەڕەک
  r := r || (select jsonb_build_object('key', 'vehicles_no_zone', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select v.name, row_number() over (order by v.name) rn from public.vehicles v
                      where v.active and not exists (select 1 from public.vehicle_zones z where z.vehicle_id = v.id)) x);
  -- کۆڵانەکانی شار لەسەر سێرڤەر
  r := r || jsonb_build_object('key', 'streets_not_uploaded',
              'count', case when exists (select 1 from public.city_streets) then 0 else 1 end, 'names', '[]'::jsonb);
  -- بەرپرسی مەخزەن
  r := r || jsonb_build_object('key', 'no_store_keeper',
              'count', case when exists (select 1 from public.profiles where store_keeper) then 0 else 1 end, 'names', '[]'::jsonb);
  -- ئەدمینی بێ 2FA (لە کۆچی دواتر: admins_without_mfa)
  if to_regprocedure('public.admins_without_mfa()') is not null then
    r := r || (select jsonb_build_object('key', 'admins_no_mfa', 'count', count(*),
                  'names', coalesce(jsonb_agg(name order by name), '[]'))
                 from public.admins_without_mfa());
  end if;
  return r;
end;$$;
revoke all on function public.launch_readiness() from public, anon;
grant execute on function public.launch_readiness() to authenticated;

create or replace function public.phone_ready_counts(p_team text default null)
returns jsonb
language sql stable security definer set search_path = public
as $$
  select case when public.is_admin() then
    (select jsonb_build_object('people', count(*),
                               'ready', count(*) filter (where x.st = 'ready'),
                               'no_phone', count(*) filter (where x.st = 'no_phone'),
                               'no_account', count(*) filter (where x.st = 'no_account'),
                               'no_login', count(*) filter (where x.st = 'no_login'),
                               'no_photo', count(*) filter (where x.st = 'no_photo'),
                               'new_phone', count(*) filter (where x.st = 'new_phone'))
       from (select public.phone_state(w.id) as st from public.workers w
              where w.active and w.job in ('worker', 'driver')
                and (p_team is null or w.team = p_team
                     or exists (select 1 from public.worker_shifts ws where ws.worker_id = w.id and ws.team = p_team))) x) end;
$$;
revoke all on function public.phone_ready_counts(text) from public, anon;
grant execute on function public.phone_ready_counts(text) to authenticated;

-- ── ٨. ئاگاداری: کێ هێشتا دەستی پێ نەکردووە؟ ─────────────────────────

-- "5:30 ب.ن" (هەمان نووسینی ئەپ)
create or replace function public.clock_text(p_at timestamptz)
returns text
language sql stable set search_path = public
as $$
  select to_char(x.t, 'FMHH12:MI') || case when extract(hour from x.t) < 12 then ' ب.ن' else ' د.ن' end
    from (select p_at at time zone 'Asia/Baghdad' as t) x;
$$;

create or replace function public.staff_notice_tick(p_now timestamp default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_now timestamp := coalesce(p_now, public.iraq_now()); d date := v_now::date; t time := v_now::time; r record;
        v_ts timestamptz := v_now at time zone 'Asia/Baghdad'; v_names text[]; v_c int; v_body text;
begin
  if t >= '18:00' then
    for r in select h.day, h.name from public.holidays h where h.day = d + 1 loop
      perform public.notify_all_staff('holiday', 'holiday-' || r.day, 'سبەینێ (' || public.notice_day(r.day) || ') پشووە: ' || r.name, false, 28);
    end loop;
  end if;
  if t >= '09:00' and t < '21:00' then
    for r in select wd.id, wd.worker_id, wd.title, wd.expires_on, wd.person,
                    case when wd.expires_on - d <= 1 then 1 when wd.expires_on - d <= 7 then 7 else 30 end as stage
               from public.worker_documents wd join public.workers w on w.id = wd.worker_id and w.active
              where wd.expires_on between d and d + 30 loop
      perform public.notify_staff(r.worker_id, 'document', 'doc-' || r.id || '-' || r.expires_on || '-' || r.stage,
        'بەڵگەنامەی «' || r.title || coalesce(' — ' || nullif(btrim(r.person), ''), '') || '» لە ' || to_char(r.expires_on, 'DD/MM/YYYY')
          || ' بەسەر دەچێت. تکایە نوێی بکەرەوە.', true, 24);
    end loop;
  end if;
  if public.feature_on('absence_deadline') then
    for r in select h.team, h.shift, tm.name as team_name, s.name as shift_name
               from public.team_shift_hours h join public.teams tm on tm.key = h.team join public.shifts s on s.key = h.shift
              where h.deadline is not null and h.team <> 'supervisors' and t > h.deadline and t < h.deadline + interval '2 hours'
                and (public.rest_day(d) is null or public.friday_due(h.team, d))
                and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                             where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                and not public.list_sent(h.team, h.shift, d) loop
      -- چاودێری ئەو شەفتە؛ ئەگەر شەفتی بۆ دیاری نەکرابێت، هەموو چاودێرانی تیمەکە
      perform public.notify_user(st.user_id, 'list_late', 'late-' || d || '-' || r.team || '-' || r.shift,
        'لیستی ئامادەبوونی «' || r.team_name || ' — ' || r.shift_name || '» نەنێردرا و کاتەکەی تەواو بوو. پەیوەندی بە ئیدارەوە بکە.', true, 10)
        from public.supervisor_teams st join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
       where st.team = r.team
         and (p.worker_id is null or not exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id)
              or exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id and ws.shift = r.shift));
    end loop;
  end if;
  -- ⏳ قۆناغی ٢: پێش تەواوبوونی کاتەکە بە چاودێر دەوترێت کێ هێشتا دەستی پێ نەکردووە
  if public.notice_on('not_started') and public.feature_on('late_is_absent') then
    for r in select h.team, h.shift, tm.name as team_name, s.name as shift_name, x.start_at + make_interval(mins => public.late_minutes()) as lim
               from public.team_shift_hours h join public.teams tm on tm.key = h.team join public.shifts s on s.key = h.shift
              cross join lateral public.shift_span(h.team, h.shift, d) x
              where h.team <> 'supervisors' and public.phase2(h.team) and public.work_day(h.team, d)
                and v_ts >= x.start_at + make_interval(mins => least(10, public.late_minutes() / 3))
                and v_ts < x.start_at + make_interval(mins => public.late_minutes()) loop
      -- تەنها ئەوانەی خۆیان دەتوانن دەست پێ بکەن و سنوورەکەیان ئەمەیە
      select array_agg(w.name order by w.name) into v_names
        from public.workers w join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = r.shift
       where w.active and w.has_phone and w.job in ('worker', 'driver')
         and public.effective_team(w.id, r.shift, d) = r.team and not public.on_leave(w.id, r.shift, d)
         and public.phone_ready_for(w.id, r.team, r.shift, d) and public.start_until(w.id, r.team, r.shift, d) = r.lim;
      v_c := coalesce(cardinality(v_names), 0);
      continue when v_c = 0;
      v_body := r.team_name || ' — ' || r.shift_name || ': '
        || case when v_c = 1 then v_names[1] || ' هێشتا دەستی بە کار نەکردووە. تا ' || public.clock_text(r.lim) || ' کاتی هەیە.'
                else v_c || ' کەس هێشتا دەستیان بە کار نەکردووە: ' || array_to_string(v_names[1:6], '، ')
                     || case when v_c > 6 then ' و ' || (v_c - 6) || ' ی تر' else '' end
                     || '. تا ' || public.clock_text(r.lim) || ' کاتیان هەیە.' end;
      perform public.notify_user(st.user_id, 'not_started', 'nostart-' || d || '-' || r.team || '-' || r.shift, v_body, true, 2)
        from public.supervisor_teams st join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
       where st.team = r.team
         and (p.worker_id is null or not exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id)
              or exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id and ws.shift = r.shift));
    end loop;
  end if;
  delete from public.staff_notices where ends_at < now() - interval '30 days';
end;
$$;
revoke all on function public.staff_notice_tick(timestamp) from public, anon, authenticated;

-- ── ٩. کارە خۆکارەکان ────────────────────────────────────────────────

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    return;
  end if;
  perform cron.unschedule('duty-auto-end') where exists (select 1 from cron.job where jobname = 'duty-auto-end');
  perform cron.schedule('duty-auto-end', '8-59/10 * * * *', 'select public.duty_auto_end()');
end $$;
