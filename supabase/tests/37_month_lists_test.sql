-- 📋 لیستی مانگ: وازهێنان، جێگرەوەی چەند ڕۆژێک، کاری نوێ، شەفتی کاتی.
--    ئەیلوولی ٢٠٢٦: ٣٠ ڕۆژ، هەینی = ٤، ١١، ١٨، ٢٥
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003751', '07500003751@x', '{"name": "چاودێری کابیسەی تاقی", "phone": "07500003751"}'),
  ('00000000-0000-0000-0000-000000003752', '07500003752@x', '{"name": "چاودێری جادەی تاقی", "phone": "07500003752"}'),
  ('00000000-0000-0000-0000-000000003712', '07500003712@x', '{"name": "نوێی ٢٠", "phone": "07500003712"}');
insert into teams (key, name) values ('mlst', 'جادەی تاقی'), ('mlco', 'کابیسەی تاقی'), ('mlmk', 'بازاڕی تاقی');
insert into workers (id, team, name, job, title, foreign_worker, food_allowance, created_at) values
  (3701, 'mlco', 'کابیسەی یەک',   'worker', 'ژینگەپارێز سەر کابیسە', false, 0, '2026-01-01'),
  (3702, 'mlco', 'کابیسەی دوو',   'worker', 'ژینگەپارێز سەر کابیسە', false, 0, '2026-01-01'),
  (3703, 'mlco', 'کابیسەی کۆن',   'worker', 'ژینگەپارێز سەر کابیسە', false, 0, '2026-01-01'),
  (3705, 'mlmk', 'بازاڕی',        'worker', 'ژینگەپارێز',            false, 0, '2026-01-01'),
  (3710, 'mlst', 'وازهێنەر',      'worker', 'ژینگەپارێز',            false, 0, '2026-01-01'),
  (3711, 'mlst', 'جێگرەوە',       'worker', 'ژینگەپارێز',            false, 0, '2026-01-01'),
  (3712, 'mlst', 'نوێی ٢٠',       'worker', 'ژینگەپارێز',            false, 0, '2026-09-20'),
  (3713, 'mlst', 'بۆ بازاڕ',      'worker', 'ژینگەپارێز',            false, 0, '2026-01-01'),
  (3714, 'mlst', 'ئێوارانی کاتی', 'worker', 'ژینگەپارێز',            false, 50000, '2026-01-01'),
  (3715, 'mlst', 'گەڕاوە',        'worker', 'ژینگەپارێز',            false, 0, '2026-01-01'),
  (3716, 'mlst', 'مۆڵەت و واز',   'worker', 'ژینگەپارێز',            false, 0, '2026-01-01'),
  (3717, 'mlst', 'بیانی',         'worker', 'ژینگەپارێز',            true,  0, '2026-01-01'),
  (3718, 'mlst', 'بەیانی بۆ ئێوارە', 'worker', 'ژینگەپارێز',         false, 0, '2026-01-01'),
  (3719, 'mlst', 'وازهێنەری غایب', 'worker', 'ژینگەپارێز',           false, 0, '2026-01-01'),
  (3720, 'mlst', 'نوێی غایب',     'worker', 'ژینگەپارێز',            false, 0, '2026-09-20');
insert into worker_shifts (worker_id, shift, monthly_salary, currency, since) values
  (3701, 'morning', 380000, 'IQD', null), (3702, 'morning', 380000, 'IQD', null), (3703, 'morning', 450000, 'IQD', null),
  (3705, 'morning', 330000, 'IQD', null), (3710, 'morning', 330000, 'IQD', null), (3711, 'morning', 330000, 'IQD', null),
  (3712, 'morning', 330000, 'IQD', null), (3713, 'morning', 330000, 'IQD', null), (3714, 'morning', 330000, 'IQD', null),
  (3714, 'evening', 210000, 'IQD', null), (3715, 'morning', 330000, 'IQD', null), (3716, 'morning', 330000, 'IQD', null),
  (3717, 'morning', 300, 'USD', null), (3718, 'morning', 300000, 'IQD', null), (3719, 'morning', 330000, 'IQD', null),
  (3720, 'morning', 330000, 'IQD', null);
