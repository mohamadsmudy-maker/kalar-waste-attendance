-- 🧰 «ئیشی شەفت»: ڕۆژێک کە کەسێک لە شوێن/شەفتێکی تر کار دەکات و دەبێت بە جیا حساب بکرێت.
--   • ئێوارانی لە ناکاو (گەڵابە، تەنکەر…) ← ڕیزێکی خۆی لە لیستی ئێواران (نەک ئیزافی لەسەر بەیانی).
--   • چەند ڕۆژێک کابیسە، ڕۆژانی تر سەر جادە ← دوو ڕیز؛ هەر یەکە بە نرخی خۆی.
-- یاسا: مووچەی مانگانەی ئەو کارە × ڕۆژ ÷ ٣٠، خڕکراوە بۆ نزیکترین ٢٥٠ (وەک لیستی کۆمپانیا).
--   • ئەگەر کەسەکە هەمان شەفتی بنەڕەتی هەیە: ڕۆژەکە لە ڕیزە بنەڕەتییەکە دەردەچێت (دوو جار نادرێت).
--   • هەینی و پشووی فەرمی: هەمیشە زیادەیە (ڕیزە بنەڕەتییەکە وەک خۆی دەمێنێتەوە).

create table if not exists public.work_kinds (
  id            bigserial primary key,
  shift         text not null references public.shifts(key) on update cascade,
  name          text not null check (length(btrim(name)) between 1 and 40),
  driver_title  text not null check (length(btrim(driver_title)) between 1 and 60),
  worker_title  text not null check (length(btrim(worker_title)) between 1 and 60),
  -- نرخی مانگانەی بنەڕەت (پێشنیار)؛ بەتاڵ = دەبێت لە کاتی تۆمارکردن بنووسرێت
  driver_salary numeric check (driver_salary is null or (driver_salary > 0 and driver_salary <= 10000000)),
  worker_salary numeric check (worker_salary is null or (worker_salary > 0 and worker_salary <= 10000000)),
  sort          int not null default 0,
  active        boolean not null default true,
  unique (shift, name)
);

-- تەنها ناونیشانەکان؛ نرخەکان ئەدمین دایدەنێت (ڕیپۆیەکە گشتییە)
insert into public.work_kinds (shift, name, driver_title, worker_title, sort) values
  ('evening', 'گەڵابە',   'شۆفێر گڵابە',  'ژینگەپارێز سەر گڵابە',  1),
  ('evening', 'تەنکەر',   'شۆفێر تەنکەر', 'ژینگەپارێز سەر تەنکەر', 2),
  ('evening', 'کابیسە',   'شۆفێر کابیسە', 'ژینگەپارێز سەر کابیسە', 3),
  ('evening', 'ناوبازاڕ', 'شۆفێر',        'ژینگەپارێز ناو بازاڕ',  4),
  ('morning', 'کابیسە',   'شۆفێر کابیسە', 'ژینگەپارێز سەر کابیسە', 1),
  ('morning', 'سەر جادە', 'شۆفێر',        'ژینگەپارێز',            2),
  ('morning', 'ناوبازاڕ', 'شۆفێر',        'ژینگەپارێز ناو بازاڕ',  3),
  ('morning', 'گەڵابە',   'شۆفێر گڵابە',  'ژینگەپارێز سەر گڵابە',  4),
  ('morning', 'تەنکەر',   'شۆفێر تەنکەر', 'ژینگەپارێز سەر تەنکەر', 5)
on conflict (shift, name) do nothing;

create table if not exists public.shift_work (
  id              bigserial primary key,
  worker_id       bigint not null references public.workers(id) on delete cascade,
  work_date       date not null,
  shift           text not null references public.shifts(key) on update cascade,
  kind_id         bigint references public.work_kinds(id) on delete set null,
  job             text not null check (job in ('driver', 'worker')),
  title           text not null check (length(btrim(title)) between 1 and 60),
  monthly_salary  numeric not null check (monthly_salary > 0 and monthly_salary <= 10000000),
  vehicle_id      bigint references public.vehicles(id) on delete set null,
  note            text check (note is null or length(note) <= 200),
  created_by      uuid,
  created_by_name text,
  created_at      timestamptz not null default now(),
  unique (worker_id, work_date, shift)
);
create index if not exists shift_work_date_idx on public.shift_work (work_date);

alter table public.work_kinds enable row level security;
alter table public.shift_work enable row level security;
drop policy if exists admin_read on public.work_kinds;
create policy admin_read on public.work_kinds for select using (public.is_admin());
drop policy if exists admin_read on public.shift_work;
create policy admin_read on public.shift_work for select using (public.is_admin());
revoke all on public.work_kinds, public.shift_work from anon, authenticated;
grant select on public.work_kinds, public.shift_work to authenticated;

