-- 🔔 ئاگاداریی خۆکار: هەر ڕووداوێک، سویچەکان، و ڕاستکردنەوە
reset role;
delete from staff_notices; delete from push_outbox;
update notice_settings set on_ = true; update notice_settings set n = 3 where type = 'many_absent'; update notice_settings set n = 2 where type = 'idle';
update app_settings set value = value || '{"worker_sees_fines": true, "worker_sees_money": true, "absence_deadline": true}'::jsonb where key = 'features';
insert into teams (key, name) values ('nota', 'تیمی خۆکار');
insert into workers (id, team, name) values (3001, 'nota', 'خۆکار یەک'), (3002, 'nota', 'خۆکار دوو');
insert into workers (id, team, name, job) values (3003, 'supervisors', 'چاودێری خۆکار', 'supervisor');
insert into worker_shifts (worker_id, shift, monthly_salary) values (3001, 'morning', 300000), (3002, 'morning', 300000), (3003, 'morning', 300000);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003001', '07500003001@x', '{"name": "یەک", "phone": "07500003001"}'),
  ('00000000-0000-0000-0000-000000003002', '07500003002@x', '{"name": "دوو", "phone": "07500003002"}'),
  ('00000000-0000-0000-0000-000000003003', '07500003003@x', '{"name": "سێ", "phone": "07500003003"}');
update profiles set role = 'worker', worker_id = 3001 where id = '00000000-0000-0000-0000-000000003001';
update profiles set role = 'worker', worker_id = 3002 where id = '00000000-0000-0000-0000-000000003002';
update profiles set role = 'supervisor', worker_id = 3003 where id = '00000000-0000-0000-0000-000000003003';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000003003', 'nota');
insert into push_tokens (token, user_id, platform) values ('tok-nt-1-xxxxxxxxxxxxxxxxxxxxxxxxx', '00000000-0000-0000-0000-000000003001', 'android');
create or replace function t.nt(p_worker bigint, p_type text) returns setof staff_notices language sql security definer as $$
  select s.* from public.staff_notices s join public.profiles p on p.id = s.user_id where p.worker_id = p_worker and s.type = p_type $$;
-- هەینی/پشوو نییە: ڕۆژی تاقیکردنەوە = ئەمڕۆ، یان دوێنێ ئەگەر ئەمڕۆ پشوو بێت
create temp table wd as select case when rest_day(iraq_now()::date) is null then iraq_now()::date else iraq_now()::date - 1 end as d;

