-- 👤 یەک کەس بە دوو مووچە: جادە + کابیسە (تۆمارە کۆنەکە ناچالاکە)، و شۆفێری بەیانی + کرێکاری ئێواران.
--    تەممووزی ٢٠٢٥: هیچ تاقیکردنەوەیەکی تر ئەم مانگە بەکارناهێنێت
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003811', '07500003811@x', '{"name": "دوو شوێنی تاقی", "phone": "07500003811"}'),
  ('00000000-0000-0000-0000-000000003821', '07500003821@x', '{"name": "شۆفێر و کرێکاری تاقی", "phone": "07500003821"}'),
  ('00000000-0000-0000-0000-000000003831', '07500003831@x', '{"name": "تەنها یەک", "phone": "07500003831"}');
insert into teams (key, name) values ('spst', 'جادەی دووان'), ('spco', 'کابیسەی دووان');
-- (کرێکارە جێگیرەکان: پێش ئەو مانگە دامەزراون)
insert into workers (id, team, name, job, title, active, created_at, removed_at) values
  (3810, 'spco', 'دلێر سەردار دوو شوێن',  'worker', 'ژینگەپارێز سەر کابیسە', false, '2025-01-01', '2025-08-01'),
  (3811, 'spst', 'دلێر سەردار دوو شوێن',  'worker', 'ژینگەپارێز',            true,  '2025-01-01', null),
  (3821, 'spco', 'شێرکۆ نەوزاد دوو شەفت', 'driver', 'شۆفێر کابیسە',          true,  '2025-01-01', null),
  (3822, 'spst', 'شێرکۆ نەوزاد دوو شەفت', 'worker', 'ژینگەپارێز ناو بازاڕ',  true,  '2025-01-01', null),
  (3831, 'spst', 'تەنها یەک تۆمار تاقی',  'worker', 'ژینگەپارێز',            true,  '2025-01-01', null);
insert into worker_shifts (worker_id, shift, monthly_salary, since) values
  (3810, 'morning', 380000, null), (3811, 'morning', 330000, null), (3821, 'morning', 400000, null),
  (3822, 'evening', 330000, null), (3831, 'morning', 330000, null);
update profiles set role = 'worker', worker_id = 3811 where id = '00000000-0000-0000-0000-000000003811';
update profiles set role = 'worker', worker_id = 3821 where id = '00000000-0000-0000-0000-000000003821';
update profiles set role = 'worker', worker_id = 3831 where id = '00000000-0000-0000-0000-000000003831';
-- تەممووز: ٢ و ٣ و ٥ لە کابیسە (تۆمارە کۆنەکە)، ٨ و ٩ بەڕاستی نەهات، ئەوانی تر لە جادە
insert into attendance (worker_id, shift, work_date, team, present)
select 3811, 'morning', g::date, 'spst', g::date not in ('2025-07-02', '2025-07-03', '2025-07-05', '2025-07-08', '2025-07-09')
  from generate_series('2025-07-01'::date, '2025-07-31', interval '1 day') g where rest_day(g::date) is null;
