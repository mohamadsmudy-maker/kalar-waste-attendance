-- 📍 شوێنی ناردنی ئامادەبوون بۆ هەر ستافێک
-- ئەدمین لەسەر نەخشە بۆ هەر کەسێک (کرێکار، شۆفێر، چاودێر) خاڵێک و تیرەیەک دیاری دەکات.
-- کاتێک سویچی «attendance_point» چالاکە، ئەو کەسە تەنها لە ناو ئەو بازنەیەدا دەتوانێت
-- ئامادەبوون بنێرێت (چاودێر: ناردنی لیست و ئامادەبوونی خۆی؛ کرێکار: دەستپێکردنی کار).

create table if not exists public.attendance_points (
  worker_id  bigint primary key references public.workers(id) on delete cascade,
  lat        double precision not null check (abs(lat) <= 90),
  lng        double precision not null check (abs(lng) <= 180),
  radius     int not null default 150 check (radius between 20 and 2000),
  label      text not null default '' check (length(label) <= 80),
  updated_at timestamptz not null default now(),
  updated_by uuid
);
alter table public.attendance_points enable row level security;
drop policy if exists attendance_points_admin on public.attendance_points;
create policy attendance_points_admin on public.attendance_points
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
drop policy if exists attendance_points_own on public.attendance_points;
create policy attendance_points_own on public.attendance_points
  for select to authenticated using (worker_id = public.my_staff_id());
grant select, insert, update, delete on public.attendance_points to authenticated;

-- سویچی نوێ (بە بنەڕەت کوژاوە)
create or replace function public.features()
 returns jsonb
 language sql
 stable security definer
 set search_path to 'public'
as $function$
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
           'attendance_point',       false,
           'selfie_keep_days',       60)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
$function$;

-- پشکنینی شوێن: ok | no_location | out_of_point
create or replace function public.point_check(p_worker bigint, p_lat double precision, p_lng double precision, p_acc real)
returns text
language plpgsql stable security definer
set search_path = public
as $$
declare
  v public.attendance_points;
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
  -- وردی GPS تا ٥٠ مەتر لێخۆشبوونی هەیە
  if public.geo_km(v.lat, v.lng, p_lat, p_lng) * 1000 > v.radius + least(greatest(coalesce(p_acc, 0), 0), 50) then
    return 'out_of_point';
  end if;
  return 'ok';
end;
$$;
revoke all on function public.point_check(bigint, double precision, double precision, real) from public, anon, authenticated;

-- خاڵی خۆم (بۆ ئەپ: پێشپشکنین و نیشاندان)
create or replace function public.my_attendance_point()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object('on', public.feature_on('attendance_point'),
                            'lat', p.lat, 'lng', p.lng, 'radius', p.radius, 'label', p.label)
    from public.attendance_points p
   where p.worker_id = public.my_staff_id();
$$;

create or replace function public.attendance_points_list()
returns table (worker_id bigint, name text, job text, team text, lat double precision, lng double precision,
               radius int, label text, updated_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select p.worker_id, w.name, w.job, w.team, p.lat, p.lng, p.radius, p.label, p.updated_at
    from public.attendance_points p join public.workers w on w.id = p.worker_id
   where public.is_admin()
   order by w.name;
$$;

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
  insert into public.attendance_points (worker_id, lat, lng, radius, label, updated_at, updated_by)
  values (p_worker, p_lat, p_lng, p_radius, left(coalesce(trim(p_label), ''), 80), now(), auth.uid())
  on conflict (worker_id) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        updated_at = now(), updated_by = auth.uid();
  return 'ok';
end;
$$;

create or replace function public.clear_attendance_point(p_worker bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  delete from public.attendance_points where worker_id = p_worker;
  return 'ok';
end;
$$;

-- ناردنی لیست: چاودێر تەنها لە شوێنی خۆیەوە
create or replace function public.submit_attendance(p_team text, p_shift text, p_absent bigint[], p_date date default null::date,
  p_lat double precision default null::double precision, p_lng double precision default null::double precision,
  p_acc real default null::real)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_admin    boolean := public.is_admin();
  v_now      timestamp := public.iraq_now();
  v_date     date := coalesce(p_date, public.iraq_now()::date);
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
  select h.deadline into v_deadline from public.team_shift_hours h where h.team = p_team and h.shift = p_shift;
  if not v_admin then
    if v_date <> v_now::date then
      return 'forbidden';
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
                                  lat, lng, accuracy)
  values (p_team, p_shift, v_date, auth.uid(), public.my_name(), now(), v_absent, v_total, p_lat, p_lng, p_acc)
  on conflict (team, shift, work_date)
    do update set submitted_by = excluded.submitted_by, submitted_by_name = excluded.submitted_by_name,
                  submitted_at = excluded.submitted_at,
                  lat = excluded.lat, lng = excluded.lng, accuracy = excluded.accuracy,
                  absent_count = excluded.absent_count, total_count = excluded.total_count;
  if v_date = public.iraq_now()::date and public.my_staff_id() is not null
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

-- ئامادەبوونی خۆی (چاودێر): ئێستا شوێنیش وەردەگرێت
drop function if exists public.submit_my_attendance(text, boolean);
create or replace function public.submit_my_attendance(p_shift text, p_present boolean,
  p_lat double precision default null, p_lng double precision default null, p_acc real default null)
 returns text
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare
  v_me    bigint := public.my_staff_id();
  v_date  date := public.iraq_now()::date;
  v_point text;
begin
  if v_me is null or not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'supervisor')
     or not exists (select 1 from public.workers w where w.id = v_me and w.job = 'supervisor' and w.active) then
    return 'forbidden';
  end if;
  if p_present is null or not exists (select 1 from public.worker_shifts ws where ws.worker_id = v_me and ws.shift = p_shift) then
    return 'invalid';
  end if;
  if public.on_leave(v_me, p_shift, v_date) then
    return 'leave';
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
  on conflict (worker_id, shift, work_date)
    do update set present = excluded.present, note = null,
                  marked_at = case when public.attendance.present is distinct from excluded.present
                                   then now() else public.attendance.marked_at end;
  return 'ok';
end;
$function$;
grant execute on function public.submit_my_attendance(text, boolean, double precision, double precision, real) to authenticated;