drop trigger if exists guard_closed_month on public.shift_work;
create trigger guard_closed_month before insert or update or delete on public.shift_work
  for each row execute function public.guard_closed_month();

create or replace function public.audit_shift_work()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  r jsonb := to_jsonb(coalesce(new, old));
begin
  insert into public.audit_log (actor, actor_name, tbl, action, worker_id, summary, old_row, new_row)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'shift_work', lower(tg_op), (r->>'worker_id')::bigint,
          coalesce((select name from public.workers where id = (r->>'worker_id')::bigint) || ' — ', '')
          || public.audit_shift(r->>'shift') || ': ' || (r->>'title') || ' (' || (r->>'work_date') || ') '
          || public.audit_money(r->>'monthly_salary') || ' د.'
          || case tg_op when 'DELETE' then ' — سڕایەوە' when 'UPDATE' then ' — گۆڕا' else '' end,
          case when tg_op <> 'INSERT' then to_jsonb(old) end, case when tg_op <> 'DELETE' then to_jsonb(new) end);
  return null;
end;
$$;
revoke all on function public.audit_shift_work() from public, anon, authenticated;
drop trigger if exists audit_shift_work on public.shift_work;
create trigger audit_shift_work after insert or update or delete on public.shift_work
  for each row execute function public.audit_shift_work();

-- ═══════════════════════════════════════════════════════════════════
-- 📊 ڕاپۆرت: ڕیزی بنەڕەتی + ڕیزی ئیشی شەفت
-- ═══════════════════════════════════════════════════════════════════
do $$ begin alter type public.report_type add attribute work_title text;
exception when duplicate_column then null; end $$;
do $$ begin alter type public.report_type add attribute work_job text;
exception when duplicate_column then null; end $$;
do $$ begin alter type public.report_type add attribute rate numeric;
exception when duplicate_column then null; end $$;
do $$ begin alter type public.report_type add attribute paid_days int;
exception when duplicate_column then null; end $$;
do $$ begin alter type public.report_type add attribute moved_days int;
exception when duplicate_column then null; end $$;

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
                    when public.feature_on('pay_by_days') and rd.done
                      then greatest(0, 30 - least(30, coalesce(rec.pw, 0) + rd.n + coalesce(lv.nw, 0) + coalesce(mv.n, 0)))
                    -- مانگی ئێستا: ڕۆژە داهاتووەکان بێ پارە ناژمێردرێن
                    when public.feature_on('pay_by_days')
                      then greatest(0, least(30, rd.span) - (coalesce(rec.pwc, 0) + rd.nc + coalesce(lv.nwc, 0) + coalesce(mv.nc, 0)))
                    else coalesce(rec.a0 + rec.sat, 0) end as absent,
               case when b.pay_mode = 'attendance' and not public.feature_on('pay_by_days')
                    then coalesce(rec.sat, 0) else 0 end as sat,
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

-- لیستی فەرمی: ڕیزی ئیشی شەفت ناونیشان، پیشە، نرخ و ڕۆژی خۆی هەیە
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
                                   order by (x.work_title is not null), x.work_title, x.rate) as pick
      from public.report_rows(p_month, null) x where public.is_admin()
  ),
  first_shift as (
    select distinct on (ws.worker_id) ws.worker_id, ws.shift
      from public.worker_shifts ws join public.shifts s on s.key = ws.shift
     order by ws.worker_id, s.sort, ws.shift
  ),
  adj as (
    -- لێبڕین/ئیزافییەک بێ شەفت (یان شەفتێک کە کرێکار نییەتی) دەچێتە سەر یەکەم شەفت — وەک report_rows
    select j.*, case when exists (select 1 from public.worker_shifts x where x.worker_id = j.worker_id and x.shift = j.shift)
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
    select s.worker_id, s.shift, btrim(s.title) as title, s.monthly_salary as rate,
           string_agg(extract(day from s.work_date)::int::text, '، ' order by s.work_date) as list
      from public.shift_work s, m
     where s.work_date >= m.d0 and s.work_date < m.d1
     group by 1, 2, 3, 4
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
           case when r.days_absent > 0 then r.days_absent || ' ڕۆژ ئامادەنەبوون' end,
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
                    and d.title = r.work_title and d.rate = r.rate
   where r.active or r.days_present + r.days_absent > 0 or r.deductions + r.overtime > 0
   order by case coalesce(r.work_job, w.job) when 'staff' then 0 when 'supervisor' then 0 else 1 end,
            s.sort, w.name, r.pick;
$$;

-- ═══════════════════════════════════════════════════════════════════
-- 🎛 کۆنترۆڵی ئیشی شەفت (تەنها ئەدمین)
-- ═══════════════════════════════════════════════════════════════════

-- کەسەکان بۆ هەڵبژاردن: مووچەی ئەو شەفتە، و ئایا لەو ڕۆژانە پێشتر تۆمارکراون
create or replace function public.shift_work_people(p_shift text, p_dates date[])
returns jsonb
language sql stable security definer
set search_path = public
as $$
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
                        from public.shift_work s
                       where s.worker_id = w.id and s.shift = p_shift and s.work_date = any(p_dates)))
           order by w.name)
      from public.workers w
      left join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
     where w.active and w.job in ('worker', 'driver', 'supervisor')), '[]'::jsonb) end;
