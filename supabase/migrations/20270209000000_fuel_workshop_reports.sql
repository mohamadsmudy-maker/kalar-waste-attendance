-- 📊 ڕاپۆرتی گاز و ڕاپۆرتی وەرشە بۆ هەر ماوەیەک (هەفتە/مانگ/ساڵ) لەگەڵ بەراورد بە ماوەی پێشوو

-- ⛽ گاز: کۆ، ماوەی پێشوو، ڕۆژانە، هەر ئۆتۆمبێلێک (لیتر، جار، تێچوو، کم، پێویستی مانگانە)، هەر شۆفێرێک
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
    select m.id, m.work_date d, m.qty, m.vehicle_id, m.worker_id, m.at,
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
revoke all on function public.fuel_report(date, date) from public, anon;
grant execute on function public.fuel_report(date, date) to authenticated;

-- 🔧 وەرشە: کۆ و ماوەی پێشوو، ڕۆژانە/مانگانە، بەپێی جۆر و شوێنی چاکردنەوە
create or replace function public.workshop_report(p_from date, p_to date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  f date := least(p_from, p_to);
  t date := greatest(p_from, p_to);
  len int := greatest(p_to, p_from) - least(p_from, p_to) + 1;
  pf date; pt date;
  res jsonb;
begin
  if not public.is_workshop() then return jsonb_build_object('status', 'forbidden'); end if;
  if f = date_trunc('month', f)::date and t = (date_trunc('month', f) + interval '1 month - 1 day')::date then
    pf := (f - interval '1 month')::date; pt := f - 1;
  elsif f = date_trunc('year', f)::date and t = (date_trunc('year', f) + interval '1 year - 1 day')::date then
    pf := (f - interval '1 year')::date; pt := f - 1;
  else
    pf := f - len; pt := f - 1;
  end if;

  with r as (
    select x.*, coalesce(nullif(x.kind, ''), 'other') k, nullif(btrim(coalesce(x.shop, '')), '') sh
      from vehicle_repairs x where x.status = 'done' and x.work_date between pf and t
  ), cur as (select * from r where work_date between f and t),
  pre as (select * from r where work_date between pf and pt)
  select jsonb_build_object(
    'status', 'ok', 'from', f, 'to', t, 'prev_from', pf, 'prev_to', pt,
    'totals', (select jsonb_build_object('repairs', count(*), 'cost', coalesce(sum(cost), 0),
                                         'parts', coalesce(sum(parts_cost), 0), 'labor', coalesce(sum(labor), 0),
                                         'vehicles', count(distinct vehicle_id)) from cur),
    'prev', (select jsonb_build_object('repairs', count(*), 'cost', coalesce(sum(cost), 0)) from pre),
    'open', (select count(*) from vehicle_repairs where status = 'open'),
    'open_old', (select count(*) from vehicle_repairs
                  where status = 'open' and work_date < (now() at time zone 'Asia/Baghdad')::date - 7),
    'series', coalesce((select jsonb_agg(jsonb_build_object('d', d, 'cost', c, 'n', n) order by d)
                          from (select case when t - f > 62 then date_trunc('month', work_date)::date else work_date end d,
                                       sum(cost) c, count(*) n
                                  from cur group by 1) s), '[]'::jsonb),
    'kinds', coalesce((select jsonb_agg(jsonb_build_object('kind', k, 'n', n, 'cost', c) order by c desc)
                         from (select k, count(*) n, sum(cost) c from cur group by k) s), '[]'::jsonb),
    'shops', coalesce((select jsonb_agg(jsonb_build_object('shop', sh, 'n', n, 'cost', c) order by c desc)
                         from (select sh, count(*) n, sum(cost) c from cur where sh is not null group by sh) s), '[]'::jsonb)
  ) into res;
  return res;
end;
$$;
revoke all on function public.workshop_report(date, date) from public, anon;
grant execute on function public.workshop_report(date, date) to authenticated;
