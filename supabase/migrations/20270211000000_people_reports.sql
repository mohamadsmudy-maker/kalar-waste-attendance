-- 📊 ڕاپۆرتی ئامادەبوون، لێبڕین و ئیزافی، کارمەندان و جووڵەی ئۆتۆمبێل
-- «ڕۆژی بێ داتا»: شەفتێکی تیمێک کە نە لیستی بۆ نێردراوە و نە کەس دەستی بە کار کردووە لە ئەپ؛
-- هەموو تۆمارەکانی خۆکارن. ئەوە غیابی ڕاستەقینە نییە، بۆیە لە ڕێژەکاندا هەژمار ناکرێت.
-- (مووچە لێرە دەستکاری ناکرێت.)

create or replace function public.attendance_counted(p_from date, p_to date)
returns table (worker_id bigint, shift text, work_date date, team text, present boolean,
               auto boolean, nodata boolean, excused boolean)
language sql stable security definer
set search_path = public
as $$
  with a as (
    select x.worker_id, x.shift, x.work_date, x.team, x.present,
           (not x.present and x.note is not distinct from public.auto_absent_note()) as auto
      from attendance x where x.work_date between p_from and p_to
  ), days as (
    select g::date as d, public.rest_day(g::date) is not null as rest
      from generate_series(p_from, p_to, interval '1 day') g
  )
  select a.worker_id, a.shift, a.work_date, a.team, a.present, a.auto,
         bool_and(a.auto) over (partition by a.team, a.shift, a.work_date)
           and not exists (select 1 from submissions s
                            where s.team = a.team and s.shift = a.shift and s.work_date = a.work_date),
         -- مۆڵەت، یان غیاب لە هەینی/پشوو: غیاب نییە
         (not a.present and days.rest)
           or exists (select 1 from leaves l
                       where l.worker_id = a.worker_id and l.status = 'approved'
                         and a.work_date between l.from_date and l.to_date
                         and (l.shift is null or l.shift = a.shift))
    from a join days on days.d = a.work_date;
$$;
revoke all on function public.attendance_counted(date, date) from public, anon, authenticated;

-- ماوەی پێشوو: مانگ/ساڵی تەواو ← مانگ/ساڵی پێشوو؛ ئەگەرنا هەمان ژمارەی ڕۆژ
create or replace function public.report_prev(f date, t date, out pf date, out pt date)
language sql immutable
set search_path = public
as $$
  select case when f = date_trunc('month', f)::date and t = (date_trunc('month', f) + interval '1 month - 1 day')::date
                then (f - interval '1 month')::date
              when f = date_trunc('year', f)::date and t = (date_trunc('year', f) + interval '1 year - 1 day')::date
                then (f - interval '1 year')::date
              else f - (t - f + 1) end,
         f - 1;
$$;
revoke all on function public.report_prev(date, date) from public, anon, authenticated;