-- ئامادە لە هەموو ڕۆژە ئاساییەکان، جگە لەو ڕۆژانەی لەوێ نەبوون
insert into attendance (worker_id, shift, work_date, team, present)
select w.id, 'morning', g::date, w.team, true
  from workers w, generate_series('2026-09-01'::date, '2026-09-30', interval '1 day') g
 where w.id between 3701 and 3718 and rest_day(g::date) is null
   and case w.id when 3710 then g <= '2026-09-03' when 3712 then g >= '2026-09-20'
                 when 3715 then g <= '2026-09-05' or g >= '2026-09-20' when 3716 then g <= '2026-09-03'
                 when 3718 then g <= '2026-09-14' else true end;
insert into attendance (worker_id, shift, work_date, team, present)
select 3714, 'evening', g::date, 'mlst', true
  from generate_series('2026-09-07'::date, '2026-09-13', interval '1 day') g where rest_day(g::date) is null;
-- «کابیسەی کۆن» (450,000) ٥ و ٦ نەهات؛ «جێگرەوە» و «بیانی» لە جادەوە هێنران، «بۆ بازاڕ» چووە بازاڕ
insert into assignments (worker_id, from_team, to_team, work_date, shift, replaces_worker) values
  (3711, 'mlst', 'mlco', '2026-09-05', 'morning', 3703), (3711, 'mlst', 'mlco', '2026-09-06', 'morning', 3703),
  (3717, 'mlst', 'mlco', '2026-09-06', 'morning', null), (3713, 'mlst', 'mlmk', '2026-09-08', 'morning', 3705);
update attendance a set team = g.to_team from assignments g
 where g.worker_id = a.worker_id and g.work_date = a.work_date and a.worker_id between 3701 and 3718;
update attendance set present = false where worker_id = 3703 and work_date in ('2026-09-05', '2026-09-06');
insert into attendance (worker_id, shift, work_date, team, present)
select x.id, 'morning', g::date, 'mlst', g::date <> all(x.missed)
  from (values (3719, '2026-09-01'::date, '2026-09-03'::date, '{2026-09-02,2026-09-03}'::date[]),
               (3720, '2026-09-20', '2026-09-30', '{2026-09-22,2026-09-23}')) x(id, a, b, missed),
       generate_series(x.a, x.b, interval '1 day') g
 where rest_day(g::date) is null;
update workers set active = false, removed_at = '2026-09-04 10:00+03' where id in (3710, 3716, 3719);
update workers set back_on = '2026-09-20' where id = 3715;
insert into leaves (worker_id, from_date, to_date, status, kind) values (3716, '2026-09-08', '2026-09-12', 'approved', 'sick');
insert into supervisor_teams (user_id, team) values
  ('00000000-0000-0000-0000-000000003751', 'mlco'), ('00000000-0000-0000-0000-000000003752', 'mlst');
update profiles set role = 'supervisor' where id in ('00000000-0000-0000-0000-000000003751', '00000000-0000-0000-0000-000000003752');
update profiles set role = 'worker', worker_id = 3712 where id = '00000000-0000-0000-0000-000000003712';

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"pay_by_days": true, "rest_day_overtime": false, "worker_sees_money": true}') = 'ok', 'pay by attendance days');
select t.check((select count(*) from generate_series('2026-09-01'::date, '2026-09-30', interval '1 day') g
                 where rest_day(g::date) is not null) = 4, 'September 2026 has four rest days');

-- ── ١. سێ ڕۆژ کاری کرد و وازی هێنا: ناوی دەمێنێت، تەنها ٣ ڕۆژ (پێشتر: ٣ + ٤ هەینی) ──
select t.check((select work_days = 3 and net = 33000 and notes = 'وازی هێناوە' from payroll('2026-09-01') where worker_id = 3710),
               'quit after three days: stays in the list, paid three days');
select t.check((select codes = rpad('PPP', 30, '-') from month_grid('2026-09-01', 'mlst') where worker_id = 3710),
               'and stays in the month''s attendance list');
select t.check((select work_days = 1 and notes = 'وازی هێناوە، 2 ڕۆژ ئامادەنەبوون' from payroll('2026-09-01') where worker_id = 3719),
               'the note counts only the days he was marked absent, not the days after he left');
select t.check(not exists (select 1 from payroll('2026-10-01') where worker_id = 3710)
               and not exists (select 1 from month_grid('2026-10-01', 'mlst') where worker_id = 3710), 'gone from the next month');
