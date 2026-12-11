-- 🔎 مەخزەن، گاز و وەرشە: ئاگادارییە خۆکارەکان
--   ١) گازی نائاسایی: دوو جار لە یەک ڕۆژدا، دووبارە دوای کەمتر لە ٢٠ کم، یان مەسرەفی زۆر لە ئاستی ئاسایی ئۆتۆمبێلەکە
--   ٢) ژماردنی مەخزەن (بە تایبەتی تانکی گاز): مەخزەندار ژمارەی ڕاستەقینە دەنووسێت ← جیاوازییەکە تۆمار دەکرێت
--   ٣) کەمبوونەوەی کەرەستە + پێشنیاری کڕین بە پێی بەکارهێنانی ٣ مانگی ڕابردوو
--   ٤) ماوەی بەکارهێنانی ئاسایی هەر کەرەستەیەک (بۆ نموونە جزمە ١٨٠ ڕۆژ)
--   ٥) چاکردنەوەی دووبارە: هەمان جۆری کار بۆ هەمان ئۆتۆمبێل لە ماوەی ٣٠ ڕۆژدا
--   ٦) ئۆتۆمبێلی وەستاو لە وەرشە + ژمارەی ڕۆژانی وەستان

-- ── ٤) ماوەی بەکارهێنان ──
alter table public.store_items add column if not exists life_days int
  check (life_days is null or life_days between 1 and 3650);

-- ── ٢) ژماردن: ژمارەی ڕاستەقینە لەگەڵ جوڵەی ڕاستکردنەوە ──
alter table public.store_moves add column if not exists counted numeric(12, 1);

-- ── ٦) وەستان لە وەرشە ──
create table if not exists public.vehicle_downtime (
  id         bigserial primary key,
  vehicle_id bigint not null references public.vehicles(id) on delete cascade,
  from_at    timestamptz not null default now(),
  to_at      timestamptz,
  note       text not null default '' check (length(note) <= 200),
  by_name    text,
  check (to_at is null or to_at >= from_at)
);
create unique index if not exists vehicle_downtime_open_idx on public.vehicle_downtime (vehicle_id) where to_at is null;
create index if not exists vehicle_downtime_idx on public.vehicle_downtime (vehicle_id, from_at desc);
alter table public.vehicle_downtime enable row level security;
revoke all on public.vehicle_downtime from anon, authenticated;

-- ڕۆژانی وەستان لە نێوان دوو ڕێکەوتدا (ڕۆژی دەستپێک و کۆتایی هەردووکیان دەژمێردرێن)
create or replace function public.vehicle_down_days(p_vehicle bigint, p_from date, p_to date)
returns int
language sql stable security definer
set search_path = public
as $$
  select coalesce(sum(greatest(0,
           least(coalesce((d.to_at at time zone 'Asia/Baghdad')::date, (now() at time zone 'Asia/Baghdad')::date), p_to)
           - greatest((d.from_at at time zone 'Asia/Baghdad')::date, p_from) + 1)), 0)::int
    from vehicle_downtime d
   where d.vehicle_id = p_vehicle
     and (d.from_at at time zone 'Asia/Baghdad')::date <= p_to
     and coalesce((d.to_at at time zone 'Asia/Baghdad')::date, p_to) >= p_from;
$$;
revoke all on function public.vehicle_down_days(bigint, date, date) from public, anon;
grant execute on function public.vehicle_down_days(bigint, date, date) to authenticated;

-- ئۆتۆمبێل دەچێتە وەرشە (p_in = true) یان دەگەڕێتەوە سەر کار
create or replace function public.vehicle_shop(p_vehicle bigint, p_in boolean, p_note text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_workshop() then return 'forbidden'; end if;
  if not exists (select 1 from vehicles where id = p_vehicle) then return 'not_found'; end if;
  if p_in then
    if exists (select 1 from vehicle_downtime where vehicle_id = p_vehicle and to_at is null) then return 'same'; end if;
    insert into vehicle_downtime (vehicle_id, note, by_name)
    values (p_vehicle, left(btrim(coalesce(p_note, '')), 200), public.my_name());
  else
    update vehicle_downtime set to_at = now() where vehicle_id = p_vehicle and to_at is null;
    if not found then return 'same'; end if;
  end if;
  return 'ok';
end;
$$;
revoke all on function public.vehicle_shop(bigint, boolean, text) from public, anon;
grant execute on function public.vehicle_shop(bigint, boolean, text) to authenticated;

-- ── ١) گازی نائاسایی (ناوەکی؛ بێ پشکنینی دەسەڵات) ──
create or replace function public._fuel_anomalies(p_from date, p_to date)
returns table (move_id bigint, vehicle_id bigint, vehicle text, at timestamptz, work_date date, liters numeric,
               km_since int, rate numeric, normal_rate numeric, prev_at timestamptz, kind text, by_name text)