create or replace function public.month_stats(p_month date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  d0 date := date_trunc('month', p_month)::date;
  d1 date := (date_trunc('month', p_month) + interval '1 month')::date;
  p0 date := (date_trunc('month', p_month) - interval '1 month')::date;
  res jsonb;
begin
  if not public.is_admin() then return null; end if;
  with al as (
    select x.team, x.worker_id, x.work_date, x.present, x.work_date >= d0 as cur, x.nodata, x.shift
      from public.attendance_counted(p0, d1 - 1) x
     where not x.excused
  ),
  nd as (
    select count(distinct (al.team, al.shift, al.work_date)) as n from al where al.cur and al.nodata
  ),
  a as (select * from al where not al.nodata),
  t as (
    select tm.key, tm.name, tm.sort,
           count(*) filter (where a.cur and a.present)          as present,
           count(*) filter (where a.cur and not a.present)      as absent,
           count(*) filter (where not a.cur and a.present)      as p_present,
           count(*) filter (where not a.cur and not a.present)  as p_absent,
           count(distinct a.worker_id) filter (where a.cur)     as workers
      from public.teams tm
      left join a on a.team = tm.key
     group by tm.key, tm.name, tm.sort
  ),
  chk as (
    select w.team, count(*) as missed
      from public.presence_checks c
      join public.workers w on w.id = c.worker_id
     where c.requested_at >= d0 and c.requested_at < d1
       and (c.answered_at is null or c.answered_at > c.requested_at + make_interval(mins => c.window_minutes))
       and now() > c.requested_at + make_interval(mins => c.window_minutes)
     group by 1
  ),
  mock as (
    select w.team, count(distinct (d.worker_id, d.work_date)) as days
      from public.duty_sessions d
      join public.workers w on w.id = d.worker_id
     where d.work_date >= d0 and d.work_date < d1
       and (d.mocked or exists (select 1 from public.locations l where l.session_id = d.id and l.mocked))
     group by 1
  ),
  sup as (
    select st.team, string_agg(coalesce(p.name, p.phone), '، ' order by p.name) as names
      from public.supervisor_teams st
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
     group by 1
  ),
  top as (
    select a.worker_id, w.name, w.team, count(*) as absent
      from a join public.workers w on w.id = a.worker_id
     where a.cur and not a.present
     group by 1, 2, 3
     order by 4 desc, 2
     limit 15
  ),
  days as (
    select a.work_date, count(*) filter (where not a.present) as absent, count(*) as total
      from a where a.cur group by 1
  )
  select jsonb_build_object(
    'teams', coalesce((select jsonb_agg(jsonb_build_object(
                 'team', t.key, 'name', t.name, 'supervisors', sup.names, 'workers', t.workers,
                 'present', t.present, 'absent', t.absent,
                 'prev_present', t.p_present, 'prev_absent', t.p_absent,
                 'missed_checks', coalesce(chk.missed, 0), 'mock_days', coalesce(mock.days, 0))
               order by t.sort, t.name)
             from t left join sup on sup.team = t.key
                    left join chk on chk.team = t.key
                    left join mock on mock.team = t.key
            where t.present + t.absent + t.p_present + t.p_absent > 0), '[]'),
    'top_absent', coalesce((select jsonb_agg(jsonb_build_object('worker_id', worker_id, 'name', name,
                 'team', team, 'absent', absent) order by absent desc, name) from top), '[]'),
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', work_date, 'absent', absent, 'total', total)
                 order by work_date) from days), '[]'),
    'pending', jsonb_build_object(
                 'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
                 'leaves', (select count(*) from public.leaves where status = 'pending'),
                 'overtime', (select count(*) from public.adjustments where status = 'pending'),
                 'faces', (select count(*) from public.workers where face_status = 'pending')),
    'nodata', (select n from nd),
    'closed', public.month_closed(d0))
  into res;
  return res;
end;
$$;

create or replace function public.weekly_report_data(p_to date default null)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with r as (
    select coalesce(p_to, public.iraq_now()::date) - 6 as d0, coalesce(p_to, public.iraq_now()::date) as d1
  ),
  a as (
    select x.* from r, lateral public.attendance_counted(r.d0, r.d1) x where not x.nodata and not x.excused
  ),
  j as (
    select x.* from public.adjustments x, r where x.status = 'approved' and x.work_date between r.d0 and r.d1
  )
  select jsonb_build_object(
    'from', r.d0,
    'to', r.d1,
    'present', (select count(*) filter (where present) from a),
    'absent', (select count(*) filter (where not present) from a),
    'days', (select count(distinct work_date) from a),
    'top_absent', (select coalesce(jsonb_agg(jsonb_build_object('worker_id', x.worker_id, 'name', w.name, 'days', x.n)
                                             order by x.n desc, w.name), '[]')
                     from (select worker_id, count(*) as n from a where not present
                            group by 1 order by 2 desc, 1 limit 5) x
                     join public.workers w on w.id = x.worker_id),
    'deductions', (select coalesce(sum(amount), 0) from j where kind = 'deduction'),
    'deduction_count', (select count(*) from j where kind = 'deduction'),
    'overtime_count', (select count(*) from j where kind = 'overtime'),
    'leaves', (select count(*) from public.leaves l
                where l.status = 'approved' and l.from_date <= r.d1 and l.to_date >= r.d0),
    'complaints', (select count(*) from public.complaints c
                    where (c.created_at at time zone 'Asia/Baghdad')::date between r.d0 and r.d1))
  from r;
$$;

