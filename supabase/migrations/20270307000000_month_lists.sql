-- 📋 لیستی مانگ: هەر کەسێک ڕۆژێک کاری کردبێت، تا کۆتایی مانگ ناوی لە لیستەکەدا دەمێنێتەوە.
--
--   • جێگرەوە (٣ ڕۆژ جادە، ٢ ڕۆژ کابیسە، ٢٠ ڕۆژ جادە): لە لیستی غیاباتی کابیسەدا تەنها ئەو ڕۆژانەیە کە هێنراوە.
--     لە لیستی مووچەدا دوو ڕیزی هەیە: ڕۆژەکانی کابیسە بە نرخی کابیسە — خۆکار، بێ تۆمارکردنی دەستی.
--     نرخی کەمتر مووچەکەی کەم ناکاتەوە، و تۆماری دەستیی «کۆنترۆڵی شەفت» بۆ هەمان ڕۆژ لە پێشترە.
--   • وازی هێنا، تازە دەستی پێکرد یان گەڕایەوە: تەنها هەینی و پشووەکانی ناو ماوەی کارکردنی پارەیان هەیە
--     (پێشتر کەسێک کە ٣ ڕۆژ کاری کردبوو، پارەی هەموو هەینییەکانی مانگیشی وەردەگرت).
--   • شەفتێک لە پرۆفایل لابرا (بۆ نموونە ئێوارانێکی کاتی): وەک وازهێنان لەو شەفتە؛ ڕۆژە کارکردووەکانی ئەو مانگە ون نابن.
--   • خشتەی مانگ: کەسێک کە لە تیمێکی تر کاری کردووە، لە لیستی ئەو تیمەشدا دەردەکەوێت.
-- مانگە داخراوەکان ناگۆڕێن (لیستەکەیان هەڵگیراوە).

-- ═══════════════════════════════════════════════════════════════════
-- ١. ماوەی کارکردن: دەستپێک، وازهێنان، گەڕانەوە
-- ═══════════════════════════════════════════════════════════════════

alter table public.workers add column if not exists back_on date;
comment on column public.workers.back_on is 'دوای وازهێنان لەم ڕۆژەوە گەڕاوەتەوە (خۆکار)';

alter table public.worker_shifts add column if not exists since date;
alter table public.worker_shifts alter column since set default (now() at time zone 'Asia/Baghdad')::date;
comment on column public.worker_shifts.since is 'ئەم شەفتە لەم ڕۆژەوە زیاد کراوە (خۆکار)؛ بەتاڵ = لەگەڵ کەسەکە';

-- شەفتە کۆنەکان: بەرواری زیادکردنیان لە تۆماری گۆڕانکارییەکانەوە
update public.worker_shifts ws
   set since = l.d
  from (select a.worker_id, a.new_row->>'shift' as shift, max((a.at at time zone 'Asia/Baghdad')::date) as d
          from public.audit_log a
         where a.tbl = 'worker_shifts' and a.action = 'insert'
         group by 1, 2) l
 where ws.since is null and l.worker_id = ws.worker_id and l.shift = ws.shift;

-- شەفتە لابراوەکان: تا کۆتایی ئەو مانگە بۆ لیست و مووچە پێویستن
create table if not exists public.ended_shifts (
  worker_id      bigint not null references public.workers(id) on delete cascade,
  shift          text not null references public.shifts(key) on update cascade,
  monthly_salary numeric(12, 0) not null,
  currency       text not null default 'IQD',
  team           text references public.teams(key) on update cascade,
  since          date,
  ended_on       date not null,
  primary key (worker_id, shift)
);
alter table public.ended_shifts enable row level security;
revoke all on public.ended_shifts from anon, authenticated;

create or replace function public.workers_back_on()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  -- هەر ئەمڕۆ بە هەڵە لابرابێت و گەڕابێتەوە: وەک ئەوەی هیچ ڕووی نەدابێت
  if new.active and not old.active
     and ((old.removed_at at time zone 'Asia/Baghdad')::date < public.iraq_now()::date or old.removed_at is null) then
    new.back_on := public.iraq_now()::date;
  end if;
  return new;
end;
$$;
revoke all on function public.workers_back_on() from public, anon, authenticated;
drop trigger if exists workers_back_on on public.workers;
create trigger workers_back_on before update of active on public.workers
  for each row execute function public.workers_back_on();

