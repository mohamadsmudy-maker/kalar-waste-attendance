-- 🗓 مانگی ئێستا: «ڕۆژی بێ پارە» تەنها لە ڕۆژە تێپەڕیوەکان دەژمێردرێت.
-- پێشتر لە ناوەڕاستی مانگدا ڕۆژە داهاتووەکانیش وەک ئامادەنەبوون دەژمێردران
-- (بۆ نموونە ١٠ی کانوون: ٢٦ ڕۆژ ئامادەنەبوون). مانگە تەواوبووەکان وەک خۆیانن.

create or replace function public.report_rows(p_month date, p_worker bigint default null)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1
  ),
  m2 as (
    -- مانگی ئێستا: تەنها ڕۆژە تێپەڕیوەکان (ئەمڕۆ هێشتا لیستەکەی نەنێردراوە)
    -- (مانگی داهاتوو/ڕابردوو: هەموو مانگەکە)
    select m.*, case when x.today < m.d0 then m.d1 else least(m.d1, x.today) end as cut
      from m, (select (now() at time zone 'Asia/Baghdad')::date as today) x
  ),
  base as (
    select w.id, w.name, coalesce(ws.team, w.team) as team, ws.shift, w.active,
           public.salary_iqd(ws.monthly_salary, ws.currency, p_month) as monthly_salary,
           case when ws.currency = 'USD' then ws.monthly_salary end as salary_usd,
           w.food_allowance, w.pay_mode,
           row_number() over (partition by w.id order by s.sort, ws.shift) as rn
      from public.workers w
      join public.worker_shifts ws on ws.worker_id = w.id
      join public.shifts s on s.key = ws.shift
  ),
  att as (
    -- ئامادەنەبوونێک کە دواتر مۆڵەتی بۆ پەسەندکرا، ئامادەنەبوون نییە
    select a.worker_id, a.shift, a.work_date, a.present,
           public.rest_day(a.work_date) is not null as rest,
           (not a.present and not public.on_leave(a.worker_id, a.shift, a.work_date)) as missed,
           a.work_date < m2.cut as past
      from public.attendance a, m2
     where a.work_date >= m2.d0 and a.work_date < m2.d1
  ),
  rec as (
    select x.worker_id, x.shift,
           count(*) filter (where x.present)::int as p,
           -- ڕۆژانی ئامادە لە ڕۆژی ئاسایی (نەک هەینی/پشوو) — بۆ «ڕۆژی کار لە لیستی ئامادەبوون»
           count(*) filter (where x.present and not x.rest)::int as pw,
           count(*) filter (where x.present and not x.rest and x.past)::int as pwc,
           -- نەهاتن لە هەینی/پشوودا ئامادەنەبوون نییە
           count(*) filter (where x.missed and not x.rest)::int as a0,
           -- هاتن لە هەینی/پشوودا = ڕۆژی ئیزافی (تەنها ئەگەر سویچی «ئیزافی هەینی» هەڵکرابێت)
           case when public.feature_on('rest_day_overtime')
                then count(*) filter (where x.present and x.rest) else 0 end::int as ot_days,
           -- ئامادەنەبوونی شەممە: هەینی پێشووتریش ئامادەنەبوونە (ئەگەر لە هەینییەکەدا کاری نەکردبێت)
           count(*) filter (where x.missed and not x.rest and extract(isodow from x.work_date) = 6
                              and not exists (select 1 from public.attendance f
                                               where f.worker_id = x.worker_id and f.shift = x.shift
                                                 and f.work_date = x.work_date - 1 and f.present))::int as sat
      from att x
     group by 1, 2
  ),
  rd as (
    -- ژمارەی هەینی و پشووە فەرمییەکانی ئەم مانگە (nc: تەنها ئەوانەی تێپەڕیون)
    select count(*) filter (where public.rest_day(g.d::date) is not null)::int as n,
           count(*) filter (where public.rest_day(g.d::date) is not null and g.d < m2.cut)::int as nc,
           max(m2.cut - m2.d0)::int as span,
           bool_and(m2.cut >= m2.d1) as done
      from m2, generate_series(m2.d0, m2.d1 - 1, interval '1 day') g(d)
  ),
  lv as (
    -- ڕۆژانی مۆڵەتی پەسەندکراو لەم مانگەدا (بۆ هەر شەفتێک)؛ nw = تەنها ڕۆژە ئاساییەکان
    select b.id, b.shift, count(distinct g.d)::int as n,
           count(distinct g.d) filter (where public.rest_day(g.d::date) is null)::int as nw,
           count(distinct g.d) filter (where public.rest_day(g.d::date) is null and g.d < m2.cut)::int as nwc
      from base b
      join public.leaves l on l.worker_id = b.id and l.status = 'approved'
                          and (l.shift is null or l.shift = b.shift),
           m,
           m2,
           generate_series(greatest(l.from_date, m.d0), least(l.to_date, m.d1 - 1), interval '1 day') g(d)
     group by 1, 2
  ),
  adj as (
    select b.id, b.shift,
           coalesce(sum(j.amount) filter (where j.kind = 'deduction'), 0) as ded,
           coalesce(sum(j.amount) filter (where j.kind = 'overtime'), 0)  as ot
      from base b
      join public.adjustments j
        on j.worker_id = b.id
       and (j.shift = b.shift
            or (b.rn = 1 and (j.shift is null
                              or not exists (select 1 from public.worker_shifts x
                                              where x.worker_id = b.id and x.shift = j.shift)))),
           m
     where j.work_date >= m.d0 and j.work_date < m.d1 and j.status = 'approved'
     group by 1, 2
  )
  select b.id, b.name, b.team, b.shift, b.active, b.monthly_salary,
         coalesce(rec.p, 0), c.absent, coalesce(lv.n, 0),
         round(b.monthly_salary / 30.0 * c.absent),
         c.ded,
         c.ot + round(b.monthly_salary / 30.0 * c.rest_ot),
         b.monthly_salary - round(b.monthly_salary / 30.0 * c.absent)
           - c.ded + c.ot + round(b.monthly_salary / 30.0 * c.rest_ot)
           + case when b.rn = 1 then b.food_allowance else 0 end,
         c.rest_ot, c.sat,
         b.salary_usd, case when b.salary_usd is not null then public.usd_rate(p_month) end,
         case when b.rn = 1 then b.food_allowance else 0 end
    from base b
    left join rec on rec.worker_id = b.id and rec.shift = b.shift
    left join adj on adj.id = b.id and adj.shift = b.shift
    left join lv on lv.id = b.id and lv.shift = b.shift
    cross join rd
    -- شێوەی مووچە: جێگیر ← ئامادەنەبوون لێی نابڕدرێت؛ جێگیری تەواو ← لێبڕین و ئیزافیش نا
    -- ڕۆژی کار لە لیستی ئامادەبوونەوە (pay_by_days): ڕۆژی بێ پارە = ٣٠ − (ئامادە + هەینی/پشوو + مۆڵەت)
    cross join lateral (
      select case when b.pay_mode <> 'attendance' then 0
                  when public.feature_on('pay_by_days') and rd.done
                    then greatest(0, 30 - least(30, coalesce(rec.pw, 0) + rd.n + coalesce(lv.nw, 0)))
                  -- مانگی ئێستا: ڕۆژە داهاتووەکان بێ پارە ناژمێردرێن
                  when public.feature_on('pay_by_days')
                    then greatest(0, least(30, rd.span) - (coalesce(rec.pwc, 0) + rd.nc + coalesce(lv.nwc, 0)))
                  else coalesce(rec.a0 + rec.sat, 0) end as absent,
             case when b.pay_mode = 'attendance' and not public.feature_on('pay_by_days')
                  then coalesce(rec.sat, 0) else 0 end as sat,
             case when b.pay_mode = 'attendance' then coalesce(rec.ot_days, 0) else 0 end as rest_ot,
             case when b.pay_mode = 'locked' then 0 else coalesce(adj.ded, 0) end as ded,
             case when b.pay_mode = 'locked' then 0 else coalesce(adj.ot, 0) end as ot) c
   where (p_worker is null or b.id = p_worker)
     and (b.active or rec.worker_id is not null or adj.id is not null)
   order by b.team, b.name, b.rn;
$$;