create or replace function public.monthly_report_data(p_month date default null)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with r as (
    select d0, (d0 + interval '1 month - 1 day')::date as d1
      from (select date_trunc('month', coalesce(p_month,
                     (public.iraq_now()::date - interval '1 month')::date))::date as d0) z
  ),
  a as (select x.* from r, lateral public.attendance_counted(r.d0, r.d1) x where not x.nodata and not x.excused),
  j as (select x.* from public.adjustments x, r where x.status = 'approved' and x.work_date between r.d0 and r.d1),
  rep as (select x.* from public.vehicle_repairs x, r where x.status = 'done' and x.work_date between r.d0 and r.d1),
  fu as (select coalesce(sum(f.liters), 0) liters, coalesce(sum(f.cost), 0) cost
           from public.vehicles v, r, lateral public.vehicle_fuel(v.id, r.d0, r.d1) f)
  select jsonb_build_object(
    'from', r.d0,
    'to', r.d1,
    'present', (select count(*) filter (where present) from a),
    'absent', (select count(*) filter (where not present) from a),
    'top_absent', (select coalesce(jsonb_agg(jsonb_build_object('name', w.name, 'days', x.n)
                                             order by x.n desc, w.name), '[]')
                     from (select worker_id, count(*) as n from a where not present
                            group by 1 order by 2 desc, 1 limit 5) x
                     join public.workers w on w.id = x.worker_id),
    'deductions', (select coalesce(sum(amount), 0) from j where kind = 'deduction'),
    'deduction_count', (select count(*) from j where kind = 'deduction'),
    'overtime_count', (select count(*) from j where kind = 'overtime'),
    'leaves', (select count(*) from public.leaves l
                where l.status = 'approved' and l.from_date <= r.d1 and l.to_date >= r.d0),
    'complaints', (select count(*) from public.complaints c
                    where (c.created_at at time zone 'Asia/Baghdad')::date between r.d0 and r.d1),
    'repairs', (select count(*) from rep),
    'repair_cost', (select coalesce(sum(cost), 0) from rep),
    'fuel_liters', (select round(liters) from fu),
    'fuel_cost', (select round(cost) from fu),
    'store_out', (select count(*) from public.store_moves m
                   where m.kind = 'out' and m.work_date between r.d0 and r.d1),
    'store_in_cost', (select coalesce(sum(m.cost), 0) from public.store_moves m
                       where m.kind = 'in' and m.work_date between r.d0 and r.d1))
  from r;
$$;