$$;

create or replace function public.shift_work_save(
  p_dates date[], p_shift text, p_kind bigint, p_items jsonb, p_vehicle bigint default null, p_note text default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  today date := (now() at time zone 'Asia/Baghdad')::date;
  d date;
  it jsonb;
  wid bigint;
  j text;
  t text;
  sal numeric;
  saved int := 0;
  replaced int := 0;
  v_note text := nullif(left(btrim(coalesce(p_note, '')), 200), '');
  me text := public.my_name();
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if p_dates is null or cardinality(p_dates) = 0 or cardinality(p_dates) > 31
     or p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) = 0
     or jsonb_array_length(p_items) > 100
     or not exists (select 1 from public.shifts where key = p_shift)
     or (p_kind is not null and not exists (select 1 from public.work_kinds where id = p_kind and shift = p_shift))
     or (p_vehicle is not null and not exists (select 1 from public.vehicles where id = p_vehicle)) then
    return jsonb_build_object('status', 'invalid');
  end if;
  foreach d in array p_dates loop
    if d is null or d > today then return jsonb_build_object('status', 'future'); end if;
    if public.month_closed(d) then
      return jsonb_build_object('status', 'closed', 'month', to_char(d, 'YYYY-MM'));
    end if;
  end loop;
  for it in select value from jsonb_array_elements(p_items) loop
    wid := nullif(it->>'worker_id', '')::bigint;
    j := it->>'job';
    t := left(btrim(coalesce(it->>'title', '')), 60);
    sal := nullif(it->>'salary', '')::numeric;
    if wid is null or not exists (select 1 from public.workers where id = wid)
       or j is null or j not in ('driver', 'worker') or t = '' or sal is null or sal <= 0 or sal > 10000000 then
      return jsonb_build_object('status', 'invalid', 'worker_id', wid);
    end if;
  end loop;

  for it in select value from jsonb_array_elements(p_items) loop
    wid := (it->>'worker_id')::bigint;
    j := it->>'job';
    t := left(btrim(it->>'title'), 60);
    sal := (it->>'salary')::numeric;
    for d in select distinct unnest(p_dates) loop
      if exists (select 1 from public.shift_work where worker_id = wid and work_date = d and shift = p_shift) then
        replaced := replaced + 1;
      else
        saved := saved + 1;
      end if;
      insert into public.shift_work (worker_id, work_date, shift, kind_id, job, title, monthly_salary,
                                     vehicle_id, note, created_by, created_by_name)
      values (wid, d, p_shift, p_kind, j, t, sal, p_vehicle, v_note, auth.uid(), me)
      on conflict (worker_id, work_date, shift) do update
        set kind_id = excluded.kind_id, job = excluded.job, title = excluded.title,
            monthly_salary = excluded.monthly_salary, vehicle_id = excluded.vehicle_id, note = excluded.note,
            created_by = excluded.created_by, created_by_name = excluded.created_by_name, created_at = now();
    end loop;
    -- یەکەم نرخ بۆ جۆرەکە دەبێتە پێشنیار (دواتر لە ڕێکخستنی جۆرەکان دەگۆڕدرێت)
    if p_kind is not null then
      update public.work_kinds
         set driver_salary = case when j = 'driver' then coalesce(driver_salary, sal) else driver_salary end,
             worker_salary = case when j = 'worker' then coalesce(worker_salary, sal) else worker_salary end
       where id = p_kind;
    end if;
  end loop;
  return jsonb_build_object('status', 'ok', 'saved', saved, 'replaced', replaced);
end;
$$;

create or replace function public.shift_work_delete(p_ids bigint[])
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare n int;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if p_ids is null or cardinality(p_ids) = 0 then return jsonb_build_object('status', 'invalid'); end if;
  if exists (select 1 from public.shift_work where id = any(p_ids) and public.month_closed(work_date)) then
    return jsonb_build_object('status', 'closed');
  end if;
  delete from public.shift_work where id = any(p_ids);
  get diagnostics n = row_count;
  return jsonb_build_object('status', 'ok', 'deleted', n);
