-- 📋 خشتەی مانگ: پیتێکی نوێ بۆ ئەو ڕۆژانەی کرێکار لە تیمێکی تر کاری کردووە.
--   P ئامادە • A ئامادەنەبوون • L مۆڵەت • T لە تیمێکی تر • - تۆمار نییە
-- پێشتر ئەو ڕۆژانە وەک «ئامادە» لە تیمی خۆی دەژمێردران.

create or replace function public.month_grid(p_month date, p_team text default null, p_supervisors boolean default false)
returns table (worker_id bigint, name text, team text, shift text, codes text, early int[], job text, title text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month' - interval '1 day')::date as d1
  ),
  ws as (
    select w.id, w.name, coalesce(x.team, w.team) as team, x.shift, s.sort, w.job, w.title
      from public.workers w
      join public.worker_shifts x on x.worker_id = w.id
      join public.shifts s on s.key = x.shift
      cross join m
     where (w.job in ('worker', 'driver') or (w.job = 'supervisor' and coalesce(x.team, w.team) = 'supervisors'))
       and public.can_team(coalesce(x.team, w.team))
       and (p_team is null or coalesce(x.team, w.team) = p_team)
       and (w.active or exists (select 1 from public.attendance a
                                 where a.worker_id = w.id and a.work_date between m.d0 and m.d1))
    union all
    -- p_supervisors: چاودێری هەر تیمێک لە سەرەوەی لیستی ئەو تیمە (بۆ Excel)
    select distinct on (w.id, st.team) w.id, w.name, st.team, x.shift, s.sort, w.job, w.title
      from public.supervisor_teams st
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
      join public.workers w on w.id = p.worker_id and w.active
      join public.worker_shifts x on x.worker_id = w.id
      join public.shifts s on s.key = x.shift
     where p_supervisors and st.team <> 'supervisors'
       and public.can_team(st.team)
       and (p_team is null or st.team = p_team)
     order by 1, 3, 5
  )
  select ws.id, ws.name, ws.team, ws.shift,
         string_agg(case when public.on_leave(ws.id, ws.shift, g.d::date) then 'L'
                         -- ئەو ڕۆژە لە تیمێکی تر کاری کردووە (جێگرەوە / گواستنەوە)
                         when a.present and a.team is distinct from ws.team then 'T'
                         when a.worker_id is null and exists (
                                select 1 from public.assignments g2
                                 where g2.worker_id = ws.id and g2.work_date = g.d::date and g2.to_team <> ws.team
                                   and (g2.shift is null or g2.shift = ws.shift)) then 'T'
                         when a.present then 'P'
                         when a.present = false then 'A'
                         -- چاودێرێک کە ئەدمین هێشتا ئامادەنەبوونی بۆ نەناردووە: دوگمەی کاری داگرتووە؟
                         when ws.job = 'supervisor' and exists (select 1 from public.duty_sessions d
                                              where d.worker_id = ws.id and d.work_date = g.d::date) then 'P'
                         else '-' end, '' order by g.d),
         coalesce(array_remove(array_agg(
           case when exists (select 1 from public.duty_sessions d
                              where d.worker_id = ws.id and d.work_date = g.d::date and d.ended_early
                                and (d.shift = ws.shift or d.shift is null))
                then extract(day from g.d)::int end order by g.d), null), '{}'),
         ws.job, ws.title
    from ws
    cross join m
    cross join generate_series(m.d0, m.d1, interval '1 day') g(d)
    left join public.attendance a
           on a.worker_id = ws.id and a.shift = ws.shift and a.work_date = g.d::date
   group by ws.id, ws.name, ws.team, ws.shift, ws.sort, ws.job, ws.title
   order by ws.team, ws.name, ws.sort;
$$;