language sql stable security definer
set search_path = public
as $$
  with f as (
    select m.id, m.vehicle_id, m.at, m.work_date, m.qty, m.odometer, m.by_name,
           lag(m.at) over w pat, lag(m.work_date) over w pday, lag(m.odometer) over w podo
      from store_moves m
      join store_items i on i.id = m.item_id and i.kind = 'fuel'
     where m.kind = 'out' and m.vehicle_id is not null and m.work_date >= least(p_from, p_to - 120)
       and m.work_date <= p_to
    window w as (partition by m.vehicle_id order by m.at)
  ), r as (
    select f.*, f.odometer - f.podo km,
           case when f.odometer - f.podo >= 30 then round(f.qty * 100.0 / (f.odometer - f.podo), 1) end rate
      from f
  ), n as (
    select r.vehicle_id, round(percentile_cont(0.5) within group (order by r.rate)::numeric, 1) med, count(*) c
      from r where r.rate is not null group by r.vehicle_id
  )
  select r.id, r.vehicle_id, v.name || coalesce(' (' || v.plate || ')', ''), r.at, r.work_date, r.qty,
         r.km, r.rate, n.med, r.pat,
         case when r.pday = r.work_date then 'twice'
              when r.km is not null and r.km < 20 and r.qty >= 10 then 'short'
              else 'high' end,
         r.by_name
    from r
    join vehicles v on v.id = r.vehicle_id
    left join n on n.vehicle_id = r.vehicle_id
   where r.work_date between p_from and p_to
     and (r.pday = r.work_date
          or (r.km is not null and r.km < 20 and r.qty >= 10)
          or (r.rate is not null and n.c >= 3 and r.rate > n.med * 1.4 and r.rate - n.med >= 3))
   order by r.at desc;
$$;
revoke all on function public._fuel_anomalies(date, date) from public, anon, authenticated;

-- تەنها ئەدمین (مەخزەندار خۆی گاز دەدات، بۆیە ئەم لیستە بۆ ئەو نییە)
create or replace function public.fuel_anomalies(p_from date, p_to date)
returns table (move_id bigint, vehicle_id bigint, vehicle text, at timestamptz, work_date date, liters numeric,
               km_since int, rate numeric, normal_rate numeric, prev_at timestamptz, kind text, by_name text)
language sql stable security definer
set search_path = public
as $$
  select * from public._fuel_anomalies(p_from, p_to) where public.is_admin();
$$;
revoke all on function public.fuel_anomalies(date, date) from public, anon;
grant execute on function public.fuel_anomalies(date, date) to authenticated;

-- ── ٢) ژماردن: مەخزەندار و ئەدمین؛ ژمارەی ڕاستەقینە و جیاوازی تۆمار دەکرێت ──
drop function if exists public.store_adjust(bigint, numeric, text);
create or replace function public.store_adjust(p_item bigint, p_actual numeric, p_note text default '')
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare have numeric; diff numeric; a numeric := round(p_actual, 1);
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if a is null or a < 0 or a > 1000000 then return jsonb_build_object('status', 'invalid'); end if;
  if not exists (select 1 from store_items where id = p_item) then return jsonb_build_object('status', 'not_found'); end if;
  perform pg_advisory_xact_lock(hashtext('store_item'), p_item::int);
  have := store_on_hand(p_item);
  diff := a - have;
  if diff = 0 then return jsonb_build_object('status', 'same', 'expected', have, 'diff', 0); end if;
  insert into store_moves (item_id, kind, qty, counted, note, by_name)
  values (p_item, 'adjust', diff, a, left(btrim(coalesce(nullif(p_note, ''), 'ژماردنی مەخزەن')), 200), public.my_name());
  return jsonb_build_object('status', 'ok', 'expected', have, 'diff', diff);
