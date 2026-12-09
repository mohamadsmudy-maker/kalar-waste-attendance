-- 🧰 تایبەتمەندییەکان:
--   ١. جل و ئامێری دراو بە کرێکار (worker_equipment)
--   ٢. بەسەرچوونی بەڵگەنامە (worker_documents.expires_on) + ئاگاداری «expiring»
--   ٣. ڕاپۆرتی چاودێران (supervisor_report)
--   (باجی کرێکار تەنها لە ئەپەکەدایە: PDF)

-- ── ١. جل و ئامێر ───────────────────────────────────────────────────
create table if not exists public.worker_equipment (
  id          bigserial primary key,
  worker_id   bigint not null references public.workers(id) on delete cascade,
  item        text not null check (length(btrim(item)) between 1 and 80),
  qty         int not null default 1 check (qty between 1 and 100),
  given_on    date not null default (now() at time zone 'Asia/Baghdad')::date,
  returned_on date,
  note        text not null default '' check (length(note) <= 200),
  created_by  text,
  created_at  timestamptz not null default now(),
  check (returned_on is null or returned_on >= given_on)
);
create index if not exists worker_equipment_worker_idx on public.worker_equipment (worker_id, given_on desc);
alter table public.worker_equipment enable row level security;
drop policy if exists admin_all on public.worker_equipment;
create policy admin_all on public.worker_equipment for all using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.worker_equipment to authenticated;
grant usage, select on sequence public.worker_equipment_id_seq to authenticated;

-- ── ٢. بەسەرچوونی بەڵگەنامە ─────────────────────────────────────────
alter table public.worker_documents add column if not exists expires_on date;

-- بەڵگەنامەی بەسەرچوو یان نزیک لە بەسەرچوون (ئەدمین)
create or replace function public.expiring_documents(p_days int default 30)
returns table (id uuid, worker_id bigint, name text, team text, title text, relation text, person text,
               expires_on date, days_left int)
language sql stable security definer
set search_path = public
as $$
  select wd.id, w.id, w.name, w.team, wd.title, wd.relation, wd.person, wd.expires_on,
         (wd.expires_on - public.iraq_now()::date)::int
    from public.worker_documents wd join public.workers w on w.id = wd.worker_id
   where public.is_admin() and w.active and wd.expires_on is not null
     and wd.expires_on <= public.iraq_now()::date + least(greatest(coalesce(p_days, 30), 0), 365)
   order by wd.expires_on, w.name;
$$;
revoke all on function public.expiring_documents(int) from public, anon;
grant execute on function public.expiring_documents(int) to authenticated;

-- ── ٣. ڕاپۆرتی چاودێران ─────────────────────────────────────────────
-- بۆ هەر تیم/شەفتێک لە مانگێکدا: چەند ڕۆژ دەبوو لیست بنێردرێت، لە کاتی خۆی، درەنگ، نەنێردراو؛
-- ئامادەنەبوون و لێبڕینەکان. ڕۆژی هەینی/پشوو و ئەمڕۆ (پێش کۆتا کات) ناژمێردرێن.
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
  ts as (
    select h.team, h.shift, h.deadline from public.team_shift_hours h
     where exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                    where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
  ),
  due as (
    select ts.team, ts.shift, ts.deadline, days.d from ts cross join days
     where days.d < public.iraq_now()::date
        or (ts.deadline is not null and public.iraq_now()::time > ts.deadline)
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
revoke all on function public.supervisor_report(date) from public, anon;
grant execute on function public.supervisor_report(date) to authenticated;

-- ── ئاگادارییەکان: «expiring» زیاد کرا ────────────────────────────────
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
    'expiring', (select count(*) from public.worker_documents wd join public.workers w on w.id = wd.worker_id
                  where w.active and wd.expires_on is not null and wd.expires_on <= d + 30),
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
