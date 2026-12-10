-- 📦 مەخزەن: گاز (سووتەمەنی) و کەرەستە (هێلەک، گسک، حاوێ، مەتەری، جزمە، بێڵ ...)
--   • هاتن (داخلکردن) ← بڕی ماوە زیاد دەبێت
--   • دان بە کرێکار (QR ی باجەکەی) ← دەچێتە «جل و ئامێر» ـی پرۆفایلەکەی
--   • دان بە ئۆتۆمبێل (QR ی ستیکەرەکەی) ← گاز لەگەڵ کیلۆمەتری ئەو کاتە تۆمار دەکرێت
--   • کیلۆمەتری ئۆتۆمبێل: یەک جار دەنووسرێت، پاشان خۆکارانە لە ڕێڕەوی GPS ـی شۆفێرەکەی زیاد دەکرێت
-- تەنها ئەدمین و ئەو چاودێرانەی ئەدمین کردوونی بە «بەرپرسی مەخزەن».

-- ── بەرپرسی مەخزەن ──
alter table public.profiles add column if not exists store_keeper boolean not null default false;

create or replace function public.is_store_keeper()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.profiles where id = auth.uid() and role = 'supervisor' and store_keeper);
$$;

-- ── کەرەستەکان ──
create table if not exists public.store_items (
  id         bigserial primary key,
  name       text not null check (length(btrim(name)) between 1 and 60),
  unit       text not null default 'دانە' check (length(btrim(unit)) between 1 and 20),
  kind       text not null default 'item' check (kind in ('fuel', 'item')),
  min_qty    numeric(12, 1) not null default 0 check (min_qty >= 0),
  active     boolean not null default true,
  sort       int not null default 100,
  created_at timestamptz not null default now()
);
create unique index if not exists store_items_name_idx on public.store_items (lower(btrim(name)));

insert into public.store_items (name, unit, kind, sort)
select v.name, v.unit, v.kind, v.sort
  from (values ('گاز (گازۆیل)', 'لیتر', 'fuel', 1), ('هێلەک', 'دانە', 'item', 10), ('گسک', 'دانە', 'item', 11),
               ('حاوێ', 'دانە', 'item', 12), ('مەتەری', 'دانە', 'item', 13), ('جزمە', 'جووت', 'item', 14),
               ('بێڵ', 'دانە', 'item', 15)) v(name, unit, kind, sort)
 where not exists (select 1 from public.store_items);

-- ── جوڵەکان: هاتن / دان / گەڕانەوە / ڕاستکردنەوەی ژماردن ──
create table if not exists public.store_moves (
  id           bigserial primary key,
  item_id      bigint not null references public.store_items(id) on delete restrict,
  kind         text not null check (kind in ('in', 'out', 'return', 'adjust')),
  qty          numeric(12, 1) not null check (qty <> 0 and abs(qty) <= 1000000),
  worker_id    bigint references public.workers(id) on delete set null,
  vehicle_id   bigint references public.vehicles(id) on delete set null,
  equipment_id bigint references public.worker_equipment(id) on delete set null,
  odometer     int,
  cost         numeric(14, 0) check (cost is null or cost >= 0),
  note         text not null default '' check (length(note) <= 200),
  work_date    date not null default (now() at time zone 'Asia/Baghdad')::date,
  by_id        uuid default auth.uid(),
  by_name      text,
  at           timestamptz not null default now(),
  check (kind = 'adjust' or qty > 0),
  check (kind <> 'out' or worker_id is not null or vehicle_id is not null)
);
create index if not exists store_moves_item_idx on public.store_moves (item_id, at desc);
create index if not exists store_moves_worker_idx on public.store_moves (worker_id, at desc) where worker_id is not null;
create index if not exists store_moves_vehicle_idx on public.store_moves (vehicle_id, at desc) where vehicle_id is not null;

alter table public.store_items enable row level security;
alter table public.store_moves enable row level security;
drop policy if exists keeper_read on public.store_items;
drop policy if exists keeper_read on public.store_moves;
create policy keeper_read on public.store_items for select using (public.is_store_keeper());
create policy keeper_read on public.store_moves for select using (public.is_store_keeper());
grant select on public.store_items, public.store_moves to authenticated;

-- ── کیلۆمەتری ئۆتۆمبێل ──
alter table public.vehicles add column if not exists odometer_base int check (odometer_base is null or odometer_base between 0 and 5000000);
alter table public.vehicles add column if not exists odometer_base_at timestamptz;

