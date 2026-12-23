-- 📅 مووچە بە ڕۆژی کار: ئەوەی شەممە نەیەت (بێ مۆڵەت) و لە هەینییەکەی پێشوودا کاری نەکردبێت،
-- پارەی ئەو هەینییەش نادرێت — هەمان یاسای «سزای شەممە»ی شێوازی کۆن، ئێستا لە شێوازی ڕۆژی کاریش.
-- تەنها ئامادەنەبوونی تۆمارکراو (نەک ڕۆژێک کە لیستەکەی نەنێردراوە). مانگە داخراوەکان ناگۆڕێن.
-- کرێکار هەینییەکە لە «ڕۆژانی بێ پارە»دا دەبینێت بە هۆکاری «شەممەی دوای نەهاتوویت».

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
  sw as (
    -- ئیشی شەفتی ئەم مانگە؛ standing = هەمان شەفتی بنەڕەتی هەیە
    select s.*, public.rest_day(s.work_date) is not null as rest,
           exists (select 1 from public.worker_shifts x
                    where x.worker_id = s.worker_id and x.shift = s.shift) as standing
      from public.shift_work s, m
     where s.work_date >= m.d0 and s.work_date < m.d1
       and (p_worker is null or s.worker_id = p_worker)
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
       -- ڕۆژێک کە لە شوێنێکی تر حساب دەکرێت، لە ڕیزە بنەڕەتییەکە ناژمێردرێت
       and not exists (select 1 from sw
                        where sw.worker_id = a.worker_id and sw.shift = a.shift and sw.work_date = a.work_date)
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
                                                 and f.work_date = x.work_date - 1 and f.present)
                              and not exists (select 1 from public.shift_work f
                                               where f.worker_id = x.worker_id
                                                 and f.work_date = x.work_date - 1))::int as sat
      from att x
     group by 1, 2
  ),
  moved as (
    -- ڕۆژانی ئاسایی کە چوونەتە سەر ڕیزێکی تر (nc: تەنها تێپەڕیوەکان)
    select sw.worker_id, sw.shift,
           count(*)::int as n, count(*) filter (where sw.work_date < m2.cut)::int as nc
      from sw, m2
     where sw.standing and not sw.rest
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
     where not exists (select 1 from sw where sw.worker_id = b.id and sw.shift = b.shift and sw.work_date = g.d::date)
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
                              or (not exists (select 1 from public.worker_shifts x
                                               where x.worker_id = b.id and x.shift = j.shift)
                                  and not exists (select 1 from sw
                                                   where sw.worker_id = b.id and sw.shift = j.shift))))),
           m
     where j.work_date >= m.d0 and j.work_date < m.d1 and j.status = 'approved'
     group by 1, 2
  ),
  stint as (
    -- ئیشی شەفت: ڕیزێک بۆ هەر (کەس، شەفت، ناونیشان، نرخ)
    select sw.worker_id, sw.shift, sw.job, btrim(sw.title) as title, sw.monthly_salary as rate,
           count(*)::int as n,
           least(30, count(*))::int as days,
           row_number() over (partition by sw.worker_id, sw.shift
                              order by min(sw.work_date), btrim(sw.title), sw.monthly_salary) as rn
      from sw
     group by 1, 2, 3, 4, 5
  ),
  sadj as (
    -- لێبڕین/ئیزافی شەفتێک کە تەنها ئیشی شەفتی تێدایە ← سەر یەکەم ڕیزی ئەو شەفتە
    select t.worker_id, t.shift,
           coalesce(sum(j.amount) filter (where j.kind = 'deduction'), 0) as ded,
           coalesce(sum(j.amount) filter (where j.kind = 'overtime'), 0)  as ot
      from stint t
      join public.adjustments j on j.worker_id = t.worker_id and j.shift = t.shift and j.status = 'approved',
           m
     where t.rn = 1 and j.work_date >= m.d0 and j.work_date < m.d1
       and not exists (select 1 from public.worker_shifts x where x.worker_id = t.worker_id and x.shift = t.shift)
     group by 1, 2
  ),
  standing_calc as (
    select b.id, b.name, b.team, b.shift, b.active, b.rn, b.monthly_salary as full_salary, b.salary_usd,
           coalesce(rec.p, 0) as present, coalesce(lv.n, 0) as leave, c.absent, c.sat, c.rest_ot,
           d.moved, d.paid,
           -- بێ گۆڕینی شوێن: هەمان ژمێردنی پێشوو. لەگەڵ گۆڕین: خڕکردنەوە بۆ ٢٥٠ وەک لیستی کۆمپانیا.
           case when d.moved = 0 then b.monthly_salary
                else round(b.monthly_salary * (30 - d.moved) / 30.0 / 250) * 250 end as share,
           case when d.moved = 0 then b.monthly_salary - round(b.monthly_salary / 30.0 * c.absent)
                else round(b.monthly_salary * d.paid / 30.0 / 250) * 250 end as earned,
           c.ded, c.ot,
           case when b.rn = 1 then b.food_allowance else 0 end as food
      from base b
      left join rec on rec.worker_id = b.id and rec.shift = b.shift
      left join adj on adj.id = b.id and adj.shift = b.shift
      left join lv on lv.id = b.id and lv.shift = b.shift
      left join moved mv on mv.worker_id = b.id and mv.shift = b.shift
      cross join rd
      -- شێوەی مووچە: جێگیر ← ئامادەنەبوون لێی نابڕدرێت؛ جێگیری تەواو ← لێبڕین و ئیزافیش نا
      -- ڕۆژی کار لە لیستی ئامادەبوونەوە (pay_by_days): ڕۆژی بێ پارە = ٣٠ − (ئامادە + هەینی/پشوو + مۆڵەت + گۆڕدراو)
      cross join lateral (
        select case when b.pay_mode <> 'attendance' then 0
                    -- 📅 شەممە نەهات (بێ مۆڵەت) و هەینییەکەی کاری نەکرد ← پارەی ئەو هەینییەش نادرێت (rec.sat)
                    when public.feature_on('pay_by_days') and rd.done
                      then greatest(0, 30 - least(30, greatest(0, coalesce(rec.pw, 0) + rd.n + coalesce(lv.nw, 0) + coalesce(mv.n, 0)
                                                                 - coalesce(rec.sat, 0))))
                    -- مانگی ئێستا: ڕۆژە داهاتووەکان بێ پارە ناژمێردرێن
                    when public.feature_on('pay_by_days')
                      then least(30, greatest(0, least(30, rd.span) - (coalesce(rec.pwc, 0) + rd.nc + coalesce(lv.nwc, 0) + coalesce(mv.nc, 0)
                                                                       - coalesce(rec.sat, 0))))
                    else coalesce(rec.a0 + rec.sat, 0) end as absent,
               case when b.pay_mode = 'attendance' then coalesce(rec.sat, 0) else 0 end as sat,
               case when b.pay_mode = 'attendance' then coalesce(rec.ot_days, 0) else 0 end as rest_ot,
               case when b.pay_mode = 'locked' then 0 else coalesce(adj.ded, 0) end as ded,
               case when b.pay_mode = 'locked' then 0 else coalesce(adj.ot, 0) end as ot,
               coalesce(mv.n, 0) as moved_raw) c
      cross join lateral (
        select case when c.moved_raw = 0 then 0 else least(c.moved_raw, greatest(0, 30 - c.absent)) end as moved,
               greatest(0, 30 - c.absent - c.moved_raw) as paid) d
     where (p_worker is null or b.id = p_worker)
       and (b.active or rec.worker_id is not null or adj.id is not null)
  ),
  lines as (
    select x.id as worker_id, x.name, x.team, x.shift, x.active,
           x.share::numeric as monthly_salary,
           x.present as days_present, x.absent as days_absent, x.leave as days_leave,
           (x.share - x.earned)::numeric as absence_deduction,
           x.ded::numeric as deductions,
           (x.ot + round(x.full_salary / 30.0 * x.rest_ot))::numeric as overtime,
           (x.earned - x.ded + x.ot + round(x.full_salary / 30.0 * x.rest_ot) + x.food)::numeric as net,
           x.rest_ot as rest_days_worked, x.sat as saturday_penalty,
           x.salary_usd::numeric as salary_usd,
           case when x.salary_usd is not null then public.usd_rate(p_month) end as usd_rate,
           x.food::numeric as food,
           null::text as work_title, null::text as work_job,
           x.full_salary::numeric as rate, x.paid::int as paid_days, x.moved::int as moved_days,
           x.rn::int as ord
      from standing_calc x
     -- ڕیزی بنەڕەتی کە هەموو ڕۆژەکانی چوونەتە شوێنی تر و هیچ پارەیەکی نەماوە، پیشان نادرێت
     where not (x.moved > 0 and x.paid = 0 and x.ded = 0 and x.ot = 0 and x.rest_ot = 0 and x.food = 0)
    union all
    select w.id, w.name, coalesce((select ws.team from public.worker_shifts ws
                                    where ws.worker_id = w.id and ws.shift = t.shift), w.team),
           t.shift, w.active,
           (round(t.rate * t.days / 30.0 / 250) * 250)::numeric,
           t.n, 0, 0,
           0::numeric,
           case when w.pay_mode = 'locked' then 0 else coalesce(a.ded, 0) end::numeric,
           case when w.pay_mode = 'locked' then 0 else coalesce(a.ot, 0) end::numeric,
           (round(t.rate * t.days / 30.0 / 250) * 250
              - case when w.pay_mode = 'locked' then 0 else coalesce(a.ded, 0) end
              + case when w.pay_mode = 'locked' then 0 else coalesce(a.ot, 0) end)::numeric,
           0, 0, null::numeric, null::numeric, 0::numeric,
           t.title, t.job, t.rate::numeric, t.days, 0,
           (100 + t.rn)::int
      from stint t
      join public.workers w on w.id = t.worker_id
      left join sadj a on a.worker_id = t.worker_id and a.shift = t.shift and t.rn = 1
  )
  select worker_id, name, team, shift, active, monthly_salary, days_present, days_absent, days_leave,
         absence_deduction, deductions, overtime, net, rest_days_worked, saturday_penalty, salary_usd, usd_rate, food,
         work_title, work_job, rate, paid_days, moved_days
    from lines
   order by team, name, worker_id, ord;
