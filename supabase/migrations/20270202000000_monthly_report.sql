-- 📅 کورتەی مانگانە بۆ ئەدمین: ڕۆژی ١ی هەر مانگێک (دوای کاتژمێر ٩ی بەیانی عێراق) وەک ئاگادارکردنەوە دەنێردرێت.
--   ئامادەبوون، زۆرترین ئامادەنەبوون، لێبڕین و ئیزافی، مۆڵەت، سکاڵا، چاککردنەوەی سەیارە، سووتەمەنی، خەرجی مەخزەن.
--   هەمان ژمارەکان لە ئەپدا بە monthly_report(p_month) بۆ ئەدمین.
alter table public.push_state add column if not exists monthly_sent date;

create or replace function public.monthly_report_data(p_month date default null)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with r as (
    select d0, (d0 + interval '1 month - 1 day')::date as d1
      from (select date_trunc('month', coalesce(p_month,
                     (public.iraq_now()::date - interval '1 month')::date))::date as d0) z
  ),
  a as (select x.* from public.attendance x, r where x.work_date between r.d0 and r.d1),
  j as (select x.* from public.adjustments x, r where x.status = 'approved' and x.work_date between r.d0 and r.d1),
  rep as (select x.* from public.vehicle_repairs x, r where x.status = 'done' and x.work_date between r.d0 and r.d1),
  fu as (select coalesce(sum(f.liters), 0) liters, coalesce(sum(f.cost), 0) cost
           from public.vehicles v, r, lateral public.vehicle_fuel(v.id, r.d0, r.d1) f)
  select jsonb_build_object(
    'from', r.d0,
    'to', r.d1,
    'present', (select count(*) filter (where present) from a),
    'absent', (select count(*) filter (where not present) from a),
    'top_absent', (select coalesce(jsonb_agg(jsonb_build_object('name', w.name, 'days', x.n)
                                             order by x.n desc, w.name), '[]')
                     from (select worker_id, count(*) as n from a where not present
                            group by 1 order by 2 desc, 1 limit 5) x
                     join public.workers w on w.id = x.worker_id),
    'deductions', (select coalesce(sum(amount), 0) from j where kind = 'deduction'),
    'deduction_count', (select count(*) from j where kind = 'deduction'),
    'overtime_count', (select count(*) from j where kind = 'overtime'),
    'leaves', (select count(*) from public.leaves l
                where l.status = 'approved' and l.from_date <= r.d1 and l.to_date >= r.d0),
    'complaints', (select count(*) from public.complaints c
                    where (c.created_at at time zone 'Asia/Baghdad')::date between r.d0 and r.d1),
    'repairs', (select count(*) from rep),
    'repair_cost', (select coalesce(sum(cost), 0) from rep),
    'fuel_liters', (select round(liters) from fu),
    'fuel_cost', (select round(cost) from fu),
    'store_out', (select count(*) from public.store_moves m
                   where m.kind = 'out' and m.work_date between r.d0 and r.d1),
    'store_in_cost', (select coalesce(sum(m.cost), 0) from public.store_moves m
                       where m.kind = 'in' and m.work_date between r.d0 and r.d1))
  from r;
$$;
revoke all on function public.monthly_report_data(date) from public, anon, authenticated;
grant execute on function public.monthly_report_data(date) to service_role;

-- ئەپ: تەنها ئەدمین
create or replace function public.monthly_report(p_month date default null)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return null;
  end if;
  return public.monthly_report_data(p_month);
end;
$$;
revoke all on function public.monthly_report(date) from public, anon;
grant execute on function public.monthly_report(date) to authenticated;
