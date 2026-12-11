-- 📊 ڕاپۆرتی مەخزەن: بەپێی ڕۆژ / هەفتە / مانگ / ساڵ
--   • کام کەرەستە چەندی دراوە، هاتووە و گەڕاوەتەوە (بە بەها)
--   • ڕەوتی دان بەپێی کات (بۆ چارت)
--   • کرێکاران: کێ چی بردووە (ڕیزکراو بەپێی بەها)
--   • ئۆتۆمبێلەکان: گاز، پارچە، وەرشە و کیلۆمەتر
--   • شۆفێران: گازی ئەو ئۆتۆمبێلانەی لێیان خوڕیوە
--   • وەرشە: ئەو پارچانەی لە مەخزەنەوە بۆ چاکردنەوە براون
--   • بەراورد لەگەڵ ماوەی پێشوو
-- تەنها ئەدمین و مەخزەندار.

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
        'returned', coalesce((select sum(qty) from mv where kind = 'return'), 0))
        from outs),
    'prev', (select jsonb_build_object('value', val, 'fuel', fuel, 'items', items, 'moves', n, 'from', pf, 'to', pt) from prev),
    'items', coalesce((
      select jsonb_agg(x order by x.sort, x.name) from (
        select i.id, i.name, i.unit, i.kind, i.sort,
               coalesce(sum(m.qty) filter (where m.kind = 'out'), 0) given,
               coalesce(sum(m.qty) filter (where m.kind = 'return'), 0) returned,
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
                                                    'returned', z.ret) order by z.qty desc)
                  from (select o2.item, o2.unit, sum(o2.qty) qty,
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