create table if not exists public.vehicle_km (
  vehicle_id  bigint not null references public.vehicles(id) on delete cascade,
  day         date not null,
  km          numeric(8, 2) not null default 0,
  driver_id   bigint,
  computed_at timestamptz not null default now(),
  primary key (vehicle_id, day)
);
alter table public.vehicle_km enable row level security;
drop policy if exists keeper_read on public.vehicle_km;
create policy keeper_read on public.vehicle_km for select using (public.is_store_keeper());
grant select on public.vehicle_km to authenticated;

-- دووری نێوان دوو خاڵ بە کیلۆمەتر
create or replace function public.geo_km(lat1 double precision, lng1 double precision, lat2 double precision, lng2 double precision)
returns double precision
language sql immutable
as $$
  select 2 * 6371 * asin(sqrt(
    power(sin(radians(lat2 - lat1) / 2), 2) +
    cos(radians(lat1)) * cos(radians(lat2)) * power(sin(radians(lng2 - lng1) / 2), 2)));
$$;
revoke all on function public.geo_km(double precision, double precision, double precision, double precision) from public, anon, authenticated;

-- کیلۆمەتری ڕۆژێک لە ڕێڕەوی شۆفێرەکە: خاڵی ناڕوون (> ٥٠م)، لەرزینی GPS (< ٢٥م)،
-- و بازدانی نەگونجاو (> ١٣٠ کم/کاتژمێر) ناژمێردرێن.
create or replace function public.vehicle_day_km(p_vehicle bigint, p_day date)
returns numeric
language sql stable security definer
set search_path = public
as $$
  with v as (
    select driver_id, coalesce(odometer_base_at, '-infinity'::timestamptz) since from vehicles where id = p_vehicle
  ), p as (
    select t.at, t.lat::double precision lat, t.lng::double precision lng
      from track_points t, v
     where v.driver_id is not null and t.worker_id = v.driver_id
       and (t.at at time zone 'Asia/Baghdad')::date = p_day
       and t.at > v.since
       and coalesce(t.acc, 0) <= 50
  ), s as (
    select geo_km(lag(lat) over w, lag(lng) over w, lat, lng) d,
           extract(epoch from at - lag(at) over w) / 3600.0 h
      from p window w as (order by at)
  )
  select coalesce(round(sum(d)::numeric, 2), 0)
    from s
   where d is not null and d >= 0.025 and (h <= 0 or d / nullif(h, 0) <= 130);
$$;
revoke all on function public.vehicle_day_km(bigint, date) from public, anon, authenticated;

-- هەموو ئۆتۆمبێلێک کە کیلۆمەتری بۆ دانراوە: ئەمڕۆ و دوێنێ نوێ دەکرێتەوە (pg_cron)
create or replace function public.vehicle_km_refresh()
returns int
language plpgsql security definer
set search_path = public
as $$
declare r record; d date; n int := 0; today date := (now() at time zone 'Asia/Baghdad')::date;
begin
  for r in select id, driver_id, odometer_base_at from vehicles
            where active and odometer_base is not null and driver_id is not null loop
    foreach d in array array[today - 1, today] loop
      continue when d < (r.odometer_base_at at time zone 'Asia/Baghdad')::date;
      insert into vehicle_km (vehicle_id, day, km, driver_id, computed_at)
      values (r.id, d, vehicle_day_km(r.id, d), r.driver_id, now())
      on conflict (vehicle_id, day) do update
        set km = excluded.km, driver_id = excluded.driver_id, computed_at = now()
        -- ڕۆژێکی کۆن کە شۆفێرەکەی گۆڕاوە دەست لێنادرێت
        where vehicle_km.driver_id is not distinct from excluded.driver_id or vehicle_km.day = today;
      n := n + 1;
    end loop;
  end loop;
  return n;
end;
$$;
revoke all on function public.vehicle_km_refresh() from public, anon, authenticated;

-- کیلۆمەتری ئێستا = ئەوەی نووسراوە + هەموو ئەوەی دوای ئەوە ڕۆیشتووە
create or replace function public.vehicle_odometer(p_vehicle bigint)
returns int
language sql stable security definer
set search_path = public
as $$
  select case when v.odometer_base is null then null
              else v.odometer_base + coalesce((select round(sum(k.km)) from vehicle_km k
                                                where k.vehicle_id = v.id
                                                  and k.day >= (v.odometer_base_at at time zone 'Asia/Baghdad')::date), 0)::int
         end
    from vehicles v where v.id = p_vehicle;
