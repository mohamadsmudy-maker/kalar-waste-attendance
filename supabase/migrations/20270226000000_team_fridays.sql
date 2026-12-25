-- 🕌 تیمێک کە ڕۆژی هەینیش کار دەکات (ناوبازاڕ).
--
-- هەینی بۆ هەموو تیمەکان پشووە و پارەی پێدەدرێت. بۆ تیمێک کە هەینی کار دەکات:
--   • ئامادە بوو   ← هەینییەکەی بۆ حساب دەکرێت + یەک ڕۆژی ئیزافی
--   • ئامادە نەبوو ← تەنها هەینییەکەی (ئامادەنەبوون نییە)
-- هەر شەفتێک بە جیا: بەیانیان و ئێواران = یەک ئیزافی لە هەر یەکەیان.
--
-- friday_from: لەو ڕۆژەوەی هەڵکراوە (null = هەینی پشووە)؛ friday_to: دوا ڕۆژ، ئەگەر کوژێنرابێتەوە.
-- مانگە داخراوەکان ناگۆڕێن (لیستەکەیان هەڵگیراوە).

alter table public.teams add column if not exists friday_from date;
alter table public.teams add column if not exists friday_to   date;
comment on column public.teams.friday_from is 'ئەم تیمە لەم ڕۆژەوە هەینی کار دەکات؛ null = هەینی پشووە';
comment on column public.teams.friday_to   is 'دوا ڕۆژی کارکردن لە هەینی، ئەگەر سویچەکە کوژێنرابێتەوە';

-- مووچە: ئەو هەینییانەی مانگی هەڵکردنەکە و دواتر. هەینییەکی پێشووی هەمان مانگ کە لیستی هەیە، ئەمیش دەگرێتەوە.
create or replace function public.friday_work(p_team text, p_day date)
returns boolean language sql stable security definer set search_path = public as $$
  select extract(isodow from p_day) = 5
     and exists (select 1 from public.teams t
                  where t.key = p_team and t.friday_from is not null
                    and p_day >= date_trunc('month', t.friday_from)::date
                    and (t.friday_to is null or p_day <= t.friday_to));
$$;
revoke all on function public.friday_work(text, date) from public, anon, authenticated;

-- چاوەڕێی لیست دەکرێت؟ (ئاگاداری و ڕاپۆرتی چاودێر): تەنها لە ڕۆژی هەڵکردنەوە، نەک هەینییە پێشووەکان،
-- و نەک هەینییەک کە پشووی فەرمییە.
create or replace function public.friday_due(p_team text, p_day date)
returns boolean language sql stable security definer set search_path = public as $$
  select public.friday_work(p_team, p_day)
     and exists (select 1 from public.teams t where t.key = p_team and p_day >= t.friday_from)
     and not exists (select 1 from public.holidays h where h.day = p_day);
$$;
revoke all on function public.friday_due(text, date) from public, anon, authenticated;

-- سەرپەرشتیار سویچەکە دەگۆڕێت → 'ok' | 'forbidden' | 'invalid'
create or replace function public.set_team_friday(p_team text, p_on boolean)
returns text language plpgsql security definer set search_path = public as $$
declare
  v_today date := public.iraq_now()::date;
  v_last  date;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_on is null or not exists (select 1 from public.teams t where t.key = p_team) then return 'invalid'; end if;
  if p_on then
    -- هەمان مانگ کوژێنرابووەوە و دووبارە هەڵدەکرێتەوە: هەینییە حسابکراوەکان ناگۆڕێن
    update public.teams t
       set friday_from = case when t.friday_from is not null
                               and (t.friday_to is null or t.friday_to >= date_trunc('month', v_today)::date)
                              then t.friday_from else v_today end,
           friday_to = null
     where t.key = p_team;
  else
    -- ئەوەی تا ئێستا کاریان کردووە هەر حساب دەکرێت؛ ئەگەر لیستی ئەمڕۆ نێردرابێت، ئەمڕۆش.
    -- هەر ئەمڕۆ هەڵکرابێت (بە هەڵە): وەک ئەوەی هەرگیز هەڵنەکرابێت.
    v_last := case when public.list_sent(p_team, null, v_today) then v_today else v_today - 1 end;
    update public.teams t
       set friday_from = case when t.friday_from > v_last then null else t.friday_from end,
           friday_to   = case when t.friday_from > v_last then null else v_last end
     where t.key = p_team and t.friday_from is not null and t.friday_to is null;
  end if;
  return 'ok';
