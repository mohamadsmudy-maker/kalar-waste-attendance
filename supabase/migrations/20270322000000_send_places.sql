-- 📍 دوو شوێنی جیا: لە کوێ ئامادەبوون دەنێرن، و لە کوێ کار دەکەن.
--
-- پێشتر هەر کەسێک تەنها یەک شوێنی هەبوو (attendance_points) و بۆ هەردووکیان بەکاردەهات. بەڵام چاودێر و
-- کارمەندانی تیمێک (بۆ نموونە ناوبازاڕ) لە شوێنێک کۆدەبنەوە و ئامادەبوون دەنێرن، پاشان لە شوێنێکی تر کار دەکەن.
--
--   • send_places (نوێ): شوێنی ناردنی ئامادەبوون. یەک جار بۆ هەر تیم و شەفتێک دادەنرێت: بۆ چاودێرەکەی و هەموو
--     کرێکار و شۆفێرەکانی. کەسێک دەتوانێت شوێنێکی تایبەتی خۆی هەبێت؛ ئەوە لە هی تیمەکەی گرنگترە.
--     سویچی «attendance_point» تەنها ئەمە دەپشکنێت.
--   • attendance_points (ناوە کۆنەکەی ماوە): شوێنی کارکردنی هەر کەسێک، بۆ نەخشە و پێداچوونەوە. ڕێگری لە ناردن
--     ناکات. ئەوانەی پێشتر دانراون لێرە دەمێننەوە، و ئەپی کۆنی سەرپەرشتیار هەر ئەمە دەگۆڕێت.

comment on table public.attendance_points is 'شوێنی کارکردنی هەر کەسێک (ناوە کۆنەکەیەتی). شوێنی ناردنی ئامادەبوون: send_places';

create table if not exists public.send_places (
  id         bigint generated always as identity primary key,
  team       text references public.teams(key) on update cascade on delete cascade,
  shift      text references public.shifts(key) on update cascade on delete cascade,
  worker_id  bigint references public.workers(id) on delete cascade,
  lat        double precision not null check (abs(lat) <= 90),
  lng        double precision not null check (abs(lng) <= 180),
  radius     int not null,
  label      text not null default '' check (length(label) <= 80),
  shape      text not null default 'circle',
  path       jsonb,
  buffer     int,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  constraint send_places_team_key unique (team, shift),
  constraint send_places_worker_key unique (worker_id),
  -- تیم و شەفتێک، یان کەسێک
  constraint send_places_for_check check (case when worker_id is null then team is not null and shift is not null
                                               else team is null and shift is null end),
  constraint send_places_shape_check check (
    (shape = 'circle' and radius between 20 and 2000 and path is null)
    or (shape = 'line' and radius between 20 and 20000 and path is not null and buffer between 10 and 300))
);
comment on table public.send_places is 'شوێنی ناردنی ئامادەبوون: بۆ تیم و شەفتێک (چاودێر و کارمەندەکانی)، یان تایبەت بە کەسێک';
create index if not exists send_places_shift_idx on public.send_places (shift);
-- تەنها لە ڕێگەی فەنکشنەکانەوە
alter table public.send_places enable row level security;
revoke all on public.send_places from anon, authenticated;

-- چەند مەتر لە دەرەوەی شوێنێکە (٠ یان کەمتر: لە ناوەوەیەتی)
create or replace function public.place_off_m(
  p_shape text, p_mid_lat double precision, p_mid_lng double precision, p_radius int, p_path jsonb, p_buffer int,
  p_lat double precision, p_lng double precision)
returns double precision
language sql immutable
set search_path = public
as $$
  select case when p_shape = 'line' then public.path_distance_m(p_path, p_lat, p_lng) - p_buffer
              else public.geo_km(p_mid_lat, p_mid_lng, p_lat, p_lng) * 1000 - p_radius end;
$$;
revoke all on function public.place_off_m(text, double precision, double precision, int, jsonb, int, double precision, double precision)
  from public, anon, authenticated;

