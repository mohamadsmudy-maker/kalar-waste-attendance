-- 🧰 ئیشی شەفت: ئێوارانی لە ناکاو و گۆڕینی شوێن بۆ چەند ڕۆژێک.
\set ON_ERROR_STOP 1

select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"pay_by_days": true, "rest_day_overtime": false}') = 'ok', 'pay by attendance days');
select t.check((select count(*) from generate_series('2026-09-01'::date, '2026-09-30', interval '1 day') g
                 where rest_day(g::date) is not null) = 4, 'September 2026 has four rest days');
insert into workers (id, team, name, job) values
  (9401, 'street', 'تاقی گەڵابە', 'worker'), (9402, 'compactor', 'تاقی شۆفێر', 'driver'),
  (9403, 'street', 'تاقی کابیسە', 'worker'), (9404, 'street', 'تاقی ئەم مانگە', 'worker');
insert into worker_shifts (worker_id, shift, monthly_salary) values
  (9401, 'morning', 330000), (9402, 'morning', 400000), (9402, 'evening', 225000),
  (9403, 'morning', 330000), (9404, 'morning', 330000);
reset role;
-- ئامادە لە هەموو ڕۆژە ئاساییەکان
insert into attendance (worker_id, shift, work_date, present, team)
  select w, s, g::date, true, shift_team(w, s)
    from (values (9401, 'morning'), (9402, 'morning'), (9402, 'evening'), (9403, 'morning')) x(w, s),
         generate_series('2026-09-01'::date, '2026-09-30', interval '1 day') g
   where rest_day(g::date) is null and not (w = 9402 and s = 'evening' and g::date = '2026-09-07');
-- 9403 چوو بۆ کابیسە: چاودێری جادە بە «نەهاتوو» نیشانی داوە
update attendance set present = false where worker_id = 9403 and work_date in ('2026-09-08', '2026-09-09');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select net from payroll('2026-09-01') where worker_id = 9403) = 330000 - 22000,
               'before: two days marked absent');

-- ── مافەکان ──────────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(shift_work_save('{2026-09-01}', 'evening', null,
                 '[{"worker_id": 9401, "job": "worker", "title": "x", "salary": 1000}]')->>'status' = 'forbidden',
               'only the admin records shift work');
select t.check(t.rows($$insert into shift_work (worker_id, work_date, shift, job, title, monthly_salary)
                       values (9401, '2026-09-01', 'evening', 'worker', 'x', 1000)$$) = -1, 'no direct writes');
select t.check(jsonb_array_length(shift_work_people('evening', '{2026-09-01}')) = 0
               and jsonb_array_length(work_kinds_list()) = 0, 'supervisors see neither people nor kinds');
select t.as_user('00000000-0000-0000-0000-000000000001');

-- ── جۆرەکان ──────────────────────────────────────────────────────
select t.check((select count(*) from work_kinds where driver_salary is not null or worker_salary is not null) = 0,
               'the seeded kinds carry no salaries');
select t.check(work_kind_save(null, 'evening', 'گەڵابە', 'a', 'b')->>'status' = 'duplicate', 'one name per shift');
select t.check(work_kind_save(null, 'evening', ' ', 'a', 'b')->>'status' = 'invalid', 'a kind needs a name');
select t.check(work_kind_save(null, 'evening', 'سحب', 'شۆفێر سحب', 'ژینگەپارێز', 450000)->>'status' = 'ok', 'add a kind');

-- ── ① ئێوارانی لە ناکاو (گەڵابە) بۆ کەسێک کە تەنها بەیانی هەیە ────
select t.check(shift_work_save('{2026-09-01,2026-09-02,2026-09-03,2026-09-04}', 'evening',
                 (select id from work_kinds where shift = 'evening' and name = 'گەڵابە'),
                 '[{"worker_id": 9401, "job": "worker", "title": "ژینگەپارێز سەر گڵابە", "salary": 210000}]')
               = '{"status": "ok", "saved": 4, "replaced": 0}'::jsonb, 'four emergency evenings');