end;
$$;

-- تۆمارەکانی مانگێک + کۆی پارەی هەر کەسێک لەو ئیشانە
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
    select s.*, w.name, w.photo, v.name as vehicle, v.plate, k.name as kind
      from public.shift_work s
      join public.workers w on w.id = s.worker_id
      left join public.vehicles v on v.id = s.vehicle_id
      left join public.work_kinds k on k.id = s.kind_id, m
     where public.is_admin() and s.work_date >= m.d0 and s.work_date < m.d1
  )
  select jsonb_build_object(
    'closed', public.month_closed(p_month),
    'rows', coalesce((select jsonb_agg(jsonb_build_object(
              'id', e.id, 'worker_id', e.worker_id, 'name', e.name, 'photo', e.photo,
              'date', e.work_date, 'shift', e.shift, 'job', e.job, 'title', e.title,
              'salary', e.monthly_salary, 'kind', e.kind, 'vehicle', e.vehicle, 'plate', e.plate,
              'note', e.note, 'by', e.created_by_name)
            order by e.work_date desc, e.shift, e.title, e.name) from e), '[]'::jsonb),
    -- پارەی هەر ڕیزێک لە لیستی مووچە (مووچە × ڕۆژ ÷ ٣٠، خڕکراوە بۆ ٢٥٠)
    'money', coalesce((select sum(round(x.rate * least(30, x.n) / 30.0 / 250) * 250)
                         from (select e.worker_id, e.shift, e.title, e.monthly_salary as rate, count(*) as n
                                 from e group by 1, 2, 3, 4) x), 0));
$$;

create or replace function public.work_kinds_list()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select case when not public.is_admin() then '[]'::jsonb else coalesce((
    select jsonb_agg(jsonb_build_object('id', id, 'shift', shift, 'name', name,
             'driver_title', driver_title, 'worker_title', worker_title,
             'driver_salary', driver_salary, 'worker_salary', worker_salary, 'active', active)
           order by shift, sort, id)
      from public.work_kinds), '[]'::jsonb) end;
$$;

create or replace function public.work_kind_save(
  p_id bigint, p_shift text, p_name text, p_driver_title text, p_worker_title text,
  p_driver_salary numeric default null, p_worker_salary numeric default null, p_active boolean default true)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  nid bigint;
  n text := btrim(coalesce(p_name, ''));
  dt text := btrim(coalesce(p_driver_title, ''));
  wt text := btrim(coalesce(p_worker_title, ''));
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if not exists (select 1 from public.shifts where key = p_shift)
     or length(n) not between 1 and 40 or length(dt) not between 1 and 60 or length(wt) not between 1 and 60
     or (p_driver_salary is not null and not (p_driver_salary > 0 and p_driver_salary <= 10000000))
     or (p_worker_salary is not null and not (p_worker_salary > 0 and p_worker_salary <= 10000000)) then
    return jsonb_build_object('status', 'invalid');
  end if;
  if exists (select 1 from public.work_kinds where shift = p_shift and name = n and id is distinct from p_id) then
    return jsonb_build_object('status', 'duplicate');
  end if;
  if p_id is null then
    insert into public.work_kinds (shift, name, driver_title, worker_title, driver_salary, worker_salary, sort, active)
    values (p_shift, n, dt, wt, p_driver_salary, p_worker_salary,
            coalesce((select max(sort) from public.work_kinds where shift = p_shift), 0) + 1, coalesce(p_active, true))
    returning id into nid;
  else
    update public.work_kinds
       set shift = p_shift, name = n, driver_title = dt, worker_title = wt,
           driver_salary = p_driver_salary, worker_salary = p_worker_salary, active = coalesce(p_active, true)
     where id = p_id returning id into nid;
    if nid is null then return jsonb_build_object('status', 'invalid'); end if;
  end if;
  return jsonb_build_object('status', 'ok', 'id', nid);
end;
$$;

revoke all on function public.shift_work_people(text, date[]),
  public.shift_work_save(date[], text, bigint, jsonb, bigint, text), public.shift_work_delete(bigint[]),
  public.shift_work_list(date), public.work_kinds_list(),
  public.work_kind_save(bigint, text, text, text, text, numeric, numeric, boolean) from public, anon;
grant execute on function public.shift_work_people(text, date[]),
  public.shift_work_save(date[], text, bigint, jsonb, bigint, text), public.shift_work_delete(bigint[]),
  public.shift_work_list(date), public.work_kinds_list(),
  public.work_kind_save(bigint, text, text, text, text, numeric, numeric, boolean) to authenticated;
