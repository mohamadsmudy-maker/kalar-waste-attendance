-- 🔗 باشترکردنی وەرشە و مەخزەن:
--   ١) پارچەی وەرشە دەکرێت لە مەخزەنەوە بێت ← خۆکارانە لە مەخزەن کەم دەبێتەوە (سڕینەوە دەیگەڕێنێتەوە)
--   ٢) نرخی ناوەندی هەر کەرەستەیەک لە «هاتن» ـەکانەوە ← تێچووی گازی هەر ئۆتۆمبێلێک و تێچوو بۆ هەر کیلۆمەترێک
--   ٣) ئاگادارکردنەوەی وەرشە: کێشەی نوێ و نزیکبوونەوەی گۆڕینی زەیت (فەنکشنی push-alerts)
--   ٤) تۆماری هەڵەکانی ئەپ: ئەپ هەڵەکانی خۆی دەنێرێت، تەنها ئەدمین دەیانبینێت

-- ── ١) پارچەی مەخزەن ──
alter table public.vehicle_repair_parts add column if not exists item_id bigint references public.store_items(id) on delete set null;
alter table public.vehicle_repair_parts add column if not exists move_id bigint references public.store_moves(id) on delete set null;

-- نرخی ناوەندی دانەیەک (لە هاتنەکانی نرخدار)
create or replace function public.store_avg_price(p_item bigint)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select case when sum(qty) > 0 then round(sum(cost) / sum(qty)) end
    from store_moves where item_id = p_item and kind = 'in' and cost is not null and cost > 0;
$$;
revoke all on function public.store_avg_price(bigint) from public, anon, authenticated;

create or replace function public.workshop_store_items()
returns table (id bigint, name text, unit text, kind text, on_hand numeric, avg_price numeric)
language sql stable security definer
set search_path = public
as $$
  select i.id, i.name, i.unit, i.kind, store_on_hand(i.id), store_avg_price(i.id)
    from store_items i where i.active and public.is_workshop()
   order by i.sort, i.name;
$$;