insert into attendance (worker_id, shift, work_date, team, present) values
  (3810, 'morning', '2025-07-02', 'spco', true), (3810, 'morning', '2025-07-03', 'spco', true), (3810, 'morning', '2025-07-05', 'spco', true);

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"pay_by_days": true, "rest_day_overtime": false, "worker_sees_money": true}') = 'ok', 'workers see their pay');
reset role;
-- لیستی فەرمی وەک مانگی ١٠ـی ڕاستەقینە: هەر بەشێک لەسەر تۆماری خۆی
insert into closed_months (month, closed_by, payroll) values ('2025-07-01', 'x', '[
  {"worker_id": 3811, "name": "دلێر سەردار دوو شوێن", "job": "worker", "title": "ژینگەپارێز", "team": "spst", "shift": "morning",
   "monthly_salary": 330000, "work_days": 25, "days_absent": 5, "net": 275000, "deductions": 0, "food": 0},
  {"worker_id": 3810, "name": "دلێر سەردار دوو شوێن", "job": "worker", "title": "ژینگەپارێز سەر کابیسە", "team": "spco", "shift": "morning",
   "monthly_salary": 380000, "work_days": 3, "days_absent": 27, "net": 38000, "deductions": 0, "food": 0},
  {"worker_id": 3821, "name": "شێرکۆ نەوزاد دوو شەفت", "job": "driver", "title": "شۆفێر کابیسە", "team": "spco", "shift": "morning",
   "monthly_salary": 400000, "work_days": 30, "days_absent": 0, "net": 400000, "deductions": 0, "food": 0},
  {"worker_id": 3822, "name": "شێرکۆ نەوزاد دوو شەفت", "job": "worker", "title": "ژینگەپارێز ناو بازاڕ", "team": "spst", "shift": "evening",
   "monthly_salary": 330000, "work_days": 27, "days_absent": 3, "net": 297000, "deductions": 0, "food": 0},
  {"worker_id": 3831, "name": "تەنها یەک تۆمار تاقی", "job": "worker", "title": "ژینگەپارێز", "team": "spst", "shift": "morning",
   "monthly_salary": 330000, "work_days": 29, "days_absent": 1, "net": 319000, "deductions": 0, "food": 0}]');
set role authenticated;

-- ── پێش بەستنەوە: هەر باجێک تەنها نیوەی مووچەکە پیشان دەدات ──────────
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((pay_lookup('KW:3811', '2025-07-01')->>'amount')::numeric = 275000
               and (pay_lookup('KW:3810', '2025-07-01')->>'amount')::numeric = 38000, 'two records, two halves');
select t.check(pay_expected('2025-07-01') = 5, 'five rows count as five people');
create temp table before as select sum(net) as net, count(*) as n from month_report('2025-07-01');

-- ── بەستنەوە ───────────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000003811');
select t.check(link_person(3811, 3810) = 'forbidden' and unlink_person(3811) = 'forbidden', 'only the admin links records');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(link_person(3811, 3811) = 'not_found' and link_person(3811, 999999) = 'not_found' and unlink_person(3811) = 'not_found',
               'two different existing records are needed');
select t.check(link_person(3810, 3811) = 'ok' and link_person(3822, 3821) = 'ok', 'linked');
select t.check(link_person(3811, 3810) = 'already', 'a second time says so');
select t.check((select array_agg(id || ':' || coalesce(same_as::text, '-') order by id) from workers where id between 3810 and 3831)
               = array['3810:3811', '3811:-', '3821:-', '3822:3821', '3831:-'],
               'the main record is the active one with the account');
select t.check(exists (select 1 from audit_log where worker_id = 3811 and summary like 'هەمان کەس، مووچەیان پێکەوە:%'), 'in the activity log');
select t.check((select net from before) = (select sum(net) from month_report('2025-07-01'))
               and (select n from before) = (select count(*) from month_report('2025-07-01')), 'the pay list itself does not change');
select t.check(pay_expected('2025-07-01') = 3, 'three people have to be paid');

-- ── 💰 سکان: هەر باجێک بێت، کۆی هەردوو بەشەکە ─────────────────────────
select t.check((select l->>'status' = 'ok' and (l->>'id')::int = 3811 and (l->>'amount')::numeric = 313000 and l->>'paid_at' is null
                       and jsonb_array_length(l->'parts') = 2 and l->'parts'->0->>'title' = 'ژینگەپارێز' and l->'parts'->0->>'days' = '25'
                       and l->'parts'->1->>'title' = 'ژینگەپارێز سەر کابیسە' and (l->'parts'->1->>'amount')::numeric = 38000
                  from (select pay_lookup(c, '2025-07-01') l) x), 'badge ' || c || ' shows both halves and the total')
  from (values ('KW:3811'), ('KW-03810'), ('3810')) v(c);
select t.check((select l->>'id' = '3821' and (l->>'amount')::numeric = 697000 and l->'parts'->0->>'shift' = 'morning' and l->'parts'->1->>'shift' = 'evening'
                  from (select pay_lookup('KW:3822', '2025-07-01') l) x), 'driver in the morning, worker in the evening: one person');