-- ئەو شوێنانەی ئەم کەسە لەم شەفت و ڕۆژەدا دەتوانێت ئامادەبوونیان لێوە بنێرێت. هیچ ڕیزێک = لە هەر شوێنێکەوە.
--   • شوێنی تایبەتی خۆی؛ ئەگەر نەبوو، هی تیمەکەی. ئەوەی ئەمڕۆ گواستراوەتەوە: هی هەردوو تیمەکە دەبێت.
--   • چاودێر: هی ئەو تیمانەی چاودێرییان دەکات. p_team: تەنها بۆ ناردنی لیستی ئەو تیمە.
--   • ئەگەر یەکێک لەو تیمانە شوێنی بۆ دانەنرابێت، سنووردار ناکرێت.
create or replace function public.send_places_for(p_worker bigint, p_shift text, p_date date, p_team text default null)
returns setof public.send_places
language sql stable security definer
set search_path = public
as $$
  with own as (
    select s.* from public.send_places s where s.worker_id = p_worker
  ),
  mine as (
    select p_team as team where p_team is not null
    union
    select x.team
      from public.workers w
     cross join lateral (values (public.shift_team(w.id, p_shift)), (public.effective_team(w.id, p_shift, p_date))) x(team)
     where p_team is null and w.id = p_worker and w.job in ('worker', 'driver')
    union
    select st.team
      from public.workers w
      join public.profiles p on p.worker_id = w.id and p.role = 'supervisor'
      join public.supervisor_teams st on st.user_id = p.id
     where p_team is null and w.id = p_worker and w.job = 'supervisor'
  )
  select * from own
  union all
  select s.*
    from public.send_places s join mine on mine.team = s.team
   where s.shift = p_shift and not exists (select 1 from own)
     and not exists (select 1 from mine m
                      where not exists (select 1 from public.send_places x where x.team = m.team and x.shift = p_shift));
$$;
revoke all on function public.send_places_for(bigint, text, date, text) from public, anon, authenticated;

-- پشکنینی شوێنی ناردن: ok | no_location | out_of_point
drop function if exists public.point_check(bigint, double precision, double precision, real);
create or replace function public.point_check(p_worker bigint, p_shift text, p_date date, p_team text,
                                               p_lat double precision, p_lng double precision, p_acc real)
returns text
language plpgsql stable security definer
set search_path = public
as $$
declare
  v_slack double precision := least(greatest(coalesce(p_acc, 0), 0), 50);  -- وردی GPS تا ٥٠ مەتر لێخۆشبوونی هەیە
begin
  if not public.feature_on('attendance_point')
     or not exists (select 1 from public.send_places_for(p_worker, p_shift, p_date, p_team)) then
    return 'ok';
  end if;
  if p_lat is null or p_lng is null or abs(p_lat) > 90 or abs(p_lng) > 180 then
    return 'no_location';
  end if;
  if exists (select 1 from public.send_places_for(p_worker, p_shift, p_date, p_team) s
              where public.place_off_m(s.shape, s.lat, s.lng, s.radius, s.path, s.buffer, p_lat, p_lng) <= v_slack) then
    return 'ok';
  end if;
  return 'out_of_point';
end;
$$;
revoke all on function public.point_check(bigint, text, date, text, double precision, double precision, real) from public, anon, authenticated;

-- ── ئەپ: شوێنەکانی خۆم ──────────────────────────────────────────────
-- بۆ هەر شەفتێکی خۆم (team = null: ئامادەبوونی خۆم)، و چاودێر: بۆ لیستی هەر تیمێک. ئەوەی لێرە نەبێت سنووری نییە.
create or replace function public.my_send_places()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with ask as (
    select ws.shift, null::text as team from public.worker_shifts ws where ws.worker_id = public.my_staff_id()
    union all
    select s.key, st.team
      from public.supervisor_teams st
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
     cross join public.shifts s
     where st.user_id = auth.uid()
  )
  select jsonb_build_object(
           'on', public.feature_on('attendance_point'),
           'rows', coalesce(jsonb_agg(jsonb_build_object('shift', a.shift, 'team', a.team, 'places', l.places))
                              filter (where l.places is not null), '[]'::jsonb))
    from ask a
   cross join lateral (
     select jsonb_agg(jsonb_build_object('lat', x.lat, 'lng', x.lng, 'radius', x.radius, 'label', x.label,
                                         'shape', x.shape, 'path', x.path, 'buffer', x.buffer) order by x.id) as places
       from public.send_places_for(public.my_staff_id(), a.shift, public.iraq_now()::date, a.team) x
   ) l;
