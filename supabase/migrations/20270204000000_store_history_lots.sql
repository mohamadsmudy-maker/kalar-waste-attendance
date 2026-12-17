-- 📋 مێژووی مەخزەن: دان بە چاودێر بۆ دابەشکردن (لۆت) و گەڕاندنەوەکانیشی تێدا دەردەکەون.
-- ڕیزی لۆت ژمارەی (id) نێگەتیڤە، بۆیە هیچ کردارێکی «گەڕایەوە»ی لەسەر ناکرێت.
--   kind 'lot'    ← درا بە چاودێر بۆ دابەشکردن
--   kind 'return' ← گەڕایەوە لە چاودێر (بەشێک یان لە کاتی داخستن؛ هەردووکیان لە store_lot_returns)
create or replace function public.store_history(p_item bigint default null, p_worker bigint default null,
                                                p_vehicle bigint default null, p_limit integer default 100)
returns table (id bigint, at timestamptz, kind text, item text, unit text, qty numeric, worker_id bigint, worker text,
               vehicle_id bigint, vehicle text, odometer integer, cost numeric, note text, by_name text,
               returned boolean, closed text, replaced text, scanned boolean, confirm text, confirm_note text)
language sql stable security definer
set search_path = public
as $$
  select * from (
    select m.id, m.at, m.kind, i.name, i.unit, m.qty, m.worker_id, w.name, m.vehicle_id,
           v.name || coalesce(' (' || v.plate || ')', ''), m.odometer, m.cost,
           case when m.note like 'move:%' then '' else m.note end, m.by_name,
           m.kind = 'out' and exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id),
           m.closed_reason, m.replace_reason, m.scanned,
           public.receipt_state(m.confirm_status, m.at), m.confirm_note
      from store_moves m
      join store_items i on i.id = m.item_id
      left join workers w on w.id = m.worker_id
      left join vehicles v on v.id = m.vehicle_id
     where (p_item is null or m.item_id = p_item)
       and (p_worker is null or m.worker_id = p_worker)
       and (p_vehicle is null or m.vehicle_id = p_vehicle)
    union all
    select -l.id, l.at, 'lot', i.name, i.unit, (l.qty + l.back)::numeric, l.holder, w.name, null, null, null, null,
           'بۆ دابەشکردن بەسەر کرێکاران', coalesce(l.by_name, ''), false, null, null, null, null, null
      from store_lots l
      join store_items i on i.id = l.item_id
      join workers w on w.id = l.holder
     where p_vehicle is null
       and (p_item is null or l.item_id = p_item)
       and (p_worker is null or l.holder = p_worker)
    union all
    select -(1000000000 + r.id), r.at, 'return', i.name, i.unit, r.qty::numeric, l.holder, w.name, null, null, null, null,
           coalesce(r.note, ''), coalesce(r.by_name, ''), false, null, null, null, null, null
      from store_lot_returns r
      join store_lots l on l.id = r.lot_id
      join store_items i on i.id = l.item_id
      join workers w on w.id = l.holder
     where p_vehicle is null
       and (p_item is null or l.item_id = p_item)
       and (p_worker is null or l.holder = p_worker)
  ) h
  where public.is_store_keeper()
  order by h.at desc
  limit least(greatest(coalesce(p_limit, 100), 1), 500);
$$;
