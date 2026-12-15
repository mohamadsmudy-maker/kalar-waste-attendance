-- 🛰️ داپۆشینی کۆڵانەکان لەسەر سێرڤەر (PostGIS)
-- • city_hoods: سنووری گەڕەکەکان (هەمان فایلی ئەپ)
-- • city_streets: کۆڵانەکانی OpenStreetMap — ئەپی ئەدمین یەکجار بەرزی دەکاتەوە
-- • street_pieces: پارچەی ≤ ٤٠ مەتری ناو گەڕەکەکان (UTM 38N، بە مەتر)
-- • coverage_compute(): هەمان ژماردنی ئەپ ← coverage_daily
-- • coverage_alerts(): بیرخستنەوەی شۆفێر + کورتەی ئێوارەی ئەدمین ← push_outbox
create extension if not exists postgis with schema extensions;

create table if not exists public.city_hoods (
  name text primary key,
  geom extensions.geometry(Polygon, 32638) not null
);

create table if not exists public.city_streets (
  way_id     bigint primary key,
  name       text,
  geom       extensions.geometry(LineString, 4326) not null,
  updated_at timestamptz not null default now()
);

create table if not exists public.street_pieces (
  id     bigserial primary key,
  way_id bigint not null,
  hood   text   not null,
  len    real   not null,
  mid    extensions.geometry(Point, 32638) not null
);
create index if not exists street_pieces_hood on public.street_pieces (hood);

-- ئاگادارکردنەوە بۆ کەسێکی دیاریکراو (push-alerts دەینێرێت)
create table if not exists public.push_outbox (
  id         bigserial primary key,
  user_id    uuid not null,
  key        text not null,
  title      text not null,
  body       text not null,
  created_at timestamptz not null default now(),
  sent_at    timestamptz,
  unique (user_id, key)
);

alter table public.city_hoods    enable row level security;
alter table public.city_streets  enable row level security;
alter table public.street_pieces enable row level security;
alter table public.push_outbox   enable row level security;
drop policy if exists city_hoods_read on public.city_hoods;
create policy city_hoods_read on public.city_hoods for select to authenticated using (true);
drop policy if exists city_streets_read on public.city_streets;
create policy city_streets_read on public.city_streets for select to authenticated using (true);
drop policy if exists street_pieces_read on public.street_pieces;
create policy street_pieces_read on public.street_pieces for select to authenticated using (public.is_admin());
drop policy if exists push_outbox_admin on public.push_outbox;
create policy push_outbox_admin on public.push_outbox for select to authenticated using (public.is_admin());
revoke all on public.city_hoods, public.city_streets, public.street_pieces, public.push_outbox from anon;
grant select on public.city_hoods, public.city_streets, public.street_pieces, public.push_outbox to authenticated;

-- ── پارچەکان (دوای هەر بەرزکردنەوەیەک) ──
create or replace function public.streets_rebuild_pieces()
returns integer
language plpgsql security definer
set search_path = public, extensions
as $$
declare n integer;
begin
  if auth.uid() is not null and not public.is_admin() then
    raise exception 'admin only';
  end if;
  truncate public.street_pieces;
  insert into public.street_pieces (way_id, hood, len, mid)
  with g as (
    select s.way_id, st_segmentize(st_transform(s.geom, 32638), 40) g from public.city_streets s
  ), seg as (
    select g.way_id, st_makeline(st_pointn(g.g, i), st_pointn(g.g, i + 1)) seg
      from g, generate_series(1, st_npoints(g.g) - 1) i
  )
  select seg.way_id, h.name, st_length(seg.seg), st_lineinterpolatepoint(seg.seg, 0.5)
    from seg
    join public.city_hoods h on st_contains(h.geom, st_lineinterpolatepoint(seg.seg, 0.5))
   where st_length(seg.seg) > 0;
  get diagnostics n = row_count;
  return n;
end $$;

-- ── بەرزکردنەوەی کۆڵانەکان لە ئەپی ئەدمینەوە: [[id, ناو, [lat,lng,lat,lng…]], …] ──
create or replace function public.streets_upload(p_rows jsonb, p_reset boolean default false)
returns integer
language plpgsql security definer
set search_path = public, extensions
as $$
declare n integer;
begin
  if not public.is_admin() then raise exception 'admin only'; end if;
  if p_reset then delete from public.city_streets; end if;
  insert into public.city_streets (way_id, name, geom)
  select (r->>0)::bigint,
         nullif(r->>1, ''),
         st_setsrid(st_makeline(array(
           select st_makepoint((r->2->>(2 * k + 1))::float8, (r->2->>(2 * k))::float8)
             from generate_series(0, jsonb_array_length(r->2) / 2 - 1) k order by k)), 4326)
    from jsonb_array_elements(p_rows) r
   where jsonb_typeof(r->2) = 'array' and jsonb_array_length(r->2) >= 4 and coalesce((r->>0)::bigint, 0) <> 0
  on conflict (way_id) do update set name = excluded.name, geom = excluded.geom, updated_at = now();
  get diagnostics n = row_count;
  return n;