$$;
revoke all on function public.my_send_places() from public, anon;
grant execute on function public.my_send_places() to authenticated;

-- ئەپی کۆن تەنها یەک شوێن دەناسێت: هی ئەو شەفتەی کاتی دەستپێکی لە ئێستاوە نزیکترە.
-- چەند شوێنێک بن (چاودێری چەند تیم): null، و سێرڤەر خۆی لە کاتی ناردندا دەیپشکنێت.
create or replace function public.my_attendance_point()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with s as (
    select ws.worker_id, ws.shift
      from public.worker_shifts ws
      left join public.team_shift_hours h
             on h.shift = ws.shift and h.team = public.effective_team(ws.worker_id, ws.shift, public.iraq_now()::date)
     where ws.worker_id = public.my_staff_id()
     order by abs(extract(epoch from h.start_time - public.iraq_now()::time)) nulls last, ws.shift
     limit 1
  ),
  p as (
    select x.* from s cross join lateral public.send_places_for(s.worker_id, s.shift, public.iraq_now()::date) x
  )
  select jsonb_build_object('on', public.feature_on('attendance_point'),
                            'lat', p.lat, 'lng', p.lng, 'radius', p.radius,
                            'label', coalesce(nullif(p.label, ''), 'شوێنی ناردنی ئامادەبوون'),
                            'shape', p.shape, 'path', p.path, 'buffer', p.buffer)
    from p
   where (select count(*) from p) = 1;
$$;

-- ── سەرپەرشتیار: لیست، دانان، لابردن ─────────────────────────────────
create or replace function public.send_places_list()
returns table (worker_id bigint, team text, shift text, name text, job text, lat double precision, lng double precision,
               radius int, label text, updated_at timestamptz, shape text, path jsonb, buffer int)
language sql stable security definer
set search_path = public
as $$
  select p.worker_id, coalesce(p.team, w.team), p.shift, coalesce(w.name, t.name || ' • ' || s.name), coalesce(w.job, ''),
         p.lat, p.lng, p.radius, p.label, p.updated_at, p.shape, p.path, p.buffer
    from public.send_places p
    left join public.workers w on w.id = p.worker_id
    left join public.teams t on t.key = p.team
    left join public.shifts s on s.key = p.shift
   where public.is_admin()
   order by p.worker_id nulls first, t.sort, s.sort, w.name;
$$;
revoke all on function public.send_places_list() from public, anon;
grant execute on function public.send_places_list() to authenticated;

-- شێوەی شوێنێک وەک لە خشتەدا هەڵدەگیرێت؛ هیچ ڕیزێک = دروست نییە.
-- هێڵ: ناوەڕاستەکەی و تیرەی دەوروبەری هەموو هێڵەکە، بۆ ئەپێک کە هێڵ ناناسێت.
create or replace function public._place_shape(p_shape text, p_lat double precision, p_lng double precision, p_radius int,
                                               p_path jsonb, p_buffer int)
returns table (lat double precision, lng double precision, radius int, path jsonb, buffer int)
language plpgsql immutable
set search_path = public
as $$
begin
  if p_shape = 'line' then
    if p_buffer is null or p_buffer not between 10 and 300 or not public.valid_path(p_path) then
      return;
    end if;
    return query
      with pts as (
        select (p.pt ->> 0)::double precision as y, (p.pt ->> 1)::double precision as x
          from jsonb_array_elements(p_path) s(line) cross join lateral jsonb_array_elements(s.line) p(pt)
      ),
      mid as (select avg(pts.y) as y, avg(pts.x) as x from pts)
      select mid.y, mid.x,
             least(20000, greatest(20, p_buffer + ceil(1000 * max(public.geo_km(mid.y, mid.x, pts.y, pts.x)))))::int,
             p_path, p_buffer
        from mid cross join pts
       group by mid.y, mid.x;
  elsif p_shape = 'circle' and abs(p_lat) <= 90 and abs(p_lng) <= 180 and p_radius between 20 and 2000 then
    return query select p_lat, p_lng, p_radius, null::jsonb, null::int;
  end if;
