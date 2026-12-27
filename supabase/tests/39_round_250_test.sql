-- 💰 پوختە بۆ نزیکترین ٢٥٠ دینار، وەک لیستی کۆمپانیا: MROUND(ڕۆژ × ڕۆژانە + پاداشت − سزا، 250)
--    ئەیلوولی ٢٠٢٦: ٣٠ ڕۆژ، هەینی = ٤، ١١، ١٨، ٢٥
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into teams (key, name) values ('rnst', 'جادەی خڕکردنەوە'), ('rnco', 'کابیسەی خڕکردنەوە');
insert into workers (id, team, name, job, title, foreign_worker, food_allowance, created_at) values
  (3901, 'rnst', 'خڕ نەهاتوو',   'worker', 'ژینگەپارێز', false, 0, '2026-01-01'),
  (3902, 'rnst', 'خڕ ڕۆژی زیادە', 'worker', 'ژینگەپارێز', false, 0, '2026-01-01'),
  (3903, 'rnst', 'خڕ سزا',       'worker', 'ژینگەپارێز', false, 0, '2026-01-01'),
  (3904, 'rnst', 'خڕ دۆلار',     'worker', 'ژینگەپارێز', true,  0, '2026-01-01'),
  (3905, 'rnst', 'خڕ نیوە',      'worker', 'ژینگەپارێز', false, 0, '2026-01-01'),
  (3906, 'rnst', 'خڕ جێگرەوە',   'worker', 'ژینگەپارێز', false, 0, '2026-01-01'),
  (3907, 'rnst', 'خڕ ئێواران',   'worker', 'ژینگەپارێز', false, 0, '2026-01-01'),
  (3908, 'rnst', 'خڕ خواردن',    'worker', 'ژینگەپارێز', false, 30100, '2026-01-01'),
  (3909, 'rnco', 'کابیسەی خڕ',   'worker', 'سەر کابیسە', false, 0, '2026-01-01');
insert into worker_shifts (worker_id, shift, monthly_salary, currency, since)
select id, 'morning', case id when 3904 then 300 when 3905 then 300125 when 3909 then 450000 else 400000 end,
       case id when 3904 then 'USD' else 'IQD' end, null
  from generate_series(3901, 3909) id;
delete from exchange_rates where month = '2026-09-01';
insert into exchange_rates values ('2026-09-01', 1676);
-- هەموویان ئامادەن، جگە لە «نەهاتوو» و «دۆلار»: ١٤ ڕۆژی کار نەهاتن (یەکشەممە تا پێنجشەممە، بێ شەممە)
insert into attendance (worker_id, shift, work_date, team, present)
select w.id, 'morning', g::date, w.team,
       not (w.id in (3901, 3904) and extract(isodow from g) <> 6 and g between '2026-09-06' and '2026-09-23')
  from workers w, generate_series('2026-09-01'::date, '2026-09-30', interval '1 day') g
 where w.id between 3901 and 3909 and rest_day(g::date) is null;
-- «جێگرەوە» دوو ڕۆژ لە کابیسە
insert into assignments (worker_id, from_team, to_team, work_date, shift) values
  (3906, 'rnst', 'rnco', '2026-09-08', 'morning'), (3906, 'rnst', 'rnco', '2026-09-09', 'morning');
update attendance set team = 'rnco' where worker_id = 3906 and work_date in ('2026-09-08', '2026-09-09');
insert into shift_work (worker_id, work_date, shift, job, title, monthly_salary)
values (3907, '2026-09-10', 'evening', 'worker', 'سەر گڵابە', 330000);
insert into closed_months (month, closed_by, payroll)
values ('2026-02-01', 'test', '[{"worker_id": 3901, "name": "x", "shift": "morning", "net": 213333, "monthly_salary": 400000, "work_days": 16}]');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"pay_by_days": true, "rest_day_overtime": false}') = 'ok', 'pay by attendance days');
insert into adjustments (worker_id, kind, amount, days, shift, work_date) values
  (3902, 'overtime', 1, 1, 'morning', '2026-09-10'), (3903, 'deduction', 6600, null, 'morning', '2026-09-10'),
  (3906, 'overtime', 1, 1, 'morning', '2026-09-10'), (3907, 'deduction', 6600, null, 'evening', '2026-09-10');

select t.check((select work_days = 16 and net = 213250 from payroll('2026-09-01') where worker_id = 3901),
               '16 days of 400,000: 213,333 becomes 213,250');
select t.check((select net = 413250 and overtime = 13333 and overtime_days = 1 from payroll('2026-09-01') where worker_id = 3902),
               'one extra day: the bonus stays exact, only the net is rounded');
select t.check((select net = 393500 and deductions = 6600 from payroll('2026-09-01') where worker_id = 3903),
               'a fine stays exact, 393,400 goes up to 393,500');
select t.check((select net = 300250 from payroll('2026-09-01') where worker_id = 3905), 'exactly half goes up, like MROUND');
select t.check((select net = 430000 and food = 30100 from payroll('2026-09-01') where worker_id = 3908), 'the food allowance is rounded with the rest');
select t.check((select work_days = 16 and net = 502800 - round(502800 / 30.0 * 14) and net % 250 <> 0 from payroll('2026-09-01') where worker_id = 3904),
               'dollar salaries are not rounded');
-- ٢٨ ڕۆژ + یەک ڕۆژی زیادە: 373,333 + 13,333 = 386,667 ← 386,750. یەک جار خڕ دەکرێتەوە، نەک دوو جار (386,500)
select t.check((select net = 386750 from payroll('2026-09-01') where worker_id = 3906 and work_days = 28)
               and (select net = 30000 from payroll('2026-09-01') where worker_id = 3906 and work_days = 2),
               'a borrowed worker: each row is rounded once');
select t.check((select net = 4500 and deductions = 6600 from payroll('2026-09-01') where worker_id = 3907 and shift = 'evening'),
               'an extra shift with a fine: 11,000 - 6,600');

select t.check((select count(*) = 9 from month_report('2026-09-01') where worker_id between 3901 and 3908 and salary_usd is null)
               and not exists (select 1 from month_report('2026-09-01') where salary_usd is null and net % 250 <> 0),
               'every dinar row of the month is a multiple of 250');
select t.check(not exists (select 1 from month_report('2026-09-01')
                            where monthly_salary - absence_deduction - deductions + overtime + food <> net),
               'the parts always add up to the net');
select t.check((select r.net from month_report('2026-09-01') r where r.worker_id = 3901) = (select net from payroll('2026-09-01') where worker_id = 3901),
               'the report and the payroll list agree');
select t.check((select net = 213333 from payroll('2026-02-01') where worker_id = 3901), 'a closed month keeps its own numbers');

-- 🔍 بەراورد لەگەڵ Excel ی کۆمپانیا: جیاوازیی خڕکردنەوە بە هەڵە ناژمێردرێت
select t.check((select (x->'compare'->>'same')::int >= 2
                       and not exists (select 1 from jsonb_array_elements(x->'compare'->'rows') r where (r->>'worker_id')::int in (3901, 3903))
                  from import_month_payroll('2026-09-01', '[
                    {"name": "خڕ نەهاتوو", "shift": "morning", "title": "ژینگەپارێز", "monthly_salary": 400000, "work_days": 16, "net": 213250},
                    {"name": "خڕ سزا", "shift": "morning", "title": "ژینگەپارێز", "monthly_salary": 400000, "work_days": 30, "deductions": 6600, "net": 393500}]', false) x),
               'the company''s rounded list matches the app');
reset role;
