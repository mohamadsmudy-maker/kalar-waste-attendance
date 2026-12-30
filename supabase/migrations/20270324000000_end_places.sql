-- 🏁 شوێنی کۆتایی کار بۆ هەر کەسێک.
--
--   • بۆی دانەنراوە: سیستەم خۆی لە کۆتایی شەفتدا کارەکەی دادەخات (وەک پێشوو).
--   • بۆی دانراوە: تەنها لەو شوێنەوە دەتوانێت «کۆتایی کار» دابگرێت (ئەپ دەیپشکنێت). ئەگەر لەوێ
--     کۆتایی نەهێنا، یان سیستەم دایخست و لەوێ نەبوو، لە پێداچوونەوەی هاتن «end_away» دەردەکەوێت.
-- (کۆتایی کار بێ ئینتەرنێتیش هەڵدەگیرێت، بۆیە سێرڤەر ڕەتی ناکاتەوە؛ تەنها تۆمار و نیشانی دەدات.)

create table if not exists public.end_places (
  worker_id  bigint primary key references public.workers(id) on delete cascade,
  lat        double precision not null check (abs(lat) <= 90),
  lng        double precision not null check (abs(lng) <= 180),
  radius     int not null,
  label      text not null default '' check (length(label) <= 80),
  shape      text not null default 'circle',
  path       jsonb,
  buffer     int,
  updated_at timestamptz not null default now(),
  updated_by uuid,
  constraint end_places_shape_check check (
    (shape = 'circle' and radius between 20 and 2000 and path is null)
    or (shape = 'line' and radius between 20 and 20000 and path is not null and buffer between 10 and 300))
);
comment on table public.end_places is 'شوێنی کۆتایی کاری هەر کەسێک؛ نەبوو = سیستەم خۆی دایدەخات';
alter table public.end_places enable row level security;
revoke all on public.end_places from anon, authenticated;

-- شوێنی کۆتایی کاری خۆم (null = خۆکار)
create or replace function public.my_end_place()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object('lat', e.lat, 'lng', e.lng, 'radius', e.radius,
                            'label', coalesce(nullif(e.label, ''), 'شوێنی کۆتایی کار'),
                            'shape', e.shape, 'path', e.path, 'buffer', e.buffer)
    from public.end_places e
   where e.worker_id = public.my_staff_id();
$$;
revoke all on function public.my_end_place() from public, anon;
grant execute on function public.my_end_place() to authenticated;

create or replace function public.end_places_list()
returns table (worker_id bigint, team text, name text, job text, lat double precision, lng double precision,
               radius int, label text, updated_at timestamptz, shape text, path jsonb, buffer int)
language sql stable security definer
set search_path = public
as $$
  select e.worker_id, w.team, w.name, w.job, e.lat, e.lng, e.radius, e.label, e.updated_at, e.shape, e.path, e.buffer
    from public.end_places e join public.workers w on w.id = e.worker_id
   where public.is_admin()
   order by w.name;
$$;
revoke all on function public.end_places_list() from public, anon;
grant execute on function public.end_places_list() to authenticated;

create or replace function public.save_end_place(
  p_workers bigint[], p_shape text,
  p_lat double precision default null, p_lng double precision default null, p_radius int default null,
  p_path jsonb default null, p_buffer int default null, p_label text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v     record;
  v_for text;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_workers is null or cardinality(p_workers) not between 1 and 500 then return 'invalid'; end if;
  v_for := public._send_for(null, p_workers);
  select * into v from public._place_shape(p_shape, p_lat, p_lng, p_radius, p_path, p_buffer);
  if v_for is null or not found then return 'invalid'; end if;
  insert into public.end_places (worker_id, lat, lng, radius, label, shape, path, buffer, updated_at, updated_by)
  select u.id, v.lat, v.lng, v.radius, left(coalesce(trim(p_label), ''), 80), p_shape, v.path, v.buffer, now(), auth.uid()
    from (select distinct unnest(p_workers) as id) u
  on conflict (worker_id) do update
    set lat = excluded.lat, lng = excluded.lng, radius = excluded.radius, label = excluded.label,
        shape = excluded.shape, path = excluded.path, buffer = excluded.buffer,
        updated_at = excluded.updated_at, updated_by = excluded.updated_by;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'end_places', 'update', 'شوێنی کۆتایی کار دانرا: ' || v_for);
  return 'ok';
end;
$$;
revoke all on function public.save_end_place(bigint[], text, double precision, double precision, int, jsonb, int, text) from public, anon;
grant execute on function public.save_end_place(bigint[], text, double precision, double precision, int, jsonb, int, text) to authenticated;

create or replace function public.clear_end_places(p_workers bigint[])
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_for text;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_workers is null or cardinality(p_workers) not between 1 and 500 then return 'invalid'; end if;
  v_for := public._send_for(null, p_workers);
  if v_for is null then return 'invalid'; end if;
  delete from public.end_places where worker_id = any (p_workers);
  if found then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'end_places', 'delete', 'کۆتایی کار خۆکار کرایەوە: ' || v_for);
  end if;
  return 'ok';
end;
$$;
revoke all on function public.clear_end_places(bigint[]) from public, anon;
grant execute on function public.clear_end_places(bigint[]) to authenticated;

-- ── پێداچوونەوەی هاتن: «لە شوێنی کۆتایی کار کۆتایی نەهێنا» ──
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
  -- دوایین شوێن پێش کۆتایی کار (نیو کاتژمێری کۆتایی)
  fin as (
    select distinct on (s.worker_id, s.shift, s.work_date) s.worker_id, s.shift, s.work_date, l.lat, l.lng, l.accuracy
      from s join public.locations l on l.session_id = s.id
             and l.recorded_at between s.ended_at - interval '30 minutes' and s.ended_at + interval '2 minutes'
     where s.ended_at is not null
     order by s.worker_id, s.shift, s.work_date, s.ended_at desc, l.recorded_at desc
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
    left join fin e on (e.worker_id, e.shift, e.work_date) = (h.worker_id, h.shift, h.work_date)
    left join public.end_places ep on ep.worker_id = h.worker_id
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
                      then jsonb_build_object('k', 'other_phone', 'by', g.other_name) end end),
       -- 🏁 شوێنی کۆتایی کاری بۆ دیاری کراوە، بەڵام لەوێ کۆتایی نەهێنا (یان سیستەم دایخست و لەوێ نەبوو)
       (16, case when ep.worker_id is not null and g.ended_at is not null and e.lat is not null
                      and public.place_off_m(ep.shape, ep.lat, ep.lng, ep.radius, ep.path, ep.buffer, e.lat, e.lng)
                          > 100 + least(coalesce(e.accuracy, 0), 200)
                 then jsonb_build_object('k', 'end_away', 'auto', g.real_end is null,
                        'n', round(public.place_off_m(ep.shape, ep.lat, ep.lng, ep.radius, ep.path, ep.buffer, e.lat, e.lng)::numeric)) end)
     ) x(o, j) where x.j is not null
   ) i;
$$;
revoke all on function public._duty_issues(date, date) from public, anon, authenticated;