select t.check((select work_days = 3 and days_leave = 0 from payroll('2026-09-01') where worker_id = 3716),
               'leave approved for days after quitting is not paid');

-- ── ٢. جێگرەوە: ٢ ڕۆژ کابیسە (شەممە ٥ و ٦) و هەینی ٤ لەگەڵیان، ئەوانی تر جادە ← دوو ڕیز، هەرگیز زیاتر لە ٣٠ ڕۆژ ──
select t.check((select count(*) = 2 and sum(work_days) = 30 and sum(net) = 297000 + 38000 from payroll('2026-09-01') where worker_id = 3711),
               'a borrowed worker has two rows, 30 days together');
select t.check((select team = 'mlst' and monthly_salary = 330000 and notes = '3 ڕۆژ لە شوێنی تر'
                  from payroll('2026-09-01') where worker_id = 3711 and work_days = 27), 'his own team''s row: 27 days');
select t.check((select team = 'mlco' and title = 'ژینگەپارێز سەر کابیسە' and monthly_salary = 380000 and notes = 'ڕۆژانی 4، 5، 6'
                  from payroll('2026-09-01') where worker_id = 3711 and work_days = 3),
               'the other team''s row: usual rate of that job, not the personal rate of the one he replaced');
select t.check((select count(*) = 2 and count(*) filter (where team = 'mlco' and work_title is not null and paid_days = 3 and days_present = 2) = 1
                  from month_report('2026-09-01') where worker_id = 3711), 'the report shows him in both teams');
select t.check((select work_days = 27 and net = 405000 from payroll('2026-09-01') where worker_id = 3703),
               'the absent regular: two days and the Friday before the Saturday');
select t.check((select net = 380000 from payroll('2026-09-01') where worker_id = 3701), 'other regulars are untouched');
select t.check((select count(*) = 1 and sum(net) = 330000 from payroll('2026-09-01') where worker_id = 3713),
               'the same (or a lower) rate never splits or lowers the pay');
select t.check((select count(*) from payroll('2026-09-01') where worker_id = 3717) = 1, 'dollar salaries are never split');

-- ── ٣. لیستی غیابات: تەنها ئەو ڕۆژانەی وەرگیراوە ──
select t.check(exists (select 1 from roster('mlco', 'morning', '2026-09-05') where worker_id = 3711 and borrowed_from = 'جادەی تاقی')
               and not exists (select 1 from roster('mlco', 'morning', '2026-09-07') where worker_id = 3711),
               'on the compactor list only on the days he was taken');
select t.check((select codes = '---PPP' || repeat('-', 24) and borrowed_from = 'جادەی تاقی'
                  from month_grid('2026-09-01', 'mlco') where worker_id = 3711), 'the compactor''s month list keeps him to the end');
select t.check((select codes like 'PPPTTTPPPPP%' and borrowed_from is null from month_grid('2026-09-01', 'mlst') where worker_id = 3711),
               'his own list marks those days as elsewhere, with the Friday before that Saturday');
select t.check((select count(*) = 5 and max(ord) filter (where borrowed_from is null) < min(ord) filter (where borrowed_from is not null)
                  from month_grid('2026-09-01', 'mlco') with ordinality g(worker_id, name, team, shift, codes, early, job, title, borrowed_from, ord)),
               'borrowed people come after the team''s own');
select t.check((select count(*) from month_grid('2026-09-01') where worker_id = 3711) = 2, 'both lists in the full export');
select t.as_user('00000000-0000-0000-0000-000000003751');
select t.check((select array_agg(distinct team) = array['mlco'] and count(*) = 5 from month_grid('2026-09-01')),
               'the compactor supervisor sees only his list, borrowed people included');
select t.as_user('00000000-0000-0000-0000-000000003752');
select t.check(not exists (select 1 from month_grid('2026-09-01') where team = 'mlco'), 'the street supervisor does not see that list');

-- ── ٤. کرێکاری نوێ لە ٢٠ەوە: هەینییەکانی پێش دەستپێکردن بێ پارەن، و خۆی دەیبینێت ──
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select work_days = 11 and net = 121000 and notes = 'لە ڕۆژی 20 دەستی پێکردووە' from payroll('2026-09-01') where worker_id = 3712),
               'started on the 20th: ten days and one Friday');