end $$;

create or replace function public.streets_server_info()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
    'streets', (select count(*) from public.city_streets),
    'pieces',  (select count(*) from public.street_pieces),
    'updated', (select max(updated_at) from public.city_streets));
$$;

-- ── ڕێڕەوی شۆفێری هەر سەیارەیەک بۆ ڕۆژێک (هێڵەکانی ≤ ٣٥٠ م) ──
create or replace function public.coverage_tracks(p_date date)
returns table (vehicle_id bigint, geom extensions.geometry)
language sql stable security definer
set search_path = public, extensions
as $$
  with pts as (
    select v.id vid, x.at, st_transform(st_setsrid(st_makepoint(x.lng, x.lat), 4326), 32638) g
      from public.vehicles v
      join lateral (
        select l.recorded_at at, l.lat, l.lng, l.accuracy::float8 acc
          from public.locations l join public.duty_sessions s on s.id = l.session_id
         where l.worker_id = v.driver_id and s.work_date = p_date
        union all
        select tp.at, tp.lat, tp.lng, tp.acc::float8
          from public.track_points tp join public.duty_sessions s on s.id = tp.session_id
         where tp.worker_id = v.driver_id and s.work_date = p_date
      ) x on true
     where v.driver_id is not null and v.active and coalesce(x.acc, 0) <= 60
  ), seg as (
    select vid, g, lag(g) over (partition by vid order by at) pg from pts
  )
  select vid, st_collect(st_makeline(pg, g))
    from seg
   where pg is not null and st_distance(pg, g) <= 350
   group by vid;
$$;

-- ── ژماردن: هەمان ڕێسای ئەپ (٢٥ م، کۆڵانی «تەسکە…» ناژمێردرێت، «ڕۆیشتووە»ی دەستی دەژمێردرێت،
--    کۆڵانی < ١٥ م بە هەڵگیراو دادەنرێت، گەڕەکی هاوبەش: هەر سەیارەیەک بەسە) ──
create or replace function public.coverage_compute(p_date date default null, p_shift text default null)
returns integer
language plpgsql security definer
set search_path = public, extensions
as $$
declare
  d date := coalesce(p_date, public.iraq_now()::date);
  n integer := 0;
  k integer;
  s text;
begin
  if auth.uid() is not null and not public.is_admin() then raise exception 'admin only'; end if;
  if not exists (select 1 from public.street_pieces) then return 0; end if;
  create temp table if not exists _cov_trk (vehicle_id bigint, geom extensions.geometry) on commit drop;
  truncate _cov_trk;
  insert into _cov_trk select * from public.coverage_tracks(d);

  for s in select distinct z.shift from public.vehicle_zones z where p_shift is null or z.shift = p_shift loop
    with zh as (
      select z.hood, array_agg(distinct z.vehicle_id order by z.vehicle_id) vids
        from public.vehicle_zones z join public.vehicles v on v.id = z.vehicle_id and v.active
       where z.shift = s group by z.hood
    ), pc as (
      select p.way_id, p.hood, p.len, zh.vids, (r.way_id is not null) skip,
             (exists (select 1 from _cov_trk t where t.vehicle_id = any (zh.vids) and st_dwithin(t.geom, p.mid, 25))
              or exists (select 1 from public.street_marks m
                          where m.work_date = d and m.way_id = p.way_id and m.vehicle_id = any (zh.vids))) cov
        from public.street_pieces p
        join zh on zh.hood = p.hood
        left join public.street_rules r on r.way_id = p.way_id
    ), miss as (
      select hood, way_id, sum(len) m from pc where not skip and not cov group by hood, way_id
    ), agg as (
      select hood, vids,
             coalesce(sum(len) filter (where not skip), 0) tot,
             coalesce(sum(len) filter (where not skip and cov), 0) cv
        from pc group by hood, vids
    )
    insert into public.coverage_daily (work_date, shift, hood, vehicle_ids, total_m, covered_m, missing, updated_at)
    select d, s, a.hood, a.vids, a.tot,
           a.cv + coalesce((select sum(m) from miss where miss.hood = a.hood and m < 15), 0),
           coalesce((select array_agg(way_id order by m desc) from miss where miss.hood = a.hood and m >= 15), '{}'),
           now()
      from agg a where a.tot > 0
    on conflict (work_date, shift, hood) do update
       set vehicle_ids = excluded.vehicle_ids, total_m = excluded.total_m, covered_m = excluded.covered_m,
           missing = excluded.missing, updated_at = now();
    get diagnostics k = row_count;
    n := n + k;
  end loop;
  return n;
