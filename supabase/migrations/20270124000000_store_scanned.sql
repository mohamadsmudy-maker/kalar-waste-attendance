-- دانی کەرەستە: تۆمارکردنی ئەوەی وەرگر بە QR ناسرایەوە یان بە گەڕانی ناو (بێ سکان)
alter table public.store_moves add column if not exists scanned boolean;
comment on column public.store_moves.scanned is 'true = وەرگر بە QR سکان کرا، false = بە ناو هەڵبژێردرا، null = کۆن / نەزانراو';

drop function if exists public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text);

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

revoke all on function public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text, boolean) from public, anon;
grant execute on function public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text, boolean) to authenticated;

drop function if exists public.store_history(bigint, bigint, bigint, integer);
create function public.store_history(p_item bigint default null, p_worker bigint default null,
  p_vehicle bigint default null, p_limit integer default 100)
 returns table(id bigint, at timestamptz, kind text, item text, unit text, qty numeric, worker_id bigint, worker text,
               vehicle_id bigint, vehicle text, odometer integer, cost numeric, note text, by_name text,
               returned boolean, closed text, replaced text, scanned boolean)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select m.id, m.at, m.kind, i.name, i.unit, m.qty, m.worker_id, w.name, m.vehicle_id,
         v.name || coalesce(' (' || v.plate || ')', ''), m.odometer, m.cost,
         case when m.note like 'move:%' then '' else m.note end, m.by_name,
         m.kind = 'out' and exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id),
         m.closed_reason, m.replace_reason, m.scanned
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
$function$;

revoke all on function public.store_history(bigint, bigint, bigint, integer) from public, anon;
grant execute on function public.store_history(bigint, bigint, bigint, integer) to authenticated;