-- ✅ ئامادەبوون
create or replace function public.attendance_report(p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := least(p_from, p_to);
  t date := greatest(p_from, p_to);
  pf date; pt date;
  res jsonb;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if t - f > 366 then return jsonb_build_object('status', 'range'); end if;
  select r.pf, r.pt into pf, pt from report_prev(f, t) r;

  with al as materialized (select * from attendance_counted(pf, t)),
  cur as materialized (select * from al where work_date >= f and not nodata and not excused),
  pre as (select * from al where work_date <= pt and not nodata and not excused),
  nd as (select distinct team, shift, work_date from al where work_date >= f and nodata and not excused),
  lv as (
    select l.worker_id, l.kind, least(l.to_date, t) - greatest(l.from_date, f) + 1 as days
      from leaves l where l.status = 'approved' and l.from_date <= t and l.to_date >= f
  ),
  w as (
    select c.worker_id id, count(*) filter (where c.present) p, count(*) filter (where not c.present) a,
           count(*) filter (where c.auto) auto, max(c.work_date) filter (where not c.present) last
      from cur c group by 1
  ),
  wl as (select worker_id, sum(days) days from lv group by 1),
  ses as (
    select d.*, (d.started_at at time zone 'Asia/Baghdad') loc, h.start_time
      from duty_sessions d
      join workers x on x.id = d.worker_id
      left join worker_shifts ws on ws.worker_id = d.worker_id and ws.shift = d.shift
      left join team_shift_hours h on h.team = coalesce(ws.team, x.team) and h.shift = d.shift
     where d.work_date between f and t
  ),
  chk as (
    select c.*, c.answered_at is null or c.answered_at > c.requested_at + make_interval(mins => c.window_minutes) as missed
      from presence_checks c
     where (c.requested_at at time zone 'Asia/Baghdad')::date between f and t
       and now() > c.requested_at + make_interval(mins => c.window_minutes)
  )
  select jsonb_build_object(
    'status', 'ok', 'from', f, 'to', t, 'prev_from', pf, 'prev_to', pt,
    'totals', (select jsonb_build_object('present', count(*) filter (where present), 'absent', count(*) filter (where not present),
                 'auto', count(*) filter (where auto), 'people', count(distinct worker_id),
                 'days', count(distinct work_date)) from cur),
    'prev', (select jsonb_build_object('present', count(*) filter (where present),
                                       'absent', count(*) filter (where not present)) from pre),
    'leave_days', (select coalesce(sum(days), 0) from lv),
    'nodata', (select count(*) from nd),
    'nodata_days', coalesce((select jsonb_agg(jsonb_build_object('d', n.work_date, 'team', tm.name, 'shift', s.name)
                                              order by n.work_date desc, tm.sort, s.sort)
                               from (select * from nd order by work_date desc limit 60) n
                               join teams tm on tm.key = n.team join shifts s on s.key = n.shift), '[]'::jsonb),
    'series', coalesce((select jsonb_agg(jsonb_build_object('d', d, 'p', p, 'a', a) order by d)
                          from (select case when t - f > 62 then date_trunc('month', work_date)::date else work_date end d,
                                       count(*) filter (where present) p, count(*) filter (where not present) a
                                  from cur group by 1) x), '[]'::jsonb),
    'weekdays', coalesce((select jsonb_agg(jsonb_build_object('dow', dow, 'p', p, 'a', a) order by dow)
                            from (select extract(isodow from work_date)::int dow, count(*) filter (where present) p,
                                         count(*) filter (where not present) a from cur group by 1) x), '[]'::jsonb),
    'teams', coalesce((select jsonb_agg(jsonb_build_object('team', x.team, 'name', tm.name, 'shift', x.shift, 'shift_name', s.name,
                                 'people', x.n, 'p', x.p, 'a', x.a, 'pp', coalesce(y.p, 0), 'pa', coalesce(y.a, 0),
                                 'nodata', coalesce(z.n, 0)) order by tm.sort, s.sort)
                         from (select k.team, k.shift, count(distinct c.worker_id) n, count(c.*) filter (where c.present) p,
                                      count(c.*) filter (where not c.present) a
                                 from (select team, shift from cur union select team, shift from nd) k
                                 left join cur c on c.team = k.team and c.shift = k.shift group by 1, 2) x
                         join teams tm on tm.key = x.team join shifts s on s.key = x.shift
                         left join (select team, shift, count(*) filter (where present) p, count(*) filter (where not present) a
                                      from pre group by 1, 2) y on y.team = x.team and y.shift = x.shift
                         left join (select team, shift, count(*) n from nd group by 1, 2) z
                           on z.team = x.team and z.shift = x.shift), '[]'::jsonb),
    'jobs', coalesce((select jsonb_object_agg(job, jsonb_build_object('p', p, 'a', a))
                        from (select x.job, sum(w.p) p, sum(w.a) a from w join workers x on x.id = w.id group by 1) j), '{}'::jsonb),
    'workers', coalesce((select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'team', tm.name, 'job', x.job,
                                   'p', coalesce(w.p, 0), 'a', coalesce(w.a, 0), 'auto', coalesce(w.auto, 0),
                                   'leave', coalesce(wl.days, 0), 'last', w.last) order by coalesce(w.a, 0) desc, x.name)
                           from workers x left join w on w.id = x.id left join wl on wl.worker_id = x.id
                           left join teams tm on tm.key = x.team
                          where w.id is not null or wl.worker_id is not null), '[]'::jsonb),
    'leaves', coalesce((select jsonb_agg(jsonb_build_object('kind', kind, 'n', n, 'days', days, 'people', people) order by days desc)
                          from (select kind, count(*) n, sum(days) days, count(distinct worker_id) people from lv group by 1) x), '[]'::jsonb),
    'app', jsonb_build_object(
      'accounts', (select count(*) from workers x where x.active and exists (select 1 from profiles p where p.worker_id = x.id)),
      'staff', (select count(*) from workers x where x.active),
      'sessions', (select count(*) from ses), 'people', (select count(distinct worker_id) from ses),
      -- درەنگ دەستپێکردن: زیاتر لە ١٥ خولەک دوای کاتی شەفت
      'late', (select count(*) from ses where loc > work_date + start_time + interval '15 minutes'),
      'early', (select count(*) from ses where ended_early),
      'mocked', (select count(*) from ses where mocked),
      'checks', (select count(*) from chk), 'missed', (select count(*) from chk where missed))
  ) into res;
  return res;