end;
$$;
revoke all on function public.set_team_friday(text, boolean) from public, anon;
grant execute on function public.set_team_friday(text, boolean) to authenticated;

-- تیمی ناوبازاڕ هەینی کار دەکات
update public.teams set friday_from = public.iraq_now()::date
 where key = 'market' and friday_from is null and friday_to is null;

-- ═══════════════════════════════════════════════════════════════════
-- 💵 مووچە: وەک پێشوو (20270225)، تەنها «ڕۆژی ئیزافی» ئێستا بەپێی تیمەکەیە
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

-- ═══════════════════════════════════════════════════════════════════
-- 🔔 لیستی نەنێردراو و ڕاپۆرتی چاودێران: هەینی تەنها بۆ ئەو تیمانە داوا دەکرێت کە کار دەکەن
-- ═══════════════════════════════════════════════════════════════════

create or replace function public.admin_alerts_data()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  t time := public.iraq_now()::time;
begin
  return jsonb_build_object(
    -- 🪪 بەڵگەنامەی بەسەرچوو یان لە ماوەی ٣٠ ڕۆژدا بەسەردەچێت (کرێکاری چالاک)
    -- هەردوو ڕووی یەک کارت یەک دەژمێردرێن (وەک لیستەکەی ئەپ)
    'expiring', (select count(distinct (wd.worker_id, wd.relation, wd.person,
                                        replace(replace(wd.title, ' - پێشەوە', ''), ' - پشتەوە', ''), wd.expires_on))
                   from public.worker_documents wd join public.workers w on w.id = wd.worker_id
                  where w.active and wd.expires_on is not null and wd.expires_on <= d + 30)
                + (select count(*) from public.vehicle_documents vd join public.vehicles v on v.id = vd.vehicle_id
                    where v.active and vd.expires_on is not null and vd.expires_on <= d + 30),
    -- 🗺️ کرێکاری سەر کار کە ئێستا لە دەرەوەی ناوچەی تیمەکەیەتی
    'outside', public.outside_now_count(),
    'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
    -- 👤 ئەکاونتی نوێ کە چاوەڕێی پەسەندکردنن
    'accounts', (select count(*) from public.profiles where role = 'pending'),
    -- 📱 کرێکار مۆبایلی گۆڕیوە و داوای ڕێگەپێدانی کردووە
    'devices', (select count(*) from public.profiles where device_request_at is not null and device_id is not null),
    'leaves', (select count(*) from public.leaves where status = 'pending'),
    'overtime', (select count(*) from public.adjustments where status = 'pending'),
    'faces', (select count(*) from public.workers where face_status = 'pending'),
    'complaints', (select count(*) from public.complaints where status = 'open'),
    'repairs', (select count(*) from public.vehicle_repairs where status = 'open'),
    -- 🚛 گۆڕینی سەیارەی چاوەڕوانی پەسەندکردن (ئەمڕۆ)
    'swaps', (select count(*) from public.vehicle_swaps where status = 'pending' and work_date >= d),
    -- 📦 بەشی کەرەستە کە زیاتر لە ٣ ڕۆژە لای چاودێرە و دابەش نەکراوە
    'lots', (select count(*) from public.store_lots
              where closed_at is null and qty > given and at < now() - interval '3 days'),
    'mocked', (select count(distinct d2.worker_id) from public.duty_sessions d2
                where d2.work_date = d
                  and (d2.mocked or exists (select 1 from public.locations l where l.session_id = d2.id and l.mocked))),
    'gps_off', (select count(distinct g.worker_id) from public.location_gaps(d) g where g.kind = 'gps_off'),
    'silent', (select count(*) from public.location_gaps(d) g where g.kind = 'silent'),
    'together', (select count(*) from public.together_events e where e.work_date = d),
    'missed_checks', (select count(*) from public.presence_checks c
                       join public.duty_sessions d3 on d3.id = c.session_id
                      where d3.work_date = d and c.answered_at is null
                        and now() > c.requested_at + make_interval(mins => c.window_minutes)),
    -- تیم/شەفتێک کە کۆتا کاتی ئامادەنەبوونی تێپەڕیوە و نەنێردراوە (هەینی و پشوو نا)
    'not_submitted', (select coalesce(jsonb_agg(tm.name || ' — ' || s.name), '[]')
                        from public.team_shift_hours h
                        join public.teams tm on tm.key = h.team
                        join public.shifts s on s.key = h.shift
                       where h.deadline is not null and t > h.deadline and (public.rest_day(d) is null or public.friday_due(h.team, d))
                         and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                      where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                         and not exists (select 1 from public.submissions sb
                                          where sb.team = h.team and sb.shift = h.shift and sb.work_date = d)));
