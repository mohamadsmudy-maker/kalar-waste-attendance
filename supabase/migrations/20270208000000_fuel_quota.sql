-- ⛽ گازی پێویستی مانگانەی هەر ئۆتۆمبێلێک (بۆ نموونە 220 ← 450 لیتر لە مانگێکدا)
--   مەخزەندار/ئەدمین بۆ هەموو ئۆتۆمبێلەکان پێکەوە دیاری دەکات.
--   لە کارتی ئۆتۆمبێل: ئەم مانگە X لە Y لیتر؛ لە کاتی دانی گازی زیاتر ئاگادار دەکرێتەوە؛
--   لە دەفتەری PDF: خشتەی گازی هەر ئۆتۆمبێلێک (پێویست / دراو / ماوە).
alter table public.vehicles add column if not exists fuel_quota numeric check (fuel_quota is null or fuel_quota >= 0);

drop function if exists public.store_vehicles();
create function public.store_vehicles()
returns table (id bigint, name text, plate text, kind text, driver_id bigint, driver text, odometer int,
               base_set boolean, km_month numeric, fuel_month numeric, last_fuel_at timestamptz, last_fuel numeric,
               fuel_quota numeric)
language sql stable security definer
set search_path = public
as $$
  with mo as (select date_trunc('month', now() at time zone 'Asia/Baghdad')::date d)
  select v.id, v.name, v.plate, v.kind, v.driver_id, w.name, vehicle_odometer(v.id), v.odometer_base is not null,
         coalesce((select sum(k.km) from vehicle_km k, mo where k.vehicle_id = v.id and k.day >= mo.d), 0),
         coalesce((select sum(m.qty) from store_moves m join store_items i on i.id = m.item_id, mo
                    where m.vehicle_id = v.id and m.kind = 'out' and i.kind = 'fuel' and m.work_date >= mo.d), 0),
         (select max(m.at) from store_moves m join store_items i on i.id = m.item_id
           where m.vehicle_id = v.id and m.kind = 'out' and i.kind = 'fuel'),
         (select m.qty from store_moves m join store_items i on i.id = m.item_id
           where m.vehicle_id = v.id and m.kind = 'out' and i.kind = 'fuel' order by m.at desc limit 1),
         v.fuel_quota
    from vehicles v
    left join workers w on w.id = v.driver_id
   where public.is_store_keeper() and v.active
   order by v.name;
$$;
revoke all on function public.store_vehicles() from public, anon;
grant execute on function public.store_vehicles() to authenticated;

-- [{"id": 5, "qty": 450}, ...] ← qty بەتاڵ/null = لابردن. → ژمارەی گۆڕاوەکان، یان 'forbidden'
create or replace function public.store_set_fuel_quotas(p_list jsonb)
returns text
language plpgsql security definer
set search_path = public
as $$
declare n int := 0; e jsonb; q numeric;
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if jsonb_typeof(p_list) <> 'array' then return 'invalid'; end if;
  for e in select * from jsonb_array_elements(p_list) loop
    q := nullif(e->>'qty', '')::numeric;
    if q is not null and (q < 0 or q > 100000) then return 'invalid'; end if;
    update vehicles set fuel_quota = case when q = 0 then null else q end
     where id = (e->>'id')::bigint and fuel_quota is distinct from (case when q = 0 then null else q end);
    if found then n := n + 1; end if;
  end loop;
  return n::text;
end;
$$;
revoke all on function public.store_set_fuel_quotas(jsonb) from public, anon;
grant execute on function public.store_set_fuel_quotas(jsonb) to authenticated;

-- گازی ئۆتۆمبێلەکان بۆ ماوەیەک (بۆ PDF): پێویستی مانگانە × ژمارەی مانگەکان، دراو، ماوە
create or replace function public.store_fuel_by_vehicle(p_from date default null, p_to date default null)
returns table (id bigint, name text, plate text, driver text, quota numeric, months int, need numeric,
               given numeric, times int, cost numeric)
language sql stable security definer
set search_path = public
as $$
  with r as (
    select coalesce(least(p_from, p_to), p_from, p_to,
                    (select min(m.work_date) from store_moves m join store_items i on i.id = m.item_id
                      where i.kind = 'fuel' and m.kind = 'out'),
                    (now() at time zone 'Asia/Baghdad')::date) f,
           coalesce(greatest(p_from, p_to), p_to, p_from, (now() at time zone 'Asia/Baghdad')::date) t
  ), r2 as (
    select f, t,
           ((extract(year from t) - extract(year from f)) * 12 + extract(month from t) - extract(month from f) + 1)::int mo
      from r
  )
  select v.id, v.name, v.plate, w.name, v.fuel_quota, r2.mo, v.fuel_quota * r2.mo,
         coalesce(sum(m.qty), 0), count(m.id)::int, coalesce(sum(m.cost), 0)
    from vehicles v
    cross join r2
    left join workers w on w.id = v.driver_id
    left join (store_moves m join store_items i on i.id = m.item_id and i.kind = 'fuel')
           on m.vehicle_id = v.id and m.kind = 'out' and m.work_date between r2.f and r2.t
   where public.is_store_keeper() and (v.active or m.id is not null)
   group by v.id, w.name, r2.mo
   order by case when v.name ~ '^[0-9]+$' then lpad(v.name, 12, '0') else v.name end;
$$;
revoke all on function public.store_fuel_by_vehicle(date, date) from public, anon;
grant execute on function public.store_fuel_by_vehicle(date, date) to authenticated;
