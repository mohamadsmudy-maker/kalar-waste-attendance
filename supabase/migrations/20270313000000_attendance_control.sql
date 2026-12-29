-- 20270313000000_attendance_control.sql
--
-- 🎯 کۆنترۆڵی هاتن و شوێن
--   ١. ئامادەنەبوونی خۆکار تەنها بۆ کەسێک کە دەتوانێت دوگمەکە دابگرێت (ئەکاونت + مۆبایلی بەستراو +
--      وێنەی پەسەندکراو، پێش دەستپێکی شەفت). هەموو کەسی تر لە لیستی چاودێردا دەمێنێتەوە:
--      هەر کەسێک هەمیشە لە یەکێک لە دوو لیستەکەدایە، نەک لە هیچیاندا یان لە هەردووکیاندا.
--   ٢. هەڵکردنەوەی «قۆناغی ٢» یان سویچی خۆکار شەفتە ڕۆیشتووەکان ناگرێتەوە.
--   ٣. لیستی «پێویستی بە سەیرکردنە» بۆ سەرپەرشتیار: درەنگ، دوور، کورت، بێ شوێن، سێلفی گومانلێکراو.
--      هیچ لێبڕینێکی خۆکار نییە؛ سەرپەرشتیار بڕیار دەدات.
--   ٤. دەستپێکردنێک کە تۆمار نەکرێت بە کرێکار دەوترێت و سەرپەرشتیار دەیبینێت (پێشتر بێدەنگ ون دەبوو).
--   ٥. ئاگاداریی مۆبایلی «بێ شوێن» و «لۆکەیشن کوژایەوە» هەمیشە سفر بوو (مەرجی دەسەڵات)؛ چاک کرا.
--   ٦. کرێکار هات بەڵام مۆبایلەکەی کار ناکات: چاودێر دەتوانێت داوای «ئامادە» بکات (پێشتر دەیگوت «هەر وایە»).

-- ── ١. کێ دەتوانێت بە مۆبایل دەست پێ بکات؟ ─────────────────────────────

-- no_phone | no_account | no_login (لە مۆبایلەکەیەوە نەچووەتە ژوورەوە) | no_photo | ready
create or replace function public.phone_state(p_worker bigint)
returns text
language sql stable security definer set search_path = public
as $$
  select case
           when not w.has_phone then 'no_phone'
           when p.id is null then 'no_account'
           when w.job in ('worker', 'driver') and public.feature_on('device_lock') and p.device_id is null then 'no_login'
           when w.job in ('worker', 'driver') and public.feature_on('face_reference')
                and w.face_status is distinct from 'approved' then 'no_photo'
           else 'ready' end
    from public.workers w
    left join public.profiles p on p.worker_id = w.id and p.role in ('worker', 'supervisor')
   where w.id = p_worker;
$$;
revoke all on function public.phone_state(bigint) from public, anon, authenticated;

-- 📱 ئایا ئەم کەسە لە ئامادەبوونی خۆکاردایە؟ (سویچەکان + مۆبایل + ئامادەیی)
create or replace function public.phone_auto(p_worker bigint, p_team text)
returns boolean
language sql stable security definer set search_path = public
as $$
  select public.feature_on('phone_auto_attendance') and public.phase2(p_team)
     and exists (select 1 from public.workers w
                  where w.id = p_worker and w.has_phone and w.job in ('worker', 'driver'))
     and public.phone_state(p_worker) = 'ready';
$$;
revoke all on function public.phone_auto(bigint, text) from public, anon, authenticated;

-- لە کەیەوە ئامادەبوونی خۆکار بۆ ئەم تیمە کار دەکات (کاتی عێراق)
alter table public.teams add column if not exists self_since timestamp;