select t.check((select work_days = 9 and notes = 'لە ڕۆژی 20 دەستی پێکردووە، 2 ڕۆژ ئامادەنەبوون' from payroll('2026-09-01') where worker_id = 3720),
               'days before the start are not called absence');
select t.check(not exists (select 1 from payroll('2026-08-01') where worker_id = 3712), 'not in the month before he started');
select t.as_user('00000000-0000-0000-0000-000000003712');
select t.check((select count(*) = 19 and count(*) filter (where note = 'پێش دەستپێکردنت') = 3 from my_unpaid_days('2026-09-01')),
               'his unpaid days add up, with the reason for the Fridays');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select work_days = 16 and net = 176000 from payroll('2026-09-01') where worker_id = 3715),
               'left and came back: no Fridays for the weeks away');

-- ── ٥. تۆماری دەستیی ئەدمین لە پێشترە؛ ڕیزە خۆکارەکان تەنها بۆ بینینن ──
select t.check((select count(*) = 3 and bool_and((x->>'id')::bigint < 0 and (x->>'auto')::boolean and x->>'note' in ('جێگرەوەی کابیسەی کۆن', 'هەینی: شەممەی دوای لەوێ بوو'))
                  from jsonb_array_elements(shift_work_list('2026-09-01')->'rows') x where (x->>'worker_id')::bigint = 3711),
               'the control screen shows the borrowed days');
select t.check((select shift_work_delete(array_agg((x->>'id')::bigint))->>'deleted' = '0'
                  from jsonb_array_elements(shift_work_list('2026-09-01')->'rows') x where (x->>'worker_id')::bigint = 3711),
               'they come from the attendance list: nothing to delete');
select t.check((select jsonb_array_length(x->'busy') = 1 from jsonb_array_elements(shift_work_people('morning', '{2026-09-05}')) x
                 where (x->>'id')::bigint = 3711), 'the entry screen says that day is taken');
select t.check(shift_work_save('{2026-09-05}', 'morning', null,
                 '[{"worker_id": 3711, "job": "worker", "title": "سەر تەنکەر", "salary": 420000}]')->>'status' = 'ok', 'admin records day 5 by hand');
select t.check((select sum(work_days) = 30 and count(*) = 3
                       and count(*) filter (where title = 'سەر تەنکەر' and work_days = 1 and monthly_salary = 420000) = 1
                       and count(*) filter (where title = 'ژینگەپارێز سەر کابیسە' and work_days = 1) = 1
                  from payroll('2026-09-01') where worker_id = 3711), 'the hand entry wins for its day; no day is paid twice');
reset role;
delete from shift_work where worker_id = 3711;

-- ── ٦. شەفتی ئێوارانی کاتی: دوای لابردن ڕۆژەکانی دەمێننەوە ──
delete from worker_shifts where worker_id = 3714 and shift = 'evening';
select t.check((select monthly_salary = 210000 and team is null and ended_on = iraq_now()::date from ended_shifts where worker_id = 3714),
               'a removed shift is kept');
update ended_shifts set since = '2026-09-07', ended_on = '2026-09-14' where worker_id = 3714;   -- وەک ئەوەی لەو مانگەدا ڕووی دابێت
insert into adjustments (worker_id, kind, amount, shift, work_date, status) values
  (3714, 'deduction', 5000, 'evening', '2026-09-10', 'approved'), (3714, 'overtime', 7000, null, '2026-09-10', 'approved');
set role authenticated;
select t.check((select work_days = 7 and net = 49000 - 5000 and food = 0 and notes like 'ئەم شەفتەی نەماوە%'
                  from payroll('2026-09-01') where worker_id = 3714 and shift = 'evening'),
               'six evenings and the Friday between them, with its own fine');
select t.check((select work_days = 30 and net = 330000 + 50000 + 7000 from payroll('2026-09-01') where worker_id = 3714 and shift = 'morning'),
               'the main job keeps the food allowance and general bonus');
select t.check((select active = false and paid_days = 7 from month_report('2026-09-01') where worker_id = 3714 and shift = 'evening'),
               'marked as ended in the report');
select t.check((select codes = '------PPPPPPP' || repeat('-', 17) and borrowed_from is null
                  from month_grid('2026-09-01', 'mlst') where worker_id = 3714 and shift = 'evening'), 'still in the evening list of that month');
