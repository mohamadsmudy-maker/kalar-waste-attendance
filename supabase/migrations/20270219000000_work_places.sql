-- 📍 شوێنی کارکردن: «بازنە» یان «هێڵ» (بەسەر کۆڵانەکاندا) بۆ هەر کەسێک،
-- و دانانی یەک شوێن بۆ چەند کەسێک پێکەوە.
--
-- هێڵ: path = [ [ [lat,lng], … ], … ] (چەند بەش/کۆڵان)، buffer = دووری ڕێگەپێدراو لە هێڵەکە (مەتر).
-- بۆ هێڵ، lat/lng ناوەڕاستەکەیە و radius تیرەی دەوروبەری هەموو هێڵەکەیە، بۆ ئەوەی ئەپی کۆن
-- (کە هێڵ ناناسێت) کەسی سەر هێڵەکە ڕەت نەکاتەوە.

alter table public.attendance_points
  add column if not exists shape  text not null default 'circle',
  add column if not exists path   jsonb,
  add column if not exists buffer int;

alter table public.attendance_points drop constraint if exists attendance_points_radius_check;
alter table public.attendance_points drop constraint if exists attendance_points_shape_check;
alter table public.attendance_points add constraint attendance_points_shape_check check (
  (shape = 'circle' and radius between 20 and 2000 and path is null)
  or (shape = 'line' and radius between 20 and 20000 and path is not null and buffer between 10 and 300));

-- ئایا هێڵەکە دروستە؟ (١–٤٠ بەش، هەر بەشێک لانی کەم ٢ خاڵ، کۆی خاڵ تا ١٥٠٠)
create or replace function public.valid_path(p_path jsonb)
returns boolean
language plpgsql immutable
set search_path = public
as $$
declare
  v_line jsonb;
  v_pt   jsonb;
  v_n    int := 0;
begin
  if p_path is null or jsonb_typeof(p_path) <> 'array' or jsonb_array_length(p_path) not between 1 and 40 then
    return false;
  end if;
  for v_line in select * from jsonb_array_elements(p_path) loop
    if jsonb_typeof(v_line) <> 'array' or jsonb_array_length(v_line) < 2 then
      return false;
    end if;
    for v_pt in select * from jsonb_array_elements(v_line) loop
      v_n := v_n + 1;
      if v_n > 1500 or jsonb_typeof(v_pt) <> 'array' or jsonb_array_length(v_pt) <> 2
         or jsonb_typeof(v_pt -> 0) <> 'number' or jsonb_typeof(v_pt -> 1) <> 'number'
         or abs((v_pt ->> 0)::double precision) > 90 or abs((v_pt ->> 1)::double precision) > 180 then
        return false;
      end if;
    end loop;
  end loop;
  return true;
end;
$$;
revoke all on function public.valid_path(jsonb) from public, anon, authenticated;

-- دووری خاڵێک لە هێڵ (مەتر): نزیکترین پارچە لە هەموو بەشەکان.
-- هەمان هەژماردنی ئەپ (lib/services/place_geometry.dart).
create or replace function public.path_distance_m(p_path jsonb, p_lat double precision, p_lng double precision)
returns double precision
language sql immutable
set search_path = public
as $$
  with pts as (
    select s.seg, p.i,
           ((p.pt ->> 1)::double precision - p_lng) * 111320.0 * cos(radians(p_lat)) as x,
           ((p.pt ->> 0)::double precision - p_lat) * 110574.0 as y
      from jsonb_array_elements(p_path) with ordinality as s(line, seg)
     cross join lateral jsonb_array_elements(s.line) with ordinality as p(pt, i)
  ),
  segs as (
    select x as x1, y as y1,
           lead(x) over (partition by seg order by i) as x2,
           lead(y) over (partition by seg order by i) as y2
      from pts
  ),
  near as (
    select x1, y1, x2 - x1 as dx, y2 - y1 as dy,
           case when (x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1) = 0 then 0
                else greatest(0, least(1, -(x1 * (x2 - x1) + y1 * (y2 - y1))
                                          / ((x2 - x1) * (x2 - x1) + (y2 - y1) * (y2 - y1)))) end as t
      from segs
     where x2 is not null
  )
  select min(sqrt(power(x1 + t * dx, 2) + power(y1 + t * dy, 2))) from near;
$$;
revoke all on function public.path_distance_m(jsonb, double precision, double precision) from public, anon, authenticated;

-- پشکنینی شوێن: ok | no_location | out_of_point
create or replace function public.point_check(p_worker bigint, p_lat double precision, p_lng double precision, p_acc real)
returns text
language plpgsql stable security definer
set search_path = public
as $$
declare
  v       public.attendance_points;
  v_slack double precision := least(greatest(coalesce(p_acc, 0), 0), 50);  -- وردی GPS تا ٥٠ مەتر لێخۆشبوونی هەیە
begin
  if p_worker is null or not public.feature_on('attendance_point') then
    return 'ok';
  end if;
  select * into v from public.attendance_points where worker_id = p_worker;
  if not found then
    return 'ok';
  end if;
  if p_lat is null or p_lng is null or abs(p_lat) > 90 or abs(p_lng) > 180 then
    return 'no_location';
  end if;
  if v.shape = 'line' then
    if public.path_distance_m(v.path, p_lat, p_lng) > v.buffer + v_slack then
      return 'out_of_point';
    end if;
  elsif public.geo_km(v.lat, v.lng, p_lat, p_lng) * 1000 > v.radius + v_slack then
    return 'out_of_point';
  end if;
  return 'ok';