create or replace function public.phone_auto_from(p_team text)
returns timestamp
language sql stable security definer set search_path = public
as $$
  select coalesce(greatest(
           (select (s.value #>> '{}')::timestamp from public.app_settings s where s.key = 'phone_auto_since'),
           case when not public.feature_on('self_attendance')
                then (select t.self_since from public.teams t where t.key = p_team) end), '-infinity'::timestamp);
$$;
revoke all on function public.phone_auto_from(text) from public, anon, authenticated;

-- لە کەیەوە ئەم کەسە دەتوانێت خۆی دەست پێ بکات؟ (بەستنی مۆبایل و پەسەندکردنی وێنە)؛ null = ئامادە نییە
create or replace function public.phone_ready_since(p_worker bigint)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select greatest('-infinity'::timestamptz, p.device_bound_at, case when public.feature_on('face_reference') then w.face_reviewed_at end)
    from public.workers w join public.profiles p on p.worker_id = w.id and p.role in ('worker', 'supervisor')
   where w.id = p_worker and w.job in ('worker', 'driver') and public.phone_state(w.id) = 'ready'
   limit 1;
$$;
revoke all on function public.phone_ready_since(bigint) from public, anon, authenticated;

-- دەستپێکی شەفتێک کە ئامادەبوونەکەی خۆکارە؛ null = لیستی چاودێر (سویچ کوژاوە، قۆناغی ١، شەفتی بێ کات، یان پێش هەڵکردن)
create or replace function public.phone_shift_start(p_team text, p_shift text, p_date date)
returns timestamptz
language sql stable security definer set search_path = public
as $$
  select (p_date + h.start_time) at time zone 'Asia/Baghdad'
    from public.team_shift_hours h
   where h.team = p_team and h.shift = p_shift and h.start_time is not null and h.end_time is not null
     and public.feature_on('phone_auto_attendance') and public.phase2(p_team)
     and (p_date + h.start_time) >= public.phone_auto_from(p_team);
$$;
revoke all on function public.phone_shift_start(text, text, date) from public, anon, authenticated;

-- 📅 لەم شەفتەی ئەم ڕۆژەدا: خۆی (بە دوگمە) یان چاودێر (بە لیست)؟
--    شەفتی بێ کات، یان کەسێک کە دوای دەستپێکی شەفت ئامادە بووە ← چاودێر.
create or replace function public.phone_auto_on(p_worker bigint, p_team text, p_shift text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$
  select coalesce(public.phone_ready_since(p_worker) <= public.phone_shift_start(p_team, p_shift, p_date), false);
$$;
revoke all on function public.phone_auto_on(bigint, text, text, date) from public, anon, authenticated;

-- 🚦 هەڵکردنەوەی قۆناغی ٢ یان سویچی خۆکار: لە شەفتی داهاتووەوە، نەک شەفتە ڕۆیشتووەکان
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
create trigger phase_since before insert or update of self_attendance on public.teams
  for each row execute function public.phase_since_trg();
drop trigger if exists phase_since on public.app_settings;
create trigger phase_since after insert or update of value on public.app_settings
  for each row execute function public.phase_since_trg();

-- دوای کۆتایی شەفت: ئەوەی دەیتوانی دەست پێ بکات و نەیکرد، ئامادەنەبووە
create or replace function public.phone_auto_absent(p_date date default null)
returns int
language plpgsql security definer set search_path = public
as $$
declare
  v_date date := coalesce(p_date, public.iraq_now()::date);
  v_n    int;
begin
  if public.rest_day(v_date) is not null then
    return 0;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  select w.id, h.shift, v_date, h.team, false, public.auto_absent_note(), now()
    from public.team_shift_hours h
    -- 📱 شەفتی خۆکار (سویچ، قۆناغی ٢، کاتی شەفت، دوای هەڵکردن) و کەسێک کە پێش دەستپێکی ئامادە بووە
   cross join lateral (select public.phone_shift_start(h.team, h.shift, v_date) as at) s
    join public.worker_shifts ws on ws.shift = h.shift
    join public.workers w on w.id = ws.worker_id
   where h.end_time is not null
     and (v_date < public.iraq_now()::date or public.iraq_now()::time > h.end_time)
     and w.active
     and public.effective_team(w.id, h.shift, v_date) = h.team
     and s.at is not null and w.has_phone and w.job in ('worker', 'driver')
     and public.phone_ready_since(w.id) <= s.at
     and not public.on_leave(w.id, h.shift, v_date)
     and not exists (select 1 from public.duty_sessions d
                      where d.worker_id = w.id and d.work_date = v_date and (d.shift = h.shift or d.shift is null))
     and not exists (select 1 from public.vehicle_swaps x
                      where x.driver_id = w.id and x.work_date = v_date and x.status in ('pending', 'approved')
                        and x.start_at is not null
                        and (v_date + x.start_at + interval '2 hours') > public.iraq_now())
  on conflict (worker_id, shift, work_date) do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end;$$;
revoke all on function public.phone_auto_absent(date) from public, anon, authenticated;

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
  if v_team is null or not public.feature_on('phone_auto_attendance') or not public.phase2(v_team)
     or not exists (select 1 from public.workers w
                     where w.id = new.worker_id and w.has_phone and w.job in ('worker', 'driver'))
     or public.on_leave(new.worker_id, v_shift, new.work_date) then
    return new;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, marked_at)
  values (new.worker_id, v_shift, new.work_date, v_team, true, now())
  on conflict (worker_id, shift, work_date) do update
    set present = true, note = null, marked_at = now()
    -- تەنها ئامادەنەبوونی خۆکار دەگۆڕێت (درەنگ گەیشتنی ڕووداوەکان)، نەک نیشانەی چاودێر
    where not public.attendance.present and public.attendance.note = public.auto_absent_note();
  return new;
end;$$;

-- لیستی چاودێر: هەموو ئەوانەی خۆیان ناتوانن دەست پێ بکەن لە لیستەکەدان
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
     and (v_start is null or not coalesce(public.phone_ready_since(w.id) <= v_start, false) or w.id = any (coalesce(p_absent, '{}'::bigint[])))
     and (w.active or exists (select 1 from public.attendance a
                               where a.worker_id = w.id and a.shift = p_shift and a.work_date = v_date));

  select count(*) into v_total from _roster;
  if v_total = 0 and not public.phase2(p_team) then
    return 'empty';
  end if;

  update public.attendance a set present = true, note = null, marked_at = now()
   where a.work_date = v_date and a.shift = p_shift and a.team = p_team and not a.present
     and public.phone_ready_since(a.worker_id) <= v_start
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

drop function if exists public.roster(text, text, date);
create or replace function public.roster(p_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, phone text, present boolean, started_at timestamptz, on_leave boolean,
               has_phone boolean, ended_early_at timestamptz, end_reason text, borrowed_from text, lent_to text,
               replaces_name text, assignment_id bigint, absent_note text, job text, phone_state text)
language sql stable security definer set search_path = public
as $$
  with f as (
    select public.phase2(p_team) as two, public.feature_on('phone_auto_attendance') as auto,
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
              when f.auto then f.at is not null and ps.st = 'ready' and public.phone_ready_since(w.id) <= f.at
              else ps.st = 'ready' end,
         ee.ended_at, ee.end_reason,
         -- جێگرەوە: لە تیمێکی ترەوە هاتووە / ئەمڕۆ لە تیمێکی ترە (ناوی تیم)
         case when w.home <> p_team then (select t.name from public.teams t where t.key = w.home) end,
         case when w.home = p_team and w.eff <> p_team then (select t.name from public.teams t where t.key = w.eff) end,
         asg.replaces_name, asg.id, case when not a.present then a.note end,
         w.job,
         ps.st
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
returns TABLE(worker_id bigint, name text, started_at timestamptz, ended_at timestamptz, points integer, last_at timestamptz, last_lat double precision, last_lng double precision, photo text, face_ref text, liveness boolean, device_time boolean, end_reason text, end_note text, has_phone boolean, on_leave boolean, job text, home_team text, mocked integer, start_battery integer, last_battery integer, last_battery_at timestamptz, face_score real, last_acc real, phone_state text)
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
         case when w.job <> 'supervisor' then public.phone_state(w.id) end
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

create or replace function public.mismatch_report(p_date date default null)
returns TABLE(worker_id bigint, name text, team text, shift text, kind text, started_at timestamptz)
language sql stable security definer set search_path = public
as $$
  select a.worker_id, w.name, a.team, a.shift,
         case when not a.present then 'absent_but_checked_in' else 'present_no_checkin' end,
         ds.started
    from public.attendance a
    join public.workers w on w.id = a.worker_id
    left join lateral (
           select min(d.started_at) as started from public.duty_sessions d
            where d.worker_id = a.worker_id and d.work_date = a.work_date
              and (d.shift = a.shift or d.shift is null)) ds on true
   where a.work_date = coalesce(p_date, public.iraq_now()::date)
     and public.can_team(a.team)
     and ((not a.present and ds.started is not null) or (a.present and ds.started is null))
     and exists (select 1 from public.profiles p where p.worker_id = a.worker_id and p.role = 'worker')
     and w.has_phone
     -- ئەوەی ناتوانێت دوگمەکە دابگرێت، «دوگمەی دانەگرتووە» نییە
     and (ds.started is not null or public.phone_state(a.worker_id) = 'ready')
     and not public.on_leave(a.worker_id, a.shift, a.work_date)
     and public.feature_on('mismatch_alerts')
     and (public.is_admin() or public.feature_on('supervisor_map'))
   order by 5, w.name;$$;


-- ── ٢. ڕێکخستن: لە چەند خولەک دواکەوتنەوە «درەنگ»ـە (لیستی پشکنین) ─────

create or replace function public.features()
returns jsonb
language sql stable security definer set search_path = public
as $$
  select jsonb_build_object(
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
           'attendance_point',       false,
           'selfie_keep_days',       60)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');$$;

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
    if k = 'face_match_min' then v := to_jsonb(least(greatest(v::int, 20), 95)); end if;
    v_clean := v_clean || jsonb_build_object(k, v);
  end loop;
  insert into public.app_settings (key, value) values ('features', v_clean)
  on conflict (key) do update set value = public.app_settings.value || excluded.value, updated_at = now();
  return 'ok';
end;$$;

-- ── ٣. دەستپێکردنێک کە تۆمار نەکرا ─────────────────────────────────────

-- mock: GPSی ساختە (ئەپ ڕێگەی نەدا) | hours: لە دەرەوەی کاتی کار | no_hours: شەفتەکە کاتی نییە |
-- too_old: دوای ٧ ڕۆژ گەیشت | other_session | error
create table if not exists public.start_attempts (
  id         uuid primary key,
  worker_id  bigint not null references public.workers(id) on delete cascade,
  shift      text references public.shifts(key) on update cascade,
  work_date  date not null,
  at         timestamptz not null,
  reason     text not null check (reason in ('mock', 'hours', 'no_hours', 'too_old', 'other_session', 'error')),
  lat        double precision,
  lng        double precision,
  accuracy   real,
  created_at timestamptz not null default now()
);
create index if not exists start_attempts_day_idx on public.start_attempts (work_date, worker_id);
create index if not exists start_attempts_worker_idx on public.start_attempts (worker_id);
alter table public.start_attempts enable row level security;
drop policy if exists read_own_team on public.start_attempts;
create policy read_own_team on public.start_attempts for select to authenticated
  using (public.can_worker(worker_id) or worker_id = public.my_staff_id());
revoke all on public.start_attempts from anon, authenticated;
grant select on public.start_attempts to authenticated;

create or replace function public._start_refused(p_worker bigint, p_event jsonb, p_at timestamptz, p_reason text)
returns void
language plpgsql security definer set search_path = public
as $$
begin
  -- تەنها دەستپێکردنی کرێکار و شۆفێر (چاودێر دوگمەی نییە)
  if p_event->>'kind' not in ('start', 'mock')
     or not exists (select 1 from public.workers w where w.id = p_worker and w.job in ('worker', 'driver')) then
    return;
  end if;
  insert into public.start_attempts (id, worker_id, shift, work_date, at, reason, lat, lng, accuracy)
  values (coalesce((p_event->>'id')::uuid, gen_random_uuid()), p_worker,
          coalesce((select s.key from public.shifts s where s.key = p_event->>'shift'),
                   (select min(ws.shift) from public.worker_shifts ws where ws.worker_id = p_worker)),
          (coalesce(p_at, now()) at time zone 'Asia/Baghdad')::date, coalesce(p_at, now()), p_reason,
          (p_event->>'lat')::double precision, (p_event->>'lng')::double precision, (p_event->>'acc')::real)
  on conflict (id) do nothing;
exception when others then
  raise warning '_start_refused: %', sqlerrm;
end;
$$;
revoke all on function public._start_refused(bigint, jsonb, timestamptz, text) from public, anon, authenticated;

-- هەمان post_events، بەڵام دەڵێت چی تۆمار نەکرا و بۆچی: {n, skipped: [{id, kind, session, reason}]}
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
          update public.duty_sessions set ended_at = coalesce(ended_at, greatest(started_at, v_at)) where id = (e->>'session')::uuid;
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
      v_exists := null;
      -- دەوامەکە دروست دەکرێت (ئەگەر «start» هێشتا نەگەیشتبێت، یەکەم ڕووداو دروستی دەکات)
      insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, time_source)
      values ((e->>'session')::uuid, v_worker,
              (select key from public.shifts where key = e->>'shift'),
              (v_at at time zone 'Asia/Baghdad')::date, v_at, v_src)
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
      v_skip := v_skip || jsonb_build_object('id', e->>'id', 'kind', e->>'kind', 'session', e->>'session', 'reason', 'error');
      perform public._start_refused(v_worker, e, v_at, 'error');
    end;
  end loop;
  return jsonb_build_object('n', v_n, 'skipped', v_skip);
end;$$;
revoke all on function public.post_events_detail(jsonb, text) from public, anon;
grant execute on function public.post_events_detail(jsonb, text) to authenticated;

-- ئەپی کۆن: تەنها ژمارەکەی دەوێت
create or replace function public.post_events(p_events jsonb, p_device text default null)
returns int
language sql security definer set search_path = public
as $$ select (public.post_events_detail(p_events, p_device)->>'n')::int; $$;
revoke all on function public.post_events(jsonb, text) from public, anon;
grant execute on function public.post_events(jsonb, text) to authenticated;

-- ── ٤. بێ شوێن / لۆکەیشن کوژاوە ─────────────────────────────────────────

-- بێ مەرجی دەسەڵات: ئاگاداریی مۆبایل لە سێرڤەرەوە دێت و هیچ بەکارهێنەرێکی نییە (پێشتر هەمیشە سفر بوو)
--   silent، to_at = null: ئێستاش شوێن نانێرێت؛ to_at: کۆتایی شەفت، یان کاتێک دەستی پێکردەوە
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
      join public.duty_sessions ds on ds.work_date = day.d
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
           coalesce((select min(g2.at) from public.gps_events g2
                      where g2.session_id = g.session_id and g2.kind = 'on' and g2.at > g.at), s.ended_at) as to_at
      from public.gps_events g join sess s on s.id = g.session_id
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
     where s.ended_at is null and s.shift_end is not null
       and public.feature_on('location_tracking')
       -- ئەگەر لۆکەیشنی کوژاوە بێت پێشتر وەک gps_off دەردەکەوێت
       and not exists (select 1 from offs o where o.id = s.id and o.to_at is null)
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

create or replace function public.location_gaps(p_date date default null)
returns table (worker_id bigint, name text, team text, kind text, from_at timestamptz, to_at timestamptz, minutes int, battery int)
language sql stable security definer set search_path = public
as $$
  select g.* from public.location_gaps_all(p_date) g
   where public.can_worker(g.worker_id) and (public.is_admin() or public.feature_on('supervisor_map'))
   order by g.from_at desc;
$$;
revoke all on function public.location_gaps(date) from public, anon;
grant execute on function public.location_gaps(date) to authenticated;

-- ── ٥. لیستی «پێویستی بە سەیرکردنە» ─────────────────────────────────────

create or replace function public.review_absent_note()
returns text
language sql immutable set search_path = public
as $$ select 'سەرپەرشتیار هاتنەکەی پەسەند نەکرد'::text $$;

create table if not exists public.duty_reviews (
  worker_id        bigint not null references public.workers(id) on delete cascade,
  shift            text not null references public.shifts(key) on update cascade,
  work_date        date not null,
  verdict          text not null check (verdict in ('ok', 'absent', 'present')),
  before           jsonb,          -- ئامادەبوونی پێش بڕیارەکە، بۆ گەڕاندنەوە ({} = هیچ تۆمارێک نەبوو؛ null = نەگۆڕدرا)
  reviewed_by      uuid references public.profiles(id) on delete set null,
  reviewed_by_name text,
  reviewed_at      timestamptz not null default now(),
  primary key (worker_id, shift, work_date)
);
create index if not exists duty_reviews_day_idx on public.duty_reviews (work_date);
create index if not exists duty_reviews_by_idx on public.duty_reviews (reviewed_by);
create index if not exists duty_reviews_shift_idx on public.duty_reviews (shift);
create index if not exists start_attempts_shift_idx on public.start_attempts (shift);
alter table public.duty_reviews enable row level security;
drop policy if exists admin_read on public.duty_reviews;
create policy admin_read on public.duty_reviews for select to authenticated using (public.is_admin());
revoke all on public.duty_reviews from anon, authenticated;
grant select on public.duty_reviews to authenticated;

-- هەر کەس/شەفت/ڕۆژێک یەک ڕیز (چەند دەوامێک کۆ دەکرێنەوە)، لەگەڵ هۆکارەکانی پشکنین:
--   mock GPSی ساختە | face لێکچوونی کەم | far دوور لە شوێنی کار (مەتر) | no_photo | late درەنگ (خولەک) |
--   short کورت (خولەک، لە چەند) | lost پێش کۆتایی شەفت پچڕا (دوایین نیشانە) | gap ناوەڕاستی کار بێ شوێن (خولەک) |
--   no_place بێ شوێن دەستی پێکرد | live سێلفی بێ جووڵە | sent_late دواتر گەیشت (کاتژمێر) | missed پشکنینی بێ وەڵام |
--   mock_try هەوڵی GPSی ساختە | refused دەستپێکردنی تۆمارنەکراو
-- درێژیی شەفت لە ٨ کاتژمێر زیاتر ناژمێردرێت: کاتی هەڵەی شەفت (وەک ١٨ کاتژمێر) هەموو کەس نەخاتە لیستەکە.
create or replace function public._duty_issues(p_from date, p_to date)
returns table (worker_id bigint, shift text, work_date date, team text, started_at timestamptz, ended_at timestamptz,
               photo text, face_score real, liveness boolean, issues jsonb)
language sql stable security definer set search_path = public
as $$
  with f as materialized (
    select (x.v->>'late_minutes')::int as late_min, (x.v->>'face_match_min')::real as face_min,
           (x.v->>'checkin_selfie')::boolean as selfie, (x.v->>'liveness')::boolean as live,
           (x.v->>'face_match')::boolean as face, (x.v->>'location_tracking')::boolean as track,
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
    select s.worker_id, s.shift, s.work_date, s.ended_at from s where s.ended_at is not null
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
       (7, case when g.started_at > h.s_at + make_interval(mins => f.late_min)
                then jsonb_build_object('k', 'late', 'n', round(extract(epoch from g.started_at - h.s_at) / 60)) end),
       (8, case when g.ended_at is not null and g.worked < h.len / 2
                then jsonb_strip_nulls(jsonb_build_object('k', 'short', 'n', round(extract(epoch from g.worked) / 60),
                       'of', round(extract(epoch from h.len) / 60), 'r', g.end_reason)) end),
       (9, case when f.track and h.kept and g.started_at is not null and g.ended_at is null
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
                 then jsonb_build_object('k', 'sent_late', 'n', greatest(1, round(extract(epoch from g.created_at - g.started_at) / 3600)),
                                         'dev', g.src = 'device') end),
       (14, case when g.missed > 0 then jsonb_build_object('k', 'missed', 'n', g.missed) end)
     ) x(o, j) where x.j is not null
   ) i;
$$;
revoke all on function public._duty_issues(date, date) from public, anon, authenticated;

-- بۆ سەرپەرشتیار: ئەوانەی هۆکارێکیان هەیە، لەگەڵ دۆخی ئامادەبوون و بڕیارەکە
create or replace function public.duty_review(p_from date default null, p_to date default null)
returns table (worker_id bigint, name text, job text, face_ref text, team text, shift text, work_date date,
               started_at timestamptz, ended_at timestamptz, photo text, face_score real, liveness boolean, issues jsonb,
               present boolean, note text, verdict text, reviewed_by text, reviewed_at timestamptz)
language sql stable security definer set search_path = public
as $$
  select x.worker_id, w.name, w.job, w.face_ref, x.team, x.shift, x.work_date, x.started_at, x.ended_at, x.photo, x.face_score,
         x.liveness, x.issues, a.present, a.note, r.verdict, r.reviewed_by_name, r.reviewed_at
    from (select coalesce(p_to, public.iraq_now()::date) as b where public.is_admin()) t
   cross join lateral public._duty_issues(greatest(coalesce(p_from, t.b - 2), t.b - 61), t.b) x
    join public.workers w on w.id = x.worker_id
    left join public.attendance a on a.worker_id = x.worker_id and a.shift = x.shift and a.work_date = x.work_date
    left join public.duty_reviews r on r.worker_id = x.worker_id and r.shift = x.shift and r.work_date = x.work_date
   where jsonb_array_length(x.issues) > 0
   order by x.work_date desc, w.name, x.shift;
$$;
revoke all on function public.duty_review(date, date) from public, anon;
grant execute on function public.duty_review(date, date) to authenticated;

-- بڕیاری سەرپەرشتیار: ok (باشە) | absent (ئامادەنەبوو) | present (ئامادەبوو) | null (گەڕاندنەوە)
-- → ok | forbidden | invalid | closed (مانگەکە داخراوە) | leave (لە مۆڵەتدایە)
create or replace function public.duty_review_set(p_worker bigint, p_shift text, p_date date, p_verdict text default null)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_old  public.duty_reviews%rowtype;
  v_att  public.attendance%rowtype;
  v_to   boolean := case p_verdict when 'absent' then false when 'present' then true end;
  v_team text;
  v_prev jsonb;
  v_done boolean := false;   -- ئامادەبوون گۆڕدرا
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  if p_date is null or p_date > public.iraq_now()::date
     or (p_verdict is not null and p_verdict not in ('ok', 'absent', 'present'))
     or not exists (select 1 from public.workers w where w.id = p_worker)
     or not exists (select 1 from public.shifts s where s.key = p_shift) then
    return 'invalid';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('review/' || p_worker || '/' || p_shift || '/' || p_date, 0));
  select * into v_old from public.duty_reviews r where r.worker_id = p_worker and r.shift = p_shift and r.work_date = p_date;
  if (v_to is not null or v_old.before is not null) and public.month_closed(p_date) then
    return 'closed';
  end if;
  if v_to is not null and public.on_leave(p_worker, p_shift, p_date) then
    return 'leave';
  end if;
  if v_to is not null and public.effective_team(p_worker, p_shift, p_date) is null then
    return 'invalid';
  end if;
  select * into v_att from public.attendance a where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date for update;
  -- ئەوەی بڕیاری پێشوو گۆڕیبووی دەگەڕێتەوە (تەنها ئەگەر لەو کاتەوە کەسی تر نەیگۆڕیبێت)
  if v_old.before is not null and v_att.marked_at = v_old.reviewed_at then
    v_done := true;
    v_team := v_att.team;
    if v_old.before = '{}' then
      delete from public.attendance a where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date;
      v_att := null;
    else
      update public.attendance a set present = (v_old.before->>'present')::boolean, note = v_old.before->>'note', marked_at = now()
       where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date
      returning * into v_att;
    end if;
  end if;
  if p_verdict is null then
    delete from public.duty_reviews r where r.worker_id = p_worker and r.shift = p_shift and r.work_date = p_date;
  else
    if v_to is not null and v_att.present is distinct from v_to then
      v_team := coalesce(v_att.team, public.effective_team(p_worker, p_shift, p_date));
      v_prev := case when v_att.worker_id is null then '{}'::jsonb
                     else jsonb_build_object('present', v_att.present, 'note', v_att.note) end;
      insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
      values (p_worker, p_shift, p_date, v_team, v_to, case when not v_to then public.review_absent_note() end, now())
      on conflict (worker_id, shift, work_date)
        do update set present = excluded.present, note = excluded.note, marked_at = now();
      v_done := true;
    end if;
    insert into public.duty_reviews (worker_id, shift, work_date, verdict, before, reviewed_by, reviewed_by_name, reviewed_at)
    values (p_worker, p_shift, p_date, p_verdict, v_prev, auth.uid(), public.my_name(), now())
    on conflict (worker_id, shift, work_date)
      do update set verdict = excluded.verdict, before = excluded.before, reviewed_by = excluded.reviewed_by,
                    reviewed_by_name = excluded.reviewed_by_name, reviewed_at = excluded.reviewed_at;
  end if;
  if v_done then
    update public.submissions sb
       set absent_count = (select count(*) from public.attendance a
                            where a.team = sb.team and a.shift = sb.shift and a.work_date = sb.work_date and not a.present)
     where sb.team = v_team and sb.shift = p_shift and sb.work_date = p_date;
  end if;
  return 'ok';
