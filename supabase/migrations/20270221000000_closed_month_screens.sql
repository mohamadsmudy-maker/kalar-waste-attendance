-- 🔒 مانگی داخراو: شاشەی «ڕاپۆرت» و «مووچەی من» هەمان لیستی فەرمی هەڵگیراو پیشان دەدەن
-- (ئەوەی دەدرێت و لە Excel ـدایە)، نەک ژمێردنێکی نوێ لە ئامادەبوونەوە.

create or replace function public.report_shown(p_month date, p_worker bigint default null)
returns setof public.report_type
language plpgsql stable security definer
set search_path = public
as $$
declare
  m date := date_trunc('month', p_month)::date;
begin
  if not public.month_closed(m) then
    return query select * from public.report_rows(m, p_worker);
    return;
  end if;
  return query
  with o as (
    select t.ord,
           -- ڕیزێک کە بە کرێکارێکەوە نەبەستراوەتەوە: ژمارەیەکی تایبەتی خۆی
           coalesce(nullif((t.x->>'worker_id')::bigint, 0), -t.ord) as wid,
           t.x->>'name' as name, coalesce(t.x->>'team', '') as team,
           coalesce(nullif(t.x->>'shift', ''), 'morning') as shift,
           btrim(coalesce(t.x->>'title', '')) as title, t.x->>'job' as job,
           coalesce((t.x->>'monthly_salary')::numeric, 0) as rate,
           coalesce((t.x->>'work_days')::int, 30) as days,
           coalesce((t.x->>'days_absent')::int, 0) as absent,
           coalesce((t.x->>'days_leave')::int, 0) as leave,
           coalesce((t.x->>'overtime_days')::numeric, 0) as ot_days,
           coalesce((t.x->>'deductions')::numeric, 0) as ded,
           coalesce((t.x->>'food')::numeric, 0) as food,
           coalesce((t.x->>'net')::numeric, 0) as net
      from public.closed_months c, jsonb_array_elements(c.payroll) with ordinality as t(x, ord)
     where c.month = m
  ),
  k as (
    select o.*,
           -- ڕیزی دووەمی هەمان شەفت (هەینی، گواستنەوە) یان ئیشی شەفت ← وەک کارێکی جیا
           row_number() over (partition by o.wid, o.shift order by o.days desc, o.rate desc, o.ord) > 1
             or o.days = (select least(30, count(*)) from public.shift_work s
                           where s.worker_id = o.wid and s.shift = o.shift and btrim(s.title) = o.title
                             and s.monthly_salary = o.rate
                             and s.work_date >= m and s.work_date < (m + interval '1 month')::date) as extra,
           case when o.days >= 30 then o.rate else round(o.rate * o.days / 30.0 / 250) * 250 end as base
      from o
  ),
  v as (
    -- پارەی ڕۆژەکان؛ ئەوەی تری net ئیزافییە (کۆی ڕیزەکە هەمیشە هەر net ـەکەیە)
    select k.*, least(k.base, k.net + k.ded - k.food) as part from k
  )
  select v.wid, v.name, v.team, v.shift,
         coalesce((select w.active from public.workers w where w.id = v.wid), true),
         (case when v.extra then v.part else v.rate end)::numeric,
         v.days,
         case when v.extra then 0 else v.absent end,
         v.leave,
         (case when v.extra then 0 else v.rate - v.part end)::numeric,
         v.ded::numeric,
         (v.net + v.ded - v.food - v.part)::numeric,
         v.net::numeric,
         round(v.ot_days)::int,
         0,
         null::numeric, null::numeric,
         v.food::numeric,
         case when v.extra then coalesce(nullif(v.title, ''), 'ڕیزی زیادە') end,
         case when v.extra then v.job end,
         v.rate::numeric,
         v.days,
         0
    from v
   where p_worker is null or v.wid = p_worker
   order by v.team, v.name, v.wid, v.extra, v.ord;
end;
$$;
revoke all on function public.report_shown(date, bigint) from public, anon, authenticated;

create or replace function public.month_report(p_month date)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$ select * from public.report_shown(p_month, null) where public.is_admin(); $$;

create or replace function public.my_month(p_month date)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$
  select * from public.report_shown(p_month, public.my_staff_id())
   where public.my_staff_id() is not null and public.feature_on('worker_sees_money');
$$;

-- ڕۆژانی بێ پارەی خۆم: لە مانگی داخراودا بەپێی لیستی فەرمی، و ڕۆژی «ئیشی شەفت» بێ پارە نییە
create or replace function public.my_unpaid_days(p_month date)
returns table(day date, shift text, kind text, note text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1,
           (now() at time zone 'Asia/Baghdad')::date as today
  ),
  w as (
    select ws.worker_id, ws.shift
      from public.worker_shifts ws
      join public.workers x on x.id = ws.worker_id
     where ws.worker_id = public.my_staff_id() and x.pay_mode = 'attendance'
  ),
  d as (
    select g.d::date as day
      from m, generate_series(m.d0, least(m.d1, m.today) - 1, interval '1 day') g(d)
     where public.rest_day(g.d::date) is null
  ),
  u as (
    select d.day, w.shift,
           case when a.present is false then 'absent' else 'no_record' end as kind,
           coalesce(a.note, '') as note,
           count(*) over (partition by w.shift) as total,
           row_number() over (partition by w.shift, a.present is false order by d.day desc) as rnk
      from w
      cross join d
      left join public.attendance a on a.worker_id = w.worker_id and a.shift = w.shift and a.work_date = d.day
     where coalesce(a.present, false) = false
       and (a.present is false or public.feature_on('pay_by_days'))
       and not public.on_leave(w.worker_id, w.shift, d.day)
       and not exists (select 1 from public.shift_work s
                        where s.worker_id = w.worker_id and s.shift = w.shift and s.work_date = d.day)
  ),
  o as (
    -- ژمارەی ڕۆژی بێ پارەی ڕیزی سەرەکی لە لیستی داخراو
    select coalesce(nullif(x->>'shift', ''), 'morning') as shift,
           (array_agg(coalesce((x->>'days_absent')::int, 0)
                      order by coalesce((x->>'work_days')::int, 30) desc,
                               coalesce((x->>'monthly_salary')::numeric, 0) desc))[1] as absent
      from m, public.closed_months c, jsonb_array_elements(c.payroll) x
     where c.month = m.d0 and (x->>'worker_id')::bigint = public.my_staff_id()
     group by 1
  )
  select u.day, u.shift, u.kind, u.note
    from u, m
   where not public.month_closed(m.d0)
      or exists (select 1 from o
                  where o.shift = u.shift and o.absent > 0
                    and (u.total <= o.absent or (u.kind = 'absent' and u.rnk <= o.absent)))
   order by u.day desc, u.shift;
$$;