select t.check((select jsonb_array_length(l->'parts') = 1 and (l->>'amount')::numeric = 319000 from (select pay_lookup('KW:3831', '2025-07-01') l) x),
               'one record stays as it was');
select t.check((select l->>'status' = 'ok' and (l->>'amount')::numeric = 313000 from (select pay_record(3810, '2025-07-01', true) l) x), 'paid once with the old badge');
select t.check(pay_record(3811, '2025-07-01', true)->>'status' = 'already' and pay_record(3810, '2025-07-01', true)->>'status' = 'already',
               'the other badge cannot be paid again');
select t.check((select worker_id = 3811 and amount = 313000 and worker_ids @> '{3810,3811}' and cardinality(worker_ids) = 2 from pay_list('2025-07-01')),
               'one payout for the person; the pay sheet can mark both rows');
select t.check((select l->>'paid_at' is not null and (l->>'paid_amount')::numeric = 313000 from (select pay_lookup('KW:3810', '2025-07-01') l) x), 'and both badges say it is paid');
reset role;
select t.check((select count(*) = 1 and bool_and(body like '%313,000 دینار (ژینگەپارێز 275,000 + ژینگەپارێز سەر کابیسە 38,000)%')
                  from push_outbox where user_id = '00000000-0000-0000-0000-000000003811' and key like 'pay-%'), 'one notice with both parts');
set role authenticated;
select t.check(pay_undo((select id from pay_list('2025-07-01'))) = 'ok', 'undo');
select t.check(pay_lookup('KW:3811', '2025-07-01')->>'paid_at' is null, '…and it can be paid again');

-- ── 🧾 «مووچەی من» ─────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000003811');
select t.check((select count(*) = 2 and sum(net) = 313000 from my_month('2025-07-01')), 'the worker sees both halves and the total');
select t.check((select worker_id = 3811 and work_title is null and days_present = 25 and moved_days = 3 and days_absent = 2
                       and monthly_salary = 297000 and absence_deduction = 22000 and net = 275000
                  from my_month('2025-07-01') limit 1), 'three days at the compactor are not absence; two real ones are');
select t.check((select worker_id = 3810 and paid_days = 3 and days_absent = 0 and net = 38000 and monthly_salary = 38000
                  from my_month('2025-07-01') where work_title = 'ژینگەپارێز سەر کابیسە'), 'the other half is its own work');
select t.check((select array_agg(extract(day from day)::int order by day) = '{8,9}' from my_unpaid_days('2025-07-01') where extract(isodow from day) <> 5),
               'unpaid days: only the two real absences');
select t.check((select array_agg(worker_id || ':' || team_name order by main desc) = '{3811:جادەی دووان,3810:کابیسەی دووان}' from person_records()), 'the names of the places');
select t.check((select count(*) = 2 from person_records(3831)) and not exists (select 1 from person_records(3831) where worker_id = 3831),
               'a worker cannot ask about someone else');
select t.as_user('00000000-0000-0000-0000-000000003821');
select t.check((select count(*) = 2 and sum(net) = 697000 and bool_and(work_title is null) and min(shift) = 'evening' and bool_and(moved_days = 0)
                  from my_month('2025-07-01')), 'two shifts stay two normal rows');
select t.as_user('00000000-0000-0000-0000-000000003831');
select t.check((select count(*) = 1 and sum(net) = 319000 and sum(days_absent) = 1 from my_month('2025-07-01')) and (select count(*) = 1 from person_records()),
               'others see only their own');

-- ── سەرپەرشتیار: مێژووی مووچە و لیستی مانگ ──────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) = 2 and sum(net) = 313000 and string_agg(notes, '|' order by work_days desc) = 'ژینگەپارێز|ژینگەپارێز سەر کابیسە'
                  from worker_pay_history(w, 36) where month = '2025-07-01'), 'pay history of ' || w || ' has both parts')
  from (values (3811), (3810)) v(w);
select t.check((select count(*) = 1 and bool_and(notes is null) from worker_pay_history(3831, 36) where month = '2025-07-01'), 'one row: no extra text');
select t.check((select bool_and(active) from month_report('2025-07-01') where worker_id in (3810, 3811)), 'he did not leave: his other record is active');