select t.check(not exists (select 1 from payroll('2026-10-01') where worker_id = 3714 and shift = 'evening'), 'not in the next month');
reset role;
-- بەیانیان بوو، لە ١٥ەوە بوو بە ئێواران: هەینییەکان دوو جار حساب ناکرێن
delete from worker_shifts where worker_id = 3718;
update ended_shifts set ended_on = '2026-09-15' where worker_id = 3718;
insert into worker_shifts (worker_id, shift, monthly_salary, since) values (3718, 'evening', 300000, '2026-09-15');
insert into attendance (worker_id, shift, work_date, team, present)
select 3718, 'evening', g::date, 'mlst', true
  from generate_series('2026-09-15'::date, '2026-09-30', interval '1 day') g where rest_day(g::date) is null;
set role authenticated;
select t.check((select count(*) = 2 and sum(work_days) = 30 and sum(net) = 300000 from payroll('2026-09-01') where worker_id = 3718),
               'switched from morning to evening mid-month: one full month in all');
reset role;

-- ── ٧. بە هەڵە لابردن و گەڕاندنەوەی هەر ئەو ڕۆژە هیچ ناگۆڕێت ──
delete from worker_shifts where worker_id = 3701;
insert into worker_shifts (worker_id, shift, monthly_salary) values (3701, 'morning', 380000);
select t.check((select since is null from worker_shifts where worker_id = 3701), 'a shift put back the same day keeps its start');
insert into worker_shifts (worker_id, shift, monthly_salary) values (3701, 'evening', 210000);
select t.check((select since = iraq_now()::date from worker_shifts where worker_id = 3701 and shift = 'evening'), 'a new shift starts today');
set role authenticated;
select t.check((select net = 380000 from payroll('2026-09-01') where worker_id = 3701 and shift = 'morning')
               and not exists (select 1 from payroll('2026-09-01') where worker_id = 3701 and shift = 'evening'),
               'and does not appear in earlier months');
reset role;
update workers set active = false, removed_at = now() where id = 3702;
update workers set active = true, removed_at = null where id = 3702;
select t.check((select back_on is null from workers where id = 3702), 'removed by mistake and put back the same day');
update workers set active = false, removed_at = now() - interval '3 days' where id = 3702;
update workers set active = true, removed_at = null where id = 3702;
select t.check((select back_on = iraq_now()::date from workers where id = 3702), 'came back after some days');
insert into workers (id, team, name) values (3799, 'mlst', 'بۆ سڕینەوە');
insert into worker_shifts (worker_id, shift, monthly_salary) values (3799, 'morning', 300000);
delete from workers where id = 3799;
select t.check(not exists (select 1 from ended_shifts where worker_id = 3799), 'deleting a person leaves nothing behind');

-- ── ٨. داخستنی مانگ هەمان لیست هەڵدەگرێت ──
set role authenticated;
create temp table before_close as
  select worker_id, shift, team, active, paid_days, net from month_report('2026-09-01') where worker_id between 3701 and 3718;
select t.check(close_month('2026-09-01') = 'ok', 'close the month');
select t.check((select count(*) = 0 from (select * from before_close
                                          except all
                                          select worker_id, shift, team, active, paid_days, net from month_report('2026-09-01')) x),
               'every row is the same after closing');
select t.check((select count(*) = 1 from month_report('2026-09-01') where worker_id = 3711 and work_title = 'ژینگەپارێز سەر کابیسە' and paid_days = 3),
               'the borrowed days stay their own row');
select t.as_user('00000000-0000-0000-0000-000000003712');
select t.check((select count(*) from my_unpaid_days('2026-09-01')) = 19, 'and the worker still sees why');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(reopen_month('2026-09-01') = 'ok', 'reopen');

-- ── ٩. یاریدەدەرە ناوخۆییەکان داخراون ──
select t.check(t.rows($$select * from month_shifts('2026-09-01', '2026-10-01')$$) = -1
               and t.rows($$select * from rest_days_out('2026-09-01', '2026-10-01')$$) = -1
               and t.rows($$select * from work_days('2026-09-01', '2026-10-01')$$) = -1
               and t.rows($$select * from ended_shifts$$) = -1, 'inner helpers and the table are not reachable from the app');
reset role;
\echo '✔ month lists'
