-- ⛽ گاز تەنها بە QR ـی ئۆتۆمبێل دەدرێت.
-- QR ـی کرێکار (KW) تەنها بۆ کەرەستەی مەخزەن و مووچەیە. QR ـی ئۆتۆمبێل (KV) لای شۆفێرەکەیە.
create or replace function public.store_issue(p_item bigint, p_qty numeric, p_worker bigint default null,
  p_vehicle bigint default null, p_note text default '', p_replace bigint default null, p_reason text default null,
  p_scanned boolean default null)
 returns jsonb
 language plpgsql
 security definer
 set search_path to 'public'
as $function$
declare it store_items; old store_moves; have numeric; eq bigint; odo int; mv bigint;
        q numeric := round(coalesce(p_qty, 0), 1);
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if q <= 0 or q > 100000 or (p_worker is null) = (p_vehicle is null) then
    return jsonb_build_object('status', 'invalid');
  end if;
  if p_replace is not null and coalesce(p_reason, '') not in ('broken', 'lost', 'worn', 'other') then
    return jsonb_build_object('status', 'invalid');
  end if;
  select * into it from store_items where id = p_item and active;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  -- ⛽ گاز تەنها بە QR ـی ئۆتۆمبێل (لای شۆفێرەکەیە)؛ باجی کرێکار، تەنانەت هی شۆفێریش، قبوڵ ناکرێت
  if it.kind = 'fuel' and p_vehicle is null then return jsonb_build_object('status', 'vehicle_only'); end if;
  if p_worker is not null and not exists (select 1 from workers where id = p_worker and active) then
    return jsonb_build_object('status', 'not_found');
  end if;
  if p_vehicle is not null and not exists (select 1 from vehicles where id = p_vehicle and active) then
    return jsonb_build_object('status', 'not_found');
  end if;
  perform pg_advisory_xact_lock(hashtext('store_item'), p_item::int);

  if p_replace is not null then
    select * into old from store_moves m
     where m.id = p_replace and m.kind = 'out' and m.item_id = p_item
       and m.worker_id is not distinct from p_worker and m.vehicle_id is not distinct from p_vehicle
     for update;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    if old.closed_reason is not null
       or exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || old.id) then
      return jsonb_build_object('status', 'closed');
    end if;
  end if;

  have := store_on_hand(p_item);
  if have < q then return jsonb_build_object('status', 'short', 'on_hand', have); end if;

  if p_worker is not null and it.kind = 'item' then
    if q <> trunc(q) or q > 100 then return jsonb_build_object('status', 'whole'); end if;
    insert into worker_equipment (worker_id, item, qty, note, created_by)
    values (p_worker, it.name, q::int,
            left(btrim(coalesce(p_note, '') || case when p_replace is not null
                   then ' (لە جیاتی کۆنەکە: ' || store_reason_label(p_reason) || ')' else '' end), 200),
            public.my_name())
    returning id into eq;
  end if;
  if p_vehicle is not null then
    perform vehicle_km_refresh();
    odo := vehicle_odometer(p_vehicle);
  end if;
  insert into store_moves (item_id, kind, qty, worker_id, vehicle_id, equipment_id, odometer, note, by_name,
                           replaces, replace_reason, scanned)
  values (p_item, 'out', q, p_worker, p_vehicle, eq, odo, left(btrim(coalesce(p_note, '')), 200), public.my_name(),
          p_replace, case when p_replace is not null then p_reason end, p_scanned)
  returning id into mv;

  if p_replace is not null then
    update store_moves set closed_reason = p_reason, closed_at = now() where id = old.id;
    if old.equipment_id is not null then
      update worker_equipment
         set returned_on = greatest(given_on, (now() at time zone 'Asia/Baghdad')::date),
             note = left(btrim(coalesce(note, '') || ' • ' || store_reason_label(p_reason) || '، گۆڕدرایەوە'), 200)
       where id = old.equipment_id and returned_on is null;
    end if;
  end if;
  return jsonb_build_object('status', 'ok', 'on_hand', have - q, 'odometer', odo, 'replaced', p_replace is not null);
end;
$function$;

-- مەخزەندار دوای سکانی ئۆتۆمبێل ناوی شۆفێری ئەمڕۆ دەبینێت (پەیامی پشتڕاستکردنەوە بۆ ئەو دەچێت)
create or replace function public.store_lookup(p_code text)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; r record;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := public.badge_worker(substring(c from '[0-9]+$')::bigint);
    select w.id, w.name, w.job, w.title, w.team, w.active, w.photo into r from workers w where w.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team);
  elsif c ~ '^KV[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select v.id, v.name, v.plate, v.active into r from vehicles v where v.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'vehicle',
                              'id', r.id, 'name', r.name, 'plate', r.plate,
                              'driver', (select w.name from workers w where w.id = public.receipt_vehicle_driver(r.id)));
  end if;
  return jsonb_build_object('status', 'unknown');
end;
$$;

