-- 🔒 لیستی ئامادەبوون: چاودێر یەک جار دەینێرێت، پاشان قوفڵ دەبێت (تەنها سەرپەرشتیار دەیگۆڕێت؛
--    چاودێر بۆ هەڵەیەک «داوای چاککردن» دەنێرێت). جێگرەوە و گواستنەوەش دوای ناردن قوفڵن.
-- 📴 بێ ئینتەرنێت: ئەپ کاتی ڕاستەقینەی کارەکە (p_at) دەنێرێت. پێشتر لیستێک کە لە کاتی خۆیدا بێ ئینتەرنێت
--    نێردرابوو، ئەگەر دوای کۆتا کات یان ڕۆژی دواتر بگەیشتایە ڕەت دەکرایەوە و ون دەبوو.

alter table public.submissions add column if not exists received_at timestamptz;
alter table public.submissions add column if not exists device_time boolean not null default false;
comment on column public.submissions.received_at is 'کاتی گەیشتن، تەنها ئەگەر بێ ئینتەرنێت تۆمارکرابێت (submitted_at = کاتی ناردنی ڕاستەقینە)';
comment on column public.submissions.device_time is 'کاتەکە لە مۆبایلەوەیە، نەک لە سێرڤەر';

-- کاتی کارێک کە بێ ئینتەرنێت کراوە: هەرگیز لە داهاتوودا نییە؛ لە ٧ ڕۆژ کۆنتر = null
create or replace function public.action_time(p_at timestamptz)
returns timestamptz language sql stable set search_path = public as $$
  select case when p_at is null then now()
              when p_at < now() - interval '7 days' then null
              else least(p_at, now()) end;
$$;
revoke all on function public.action_time(timestamptz) from public, anon;
grant execute on function public.action_time(timestamptz) to authenticated;

-- ئایا لیستی ئەم تیمە بۆ ئەم شەفت و ڕۆژە نێردراوە؟ (شەفت null = هەر شەفتێک)
create or replace function public.list_sent(p_team text, p_shift text, p_date date)
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from public.submissions s
                  where s.team = p_team and s.work_date = p_date and (p_shift is null or s.shift = p_shift));
$$;
revoke all on function public.list_sent(text, text, date) from public, anon, authenticated;

drop function if exists public.submit_attendance(text, text, bigint[], date, double precision, double precision, real);
create or replace function public.submit_attendance(p_team text, p_shift text, p_absent bigint[], p_date date default null::date,
  p_lat double precision default null::double precision, p_lng double precision default null::double precision,
  p_acc real default null::real, p_at timestamptz default null, p_trusted boolean default true)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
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

  create temporary table if not exists _roster (worker_id bigint primary key) on commit drop;
  truncate _roster;
  insert into _roster
  select w.id
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where public.effective_team(w.id, p_shift, v_date) = p_team
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and not public.on_leave(w.id, p_shift, v_date)
     and (not public.phone_auto(w.id, p_team) or w.id = any (coalesce(p_absent, '{}'::bigint[])))
     and (w.active or exists (select 1 from public.attendance a
                               where a.worker_id = w.id and a.shift = p_shift and a.work_date = v_date));

  select count(*) into v_total from _roster;
  if v_total = 0 and not public.phase2(p_team) then
    return 'empty';
  end if;

  update public.attendance a set present = true, note = null, marked_at = now()
   where a.work_date = v_date and a.shift = p_shift and a.team = p_team and not a.present
     and public.phone_auto(a.worker_id, p_team)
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
end;
$function$;
revoke all on function public.submit_attendance(text, text, bigint[], date, double precision, double precision, real, timestamptz, boolean) from public, anon;
grant execute on function public.submit_attendance(text, text, bigint[], date, double precision, double precision, real, timestamptz, boolean) to authenticated;

drop function if exists public.submit_my_attendance(text, boolean, double precision, double precision, real);
create or replace function public.submit_my_attendance(p_shift text, p_present boolean,
  p_lat double precision default null, p_lng double precision default null, p_acc real default null, p_at timestamptz default null)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_me    bigint := public.my_staff_id();
  v_date  date := (public.action_time(p_at) at time zone 'Asia/Baghdad')::date;
  v_cur   boolean;
  v_point text;