end;
$$;
revoke all on function public.store_adjust(bigint, numeric, text) from public, anon;
grant execute on function public.store_adjust(bigint, numeric, text) to authenticated;

-- مێژووی ژماردنەکان
create or replace function public.store_counts(p_item bigint default null, p_limit int default 50)
returns table (id bigint, at timestamptz, item_id bigint, item text, unit text, counted numeric, expected numeric,
               diff numeric, value numeric, note text, by_name text)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.at, m.item_id, i.name, i.unit, m.counted, m.counted - m.qty, m.qty,
         round(m.qty * store_avg_price(m.item_id)), m.note, m.by_name
    from store_moves m
    join store_items i on i.id = m.item_id
   where public.is_store_keeper() and m.kind = 'adjust' and (p_item is null or m.item_id = p_item)
   order by m.at desc
   limit least(greatest(coalesce(p_limit, 50), 1), 500);
$$;
revoke all on function public.store_counts(bigint, int) from public, anon;
grant execute on function public.store_counts(bigint, int) to authenticated;

-- ── ٣ + ٤) بڕی ماوە + بەکارهێنانی مانگانە (٩٠ ڕۆژ ÷ ٣) + ماوەی بەکارهێنان ──
drop function if exists public.store_stock();
create function public.store_stock()
returns table (item_id bigint, name text, unit text, kind text, min_qty numeric, active boolean,
               in_qty numeric, out_qty numeric, on_hand numeric, month_out numeric, last_at timestamptz,
               avg_price numeric, avg_month numeric, life_days int)
language sql stable security definer
set search_path = public
as $$
  select i.id, i.name, i.unit, i.kind, i.min_qty, i.active,
         coalesce(sum(m.qty) filter (where m.kind = 'in'), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'), 0),
         coalesce(sum(case m.kind when 'out' then -m.qty else m.qty end), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'
                    and m.work_date >= date_trunc('month', now() at time zone 'Asia/Baghdad')::date), 0),
         max(m.at), store_avg_price(i.id),
         round(coalesce(sum(case m.kind when 'out' then m.qty when 'return' then -m.qty else 0 end)
                 filter (where m.work_date > (now() at time zone 'Asia/Baghdad')::date - 90), 0) / 3.0, 1),
         i.life_days
    from store_items i
    left join store_moves m on m.item_id = i.id
   where public.is_store_keeper()
   group by i.id
   order by i.active desc, i.sort, i.name;
$$;
revoke all on function public.store_stock() from public, anon;
grant execute on function public.store_stock() to authenticated;

drop function if exists public.store_item_save(bigint, text, text, text, numeric, boolean);
create or replace function public.store_item_save(p_id bigint, p_name text, p_unit text, p_kind text,
                                                  p_min numeric default 0, p_active boolean default true,
                                                  p_life int default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if length(btrim(coalesce(p_name, ''))) not between 1 and 60 or length(btrim(coalesce(p_unit, ''))) not between 1 and 20
     or p_kind not in ('fuel', 'item') or coalesce(p_min, 0) < 0
     or (p_life is not null and p_life not between 1 and 3650) then
    return 'invalid';
  end if;
  if not coalesce(p_active, true) and not public.is_admin() then return 'forbidden'; end if;
  if exists (select 1 from store_items where lower(btrim(name)) = lower(btrim(p_name)) and id is distinct from p_id) then
    return 'duplicate';
  end if;
  if p_id is null then
    insert into store_items (name, unit, kind, min_qty, life_days)
    values (btrim(p_name), btrim(p_unit), p_kind, coalesce(p_min, 0), case when p_kind = 'item' then p_life end);
  else
    update store_items set name = btrim(p_name), unit = btrim(p_unit), kind = p_kind, min_qty = coalesce(p_min, 0),
                           active = coalesce(p_active, true), life_days = case when p_kind = 'item' then p_life end
     where id = p_id;
    if not found then return 'not_found'; end if;
  end if;
  return 'ok';
end;
$$;
revoke all on function public.store_item_save(bigint, text, text, text, numeric, boolean, int) from public, anon;
grant execute on function public.store_item_save(bigint, text, text, text, numeric, boolean, int) to authenticated;

-- ── ٥) چاکردنەوەی دووبارە: هەمان جۆر (جگە لە زەیت و سێرڤیس) بۆ هەمان ئۆتۆمبێل لە ماوەی ٣٠ ڕۆژدا ──
create or replace function public._workshop_repeats(p_days int default 90)
returns table (repair_id bigint, vehicle_id bigint, vehicle text, kind text, title text, work_date date,
               prev_id bigint, prev_date date, prev_title text, gap int)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name || coalesce(' (' || v.plate || ')', ''), r.kind,
         coalesce(nullif(r.work, ''), r.description), r.work_date,
         p.id, p.work_date, coalesce(nullif(p.work, ''), p.description), (r.work_date - p.work_date)::int
    from vehicle_repairs r
    join vehicles v on v.id = r.vehicle_id
    join lateral (select x.* from vehicle_repairs x
                   where x.vehicle_id = r.vehicle_id and x.kind = r.kind and x.status = 'done'
                     and (x.work_date, x.id) < (r.work_date, r.id)
                   order by x.work_date desc, x.id desc limit 1) p on true
   where r.status = 'done' and r.kind not in ('oil', 'service')
     and r.work_date >= (now() at time zone 'Asia/Baghdad')::date - greatest(coalesce(p_days, 90), 1)
     and r.work_date - p.work_date <= 30
   order by r.work_date desc, r.id desc;