end;
$$;
revoke all on function public.attendance_report(date, date) from public, anon;
grant execute on function public.attendance_report(date, date) to authenticated;

-- 💸 لێبڕین و ئیزافی
create or replace function public.adjust_report(p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := least(p_from, p_to);
  t date := greatest(p_from, p_to);
  pf date; pt date;
  res jsonb;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  select r.pf, r.pt into pf, pt from report_prev(f, t) r;
  with al as (
    select j.*, (j.kind = 'deduction') ded, coalesce(j.amount, 0) amt, coalesce(j.days, 0) dd,
           w.name wname, tm.name tname, coalesce(r.title, nullif(btrim(j.note), ''), 'بێ هۆکار') why
      from adjustments j join workers w on w.id = j.worker_id
      left join teams tm on tm.key = coalesce(shift_team(j.worker_id, j.shift), w.team)
      left join fine_reasons r on r.id = j.reason_id
     where j.work_date between pf and t
  ), cur as (select * from al where work_date >= f and status = 'approved'),
  pre as (select * from al where work_date <= pt and status = 'approved')
  select jsonb_build_object(
    'status', 'ok',
    'ded', (select jsonb_build_object('n', count(*), 'sum', coalesce(sum(amt), 0), 'people', count(distinct worker_id)) from cur where ded),
    'ot', (select jsonb_build_object('n', count(*), 'sum', coalesce(sum(amt), 0), 'days', coalesce(sum(dd), 0),
                                     'people', count(distinct worker_id)) from cur where not ded),
    'prev', (select jsonb_build_object('ded', coalesce(sum(amt) filter (where ded), 0),
                                       'ot', coalesce(sum(amt) filter (where not ded), 0)) from pre),
    'pending', (select count(*) from al where work_date >= f and status = 'pending'),
    'rejected', (select count(*) from al where work_date >= f and status = 'rejected'),
    'series', coalesce((select jsonb_agg(jsonb_build_object('d', d, 'ded', x, 'ot', o) order by d)
                          from (select case when t - f > 62 then date_trunc('month', work_date)::date else work_date end d,
                                       coalesce(sum(amt) filter (where ded), 0) x, coalesce(sum(amt) filter (where not ded), 0) o
                                  from cur group by 1) s), '[]'::jsonb),
    'reasons', coalesce((select jsonb_agg(jsonb_build_object('ded', ded, 'why', why, 'n', n, 'sum', s) order by s desc, n desc)
                           from (select ded, why, count(*) n, sum(amt) s from cur group by 1, 2) x), '[]'::jsonb),
    'givers', coalesce((select jsonb_agg(jsonb_build_object('name', g, 'ded', d, 'ot', o, 'sum', s) order by d + o desc)
                          from (select coalesce(nullif(btrim(created_by_name), ''), 'سیستەم') g, count(*) filter (where ded) d,
                                       count(*) filter (where not ded) o, sum(amt) filter (where ded) s
                                  from cur group by 1) x), '[]'::jsonb),
    'teams', coalesce((select jsonb_agg(jsonb_build_object('name', coalesce(tname, '—'), 'ded', d, 'ot', o) order by d desc)
                         from (select tname, coalesce(sum(amt) filter (where ded), 0) d, coalesce(sum(amt) filter (where not ded), 0) o
                                 from cur group by 1) x), '[]'::jsonb),
    'people', coalesce((select jsonb_agg(jsonb_build_object('id', worker_id, 'name', wname, 'team', team, 'ded', d, 'dn', dn,
                                  'ot', o, 'on', o_n, 'od', od) order by d desc, o desc)
                          from (select worker_id, wname, max(tname) team, coalesce(sum(amt) filter (where ded), 0) d,
                                       count(*) filter (where ded) dn, coalesce(sum(amt) filter (where not ded), 0) o,
                                       count(*) filter (where not ded) o_n, coalesce(sum(dd) filter (where not ded), 0) od
                                  from cur group by 1, 2) x), '[]'::jsonb)
  ) into res;
  return res;
end;
$$;
revoke all on function public.adjust_report(date, date) from public, anon;
grant execute on function public.adjust_report(date, date) to authenticated;

-- 👥 کارمەندان: ژمارە، ئەکاونت و زانیاریی کەم (ئێستا، بێ ماوە)
create or replace function public.staff_report()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  return (
    select jsonb_build_object('status', 'ok',
      'removed', (select count(*) from workers where not active),
      'rows', coalesce(jsonb_agg(jsonb_build_object(
        'id', w.id, 'name', w.name, 'team', coalesce(tm.name, w.team), 'job', w.job, 'foreign', w.foreign_worker,
        'phone', coalesce(btrim(w.phone), '') <> '', 'has_phone', w.has_phone,
        'photo', coalesce(w.photo, '') <> '', 'face', w.face_status = 'approved',
        'hired', w.hire_date, 'docs', (select count(*) from worker_documents d where d.worker_id = w.id),
        'account', p.id is not null,
        'seen', greatest((select max(d.started_at) from duty_sessions d where d.worker_id = w.id),
                         (select max(k.updated_at) from push_tokens k where k.user_id = p.id)),
        'items', (select count(distinct m.item_id) from store_moves m
                   where m.worker_id = w.id and m.kind = 'out' and m.vehicle_id is null and m.closed_at is null))
        order by tm.sort, w.name), '[]'::jsonb))
      from workers w
      left join teams tm on tm.key = w.team
      left join lateral (select id from profiles x where x.worker_id = w.id limit 1) p on true
     where w.active);
end;
$$;
revoke all on function public.staff_report() from public, anon;
grant execute on function public.staff_report() to authenticated;

-- 🚛 ئۆتۆمبێل: کیلۆمەتر، گەشت، ڕۆژی کار، ڕۆژی وەستان و گۆڕین
create or replace function public.fleet_report(p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := least(p_from, p_to);
  t date := greatest(p_from, p_to);
  pf date; pt date;
  res jsonb;
begin
  if not (public.is_admin() or public.is_workshop()) then return jsonb_build_object('status', 'forbidden'); end if;
  select r.pf, r.pt into pf, pt from report_prev(f, t) r;
  with veh as (
    select v.id, v.name, v.plate, d.name driver,
           coalesce(k.km, 0) km, coalesce(k.days, 0) days, coalesce(l.trips, 0) trips,
           vehicle_down_days(v.id, f, t) down,
           exists (select 1 from vehicle_downtime x where x.vehicle_id = v.id and x.to_at is null) stopped,
           (select count(*) from vehicle_swaps s where s.from_vehicle = v.id and s.status = 'approved' and s.work_date between f and t) swaps
      from vehicles v
      left join workers d on d.id = v.driver_id
      left join (select vehicle_id, sum(km) km, count(*) filter (where km >= 1) days
                   from vehicle_km where day between f and t group by 1) k on k.vehicle_id = v.id
      left join (select vehicle_id, sum(trips) trips from vehicle_logs where work_date between f and t group by 1) l on l.vehicle_id = v.id
     where v.active
  )
  select jsonb_build_object('status', 'ok',
    'vehicles', coalesce((select jsonb_agg(to_jsonb(veh) order by veh.km desc,
                  case when veh.name ~ '^[0-9]+$' then lpad(veh.name, 12, '0') else veh.name end) from veh), '[]'::jsonb),
    'prev_km', (select coalesce(sum(km), 0) from vehicle_km where day between pf and pt),
    'series', coalesce((select jsonb_agg(jsonb_build_object('d', d, 'km', km) order by d)
                          from (select case when t - f > 62 then date_trunc('month', day)::date else day end d, sum(km) km
                                  from vehicle_km where day between f and t group by 1) s), '[]'::jsonb),
    'stops', coalesce((select jsonb_agg(jsonb_build_object('vehicle', name, 'from', from_at, 'to', to_at, 'note', note) order by from_at desc)
                         from (select v.name, x.from_at, x.to_at, x.note from vehicle_downtime x join vehicles v on v.id = x.vehicle_id
                                where (x.from_at at time zone 'Asia/Baghdad')::date <= t
                                  and (x.to_at is null or (x.to_at at time zone 'Asia/Baghdad')::date >= f)
                                order by x.from_at desc limit 100) q), '[]'::jsonb),
    'swaps', coalesce((select jsonb_agg(jsonb_build_object('reason', reason, 'n', n) order by n desc)
                         from (select reason, count(*) n from vehicle_swaps
                                where status = 'approved' and work_date between f and t group by 1) q), '[]'::jsonb)
  ) into res;
  return res;
end;
$$;
revoke all on function public.fleet_report(date, date) from public, anon;
grant execute on function public.fleet_report(date, date) to authenticated;