end;
$$;
revoke all on function public._place_shape(text, double precision, double precision, int, jsonb, int) from public, anon, authenticated;

-- بۆ کێ: p_groups = [{"team": …, "shift": …}, …] و/یان p_workers. null = دروست نییە؛ ئەگەرنا ناوەکانیان بۆ تۆماری گۆڕانکاری
create or replace function public._send_for(p_groups jsonb, p_workers bigint[])
returns text
language plpgsql stable security definer
set search_path = public
as $$
declare
  v_people int := coalesce(cardinality(p_workers), 0);
begin
  if jsonb_typeof(coalesce(p_groups, '[]')) <> 'array' or jsonb_array_length(coalesce(p_groups, '[]')) > 100 or v_people > 500
     or jsonb_array_length(coalesce(p_groups, '[]')) + v_people = 0
     or exists (select 1 from jsonb_array_elements(p_groups) g
                 where jsonb_typeof(g) <> 'object'
                    or not exists (select 1 from public.teams t where t.key = g ->> 'team' and t.key <> 'supervisors')
                    or not exists (select 1 from public.shifts s where s.key = g ->> 'shift'))
     or exists (select 1 from unnest(p_workers) u(id) where not exists (select 1 from public.workers w where w.id = u.id)) then
    return null;
  end if;
  return array_to_string(array(
           select public.audit_team(g ->> 'team') || ' (' || public.audit_shift(g ->> 'shift') || ')' from jsonb_array_elements(p_groups) g
         ) || case when v_people > 5 then array[v_people || ' کەس']
                   else array(select w.name from public.workers w where w.id = any (p_workers) order by w.name) end, '، ');
end;
$$;
revoke all on function public._send_for(jsonb, bigint[]) from public, anon, authenticated;

create or replace function public.save_send_place(
  p_groups jsonb, p_workers bigint[], p_shape text,
  p_lat double precision default null, p_lng double precision default null, p_radius int default null,
  p_path jsonb default null, p_buffer int default null, p_label text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v       record;
  v_for   text;
  v_label text := left(coalesce(trim(p_label), ''), 80);
begin
  if not public.is_admin() then return 'forbidden'; end if;
  v_for := public._send_for(p_groups, p_workers);
  select * into v from public._place_shape(p_shape, p_lat, p_lng, p_radius, p_path, p_buffer);
  if v_for is null or not found then
    return 'invalid';
  end if;
  insert into public.send_places (team, shift, lat, lng, radius, label, shape, path, buffer, updated_at, updated_by)
  select g.team, g.shift, v.lat, v.lng, v.radius, v_label, p_shape, v.path, v.buffer, now(), auth.uid()
    from (select distinct e ->> 'team' as team, e ->> 'shift' as shift from jsonb_array_elements(p_groups) e) g
  on conflict (team, shift) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        shape = excluded.shape, path = excluded.path, buffer = excluded.buffer,
        updated_at = excluded.updated_at, updated_by = excluded.updated_by;
  insert into public.send_places (worker_id, lat, lng, radius, label, shape, path, buffer, updated_at, updated_by)
  select u.id, v.lat, v.lng, v.radius, v_label, p_shape, v.path, v.buffer, now(), auth.uid()
    from (select distinct unnest(p_workers) as id) u
  on conflict (worker_id) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        shape = excluded.shape, path = excluded.path, buffer = excluded.buffer,
        updated_at = excluded.updated_at, updated_by = excluded.updated_by;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'send_places', 'update', 'شوێنی ناردنی ئامادەبوون دانرا: ' || v_for);
  return 'ok';
end;
$$;
revoke all on function public.save_send_place(jsonb, bigint[], text, double precision, double precision, int, jsonb, int, text)
  from public, anon;
grant execute on function public.save_send_place(jsonb, bigint[], text, double precision, double precision, int, jsonb, int, text)
  to authenticated;

