-- 📅 هەینی لەگەڵ شەممەکەی دەچێتە هەمان شوێن
--   کرێکارێکی جادە کە شەممە وەک جێگرەوە چووە کابیسە: هەینییەکەی پێشووشی هی کابیسەیە —
--     • مووچە: بە نرخی کابیسە، لە ڕیزی کابیسەیدا (ڕیزی جادەی ڕۆژێک کەمتر؛ کۆی گشتی هەر زیاتر لە ٣٠ نابێت)
--     • لیستی مانگ: لە لیستی کابیسە ✓، لە لیستی جادە ⇄
--   شەممە لە جادە بوو ← هەینییەکەش هی جادەیە، تەنانەت ئەگەر پێنجشەممە لە کابیسە بووبێت.
--   وەک ڕۆژەکانی تری جێگرەوە: نرخی کەمتر مووچە کەم ناکاتەوە، و تۆماری دەستیی «کۆنترۆڵی شەفت» لە پێشترە.
--   تیمێک کە هەینی کار دەکات (ناوبازاڕ): هەینییەکەی ڕۆژی کارە، بۆیە لەگەڵ شەممە ناڕوات.
--   هەینی دوا ڕۆژی مانگ: لە مانگی خۆیدا دەژمێردرێت.

-- هەینییەکان بەپێی شەممەی دواتر، لەگەڵ ئەو تیمەی شەممەکە لێی بووە (بەتاڵ: ئەو تیمە هەینی کار دەکات)
drop function if exists public.friday_marks(date, date, bigint);
create or replace function public.friday_marks(p_from date, p_to date, p_worker bigint default null)
returns table (worker_id bigint, shift text, day date, present boolean, team text)
language sql stable security definer set search_path = public as $$
  with o as materialized (
    select * from public.rest_days_out(p_from, p_to + 1, p_worker)
  ),
  since as materialized (
    select coalesce(max(s.value #>> '{}'), '2000-01-01')::date as d from public.app_settings s where s.key = 'friday_marks_since'
  )
  select a.worker_id, a.shift, a.work_date - 1, a.present,
         case when not public.friday_work(t.team, a.work_date - 1) then t.team end
    from public.attendance a
    left join lateral (select g.to_team from public.assignments g
                        where g.worker_id = a.worker_id and g.work_date = a.work_date
                          and (g.shift is null or g.shift = a.shift)
                        order by g.created_at desc, g.id desc limit 1) g on true
    cross join lateral (select coalesce(g.to_team, a.team) as team) t
    cross join since
   where a.work_date between p_from + 1 and p_to + 1
     and a.work_date > since.d
     and extract(isodow from a.work_date) = 6
     and (p_worker is null or a.worker_id = p_worker)
     and (a.present or public.rest_day(a.work_date) is null)
     and not public.on_leave(a.worker_id, a.shift, a.work_date)
     -- لە هەینییەکەدا مۆڵەتی هەبوو: هەر مۆڵەتە
     and not (a.present and public.on_leave(a.worker_id, a.shift, a.work_date - 1))
     and not public.friday_own(a.worker_id, a.shift, a.work_date - 1)
     -- سویچەکە کوژاوە: شەممەی نەهاتوو دەست لە هەینی نادات (هاتوو هەر ✓)
     and (a.present or public.saturday_takes_friday(a.work_date))
     and not exists (select 1 from public.attendance f
                      where f.worker_id = a.worker_id and f.shift = a.shift and f.work_date = a.work_date - 1 and f.present)
     and not exists (select 1 from public.shift_work f
                      where f.worker_id = a.worker_id
                        and (f.work_date = a.work_date - 1 or (f.work_date = a.work_date and f.shift = a.shift)))
     and not exists (select 1 from o
                      where o.worker_id = a.worker_id and o.shift = a.shift and o.day = a.work_date - 1);
$$;
revoke all on function public.friday_marks(date, date, bigint) from public, anon, authenticated;

-- ڕۆژە کارکردووەکان لە شوێنێکی تر (وەک پێشوو؛ بێ هەینییەکان)
create or replace function public.work_days_raw(p_from date, p_to date, p_worker bigint default null)
returns table (id bigint, worker_id bigint, work_date date, shift text, team text, kind_id bigint, job text, title text,
               monthly_salary numeric, vehicle_id bigint, note text, created_by_name text, auto boolean)
language sql stable security definer
set search_path = public
as $$
  with ms as (
    select * from public.month_shifts(p_from, p_to, p_worker)
  ),
  rates as (
    -- نرخەکانی هەر تیم، شەفت و پیشەیەک، و چەند کەس بەو نرخەن
    select coalesce(ws.team, w.team) as team, ws.shift, w.job, nullif(btrim(w.title), '') as title,
           ws.monthly_salary as salary, count(*) as n
      from public.workers w
      join public.worker_shifts ws on ws.worker_id = w.id
     where w.active and not w.foreign_worker and ws.currency = 'IQD' and w.job in ('worker', 'driver')
     group by 1, 2, 3, 4, 5
  ),
  sent as (
    -- دوا گواستنەوەی ئەو ڕۆژە، ئەگەر ئامادە بووە
    select distinct on (a.worker_id, a.work_date, a.shift)
           a.worker_id, a.work_date, a.shift, w.job, g.to_team, g.replaces_worker, g.created_by_name,
           ms.team as home, ms.monthly_salary as own
      from public.assignments g
      join public.attendance a on a.worker_id = g.worker_id and a.work_date = g.work_date and a.present
                              and (g.shift is null or g.shift = a.shift)
      join public.workers w on w.id = a.worker_id
      join ms on ms.worker_id = a.worker_id and ms.shift = a.shift
     where g.work_date >= p_from and g.work_date < p_to
       and w.job in ('worker', 'driver') and w.pay_mode = 'attendance'
       and not w.foreign_worker and ms.currency = 'IQD'
     order by a.worker_id, a.work_date, a.shift, g.created_at desc, g.id desc
  )
  select s.id, s.worker_id, s.work_date, s.shift, coalesce(ms.team, w.team), s.kind_id, s.job, btrim(s.title),
         s.monthly_salary, s.vehicle_id, s.note, s.created_by_name, false
    from public.shift_work s
    join public.workers w on w.id = s.worker_id
    left join ms on ms.worker_id = s.worker_id and ms.shift = s.shift
   where s.work_date >= p_from and s.work_date < p_to and (p_worker is null or s.worker_id = p_worker)
  union all
  select null, x.worker_id, x.work_date, x.shift, x.to_team, null, x.job,
         left(coalesce(p.title, case x.job when 'driver' then 'شۆفێر' else 'ژینگەپارێز' end), 60),
         p.salary, null, 'جێگرەوە' || coalesce('ی ' || r.name, ''), x.created_by_name, true
    from sent x
    left join public.workers r on r.id = x.replaces_worker
    -- نرخی شوێنەکە: هەمان ناونیشانی ئەو کەسەی لە جێیەتی، ئەگەرنا باوترینی تیمەکە
    cross join lateral (
      select q.title, q.salary from rates q
       where q.team = x.to_team and q.shift = x.shift and q.job = x.job
       order by coalesce(q.title = btrim(r.title), false) desc, q.n desc, q.salary, q.title
       limit 1) p
   where x.to_team <> x.home
     and p.salary > x.own
     -- هەینی و پشوو: تەنها ئەگەر ئەو تیمە کاری تێدا دەکات
     and (public.rest_day(x.work_date) is null or public.friday_work(x.to_team, x.work_date)
          or public.feature_on('rest_day_overtime'))
     and not exists (select 1 from public.shift_work s
                      where s.worker_id = x.worker_id and s.work_date = x.work_date and s.shift = x.shift);
$$;
revoke all on function public.work_days_raw(date, date, bigint) from public, anon, authenticated;

-- …لەگەڵ هەینییەکانیان
create or replace function public.work_days(p_from date, p_to date, p_worker bigint default null)
returns table (id bigint, worker_id bigint, work_date date, shift text, team text, kind_id bigint, job text, title text,
               monthly_salary numeric, vehicle_id bigint, note text, created_by_name text, auto boolean)
language sql stable security definer
set search_path = public
as $$
  with w as materialized (
    select * from public.work_days_raw(p_from, p_to, p_worker)
  ),
  sat as materialized (
    select w.* from w where w.auto and extract(isodow from w.work_date) = 6 and w.work_date > p_from
    union all
    -- هەینی دوا ڕۆژی ماوەکەیە: شەممەکەی یەکەم ڕۆژی دوای ئەوە
    select x.* from public.work_days_raw(p_to, p_to + 1, p_worker) x where extract(isodow from p_to) = 6 and p_to > p_from and x.auto
  )
  select w.* from w
  union all
  select null, s.worker_id, s.work_date - 1, s.shift, s.team, null, s.job, s.title, s.monthly_salary, null,
         'هەینی: شەممەی دوای لەوێ بوو', s.created_by_name, true
    from (select count(*) as n from sat) c
    -- هیچ شەممەیەک نییە ← ماوەیەکی بەتاڵ (بۆ خێرایی)
    cross join lateral public.friday_marks(p_from, case when c.n > 0 then p_to - 1 else p_from - 1 end, p_worker) f
    join sat s on s.worker_id = f.worker_id and s.shift = f.shift and s.work_date = f.day + 1 and s.team = f.team
   where f.present;
$$;
revoke all on function public.work_days(date, date, bigint) from public, anon, authenticated;

-- «کۆنترۆڵی شەفت» ← زیادکردن: تەنها ڕۆژە کارکردووەکان «گیراون»، نەک هەینییەکە
create or replace function public.shift_work_people(p_shift text, p_dates date[])
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with wd as (
    select s.worker_id, s.work_date, s.title
      from public.work_days_raw((select min(d) from unnest(p_dates) d), (select max(d) + 1 from unnest(p_dates) d)) s
     where public.is_admin() and s.shift = p_shift and s.work_date = any(p_dates)
  )
  select case when not public.is_admin() then '[]'::jsonb else coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', w.id, 'name', w.name, 'job', w.job, 'title', w.title,
             'team', coalesce(ws.team, w.team), 'photo', w.photo, 'foreign', w.foreign_worker,
             -- نرخی دینار (دۆلاری بە نرخی ئێستا)
             'salary', case when ws.worker_id is null then null
                            else public.salary_iqd(ws.monthly_salary, ws.currency,
                                                   coalesce(p_dates[1], (now() at time zone 'Asia/Baghdad')::date)) end,
             'other_salary', (select public.salary_iqd(x.monthly_salary, x.currency, (now() at time zone 'Asia/Baghdad')::date)
                                from public.worker_shifts x where x.worker_id = w.id and x.shift <> p_shift limit 1),
             'busy', (select jsonb_agg(jsonb_build_object('date', s.work_date, 'title', s.title) order by s.work_date)
                        from wd s
                       where s.worker_id = w.id))
           order by w.name)
      from public.workers w
      left join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
     where w.active and w.job in ('worker', 'driver', 'supervisor')), '[]'::jsonb) end;
