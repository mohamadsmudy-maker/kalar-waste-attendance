-- 📒 دەفتەری مەخزەن (بۆ PDF): هەموو هاتن و دانەکانی ماوەیەک + بەراوردی هەر کاڵایەک
--   لە ڕوانگەی مەخزەنەوە:
--     + هاتن (in)، گەڕانەوە (return)، ڕاستکردنەوە (adjust)، گەڕانەوە لە چاودێر (store_lot_returns)
--     − دان (out بێ لۆت)، دان بە چاودێر بۆ دابەشکردن (store_lots: qty + back)
--   دانی چاودێر بە کرێکار (out لەگەڵ lot_id) لە مەخزەن کەم ناکاتەوە، تەنها لە لیستەکەدا دەردەکەوێت.
--   بەراورد: سەرەتا + هاتوو − دراو = کۆتایی. کۆتایی هەموو کات دەبێت = store_on_hand.
--   p_from/p_to بەتاڵ ← هەموو مێژوو.
create or replace function public.store_ledger(p_from date default null, p_to date default null)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := coalesce(least(p_from, p_to), p_from, p_to, date '2000-01-01');
  t date := coalesce(greatest(p_from, p_to), p_to, p_from, (now() at time zone 'Asia/Baghdad')::date);
  res jsonb;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if p_from is null and p_to is null then t := (now() at time zone 'Asia/Baghdad')::date; end if;

  with ev as (
    -- جووڵەکانی مەخزەن
    select m.item_id, m.at, m.kind,
           case when m.kind = 'out' and m.lot_id is not null then 'lot_out' else m.kind end as k,
           m.qty::numeric as qty,
           case when m.kind = 'out' and m.lot_id is not null then 0
                when m.kind = 'out' then -m.qty else m.qty end::numeric as eff,
           coalesce(w.name, v.name || coalesce(' (' || v.plate || ')', ''), '') as who,
           coalesce(m.by_name, '') as by_name,
           case when m.note like 'move:%' then '' else coalesce(m.note, '') end as note,
           m.cost
      from store_moves m
      left join workers w on w.id = m.worker_id
      left join vehicles v on v.id = m.vehicle_id
    union all
    select l.item_id, l.at, 'lot', 'lot', (l.qty + l.back)::numeric, -(l.qty + l.back)::numeric,
           w.name, coalesce(l.by_name, ''), 'بۆ دابەشکردن بەسەر کرێکاران', null
      from store_lots l join workers w on w.id = l.holder
    union all
    select l.item_id, r.at, 'lot_back', 'lot_back', r.qty::numeric, r.qty::numeric,
           w.name, coalesce(r.by_name, ''), coalesce(r.note, ''), null
      from store_lot_returns r join store_lots l on l.id = r.lot_id join workers w on w.id = l.holder
  ), d as (
    select e.*, (e.at at time zone 'Asia/Baghdad')::date as day from ev e
  ), per as (
    select i.id, i.name, i.unit, i.kind as item_kind,
           coalesce(sum(d.eff) filter (where d.day < f), 0) as opening,
           coalesce(sum(d.qty) filter (where d.day between f and t and d.k = 'in'), 0) as received,
           coalesce(sum(d.qty) filter (where d.day between f and t and d.k in ('return', 'lot_back')), 0) as returned,
           coalesce(sum(d.qty) filter (where d.day between f and t and d.k = 'adjust'), 0) as adjusted,
           coalesce(sum(d.qty) filter (where d.day between f and t and d.k = 'out'), 0) as given,
           coalesce(sum(d.qty) filter (where d.day between f and t and d.k = 'lot'), 0) as to_lots,
           coalesce(sum(d.qty) filter (where d.day between f and t and d.k = 'lot_out'), 0) as lot_given,
           coalesce(sum(d.eff) filter (where d.day <= t), 0) as closing,
           coalesce(sum(d.cost) filter (where d.day between f and t and d.k = 'in'), 0) as in_cost,
           coalesce(sum(d.eff), 0) as ledger_now,
           public.store_on_hand(i.id) as on_hand,
           public.store_held(i.id) as held
      from store_items i
      left join d on d.item_id = i.id
     group by i.id
  )
  select jsonb_build_object(
    'status', 'ok',
    'from', case when p_from is null and p_to is null then null else f end,
    'to', t,
    'items', coalesce((select jsonb_agg(to_jsonb(p) order by p.name) from per p
                        where p.opening <> 0 or p.received <> 0 or p.returned <> 0 or p.adjusted <> 0
                           or p.given <> 0 or p.to_lots <> 0 or p.lot_given <> 0 or p.on_hand <> 0), '[]'::jsonb),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
                        'at', x.at, 'k', x.k, 'item', i.name, 'unit', i.unit, 'qty', x.qty, 'eff', x.eff,
                        'who', x.who, 'by', x.by_name, 'note', x.note, 'cost', x.cost) order by x.at)
                       from (select * from d where d.day between f and t order by d.at limit 5000) x
                       join store_items i on i.id = x.item_id), '[]'::jsonb)
  ) into res;
  return res;
end;
$$;
revoke all on function public.store_ledger(date, date) from public, anon;
grant execute on function public.store_ledger(date, date) to authenticated;