create or replace function public.clear_send_places(p_groups jsonb, p_workers bigint[])
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_for text;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  v_for := public._send_for(p_groups, p_workers);
  if v_for is null then return 'invalid'; end if;
  delete from public.send_places s
   where s.worker_id = any (p_workers)
      or exists (select 1 from jsonb_array_elements(p_groups) g where g ->> 'team' = s.team and g ->> 'shift' = s.shift);
  if found then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'send_places', 'delete', 'شوێنی ناردنی ئامادەبوون لابرا: ' || v_for);
  end if;
  return 'ok';
end;
$$;
revoke all on function public.clear_send_places(jsonb, bigint[]) from public, anon;
grant execute on function public.clear_send_places(jsonb, bigint[]) to authenticated;

-- شوێنی کارکردن: هەمان کار، بە پشکنینی هاوبەشی _place_shape
create or replace function public.save_work_place(
  p_workers bigint[], p_shape text,
  p_lat double precision default null, p_lng double precision default null, p_radius int default null,
  p_path jsonb default null, p_buffer int default null, p_label text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v record;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_workers is null or cardinality(p_workers) not between 1 and 500
     or exists (select 1 from unnest(p_workers) u(id)
                 where not exists (select 1 from public.workers w where w.id = u.id)) then
    return 'invalid';
  end if;
  select * into v from public._place_shape(p_shape, p_lat, p_lng, p_radius, p_path, p_buffer);
  if not found then return 'invalid'; end if;
  insert into public.attendance_points (worker_id, lat, lng, radius, label, shape, path, buffer, updated_at, updated_by)
  select u.id, v.lat, v.lng, v.radius, left(coalesce(trim(p_label), ''), 80), p_shape, v.path, v.buffer, now(), auth.uid()
    from (select distinct unnest(p_workers) as id) u
  on conflict (worker_id) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        shape = excluded.shape, path = excluded.path, buffer = excluded.buffer,
        updated_at = now(), updated_by = auth.uid();
  return 'ok';
end;
$$;

-- ── ناردن: شوێنی ئەو تیم و شەفتە دەپشکنرێت ──────────────────────────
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

create or replace function public.submit_my_attendance(p_shift text, p_present boolean,
  p_lat double precision default null, p_lng double precision default null, p_acc real default null, p_at timestamptz default null)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $$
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
    v_point := public.point_check(v_me, p_shift, v_date, null, p_lat, p_lng, p_acc);
    if v_point <> 'ok' then
      return v_point;
    end if;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  values (v_me, p_shift, v_date, 'supervisors', p_present, null, now())
  on conflict (worker_id, shift, work_date) do nothing;
  return 'ok';
end;
$$;
revoke all on function public.submit_my_attendance(text, boolean, double precision, double precision, real, timestamptz) from public, anon;
grant execute on function public.submit_my_attendance(text, boolean, double precision, double precision, real, timestamptz) to authenticated;

-- ── پێداچوونەوەی هاتن: دەستپێکردن لە شوێنی ناردن «دوور لە شوێنی کار» نییە ──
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
   ) wk
   cross join lateral (
     -- شوێنی ناردنی خۆی، ئەگەر نەبوو هی تیمی ئەو ڕۆژەی. زۆربەیان لەوێن: send_places_for (قورسترە) پێویست نابێت
     select min(public.place_off_m(x.shape, x.lat, x.lng, x.radius, x.path, x.buffer, p.lat, p.lng)) as m
       from public.send_places x
      where p.lat is not null
        and (x.worker_id = h.worker_id
             or (x.team = h.team and x.shift = h.shift
                 and not exists (select 1 from public.send_places o where o.worker_id = h.worker_id)))
     offset 0
   ) sd
   cross join lateral (
     -- دەستپێکردن لە شوێنی ناردنی ئامادەبوونیش ئاساییە: دووری لە نزیکترینیان
     select case when wk.m <= 100 or sd.m is null then wk.m
                 when sd.m <= 100 then sd.m
                 else least(wk.m, (select min(public.place_off_m(x.shape, x.lat, x.lng, x.radius, x.path, x.buffer, p.lat, p.lng))
                                     from public.send_places_for(h.worker_id, h.shift, h.work_date) x)) end as m
     offset 0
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

-- ── دەرچوون لە ناوچەی کار ───────────────────────────────────────────
create or replace function public.outside_area_data(p_date date default null)
returns table (worker_id bigint, name text, team text, out_points int, total_points int,
               first_out timestamptz, last_out timestamptz, now_outside boolean, lat double precision, lng double precision)
language sql stable security definer
set search_path = public
as $$
  with day as (select coalesce(p_date, public.iraq_now()::date) as d),
  pts as (
    select s.worker_id, s.id as sid, s.shift, s.work_date, s.ended_at, l.recorded_at, l.lat, l.lng,
           public.effective_team(s.worker_id, s.shift, s.work_date) as tm
      from public.duty_sessions s
      join day on s.work_date = day.d
      join public.locations l on l.session_id = s.id
     where l.accuracy is null or l.accuracy <= 100
  ),
  -- لە شوێنی ناردنی ئامادەبوون کۆدەبنەوە: ئەوە دەرچوون نییە
  sp as materialized (
    select d.sid, x.shape, x.lat, x.lng, x.radius, x.path, x.buffer
      from (select distinct p.sid, p.worker_id, p.shift, p.work_date from pts p join public.team_areas a on a.team = p.tm) d
     cross join lateral public.send_places_for(d.worker_id, d.shift, d.work_date) x
  ),
  chk as (
    select p.*, not public.point_in_area(a.points, p.lat, p.lng)
                and not exists (select 1 from sp x where x.sid = p.sid
                                   and public.place_off_m(x.shape, x.lat, x.lng, x.radius, x.path, x.buffer, p.lat, p.lng) <= 50) as outside,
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

create or replace function public.outside_now_count()
returns int
language sql stable security definer
set search_path = public
as $$
  select count(distinct x.worker_id)::int from (
    select s.worker_id, s.shift, s.work_date, array_agg(p.lat) as lats, array_agg(p.lng) as lngs
      from public.duty_sessions s
      join public.team_areas a on a.team = public.effective_team(s.worker_id, s.shift, s.work_date)
      cross join lateral (
        select l.lat, l.lng from public.locations l
         where l.session_id = s.id and (l.accuracy is null or l.accuracy <= 100)
           and l.recorded_at > now() - interval '40 minutes'
         order by l.recorded_at desc limit 3
      ) p
     where s.work_date = public.iraq_now()::date and s.ended_at is null
     group by s.worker_id, s.id
    having count(*) = 3 and bool_and(not public.point_in_area(a.points, p.lat, p.lng))
  ) x
   -- شوێنی ناردنی ئامادەبوون دەرچوون نییە
   where not exists (select 1 from public.send_places_for(x.worker_id, x.shift, x.work_date) y cross join unnest(x.lats, x.lngs) q(lat, lng)
                      where public.place_off_m(y.shape, y.lat, y.lng, y.radius, y.path, y.buffer, q.lat, q.lng) <= 50);
$$;
revoke all on function public.outside_now_count() from public, anon, authenticated;

-- ── ئامادەیی ────────────────────────────────────────────────────────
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
  -- 🗺 تیمێک کە نە ناوچەی کار و نە شوێنی ناردنی ئامادەبوونی هەیە: ناتوانرێت بزانرێت لە شوێنی خۆی دەستی پێکردووە
  r := r || (select jsonb_build_object('key', 'teams_no_area', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select t.name as name, row_number() over (order by t.name) rn from public.teams t
                      where not exists (select 1 from public.team_areas a where a.team = t.key)
                        and exists (select 1 from public.workers w
                                     where w.active and w.job in ('worker', 'driver') and w.team = t.key
                                       and not exists (select 1 from public.attendance_points ap where ap.worker_id = w.id)
                                       and not exists (select 1 from public.send_places sp
                                                        where sp.worker_id = w.id
                                                           or (sp.team = t.key and exists (select 1 from public.worker_shifts ws
                                                                                            where ws.worker_id = w.id and ws.shift = sp.shift))))) x);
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