$$;
revoke all on function public._workshop_repeats(int) from public, anon, authenticated;

create or replace function public.workshop_repeats(p_days int default 90)
returns table (repair_id bigint, vehicle_id bigint, vehicle text, kind text, title text, work_date date,
               prev_id bigint, prev_date date, prev_title text, gap int)
language sql stable security definer
set search_path = public
as $$
  select * from public._workshop_repeats(p_days) where public.is_workshop();
$$;
revoke all on function public.workshop_repeats(int) from public, anon;
grant execute on function public.workshop_repeats(int) to authenticated;

-- ── ٦) لیستی ئۆتۆمبێلەکانی وەرشە + لە وەرشەدایە / ڕۆژانی وەستانی ئەم مانگە ──
drop function if exists public.workshop_vehicles();
create function public.workshop_vehicles()
returns table (id bigint, name text, plate text, kind text, active boolean, driver text, odometer int,
               open_count int, count_year int, cost_month numeric, cost_year numeric,
               last_date date, last_title text, oil_next_km int,
               fuel_month numeric, fuel_cost_month numeric, km_month numeric,
               shop_since timestamptz, shop_note text, down_month int)
language sql stable security definer
set search_path = public
as $$
  with d as (select (now() at time zone 'Asia/Baghdad')::date t)
  select v.id, v.name, v.plate, v.kind, v.active, w.name, vehicle_odometer(v.id),
         (select count(*)::int from vehicle_repairs r where r.vehicle_id = v.id and r.status = 'open'),
         (select count(*)::int from vehicle_repairs r, d where r.vehicle_id = v.id and r.status = 'done'
             and r.work_date >= date_trunc('year', d.t)),
         (select coalesce(sum(r.cost), 0) from vehicle_repairs r, d where r.vehicle_id = v.id and r.status = 'done'
             and r.work_date >= date_trunc('month', d.t)),
         (select coalesce(sum(r.cost), 0) from vehicle_repairs r, d where r.vehicle_id = v.id and r.status = 'done'
             and r.work_date >= date_trunc('year', d.t)),
         l.work_date, l.title,
         (select r.next_km from vehicle_repairs r where r.vehicle_id = v.id and r.status = 'done'
             and r.kind = 'oil' order by r.work_date desc, r.id desc limit 1),
         f.liters, round(f.cost), f.km,
         s.from_at, s.note,
         vehicle_down_days(v.id, date_trunc('month', d.t)::date, d.t)
    from vehicles v
    cross join d
    left join workers w on w.id = v.driver_id
    left join lateral (select r.work_date, coalesce(nullif(r.work, ''), r.description) title from vehicle_repairs r
                        where r.vehicle_id = v.id and r.status = 'done'
                        order by r.work_date desc, r.id desc limit 1) l on true
    left join lateral vehicle_fuel(v.id, date_trunc('month', d.t)::date, d.t) f on true
    left join vehicle_downtime s on s.vehicle_id = v.id and s.to_at is null
   where public.is_workshop() and (v.active or exists (select 1 from vehicle_repairs r where r.vehicle_id = v.id))
   order by v.active desc, (s.id is not null) desc, v.name;