end $$;

-- ── ئاگادارکردنەوەکان ──
-- • شۆفێر: یەکجار لە ڕۆژێکدا، دوای ٣ کاتژمێر لە دەستپێکردنی کار، ئەگەر < ٩٠٪
-- • ئەدمین: کورتەی ڕۆژ، دوای کاتژمێر ٢٠:٠٠ ی عێراق
create or replace function public.coverage_alerts()
returns integer
language plpgsql security definer
set search_path = public, extensions
as $$
declare
  now_iq timestamp := public.iraq_now();
  d date := now_iq::date;
  n integer := 0;
  k integer;
begin
  perform public.coverage_compute(d);

  insert into public.push_outbox (user_id, key, title, body)
  select pr.id, 'cov-driver-' || d,
         '🧹 کۆڵانە ماوەکانی ئەمڕۆ',
         format('هێشتا %s کۆڵان ماوە (%s٪ هەڵگیراوە) — لە «سەیارەکەم» ببینە', x.cnt, round(x.pct))
    from (
      select v.driver_id, sum(cardinality(c.missing)) cnt,
             case when sum(c.total_m) = 0 then 100 else sum(c.covered_m) / sum(c.total_m) * 100 end pct
        from public.vehicles v
        join public.coverage_daily c on c.work_date = d and v.id = any (c.vehicle_ids)
       where v.driver_id is not null and v.active
       group by v.driver_id
    ) x
    join public.profiles pr on pr.worker_id = x.driver_id
   where x.pct < 90 and x.cnt > 0
     and exists (select 1 from public.duty_sessions s
                  where s.worker_id = x.driver_id and s.work_date = d and s.ended_at is null
                    and s.started_at <= now() - interval '3 hours')
  on conflict (user_id, key) do nothing;
  get diagnostics k = row_count;
  n := n + k;

  if extract(hour from now_iq) >= 20 then
    insert into public.push_outbox (user_id, key, title, body)
    select pr.id, 'cov-admin-' || d, '🛣️ داپۆشینی کۆڵانەکانی ئەمڕۆ',
           format('%s٪ هەڵگیراوە • %s کۆڵان ماوە • لاوازترین: %s (%s٪)',
                  round(t.pct), t.cnt, w.hood, round(w.pct))
      from (select case when sum(total_m) = 0 then 100 else sum(covered_m) / sum(total_m) * 100 end pct,
                   sum(cardinality(missing)) cnt
              from public.coverage_daily where work_date = d) t
      cross join lateral (
        select hood, case when total_m = 0 then 100 else covered_m / total_m * 100 end pct
          from public.coverage_daily where work_date = d
         order by covered_m / nullif(total_m, 0) asc nulls last limit 1) w
      join public.profiles pr on pr.role = 'admin'
     where t.cnt is not null
    on conflict (user_id, key) do nothing;
    get diagnostics k = row_count;
    n := n + k;
  end if;
  return n;
end $$;

-- push-alerts (service role) دەینێرێت و نیشانەی «نێردرا» دادەنێت
create or replace function public.push_outbox_take()
returns table (id bigint, user_id uuid, key text, title text, body text)
language sql security definer
set search_path = public
as $$
  update public.push_outbox o set sent_at = now()
   where o.sent_at is null and o.created_at > now() - interval '1 day'
  returning o.id, o.user_id, o.key, o.title, o.body;
$$;

revoke all on function public.streets_rebuild_pieces(), public.coverage_compute(date, text), public.coverage_alerts(),
  public.push_outbox_take(), public.coverage_tracks(date) from public, anon;
revoke all on function public.streets_upload(jsonb, boolean), public.streets_server_info() from public, anon;
grant execute on function public.streets_upload(jsonb, boolean), public.streets_server_info(),
  public.streets_rebuild_pieces(), public.coverage_compute(date, text) to authenticated;
revoke all on function public.coverage_alerts(), public.push_outbox_take(), public.coverage_tracks(date) from authenticated;
grant execute on function public.push_outbox_take() to service_role;

-- هەر ٣٠ خولەک (٥:٠٠–٢٣:٣٠ ی عێراق = ٢:٠٠–٢٠:٣٠ UTC)
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: coverage دانەنرا';
    return;
  end if;
  perform cron.unschedule('coverage') where exists (select 1 from cron.job where jobname = 'coverage');
  perform cron.schedule('coverage', '7,37 2-20 * * *', 'select public.coverage_alerts()');
end $$;