begin
  if v_me is null or not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'supervisor')
     or not exists (select 1 from public.workers w where w.id = v_me and w.job = 'supervisor' and w.active) then
    return 'forbidden';
  end if;
  if p_present is null or not exists (select 1 from public.worker_shifts ws where ws.worker_id = v_me and ws.shift = p_shift) then
    return 'invalid';
  end if;
  if v_date is null then
    return 'too_old';
  end if;
  if public.on_leave(v_me, p_shift, v_date) then
    return 'leave';
  end if;
  -- 🔒 یەک جار؛ هەمان وەڵام دووبارە = «ok»
  select a.present into v_cur from public.attendance a
   where a.worker_id = v_me and a.shift = p_shift and a.work_date = v_date;
  if found then
    return case when v_cur = p_present then 'ok' else 'sent' end;
  end if;
  if public.month_closed(v_date) then
    return 'month_closed';
  end if;
  -- تەنها «ئامادەم» شوێن پێویستە؛ «نایەم» لە هەر شوێنێکەوە دەنێردرێت
  if p_present then
    v_point := public.point_check(v_me, p_lat, p_lng, p_acc);
    if v_point <> 'ok' then
      return v_point;
    end if;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  values (v_me, p_shift, v_date, 'supervisors', p_present, null, now())
  on conflict (worker_id, shift, work_date) do nothing;
  return 'ok';
end;
$function$;
revoke all on function public.submit_my_attendance(text, boolean, double precision, double precision, real, timestamptz) from public, anon;
grant execute on function public.submit_my_attendance(text, boolean, double precision, double precision, real, timestamptz) to authenticated;