end;
$$;

create or replace function public.supervisor_report(p_month date default null)
returns table (team text, team_name text, shift text, shift_name text, supervisors text,
               expected int, on_time int, late int, missing int, avg_late_minutes int,
               absences int, deductions int, deduction_amount numeric)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', coalesce(p_month, public.iraq_now()::date))::date as a
  ),
  days as (
    select g::date as d, public.rest_day(g::date) is not null as rest
      from m, generate_series(m.a, (m.a + interval '1 month - 1 day')::date, interval '1 day') g
     where g::date <= public.iraq_now()::date
  ),
  -- ڕۆژەکان لە یەکەم ناردنی ئەو تیم/شەفتە دەژمێردرێن (شەفتی نوێ یان پێش دەستپێکردنی ئەپ «نەنێردراو» نییە)؛
  -- ئەگەر هەرگیز نەینێردبێت، لە یەکەم ناردنی هەر تیمێکەوە
  ts as (
    select h.team, h.shift, h.deadline,
           coalesce((select min(sb.work_date) from public.submissions sb where sb.team = h.team and sb.shift = h.shift),
                    (select min(sb.work_date) from public.submissions sb),
                    public.iraq_now()::date) as since
      from public.team_shift_hours h
     where exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                    where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
  ),
  due as (
    select ts.team, ts.shift, ts.deadline, days.d from ts cross join days
     where days.d >= ts.since
       and (not days.rest or public.friday_due(ts.team, days.d))
       and (days.d < public.iraq_now()::date
        or (ts.deadline is not null and public.iraq_now()::time > ts.deadline))
  ),
  j as (
    select due.*, sb.submitted_at, sb.submitted_by_name,
           (sb.submitted_at at time zone 'Asia/Baghdad') as local_at
      from due left join public.submissions sb
        on sb.team = due.team and sb.shift = due.shift and sb.work_date = due.d
  ),
  agg as (
    select j.team, j.shift, count(*)::int as expected,
           count(*) filter (where j.submitted_at is not null and j.local_at::date = j.d
                              and (j.deadline is null or j.local_at::time <= j.deadline))::int as on_time,
           count(*) filter (where j.submitted_at is not null and not (j.local_at::date = j.d
                              and (j.deadline is null or j.local_at::time <= j.deadline)))::int as late,
           count(*) filter (where j.submitted_at is null)::int as missing,
           round(avg(extract(epoch from (j.local_at - (j.d + coalesce(j.deadline, time '23:59')))) / 60)
                 filter (where j.submitted_at is not null and j.local_at > j.d + coalesce(j.deadline, time '23:59')))::int
             as avg_late,
           string_agg(distinct j.submitted_by_name, '، ') as sups
      from j group by j.team, j.shift
  )
  select agg.team, tm.name, agg.shift, s.name, coalesce(agg.sups, ''),
         agg.expected, agg.on_time, agg.late, agg.missing, agg.avg_late,
         (select count(*)::int from public.attendance at, m
           where at.team = agg.team and at.shift = agg.shift and not at.present
             and at.work_date >= m.a and at.work_date < m.a + interval '1 month'),
         (select count(*)::int from public.adjustments ad, m
           where ad.kind = 'deduction' and ad.status = 'approved' and ad.shift = agg.shift and public.shift_team(ad.worker_id, ad.shift) = agg.team
             and ad.work_date >= m.a and ad.work_date < m.a + interval '1 month'),
         (select coalesce(sum(ad.amount), 0) from public.adjustments ad, m
           where ad.kind = 'deduction' and ad.status = 'approved' and ad.shift = agg.shift and public.shift_team(ad.worker_id, ad.shift) = agg.team
             and ad.work_date >= m.a and ad.work_date < m.a + interval '1 month')
    from agg join public.teams tm on tm.key = agg.team join public.shifts s on s.key = agg.shift
   where public.is_admin()
   order by agg.missing + agg.late desc, tm.name, s.name;
$$;