-- غیاب
insert into attendance (worker_id, team, shift, work_date, present) select 3001, 'nota', 'morning', d, false from wd;
insert into attendance (worker_id, team, shift, work_date, present) select 3002, 'nota', 'morning', d, true from wd;
select t.check((select count(*) = 1 and bool_and(red) from t.nt(3001, 'absent')) and not exists (select 1 from t.nt(3002, 'absent')), 'absent today: only that person, in red');
select t.check((select count(*) = 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000003001' and title = '🔴 ئاگاداری'), '…and on the phone');
update attendance a set present = false, note = 'زوو ڕۆیشتەوە' from wd where a.worker_id = 3002 and a.work_date = wd.d;
select t.check((select count(*) = 1 and bool_and(body like '%زوو ڕۆیشتەوە%') from t.nt(3002, 'absent')), 'left early: says why');
select t.check(not exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000003002'), 'no phone registered: only in the app');
update attendance a set present = true, note = null from wd where a.worker_id = 3001 and a.work_date = wd.d;
select t.check(not exists (select 1 from t.nt(3001, 'absent')) and not exists (select 1 from push_outbox where key like 'nt-absent%'),
               'a mistake put right: the notice and the unsent message disappear');
insert into attendance (worker_id, team, shift, work_date, present) select 3001, 'nota', 'evening', d - 10, false from wd;
select t.check(not exists (select 1 from t.nt(3001, 'absent')), 'old days entered later are quiet');

-- زۆر غیاب: کە گەیشتە سنوورەکە، یەک جار لە مانگێکدا
select set_config('nt.n', (select greatest(1, count(distinct a.work_date))::text from attendance a, wd
  where a.worker_id = 3002 and not a.present and date_trunc('month', a.work_date) = date_trunc('month', wd.d)), false);
update notice_settings set n = 1 where type = 'many_absent';
update attendance a set present = true from wd where a.worker_id = 3002 and a.work_date = wd.d;
update attendance a set present = false from wd where a.worker_id = 3002 and a.work_date = wd.d;
select t.check((select count(*) = 1 and bool_and(body like 'لەم مانگەدا 1 ڕۆژ%') from t.nt(3002, 'many_absent')), 'reached the limit: told once');
update attendance a set present = true from wd where a.worker_id = 3002 and a.work_date = wd.d;
update attendance a set present = false from wd where a.worker_id = 3002 and a.work_date = wd.d;
select t.check((select count(*) = 1 from t.nt(3002, 'many_absent')), 'not again in the same month');

-- لێبڕین و ئیزافی
insert into adjustments (id, worker_id, shift, work_date, kind, amount, note, status) select 930001, 3001, 'morning', d, 'deduction', 5000, 'درەنگ هات', 'approved' from wd;
select t.check((select count(*) = 1 and bool_and(red and body like '%5,000 دینار%درەنگ هات%') from t.nt(3001, 'fine')), 'a fine, with the amount and the reason');
delete from adjustments where id = 930001;
select t.check(not exists (select 1 from t.nt(3001, 'fine')), 'fine deleted: notice gone');
insert into adjustments (id, worker_id, shift, work_date, kind, amount, days, note, status) select 930002, 3001, 'morning', d, 'overtime', 10000, 1, '', 'pending' from wd;
select t.check(not exists (select 1 from t.nt(3001, 'overtime')), 'overtime a supervisor suggested: quiet until approved');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(review_adjustment(930002, true) = 'ok', 'the admin approves it');
reset role;
select t.check((select count(*) = 1 and bool_and(not red and body like 'ئیزافی 1 ڕۆژ%') from t.nt(3001, 'overtime')), 'overtime in green');

-- مۆڵەت
insert into leaves (id, worker_id, from_date, to_date, kind, status) values (930003, 3001, iraq_now()::date + 1, iraq_now()::date + 2, 'other', 'pending');
select t.check(not exists (select 1 from t.nt(3001, 'leave')), 'asking for leave is quiet');
update leaves set status = 'rejected', review_note = 'کار زۆرە' where id = 930003;
select t.check((select count(*) = 1 and bool_and(red and body like '%کار زۆرە%') from t.nt(3001, 'leave')), 'leave refused, with the reason');
update leaves set status = 'approved' where id = 930003;
select t.check((select count(*) = 2 and bool_or(not red and body like 'مۆڵەتەکەت پەسەند کرا%') from t.nt(3001, 'leave')), 'then approved');

-- وەستان
insert into duty_sessions (id, worker_id, shift, work_date, started_at) values ('00000000-0000-0000-0000-00000000ba01', 3001, 'morning', iraq_now()::date, now() - interval '30 minutes');
insert into presence_checks (id, session_id, worker_id, requested_at, window_minutes, reason, still_minutes) values
  ('00000000-0000-0000-0000-00000000bb01', '00000000-0000-0000-0000-00000000ba01', 3001, now(), 10, 'stationary', 30);
select t.check(not exists (select 1 from t.nt(3001, 'idle')), 'one long stop is quiet');
insert into presence_checks (id, session_id, worker_id, requested_at, window_minutes, reason, still_minutes) values
  ('00000000-0000-0000-0000-00000000bb02', '00000000-0000-0000-0000-00000000ba01', 3001, now(), 10, 'stationary', 30),
  ('00000000-0000-0000-0000-00000000bb03', '00000000-0000-0000-0000-00000000ba01', 3001, now(), 10, 'stationary', 30);
select t.check((select count(*) = 1 from t.nt(3001, 'idle')), 'the second one is told, once a day');

-- پشووی سبەینێ، بەڵگەنامە، لیستی نەنێردراو
create temp table fut as select g::date as d from generate_series(iraq_now()::date + 40, iraq_now()::date + 60, interval '1 day') g
  where extract(isodow from g) between 1 and 3 and rest_day(g::date) is null and rest_day(g::date + 1) is null limit 1;
insert into holidays select d + 1, 'جەژن' from fut;
insert into worker_documents (id, worker_id, title, path, expires_on) select '00000000-0000-0000-0000-00000000bc01', 3001, 'کارتی نیشتمانی', 'x', d + 25 from fut;
select staff_notice_tick((select d + time '08:00' from fut));
select t.check(not exists (select 1 from t.nt(3001, 'holiday')) and not exists (select 1 from t.nt(3001, 'document')), 'not at night or in the early morning');
insert into team_shift_hours (team, shift, deadline) values ('nota', 'morning', '11:00') on conflict (team, shift) do update set deadline = '11:00';
select staff_notice_tick((select d + time '11:20' from fut)); select staff_notice_tick((select d + time '11:30' from fut));
select t.check((select count(*) = 1 and bool_and(body like '%کارتی نیشتمانی%') from t.nt(3001, 'document')), 'document ends within 30 days: once');
select t.check((select count(*) = 1 and bool_and(red and body like '%تیمی خۆکار%') from t.nt(3003, 'list_late')), 'the supervisor is told his list was not sent');
select t.check(not exists (select 1 from t.nt(3001, 'list_late')), 'workers are not');
select staff_notice_tick((select d + time '18:05' from fut));
select t.check((select count(*) = 1 and bool_and(not red and body like '%جەژن%') from t.nt(3001, 'holiday')) and exists (select 1 from t.nt(3003, 'holiday')), 'tomorrow is a holiday: everyone, the evening before');
delete from holidays where day = (select d + 1 from fut);

-- مووچەی مانگ
insert into closed_months (month, closed_by, payroll) values ((date_trunc('month', iraq_now()) - interval '1 month')::date, 'x', '[]')
  on conflict (month) do nothing;
insert into closed_months (month, closed_by, payroll) values ('2024-01-01', 'x', '[]') on conflict (month) do nothing;
select t.check(not exists (select 1 from staff_notices where key = 'salary-2024-01'), 'an old month entered later is quiet');
delete from closed_months where month = '2024-01-01';

-- ئەوانەی پێشتر هەبوون
insert into push_outbox (user_id, key, title, body) values ('00000000-0000-0000-0000-000000003001', 'swap-d-999001', '✅ گۆڕین پەسەند کرا', 'دەتوانیت 215 بەکاربهێنیت');
select t.check((select count(*) = 1 from t.nt(3001, 'swaps')), 'older messages also show in the bar');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000003001');
select t.check(set_notice('swaps', false) = 'forbidden' and notice_settings_list() = '[]'::jsonb, 'only the admin controls them');
select t.check((select count(*) >= 5 and (array_agg(x ->> 'kind'))[1] = 'urgent' and bool_and((x ->> 'id')::bigint < 0)
                  from jsonb_array_elements(my_announcements()) x where x ->> 'auto' is not null), 'the worker sees them in the bar, red first');
select t.check('swaps' = any (notices_on()), 'the app knows which are on');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_notice('swaps', false) = 'ok' and set_notice('absent', false) = 'ok', 'switched off');
select t.check(set_notice('nope', false) = 'invalid' and set_notice('absent', true, 4) = 'invalid' and set_notice('idle', true, 99) = 'invalid', 'bad values refused');
select t.check(set_notice('idle', true, 4) = 'ok', 'limit changed');
select t.check((select (x ->> 'n')::int = 4 and (x ->> 'on')::boolean from jsonb_array_elements(notice_settings_list()) x where x ->> 'type' = 'idle'), 'and saved');
reset role;
insert into push_outbox (user_id, key, title, body) values ('00000000-0000-0000-0000-000000003001', 'swap-d-999002', 'x', 'y');
select t.check(not exists (select 1 from push_outbox where key = 'swap-d-999002'), 'off: nothing is sent');
update attendance a set present = true from wd where a.worker_id = 3002 and a.work_date = wd.d;
delete from staff_notices where type = 'absent';
update attendance a set present = false from wd where a.worker_id = 3002 and a.work_date = wd.d;
select t.check(not exists (select 1 from t.nt(3002, 'absent')), 'off: absences are recorded without a notice');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000003001');
select t.check(not exists (select 1 from jsonb_array_elements(my_announcements()) x where x ->> 'auto' = 'swaps'), 'off: also gone from the bar');
select t.check(t.rows($$select * from staff_notices$$) = -1 and t.rows($$select * from notice_settings$$) = -1, 'tables are closed to the app');
reset role;
update notice_settings set on_ = true; update notice_settings set n = 2 where type = 'idle'; update notice_settings set n = 3 where type = 'many_absent';
delete from staff_notices; delete from push_outbox;
