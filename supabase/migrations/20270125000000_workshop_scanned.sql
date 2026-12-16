-- وەرشە: تۆمارکردنی ئەوەی ئۆتۆمبێلەکە بە QR سکان کرا یان لە لیستەوە هەڵبژێردرا (بێ سکان)
alter table public.vehicle_repairs add column if not exists scanned boolean;
comment on column public.vehicle_repairs.scanned is 'true = ستیکەری ئۆتۆمبێل سکان کرا، false = لە لیستەوە، null = کۆن';

drop function if exists public.workshop_save(bigint, text, text, jsonb, numeric, text, text, text, integer, integer, date, bigint);
create or replace function public.workshop_save(
  p_vehicle bigint, p_kind text, p_work text,
  p_parts jsonb default '[]'::jsonb, p_labor numeric default 0,
  p_shop text default '', p_receipt text default '', p_photo text default null,
  p_odometer int default null, p_next_km int default null,
  p_date date default null, p_repair bigint default null, p_scanned boolean default null)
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
  if p_kind is null or p_kind not in ('repair', 'service', 'oil', 'tires', 'battery', 'electric', 'body', 'other')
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

  update vehicle_repairs set scanned = p_scanned where id = rid;
  return jsonb_build_object('status', 'ok', 'id', rid, 'cost', pc + round(coalesce(p_labor, 0)), 'odometer', odo);
end;
$$;

revoke all on function public.workshop_save(bigint, text, text, jsonb, numeric, text, text, text, integer, integer, date, bigint, boolean) from public, anon;
grant execute on function public.workshop_save(bigint, text, text, jsonb, numeric, text, text, text, integer, integer, date, bigint, boolean) to authenticated;

drop function if exists public.workshop_history(bigint, int);
create function public.workshop_history(p_vehicle bigint default null, p_limit int default 200)
returns table (id bigint, vehicle_id bigint, vehicle text, work_date date, status text, kind text,
               problem text, work text, shop text, receipt_no text, labor numeric, parts_cost numeric, cost numeric,
               odometer int, next_km int, photo text, reported_by text, done_by text, created_at timestamptz,
               parts jsonb, mine boolean, scanned boolean)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name, r.work_date, r.status, r.kind, r.description, r.work, r.shop, r.receipt_no,
         r.labor, r.parts_cost, r.cost, r.odometer, r.next_km, r.photo, r.created_by_name,
         r.done_by_name, r.created_at,
         coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'qty', p.qty, 'price', p.unit_price,
                                                       'store', p.item_id is not null) order by p.id)
                     from vehicle_repair_parts p where p.repair_id = r.id), '[]'::jsonb),
         r.created_by = auth.uid() and r.created_at > now() - interval '3 days',
         r.scanned
    from vehicle_repairs r
    join vehicles v on v.id = r.vehicle_id
   where public.is_workshop() and (p_vehicle is null or r.vehicle_id = p_vehicle)
   order by (r.status = 'open') desc, r.work_date desc, r.id desc
   limit least(greatest(coalesce(p_limit, 200), 1), 1000);
$$;
revoke all on function public.workshop_history(bigint, int) from public, anon;
grant execute on function public.workshop_history(bigint, int) to authenticated;
