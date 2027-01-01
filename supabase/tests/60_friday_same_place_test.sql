-- 📅 کرێکارێکی جادە شەممە چووە کابیسە ← هەینییەکەی پێشووشی هی کابیسەیە: لە مووچە و لە لیستی مانگ
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep60 as select key, value from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) values ('features', '{}') on conflict (key) do nothing;
update app_settings set value = value || '{"pay_by_days": true, "rest_day_overtime": false, "saturday_takes_friday": true}' where key = 'features';
update app_settings set value = '"2000-01-01"' where key = 'friday_marks_since';

insert into teams (key, name, friday_from) values ('fpst', 'جادەی هەینی', null), ('fpco', 'کابیسەی هەینی', null), ('fpmk', 'بازاڕی هەینی', '2025-10-01'), ('fplo', 'تیمی کەم', null);
insert into workers (id, team, name, job, title, foreign_worker, created_at) values
  (6001, 'fpst', 'دە ڕۆژ کابیسە', 'worker', 'ژینگەپارێز', false, '2025-01-01'), (6002, 'fpst', 'پێنجشەممە کابیسە', 'worker', 'ژینگەپارێز', false, '2025-01-01'),
  (6003, 'fpst', 'کۆتایی مانگ', 'worker', 'ژینگەپارێز', false, '2025-01-01'), (6004, 'fpst', 'شەممە نەهاتوو', 'worker', 'ژینگەپارێز', false, '2025-01-01'),
  (6005, 'fpst', 'بۆ بازاڕ', 'worker', 'ژینگەپارێز', false, '2025-01-01'), (6006, 'fpst', 'نرخی کەمتر', 'worker', 'ژینگەپارێز', false, '2025-01-01'),
  (6007, 'fpst', 'هەینی مۆڵەت', 'worker', 'ژینگەپارێز', false, '2025-01-01'), (6008, 'fpst', 'بە دەستی', 'worker', 'ژینگەپارێز', false, '2025-01-01'),
  (6011, 'fpco', 'کابیسەی یەک', 'worker', 'سەر کابیسە', false, '2025-01-01'), (6012, 'fpmk', 'بازاڕی یەک', 'worker', 'بازاڕ', false, '2025-01-01'),
  (6013, 'fplo', 'کەم یەک', 'worker', 'کەم', false, '2025-01-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since)
select id, 'morning', case team when 'fpst' then 330000 when 'fplo' then 300000 else 380000 end, '2025-01-01' from workers where id between 6001 and 6013;
-- تشرینی یەکەم و دووەمی ٢٠٢٥؛ لە ١١دا ٣٠ ڕۆژ: هەینی ٧، ١٤، ٢١، ٢٨ • شەممە ١، ٨، ١٥، ٢٢، ٢٩
insert into attendance (worker_id, team, shift, work_date, present)
select w.id, w.team, 'morning', d::date, true from workers w, generate_series('2025-10-01'::date, '2025-11-30'::date, interval '1 day') d
 where w.id between 6001 and 6013 and rest_day(d::date) is null;
insert into assignments (worker_id, from_team, to_team, work_date, shift)
select v.id, 'fpst', v.team, d::date, 'morning'
  from (values (6001, 'fpco', '{2025-11-08,2025-11-09,2025-11-10,2025-11-11,2025-11-12,2025-11-13,2025-11-15,2025-11-16}'::date[]),
               (6002, 'fpco', '{2025-11-13}'), (6003, 'fpco', '{2025-11-01}'), (6004, 'fpco', '{2025-11-08,2025-11-09}'),
               (6005, 'fpmk', '{2025-11-08}'), (6006, 'fplo', '{2025-11-08}'), (6007, 'fpco', '{2025-11-08}')) v(id, team, days), unnest(v.days) d;
update attendance a set team = g.to_team from assignments g where g.worker_id = a.worker_id and g.work_date = a.work_date and a.worker_id between 6001 and 6008;
update attendance set present = false where worker_id = 6004 and work_date = '2025-11-08';
insert into leaves (worker_id, from_date, to_date, status) values (6007, '2025-11-07', '2025-11-07', 'approved');
create or replace function t.grid60(p_worker bigint, p_team text, p_from int, p_n int, p_month date default '2025-11-01') returns text language sql as $$
  select substr(codes, p_from, p_n) from month_grid(p_month, p_team) where worker_id = p_worker $$;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
-- ٨ ڕۆژ کار لە کابیسە + هەینی ٧ و ١٤ = ١٠؛ جادە ٢٠
select t.check((select work_days = 10 and monthly_salary = 380000 and net = 126750 and notes = 'ڕۆژانی 7، 8، 9، 10، 11، 12، 13، 14، 15، 16'
                  from payroll('2025-11-01') where worker_id = 6001 and team = 'fpco'), 'the compactor row: eight days and their two Fridays, at the compactor''s rate');
select t.check((select work_days = 20 and monthly_salary = 330000 and net = 220000 and days_absent = 0 and notes = '10 ڕۆژ لە شوێنی تر'
                  from payroll('2025-11-01') where worker_id = 6001 and team = 'fpst'), 'the street row: the other twenty');
select t.check((select days_present = 8 and paid_days = 10 from month_report('2025-11-01') where worker_id = 6001 and work_title is not null), 'worked eight, paid ten');
select t.check(t.grid60(6001, 'fpco', 1, 17) = '------PPPPPPPPPP-', 'the compactor''s month list has the Fridays too');
select t.check(t.grid60(6001, 'fpst', 1, 21) = 'PPPPPPTTTTTTTTTTPPPPP', '…and the street list says he was elsewhere');
-- پێنجشەممە لە کابیسە، شەممە لە جادە ← هەینییەکە هی جادەیە
select t.check((select work_days = 1 and notes = 'ڕۆژانی 13' from payroll('2025-11-01') where worker_id = 6002 and team = 'fpco')
           and t.grid60(6002, 'fpco', 13, 3) = 'P--' and t.grid60(6002, 'fpst', 13, 3) = 'TPP', 'the Saturday decides, not the Thursday');
-- شەممەی ١ی مانگ ← هەینییەکەی ٣١ی مانگی پێشوو
select t.check((select work_days = 1 and notes = 'ڕۆژانی 31' from payroll('2025-10-01') where worker_id = 6003 and team = 'fpco')
           and (select work_days = 1 and notes = 'ڕۆژانی 1' from payroll('2025-11-01') where worker_id = 6003 and team = 'fpco')
           and (select sum(work_days) = 30 from payroll('2025-10-01') where worker_id = 6003)
           and (select sum(work_days) = 30 from payroll('2025-11-01') where worker_id = 6003), 'the last Friday of a month counts in its own month, and never twice');
select t.check(t.grid60(6003, 'fpco', 30, 2, '2025-10-01') = '-P' and t.grid60(6003, 'fpst', 30, 2, '2025-10-01') = 'PT', '…in the lists as well');
-- شەممە بۆ کابیسە نێردرا بەڵام نەهات
select t.check((select work_days = 1 and notes = 'ڕۆژانی 9' from payroll('2025-11-01') where worker_id = 6004 and team = 'fpco')
           and (select work_days = 27 and days_absent = 2 and notes like '%1 هەینی بە هۆی ئامادەنەبوونی شەممە%' from payroll('2025-11-01') where worker_id = 6004 and team = 'fpst'),
               'sent there but absent: the Friday is lost, not moved');
select t.check(t.grid60(6004, 'fpst', 7, 3) = 'AAT' and t.grid60(6004, 'fpco', 7, 3) = 'AAP', '…✗ on both lists, like the Saturday');
-- ناوبازاڕ هەینی کار دەکات: هەینییەکە لە جادە دەمێنێتەوە
select t.check((select work_days = 1 and notes = 'ڕۆژانی 8' from payroll('2025-11-01') where worker_id = 6005 and team = 'fpmk')
           and t.grid60(6005, 'fpst', 7, 2) = 'PT' and t.grid60(6005, 'fpmk', 7, 2) = '-P', 'the market works Fridays: that Friday is not given away');
-- نرخی کەمتر مووچە کەم ناکاتەوە، بەڵام لیستەکە ڕاستە
select t.check((select count(*) = 1 and sum(net) = 330000 from payroll('2025-11-01') where worker_id = 6006)
           and t.grid60(6006, 'fpst', 7, 2) = 'TT' and t.grid60(6006, 'fplo', 7, 2) = 'PP', 'a lower rate never lowers the pay');
select t.check((select work_days = 1 from payroll('2025-11-01') where worker_id = 6007 and team = 'fpco')
           and t.grid60(6007, 'fpst', 7, 2) = 'LT' and t.grid60(6007, 'fpco', 7, 2) = '-P', 'on leave that Friday: it stays a leave');
-- تۆماری دەستی: تەنها ئەو ڕۆژانەی ئەدمین نووسیونی
select t.check(shift_work_save('{2025-11-08}', 'morning', null, '[{"worker_id": 6008, "job": "worker", "title": "سەر تەنکەر", "salary": 420000}]')->>'status' = 'ok', 'a day written by hand');
select t.check((select work_days = 1 from payroll('2025-11-01') where worker_id = 6008 and title = 'سەر تەنکەر')
           and (select work_days = 29 from payroll('2025-11-01') where worker_id = 6008 and title = 'ژینگەپارێز'), '…is only that day');
-- پەڕەی «کۆنترۆڵی شەفت»
select t.check((select count(*) = 2 from jsonb_array_elements(shift_work_list('2025-11-01')->'rows') x
                 where (x->>'worker_id')::bigint = 6001 and x->>'note' = 'هەینی: شەممەی دوای لەوێ بوو'), 'the control screen shows those Fridays with the reason');
select t.check((select coalesce(jsonb_array_length(nullif(x->'busy', 'null')), 0) = 0 from jsonb_array_elements(shift_work_people('morning', '{2025-11-07}')) x
                 where (x->>'id')::bigint = 6001), '…but he is free to be written in on that Friday');
-- هەموو ئەوانەی کە نەگوازراونەتەوە وەک خۆیانن
select t.check((select count(*) = 1 and sum(work_days) = 30 and sum(net) = 380000 from payroll('2025-11-01') where worker_id = 6011), 'the compactor''s own people are untouched');
-- سویچی «شەممە هەینی دەبات» کوژاوە: هەینی هەر لەگەڵ شەممەی کارکردوو دەڕوات، بەڵام نەهاتن هیچی نابات
select t.check(set_features('{"saturday_takes_friday": false}') = 'ok', 'switch off');
select t.check((select work_days = 10 from payroll('2025-11-01') where worker_id = 6001 and team = 'fpco')
           and (select work_days = 28 and days_absent = 1 from payroll('2025-11-01') where worker_id = 6004 and team = 'fpst'), 'off: only the penalty goes');
select t.check(t.err($$select * from work_days('2025-11-01', '2025-12-01')$$) is not null and t.err($$select * from work_days_raw('2025-11-01', '2025-12-01')$$) is not null
           and t.err($$select * from friday_marks('2025-11-01', '2025-11-30')$$) is not null, 'the helpers are not open to the app');

-- مانگی ئێستا: گواستنەوە کۆی ڕۆژە بەپارەکان ناگۆڕێت
reset role;
create temp table now60 as
select g::date as sat from generate_series(date_trunc('month', iraq_now())::date + 1, iraq_now()::date - 1, interval '1 day') g where extract(isodow from g) = 6 limit 1;
insert into attendance (worker_id, team, shift, work_date, present)
select 6002, 'fpst', 'morning', d::date, true from generate_series(date_trunc('month', iraq_now())::date, iraq_now()::date - 1, interval '1 day') d where rest_day(d::date) is null;
create temp table before60 as select coalesce(sum(paid_days), 0) as n from report_rows(iraq_now()::date, 6002);
insert into assignments (worker_id, from_team, to_team, work_date, shift) select 6002, 'fpst', 'fpco', sat, 'morning' from now60;
update attendance set team = 'fpco' from now60 where worker_id = 6002 and work_date = sat;
select t.check((select sum(paid_days) from report_rows(iraq_now()::date, 6002)) = (select n from before60)
           and coalesce((select paid_days from report_rows(iraq_now()::date, 6002) where work_title is not null), 0) = (select 2 * count(*) from now60),
               'the running month: two days move, none is added or lost');

delete from shift_work where worker_id between 6001 and 6013;
delete from attendance where worker_id between 6001 and 6013;
delete from assignments where worker_id between 6001 and 6013;
delete from leaves where worker_id between 6001 and 6013;
delete from worker_shifts where worker_id between 6001 and 6013;
delete from ended_shifts where worker_id between 6001 and 6013;
delete from workers where id between 6001 and 6013;
delete from teams where key in ('fpst', 'fpco', 'fpmk', 'fplo');
delete from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) select key, value from keep60;