create or replace function public.workshop_save(
  p_vehicle bigint, p_kind text, p_work text,
  p_parts jsonb default '[]'::jsonb, p_labor numeric default 0,
  p_shop text default '', p_receipt text default '', p_photo text default null,
  p_odometer int default null, p_next_km int default null,
  p_date date default null, p_repair bigint default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  today date := (now() at time zone 'Asia/Baghdad')::date;
  d date := coalesce(p_date, today);
  e jsonb; n int := 0; pc numeric := 0; q numeric; pr numeric; nm text;
  odo int; rid bigint; it store_items; have numeric; mv bigint; x jsonb;
begin
  if not public.is_workshop() then return jsonb_build_object('status', 'forbidden'); end if;
  if not exists (select 1 from vehicles where id = p_vehicle) then return jsonb_build_object('status', 'not_found'); end if;
  if p_kind is null or p_kind not in ('repair', 'service', 'oil', 'tires', 'electric', 'body', 'other')
     or length(btrim(coalesce(p_work, ''))) not between 2 and 500
     or coalesce(p_labor, 0) < 0 or coalesce(p_labor, 0) > 1000000000
     or length(coalesce(p_shop, '')) > 80 or length(coalesce(p_receipt, '')) > 40
     or d > today or (d < today - 60 and not public.is_admin())
     or (p_odometer is not null and p_odometer not between 0 and 5000000)
     or (p_next_km is not null and p_next_km not between 0 and 5000000)
     or (p_photo is not null and (length(p_photo) > 200 or p_photo !~ ('^' || p_vehicle || '/')))
     or jsonb_typeof(coalesce(p_parts, '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p_parts, '[]'::jsonb)) > 40 then
    return jsonb_build_object('status', 'invalid');
  end if;

  for e in select * from jsonb_array_elements(coalesce(p_parts, '[]'::jsonb)) loop
    nm := btrim(coalesce(e ->> 'name', ''));
    begin
      q := (e ->> 'qty')::numeric; pr := coalesce((e ->> 'price')::numeric, 0);
    exception when others then return jsonb_build_object('status', 'invalid');
    end;
    if length(nm) not between 1 and 80 or q is null or q <= 0 or q > 10000 or pr < 0 or pr > 1000000000 then
      return jsonb_build_object('status', 'invalid');
    end if;
    pc := pc + round(q * pr);
    -- پارچەی مەخزەن: پێش تۆمارکردن دەپشکنرێت کە بەس هەیە
    if e ? 'item' and e ->> 'item' is not null then
      select * into it from store_items where id = (e ->> 'item')::bigint and active;
      if not found then return jsonb_build_object('status', 'not_found'); end if;
      perform pg_advisory_xact_lock(hashtext('store_item'), it.id::int);
      -- هەموو ڕیزەکانی هەمان کەرەستە پێکەوە
      have := store_on_hand(it.id)
            + coalesce((select sum(s.qty) from store_moves s join vehicle_repair_parts p on p.move_id = s.id
                         where p.repair_id = p_repair and s.item_id = it.id), 0);
      if have < (select sum(round((y ->> 'qty')::numeric, 1)) from jsonb_array_elements(p_parts) y
                  where y ->> 'item' = it.id::text) then
        return jsonb_build_object('status', 'short', 'item', it.name, 'on_hand', store_on_hand(it.id));
      end if;
    end if;
  end loop;

  odo := coalesce(p_odometer, vehicle_odometer(p_vehicle));

  if p_repair is not null then
    update vehicle_repairs set
        status = 'done', kind = p_kind, work = btrim(p_work), shop = nullif(btrim(coalesce(p_shop, '')), ''),
        receipt_no = nullif(btrim(coalesce(p_receipt, '')), ''), labor = round(coalesce(p_labor, 0)),
        parts_cost = pc, cost = pc + round(coalesce(p_labor, 0)), odometer = odo, next_km = p_next_km,
        photo = coalesce(p_photo, photo), work_date = d, done_by_name = public.my_name()
     where id = p_repair and vehicle_id = p_vehicle and status = 'open'
     returning id into rid;
    if rid is null then return jsonb_build_object('status', 'not_found'); end if;
  else
    insert into vehicle_repairs (vehicle_id, work_date, description, status, kind, work, shop, receipt_no,
                                 labor, parts_cost, cost, odometer, next_km, photo, done_by_name)
    values (p_vehicle, d, btrim(p_work), 'done', p_kind, btrim(p_work), nullif(btrim(coalesce(p_shop, '')), ''),
            nullif(btrim(coalesce(p_receipt, '')), ''), round(coalesce(p_labor, 0)), pc, pc + round(coalesce(p_labor, 0)),
            odo, p_next_km, p_photo, public.my_name())
    returning id into rid;
  end if;

  delete from store_moves where id in (select move_id from vehicle_repair_parts where repair_id = rid);
  delete from vehicle_repair_parts where repair_id = rid;
  for x in select * from jsonb_array_elements(coalesce(p_parts, '[]'::jsonb)) loop
    mv := null;
    if x ? 'item' and x ->> 'item' is not null then
      insert into store_moves (item_id, kind, qty, vehicle_id, odometer, cost, note, by_name)
      values ((x ->> 'item')::bigint, 'out', round((x ->> 'qty')::numeric, 1), p_vehicle, odo,
              nullif(round((x ->> 'qty')::numeric * coalesce((x ->> 'price')::numeric, 0)), 0),
              left('وەرشە: ' || btrim(p_work), 200), public.my_name())
      returning id into mv;
    end if;
    insert into vehicle_repair_parts (repair_id, name, qty, unit_price, item_id, move_id)
    values (rid, btrim(x ->> 'name'), (x ->> 'qty')::numeric, coalesce((x ->> 'price')::numeric, 0),
            (x ->> 'item')::bigint, mv);
  end loop;

  return jsonb_build_object('status', 'ok', 'id', rid, 'cost', pc + round(coalesce(p_labor, 0)), 'odometer', odo);
end;
$$;

create or replace function public.workshop_delete(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare ok boolean;
begin
  if not public.is_workshop() then return 'forbidden'; end if;
  select true into ok from vehicle_repairs
   where id = p_id and (public.is_admin() or (created_by = auth.uid() and created_at > now() - interval '3 days'));
  if ok is null then return 'not_found'; end if;
  -- پارچەکانی مەخزەن دەگەڕێنەوە بۆ مەخزەن
  delete from store_moves where id in (select move_id from vehicle_repair_parts where repair_id = p_id);
  delete from vehicle_repairs where id = p_id;
  return 'ok';
end;
$$;

-- پارچەکان لەگەڵ ئاماژە بۆ مەخزەن
create or replace function public.workshop_history(p_vehicle bigint default null, p_limit int default 200)
returns table (id bigint, vehicle_id bigint, vehicle text, work_date date, status text, kind text,
               problem text, work text, shop text, receipt_no text, labor numeric, parts_cost numeric, cost numeric,
               odometer int, next_km int, photo text, reported_by text, done_by text, created_at timestamptz,
               parts jsonb, mine boolean)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name, r.work_date, r.status, r.kind, r.description, r.work, r.shop, r.receipt_no,
         r.labor, r.parts_cost, r.cost, r.odometer, r.next_km, r.photo, r.created_by_name,
         r.done_by_name, r.created_at,
         coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'qty', p.qty, 'price', p.unit_price,
                                                       'store', p.item_id is not null) order by p.id)
                     from vehicle_repair_parts p where p.repair_id = r.id), '[]'::jsonb),
         r.created_by = auth.uid() and r.created_at > now() - interval '3 days'
    from vehicle_repairs r
    join vehicles v on v.id = r.vehicle_id
   where public.is_workshop() and (p_vehicle is null or r.vehicle_id = p_vehicle)
   order by (r.status = 'open') desc, r.work_date desc, r.id desc
   limit least(greatest(coalesce(p_limit, 200), 1), 1000);