$$;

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
  u0 as (
    select d.day, w.shift, a.present is false as missed, coalesce(a.note, '') as note
      from w
      cross join d
      left join public.attendance a on a.worker_id = w.worker_id and a.shift = w.shift and a.work_date = d.day
     where coalesce(a.present, false) = false
       and (a.present is false or public.feature_on('pay_by_days'))
       and not public.on_leave(w.worker_id, w.shift, d.day)
       and not exists (select 1 from public.shift_work s
                        where s.worker_id = w.worker_id and s.shift = w.shift and s.work_date = d.day)
    union all
    -- 📅 هەینی: شەممەی دواتر نەهات (بێ مۆڵەت) و لە هەینییەکەدا کاری نەکرد
    select a.work_date - 1, w.shift, true, 'شەممەی دوای نەهاتوویت'
      from w
      join public.attendance a on a.worker_id = w.worker_id and a.shift = w.shift and a.present = false,
           m
     where a.work_date >= m.d0 and a.work_date < m.d1 and a.work_date <= m.today
       and extract(isodow from a.work_date) = 6 and public.rest_day(a.work_date) is null
       and not public.on_leave(w.worker_id, w.shift, a.work_date)
       and not exists (select 1 from public.shift_work s
                        where s.worker_id = w.worker_id and s.shift = w.shift and s.work_date = a.work_date)
       and not exists (select 1 from public.attendance f
                        where f.worker_id = w.worker_id and f.shift = w.shift and f.work_date = a.work_date - 1 and f.present)
       and not exists (select 1 from public.shift_work f where f.worker_id = w.worker_id and f.work_date = a.work_date - 1)
  ),
  u as (
    select u0.day, u0.shift,
           case when u0.missed then 'absent' else 'no_record' end as kind,
           u0.note,
           count(*) over (partition by u0.shift) as total,
           row_number() over (partition by u0.shift, u0.missed order by u0.day desc) as rnk
      from u0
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
