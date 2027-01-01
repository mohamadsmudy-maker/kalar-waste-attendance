-- 🎛 سویچی «شەممە هەینی دەبات»: کوژاوە ← شەممەی نەهاتوو هەینی نابات؛ مانگی داخراو ناگۆڕێت
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep59 as select key, value from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) values ('features', '{}') on conflict (key) do nothing;
update app_settings set value = (value || '{"pay_by_days": true, "rest_day_overtime": false}') - 'saturday_takes_friday' where key = 'features';
update app_settings set value = '"2000-01-01"' where key = 'friday_marks_since';
select t.check((features() ->> 'saturday_takes_friday')::boolean, 'on by itself');

insert into teams (key, name) values ('ssf', 'تیمی سویچ');
insert into workers (id, team, name, job, created_at) values (5901, 'ssf', 'شەممە نەهاتوو', 'worker', '2025-01-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since) values (5901, 'morning', 300000, '2025-01-01');
insert into auth.users (id, email) values ('00000000-0000-0000-0059-000000005901', 'w5901@test.local');
insert into profiles (id, role, worker_id) values ('00000000-0000-0000-0059-000000005901', 'worker', 5901)
on conflict (id) do update set role = excluded.role, worker_id = excluded.worker_id;
-- تشرینی دووەمی ٢٠٢٥ (٣٠ ڕۆژ؛ هەینی: ٧، ١٤، ٢١، ٢٨): تەنها شەممە ١٥ نەهاتووە
insert into attendance (worker_id, team, shift, work_date, present)
select 5901, 'ssf', 'morning', d::date, d::date <> '2025-11-15' from generate_series('2025-11-01'::date, '2025-11-30'::date, interval '1 day') d where rest_day(d::date) is null;
create or replace function t.codes59() returns text language sql security definer as $$
  select string_agg(extract(day from day) || case when present then '+' else '-' end, ' ' order by day) from public.friday_marks('2025-11-01', '2025-11-30', 5901) $$;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select days_absent = 2 and saturday_penalty = 1 and net = 280000 from month_report('2025-11-01') where worker_id = 5901) and t.codes59() = '7+ 14- 21+ 28+',
               'on: the Friday goes with the Saturday');
-- تەنها سەرپەرشتیار
select t.as_user('00000000-0000-0000-0059-000000005901');
select t.check(set_features('{"saturday_takes_friday": false}') = 'forbidden', 'only the admin switches it');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"saturday_takes_friday": false}') = 'ok', 'the admin turns it off');
select t.check(not (features() ->> 'saturday_takes_friday')::boolean, '…and it stays off');
select t.check((select days_absent = 1 and saturday_penalty = 0 and net = 290000 from month_report('2025-11-01') where worker_id = 5901), 'off: only the Saturday is cut');
select t.check((select coalesce(notes, '') not like '%هەینی بە هۆی%' from payroll('2025-11-01') where worker_id = 5901), '…and the payroll list does not mention a Friday');
select t.check(t.codes59() = '7+ 21+ 28+', 'off: no Friday is an absence, those before a worked Saturday stay ✓');
select t.check((select substr(codes, 14, 2) = '-A' and substr(codes, 7, 1) = 'P' from month_grid('2025-11-01', 'ssf') where worker_id = 5901), '…in the month sheet');
select t.check((select status = 'none' and end_reason is null from worker_month(5901, '2025-11-01') where day = '2025-11-14'), '…and in the calendar');
select t.as_user('00000000-0000-0000-0059-000000005901');
select t.check((select count(*) = 1 and min(day) = '2025-11-15' from my_unpaid_days('2025-11-01')), 'he sees only the Saturday');
select t.check(t.err($$select saturday_takes_friday('2025-11-15')$$) is not null and t.err($$select friday_own(5901, 'morning', '2025-11-14')$$) is not null, 'the helpers are not open to the app');

-- مانگەکە بە کوژاوەیی داخرا، پاشان سویچەکە هەڵکرایەوە: ئەو مانگە ناگۆڕێت
reset role;
insert into closed_months (month, closed_by) values ('2025-11-01', 'x');
select t.check((select not saturday_takes_friday from closed_months where month = '2025-11-01'), 'a closed month remembers how it was');
update app_settings set value = value || '{"saturday_takes_friday": true}' where key = 'features';
select t.check(t.codes59() = '7+ 21+ 28+', 'turned on later: the closed month keeps its list');
delete from closed_months where month = '2025-11-01';
select t.check(t.codes59() = '7+ 14- 21+ 28+', 'opened again: it follows the switch');
-- …و بە پێچەوانەوە
insert into closed_months (month, closed_by) values ('2025-11-01', 'x');
update app_settings set value = value || '{"saturday_takes_friday": false}' where key = 'features';
select t.check(t.codes59() = '7+ 14- 21+ 28+', 'closed while on, turned off later: the ✗ stays, like the pay');
delete from closed_months where month = '2025-11-01';

delete from attendance where worker_id = 5901;
delete from profiles where worker_id = 5901;
delete from worker_shifts where worker_id = 5901;
delete from workers where id = 5901;
delete from teams where key = 'ssf';
delete from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) select key, value from keep59;