drop function if exists public.assign_worker(bigint, text, date, text, bigint, text);
create or replace function public.assign_worker(
  p_worker bigint, p_to_team text, p_date date, p_shift text default null,
  p_replaces bigint default null, p_note text default null, p_at timestamptz default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_team text;
  v_day  date := (public.action_time(p_at) at time zone 'Asia/Baghdad')::date;
begin
  select team into v_team from public.workers where id = p_worker and active;
  if not found or p_to_team = 'supervisors' or not exists (select 1 from public.teams where key = p_to_team)
     or (p_shift is not null and not exists (select 1 from public.shifts where key = p_shift)) then
    return 'invalid';
  end if;
  if v_team = p_to_team then
    return 'same_team';
  end if;
  if not (public.is_admin() or public.can_team(v_team) or public.can_team(p_to_team)) then
    return 'forbidden';
  end if;
  -- چاودێر: تەنها ئەمڕۆ و سبەی
  if not public.is_admin() and (v_day is null or p_date < v_day or p_date > v_day + 1) then
    return 'invalid';
  end if;
  -- 🔒 لیستەکە نێردراوە: چاودێر چیتر ناتوانێت کەس بهێنێت یان بینێرێت
  if not public.is_admin()
     and (public.list_sent(p_to_team, p_shift, p_date)
          or (not public.can_team(p_to_team) and public.list_sent(v_team, p_shift, p_date))) then
    return 'sent';
  end if;
  if public.on_leave(p_worker, p_shift, p_date) then
    return 'on_leave';
  end if;
  delete from public.assignments
   where worker_id = p_worker and work_date = p_date
     and (shift is null or p_shift is null or shift = p_shift);
  insert into public.assignments (worker_id, from_team, to_team, work_date, shift, replaces_worker, note,
                                  created_by, created_by_name)
  values (p_worker, v_team, p_to_team, p_date, p_shift, p_replaces, nullif(btrim(coalesce(p_note, '')), ''),
          auth.uid(), public.my_name());
  return 'ok';
end;
$$;
revoke all on function public.assign_worker(bigint, text, date, text, bigint, text, timestamptz) from public, anon;
grant execute on function public.assign_worker(bigint, text, date, text, bigint, text, timestamptz) to authenticated;

create or replace function public.cancel_assignment(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  -- 🔒 لیستەکە نێردراوە
  if not public.is_admin() and exists (
       select 1 from public.assignments a
        where a.id = p_id and (public.can_team(a.from_team) or public.can_team(a.to_team))
          and (public.list_sent(a.to_team, a.shift, a.work_date)
               or (not public.can_team(a.to_team) and public.list_sent(a.from_team, a.shift, a.work_date)))) then
    return 'sent';
  end if;
  delete from public.assignments a
   where a.id = p_id
     and (public.is_admin() or public.can_team(a.from_team) or public.can_team(a.to_team));
  return case when found then 'ok' else 'forbidden' end;
end;
$$;

create or replace function public.day_status(p_team text, p_shift text)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'date',         public.iraq_now()::date,
           'now',          to_char(public.iraq_now(), 'HH24:MI'),
           'deadline',     case when public.feature_on('absence_deadline') then to_char(h.deadline, 'HH24:MI') end,
           'open',         h.deadline is null or public.iraq_now()::time <= h.deadline
                           or not public.feature_on('absence_deadline'),
           'submitted_at', sub.submitted_at,
           'submitted_by', sub.submitted_by_name,
           'received_at',  sub.received_at,
           'device_time',  coalesce(sub.device_time, false),
           'absent_count', sub.absent_count,
           'total_count',  sub.total_count,
           'rest_day',     public.rest_day(public.iraq_now()::date))
    from public.shifts s
    left join public.team_shift_hours h on h.team = p_team and h.shift = s.key
    left join public.submissions sub
           on sub.team = p_team and sub.shift = s.key and sub.work_date = public.iraq_now()::date
   where s.key = p_shift and public.can_team(p_team);
$$;

create or replace function public.post_events(p_events jsonb, p_device text default null)
returns int
language plpgsql security definer
set search_path = public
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
begin
  if v_worker is null then
    return -1;
  end if;
  -- مۆبایلێکی تر: هیچ وەرناگیرێت
  if not public.device_ok(p_device) then
    update public.profiles set device_blocked_at = now() where id = auth.uid();
    return -2;
  end if;
  -- وێنەی سەرەکی هێشتا پەسەند نەکراوە
  if public.feature_on('face_reference')
     and exists (select 1 from public.profiles where id = auth.uid() and role = 'worker')
     and (select face_status from public.workers where id = v_worker) <> 'approved' then
    return -3;
  end if;
  if jsonb_typeof(p_events) <> 'array' then
    return 0;
  end if;
  select team into v_team from public.workers where id = v_worker;
  for e in select * from jsonb_array_elements(p_events) loop
    begin
      -- کات: ئەپ کاتی سێرڤەری بەکارهێناوە (trusted)، یان کاتی مۆبایل (device).
      -- هەرگیز لە داهاتوودا نییە. مۆبایلێک دەکرێت چەند ڕۆژ بێ ئینتەرنێت بێت: تا ٧ ڕۆژ وەردەگیرێت؛
      -- کۆنتر پشتگوێ دەخرێت (پێشتر دەخرایە سەر ڕۆژێکی هەڵە).
      v_at := least((e->>'at')::timestamptz, now() + interval '2 minutes');
      continue when v_at < now() - interval '7 days';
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
          update public.duty_sessions set ended_at = coalesce(ended_at, now()) where id = (e->>'session')::uuid;
          v_n := v_n + 1;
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
        continue;
      end if;
      v_exists := null;
      -- دەوامەکە دروست دەکرێت (ئەگەر «start» هێشتا نەگەیشتبێت، یەکەم ڕووداو دروستی دەکات)
      insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, time_source)
      values ((e->>'session')::uuid, v_worker,
              (select key from public.shifts where key = e->>'shift'),
              (v_at at time zone 'Asia/Baghdad')::date, v_at, v_src)
      on conflict (id) do nothing;
      if not exists (select 1 from public.duty_sessions d
                      where d.id = (e->>'session')::uuid and d.worker_id = v_worker) then
        continue;                     -- دەوامی کەسێکی تر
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
             ended_at = case when e->>'kind' = 'end' then greatest(coalesce(d.ended_at, v_at), v_at) else d.ended_at end,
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
    end;
  end loop;
  return v_n;
end;
$$;
