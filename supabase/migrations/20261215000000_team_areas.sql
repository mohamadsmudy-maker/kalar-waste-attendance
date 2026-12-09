-- 🗺️ ناوچەی کاری هەر تیمێک (سنوور): ئەدمین لەسەر نەخشە دیاری دەکات.
--   • کرێکارێک کە لە کاتی کاردا لە دەرەوەی ناوچەی تیمەکەیەتی (تیمی ئەو ڕۆژە، بە گواستنەوەشەوە)
--     لە نەخشەی کرێکاران و لە ئاگادارییەکاندا دەردەکەوێت (outside)
--   • تەنها شوێنی ورد (accuracy ≤ 100 م) هەژمار دەکرێت
create table if not exists public.team_areas (
  team       text primary key references public.teams(key) on update cascade on delete cascade,
  points     jsonb not null check (jsonb_typeof(points) = 'array' and jsonb_array_length(points) between 3 and 200),
  updated_at timestamptz not null default now(),
  updated_by text
);
alter table public.team_areas enable row level security;
revoke all on public.team_areas from anon, authenticated;

-- ئایا خاڵەکە لە ناو چوارچێوەکەدایە؟ (ray casting؛ points = [[lat, lng], ...])
create or replace function public.point_in_area(p_points jsonb, p_lat double precision, p_lng double precision)
returns boolean
language plpgsql immutable
set search_path = public
as $$
declare
  n int := jsonb_array_length(p_points);
  inside boolean := false;
  i int;
  j int := n - 1;
  yi double precision; xi double precision; yj double precision; xj double precision;
begin
  for i in 0 .. n - 1 loop
    yi := (p_points->i->>0)::double precision; xi := (p_points->i->>1)::double precision;
    yj := (p_points->j->>0)::double precision; xj := (p_points->j->>1)::double precision;
    if ((yi > p_lat) <> (yj > p_lat)) and (p_lng < (xj - xi) * (p_lat - yi) / (yj - yi) + xi) then
      inside := not inside;
    end if;
    j := i;
  end loop;
  return inside;
end;
$$;

-- هەر کرێکارێک کە لەو ڕۆژەدا خاڵی لە دەرەوەی ناوچەی تیمەکەی هەیە
create or replace function public.outside_area_data(p_date date default null)
returns table (worker_id bigint, name text, team text, out_points int, total_points int,
               first_out timestamptz, last_out timestamptz, now_outside boolean, lat double precision, lng double precision)
language sql stable security definer
set search_path = public
as $$
  with day as (select coalesce(p_date, public.iraq_now()::date) as d),
  pts as (
    select s.worker_id, s.id as sid, s.ended_at, l.recorded_at, l.lat, l.lng,
           public.effective_team(s.worker_id, s.shift, s.work_date) as tm
      from public.duty_sessions s
      join day on s.work_date = day.d
      join public.locations l on l.session_id = s.id
     where l.accuracy is null or l.accuracy <= 100
  ),
  chk as (
    select p.*, not public.point_in_area(a.points, p.lat, p.lng) as outside,
           row_number() over (partition by p.worker_id order by p.recorded_at desc) as rn
      from pts p join public.team_areas a on a.team = p.tm
  )
  select c.worker_id, w.name, max(c.tm) filter (where c.rn = 1),
         count(*) filter (where c.outside)::int, count(*)::int,
         min(c.recorded_at) filter (where c.outside), max(c.recorded_at) filter (where c.outside),
         bool_or(c.rn = 1 and c.outside and c.ended_at is null and c.recorded_at > now() - interval '40 minutes'),
         max(c.lat) filter (where c.rn = 1), max(c.lng) filter (where c.rn = 1)
    from chk c join public.workers w on w.id = c.worker_id
   group by c.worker_id, w.name
  having count(*) filter (where c.outside) > 0
   order by 8 desc, 4 desc;
$$;
revoke all on function public.outside_area_data(date) from public, anon, authenticated;