select t.check((select worker_salary = 210000 and driver_salary is null from work_kinds where shift = 'evening' and name = 'گەڵابە'),
               'the first salary becomes the suggestion');
select t.check((select work_days = 4 and net = 28000 and monthly_salary = 210000 and daily = 7000
                       and title = 'ژینگەپارێز سەر گڵابە' and job = 'worker' and days_absent = 0
                       and notes like 'ڕۆژانی 1، 2، 3، 4%'
                  from payroll('2026-09-01') where worker_id = 9401 and shift = 'evening'),
               'its own evening row: 210,000 × 4 ÷ 30');
select t.check((select net = 330000 and work_days = 30 and overtime = 0 and notes is null
                  from payroll('2026-09-01') where worker_id = 9401 and shift = 'morning'),
               'the morning row is untouched');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, shift, work_date, note)
                       values (9401, 'deduction', 5000, 'evening', '2026-09-02', 'دواکەوتن')$$) = 1, 'an evening fine');
select t.check((select net = 23000 and deductions = 5000 and notes like '%دواکەوتن%'
                  from payroll('2026-09-01') where worker_id = 9401 and shift = 'evening')
               and (select net = 330000 and notes is null from payroll('2026-09-01') where worker_id = 9401 and shift = 'morning'),
               'the evening fine stays on the evening row');

-- ── ② چەند ڕۆژێک کابیسە، ڕۆژانی تر سەر جادە ─────────────────────
select t.check((shift_work_save('{2026-09-08,2026-09-09,2026-09-10,2026-09-11,2026-09-12}', 'morning',
                 (select id from work_kinds where shift = 'morning' and name = 'کابیسە'),
                 '[{"worker_id": 9403, "job": "worker", "title": "ژینگەپارێز سەر کابیسە", "salary": 380000}]')->>'saved')::int = 5,
               'five compactor days, one of them a Friday');
select t.check((select work_days = 26 and net = 286000 and monthly_salary = 330000 and days_absent = 0
                       and notes like '%4 ڕۆژ لە شوێنی تر%'
                  from payroll('2026-09-01') where worker_id = 9403 and title = 'ژینگەپارێز'),
               'street row: 30 − 4 days, the absence marks on those days are ignored');
select t.check((select work_days = 5 and net = 63250 and monthly_salary = 380000 and notes like 'ڕۆژانی 8، 9، 10، 11، 12%'
                  from payroll('2026-09-01') where worker_id = 9403 and title = 'ژینگەپارێز سەر کابیسە'),
               'compactor row: 5 days (the Friday is extra)');
select t.check((select count(*) = 2 and sum(net) = 349250 and sum(days_present) = 22 + 5
                  from month_report('2026-09-01') where worker_id = 9403), 'the month report has both rows');

-- ── ③ شەفتی ئێوارانی بنەڕەت هەیە ← ڕۆژەکە دەگوازرێتەوە ───────────
select t.check(shift_work_save('{2026-09-07}', 'evening', null,
                 '[{"worker_id": 9402, "job": "driver", "title": "شۆفێر گڵابە", "salary": 400000}]')->>'status' = 'ok',
               'one evening on the truck instead of the usual round');
select t.check((select work_days = 29 and net = 217500 from payroll('2026-09-01') where worker_id = 9402 and title = 'شۆفێر'
                                                       and shift = 'evening'), 'usual evening row: 29 days');
select t.check((select work_days = 1 and net = 13250 and job = 'driver'
                  from payroll('2026-09-01') where worker_id = 9402 and title = 'شۆفێر گڵابە'), 'plus one truck evening');
select t.check((select net = 400000 from payroll('2026-09-01') where worker_id = 9402 and shift = 'morning'), 'morning unchanged');

-- ── گۆڕین و سڕینەوە ──────────────────────────────────────────────
select t.check(shift_work_save('{2026-09-07}', 'evening', null,
                 '[{"worker_id": 9402, "job": "driver", "title": "شۆفێر تەنکەر", "salary": 400000}]')
               = '{"status": "ok", "saved": 0, "replaced": 1}'::jsonb, 'one placement per shift and day');