-- ── 📥 لیستی کۆمپانیا: دوو ڕیزی هەمان ناو بۆ تۆمارە کاراکە دەچن ────────
select t.check((select array_agg((x->>'worker_id')::int order by (x->>'i')::int) = '{3811,3811,3821,3822}'
                  from jsonb_array_elements(import_month_payroll('2025-08-01', '[
  {"name": "دلێر سەردار دوو شوێن", "shift": "morning", "job": "worker", "title": "ژینگەپارێز", "monthly_salary": 330000, "work_days": 25, "net": 275000},
  {"name": "دلێر سەردار دوو شوێن", "shift": "morning", "job": "worker", "title": "ژینگەپارێز سەر کابیسە", "monthly_salary": 380000, "work_days": 5, "net": 63250},
  {"name": "شێرکۆ نەوزاد دوو شەفت", "shift": "morning", "job": "driver", "title": "شۆفێر کابیسە", "monthly_salary": 400000, "work_days": 30, "net": 400000},
  {"name": "شێرکۆ نەوزاد", "shift": "evening", "job": "worker", "title": "ژینگەپارێز ناو بازاڕ", "monthly_salary": 330000, "work_days": 30, "net": 330000}
]'::jsonb, true, true)->'matches') x), 'the merged old record is never picked, the evening record is');
select t.check((pay_lookup('KW:3810', '2025-08-01')->>'amount')::numeric = 338250, 'and one scan pays both rows');
select t.check((select days_absent = 0 and moved_days = 5 and absence_deduction = 0 and net = 275000
                  from month_report('2025-08-01') where worker_id = 3811 and work_title is null), 'days in the second row are not absence');
select t.check(reopen_month('2025-08-01') = 'ok' and reopen_month('2025-07-01') = 'ok', 'reopen');

-- ── 📦 مەخزەن: باجی کۆن ← تۆمارە کاراکە ────────────────────────────────
select t.check((select l->>'status' = 'ok' and (l->>'id')::int = 3811 from (select store_lookup('KW:3810') l) x)
               and (select l->>'status' = 'ok' and (l->>'id')::int = 3822 from (select store_lookup('KW:3822') l) x), 'the store accepts the old badge');

-- ── جیاکردنەوە، پاراستن ─────────────────────────────────────────────
select t.check(unlink_person(3810) = 'ok', 'unlink');
select t.check((select same_as is null from workers where id = 3810), 'it has no main record any more');
select t.check((select l->>'status' = 'inactive' from (select store_lookup('KW:3810') l) x), 'the old record is on its own again');
select t.check(link_person(3831, 3811) = 'ok' and link_person(3822, 3831) = 'ok', 'two groups are joined');
select t.check((select count(distinct coalesce(same_as, id)) = 1 from workers where id in (3811, 3821, 3822, 3831))
               and not exists (select 1 from workers a join workers b on b.id = a.same_as where b.same_as is not null), 'one person, no chains');
select t.check(unlink_person((select coalesce(same_as, id) from workers where id = 3811)) = 'ok', 'unlink the main record');
select t.check(not exists (select 1 from workers where id between 3810 and 3831 and same_as is not null), 'everyone is on their own again');
reset role;
select t.check(t.rows($$update workers set same_as = 3811 where id = 3811$$) = -2, 'a record cannot be the same as itself');
select t.check(not has_function_privilege('authenticated', f, 'execute'), f || ' is internal')
  from unnest(array['public.person_ids(bigint)', 'public.person_main(bigint)', 'public.badge_worker(bigint)',
                    'public.pay_parts(bigint,date)', 'public.pay_amount(bigint,date)', 'public.report_shown(date,bigint)']) f;
select t.check(not has_function_privilege('anon', f, 'execute'), f || ' is not for anon')
  from unnest(array['public.link_person(bigint,bigint)', 'public.unlink_person(bigint)', 'public.person_records(bigint)',
                    'public.pay_list(date)', 'public.pay_record(bigint,date,boolean)', 'public.pay_lookup(text,date)']) f;
