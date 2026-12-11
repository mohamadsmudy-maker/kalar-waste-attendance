-- 🔁 گۆڕینەوەی کەرەستە: کاتێک کەرەستەیەک دەدرێت، مەخزەندار دەبینێت دوایین جار کەی هەمان شتی بەو کەسە/ئۆتۆمبێلە داوە.
--    ئەگەر کۆنەکە شکاوە، ون بووە یان بەکەڵک نەماوە ← کۆنەکە دادەخرێت (ناگەڕێتەوە ناو مەخزەن) و تازەکە دەدرێت.
--   • store_moves.closed_reason/closed_at: کۆنەکە بۆچی داخرا
--   • store_moves.replaces/replace_reason: تازەکە لە جیاتی کامیان درا
--   • store_last_given(): دوایین جارەکانی دانی هەمان کەرەستە بە هەمان وەرگر
--   • store_issue(..., p_replace, p_reason)
--   • store_return: کەرەستەی داخراو ناگەڕێتەوە
--   • store_history: ستوونی closed

alter table public.store_moves add column if not exists closed_reason text
  check (closed_reason is null or closed_reason in ('broken', 'lost', 'worn', 'other'));
alter table public.store_moves add column if not exists closed_at timestamptz;
alter table public.store_moves add column if not exists replaces bigint references public.store_moves(id) on delete set null;
alter table public.store_moves add column if not exists replace_reason text
  check (replace_reason is null or replace_reason in ('broken', 'lost', 'worn', 'other'));

create or replace function public.store_reason_label(p text)
returns text
language sql immutable
set search_path = public
as $$
  select case p when 'broken' then 'شکاوە' when 'lost' then 'ون بووە' when 'worn' then 'بەکەڵک نەماوە'
                when 'other' then 'هۆکاری تر' else '' end;
$$;

-- ── دوایین جارەکانی دانی ئەم کەرەستەیە بەم وەرگرە ──
create or replace function public.store_last_given(p_item bigint, p_worker bigint default null, p_vehicle bigint default null)
returns table (id bigint, at timestamptz, work_date date, qty numeric, state text, by_name text, note text, days int)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.at, m.work_date, m.qty,
         case when m.closed_reason is not null then m.closed_reason
              when exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id) then 'returned'
              else 'open' end,
         m.by_name,
         case when m.note like 'move:%' then '' else m.note end,
         ((now() at time zone 'Asia/Baghdad')::date - m.work_date)::int
    from store_moves m
   where public.is_store_keeper()
     and m.kind = 'out' and m.item_id = p_item
     and ((p_worker is not null and m.worker_id = p_worker) or (p_vehicle is not null and m.vehicle_id = p_vehicle))
   order by m.at desc
   limit 10;
$$;
revoke all on function public.store_last_given(bigint, bigint, bigint) from public, anon;
grant execute on function public.store_last_given(bigint, bigint, bigint) to authenticated;

-- ── دان (لەگەڵ گۆڕینەوەی کۆنەکە) ──
drop function if exists public.store_issue(bigint, numeric, bigint, bigint, text);
create or replace function public.store_issue(p_item bigint, p_qty numeric, p_worker bigint default null,
                                              p_vehicle bigint default null, p_note text default '',
                                              p_replace bigint default null, p_reason text default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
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
  -- قفڵ: دوو مۆبایل هەمان کاتدا هەمان کەرەستە نەدەن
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
                           replaces, replace_reason)
  values (p_item, 'out', q, p_worker, p_vehicle, eq, odo, left(btrim(coalesce(p_note, '')), 200), public.my_name(),
          p_replace, case when p_replace is not null then p_reason end)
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
$$;
revoke all on function public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text) from public, anon;
grant execute on function public.store_issue(bigint, numeric, bigint, bigint, text, bigint, text) to authenticated;

-- ── گەڕانەوە: کەرەستەی داخراو (شکاو/ون) ناگەڕێتەوە ──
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
  if m.closed_reason is not null then return 'closed'; end if;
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

-- ── مێژوو: + closed (هۆکاری داخستنی کۆنەکە) و replaced (ئەمە لە جیاتی کۆنێک درا) ──
drop function if exists public.store_history(bigint, bigint, bigint, int);
create function public.store_history(p_item bigint default null, p_worker bigint default null,
                                     p_vehicle bigint default null, p_limit int default 100)