create or replace function public.shift_dates()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare v_today date := public.iraq_now()::date;
begin
  if tg_op = 'DELETE' then
    insert into public.ended_shifts (worker_id, shift, monthly_salary, currency, team, since, ended_on)
    select old.worker_id, old.shift, old.monthly_salary, old.currency, old.team, old.since, v_today
      from public.workers w where w.id = old.worker_id      -- کەسەکە خۆی نەسڕاوەتەوە
    on conflict (worker_id, shift) do update
      set monthly_salary = excluded.monthly_salary, currency = excluded.currency, team = excluded.team,
          since = excluded.since, ended_on = excluded.ended_on;
    return old;
  end if;
  -- هەر ئەمڕۆ بە هەڵە لابرابێت و گەڕابێتەوە: دەستپێکە کۆنەکەی
  if exists (select 1 from public.ended_shifts e
              where e.worker_id = new.worker_id and e.shift = new.shift and e.ended_on = v_today) then
    select e.since into new.since from public.ended_shifts e
     where e.worker_id = new.worker_id and e.shift = new.shift;
  end if;
  return new;
end;
$$;
revoke all on function public.shift_dates() from public, anon, authenticated;
drop trigger if exists shift_dates on public.worker_shifts;
create trigger shift_dates before insert or delete on public.worker_shifts
  for each row execute function public.shift_dates();

-- شەفتەکانی هەر کەسێک لەم ماوەیەدا: ئێستا هەیانە، یان لابراون بەڵام لەم ماوەیەدا کاریان تێدا کردووە.
--   ended: لەم ماوەیەدا لابراوە • ord = ١: شەفتی سەرەکی (لێبڕین و خواردن دەچنە سەری)
create or replace function public.month_shifts(p_from date, p_to date, p_worker bigint default null)
returns table (worker_id bigint, shift text, monthly_salary numeric, currency text, team text,
               started_on date, gone_on date, ended boolean, ord int)
language sql stable security definer
set search_path = public
as $$
  with s as (
    select ws.worker_id, ws.shift, ws.monthly_salary, ws.currency, ws.team, ws.since, null::date as ended_on
      from public.worker_shifts ws
     where p_worker is null or ws.worker_id = p_worker
    union all
    select e.worker_id, e.shift, e.monthly_salary, e.currency, e.team, e.since, e.ended_on
      from public.ended_shifts e
     where (p_worker is null or e.worker_id = p_worker)
       and not exists (select 1 from public.worker_shifts ws where ws.worker_id = e.worker_id and ws.shift = e.shift)
       and exists (select 1 from public.workers w where w.id = e.worker_id and w.pay_mode = 'attendance')
       and exists (select 1 from public.attendance a
                    where a.worker_id = e.worker_id and a.shift = e.shift and a.present
                      and a.work_date >= p_from and a.work_date < p_to)
  ),
  x as (
    select s.worker_id, s.shift, s.monthly_salary, s.currency, coalesce(s.team, w.team) as team,
           -- شەفتێک کە دواتر زیادکراوە، لە ڕۆژی زیادکردنییەوە دەست پێدەکات
           case when s.since > c.day then greatest(s.since, h.day) else h.day end as started_on,
           least(s.ended_on, case when not w.active
                                  then coalesce((w.removed_at at time zone 'Asia/Baghdad')::date, c.day) end) as gone_on,
           coalesce(s.ended_on < p_to, false) as ended
      from s
      join public.workers w on w.id = s.worker_id
      cross join lateral (select (w.created_at at time zone 'Asia/Baghdad')::date as day) c
      cross join lateral (select coalesce(w.hire_date, c.day) as day) h
  )
  select x.worker_id, x.shift, x.monthly_salary, x.currency, x.team, x.started_on, x.gone_on, x.ended,
         row_number() over (partition by x.worker_id order by x.ended, x.started_on >= p_to, k.sort, x.shift)::int
    from x join public.shifts k on k.key = x.shift;
$$;
revoke all on function public.month_shifts(date, date, bigint) from public, anon, authenticated;

