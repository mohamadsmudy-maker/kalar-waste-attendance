-- 📊 کورتەی هەفتانە بۆ ئەدمین: ئامادەبوونی ٧ ڕۆژی ڕابردوو، زۆرترین ئامادەنەبوون، لێبڕین و ئیزافی، مۆڵەت.
--   • لە لاپەڕەی «ئەمڕۆ» ی ئەپەکەدا (weekly_report)
--   • هەموو هەینییەک دوای کاتژمێر ٦ی ئێوارە وەک ئاگادارکردنەوە (push-alerts، weekly_report_data)
alter table public.push_state add column if not exists weekly_sent date;

create or replace function public.weekly_report_data(p_to date default null)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with r as (
    select coalesce(p_to, public.iraq_now()::date) - 6 as d0, coalesce(p_to, public.iraq_now()::date) as d1
  ),
  a as (
    select x.* from public.attendance x, r where x.work_date between r.d0 and r.d1
  ),
  j as (
    select x.* from public.adjustments x, r where x.status = 'approved' and x.work_date between r.d0 and r.d1
  )
  select jsonb_build_object(
    'from', r.d0,
    'to', r.d1,
    'present', (select count(*) filter (where present) from a),
    'absent', (select count(*) filter (where not present) from a),
    'days', (select count(distinct work_date) from a),
    'top_absent', (select coalesce(jsonb_agg(jsonb_build_object('worker_id', x.worker_id, 'name', w.name, 'days', x.n)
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
                    where (c.created_at at time zone 'Asia/Baghdad')::date between r.d0 and r.d1))
  from r;
$$;
revoke all on function public.weekly_report_data(date) from public, anon, authenticated;
grant execute on function public.weekly_report_data(date) to service_role;

-- ئەپ: تەنها ئەدمین
create or replace function public.weekly_report(p_to date default null)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return null;
  end if;
  return public.weekly_report_data(p_to);
end;
$$;
revoke all on function public.weekly_report(date) from public, anon;
grant execute on function public.weekly_report(date) to authenticated;