end;
$$;
revoke all on function public.point_check(bigint, double precision, double precision, real) from public, anon, authenticated;

create or replace function public.my_attendance_point()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object('on', public.feature_on('attendance_point'),
                            'lat', p.lat, 'lng', p.lng, 'radius', p.radius, 'label', p.label,
                            'shape', p.shape, 'path', p.path, 'buffer', p.buffer)
    from public.attendance_points p
   where p.worker_id = public.my_staff_id();
$$;

drop function if exists public.attendance_points_list();
create function public.attendance_points_list()
returns table (worker_id bigint, name text, job text, team text, lat double precision, lng double precision,
               radius int, label text, updated_at timestamptz, shape text, path jsonb, buffer int)
language sql stable security definer
set search_path = public
as $$
  select p.worker_id, w.name, w.job, w.team, p.lat, p.lng, p.radius, p.label, p.updated_at, p.shape, p.path, p.buffer
    from public.attendance_points p join public.workers w on w.id = p.worker_id
   where public.is_admin()
   order by w.name;
$$;
revoke all on function public.attendance_points_list() from public, anon;
grant execute on function public.attendance_points_list() to authenticated;

-- ئەپی کۆن: خاڵ و تیرە (ئەگەر پێشتر هێڵ بوو، دەبێتەوە بازنە)
create or replace function public.set_attendance_point(p_worker bigint, p_lat double precision, p_lng double precision,
                                                       p_radius int, p_label text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_lat is null or p_lng is null or abs(p_lat) > 90 or abs(p_lng) > 180
     or p_radius is null or p_radius not between 20 and 2000
     or not exists (select 1 from public.workers w where w.id = p_worker) then
    return 'invalid';
  end if;
  insert into public.attendance_points (worker_id, lat, lng, radius, label, shape, path, buffer, updated_at, updated_by)
  values (p_worker, p_lat, p_lng, p_radius, left(coalesce(trim(p_label), ''), 80), 'circle', null, null, now(), auth.uid())
  on conflict (worker_id) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        shape = 'circle', path = null, buffer = null, updated_at = now(), updated_by = auth.uid();
  return 'ok';
end;
$$;

-- دانانی یەک شوێن (بازنە یان هێڵ) بۆ یەک یان چەند کەسێک
create or replace function public.save_work_place(
  p_workers bigint[], p_shape text,
  p_lat double precision default null, p_lng double precision default null, p_radius int default null,
  p_path jsonb default null, p_buffer int default null, p_label text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_lat    double precision := p_lat;
  v_lng    double precision := p_lng;
  v_radius int := p_radius;
  v_path   jsonb := null;
  v_buffer int := null;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_workers is null or cardinality(p_workers) not between 1 and 500
     or exists (select 1 from unnest(p_workers) u(id)
                 where not exists (select 1 from public.workers w where w.id = u.id)) then
    return 'invalid';
  end if;
  if p_shape = 'line' then
    if p_buffer is null or p_buffer not between 10 and 300 or not public.valid_path(p_path) then
      return 'invalid';
    end if;
    select avg((p.pt ->> 0)::double precision), avg((p.pt ->> 1)::double precision)
      into v_lat, v_lng
      from jsonb_array_elements(p_path) s(line) cross join lateral jsonb_array_elements(s.line) p(pt);
    select least(20000, greatest(20, p_buffer + ceil(1000 * max(
             public.geo_km(v_lat, v_lng, (p.pt ->> 0)::double precision, (p.pt ->> 1)::double precision)))))
      into v_radius
      from jsonb_array_elements(p_path) s(line) cross join lateral jsonb_array_elements(s.line) p(pt);
    v_path := p_path;
    v_buffer := p_buffer;
  elsif p_shape = 'circle' then
    if v_lat is null or v_lng is null or abs(v_lat) > 90 or abs(v_lng) > 180
       or v_radius is null or v_radius not between 20 and 2000 then
      return 'invalid';
    end if;
  else
    return 'invalid';
  end if;
  insert into public.attendance_points (worker_id, lat, lng, radius, label, shape, path, buffer, updated_at, updated_by)
  select u.id, v_lat, v_lng, v_radius, left(coalesce(trim(p_label), ''), 80), p_shape, v_path, v_buffer, now(), auth.uid()
    from (select distinct unnest(p_workers) as id) u
  on conflict (worker_id) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        shape = excluded.shape, path = excluded.path, buffer = excluded.buffer,
        updated_at = now(), updated_by = auth.uid();
  return 'ok';
end;
$$;
revoke all on function public.save_work_place(bigint[], text, double precision, double precision, int, jsonb, int, text)
  from public, anon;
grant execute on function public.save_work_place(bigint[], text, double precision, double precision, int, jsonb, int, text)
  to authenticated;

create or replace function public.clear_work_places(p_workers bigint[])
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_workers is null or cardinality(p_workers) not between 1 and 500 then return 'invalid'; end if;
  delete from public.attendance_points where worker_id = any (p_workers);
  return 'ok';
end;
$$;
revoke all on function public.clear_work_places(bigint[]) from public, anon;
grant execute on function public.clear_work_places(bigint[]) to authenticated;
