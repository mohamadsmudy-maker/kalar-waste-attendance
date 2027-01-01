-- 💵 هەموو ڕۆژەکانی مانگ هات ← مووچەی تەواو: ٢٨، ٢٩، ٣٠ و ٣١ ڕۆژ
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep62 as select key, value from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) values ('features', '{}') on conflict (key) do nothing;
update app_settings set value = value || '{"pay_by_days": true, "rest_day_overtime": false, "saturday_takes_friday": true}' where key = 'features';

insert into teams (key, name) values ('fmpa', 'جادەی شوبات'), ('fmpb', 'کابیسەی شوبات');
insert into workers (id, team, name, job, title, foreign_worker, hire_date, created_at)
select v.id, v.team, v.name, 'worker', v.title, false, v.hired::date, coalesce(v.hired, '2022-01-01')::date
  from (values (6201, 'fmpa', 'هەمووی هات', 'ژینگەپارێز', null), (6202, 'fmpa', 'یەک ڕۆژ نەهات', 'ژینگەپارێز', null),
               (6203, 'fmpa', 'سێ ڕۆژ مۆڵەت', 'ژینگەپارێز', null), (6204, 'fmpa', 'دە ڕۆژ کابیسە', 'ژینگەپارێز', null),
               (6205, 'fmpa', 'لە نیوەی مانگەوە', 'ژینگەپارێز', '2025-02-15'), (6206, 'fmpa', 'هیچ نەهات', 'ژینگەپارێز', null),
               (6207, 'fmpa', 'لە ١١ی ئازارەوە', 'ژینگەپارێز', '2025-03-11'), (6208, 'fmpa', 'نیوەی هات', 'ژینگەپارێز', null),
               (6209, 'fmpa', 'دوو ڕۆژ نەهات', 'ژینگەپارێز', null), (6210, 'fmpa', 'ڕۆیشت', 'ژینگەپارێز', null),
               (6211, 'fmpb', 'کابیسەی یەک', 'سەر کابیسە', null)) v(id, team, name, title, hired);
insert into worker_shifts (worker_id, shift, monthly_salary, since)
select id, 'morning', case team when 'fmpb' then 360000 else 300000 end, coalesce(hire_date, '2022-01-01') from workers where id between 6201 and 6211;
-- ٢/٢٠٢٤ = ٢٩ ڕۆژ، ٢/٢٠٢٥ = ٢٨، ٣/٢٠٢٥ = ٣١، ٤/٢٠٢٥ = ٣٠
insert into attendance (worker_id, team, shift, work_date, present)
select w.id, w.team, 'morning', d::date,
       not (w.id = 6206 or (w.id = 6208 and d >= '2025-03-16') or (w.id = 6209 and d::date in ('2025-03-04', '2025-03-05')) or (w.id = 6202 and d::date in ('2024-02-06', '2025-02-04', '2025-03-04', '2025-04-08')))
  from workers w, generate_series('2024-02-01'::date, '2025-05-10'::date, interval '1 day') d
 where w.id between 6201 and 6211 and rest_day(d::date) is null
   and (d < '2024-03-10' or d >= '2025-02-01') and (w.hire_date is null or d >= w.hire_date)
   and not (w.id = 6210 and d > '2025-03-20') and not (w.id = 6203 and d::date between '2025-02-10' and '2025-02-12');
update workers set active = false, removed_at = '2025-03-20 12:00+03' where id = 6210;
insert into leaves (worker_id, from_date, to_date, status) values (6203, '2025-02-10', '2025-02-12', 'approved');
insert into assignments (worker_id, from_team, to_team, work_date, shift)
select 6204, 'fmpa', 'fmpb', d::date, 'morning' from generate_series('2025-02-08'::date, '2025-02-16'::date, interval '1 day') d where rest_day(d::date) is null;
update attendance a set team = g.to_team from assignments g where g.worker_id = a.worker_id and g.work_date = a.work_date and a.worker_id = 6204;

create or replace function t.pay62(p_worker bigint, p_month date) returns text language sql as $$
  select work_days || ' ' || days_absent || ' ' || net from payroll(p_month) where worker_id = p_worker and team = 'fmpa' $$;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.pay62(6201, '2025-02-01') = '30 0 300000', '28 days, came every day: the full salary');
select t.check(t.pay62(6201, '2024-02-01') = '30 0 300000', '29 days: the same');
select t.check(t.pay62(6201, '2025-04-01') = '30 0 300000', '30 days: the same');
select t.check(t.pay62(6201, '2025-03-01') = '30 0 300000', '31 days: the same, nothing more');
select t.check(t.pay62(6202, '2025-02-01') = '29 1 290000' and t.pay62(6202, '2024-02-01') = '29 1 290000' and t.pay62(6202, '2025-04-01') = '29 1 290000'
           and t.pay62(6202, '2025-03-01') = '29 1 290000', 'one day absent: 29 days, in a month of 28, 29, 30 or 31');
select t.check(t.pay62(6209, '2025-03-01') = '28 2 280000', '31 days, two absent: 28');
-- ١ – ١٥ی ئازار هات (هەینی ٧ و ١٤)؛ هەینی ٢١ و ٢٨ دەکەونە دوای، بەڵام شەممەکانیان نەهات
select t.check(t.pay62(6208, '2025-03-01') = '15 15 150000', '31 days, came for half: half the salary');
select t.check(t.pay62(6207, '2025-03-01') = '21 9 210000' and t.pay62(6210, '2025-03-01') like '20 %', 'joined on the 11th or left on the 20th: the days worked, as before');
select t.check(t.pay62(6203, '2025-02-01') = '30 0 300000', 'leave is paid: still the full salary');
-- ٨ – ١٦ی شوبات لە کابیسە (٨ ڕۆژ کار + هەینی ٧ و ١٤) = ١٠؛ جادە ٢٠
select t.check(t.pay62(6204, '2025-02-01') = '20 0 200000'
           and (select work_days = 10 and net = 120000 from payroll('2025-02-01') where worker_id = 6204 and team = 'fmpb'), 'ten days elsewhere: 20 + 10 = 30');
select t.check(t.pay62(6205, '2025-02-01') = '15 15 150000', 'joined in the middle of February: half the salary');
select t.check(t.pay62(6205, '2025-04-01') = '30 0 300000', '…and a full month after that');
select t.check(coalesce(t.pay62(6206, '2025-02-01'), '0') like '0%', 'never came: no days appear from nowhere');
select t.check((select codes = repeat('P', 28) or replace(codes, '-', 'P') = repeat('P', 28) from month_grid('2025-02-01', 'fmpa') where worker_id = 6201), 'the month sheet has 28 days');

reset role;
delete from attendance where worker_id between 6201 and 6211;
delete from assignments where worker_id between 6201 and 6211;
delete from leaves where worker_id between 6201 and 6211;
delete from worker_shifts where worker_id between 6201 and 6211;
delete from ended_shifts where worker_id between 6201 and 6211;
delete from workers where id between 6201 and 6211;
delete from teams where key in ('fmpa', 'fmpb');
delete from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) select key, value from keep62;