$$;

-- ═══════════════════════════════════════════════════════════════════
-- 💵 مووچە: هەینییەکە لە ڕیزی خۆیەوە دەچێتە ڕیزی ئەو شوێنە
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.report_rows(p_month date, p_worker bigint DEFAULT NULL::bigint)
 RETURNS SETOF report_type
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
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
  ms as (
    -- شەفتەکانی ئەم مانگە (ئەوانەشی لەم مانگەدا لابراون)
    select s.* from m, lateral public.month_shifts(m.d0, m.d1, p_worker) s
  ),
  sw as (
    -- ئیشی شەفتی ئەم مانگە (تۆماری ئەدمین و ڕۆژانی جێگرەوە)؛ standing = هەمان شەفتی بنەڕەتی هەیە
    select s.*, public.rest_day(s.work_date) is not null as rest,
           exists (select 1 from ms x
                    where x.worker_id = s.worker_id and x.shift = s.shift) as standing,
           -- 📅 هەینییەک کە لەگەڵ شەممەکەی چووەتە ئەو شوێنە (خۆی کاری تێدا نەکردووە)
           s.auto and extract(isodow from s.work_date) = 5
             and not exists (select 1 from public.attendance a
                              where a.worker_id = s.worker_id and a.shift = s.shift and a.work_date = s.work_date and a.present) as follows
      from m, lateral public.work_days(m.d0, m.d1, p_worker) s
  ),
  rout as (
    -- هەینی و پشووی دەرەوەی ماوەی کارکردن: پارەیان نییە (تەنها کاتێک ڕۆژەکان دەژمێردرێن)
    select o.*
      from m, lateral public.rest_days_out(m.d0, m.d1, p_worker) o
      join ms on ms.worker_id = o.worker_id and ms.shift = o.shift
     where ms.ended or public.feature_on('pay_by_days')
  ),
  ro as (
    select o.worker_id, o.shift, count(*)::int as n, count(*) filter (where o.day < m2.cut)::int as nc
      from rout o, m2
     group by 1, 2
  ),
  base as (
    select w.id, w.name, ws.team, ws.shift, w.active and not ws.ended as active,
           public.salary_iqd(ws.monthly_salary, ws.currency, p_month) as monthly_salary,
           case when ws.currency = 'USD' then ws.monthly_salary end as salary_usd,
           w.food_allowance, w.pay_mode, ws.gone_on, ws.ended,
           -- وازی هێناوە (یان شەفتەکە لابراوە): ڕۆژە داهاتووەکانی ئەم مانگە بۆی ناژمێردرێن
           coalesce(ws.gone_on < m.d1, false) as gone,
           -- دوای ئەم مانگە دەستی پێکردووە: لەم لیستەدا نییە
           w.pay_mode = 'attendance' and ws.started_on >= m.d1 and public.feature_on('pay_by_days') as later,
           ws.ord as rn
      from ms ws
      join public.workers w on w.id = ws.worker_id
      cross join m
  ),
  att as (
    -- ئامادەنەبوونێک کە دواتر مۆڵەتی بۆ پەسەندکرا، ئامادەنەبوون نییە
    select a.worker_id, a.shift, a.work_date, a.present,
           public.rest_day(a.work_date) is not null as rest,
           (not a.present and not public.on_leave(a.worker_id, a.shift, a.work_date)) as missed,
           a.work_date < m2.cut as past,
           -- 🕌 تیمێک کە هەینی کار دەکات (friday_work)، یان سویچی گشتیی «ئیزافی هەینی»
           (public.friday_work(a.team, a.work_date) or (select public.feature_on('rest_day_overtime'))) as extra,
           -- 🕌 شەممەیەک کە هەینییەکەی ڕۆژی کاری خۆیەتی: هەینی لێ نابڕدرێت
           extract(isodow from a.work_date) = 6 and public.friday_person(a.worker_id, a.shift, a.work_date - 1) as fri_own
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
           -- هاتن لە هەینی/پشوودا = ڕۆژی ئیزافی، بۆ هەر شەفتێک بە جیا (هەینییەکە خۆی هەر لە ڕۆژەکاندایە)
           count(*) filter (where x.present and x.rest and x.extra)::int as ot_days,
           -- ئامادەنەبوونی شەممە: هەینی پێشووتریش ئامادەنەبوونە (ئەگەر لە هەینییەکەدا کاری نەکردبێت)
           count(*) filter (where x.missed and not x.rest and extract(isodow from x.work_date) = 6 and not x.fri_own
                              and not exists (select 1 from public.attendance f
                                               where f.worker_id = x.worker_id and f.shift = x.shift
                                                 and f.work_date = x.work_date - 1 and f.present)
                              and not exists (select 1 from public.shift_work f
                                               where f.worker_id = x.worker_id
                                                 and f.work_date = x.work_date - 1)
                              -- هەینییەک کە هەر حساب نەکراوە، دوو جار نابڕدرێت
                              and not exists (select 1 from rout o
                                               where o.worker_id = x.worker_id and o.shift = x.shift
                                                 and o.day = x.work_date - 1))::int as sat
      from att x
     group by 1, 2
  ),
  moved as (
    -- ڕۆژانی ئاسایی کە چوونەتە سەر ڕیزێکی تر (nc: تەنها تێپەڕیوەکان)
    select sw.worker_id, sw.shift,
           count(*) filter (where not sw.follows)::int as n,
           count(*) filter (where not sw.follows and sw.work_date < m2.cut)::int as nc,
           -- هەینییەکان لە ژمارەی هەینییەکانی مانگدا هەن (rd): تەنها لە ڕۆژەکانی ڕیزی خۆی کەم دەکرێنەوە
           count(*) filter (where sw.follows)::int as f
      from sw, m2
     where sw.standing and (not sw.rest or sw.follows)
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
           generate_series(greatest(l.from_date, m.d0), least(l.to_date, m.d1 - 1, b.gone_on), interval '1 day') g(d)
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
                              or (not exists (select 1 from ms x
                                               where x.worker_id = b.id and x.shift = j.shift)
                                  and not exists (select 1 from sw
                                                   where sw.worker_id = b.id and sw.shift = j.shift))))),
           m
     where j.work_date >= m.d0 and j.work_date < m.d1 and j.status = 'approved'
     group by 1, 2
  ),
  stint as (
    -- ئیشی شەفت: ڕیزێک بۆ هەر (کەس، شەفت، تیم، ناونیشان، نرخ)
    select sw.worker_id, sw.shift, sw.team, sw.job, sw.title, sw.monthly_salary as rate,
           count(*) filter (where not sw.follows)::int as n,
           least(30, count(*))::int as days,
           row_number() over (partition by sw.worker_id, sw.shift
                              order by min(sw.work_date), sw.title, sw.monthly_salary, sw.team) as rn
      from sw
     group by 1, 2, 3, 4, 5, 6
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
       and not exists (select 1 from ms x where x.worker_id = t.worker_id and x.shift = t.shift)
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
      left join ro on ro.worker_id = b.id and ro.shift = b.shift
      cross join rd
      -- شێوەی مووچە: جێگیر ← ئامادەنەبوون لێی نابڕدرێت؛ جێگیری تەواو ← لێبڕین و ئیزافیش نا
      -- ڕۆژی کار لە لیستی ئامادەبوونەوە (pay_by_days): ڕۆژی بێ پارە = ٣٠ − (ئامادە + هەینی/پشوو + مۆڵەت + گۆڕدراو)
      cross join lateral (
        select case when b.pay_mode <> 'attendance' then 0
                    -- 📅 شەممە نەهات (بێ مۆڵەت) و هەینییەکەی کاری نەکرد ← پارەی ئەو هەینییەش نادرێت (rec.sat)
                    when b.ended or (public.feature_on('pay_by_days') and (rd.done or b.gone))
                      then greatest(0, 30 - least(30, greatest(0, coalesce(rec.pw, 0) + rd.n - coalesce(ro.n, 0)
                                                                 + coalesce(lv.nw, 0) + coalesce(mv.n, 0)
                                                                 - coalesce(rec.sat, 0))))
                    -- مانگی ئێستا: ڕۆژە داهاتووەکان بێ پارە ناژمێردرێن
                    when public.feature_on('pay_by_days')
                      then least(30, greatest(0, least(30, rd.span) - (coalesce(rec.pwc, 0) + rd.nc - coalesce(ro.nc, 0)
                                                                       + coalesce(lv.nwc, 0) + coalesce(mv.nc, 0)
                                                                       - coalesce(rec.sat, 0))))
                    else coalesce(rec.a0 + rec.sat, 0) end as absent,
               case when b.pay_mode = 'attendance' then coalesce(rec.sat, 0) else 0 end as sat,
               case when b.pay_mode = 'attendance' then coalesce(rec.ot_days, 0) else 0 end as rest_ot,
               case when b.pay_mode = 'locked' then 0 else coalesce(adj.ded, 0) end as ded,
               case when b.pay_mode = 'locked' then 0 else coalesce(adj.ot, 0) end as ot,
               coalesce(mv.n, 0) + coalesce(mv.f, 0) as moved_raw) c
      cross join lateral (
        select case when c.moved_raw = 0 then 0 else least(c.moved_raw, greatest(0, 30 - c.absent)) end as moved,
               greatest(0, 30 - c.absent - c.moved_raw) as paid) d
     where (p_worker is null or b.id = p_worker)
       and ((b.active and not b.later) or rec.worker_id is not null or adj.id is not null)
  ),
  lines as (
    select x.id as worker_id, x.name, x.team, x.shift, x.active,
           x.share::numeric as monthly_salary,
           x.present as days_present, x.absent as days_absent, x.leave as days_leave,
           -- سزا و پاداشت وەک خۆیان دەمێننەوە؛ جیاوازیی خڕکردنەوەکە (زۆرترین ٢٥٠ دینار) لێرەدایە، بۆ ئەوەی هەمیشە:
           -- مووچە − لێبڕینی ڕۆژەکان − لێبڕین + ئیزافی + خواردن = پوختە
           (x.share - x.earned - (n.net - n.raw))::numeric as absence_deduction,
           x.ded::numeric as deductions, n.ot::numeric as overtime, n.net::numeric as net,
           x.rest_ot as rest_days_worked, x.sat as saturday_penalty,
           x.salary_usd::numeric as salary_usd,
           case when x.salary_usd is not null then public.usd_rate(p_month) end as usd_rate,
           x.food::numeric as food,
           null::text as work_title, null::text as work_job,
           x.full_salary::numeric as rate, x.paid::int as paid_days, x.moved::int as moved_days,
           x.rn::int as ord
      from standing_calc x
      cross join lateral (select x.ot + round(x.full_salary / 30.0 * x.rest_ot) as ot) o
      -- 💰 پوختە، وەک لیستی کۆمپانیا: MROUND(ڕۆژ × ڕۆژانە + پاداشت − سزا، 250). مووچەی دۆلاری خڕ ناکرێتەوە.
      cross join lateral (
        select o.ot, x.earned - x.ded + o.ot + x.food as raw,
               case when x.salary_usd is not null then x.earned - x.ded + o.ot + x.food
                    else round((x.full_salary * x.paid / 30.0 - x.ded + o.ot + x.food) / 250) * 250 end as net) n
     -- ڕیزی بنەڕەتی کە هەموو ڕۆژەکانی چوونەتە شوێنی تر و هیچ پارەیەکی نەماوە، پیشان نادرێت
     where not (x.moved > 0 and x.paid = 0 and x.ded = 0 and x.ot = 0 and x.rest_ot = 0 and x.food = 0)
    union all
    select w.id, w.name, t.team, t.shift, w.active,
           -- پارەی ئەو ڕۆژانە (لەگەڵ خڕکردنەوەکە)
           (n.net + n.ded - n.ot)::numeric,
           t.n, 0, 0,
           0::numeric,
           n.ded::numeric,
           n.ot::numeric,
           n.net::numeric,
           0, 0, null::numeric, null::numeric, 0::numeric,
           t.title, t.job, t.rate::numeric, t.days, 0,
           (100 + t.rn)::int
      from stint t
      join public.workers w on w.id = t.worker_id
      left join sadj a on a.worker_id = t.worker_id and a.shift = t.shift and t.rn = 1
      cross join lateral (
        select case when w.pay_mode = 'locked' then 0 else coalesce(a.ded, 0) end as ded,
               case when w.pay_mode = 'locked' then 0 else coalesce(a.ot, 0) end as ot) j
      cross join lateral (
        select j.ded, j.ot, round((t.rate * t.days / 30.0 - j.ded + j.ot) / 250) * 250 as net) n
  )
  select worker_id, name, team, shift, active, monthly_salary, days_present, days_absent, days_leave,
         absence_deduction, deductions, overtime, net, rest_days_worked, saturday_penalty, salary_usd, usd_rate, food,
         work_title, work_job, rate, paid_days, moved_days
    from lines
   order by team, name, worker_id, ord, shift;