-- هەینی و پشووەکانی دەرەوەی ماوەی کارکردن: پێش دەستپێکردن، دوای دوا ڕۆژی کار، یان لە نێوان وازهێنان و گەڕانەوەدا.
-- تەنها ئەو کەسانەی لەم ماوەیەدا گۆڕانیان هەیە؛ ئەوانی تر هیچ ڕیزێکیان نییە.
create or replace function public.rest_days_out(p_from date, p_to date, p_worker bigint default null)
returns table (worker_id bigint, shift text, day date)
language sql stable security definer
set search_path = public
as $$
  with e as (
    select ms.worker_id as id, ms.shift, ms.started_on, greatest(ms.started_on, w.back_on) as since, ms.gone_on as gone
      from public.month_shifts(p_from, p_to, p_worker) ms
      join public.workers w on w.id = ms.worker_id
     where greatest(ms.started_on, w.back_on) > p_from or ms.gone_on < p_to
  ),
  worked as (
    select e.id, e.shift, a.work_date as d
      from e join public.attendance a on a.worker_id = e.id and a.shift = e.shift and a.present
     where a.work_date >= p_from and a.work_date < p_to
    union
    select e.id, e.shift, s.work_date
      from e join public.shift_work s on s.worker_id = e.id and s.shift = e.shift
     where s.work_date >= p_from and s.work_date < p_to
    union
    select e.id, e.shift, g.d::date
      from e join public.leaves l on l.worker_id = e.id and l.status = 'approved' and (l.shift is null or l.shift = e.shift),
           generate_series(greatest(l.from_date, p_from), least(l.to_date, p_to - 1, e.gone), interval '1 day') g(d)
  ),
  k as (
    select e.id, e.shift, e.started_on, e.since, e.gone,
           min(k.d) as first_d, max(k.d) as last_d,
           max(k.d) filter (where k.d < e.since) as last_before
      from e left join worked k on k.id = e.id and k.shift = e.shift
     group by 1, 2, 3, 4, 5
  )
  select k.id, k.shift, r.d
    from k,
         (select g.d::date as d from generate_series(p_from, p_to - 1, interval '1 day') g(d)
           where public.rest_day(g.d::date) is not null) r
   where not (
         -- دەستی پێکردووە: لە ڕۆژی دامەزراندن/گەڕانەوە بەدواوە، یان لە نێوان ڕۆژە کارکردووەکانی پێش ئەوەدا
         (r.d >= k.since
          or coalesce(r.d >= case when k.started_on <= p_from then p_from else k.first_d end and r.d <= k.last_before, false))
         -- وازی نەهێناوە: یان ئەم پشووە پێش دوا ڕۆژی کارکردنیەتی
     and (k.gone is null or k.gone >= p_to or coalesce(r.d <= k.last_d, false)));
$$;
revoke all on function public.rest_days_out(date, date, bigint) from public, anon, authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- ٢. ئیشی شەفت = تۆمارەکانی ئەدمین + ڕۆژانی جێگرەوە (خۆکار)
-- ═══════════════════════════════════════════════════════════════════

