-- 🔁 هەر کارمەندێک لە ڕۆژێکدا تەنها یەک جار دەست بە کار دەکات (بۆ هەر شەفتێک یەک جار).
--
-- • دەستپێکردنی دووەم تۆمار نابێت (وەڵام: again)، جا یەکەمیان تەواو بووبێت یان نا.
-- • ئەگەر یەکەمیان هێشتا کراوە بوو، واتە لە کاتی کاردا ئەپەکەی سڕییەوە یان داتاکەی نەماوە: ئەو ڕۆژە ئامادەنەبووە.
--   ئەپەکە کە دەکرێتەوە خۆی دەیڵێت (duty_left)، و ئەگەر نەیگوت، هەوڵی دەستپێکردنی دووەم دەیسەلمێنێت.
-- • تەنها سەرپەرشتیار دەتوانێت بیگۆڕێتەوە بۆ ئامادە (لیستی چاودێر نایگۆڕێت).
-- • تەنها کرێکار و شۆفێر: چاودێر بۆ کردنەوەی لیستەکەی دەوامی دەوێت.
-- • ئەوەی چاودێر بە مۆبایلی خۆی بۆی دەست پێ کردووە ناژمێردرێت: دواتر مۆبایلی خۆی دەتوانێت دەست پێ بکات.
-- سویچ: one_start. لە ڕۆژی دوای دانانییەوە کار دەکات، بۆ ئەوەی ڕۆژی ئەمڕۆ نەگۆڕێت.

insert into public.app_settings (key, value)
values ('one_start_since', to_jsonb((public.iraq_now()::date + 1)::text)) on conflict (key) do nothing;

alter table public.start_attempts drop constraint if exists start_attempts_reason_check;
alter table public.start_attempts add constraint start_attempts_reason_check
  check (reason in ('mock', 'hours', 'no_hours', 'too_old', 'other_session', 'error', 'late', 'new_phone', 'again'));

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
           'one_start',              true)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
end;$function$;

create or replace function public.left_app_note()
returns text
language sql immutable
set search_path = public
as $$ select 'سڕینەوەی ئەپ یان دەرچوون لێی لە کاتی کاردا'::text $$;

