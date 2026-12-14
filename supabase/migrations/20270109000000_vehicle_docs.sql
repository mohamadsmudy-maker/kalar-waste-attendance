-- supabase/migrations/20270109000000_vehicle_docs.sql
--
-- 🚛 سەیارەکان بە تەواوی:
--   ١. زانیاریی زیاتر: مۆدێل، ساڵ، ڕەنگ، ژمارەی شاسی، تێبینی
--   ٢. بەڵگەنامەی سەیارە (ساڵانە، بیمە، سەنەد، پشکنین…) بە کاتی بەسەرچوون
--   ٣. vehicle_overview(): هەموو شتێک بۆ لیستی سەیارەکان بە یەک داواکاری،
--      لەگەڵ مۆڵەتی شۆفێری شۆفێرەکە (لە بەڵگەنامەکانی کرێکار)
--   ٤. ئاگاداریی «expiring» بەڵگەنامەی سەیارەش دەژمێرێت

alter table public.vehicles add column if not exists model   text check (model is null or length(model) <= 60);
alter table public.vehicles add column if not exists year    int  check (year is null or year between 1950 and 2100);
alter table public.vehicles add column if not exists color   text check (color is null or length(color) <= 30);
alter table public.vehicles add column if not exists chassis text check (chassis is null or length(chassis) <= 40);
alter table public.vehicles add column if not exists note    text check (note is null or length(note) <= 300);

create table if not exists public.vehicle_documents (
  id         uuid primary key default gen_random_uuid(),
  vehicle_id bigint not null references public.vehicles(id) on delete cascade,
  kind       text not null default 'other'
             check (kind in ('annual', 'insurance', 'ownership', 'inspection', 'permit', 'other')),
  title      text not null check (length(btrim(title)) between 1 and 120),
  -- وێنە لە bucket ـی worker_docs لە ژێر vehicles/<id>/ (ئارەزوومەندانە: دەکرێت تەنها کاتی بەسەرچوون تۆمار بکرێت)
  path       text check (path is null or length(path) <= 300),
  expires_on date,
  created_at timestamptz not null default now()
);
create index if not exists vehicle_documents_idx on public.vehicle_documents (vehicle_id, created_at);
alter table public.vehicle_documents enable row level security;
drop policy if exists vd_read on public.vehicle_documents;
drop policy if exists vd_admin on public.vehicle_documents;
create policy vd_read on public.vehicle_documents for select to authenticated using (public.can_vehicle(vehicle_id));
create policy vd_admin on public.vehicle_documents for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.vehicle_documents to authenticated;

-- 🚛 لیستی سەیارەکان بە هەموو زانیارییەکانەوە (تەنها ئەدمین)
create or replace function public.vehicle_overview()
returns table (id bigint, name text, plate text, kind text, active boolean, model text, year int, color text,
               chassis text, note text, driver_id bigint, driver_name text, driver_phone text,
               docs int, annual_until date, next_title text, next_until date,
               license_until date, license_docs int, stopped boolean)
language sql stable security definer
set search_path = public
as $$
  select v.id, v.name, v.plate, v.kind, v.active, v.model, v.year, v.color, v.chassis, v.note,
         v.driver_id, w.name, w.phone,
         (select count(*)::int from public.vehicle_documents vd where vd.vehicle_id = v.id),
         (select max(vd.expires_on) from public.vehicle_documents vd where vd.vehicle_id = v.id and vd.kind = 'annual'),
         nx.title, nx.expires_on,
         lic.until, coalesce(lic.n, 0),
         exists (select 1 from public.vehicle_downtime dt where dt.vehicle_id = v.id and dt.to_at is null)
    from public.vehicles v
    left join public.workers w on w.id = v.driver_id
    left join lateral (
      -- نزیکترین بەسەرچوون (بۆ هەر جۆرێک تەنها نوێترینەکەی)
      select x.title, x.expires_on from (
        select distinct on (vd.kind, case when vd.kind = 'other' then vd.title end) vd.title, vd.expires_on
          from public.vehicle_documents vd
         where vd.vehicle_id = v.id and vd.expires_on is not null
         order by vd.kind, case when vd.kind = 'other' then vd.title end, vd.expires_on desc) x
       order by x.expires_on limit 1) nx on true
    left join lateral (
      -- 🪪 مۆڵەتی شۆفێری شۆفێرەکە (بەڵگەنامەی خۆی، نەک خێزان)
      select max(wd.expires_on) until, count(*)::int n
        from public.worker_documents wd
       where wd.worker_id = v.driver_id and wd.relation = ''
         and wd.title like 'مۆڵەتی شۆفێری%') lic on true
   where public.is_admin()
   order by v.active desc, v.name;
$$;
revoke all on function public.vehicle_overview() from public, anon;
grant execute on function public.vehicle_overview() to authenticated;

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