end;
$$;
revoke all on function public.duty_review_set(bigint, text, date, text) from public, anon;
grant execute on function public.duty_review_set(bigint, text, date, text) to authenticated;

-- ژمارەکانی ئاگاداری (ئەپ و مۆبایل)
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

-- ── ٦. هاتووە، بەڵام مۆبایلەکەی کار ناکات: چاودێر داوا دەکات، سەرپەرشتیار پەسەندی دەکات ──

create or replace function public.request_correction(
  p_worker bigint, p_shift text, p_date date, p_present boolean, p_reason text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_today date := public.iraq_now()::date;
  v_team  text;
  v_cur   boolean;
begin
  if p_worker is null or p_shift is null or p_date is null or p_present is null
     or length(btrim(coalesce(p_reason, ''))) < 2 or length(p_reason) > 500 then
    return 'invalid';
  end if;
  if p_date > v_today or p_date < v_today - 7 then
    return 'invalid';
  end if;
  if not exists (select 1 from public.worker_shifts ws where ws.worker_id = p_worker and ws.shift = p_shift) then
    return 'invalid';
  end if;
  select a.team, a.present into v_team, v_cur
    from public.attendance a where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date;
  v_team := coalesce(v_team, public.effective_team(p_worker, p_shift, p_date));
  if v_team is null or not public.can_team(v_team) then
    return 'forbidden';
  end if;
  if public.month_closed(p_date) then
    return 'closed';
  end if;
  if public.on_leave(p_worker, p_shift, p_date) then
    return 'leave';
  end if;
  -- 📱 ئامادەبوونی خۆکار: بێ دوگمە هێشتا «ئامادە» نییە؛ چاودێر دەتوانێت بڵێت هاتووە (مۆبایلەکەی کار ناکات)
  if coalesce(v_cur, true) = p_present
     and not (v_cur is null and p_present and public.phone_auto_on(p_worker, v_team, p_shift, p_date)
              and not exists (select 1 from public.duty_sessions d
                               where d.worker_id = p_worker and d.work_date = p_date and (d.shift = p_shift or d.shift is null))) then
    return 'same';
  end if;
  if exists (select 1 from public.attendance_corrections c
              where c.worker_id = p_worker and c.shift = p_shift and c.work_date = p_date and c.status = 'pending') then
    return 'duplicate';
  end if;
  insert into public.attendance_corrections (worker_id, shift, work_date, team, present, reason, requested_by, requested_by_name)
  values (p_worker, p_shift, p_date, v_team, p_present, btrim(p_reason), auth.uid(), public.my_name());
  return 'ok';
end;
$$;
revoke all on function public.request_correction(bigint, text, date, boolean, text) from public, anon;
grant execute on function public.request_correction(bigint, text, date, boolean, text) to authenticated;

-- ── ٧. ئامادەیی ──────────────────────────────────────────────────────────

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

-- پێش هەڵکردنی سویچەکان: چەند کەس دەتوانێت ئێستا بە مۆبایل دەست پێ بکات؟ (هەموو تیمەکان، یان یەک تیم)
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
                               'no_photo', count(*) filter (where x.st = 'no_photo'))
       from (select public.phone_state(w.id) as st from public.workers w
              where w.active and w.job in ('worker', 'driver')
                and (p_team is null or w.team = p_team
                     or exists (select 1 from public.worker_shifts ws where ws.worker_id = w.id and ws.team = p_team))) x) end;
$$;
revoke all on function public.phone_ready_counts(text) from public, anon;
grant execute on function public.phone_ready_counts(text) to authenticated;

create or replace function public.retention_cleanup()
returns jsonb
language plpgsql security definer set search_path = public
as $$
declare r jsonb := '{}'; n int;
begin
  n := public._purge_tracks(); r := r || jsonb_build_object('track_points', n);
  delete from public.locations where kind <> 'track' and recorded_at < now() - interval '90 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('locations', n);
  delete from public.gps_events where at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('gps_events', n);
  delete from public.start_attempts where at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('start_attempts', n);
  delete from public.together_events where at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('together_events', n);
  delete from public.presence_checks where requested_at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('presence_checks', n);
  delete from public.remote_checks where created_at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('remote_checks', n);
  delete from public.locate_requests where requested_at < now() - interval '30 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('locate_requests', n);
  delete from public.app_errors where coalesce(last_at, at) < now() - interval '90 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('app_errors', n);
  delete from public.push_outbox where sent_at is not null and sent_at < now() - interval '30 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('push_outbox', n);
  return r;
end;$$;
revoke all on function public.retention_cleanup() from public, anon, authenticated;