returns table (id bigint, at timestamptz, kind text, item text, unit text, qty numeric, worker_id bigint,
               worker text, vehicle_id bigint, vehicle text, odometer int, cost numeric, note text, by_name text,
               returned boolean, closed text, replaced text)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.at, m.kind, i.name, i.unit, m.qty, m.worker_id, w.name, m.vehicle_id,
         v.name || coalesce(' (' || v.plate || ')', ''), m.odometer, m.cost,
         case when m.note like 'move:%' then '' else m.note end, m.by_name,
         m.kind = 'out' and exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id),
         m.closed_reason, m.replace_reason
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
revoke all on function public.store_history(bigint, bigint, bigint, int) from public, anon;
grant execute on function public.store_history(bigint, bigint, bigint, int) to authenticated;

-- ── ڕاپۆرت: ژمارەی گۆڕینەوەکان (شکاو / ون / بەکەڵک نەماو) ──
create or replace function public.store_report(p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := least(p_from, p_to);
  t date := greatest(p_from, p_to);
  days int;
  bucket text;
  pf date;
  pt date;
  res jsonb;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if f is null or t is null then return jsonb_build_object('status', 'invalid'); end if;
  if t - f > 400 then f := t - 400; end if;
  days := t - f + 1;
  bucket := case when days <= 31 then 'day' when days <= 120 then 'week' else 'month' end;
  pt := f - 1;
  pf := f - days;
  -- مانگ یان ساڵی تەواو ← هەمان مانگ/ساڵی پێشوو (نەک هەمان ژمارەی ڕۆژ)
  if extract(day from f) = 1 and t = (date_trunc('month', t) + interval '1 month - 1 day')::date then
    pf := (f - case when days > 300 then interval '1 year' else make_interval(months => ((extract(year from t) - extract(year from f)) * 12 + extract(month from t) - extract(month from f) + 1)::int) end)::date;
  end if;

  with price as (
    select i.id, store_avg_price(i.id) p from store_items i
  ), mv as (
    -- هەموو جوڵەکانی ماوەکە بە بەهاکەیان
    select m.*, i.name item, i.unit, i.kind item_kind,
           coalesce(m.cost, round(m.qty * pr.p))::numeric val,
           m.note like 'وەرشە:%' workshop
      from store_moves m
      join store_items i on i.id = m.item_id
      join price pr on pr.id = m.item_id
     where m.work_date between f and t
  ), outs as (
    select * from mv where kind = 'out'
  ), prev as (
    select coalesce(sum(coalesce(m.cost, round(m.qty * pr.p))), 0) val,
           coalesce(sum(m.qty) filter (where i.kind = 'fuel'), 0) fuel,
           coalesce(sum(m.qty) filter (where i.kind <> 'fuel'), 0) items,
           count(*) n
      from store_moves m
      join store_items i on i.id = m.item_id
      join price pr on pr.id = m.item_id
     where m.kind = 'out' and m.work_date between pf and pt
  ), drv as (
    -- شۆفێری ئەو ڕۆژە (لە کیلۆمەترەوە)، ئەگەر نا شۆفێری ئێستای ئۆتۆمبێلەکە
    select o.*, coalesce(k.driver_id, v.driver_id) driver_id
      from outs o
      join vehicles v on v.id = o.vehicle_id
      left join vehicle_km k on k.vehicle_id = o.vehicle_id and k.day = o.work_date
  )
  select jsonb_build_object(
    'status', 'ok',
    'from', f, 'to', t, 'bucket', bucket, 'days', days,
    'totals', (
      select jsonb_build_object(
        'value', coalesce(sum(val), 0),
        'moves', count(*),
        'fuel', coalesce(sum(qty) filter (where item_kind = 'fuel'), 0),
        'items', coalesce(sum(qty) filter (where item_kind <> 'fuel'), 0),
        'people', count(distinct worker_id),
        'vehicles', count(distinct vehicle_id),
        'workshop', coalesce(sum(val) filter (where workshop), 0),
        'received', coalesce((select sum(cost) from mv where kind = 'in'), 0),
        'returned', coalesce((select sum(qty) from mv where kind = 'return'), 0),
        'replaced', count(*) filter (where replaces is not null))
        from outs),
    'prev', (select jsonb_build_object('value', val, 'fuel', fuel, 'items', items, 'moves', n, 'from', pf, 'to', pt) from prev),
    'items', coalesce((
      select jsonb_agg(x order by x.sort, x.name) from (
        select i.id, i.name, i.unit, i.kind, i.sort,
               coalesce(sum(m.qty) filter (where m.kind = 'out'), 0) given,
               coalesce(sum(m.qty) filter (where m.kind = 'return'), 0) returned,
               coalesce(sum(m.qty) filter (where m.kind = 'out' and m.replaces is not null), 0) replaced,
               coalesce(sum(m.qty) filter (where m.kind = 'in'), 0) received,
               coalesce(sum(m.val) filter (where m.kind = 'out'), 0) value,
               count(distinct m.worker_id) filter (where m.kind = 'out') people,
               count(distinct m.vehicle_id) filter (where m.kind = 'out') vehicles,
               store_on_hand(i.id) on_hand
          from store_items i
          left join mv m on m.item_id = i.id
         group by i.id
        having i.active or count(m.id) > 0
      ) x), '[]'::jsonb),
    'series', coalesce((
      select jsonb_agg(jsonb_build_object('b', b, 'item', item_id, 'qty', qty, 'value', val) order by b, item_id) from (
        select date_trunc(bucket, work_date::timestamp)::date b, item_id, sum(qty) qty, sum(val) val
          from outs group by 1, 2
      ) s), '[]'::jsonb),
    'workers', coalesce((
      select jsonb_agg(w order by w.value desc, w.qty desc, w.name) from (
        select o.worker_id id, wk.name, wk.job, coalesce(tm.name, wk.team) team,
               sum(o.qty) qty, sum(o.val) value, count(*) moves, max(o.at) last_at,
               (select jsonb_agg(jsonb_build_object('item', z.item, 'unit', z.unit, 'qty', z.qty,
                                                    'returned', z.ret, 'replaced', z.rep) order by z.qty desc)
                  from (select o2.item, o2.unit, sum(o2.qty) qty,
                               coalesce(sum(o2.qty) filter (where o2.replaces is not null), 0) rep,
                               coalesce((select sum(r.qty) from mv r
                                          where r.kind = 'return' and r.worker_id = o.worker_id
                                            and r.item_id = o2.item_id), 0) ret
                          from outs o2 where o2.worker_id = o.worker_id
                         group by o2.item, o2.unit, o2.item_id) z) items
          from outs o
          join workers wk on wk.id = o.worker_id
          left join teams tm on tm.key = wk.team
         where o.worker_id is not null
         group by o.worker_id, wk.name, wk.job, tm.name, wk.team
         order by sum(o.val) desc nulls last, sum(o.qty) desc
         limit 500
      ) w), '[]'::jsonb),
    'vehicles', coalesce((
      select jsonb_agg(v order by v.value desc, v.name) from (
        select ve.id, ve.name || coalesce(' (' || ve.plate || ')', '') name, dw.name driver,
               coalesce(sum(o.qty) filter (where o.item_kind = 'fuel'), 0) fuel,
               coalesce(sum(o.val) filter (where o.item_kind = 'fuel'), 0) fuel_value,
               coalesce(sum(o.qty) filter (where o.item_kind <> 'fuel'), 0) parts,
               coalesce(sum(o.val) filter (where o.item_kind <> 'fuel'), 0) parts_value,
               coalesce(sum(o.val) filter (where o.workshop), 0) workshop,
               coalesce(sum(o.val), 0) value, count(o.id) moves,
               coalesce((select sum(k.km) from vehicle_km k where k.vehicle_id = ve.id and k.day between f and t), 0) km
          from vehicles ve
          join outs o on o.vehicle_id = ve.id
          left join workers dw on dw.id = ve.driver_id
         group by ve.id, dw.name
      ) v), '[]'::jsonb),
    'drivers', coalesce((
      select jsonb_agg(d order by d.fuel desc, d.name) from (
        select dr.driver_id id, wk.name,
               coalesce(sum(dr.qty) filter (where dr.item_kind = 'fuel'), 0) fuel,
               coalesce(sum(dr.val) filter (where dr.item_kind = 'fuel'), 0) fuel_value,
               coalesce(sum(dr.val), 0) value, count(*) moves,
               (select jsonb_agg(distinct ve.name || coalesce(' (' || ve.plate || ')', ''))
                  from drv d2 join vehicles ve on ve.id = d2.vehicle_id where d2.driver_id = dr.driver_id) vehicles,
               coalesce((select sum(k.km) from vehicle_km k
                          where k.driver_id = dr.driver_id and k.day between f and t), 0) km
          from drv dr
          join workers wk on wk.id = dr.driver_id
         group by dr.driver_id, wk.name
      ) d), '[]'::jsonb),
    'workshop', coalesce((
      select jsonb_agg(x order by x.value desc) from (
        select item, unit, sum(qty) qty, sum(val) value, count(distinct vehicle_id) vehicles
          from outs where workshop group by item, unit
      ) x), '[]'::jsonb)
  ) into res;
  return res;
end;
$$;
revoke all on function public.store_report(date, date) from public, anon;
grant execute on function public.store_report(date, date) to authenticated;
