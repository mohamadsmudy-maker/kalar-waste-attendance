-- 📅 شەممە هات ← هەینییەکەی پێشووشی هاتووە؛ نەهات ← غیابە. جگە لە ناوبازاڕ (و چاودێرەکانی)
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep58 as select key, value from app_settings where key in ('features', 'friday_marks_since');
select t.check((select value #>> '{}' = '2000-01-01' from app_settings where key = 'friday_marks_since'), 'no month was closed before this was installed: every month is marked');
insert into app_settings (key, value) values ('features', '{}') on conflict (key) do nothing;
update app_settings set value = value || '{"pay_by_days": true, "rest_day_overtime": false}' where key = 'features';

-- مانگێکی تەواوی ڕابردوو: تشرینی یەکەمی ٢٠٢٥ (هەینی: ٣، ١٠، ١٧، ٢٤، ٣١؛ شەممە: ٤، ١١، ١٨، ٢٥، و ١ی ١١)
insert into teams (key, name, friday_from) values ('fsa', 'تیمی ئاسایی', null), ('fsm', 'تیمی هەینی', '2025-10-01');
insert into workers (id, team, name, job, hire_date, created_at) values
  (5801, 'fsa', 'شەممە نەهاتوو', 'worker', null, '2025-01-01'), (5802, 'fsm', 'بازاڕ نەهاتوو', 'worker', null, '2025-01-01'),
  (5803, 'fsa', 'هەینی هاتوو', 'worker', null, '2025-01-01'), (5804, 'fsa', 'شەممە مۆڵەت', 'worker', null, '2025-01-01'),
  (5805, 'fsa', 'تازە', 'worker', '2025-10-11', '2025-10-11'), (5806, 'supervisors', 'چاودێری بازاڕ', 'supervisor', null, '2025-01-01'),
  (5807, 'supervisors', 'چاودێری ئاسایی', 'supervisor', null, '2025-01-01'), (5808, 'fsa', 'دوو شەفت', 'worker', null, '2025-01-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since) select id, 'morning', 300000, created_at::date from workers where id between 5801 and 5808;
insert into worker_shifts (worker_id, shift, monthly_salary, since) values (5808, 'evening', 300000, '2025-01-01');
insert into auth.users (id, email) values ('00000000-0000-0000-0058-000000005806', 's5806@test.local'), ('00000000-0000-0000-0058-000000005807', 's5807@test.local'),
  ('00000000-0000-0000-0058-000000005801', 'w5801@test.local'), ('00000000-0000-0000-0058-000000005802', 'w5802@test.local');
insert into profiles (id, role, worker_id)
select ('00000000-0000-0000-0058-00000000' || v.id)::uuid, v.role, v.id from (values (5806, 'supervisor'), (5807, 'supervisor'), (5801, 'worker'), (5802, 'worker')) v(id, role)
on conflict (id) do update set role = excluded.role, worker_id = excluded.worker_id;
insert into supervisor_teams (user_id, team) values ('00000000-0000-0000-0058-000000005806', 'fsm'), ('00000000-0000-0000-0058-000000005807', 'fsa');
-- هەموو ڕۆژێکی کار ئامادەن، جگە لە شەممە ١١ (و ١ی ١١ بۆ ٥٨٠١ و ٥٨٠٢)
insert into attendance (worker_id, team, shift, work_date, present)
select w.id, w.team, ws.shift, d::date, not (d::date = '2025-10-11' and ws.shift = 'morning') and not (w.id in (5801, 5802) and d::date = '2025-11-01')
  from workers w join worker_shifts ws on ws.worker_id = w.id, generate_series('2025-10-01'::date, '2025-11-30'::date, interval '1 day') d
 where w.id between 5801 and 5808 and rest_day(d::date) is null and (w.id <> 5805 or d >= '2025-10-11');
insert into attendance (worker_id, team, shift, work_date, present) values (5803, 'fsa', 'morning', '2025-10-10', true), (5802, 'fsm', 'morning', '2025-10-10', false);
insert into leaves (worker_id, from_date, to_date, status) values (5804, '2025-10-11', '2025-10-11', 'approved');

create or replace function t.fri(p_worker bigint, p_shift text default 'morning') returns text language sql security definer as $$
  select string_agg(day::text, ',' order by day) from public.friday_marks('2025-10-01', '2025-10-31', p_worker) where shift = p_shift and not present $$;
create or replace function t.came(p_worker bigint, p_shift text default 'morning') returns text language sql security definer as $$
  select string_agg(extract(day from day)::text, ',' order by day) from public.friday_marks('2025-10-01', '2025-10-31', p_worker) where shift = p_shift and present $$;
select t.check(t.fri(5801) = '2025-10-10,2025-10-31', 'absent on Saturday: the Friday before it too, also across the month end');
select t.check(t.fri(5802) is null, 'the market works Fridays: never, even when that Friday was missed too');
select t.check(t.fri(5803) is null, 'worked that Friday: not an absence');
select t.check(t.fri(5804) is null, 'a Saturday on leave costs nothing');
select t.check(t.fri(5805) is null, 'a Friday before the first day is not an absence');
select t.check(t.fri(5806) is null and t.fri(5807) = '2025-10-10', 'the market supervisor goes with the market, the other one does not');
select t.check(t.fri(5808) = '2025-10-10' and t.fri(5808, 'evening') is null, 'each shift by itself');
-- شەممە هات ← هەینییەکەش هاتووە
select t.check(t.came(5801) = '3,17,24' and t.came(5803) = '3,17,24,31' and t.came(5808, 'evening') = '3,10,17,24,31', 'came on Saturday: the Friday before it counts as present');
select t.check(t.came(5804) = '3,17,24,31', 'a Saturday on leave says nothing about the Friday');
select t.check(t.came(5802) is null and t.came(5806) is null, 'the market keeps its own Friday lists');
select t.check(t.came(5805) = '17,24,31', 'never before his first day');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
-- مووچە
-- شەممە ١ی ١١: خۆی لە مانگی ١١ دەبڕدرێت، هەینییەکەی (٣١ی ١٠) لە مانگی ١٠ (20270404)
select t.check((select days_absent = 1 and saturday_penalty = 0 and net = 290000 from month_report('2025-11-01') where worker_id = 5801)
           and (select days_absent = 1 and saturday_penalty = 0 and net = 290000 from month_report('2025-11-01') where worker_id = 5802),
               'pay: in the Saturday''s own month only the Saturday is cut');
select t.check((select bool_and(saturday_penalty = case when worker_id in (5802, 5803, 5806) then 0 when worker_id = 5801 then 2 else 1 end)
                  from month_report('2025-10-01') where worker_id in (5801, 5802, 5803, 5806, 5807) or (worker_id = 5808 and shift = 'morning')),
               'the same people as in the lists');
select t.check((select days_absent = 0 and saturday_penalty = 0 from month_report('2025-10-01') where worker_id = 5804), 'on leave: nothing is cut');
select t.check((select notes like '%2 هەینی بە هۆی ئامادەنەبوونی شەممە%' from payroll('2025-10-01') where worker_id = 5801)
           and (select coalesce(notes, '') not like '%هەینی بە هۆی%' from payroll('2025-10-01') where worker_id = 5802), 'the payroll list says why');
-- لیستی مانگ و ڕۆژژمێر
select t.check((select codes = 'PPPPPPPPPAAPPPPPPPPPPPPPPPPPPPA' from month_grid('2025-10-01', 'fsa') where worker_id = 5801),
               'the month sheet: ✓ on Fridays after which he came, ✗ where he did not');
select t.check((select substr(codes, 3, 1) = '-' and substr(codes, 10, 2) = 'AA' and substr(codes, 17, 1) = '-' from month_grid('2025-10-01', 'fsm') where worker_id = 5802),
               'the market sheet: only its own lists');
select t.check((select substr(codes, 10, 2) = 'PA' from month_grid('2025-10-01', 'fsa') where worker_id = 5803)
           and (select substr(codes, 10, 2) = '-L' from month_grid('2025-10-01', 'fsa') where worker_id = 5804), 'and only then');
select t.check((select status = 'absent' and end_reason = 'saturday' and not ended_early from worker_month(5801, '2025-10-01') where day = '2025-10-10')
           and (select status = 'present' and end_reason = 'saturday' from worker_month(5801, '2025-10-01') where day = '2025-10-03')
           and (select count(*) = 31 from worker_month(5801, '2025-10-01')), 'his calendar too, with the reason');
select t.check((select status = 'absent' and end_reason is null from worker_month(5802, '2025-10-01') where day = '2025-10-10'), 'market: a missed Friday is its own absence');
-- کارمەند خۆی
select t.as_user('00000000-0000-0000-0058-000000005801');
select t.check(exists (select 1 from my_unpaid_days('2025-10-01') where day = '2025-10-10' and note = 'شەممەی دوای نەهاتوویت'), 'he sees it himself');
select t.as_user('00000000-0000-0000-0058-000000005802');
select t.check(not exists (select 1 from my_unpaid_days('2025-10-01') where day = '2025-10-10')
               and exists (select 1 from my_unpaid_days('2025-10-01') where day = '2025-10-11'), 'market: only the Saturday');
select t.check(t.err($$select * from friday_marks('2025-10-01', '2025-10-31')$$) is not null, 'the helper is not open to the app');

-- تیمی خۆی بڕیار دەدات، نەک ئەو تیمەی ئەو شەممەیە بۆی نێردراوە
reset role;
update attendance set team = 'fsm' where worker_id = 5801 and work_date = '2025-10-11';
update attendance set team = 'fsa' where worker_id = 5802 and work_date = '2025-10-11';
select t.check(t.fri(5801) = '2025-10-10,2025-10-31' and t.fri(5802) is null, 'sent to another team for a day: his own team decides');
update attendance set team = case worker_id when 5801 then 'fsa' else 'fsm' end where worker_id in (5801, 5802) and work_date = '2025-10-11';

-- مانگێک کە پێش دامەزراندن داخرابوو: لیستەکەی وەک خۆی دەمێنێتەوە
reset role;
update app_settings set value = '"2025-10-11"' where key = 'friday_marks_since';
select t.check(t.fri(5801) = '2025-10-31' and t.came(5801) = '17,24', 'months closed before this keep their lists');
update app_settings set value = '"2000-01-01"' where key = 'friday_marks_since';

-- شەممەکە ڕاست کرایەوە ← هەینییەکە خۆی دەگەڕێتەوە؛ شەممەی پشوو هیچ ناکات
reset role;
update attendance set present = true where worker_id = 5801 and work_date = '2025-10-11';
insert into holidays (day, name) values ('2025-10-11', 'پشووی تاقیکردنەوە') on conflict do nothing;
select t.check(t.fri(5801) = '2025-10-31' and t.came(5801) = '3,10,17,24' and t.fri(5807) is null, 'corrected Saturday, or a holiday Saturday: the Friday is not an absence');
delete from holidays where day = '2025-10-11';

delete from attendance where worker_id between 5801 and 5808;
delete from leaves where worker_id between 5801 and 5808;
delete from supervisor_teams where team in ('fsa', 'fsm');
delete from profiles where worker_id between 5801 and 5808;
delete from worker_shifts where worker_id between 5801 and 5808;
delete from workers where id between 5801 and 5808;
delete from teams where key in ('fsa', 'fsm');
delete from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) select key, value from keep58;