--   team: تیمی خۆی؛ بۆ جێگرەوە: ئەو تیمەی بۆی هێنراوە (ڕیزەکەی لە لیستی ئەو تیمەدا دەردەکەوێت)
create or replace function public.work_days(p_from date, p_to date, p_worker bigint default null)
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
revoke all on function public.work_days(date, date, bigint) from public, anon, authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- ٣. 💵 مووچە: وەک پێشوو (20270226)، لەگەڵ ڕۆژانی جێگرەوە و ماوەی کارکردن
-- ═══════════════════════════════════════════════════════════════════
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
  ms as (
    -- شەفتەکانی ئەم مانگە (ئەوانەشی لەم مانگەدا لابراون)
    select s.* from m, lateral public.month_shifts(m.d0, m.d1, p_worker) s
  ),
  sw as (
    -- ئیشی شەفتی ئەم مانگە (تۆماری ئەدمین و ڕۆژانی جێگرەوە)؛ standing = هەمان شەفتی بنەڕەتی هەیە
    select s.*, public.rest_day(s.work_date) is not null as rest,
           exists (select 1 from ms x
                    where x.worker_id = s.worker_id and x.shift = s.shift) as standing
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
           (public.friday_work(a.team, a.work_date) or (select public.feature_on('rest_day_overtime'))) as extra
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
           count(*) filter (where x.missed and not x.rest and extract(isodow from x.work_date) = 6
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
           count(*)::int as n,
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
               coalesce(mv.n, 0) as moved_raw) c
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
    select w.id, w.name, t.team, t.shift, w.active,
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
   order by team, name, worker_id, ord, shift;
$$;

create or replace function public.payroll_live(p_month date)
returns table (worker_id bigint, name text, job text, title text, foreign_worker boolean, phone text, team text,
               shift text, monthly_salary numeric, days_absent int, days_leave int, work_days int,
               daily numeric, overtime_days numeric, overtime numeric, deductions numeric,
               net numeric, notes text, food numeric, overtime_money numeric, payroll_group text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1
  ),
  r as (
    select x.*, row_number() over (partition by x.worker_id, x.shift
                                   order by (x.work_title is not null), x.work_title, x.rate, x.team) as pick
      from public.report_rows(p_month, null) x where public.is_admin()
  ),
  ms as (
    select x.* from m, lateral public.month_shifts(m.d0, m.d1) x
  ),
  first_shift as (
    select ms.worker_id, ms.shift from ms where ms.ord = 1
  ),
  adj as (
    -- لێبڕین/ئیزافییەک بێ شەفت (یان شەفتێک کە کرێکار نییەتی) دەچێتە سەر یەکەم شەفت — وەک report_rows
    select j.*, case when exists (select 1 from ms x where x.worker_id = j.worker_id and x.shift = j.shift)
                       or exists (select 1 from public.shift_work x, m
                                   where x.worker_id = j.worker_id and x.shift = j.shift
                                     and x.work_date >= m.d0 and x.work_date < m.d1)
                     then j.shift else f.shift end as eff_shift,
           f2.title as reason
      from public.adjustments j
      join first_shift f on f.worker_id = j.worker_id
      left join public.fine_reasons f2 on f2.id = j.reason_id, m
     where j.work_date >= m.d0 and j.work_date < m.d1 and j.status = 'approved'
  ),
  agg as (
    select a.worker_id, a.eff_shift,
           coalesce(sum(a.days) filter (where a.kind = 'overtime'), 0) as ot_days,
           -- پاداشت: ئیزافی بە پارە (نەک بە ڕۆژ)
           coalesce(sum(a.amount) filter (where a.kind = 'overtime' and a.days is null), 0) as ot_money,
           string_agg(
             case when a.kind = 'overtime'
                  then 'ئیزافی ' || coalesce(trim_scale(a.days)::text || ' ڕۆژ', to_char(a.amount, 'FM999,999,999'))
                  else coalesce(a.reason, 'لێبڕین') || ' ' || to_char(a.amount, 'FM999,999,999') end
             || coalesce(' (' || nullif(btrim(a.note), '') || ')', ''),
             '، ' order by a.work_date, a.id) as txt
      from adj a
     group by 1, 2
  ),
  days as (
    -- ڕۆژەکانی ئیشی شەفت بۆ تێبینی («ڕۆژانی ٣، ١٢»)
    select s.worker_id, s.shift, s.team, s.title, s.monthly_salary as rate,
           string_agg(extract(day from s.work_date)::int::text, '، ' order by s.work_date) as list
      from m, lateral public.work_days(m.d0, m.d1) s
     group by 1, 2, 3, 4, 5
  )
  select r.worker_id, r.name, coalesce(r.work_job, w.job),
         coalesce(r.work_title, nullif(btrim(w.title), ''), case w.job
           when 'driver' then 'شۆفێر'
           -- چاودێر: تیمەکانی کە چاودێرییان دەکات (نەک تیمی «چاودێران»)
           when 'supervisor' then coalesce('چاودێر/' || (select string_agg(t.name, '+' order by t.sort)
                                                            from public.supervisor_teams st
                                                            join public.profiles p on p.id = st.user_id
                                                            join public.teams t on t.key = st.team
                                                           where p.worker_id = w.id), 'چاودێر')
           when 'staff' then 'ستاف'
           else 'ژینگەپارێز' end),
         w.foreign_worker, w.phone, r.team, r.shift, r.rate,
         r.days_absent, r.days_leave, r.paid_days,
         round(r.rate / 30.0), coalesce(agg.ot_days, 0) + r.rest_days_worked, r.overtime, r.deductions, r.net,
         nullif(concat_ws('، ',
           case when r.work_title is not null then 'ڕۆژانی ' || d.list end,
           case when r.salary_usd is not null then
             case when r.usd_rate is null then '⚠️ نرخی دۆلار بۆ ئەم مانگە دیاری نەکراوە'
                  else trim_scale(r.salary_usd)::text || '$ × ' ||
                       case when r.usd_rate = trunc(r.usd_rate) then to_char(r.usd_rate, 'FM999,999')
                            else to_char(r.usd_rate, 'FM999,999.0#') end end end,
           case when r.work_title is null and w.pay_mode = 'attendance' and not ms.ended
                 and ms.started_on > m.d0 and ms.started_on < m.d1
                then 'لە ڕۆژی ' || extract(day from ms.started_on)::int || ' دەستی پێکردووە' end,
           case when r.work_title is not null then null
                when ms.ended and w.active then 'ئەم شەفتەی نەماوە'
                when ms.gone_on < m.d1 then 'وازی هێناوە' end,
           case when miss.n > 0 then miss.n || ' ڕۆژ ئامادەنەبوون' end,
           case when r.moved_days > 0 then r.moved_days || ' ڕۆژ لە شوێنی تر' end,
           case when r.saturday_penalty > 0 then r.saturday_penalty || ' هەینی بە هۆی ئامادەنەبوونی شەممە' end,
           case when r.rest_days_worked > 0 then r.rest_days_worked || ' ڕۆژ کار لە هەینی/پشوو' end,
           case when r.days_leave > 0 then r.days_leave || ' ڕۆژ مۆڵەت' end,
           agg.txt), ''),
         r.food, coalesce(agg.ot_money, 0),
         case when r.work_title is null then nullif(btrim(w.payroll_group), '') end
    from r
    join public.workers w on w.id = r.worker_id
    join public.shifts s on s.key = r.shift
    -- لێبڕین و ئیزافی تەنها لەسەر یەک ڕیزی هەر شەفتێک دەنووسرێن
    left join agg on agg.worker_id = r.worker_id and agg.eff_shift = r.shift and r.pick = 1
    left join days d on r.work_title is not null and d.worker_id = r.worker_id and d.shift = r.shift
                    and d.team = r.team and d.title = r.work_title and d.rate = r.rate
    left join ms on ms.worker_id = r.worker_id and ms.shift = r.shift
    cross join m
    -- ڕۆژی بێ پارە (days_absent) هەموو کات ئامادەنەبوون نییە: پێش دەستپێکردن و دوای وازهێنان ناژمێردرێن
    cross join lateral (
      select case when r.work_title is not null then 0
                  when ms.gone_on < m.d1
                    then (select count(*) from public.attendance a
                           where a.worker_id = r.worker_id and a.shift = r.shift and not a.present
                             and a.work_date >= m.d0 and a.work_date < m.d1 and public.rest_day(a.work_date) is null
                             and not public.on_leave(a.worker_id, a.shift, a.work_date))
                  when ms.started_on > m.d0 and public.feature_on('pay_by_days')
                    then greatest(0, r.days_absent - (least(ms.started_on, greatest(m.d0, public.iraq_now()::date)) - m.d0))
                  else r.days_absent end as n) miss
   where r.active or r.days_present + r.days_absent > 0 or r.deductions + r.overtime > 0
   order by case coalesce(r.work_job, w.job) when 'staff' then 0 when 'supervisor' then 0 else 1 end,
            s.sort, w.name, r.pick;
$$;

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
  wd as (
    select s.worker_id, s.shift, s.title, s.monthly_salary as rate, least(30, count(*)) as days
      from public.work_days(m, (m + interval '1 month')::date, p_worker) s
     group by s.worker_id, s.shift, s.team, s.title, s.monthly_salary
  ),
  ms as (
    select s.worker_id, s.shift from public.month_shifts(m, (m + interval '1 month')::date, p_worker) s where s.ended
  ),
  k as (
    select o.*,
           -- ڕیزی دووەمی هەمان شەفت (هەینی، گواستنەوە) یان ئیشی شەفت ← وەک کارێکی جیا
           row_number() over (partition by o.wid, o.shift order by o.days desc, o.rate desc, o.ord) > 1
             or exists (select 1 from wd
                         where wd.worker_id = o.wid and wd.shift = o.shift and wd.title = o.title
                           and wd.rate = o.rate and wd.days = o.days) as extra,
           case when o.days >= 30 then o.rate else round(o.rate * o.days / 30.0 / 250) * 250 end as base
      from o
  ),
  v as (
    -- پارەی ڕۆژەکان؛ ئەوەی تری net ئیزافییە (کۆی ڕیزەکە هەمیشە هەر net ـەکەیە)
    select k.*, least(k.base, k.net + k.ded - k.food) as part from k
  )
  select v.wid, v.name, v.team, v.shift,
         coalesce((select w.active from public.workers w where w.id = v.wid), true)
           and (v.extra or not exists (select 1 from ms where ms.worker_id = v.wid and ms.shift = v.shift)),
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
  ro as (
    select o.shift, o.day
      from w, m, lateral public.rest_days_out(m.d0, m.d1, w.worker_id) o
     where o.shift = w.shift
  ),
  u0 as (
    select d.day, w.shift, a.present is false as missed, coalesce(a.note, '') as note, false as early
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
    select a.work_date - 1, w.shift, true, 'شەممەی دوای نەهاتوویت', false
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
       and not exists (select 1 from ro where ro.shift = w.shift and ro.day = a.work_date - 1)
    union all
    -- هەینی و پشووی پێش دەستپێکردن
    select ro.day, ro.shift, false, 'پێش دەستپێکردنت', true
      from ro, m
     where ro.day < m.today and public.feature_on('pay_by_days')
  ),
  u as (
    select u0.day, u0.shift,
           case when u0.missed then 'absent' else 'no_record' end as kind,
           u0.note,
           count(*) over (partition by u0.shift)
             - case when u0.early then 0 else count(*) filter (where u0.early) over (partition by u0.shift) end as total,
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

-- ═══════════════════════════════════════════════════════════════════
-- ٤. 🧰 کۆنترۆڵی شەفت: ڕۆژانی جێگرەوەش پیشان دەدات (تەنها بینین)
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.shift_work_list(p_month date)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1
  ),
  e as (
    -- auto: ڕۆژانی جێگرەوە لە لیستی ئامادەبوونەوە؛ ژمارەی نەرێنی = تۆماری ڕاستەقینەی نییە، ناسڕێتەوە
    select coalesce(s.id, -row_number() over (order by s.work_date, s.worker_id, s.shift)) as id,
           s.worker_id, s.work_date, s.shift, s.team, s.job, s.title, s.monthly_salary, s.note, s.created_by_name, s.auto,
           w.name, w.photo, v.name as vehicle, v.plate, k.name as kind
      from m
      cross join lateral public.work_days(m.d0, m.d1) s
      join public.workers w on w.id = s.worker_id
      left join public.vehicles v on v.id = s.vehicle_id
      left join public.work_kinds k on k.id = s.kind_id
     where public.is_admin()
  )
  select jsonb_build_object(
    'closed', public.month_closed(p_month),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
              'id', e.id, 'worker_id', e.worker_id, 'name', e.name, 'photo', e.photo,
              'date', e.work_date, 'shift', e.shift, 'job', e.job, 'title', e.title,
              'salary', e.monthly_salary, 'kind', e.kind, 'vehicle', e.vehicle, 'plate', e.plate,
              'note', e.note, 'by', e.created_by_name, 'auto', e.auto)
            order by e.work_date desc, e.shift, e.title, e.name) from e), '[]'::jsonb),
    -- پارەی هەر ڕیزێک لە لیستی مووچە (مووچە × ڕۆژ ÷ ٣٠، خڕکراوە بۆ ٢٥٠)
    'money', coalesce((select sum(round(x.rate * least(30, x.n) / 30.0 / 250) * 250)
                         from (select e.worker_id, e.shift, e.team, e.title, e.monthly_salary as rate, count(*) as n
                                 from e group by 1, 2, 3, 4, 5) x), 0));
