-- ⛽ مێژووی وەرگرتنی سووتەمەنی بۆ سەیارەیەک (ئەدمین و شۆفێری ئەو سەیارەیە)
-- هەر ڕیزێک: ڕۆژ، لیتر، عەداد (ئەگەر نووسرابێت)، وەرگر و کەسی تۆمارکەر.
create or replace function public.vehicle_fuel_history(p_vehicle bigint, p_limit int default 60)
returns table (id bigint, work_date date, qty numeric, odometer int, worker_name text, by_name text, note text)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.work_date, m.qty, m.odometer, w.name::text, m.by_name::text, m.note::text
    from store_moves m
    join store_items i on i.id = m.item_id and i.kind = 'fuel'
    left join workers w on w.id = m.worker_id
   where public.can_vehicle(p_vehicle)
     and m.vehicle_id = p_vehicle and m.kind = 'out'
   order by m.work_date desc, m.id desc
   limit least(greatest(coalesce(p_limit, 60), 1), 200);
$$;
revoke all on function public.vehicle_fuel_history(bigint, int) from public, anon;
grant execute on function public.vehicle_fuel_history(bigint, int) to authenticated;
