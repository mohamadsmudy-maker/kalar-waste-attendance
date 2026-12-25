-- 🕌 تیمێک کە هەینی کار دەکات: ئامادە = هەینی + یەک ئیزافی؛ نەهاتوو = تەنها هەینی؛ هەر شەفتێک بە جیا
\set QUIET on
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"pay_by_days": true, "rest_day_overtime": false}') = 'ok', 'the general switch stays off');

reset role;
-- مانگێکی تەواوی ڕابردوو: ئابی ٢٠٢٦ (هەینی: ٧، ١٤، ٢١، ٢٨)
update teams set friday_from = null, friday_to = null;
insert into workers (id, team, name) values
  (2801, 'market', 'هەینی بەیانی'), (2802, 'market', 'هەینی هەردوو شەفت'), (2803, 'market', 'هەینی نەهاتوو'), (2804, 'street', 'جادەی هەینی');
insert into worker_shifts (worker_id, shift, monthly_salary) values
  (2801, 'morning', 300000), (2802, 'morning', 300000), (2802, 'evening', 240000), (2803, 'morning', 300000), (2804, 'morning', 300000);
insert into attendance (worker_id, team, shift, work_date, present)
select w.id, w.team, ws.shift, d::date, extract(isodow from d) <> 5
  from workers w join worker_shifts ws on ws.worker_id = w.id,
       generate_series('2026-08-01'::date, '2026-08-31'::date, interval '1 day') d
 where w.id between 2801 and 2804;
-- ٢٨٠١: دوو هەینی هات. ٢٨٠٢: ٧ـی مانگ هەردوو شەفت، ١٤ تەنها ئێواران. ٢٨٠٣: هیچ هەینییەک. ٢٨٠٤ (جادە): یەک هەینی
update attendance set present = true where worker_id = 2801 and work_date in ('2026-08-07', '2026-08-21');
update attendance set present = true where worker_id = 2802 and work_date = '2026-08-07';
update attendance set present = true where worker_id = 2802 and work_date = '2026-08-14' and shift = 'evening';
update attendance set present = true where worker_id = 2804 and work_date = '2026-08-07';

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) = 5 and bool_and(overtime = 0 and rest_days_worked = 0 and days_absent = 0 and net = monthly_salary)
                  from month_report('2026-08-01') where worker_id between 2801 and 2804), 'switch off: Friday is a paid rest day for everyone');
reset role;
update teams set friday_from = '2026-08-20' where key = 'market';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select rest_days_worked = 2 and overtime = 20000 and days_absent = 0 and net = 320000
                  from month_report('2026-08-01') where worker_id = 2801), 'came two Fridays: Friday stays paid + two extra days');
select t.check((select rest_days_worked = 1 and overtime = 10000 and net = 310000
                  from month_report('2026-08-01') where worker_id = 2802 and shift = 'morning')
           and (select rest_days_worked = 2 and overtime = 16000 and net = 256000
                  from month_report('2026-08-01') where worker_id = 2802 and shift = 'evening'),
               'both shifts on one Friday: one extra in the morning and one in the evening');
select t.check((select rest_days_worked = 0 and overtime = 0 and days_absent = 0 and net = 300000
                  from month_report('2026-08-01') where worker_id = 2803), 'did not come: only the Friday, never an absence');
select t.check((select rest_days_worked = 0 and overtime = 0 and net = 300000
                  from month_report('2026-08-01') where worker_id = 2804), 'other teams are unchanged');
select t.check((select overtime_days = 2 and overtime = 20000 and notes like '%2 ڕۆژ کار لە هەینی/پشوو%'
                  from payroll('2026-08-01') where worker_id = 2801), 'payroll list shows the extra days');
-- سویچی گشتی و سویچی تیم پێکەوە: دوو جار ناژمێردرێت
select set_features('{"rest_day_overtime": true}');
select t.check((select rest_days_worked = 2 and overtime = 20000 from month_report('2026-08-01') where worker_id = 2801),
               'both switches on: counted once');
select set_features('{"rest_day_overtime": false}');

reset role;
select t.check(friday_work('market', '2026-08-07') and friday_work('market', '2026-09-04')
           and not friday_work('market', '2026-07-31') and not friday_work('market', '2026-08-08') and not friday_work('street', '2026-08-07'),
               'Fridays from the month it was turned on, that team only');
select t.check(not friday_due('market', '2026-08-14') and friday_due('market', '2026-08-21'), 'lists are expected only from the day it was turned on');
insert into holidays values ('2026-08-28', 'پشووی تاقیکردنەوە') on conflict do nothing;
select t.check(not friday_due('market', '2026-08-28') and friday_work('market', '2026-08-28'), 'a holiday Friday: no list expected, work still counts');
delete from holidays where day = '2026-08-28';

-- سویچەکە
update teams set friday_from = null, friday_to = null;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(set_team_friday('market', true) = 'forbidden', 'supervisors cannot change it');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_team_friday('nope', true) = 'invalid', 'unknown team');
select t.check(set_team_friday('market', true) = 'ok', 'admin turns it on');
select t.check((select friday_from = iraq_now()::date and friday_to is null from teams where key = 'market'), 'on from today');
reset role;
delete from submissions where team = 'market' and work_date = iraq_now()::date;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_team_friday('market', false) = 'ok', 'turned off the same day');
select t.check((select friday_from is null and friday_to is null from teams where key = 'market'), 'as if it was never on');
reset role;
update teams set friday_from = (date_trunc('month', iraq_now()) - interval '2 months')::date, friday_to = null where key = 'market';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_team_friday('market', false) = 'ok', 'admin turns it off');
select t.check((select friday_to = iraq_now()::date - 1 and friday_from is not null from teams where key = 'market'), 'off: earlier Fridays still count');
select t.check(set_team_friday('market', false) = 'ok', 'off again');
select t.check((select friday_to = iraq_now()::date - 1 from teams where key = 'market'), 'off twice changes nothing');
select t.check(set_team_friday('market', true) = 'ok', 'on again next day');
select t.check((select friday_to is null
                   and case when extract(day from iraq_now()) > 1
                            then friday_from = (date_trunc('month', iraq_now()) - interval '2 months')::date
                            else friday_from = iraq_now()::date end
                  from teams where key = 'market'), 'on again in the same month keeps the counted Fridays');
select t.check(has_function_privilege('authenticated', 'public.friday_work(text, date)', 'execute') is false, 'helpers are not callable from the app');
reset role;
update teams set friday_from = null, friday_to = null;