$$;
revoke all on function public.vehicle_odometer(bigint) from public, anon;
grant execute on function public.vehicle_odometer(bigint) to authenticated;

-- نووسینی کیلۆمەتری ئۆتۆمبێل (یەک جار، یان بۆ ڕاستکردنەوە)
create or replace function public.set_vehicle_odometer(p_vehicle bigint, p_km int)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if p_km is null or p_km < 0 or p_km > 5000000 then return 'invalid'; end if;
  update vehicles set odometer_base = p_km, odometer_base_at = now() where id = p_vehicle;
  if not found then return 'not_found'; end if;
  delete from vehicle_km where vehicle_id = p_vehicle;
  return 'ok';
end;
$$;

-- ── بڕی ماوە ──
drop function if exists public.store_stock();
create function public.store_stock()
returns table (item_id bigint, name text, unit text, kind text, min_qty numeric, active boolean,
               in_qty numeric, out_qty numeric, on_hand numeric, month_out numeric, last_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select i.id, i.name, i.unit, i.kind, i.min_qty, i.active,
         coalesce(sum(m.qty) filter (where m.kind = 'in'), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'), 0),
         coalesce(sum(case m.kind when 'out' then -m.qty else m.qty end), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'
                    and m.work_date >= date_trunc('month', now() at time zone 'Asia/Baghdad')::date), 0),
         max(m.at)
    from store_items i
    left join store_moves m on m.item_id = i.id
   where public.is_store_keeper()
   group by i.id
   order by i.active desc, i.sort, i.name;
$$;

create or replace function public.store_on_hand(p_item bigint)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select coalesce(sum(case kind when 'out' then -qty else qty end), 0) from store_moves where item_id = p_item;
$$;
revoke all on function public.store_on_hand(bigint) from public, anon, authenticated;

-- ── هاتنی کەرەستە بۆ مەخزەن ──
create or replace function public.store_receive(p_item bigint, p_qty numeric, p_cost numeric default null, p_note text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000000 then return 'invalid'; end if;
  if not exists (select 1 from store_items where id = p_item and active) then return 'not_found'; end if;
  insert into store_moves (item_id, kind, qty, cost, note, by_name)
  values (p_item, 'in', round(p_qty, 1), nullif(p_cost, 0), left(btrim(coalesce(p_note, '')), 200), public.my_name());
  return 'ok';
end;
$$;

-- ── دان: بە کرێکار یان ئۆتۆمبێل ──
-- → {status: ok|forbidden|invalid|not_found|short|whole, on_hand, odometer}
create or replace function public.store_issue(p_item bigint, p_qty numeric, p_worker bigint default null,
                                              p_vehicle bigint default null, p_note text default '')
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare it store_items; have numeric; eq bigint; odo int; q numeric := round(coalesce(p_qty, 0), 1);
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if q <= 0 or q > 100000 or (p_worker is null) = (p_vehicle is null) then
    return jsonb_build_object('status', 'invalid');
  end if;
  select * into it from store_items where id = p_item and active;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if p_worker is not null and not exists (select 1 from workers where id = p_worker and active) then
    return jsonb_build_object('status', 'not_found');
  end if;
  if p_vehicle is not null and not exists (select 1 from vehicles where id = p_vehicle and active) then
    return jsonb_build_object('status', 'not_found');
  end if;
  -- قفڵ: دوو مۆبایل هەمان کاتدا هەمان کەرەستە نەدەن
  perform pg_advisory_xact_lock(hashtext('store_item'), p_item::int);
  have := store_on_hand(p_item);
  if have < q then return jsonb_build_object('status', 'short', 'on_hand', have); end if;

  if p_worker is not null and it.kind = 'item' then
    if q <> trunc(q) or q > 100 then return jsonb_build_object('status', 'whole'); end if;
    insert into worker_equipment (worker_id, item, qty, note, created_by)
    values (p_worker, it.name, q::int, left(btrim(coalesce(p_note, '')), 200), public.my_name())
    returning id into eq;
  end if;
  if p_vehicle is not null then
    perform vehicle_km_refresh();
    odo := vehicle_odometer(p_vehicle);
  end if;
  insert into store_moves (item_id, kind, qty, worker_id, vehicle_id, equipment_id, odometer, note, by_name)
  values (p_item, 'out', q, p_worker, p_vehicle, eq, odo, left(btrim(coalesce(p_note, '')), 200), public.my_name());
  return jsonb_build_object('status', 'ok', 'on_hand', have - q, 'odometer', odo);
end;
$$;

-- ── گەڕانەوەی کەرەستە لە کرێکارەوە بۆ مەخزەن ──
create or replace function public.store_return(p_move bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare m store_moves;
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  select * into m from store_moves where id = p_move and kind = 'out' and worker_id is not null;
  if not found then return 'not_found'; end if;
  if exists (select 1 from store_moves where kind = 'return' and note = 'move:' || p_move) then return 'duplicate'; end if;
  if m.equipment_id is not null then
    update worker_equipment set returned_on = greatest(given_on, (now() at time zone 'Asia/Baghdad')::date)
     where id = m.equipment_id and returned_on is null;
  end if;
  insert into store_moves (item_id, kind, qty, worker_id, equipment_id, note, by_name)
  values (m.item_id, 'return', m.qty, m.worker_id, m.equipment_id, 'move:' || p_move, public.my_name());
  return 'ok';
end;
$$;

-- ── ژماردنی مەخزەن: بڕی ڕاستەقینە دەنووسرێت ← جیاوازییەکە ڕاست دەکرێتەوە (تەنها ئەدمین) ──
create or replace function public.store_adjust(p_item bigint, p_actual numeric, p_note text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
declare diff numeric;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_actual is null or p_actual < 0 then return 'invalid'; end if;
  perform pg_advisory_xact_lock(hashtext('store_item'), p_item::int);
  diff := round(p_actual, 1) - store_on_hand(p_item);
  if diff = 0 then return 'same'; end if;
  insert into store_moves (item_id, kind, qty, note, by_name)
  values (p_item, 'adjust', diff, left(btrim(coalesce(nullif(p_note, ''), 'ژماردنی مەخزەن')), 200), public.my_name());
  return 'ok';
end;
$$;

-- ── کەرەستەی نوێ / گۆڕین ──
create or replace function public.store_item_save(p_id bigint, p_name text, p_unit text, p_kind text,
                                                  p_min numeric default 0, p_active boolean default true)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if length(btrim(coalesce(p_name, ''))) not between 1 and 60 or length(btrim(coalesce(p_unit, ''))) not between 1 and 20
     or p_kind not in ('fuel', 'item') or coalesce(p_min, 0) < 0 then
    return 'invalid';
  end if;
  -- ناچالاککردن تەنها ئەدمین
  if not coalesce(p_active, true) and not public.is_admin() then return 'forbidden'; end if;
  if exists (select 1 from store_items where lower(btrim(name)) = lower(btrim(p_name)) and id is distinct from p_id) then
    return 'duplicate';
  end if;
  if p_id is null then
    insert into store_items (name, unit, kind, min_qty) values (btrim(p_name), btrim(p_unit), p_kind, coalesce(p_min, 0));
  else
    update store_items set name = btrim(p_name), unit = btrim(p_unit), kind = p_kind, min_qty = coalesce(p_min, 0),
                           active = coalesce(p_active, true)
     where id = p_id;
    if not found then return 'not_found'; end if;
  end if;
  return 'ok';
end;
$$;

-- ── مێژووی جوڵەکان ──
create or replace function public.store_history(p_item bigint default null, p_worker bigint default null,
                                                p_vehicle bigint default null, p_limit int default 100)
returns table (id bigint, at timestamptz, kind text, item text, unit text, qty numeric, worker_id bigint,
               worker text, vehicle_id bigint, vehicle text, odometer int, cost numeric, note text, by_name text,
               returned boolean)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.at, m.kind, i.name, i.unit, m.qty, m.worker_id, w.name, m.vehicle_id,
         v.name || coalesce(' (' || v.plate || ')', ''), m.odometer, m.cost,
         case when m.note like 'move:%' then '' else m.note end, m.by_name,
         m.kind = 'out' and exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id)
    from store_moves m
    join store_items i on i.id = m.item_id
    left join workers w on w.id = m.worker_id
    left join vehicles v on v.id = m.vehicle_id
   where public.is_store_keeper()
     and (p_item is null or m.item_id = p_item)
     and (p_worker is null or m.worker_id = p_worker)
     and (p_vehicle is null or m.vehicle_id = p_vehicle)
   order by m.at desc
   limit least(greatest(coalesce(p_limit, 100), 1), 500);
$$;

-- ── ئۆتۆمبێلەکان بۆ مەخزەن: کیلۆمەتر، گازی ئەم مانگە، و بەکارهێنان ──
create or replace function public.store_vehicles()
returns table (id bigint, name text, plate text, kind text, driver_id bigint, driver text, odometer int,
               base_set boolean, km_month numeric, fuel_month numeric, last_fuel_at timestamptz, last_fuel numeric)
language sql stable security definer
set search_path = public
as $$
  with mo as (select date_trunc('month', now() at time zone 'Asia/Baghdad')::date d)
  select v.id, v.name, v.plate, v.kind, v.driver_id, w.name, vehicle_odometer(v.id), v.odometer_base is not null,
         coalesce((select sum(k.km) from vehicle_km k, mo where k.vehicle_id = v.id and k.day >= mo.d), 0),
         coalesce((select sum(m.qty) from store_moves m join store_items i on i.id = m.item_id, mo
                    where m.vehicle_id = v.id and m.kind = 'out' and i.kind = 'fuel' and m.work_date >= mo.d), 0),
         (select max(m.at) from store_moves m join store_items i on i.id = m.item_id
           where m.vehicle_id = v.id and m.kind = 'out' and i.kind = 'fuel'),
         (select m.qty from store_moves m join store_items i on i.id = m.item_id
           where m.vehicle_id = v.id and m.kind = 'out' and i.kind = 'fuel' order by m.at desc limit 1)
    from vehicles v
    left join workers w on w.id = v.driver_id
   where public.is_store_keeper() and v.active
   order by v.name;
$$;

-- ── QR: KW:123 / KW-00123 (کرێکار) ، KV:5 (ئۆتۆمبێل) ──
create or replace function public.store_lookup(p_code text)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; r record;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select w.id, w.name, w.job, w.title, w.team, w.active, w.photo into r from workers w where w.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team);
  elsif c ~ '^KV[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select v.id, v.name, v.plate, v.active into r from vehicles v where v.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'vehicle',
                              'id', r.id, 'name', r.name, 'plate', r.plate);
  end if;
  return jsonb_build_object('status', 'unknown');
end;
$$;

-- ── ئەدمین: کردنی چاودێرێک بە بەرپرسی مەخزەن ──
create or replace function public.set_store_keeper(p_profile uuid, p_on boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  update profiles set store_keeper = coalesce(p_on, false) where id = p_profile and role = 'supervisor';
  if not found then return 'not_found'; end if;
  return 'ok';
end;
$$;

create or replace function public.store_keepers()
returns table (id uuid, name text, store_keeper boolean)
language sql stable security definer
set search_path = public
as $$
  select p.id, coalesce(p.name, p.phone), p.store_keeper from profiles p
   where public.is_admin() and p.role = 'supervisor' order by 2;
$$;

do $$
declare f text;
begin
  foreach f in array array['is_store_keeper()', 'set_vehicle_odometer(bigint, int)', 'store_stock()',
    'store_receive(bigint, numeric, numeric, text)', 'store_issue(bigint, numeric, bigint, bigint, text)',
    'store_return(bigint)', 'store_adjust(bigint, numeric, text)',
    'store_item_save(bigint, text, text, text, numeric, boolean)', 'store_history(bigint, bigint, bigint, int)',
    'store_vehicles()', 'store_lookup(text)', 'set_store_keeper(uuid, boolean)', 'store_keepers()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end;
$$;

-- ── گەڕان بە ناو یان ژمارە (ئەگەر باج نەبوو) ──
create or replace function public.store_people(p_q text)
returns table (id bigint, name text, job text, title text, team text)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.job, w.title, w.team from workers w
   where public.is_store_keeper() and w.active and length(btrim(coalesce(p_q, ''))) >= 2
     and (w.name ilike '%' || btrim(p_q) || '%' or w.id::text = regexp_replace(p_q, '[^0-9]', '', 'g'))
   order by w.name
   limit 30;
$$;
revoke all on function public.store_people(text) from public, anon;
grant execute on function public.store_people(text) to authenticated;

-- ── هەر ١٥ خولەک جارێک کیلۆمەتری ئۆتۆمبێلەکان نوێ دەکرێتەوە ──
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: کیلۆمەتری خۆکار تەنها کاتی دانی گاز نوێ دەبێتەوە';
    return;
  end if;
  perform cron.unschedule('vehicle-km') where exists (select 1 from cron.job where jobname = 'vehicle-km');
  perform cron.schedule('vehicle-km', '*/15 * * * *', 'select public.vehicle_km_refresh()');
end;
$$;