create or replace function public.one_start_on(p_date date)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.feature_on('one_start')
     and p_date >= coalesce((select (value #>> '{}')::date from public.app_settings where key = 'one_start_since'), p_date);
$$;
revoke all on function public.one_start_on(date) from public, anon, authenticated;

-- دەوامی کراوەی خۆی دادەخرێت (لە دوایین شوێنیدا) و ڕۆژەکە دەبێتە ئامادەنەبوو.
-- پشوو، مۆڵەت، مانگی داخراو و ئەوەی سەرپەرشتیار بە «ئامادە» بڕیاری لەسەر داوە ناگۆڕێن.
create or replace function public._left_absent(p_worker bigint, p_shift text, p_date date)
returns void
language plpgsql security definer
set search_path = public
as $$
declare
  v_shift text := p_shift;
  v_team  text;
begin
  if v_shift is null then
    select min(ws.shift) into v_shift from public.worker_shifts ws where ws.worker_id = p_worker having count(*) = 1;
  end if;
  update public.duty_sessions d
     set ended_at = greatest(d.started_at, coalesce((select max(l.recorded_at) from public.locations l where l.session_id = d.id), d.started_at)),
         end_auto = true, end_note = public.left_app_note()
   where d.worker_id = p_worker and d.work_date = p_date and (d.shift = v_shift or d.shift is null)
     and d.started_by is null and d.ended_at is null;
  if v_shift is null then
    return;
  end if;
  v_team := public.effective_team(p_worker, v_shift, p_date);
  if v_team is null or not public.work_day(v_team, p_date) or public.month_closed(p_date) or public.on_leave(p_worker, v_shift, p_date)
     or exists (select 1 from public.duty_reviews r
                 where r.worker_id = p_worker and r.shift = v_shift and r.work_date = p_date and r.verdict in ('ok', 'present'))
     or exists (select 1 from public.attendance_corrections c
                 where c.worker_id = p_worker and c.shift = v_shift and c.work_date = p_date and c.status = 'approved' and c.present) then
    return;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  values (p_worker, v_shift, p_date, v_team, false, public.left_app_note(), now())
  on conflict (worker_id, shift, work_date) do update
    set present = false, note = excluded.note, marked_at = now()
    where public.attendance.present;
end;
$$;
revoke all on function public._left_absent(bigint, text, date) from public, anon, authenticated;

-- ئایا ئەمڕۆ بۆ ئەم شەفتە خۆی دەستی پێ کردووە (جگە لە [p_session])؟
-- [p_mark]: ئەگەر ئەو دەوامە هێشتا کراوەیە، ڕۆژەکەی دەبێتە ئامادەنەبوو.
create or replace function public._started_before(p_worker bigint, p_shift text, p_date date, p_session uuid, p_mark boolean)
returns boolean
language plpgsql security definer
set search_path = public
as $$
declare v_open boolean;
begin
  if not public.one_start_on(p_date)
     or not exists (select 1 from public.workers w where w.id = p_worker and w.job in ('worker', 'driver'))
     or exists (select 1 from public.profiles p where p.worker_id = p_worker and p.role <> 'worker') then
    return false;
  end if;
  -- هەمان قوفڵی start_for: دوو دەستپێکردن لە هەمان کاتدا
  perform pg_advisory_xact_lock(hashtextextended('start/' || p_worker || '/' || coalesce(p_shift, '') || '/' || p_date, 0));
  select bool_or(d.ended_at is null) into v_open
    from public.duty_sessions d
   where d.worker_id = p_worker and d.work_date = p_date and d.started_by is null and d.id <> p_session
     and (d.shift = p_shift or d.shift is null or p_shift is null);
  if v_open is null then
    return false;
  end if;
  if v_open and p_mark then
    perform public._left_absent(p_worker, p_shift, p_date);
  end if;
  return true;
end;
$$;
revoke all on function public._started_before(bigint, text, date, uuid, boolean) from public, anon, authenticated;

-- 📱 ئەپەکە لەم مۆبایلەدا هیچ دەوامێکی نییە، بەڵام سێرڤەر یەکێکی کراوەی هەیە: سڕابووەوە.
-- تەنها لە مۆبایلی بەستراوی خۆیەوە، و تەنها تا شەفتەکە تەواو دەبێت. ← left | none
create or replace function public.duty_left(p_device text, p_shift text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_worker bigint := public.my_staff_id();
  s        record;
  v_n      int := 0;
begin
  if v_worker is null or not exists (select 1 from public.profiles p
                                      where p.id = auth.uid() and p.role = 'worker' and p.device_id = p_device) then
    return 'none';
  end if;
  for s in
    select distinct d.shift, d.work_date
      from public.duty_sessions d
      join public.workers w on w.id = d.worker_id and w.job in ('worker', 'driver')
     cross join lateral public.shift_span(public.effective_team(d.worker_id, d.shift, d.work_date), d.shift, d.work_date) z
     where d.worker_id = v_worker and d.started_by is null and d.ended_at is null
       and d.shift = p_shift and d.work_date >= public.iraq_now()::date - 1 and now() < z.end_at and public.one_start_on(d.work_date)
  loop
    perform public._left_absent(v_worker, s.shift, s.work_date);
    v_n := v_n + 1;
  end loop;
  return case when v_n > 0 then 'left' else 'none' end;
end;
$$;
revoke all on function public.duty_left(text, text) from public, anon;
grant execute on function public.duty_left(text, text) to authenticated;

-- ── دەستپێکردن لە مۆبایلی خۆیەوە: تەنها پشکنینی «ڕۆژی یەک جار» زیاد کراوە ──
create or replace function public.post_events_detail(p_events jsonb, p_device text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
      -- 🔁 ڕۆژی یەک جار: دەوامێکی تری هەمان شەفت دروست نابێت
      if not coalesce(v_exists, false)
         and public._started_before(v_worker, v_shift, v_day, (e->>'session')::uuid, e->>'kind' = 'start') then
        v_exists := null;
        v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'again');
        perform public._start_refused(v_worker, e, v_at, 'again');
        continue;
      end if;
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
end;$function$;
revoke all on function public.post_events_detail(jsonb, text) from public, anon;
grant execute on function public.post_events_detail(jsonb, text) to authenticated;

-- ── دەستپێکردن بە مۆبایلی چاودێر: ئەوەی پێش کات ڕۆیشتووە جارێکی تر دەستی پێ ناکرێت ──
create or replace function public.start_for(p_id uuid, p_worker bigint, p_shift text, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_trusted boolean DEFAULT true, p_lat double precision DEFAULT NULL::double precision, p_lng double precision DEFAULT NULL::double precision, p_acc real DEFAULT NULL::real, p_photo text DEFAULT NULL::text, p_mock boolean DEFAULT false, p_device text DEFAULT NULL::text)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
                and (d.ended_at is null or d.end_auto or public.one_start_on(v_day))) then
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
$function$;

-- ── لیستی چاودێر ئەم ئامادەنەبوونە ناکاتەوە بە ئامادە ──
create or replace function public.submit_attendance(p_team text, p_shift text, p_absent bigint[], p_date date DEFAULT NULL::date, p_lat double precision DEFAULT NULL::double precision, p_lng double precision DEFAULT NULL::double precision, p_acc real DEFAULT NULL::real, p_at timestamp with time zone DEFAULT NULL::timestamp with time zone, p_trusted boolean DEFAULT true)
 RETURNS text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    v_point := public.point_check(public.my_staff_id(), p_shift, v_date, p_team, p_lat, p_lng, p_acc);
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
     and (v_admin or a.note is distinct from public.left_app_note())   -- ئەپەکەی سڕییەوە: تەنها سەرپەرشتیار دەیگۆڕێت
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
                  note = case when excluded.present then null else public.attendance.note end
    where v_admin or public.attendance.present or public.attendance.note is distinct from public.left_app_note();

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
end;$function$;