-- ── ئەپ (ئەدمین) ────────────────────────────────────────────────────
create or replace function public.outside_area(p_date date default null)
returns table (worker_id bigint, name text, team text, out_points int, total_points int,
               first_out timestamptz, last_out timestamptz, now_outside boolean, lat double precision, lng double precision)
language sql stable security definer
set search_path = public
as $$ select * from public.outside_area_data(p_date) where public.is_admin(); $$;
revoke all on function public.outside_area(date) from public, anon;
grant execute on function public.outside_area(date) to authenticated;

create or replace function public.team_areas_list()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select case when public.is_admin()
              then coalesce((select jsonb_agg(jsonb_build_object('team', team, 'points', points, 'updated_at', updated_at,
                                                                 'updated_by', updated_by) order by team)
                               from public.team_areas), '[]') end;
$$;
revoke all on function public.team_areas_list() from public, anon;
grant execute on function public.team_areas_list() to authenticated;

-- points بەتاڵ = سڕینەوەی ناوچەکە
create or replace function public.save_team_area(p_team text, p_points jsonb)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if not exists (select 1 from public.teams where key = p_team) then return 'invalid'; end if;
  if p_points is null or jsonb_typeof(p_points) <> 'array' or jsonb_array_length(p_points) = 0 then
    delete from public.team_areas where team = p_team;
  elsif jsonb_array_length(p_points) < 3 or jsonb_array_length(p_points) > 200
        or exists (select 1 from jsonb_array_elements(p_points) x
                    where jsonb_typeof(x) <> 'array' or jsonb_array_length(x) <> 2
                       or (x->>0)::double precision not between -90 and 90
                       or (x->>1)::double precision not between -180 and 180) then
    return 'invalid';
  else
    insert into public.team_areas (team, points, updated_at, updated_by)
    values (p_team, p_points, now(), public.my_name())
    on conflict (team) do update set points = excluded.points, updated_at = now(), updated_by = excluded.updated_by;
  end if;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'team_areas', 'update',
          'ناوچەی کاری تیمی ' || (select name from public.teams where key = p_team)
          || case when coalesce(jsonb_array_length(p_points), 0) = 0 then ' سڕایەوە' else ' گۆڕدرا' end);
  return 'ok';
end;
$$;
revoke all on function public.save_team_area(text, jsonb) from public, anon;
grant execute on function public.save_team_area(text, jsonb) to authenticated;

-- ئاگادارییەکان: «outside» زیاد کرا
create or replace function public.admin_alerts_data()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  t time := public.iraq_now()::time;
begin
  return jsonb_build_object(
    -- 🗺️ کرێکاری سەر کار کە ئێستا لە دەرەوەی ناوچەی تیمەکەیەتی
    'outside', (select count(*) from public.outside_area_data(d) o where o.now_outside),
    'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
    'leaves', (select count(*) from public.leaves where status = 'pending'),
    'overtime', (select count(*) from public.adjustments where status = 'pending'),
    'faces', (select count(*) from public.workers where face_status = 'pending'),
    'complaints', (select count(*) from public.complaints where status = 'open'),
    'repairs', (select count(*) from public.vehicle_repairs where status = 'open'),
    'mocked', (select count(distinct d2.worker_id) from public.duty_sessions d2
                where d2.work_date = d
                  and (d2.mocked or exists (select 1 from public.locations l where l.session_id = d2.id and l.mocked))),
    'gps_off', (select count(distinct g.worker_id) from public.location_gaps(d) g where g.kind = 'gps_off'),
    'silent', (select count(*) from public.location_gaps(d) g where g.kind = 'silent'),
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
                       where h.deadline is not null and t > h.deadline and public.rest_day(d) is null
                         and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                      where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                         and not exists (select 1 from public.submissions sb
                                          where sb.team = h.team and sb.shift = h.shift and sb.work_date = d)));
end;
$$;
revoke all on function public.admin_alerts_data() from public, anon, authenticated;
grant execute on function public.admin_alerts_data() to service_role;