$$;

-- لیستی مانگ: هەینییەکە لەو لیستەدایە کە شەممەکەی تێدایە
create or replace function public.month_grid(p_month date, p_team text DEFAULT NULL::text, p_supervisors boolean DEFAULT false)
 RETURNS TABLE(worker_id bigint, name text, team text, shift text, codes text, early integer[], job text, title text, borrowed_from text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month' - interval '1 day')::date as d1
  ),
  tm as materialized (
    -- ئەو تیمانەی بەکارهێنەر دەتوانێت بیانبینێت (یەک جار بۆ هەر تیمێک)
    select t.key, t.name from public.teams t
     where public.can_team(t.key) and (p_team is null or t.key = p_team)
  ),
  ms as (
    select x.* from m, lateral public.month_shifts(m.d0, m.d1 + 1) x
  ),
  day as (
    -- هەر ڕۆژێک لە کام تیم: گواستنەوەی ئەو ڕۆژە، یان تیمی لیستەکە
    select a.worker_id, a.shift, a.work_date, a.present, coalesce(g.to_team, a.team) as team
      from m
      join public.attendance a on a.work_date between m.d0 and m.d1
      left join lateral (select g.to_team from public.assignments g
                          where g.worker_id = a.worker_id and g.work_date = a.work_date
                            and (g.shift is null or g.shift = a.shift)
                          order by g.created_at desc, g.id desc limit 1) g on true
  ),
  fa as materialized (
    select f.* from m, lateral public.friday_marks(m.d0, m.d1) f
  ),
  ws as (
    select w.id, w.name, x.team, x.shift, s.sort, w.job, w.title, null::text as home
      from ms x
      join tm on tm.key = x.team
      join public.workers w on w.id = x.worker_id
      join public.shifts s on s.key = x.shift
      cross join m
     where (w.job in ('worker', 'driver') or (w.job = 'supervisor' and x.team = 'supervisors'))
       and (w.active or exists (select 1 from public.attendance a
                                 where a.worker_id = w.id and a.work_date between m.d0 and m.d1))
    union all
    -- p_supervisors: چاودێری هەر تیمێک لە سەرەوەی لیستی ئەو تیمە (بۆ Excel)
    (select distinct on (w.id, st.team) w.id, w.name, st.team, x.shift, s.sort, w.job, w.title, null::text
      from public.supervisor_teams st
      join tm on tm.key = st.team
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
      join public.workers w on w.id = p.worker_id and w.active
      join public.worker_shifts x on x.worker_id = w.id
      join public.shifts s on s.key = x.shift
     where p_supervisors and st.team <> 'supervisors'
     order by 1, 3, 5)
    union all
    -- لەم تیمە کاری کردووە بەڵام تیمی خۆی نییە (جێگرەوە): تا کۆتایی مانگ لە لیستەکەدا دەمێنێتەوە
    select w.id, w.name, q.team, q.shift, s.sort, w.job, w.title,
           case when h.team = q.team then '' else coalesce(t.name, '') end
      from (select d.worker_id, d.shift, d.team
              from (select day.worker_id, day.shift, day.team, day.present from day
                    union all select fa.worker_id, fa.shift, fa.team, fa.present from fa where fa.team is not null) d
             group by 1, 2, 3 having bool_or(d.present)) q
      join tm on tm.key = q.team
      join public.workers w on w.id = q.worker_id and w.job in ('worker', 'driver')
      join public.shifts s on s.key = q.shift
      left join ms x on x.worker_id = q.worker_id and x.shift = q.shift
      cross join lateral (select coalesce(x.team, w.team) as team) h
      left join public.teams t on t.key = h.team
     where x.worker_id is null or x.team <> q.team
  )
  select ws.id, ws.name, ws.team, ws.shift,
         string_agg(case -- لە لیستی تیمێکی تردا: تەنها ئەو ڕۆژانەی لەوێ بووە
                         when ws.home is not null
                           then case when a.team = ws.team then case when a.present then 'P' else 'A' end
                                     -- 📅 هەینی لەگەڵ شەممەکەی: شەممە لێرە بوو ← هەینییەکەشی لێرەیە
                                     when fa.team = ws.team then case when fa.present then 'P' else 'A' end
                                     else '-' end
                         -- 📅 هەینی بەپێی شەممەی دوای: نەهات ← A، هات ← P
                         when not fa.present then 'A'
                         when public.on_leave(ws.id, ws.shift, g.d::date) then 'L'
                         when fa.present then case when ws.job <> 'supervisor' and fa.team <> ws.team then 'T' else 'P' end
                         -- ئەو ڕۆژە لە تیمێکی تر کاری کردووە (جێگرەوە / گواستنەوە)؛ چاودێر لە سەرەوەی لیستی هەر تیمێکدایە
                         when a.present and ws.job <> 'supervisor' and a.team is distinct from ws.team then 'T'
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
           case when (ws.home is null or a.team = ws.team)
                 and exists (select 1 from public.duty_sessions d
                              where d.worker_id = ws.id and d.work_date = g.d::date and d.ended_early
                                and (d.shift = ws.shift or d.shift is null))
                then extract(day from g.d)::int end order by g.d), null), '{}'),
         ws.job, ws.title, nullif(ws.home, '')
    from ws
    cross join m
    cross join generate_series(m.d0, m.d1, interval '1 day') g(d)
    left join day a on a.worker_id = ws.id and a.shift = ws.shift and a.work_date = g.d::date
    left join fa on fa.worker_id = ws.id and fa.shift = ws.shift and fa.day = g.d::date
   group by ws.id, ws.name, ws.team, ws.shift, ws.sort, ws.job, ws.title, ws.home
   order by ws.team, ws.home is not null, ws.name, ws.sort;
$$;
