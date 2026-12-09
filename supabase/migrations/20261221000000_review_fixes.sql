-- 🔧 چاککردنەوەکانی پشکنینی گشتی
--   ١. «کارتی نوێ» بۆ یەک کەس: هەر ئەکاونتێکی پەیوەست (ئەدمین/ناچالاکیش) پاسۆردی نوێ وەردەگرێت؛ QR تەنها بۆ کرێکاری چالاک
--   ٢. ئاگاداریی «لە دەرەوەی ناوچە»: تەنها کۆتا ٣ خاڵی کرێکارانی سەر کار دەپشکنرێت (خێراتر)،
--      و دەبێت هەر ٣ کە لە دەرەوە بن (بۆ ئەوەی لەرزینی GPS لە سەر سنوور ئاگاداری دووبارە نەنێرێت)
--   ٣. ژمارەی «بەسەرچوونی بەڵگەنامە»: هەردوو ڕووی کارت یەک دەژمێردرێن
--   ٤. ڕاپۆرتی چاودێران: ڕۆژەکانی پێش یەکەم ناردن بە «نەنێردراو» ناژمێردرێن

create or replace function public.admin_new_cards(p_worker bigint default null, p_team text default null)
returns jsonb
language plpgsql security definer
set search_path = public, extensions, auth
as $$
declare r record; v_pass text; v_out jsonb := '[]'; v_n int := 0;
begin
  if not public.is_admin() then return null; end if;
  if p_worker is null and p_team is null then return '[]'; end if;
  for r in select p.id, p.role, w.active, w.id as wid, w.name, w.team, split_part(u.email, '@', 1) as login
             from public.profiles p
             join public.workers w on w.id = p.worker_id
             join auth.users u on u.id = p.id
            where (p_worker is not null and w.id = p_worker)
               or (p_worker is null and w.active and w.team = p_team and p.role = 'worker')
            order by w.name loop
    v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
    update auth.users set encrypted_password = extensions.crypt(v_pass, extensions.gen_salt('bf')), updated_at = now()
     where id = r.id;
    v_out := v_out || jsonb_build_object('worker_id', r.wid, 'name', r.name, 'phone', r.login, 'team', r.team,
                                         'password', v_pass,
                                         'qr', case when r.role = 'worker' and r.active then public._new_login_qr(r.id) end);
    v_n := v_n + 1;
  end loop;
  if v_n > 0 then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'update',
            case when p_worker is not null then 'کارتی نوێ (پاسۆرد و QR) بۆ ' || (select name from public.workers where id = p_worker)
                 else 'کارتی نوێ (پاسۆرد و QR) بۆ ' || v_n || ' کرێکاری تیمی ' || (select name from public.teams where key = p_team) end);
  end if;
  return v_out;
end;
$$;

create or replace function public.outside_now_count()
returns int
language sql stable security definer
set search_path = public
as $$
  select count(distinct x.worker_id)::int from (
    select s.worker_id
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
  ) x;
$$;
revoke all on function public.outside_now_count() from public, anon, authenticated;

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
    -- 🪪 بەڵگەنامەی بەسەرچوو یان لە ماوەی ٣٠ ڕۆژدا بەسەردەچێت (کرێکاری چالاک)
    -- هەردوو ڕووی یەک کارت یەک دەژمێردرێن (وەک لیستەکەی ئەپ)
    'expiring', (select count(distinct (wd.worker_id, wd.relation, wd.person,
                                        replace(replace(wd.title, ' - پێشەوە', ''), ' - پشتەوە', ''), wd.expires_on))
                   from public.worker_documents wd join public.workers w on w.id = wd.worker_id
                  where w.active and wd.expires_on is not null and wd.expires_on <= d + 30),
    -- 🗺️ کرێکاری سەر کار کە ئێستا لە دەرەوەی ناوچەی تیمەکەیەتی
    'outside', public.outside_now_count(),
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

create or replace function public.supervisor_report(p_month date default null)
returns table (team text, team_name text, shift text, shift_name text, supervisors text,
               expected int, on_time int, late int, missing int, avg_late_minutes int,
               absences int, deductions int, deduction_amount numeric)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', coalesce(p_month, public.iraq_now()::date))::date as a
  ),
  days as (
    select g::date as d from m, generate_series(m.a, (m.a + interval '1 month - 1 day')::date, interval '1 day') g
     where g::date <= public.iraq_now()::date and public.rest_day(g::date) is null
  ),
  -- ڕۆژەکان لە یەکەم ناردنی ئەو تیم/شەفتە دەژمێردرێن (شەفتی نوێ یان پێش دەستپێکردنی ئەپ «نەنێردراو» نییە)؛
  -- ئەگەر هەرگیز نەینێردبێت، لە یەکەم ناردنی هەر تیمێکەوە
  ts as (
    select h.team, h.shift, h.deadline,
           coalesce((select min(sb.work_date) from public.submissions sb where sb.team = h.team and sb.shift = h.shift),
                    (select min(sb.work_date) from public.submissions sb),
                    public.iraq_now()::date) as since
      from public.team_shift_hours h
     where exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                    where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
  ),
  due as (
    select ts.team, ts.shift, ts.deadline, days.d from ts cross join days
     where days.d >= ts.since
       and (days.d < public.iraq_now()::date
        or (ts.deadline is not null and public.iraq_now()::time > ts.deadline))
  ),
  j as (
    select due.*, sb.submitted_at, sb.submitted_by_name,
           (sb.submitted_at at time zone 'Asia/Baghdad') as local_at
      from due left join public.submissions sb
        on sb.team = due.team and sb.shift = due.shift and sb.work_date = due.d
  ),
  agg as (
    select j.team, j.shift, count(*)::int as expected,
           count(*) filter (where j.submitted_at is not null and j.local_at::date = j.d
                              and (j.deadline is null or j.local_at::time <= j.deadline))::int as on_time,
           count(*) filter (where j.submitted_at is not null and not (j.local_at::date = j.d
                              and (j.deadline is null or j.local_at::time <= j.deadline)))::int as late,
           count(*) filter (where j.submitted_at is null)::int as missing,
           round(avg(extract(epoch from (j.local_at - (j.d + coalesce(j.deadline, time '23:59')))) / 60)
                 filter (where j.submitted_at is not null and j.local_at > j.d + coalesce(j.deadline, time '23:59')))::int
             as avg_late,
           string_agg(distinct j.submitted_by_name, '، ') as sups
      from j group by j.team, j.shift
  )
  select agg.team, tm.name, agg.shift, s.name, coalesce(agg.sups, ''),
         agg.expected, agg.on_time, agg.late, agg.missing, agg.avg_late,
         (select count(*)::int from public.attendance at, m
           where at.team = agg.team and at.shift = agg.shift and not at.present
             and at.work_date >= m.a and at.work_date < m.a + interval '1 month'),
         (select count(*)::int from public.adjustments ad, m
           where ad.kind = 'deduction' and ad.status = 'approved' and ad.shift = agg.shift and public.shift_team(ad.worker_id, ad.shift) = agg.team
             and ad.work_date >= m.a and ad.work_date < m.a + interval '1 month'),
         (select coalesce(sum(ad.amount), 0) from public.adjustments ad, m
           where ad.kind = 'deduction' and ad.status = 'approved' and ad.shift = agg.shift and public.shift_team(ad.worker_id, ad.shift) = agg.team
             and ad.work_date >= m.a and ad.work_date < m.a + interval '1 month')
    from agg join public.teams tm on tm.key = agg.team join public.shifts s on s.key = agg.shift
   where public.is_admin()
   order by agg.missing + agg.late desc, tm.name, s.name;
$$;