select t.check((select string_agg(x->>'title', ',') = 'شۆفێر تەنکەر' from jsonb_array_elements(
                  shift_work_people('evening', '{2026-09-07}')) p, jsonb_array_elements(p->'busy') x
                 where (p->>'id')::int = 9402), 'the picker shows who is already placed');
select t.check((shift_work_list('2026-09-01')->>'money')::numeric = 28000 + 63250 + 13250, 'the month total');
select t.check(jsonb_array_length(shift_work_list('2026-09-01')->'rows') = 10, 'ten day records');
select t.check((shift_work_delete(array(select id from shift_work where worker_id = 9402))->>'deleted')::int = 1, 'delete');
select t.check((select work_days = 29 and days_absent = 1 and net = 217500
                  from payroll('2026-09-01') where worker_id = 9402 and shift = 'evening'),
               'the day is judged by the usual attendance again (no mark = absent)');
select t.check(shift_work_save(array[(iraq_now()::date + 1)], 'evening', null,
                 '[{"worker_id": 9401, "job": "worker", "title": "x", "salary": 1000}]')->>'status' = 'future', 'no future days');
select t.check(shift_work_save('{2026-09-20}', 'evening', null,
                 '[{"worker_id": 9401, "job": "worker", "title": "x"}]')->>'status' = 'invalid', 'a salary is required');
select t.check((select count(*) from audit_log where tbl = 'shift_work' and worker_id = 9402) = 3, 'audited');

-- ── مانگی داخراو ──────────────────────────────────────────────────
select t.check(close_month('2026-09-01') = 'ok', 'close September');
select t.check((select count(*) = 2 and sum(net) = 349250 from payroll('2026-09-01') where worker_id = 9403),
               'the saved list keeps both rows');
select t.check(shift_work_save('{2026-09-20}', 'evening', null,
                 '[{"worker_id": 9401, "job": "worker", "title": "x", "salary": 1000}]')->>'status' = 'closed',
               'nothing new in a closed month');
select t.check(shift_work_delete(array(select id from shift_work where worker_id = 9401))->>'status' = 'closed',
               'nothing removed either');
select t.check((shift_work_list('2026-09-01')->>'closed')::boolean, 'the screen knows it is closed');
select t.check(reopen_month('2026-09-01') = 'ok', 'reopen');

-- ── مانگی ئێستا: تەنها ڕۆژە تێپەڕیوەکان ──────────────────────────
reset role;
insert into attendance (worker_id, shift, work_date, present, team)
  select 9404, 'morning', g::date, true, 'street'
    from generate_series(date_trunc('month', iraq_now())::date, iraq_now()::date - 1, interval '1 day') g
   where rest_day(g::date) is null and g::date < iraq_now()::date - 1
     and not exists (select 1 from attendance a where a.worker_id = 9404 and a.work_date = g::date);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
do $$
declare y date := iraq_now()::date - 1;
        moved int;
begin
  if extract(day from iraq_now()) < 2 then return; end if;
  if month_closed(y) then return; end if;
  moved := case when rest_day(y) is null then 1 else 0 end;
  perform t.check(shift_work_save(array[y], 'morning', null,
                    '[{"worker_id": 9404, "job": "worker", "title": "سەر کابیسە", "salary": 380000}]')->>'status' = 'ok',
                  'yesterday on the compactor');
  perform t.check((select days_absent = 0 and work_days = 30 - moved
                     from payroll(iraq_now()::date) where worker_id = 9404 and title <> 'سەر کابیسە'),
                  'current month: the moved day is not also counted as absent');
  perform t.check((select work_days = 1 and net = 12750 from payroll(iraq_now()::date)
                    where worker_id = 9404 and title = 'سەر کابیسە'), 'current month: its own row');
  perform shift_work_delete(array(select id from shift_work where worker_id = 9404));
end $$;