$$;

-- ── ٢) تێچووی گاز ──
-- لیتر و تێچووی گازی ئۆتۆمبێلێک لە ماوەیەکدا (بە نرخی ناوەندی هەر جۆرە گازێک)
create or replace function public.vehicle_fuel(p_vehicle bigint, p_from date, p_to date)
returns table (liters numeric, cost numeric, km numeric)
language sql stable security definer
set search_path = public
as $$
  select coalesce(sum(m.qty), 0),
         coalesce(sum(m.qty * coalesce(store_avg_price(m.item_id), 0)), 0),
         (select coalesce(sum(k.km), 0) from vehicle_km k where k.vehicle_id = p_vehicle and k.day between p_from and p_to)
    from store_moves m join store_items i on i.id = m.item_id and i.kind = 'fuel'
   where m.vehicle_id = p_vehicle and m.kind = 'out' and m.work_date between p_from and p_to;
$$;
revoke all on function public.vehicle_fuel(bigint, date, date) from public, anon, authenticated;

drop function if exists public.workshop_vehicles();
create function public.workshop_vehicles()
returns table (id bigint, name text, plate text, kind text, active boolean, driver text, odometer int,
               open_count int, count_year int, cost_month numeric, cost_year numeric,
               last_date date, last_title text, oil_next_km int,
               fuel_month numeric, fuel_cost_month numeric, km_month numeric)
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
         f.liters, round(f.cost), f.km
    from vehicles v
    cross join d
    left join workers w on w.id = v.driver_id
    left join lateral (select r.work_date, coalesce(nullif(r.work, ''), r.description) title from vehicle_repairs r
                        where r.vehicle_id = v.id and r.status = 'done'
                        order by r.work_date desc, r.id desc limit 1) l on true
    left join lateral vehicle_fuel(v.id, date_trunc('month', d.t)::date, d.t) f on true
   where public.is_workshop() and (v.active or exists (select 1 from vehicle_repairs r where r.vehicle_id = v.id))
   order by v.active desc, v.name;
$$;

drop function if exists public.workshop_summary(date, date);
create function public.workshop_summary(p_from date, p_to date)
returns table (vehicle_id bigint, vehicle text, plate text, repairs int, parts numeric, labor numeric, total numeric,
               fuel_liters numeric, fuel_cost numeric, km numeric)
language sql stable security definer
set search_path = public
as $$
  select v.id, v.name, v.plate, coalesce(r.n, 0), coalesce(r.parts, 0), coalesce(r.labor, 0), coalesce(r.total, 0),
         f.liters, round(f.cost), f.km
    from vehicles v
    left join lateral (select count(*)::int n, sum(x.parts_cost) parts, sum(x.labor) labor, sum(x.cost) total
                         from vehicle_repairs x
                        where x.vehicle_id = v.id and x.status = 'done' and x.work_date between p_from and p_to) r on true
    left join lateral vehicle_fuel(v.id, p_from, p_to) f on true
   where public.is_workshop() and (coalesce(r.n, 0) > 0 or f.liters > 0)
   order by coalesce(r.total, 0) + f.cost desc;
$$;

-- نرخی لیتر لە لیستی مەخزەندا
drop function if exists public.store_stock();
create function public.store_stock()
returns table (item_id bigint, name text, unit text, kind text, min_qty numeric, active boolean,
               in_qty numeric, out_qty numeric, on_hand numeric, month_out numeric, last_at timestamptz, avg_price numeric)
language sql stable security definer
set search_path = public
as $$
  select i.id, i.name, i.unit, i.kind, i.min_qty, i.active,
         coalesce(sum(m.qty) filter (where m.kind = 'in'), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'), 0),
         coalesce(sum(case m.kind when 'out' then -m.qty else m.qty end), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'
                    and m.work_date >= date_trunc('month', now() at time zone 'Asia/Baghdad')::date), 0),
         max(m.at), store_avg_price(i.id)
    from store_items i
    left join store_moves m on m.item_id = i.id
   where public.is_store_keeper()
   group by i.id
   order by i.active desc, i.sort, i.name;
