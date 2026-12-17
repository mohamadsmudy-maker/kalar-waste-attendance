-- ⛽ گاز بە باجی شۆفێر دراوە (نەک ستیکەری ئۆتۆمبێل): خۆکار دەچێتە سەر ئۆتۆمبێلەکەی
-- ئەمڕۆ ئەگەر گۆڕینی پەسەندکراوی هەبێت ئەو ئۆتۆمبێلە، ئەگەرنا ئۆتۆمبێلی خۆی.
create or replace function public.store_fuel_vehicle()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if new.kind = 'out' and new.vehicle_id is null and new.worker_id is not null
     and exists (select 1 from store_items i where i.id = new.item_id and i.kind = 'fuel') then
    select coalesce(
             (select s.to_vehicle from vehicle_swaps s
               where s.driver_id = new.worker_id and s.work_date = new.work_date and s.status = 'approved'
               order by s.decided_at desc nulls last limit 1),
             (select v.id from vehicles v where v.driver_id = new.worker_id and v.active order by v.id limit 1))
      into new.vehicle_id;
  end if;
  return new;
end;
$$;
revoke all on function public.store_fuel_vehicle() from public, anon, authenticated;

drop trigger if exists store_fuel_vehicle on public.store_moves;
create trigger store_fuel_vehicle before insert on public.store_moves
  for each row execute function public.store_fuel_vehicle();

-- پێشوو: گازی دراو بە شۆفێر بێ ئۆتۆمبێل
update public.store_moves m
   set vehicle_id = v.id
  from public.vehicles v, public.store_items i
 where m.kind = 'out' and m.vehicle_id is null and m.worker_id is not null
   and i.id = m.item_id and i.kind = 'fuel'
   and v.driver_id = m.worker_id and v.active;

-- گازی ئەم مانگەی ئۆتۆمبێلێک لە مەخزەنەوە (بۆ کارتی ئۆتۆمبێل: ئەدمین و شۆفێرەکەی)
create or replace function public.vehicle_store_fuel_month(p_vehicle bigint)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select case when public.can_vehicle(p_vehicle) then coalesce(sum(m.qty), 0) end
    from store_moves m join store_items i on i.id = m.item_id and i.kind = 'fuel'
   where m.vehicle_id = p_vehicle and m.kind = 'out'
     and m.work_date >= date_trunc('month', public.iraq_now())::date;
$$;
revoke all on function public.vehicle_store_fuel_month(bigint) from public, anon;
grant execute on function public.vehicle_store_fuel_month(bigint) to authenticated;