-- گازی بە QR ـی ئۆتۆمبێل دراو worker_id ی نییە: شۆفێری ئەو ڕۆژە لە confirm_worker دایە
-- (receipt_store_trg کاتی دان دایدەنێت: گۆڕینی پەسەندکراوی ئەمڕۆ، ئەگەرنا شۆفێری ئۆتۆمبێلەکە).
-- بەبێ ئەمە «گاز بەپێی شۆفێر» و ناوی وەرگر لە مێژووی ئۆتۆمبێلدا بەتاڵ دەبوون.
create or replace function public.fuel_report(p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := least(p_from, p_to);
  t date := greatest(p_from, p_to);
  len int := greatest(p_to, p_from) - least(p_from, p_to) + 1;
  pf date; pt date;
  mo int;
  res jsonb;
begin
  if not (public.is_store_keeper() or public.is_workshop()) then return jsonb_build_object('status', 'forbidden'); end if;
  -- ماوەی پێشوو: مانگ/ساڵی تەواو ← هەمان شێوە، ئەگەرنا هەمان ژمارەی ڕۆژ
  if f = date_trunc('month', f)::date and t = (date_trunc('month', f) + interval '1 month - 1 day')::date then
    pf := (f - interval '1 month')::date; pt := f - 1;
  elsif f = date_trunc('year', f)::date and t = (date_trunc('year', f) + interval '1 year - 1 day')::date then
    pf := (f - interval '1 year')::date; pt := f - 1;
  else
    pf := f - len; pt := f - 1;
  end if;
  mo := ((extract(year from t) - extract(year from f)) * 12 + extract(month from t) - extract(month from f) + 1)::int;

  with fm as (
    select m.id, m.work_date d, m.qty, m.vehicle_id, coalesce(m.worker_id, m.confirm_worker) worker_id, m.at,
           coalesce(m.cost, m.qty * coalesce(store_avg_price(m.item_id), 0)) cost
      from store_moves m join store_items i on i.id = m.item_id and i.kind = 'fuel'
     where m.kind = 'out' and m.work_date between pf and t
  ), cur as (select * from fm where d between f and t),
  pre as (select * from fm where d between pf and pt),
  veh as (
    select v.id, v.name, v.plate, w.name driver, v.fuel_quota quota,
           coalesce(sum(c.qty), 0) liters, count(c.id)::int fills, round(coalesce(sum(c.cost), 0)) cost,
           (select coalesce(sum(k.km), 0) from vehicle_km k where k.vehicle_id = v.id and k.day between f and t) km,
           max(c.at) last_at
      from vehicles v
      left join workers w on w.id = v.driver_id
      left join cur c on c.vehicle_id = v.id
     where v.active or c.id is not null
     group by v.id, w.name
  ), drv as (
    select w.id, w.name, sum(c.qty) liters, count(*)::int fills,
           jsonb_agg(distinct v.name) filter (where v.name is not null) vehicles
      from cur c join workers w on w.id = c.worker_id
      left join vehicles v on v.id = c.vehicle_id
     group by w.id
  )
  select jsonb_build_object(
    'status', 'ok', 'from', f, 'to', t, 'prev_from', pf, 'prev_to', pt, 'months', mo,
    'totals', (select jsonb_build_object('liters', coalesce(sum(qty), 0), 'cost', round(coalesce(sum(cost), 0)),
                                         'fills', count(*), 'vehicles', count(distinct vehicle_id)) from cur),
    'prev', (select jsonb_build_object('liters', coalesce(sum(qty), 0), 'cost', round(coalesce(sum(cost), 0)),
                                       'fills', count(*)) from pre),
    'km', (select coalesce(sum(km), 0) from veh),
    'series', coalesce((select jsonb_agg(jsonb_build_object('d', d, 'liters', l, 'cost', c) order by d)
                          from (select case when t - f > 62 then date_trunc('month', d)::date else d end d,
                                       sum(qty) l, round(sum(cost)) c
                                  from cur group by 1) s), '[]'::jsonb),
    'vehicles', coalesce((select jsonb_agg(to_jsonb(x) order by x.liters desc,
                                   case when x.name ~ '^[0-9]+$' then lpad(x.name, 12, '0') else x.name end)
                            from veh x), '[]'::jsonb),
    'drivers', coalesce((select jsonb_agg(to_jsonb(x) order by x.liters desc) from drv x), '[]'::jsonb)
  ) into res;
  return res;
end;
$$;

create or replace function public.vehicle_fuel_history(p_vehicle bigint, p_limit int default 60)
returns table (id bigint, work_date date, qty numeric, odometer int, worker_name text, by_name text, note text)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.work_date, m.qty, m.odometer, w.name::text, m.by_name::text, m.note::text
    from store_moves m
    join store_items i on i.id = m.item_id and i.kind = 'fuel'
    left join workers w on w.id = coalesce(m.worker_id, m.confirm_worker)
   where public.can_vehicle(p_vehicle)
     and m.vehicle_id = p_vehicle and m.kind = 'out'
   order by m.work_date desc, m.id desc
   limit least(greatest(coalesce(p_limit, 60), 1), 200);
$$;

revoke all on function public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text, boolean) from public, anon;
grant execute on function public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text, boolean) to authenticated;
revoke all on function public.store_lookup(text) from public, anon;
grant execute on function public.store_lookup(text) to authenticated;
revoke all on function public.fuel_report(date, date) from public, anon;
grant execute on function public.fuel_report(date, date) to authenticated;
revoke all on function public.vehicle_fuel_history(bigint, int) from public, anon;
grant execute on function public.vehicle_fuel_history(bigint, int) to authenticated;
