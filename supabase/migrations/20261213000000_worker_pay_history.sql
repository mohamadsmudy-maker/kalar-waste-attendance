-- 💰 مێژووی مووچەی کرێکارێک: مانگ بە مانگ (ئەدمین).
--   • مانگی داخراو: لە لیستە هەڵگیراوەکە (closed_months.payroll)
--   • مانگی کراوە: ژمێردنی ئێستا (payroll_live)، تەنها ئەو مانگانەی ئامادەبوونیان تێدا تۆمار کراوە
create or replace function public.worker_pay_history(p_worker bigint, p_months int default 12)
returns table (month date, shift text, net numeric, work_days int, notes text, closed boolean)
language plpgsql stable security definer
set search_path = public
as $$
declare
  cur date := date_trunc('month', public.iraq_now())::date;
  m date;
  n int := least(greatest(coalesce(p_months, 12), 1), 36);
begin
  if not public.is_admin() then
    return;
  end if;
  for k in 0 .. n - 1 loop
    m := (cur - make_interval(months => k))::date;
    if public.month_closed(m) then
      return query
        select m, x->>'shift', (x->>'net')::numeric, (x->>'work_days')::int, x->>'notes', true
          from public.closed_months c, jsonb_array_elements(c.payroll) x
         where c.month = m and (x->>'worker_id')::bigint = p_worker;
    elsif exists (select 1 from public.attendance a
                   where a.work_date >= m and a.work_date < (m + interval '1 month')::date) then
      return query
        select m, p.shift, p.net, p.work_days, p.notes, false
          from public.payroll_live(m) p
         where p.worker_id = p_worker;
    end if;
  end loop;
end;
$$;
revoke all on function public.worker_pay_history(bigint, int) from public, anon;
grant execute on function public.worker_pay_history(bigint, int) to authenticated;
