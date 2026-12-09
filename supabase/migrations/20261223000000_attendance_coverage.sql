-- 📊 داشبۆرد: چەند ڕۆژی هەر مانگێک ئامادەبوونی بۆ تۆمار کراوە.
-- بۆ ئەوەی مانگێک کە ئامادەبوونی تەواو نییە لەگەڵ مانگی تەواو بەراورد نەکرێت.
create or replace function public.attendance_coverage(p_from date, p_to date)
returns table(month date, days int, records int)
language sql stable security definer set search_path = public as $$
  select date_trunc('month', a.work_date)::date, count(distinct a.work_date)::int, count(*)::int
  from attendance a
  where public.is_admin() and a.work_date between p_from and p_to
  group by 1 order by 1
$$;
revoke all on function public.attendance_coverage(date, date) from public, anon;
grant execute on function public.attendance_coverage(date, date) to authenticated;