$$;

create or replace function public.shift_work_people(p_shift text, p_dates date[])
returns jsonb
language sql stable security definer
set search_path = public
as $$
  with wd as (
    select s.worker_id, s.work_date, s.title
      from public.work_days((select min(d) from unnest(p_dates) d), (select max(d) + 1 from unnest(p_dates) d)) s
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
-- ٥. 📋 خشتەی مانگ: P ئامادە • A ئامادەنەبوون • L مۆڵەت • T لە تیمێکی تر • - تۆمار نییە
--    borrowed_from: تیمی خۆی (تەنها بۆ کەسێک کە لە لیستی تیمێکی تردایە)
-- ═══════════════════════════════════════════════════════════════════
drop function if exists public.month_grid(date, text, boolean);
create or replace function public.month_grid(p_month date, p_team text default null, p_supervisors boolean default false)
returns table (worker_id bigint, name text, team text, shift text, codes text, early int[], job text, title text,
               borrowed_from text)
language sql stable security definer
set search_path = public
as $$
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
      from (select day.worker_id, day.shift, day.team from day group by 1, 2, 3 having bool_or(day.present)) q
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
                           then case when a.team = ws.team then case when a.present then 'P' else 'A' end else '-' end
                         when public.on_leave(ws.id, ws.shift, g.d::date) then 'L'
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
   group by ws.id, ws.name, ws.team, ws.shift, ws.sort, ws.job, ws.title, ws.home
   order by ws.team, ws.home is not null, ws.name, ws.sort;
$$;
revoke all on function public.month_grid(date, text, boolean) from public, anon;
grant execute on function public.month_grid(date, text, boolean) to authenticated;