$$;
revoke all on function public.workshop_vehicles() from public, anon;
grant execute on function public.workshop_vehicles() to authenticated;

drop function if exists public.workshop_summary(date, date);
create function public.workshop_summary(p_from date, p_to date)
returns table (vehicle_id bigint, vehicle text, plate text, repairs int, parts numeric, labor numeric, total numeric,
               fuel_liters numeric, fuel_cost numeric, km numeric, down_days int, repeats int)
language sql stable security definer
set search_path = public
as $$
  select v.id, v.name, v.plate, coalesce(r.n, 0), coalesce(r.parts, 0), coalesce(r.labor, 0), coalesce(r.total, 0),
         f.liters, round(f.cost), f.km, vehicle_down_days(v.id, p_from, p_to),
         (select count(*)::int from _workshop_repeats(3650) x
           where x.vehicle_id = v.id and x.work_date between p_from and p_to)
    from vehicles v
    left join lateral (select count(*)::int n, sum(x.parts_cost) parts, sum(x.labor) labor, sum(x.cost) total
                         from vehicle_repairs x
                        where x.vehicle_id = v.id and x.status = 'done' and x.work_date between p_from and p_to) r on true
    left join lateral vehicle_fuel(v.id, p_from, p_to) f on true
   where public.is_workshop() and (coalesce(r.n, 0) > 0 or f.liters > 0 or vehicle_down_days(v.id, p_from, p_to) > 0)
   order by coalesce(r.total, 0) + f.cost desc;
$$;
revoke all on function public.workshop_summary(date, date) from public, anon;
grant execute on function public.workshop_summary(date, date) to authenticated;

-- ── ئاگادارکردنەوە (تەنها فەنکشنی سێرڤەر) ──
--   low:    ناوی ئەو کەرەستانەی کەمتر لە کەمترین بڕن (تەنها ئەوانەی پێشتر هاتوون)
--   fuel:   گازی نائاسایی ٣ ڕۆژی ڕابردوو ("id|ئۆتۆمبێل|جۆر|لیتر")
--   repeat: چاکردنەوەی دووبارەی ٧ ڕۆژی ڕابردوو ("id|ئۆتۆمبێل|کار|ڕۆژ")
create or replace function public.workshop_alerts_data()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
    'open', (select count(*) from vehicle_repairs where status = 'open'),
    'oil', coalesce((select jsonb_agg(x.name order by x.name) from (
              select v.name, vehicle_odometer(v.id) odo,
                     (select r.next_km from vehicle_repairs r where r.vehicle_id = v.id and r.status = 'done'
                         and r.kind = 'oil' order by r.work_date desc, r.id desc limit 1) nxt
                from vehicles v where v.active) x
             where x.odo is not null and x.nxt is not null and x.nxt - x.odo <= 500), '[]'::jsonb),
    'low', coalesce((select jsonb_agg(s.name order by s.name) from (
              select i.name, i.min_qty,
                     coalesce(sum(case m.kind when 'out' then -m.qty else m.qty end), 0) have,
                     count(*) filter (where m.kind = 'in') ins
                from store_items i left join store_moves m on m.item_id = i.id
               where i.active and i.min_qty > 0 group by i.id) s
             where s.ins > 0 and s.have < s.min_qty), '[]'::jsonb),
    'fuel', coalesce((select jsonb_agg(a.move_id || '|' || a.vehicle || '|' || a.kind || '|' || a.liters)
              from _fuel_anomalies((now() at time zone 'Asia/Baghdad')::date - 3,
                                   (now() at time zone 'Asia/Baghdad')::date) a), '[]'::jsonb),
    'repeat', coalesce((select jsonb_agg(x.repair_id || '|' || x.vehicle || '|' || x.title || '|' || x.gap)
              from _workshop_repeats(7) x), '[]'::jsonb));
$$;
revoke all on function public.workshop_alerts_data() from public, anon, authenticated;
grant execute on function public.workshop_alerts_data() to service_role;
grant select (id, role, workshop, store_keeper) on public.profiles to service_role;
