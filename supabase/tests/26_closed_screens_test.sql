-- 🔒 مانگی داخراو: «ڕاپۆرت» و «مووچەی من» وەک لیستی فەرمی.
\set ON_ERROR_STOP 1

insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000009801', '07500009801@x', '{"name": "داخستن تاقی", "phone": "07500009801"}'),
  ('00000000-0000-0000-0000-000000009802', '07500009802@x', '{"name": "داخستن دووەم", "phone": "07500009802"}');
select t.as_user('00000000-0000-0000-0000-000000000001');
-- (کرێکاری جێگیرن: پێش ئەو مانگانە دامەزراون)
insert into workers (id, team, name, job, created_at) values
  (9801, 'street', 'داخستن تاقی', 'worker', '2025-01-01'), (9802, 'street', 'داخستن دووەم', 'worker', '2025-01-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since) values
  (9801, 'morning', 300000, null), (9802, 'morning', 300000, null);
set role authenticated;
select t.check(set_features('{"pay_by_days": true, "rest_day_overtime": false, "worker_sees_money": true}') = 'ok',
               'pay by attendance days');
select t.check(set_user_role('00000000-0000-0000-0000-000000009801', 'worker', '{}', 9801) = 'ok'
               and set_user_role('00000000-0000-0000-0000-000000009802', 'worker', '{}', 9802) = 'ok', 'two worker accounts');
reset role;
-- مانگی ٣/٢٠٢٥: زۆربەی ڕۆژەکان تۆمار نەکراون
insert into attendance (worker_id, shift, work_date, present, team) values
  (9801, 'morning', '2025-03-03', true, 'street'), (9802, 'morning', '2025-03-04', false, 'street');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select sum(net) < 100000 from month_report('2025-03-01') where worker_id = 9801),
               'an open month is computed from attendance');

select t.check(import_month_payroll('2025-03-01', '[
  {"name": "داخستن تاقی", "shift": "morning", "job": "worker", "title": "ژینگەپارێز", "monthly_salary": 300000, "work_days": 30, "net": 300000},
  {"name": "داخستن دووەم", "shift": "morning", "job": "worker", "title": "ژینگەپارێز", "monthly_salary": 300000, "work_days": 25, "net": 250000},
  {"name": "داخستن تاقی", "shift": "morning", "job": "worker", "title": "جومعان", "monthly_salary": 300000, "work_days": 0, "overtime_days": 4, "overtime_money": 40000, "net": 40000},
  {"name": "نەناسراوی یەکەم قازی", "shift": "morning", "job": "worker", "monthly_salary": 200000, "work_days": 30, "net": 200000},
  {"name": "بێگانەی دووەم مەنسووری", "shift": "morning", "job": "worker", "monthly_salary": 200000, "work_days": 15, "net": 100000}
]'::jsonb, true, true)->>'status' = 'ok', 'the company list closes the month');

-- ── «ڕاپۆرت» ──────────────────────────────────────────────────────
select t.check((select count(*) = 5 and sum(net) = 890000 from month_report('2025-03-01')),
               'the screen shows the official rows and total');
select t.check((select sum(net) from month_report('2025-03-01')) = (select sum(net) from payroll('2025-03-01')),
               'screen and Excel agree');
select t.check((select count(distinct worker_id) = 2 from month_report('2025-03-01') where worker_id < 0),
               'unlinked rows stay separate people');
select t.check((select monthly_salary = 300000 and days_present = 30 and absence_deduction = 0 and overtime = 0
                       and work_title is null
                  from month_report('2025-03-01') where worker_id = 9801 and net = 300000), 'the main row');
select t.check((select monthly_salary = 0 and absence_deduction = 0 and overtime = 40000 and work_title = 'جومعان'
                       and paid_days = 0 and days_absent = 0
                  from month_report('2025-03-01') where worker_id = 9801 and net = 40000), 'a second row is its own work');
select t.check((select monthly_salary = 300000 and absence_deduction = 50000 and overtime = 0 and days_absent = 5
                  from month_report('2025-03-01') where worker_id = 9802), 'absence is shown as the official list has it');

-- ── «مووچەی من» ───────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000009801');
select t.check((select count(*) = 2 and sum(net) = 340000 from my_month('2025-03-01')),
               'the worker sees what will be paid');
select t.check((select count(*) from month_report('2025-03-01')) = 0, 'still admin only');
select t.check((select count(*) from my_unpaid_days('2025-03-01')) = 0, 'no unpaid days when the list has none');
select t.check(t.rows($$select * from report_shown('2025-03-01')$$) = -1, 'the inner function is not callable');
select t.as_user('00000000-0000-0000-0000-000000009802');
select t.check((select count(*) = 1 and min(day) = '2025-03-04' and min(kind) = 'absent' from my_unpaid_days('2025-03-01')),
               'only the recorded absence, not every unrecorded day');

-- ── مانگی کراوە وەک پێشوو دەژمێردرێت، و ڕۆژی ئیشی شەفت بێ پارە نییە ──
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(reopen_month('2025-03-01') = 'ok', 'reopen');
select t.check((select sum(net) < 100000 from month_report('2025-03-01') where worker_id = 9801), 'live again');
select t.check(shift_work_save('{2025-04-01}', 'morning', null,
                 '[{"worker_id": 9801, "job": "worker", "title": "ژینگەپارێز سەر کابیسە", "salary": 380000}]')->>'status' = 'ok',
               'one day elsewhere');
select t.as_user('00000000-0000-0000-0000-000000009801');
select t.check(not exists (select 1 from my_unpaid_days('2025-04-01') where day = '2025-04-01')
               and exists (select 1 from my_unpaid_days('2025-04-01') where day = '2025-04-02'),
               'the moved day is not listed as unpaid');
reset role;

-- 📅 کرێکار دەبینێت بۆچی هەینییەک بێ پارەیە (شەممەی دوای نەهات)
reset role;
insert into attendance (worker_id, shift, work_date, team, present, note)
select 9802, 'morning', d, 'street', false, 'نەهات' from (values ('2025-05-03'::date)) v(d)
  where exists (select 1 from workers where id = 9802);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000009802');
select t.check(exists (select 1 from my_unpaid_days('2025-05-01') where day = '2025-05-02' and kind = 'absent'
                        and note = 'شەممەی دوای نەهاتوویت')
               and exists (select 1 from my_unpaid_days('2025-05-01') where day = '2025-05-03' and note = 'نەهات'),
               'the worker sees the Saturday and the Friday it cost');
reset role;