$$;

-- ── ٣) ئاگادارکردنەوەی وەرشە ──
alter table public.push_state add column if not exists workshop jsonb;

create or replace function public.save_push_token(p_token text, p_platform text default 'android', p_off text[] default '{}')
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not (public.is_admin() or public.is_workshop()) then return 'forbidden'; end if;
  if coalesce(length(p_token), 0) < 20 or length(p_token) > 4096 then return 'invalid'; end if;
  insert into public.push_tokens (token, user_id, platform, off_groups, updated_at)
  values (p_token, auth.uid(), coalesce(p_platform, 'android'), coalesce(p_off, '{}'), now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform,
        off_groups = excluded.off_groups, updated_at = now();
  return 'ok';
end;
$$;

create or replace function public.push_ready()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select (public.is_admin() or public.is_workshop())
     and coalesce((select fcm_ok and last_run > now() - interval '10 minutes' from public.push_state where id = 1), false);
$$;

-- کێشە کراوەکان و ئەو ئۆتۆمبێلانەی گۆڕینی زەیتیان نزیکە (≤ ٥٠٠ کم) — تەنها بۆ فەنکشنی سێرڤەر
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
             where x.odo is not null and x.nxt is not null and x.nxt - x.odo <= 500), '[]'::jsonb));
$$;
revoke all on function public.workshop_alerts_data() from public, anon, authenticated;
grant execute on function public.workshop_alerts_data() to service_role;
grant select (id, role, workshop) on public.profiles to service_role;

-- ── ٤) هەڵەکانی ئەپ ──
create table if not exists public.app_errors (
  id       bigserial primary key,
  at       timestamptz not null default now(),
  last_at  timestamptz not null default now(),
  count    int not null default 1,
  user_id  uuid,
  who      text,
  role     text,
  platform text,
  version  text,
  message  text not null,
  stack    text
);
create index if not exists app_errors_at_idx on public.app_errors (last_at desc);
alter table public.app_errors enable row level security;
revoke all on public.app_errors from anon, authenticated;

-- ئەپ هەڵەیەک دەنێرێت: هەمان هەڵە لە ٢٤ کاتژمێردا تەنها ژمارەکەی زیاد دەبێت؛ لانیزۆر ٣٠ لە ڕۆژێکدا بۆ هەر کەسێک
create or replace function public.log_app_error(p_message text, p_stack text default null,
                                                p_platform text default null, p_version text default null)
returns void
language plpgsql security definer
set search_path = public
as $$
declare msg text := left(btrim(coalesce(p_message, '')), 500); u uuid := auth.uid();
begin
  if u is null or msg = '' then return; end if;
  update app_errors set count = count + 1, last_at = now()
   where user_id = u and message = msg and last_at > now() - interval '24 hours';
  if found then return; end if;
  if (select count(*) from app_errors where user_id = u and at > now() - interval '24 hours') >= 30 then return; end if;
  insert into app_errors (user_id, who, role, platform, version, message, stack)
  values (u, public.my_name(), (select role from profiles where id = u), left(p_platform, 30), left(p_version, 30),
          msg, left(p_stack, 4000));
  delete from app_errors where last_at < now() - interval '60 days';
end;
$$;

create or replace function public.app_errors_list(p_limit int default 200)
returns table (id bigint, at timestamptz, last_at timestamptz, count int, who text, role text, platform text,
               version text, message text, stack text)
language sql stable security definer
set search_path = public
as $$
  select e.id, e.at, e.last_at, e.count, e.who, e.role, e.platform, e.version, e.message, e.stack
    from app_errors e where public.is_admin()
   order by e.last_at desc limit least(greatest(coalesce(p_limit, 200), 1), 1000);
$$;

create or replace function public.app_errors_clear()
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  delete from app_errors where true;
  return 'ok';
end;
$$;

do $$
declare f text;
begin
  foreach f in array array['workshop_store_items()', 'workshop_vehicles()', 'workshop_history(bigint, integer)',
    'workshop_save(bigint, text, text, jsonb, numeric, text, text, text, integer, integer, date, bigint)',
    'workshop_delete(bigint)', 'workshop_summary(date, date)', 'store_stock()',
    'save_push_token(text, text, text[])', 'push_ready()',
    'log_app_error(text, text, text, text)', 'app_errors_list(integer)', 'app_errors_clear()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
