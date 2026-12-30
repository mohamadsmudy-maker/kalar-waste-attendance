-- Behaviour tests. Any failed check raises, so psql exits non-zero.
\set ON_ERROR_STOP 1
create schema t;
grant usage on schema t to authenticated;
create function t.rows(stmt text) returns int language plpgsql as $$
declare n int;
begin
  execute stmt; get diagnostics n = row_count; return n;
exception when insufficient_privilege then return -1; when check_violation then return -2;
end $$;
create function t.check(ok boolean, what text) returns void language plpgsql as $$
begin
  if not coalesce(ok, false) then raise exception 'FAILED: %', what; end if;
  raise notice 'ok: %', what;
end $$;
create function t.as_user(uid text) returns void language sql as $$ select set_config('test.uid', uid, false); $$;
-- فەنکشنە یاریدەدەرە ناوخۆییەکان بە مافی خاوەن تاقی دەکرێنەوە (بەکارهێنەر ناتوانێت ڕاستەوخۆ بانگیان بکات)
-- 🔓 لیست/ئامادەبوونی خۆم دووبارە دەکاتەوە (وەک ڕۆژێکی نوێ)؛ ناردن یەک جارە
create or replace function t.unlock(p_team text) returns void language sql security definer as $$
  delete from public.submissions where team = p_team and work_date = public.iraq_now()::date $$;
create or replace function t.unlock_me(p_worker bigint) returns void language sql security definer as $$
  delete from public.attendance where worker_id = p_worker and work_date = public.iraq_now()::date $$;
create function t.sys(q text) returns boolean language plpgsql security definer as $$
declare r boolean; begin execute q into r; return r; end; $$;
grant execute on all functions in schema t to authenticated;

-- sign-ups (the trigger makes pending profiles)
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000001', '07500000001@x', '{"name": "بەڕێوەبەر", "phone": "07500000001"}'),
  ('00000000-0000-0000-0000-000000000002', '07500000002@x', '{"name": "چاودێری جادە", "phone": "07500000002"}'),
  ('00000000-0000-0000-0000-000000000003', '07500000003@x', '{"name": "چاودێری بازاڕ", "phone": "07500000003"}'),
  ('00000000-0000-0000-0000-000000000004', '07500000004@x', '{"name": "نەناسراو", "phone": "07500000004"}');
select t.check((select count(*) from profiles where role = 'pending') = 4, 'new accounts are pending');
select t.check((select string_agg(team || ' ' || shift || ' ' || to_char(start_time, 'HH24:MI') || '-' || to_char(end_time, 'HH24:MI'), ', '
                                  order by team, shift) from team_shift_hours)
               = 'compactor morning 05:30-09:30, market evening 13:30-17:30, market morning 05:30-11:30, street evening 13:00-16:00, street morning 05:30-11:30, supervisors evening 13:00-17:30, supervisors morning 05:00-12:00',
               'default working hours');
update profiles set role = 'admin' where phone = '07500000001';                       -- first admin by SQL
-- تاقیکردنەوە کۆنەکان بە شێوازی کۆن (مووچەی تەواو − ئامادەنەبوون)؛ شێوازی نوێ لە کۆتاییدا تاقی دەکرێتەوە
-- یاسای ٣٠ خولەک و پاراستن لە وەستان لە 44_phase_two_test.sql تاقی دەکرێنەوە: لێرەدا (و لە ژمارە ١٠–٤٣) کوژاون
-- غەرامەی غیاب لە 45_leave_fines_purge_test.sql تاقی دەکرێتەوە
insert into app_settings (key, value) values ('features', '{"pay_by_days": false, "phone_auto_attendance": false, "late_is_absent": false, "outage_guard": false, "absence_fine": false}')
on conflict (key) do update set value = app_settings.value || excluded.value;
insert into workers (id, team, name) values (1, 'street', 'ئەحمەد'), (2, 'street', 'کەریم'), (3, 'market', 'سەلام');
insert into worker_shifts (worker_id, shift, monthly_salary) values
  (1, 'morning', 300000), (1, 'evening', 150000), (2, 'morning', 300000), (3, 'morning', 300000);
select setval('workers_id_seq', 10);

set role authenticated;
-- admin assigns supervisors
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from profiles) = 4, 'admin lists users');
select t.check(set_user_role('00000000-0000-0000-0000-000000000002', 'supervisor', '{street}') = 'ok', 'admin makes street supervisor');
select t.check(set_user_role('00000000-0000-0000-0000-000000000003', 'supervisor', '{market}') = 'ok', 'admin makes market supervisor');
select t.check(set_user_role('00000000-0000-0000-0000-000000000001', 'pending') = 'invalid', 'admin cannot demote itself');

-- pending user
select t.as_user('00000000-0000-0000-0000-000000000004');
select t.check((me()->>'role') = 'pending', 'pending user sees own role');
select t.check((select count(*) from profiles) = 1, 'users see only their own profile');
select t.check((select count(*) from workers) = 0, 'pending user sees no workers');
select t.check(submit_attendance('street', 'morning', '{}') = 'forbidden', 'pending user cannot submit');
select t.check(t.rows($$update profiles set role = 'admin'$$) = -1, 'nobody promotes themselves');
select t.check(set_user_role('00000000-0000-0000-0000-000000000004', 'admin') = 'forbidden', 'only admin sets roles');

-- street supervisor
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((me()->'teams') = '["street"]', 'supervisor sees only own team');
select t.check((select count(*) from workers) = 2, 'supervisor sees own workers only');
select t.check((select count(*) from worker_shifts) = 0, 'supervisor cannot read salaries');
select t.check((select count(*) from roster('market', 'morning')) = 0, 'no roster of another team');
select t.check(t.rows($$insert into workers(team, name) values ('street', 'نوێ')$$) = -1, 'cannot add workers directly');
select t.check(submit_attendance('market', 'morning', '{}') = 'forbidden', 'cannot submit for another team');

reset role; update team_shift_hours set deadline = '23:59:59' where team = 'street'; set role authenticated;
select t.check((day_status('street', 'morning')->>'open')::boolean, 'morning open before the deadline');
select t.check(submit_attendance('street', 'morning', '{2}') = 'ok', 'supervisor submits absentees');
select t.check((select count(*) from attendance where work_date = iraq_now()::date) = 2, 'every worker gets a record');
select t.check((select not present from attendance where worker_id = 2), 'marked worker is absent');
select t.check((select present from attendance where worker_id = 1 and shift = 'morning'), 'others are present');
select t.check((select present = false from roster('street', 'morning') where worker_id = 2), 'roster shows today''s marks');
select t.check((select submitted_by_name = 'چاودێری جادە' from submissions), 'submission records who sent it');
select t.check(submit_attendance('street', 'morning', '{}') = 'sent', 'the list is locked after sending, even before the deadline');
select t.check((select not present from attendance where worker_id = 2), 'a second sending changes nothing');
select t.check(day_status('street', 'morning')->>'submitted_by' = 'چاودێری جادە', 'the app is told who sent it');
select t.check(submit_attendance('street', 'evening', '{1}') = 'ok', 'second shift is separate');
select t.check(submit_attendance('street', 'morning', '{}', iraq_now()::date - 1) = 'forbidden', 'cannot edit past days');
select t.check(t.rows($$update attendance set present = false$$) = 0, 'attendance is not writable directly');

reset role; update team_shift_hours set deadline = '00:00' where team = 'street' and shift = 'morning'; set role authenticated;
select t.check(not (day_status('street', 'morning')->>'open')::boolean, 'morning closes after the deadline');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{2}') = 'closed', 'late submission refused');
reset role; update team_shift_hours set deadline = '00:00' where team = 'street' and shift = 'evening'; set role authenticated;
select t.check(submit_attendance('street', 'evening', '{}') = 'closed', 'evening shift also closes after its deadline');
reset role; update team_shift_hours set deadline = '13:00' where team = 'street' and shift = 'evening'; set role authenticated;

select t.check(request_add_worker('street', 'هەژار', '0770', '[{"shift": "morning"}]') = 'ok', 'supervisor requests a new worker');
select t.check(request_add_worker('street', 'x', null, '[]') = 'invalid', 'bad add request');
select t.check(request_add_worker('market', 'هەژار', null, '[{"shift": "morning"}]') = 'forbidden', 'not for another team');
select t.check(request_remove_worker(2, 'وازی هێنا') = 'ok', 'supervisor requests removal');
select t.check(request_remove_worker(2) = 'duplicate', 'one pending removal per worker');
select t.check(request_remove_worker(3) = 'forbidden', 'cannot remove another team''s worker');
select t.check(review_request((select min(id) from worker_requests), true) = 'forbidden', 'supervisor cannot approve');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount) values (1, 'overtime', 20000)$$) = 1, 'supervisor records overtime');
select t.check((select created_by_name = 'چاودێری جادە' from adjustments), 'overtime records who entered it');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount) values (3, 'deduction', 5000)$$) = -1, 'not for another team');
select t.check(t.rows($$delete from adjustments$$) = 0, 'supervisor cannot delete adjustments');
select t.check((select count(*) from month_report(iraq_now()::date)) = 0, 'report is admin only');

-- admin
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(review_adjustment((select id from adjustments where worker_id = 1 and kind = 'overtime' and amount = 20000), true) = 'ok',
               'admin approves the supervisor''s overtime');
select t.check(jsonb_array_length(me()->'teams') = 4, 'admin sees every team (incl. supervisors)');
select t.check(submit_attendance('street', 'morning', '{1}') = 'ok', 'admin can submit after the deadline');
select t.check(submit_attendance('market', 'morning', '{3}', iraq_now()::date - 1) = 'ok', 'admin can fill a past day');
select t.check(review_request((select id from worker_requests where kind = 'add'), true, null,
               '[{"shift": "morning", "salary": 280000}, {"shift": "evening", "salary": 120000}]') = 'ok',
               'admin approves a new worker and sets salaries');
select t.check((select count(*) from worker_shifts ws join workers w on w.id = ws.worker_id where w.name = 'هەژار') = 2,
               'approved worker gets both shifts');
select t.check(review_request((select id from worker_requests where kind = 'add'), true) = 'already', 'no double review');
select t.check(review_request((select id from worker_requests where kind = 'remove'), true) = 'ok', 'admin approves removal');
select t.check((select not active from workers where id = 2), 'removed worker is inactive');
-- ئەگەر ئەمڕۆ (کاتی عێراق) هەینی یان پشوو بێت، ئامادەنەبوونی ئەمڕۆ کەم ناکرێتەوە
-- ئەگەر ئەمڕۆ شەممە بێت، هەینیی پێشووش دەبڕدرێت (saturday_penalty)
select t.check((select case when rest_day(iraq_now()::date) is null
                            then days_absent = 1 + saturday_penalty
                                 and absence_deduction = 10000 * (1 + saturday_penalty)
                                 and net = 310000 - 10000 * saturday_penalty
                            else days_absent = 0 and absence_deduction = 0 and net = 320000 end
                       and overtime = 20000
                  from month_report(iraq_now()::date) where worker_id = 1 and shift = 'morning'),
               'report: 300000 - 1 day (10000) + 20000 overtime');
select t.check((select days_absent = case when rest_day(iraq_now()::date) is null then 1 + saturday_penalty else 0 end
                  from month_report(iraq_now()::date) where worker_id = 1 and shift = 'evening'),
               'second shift reported separately');

select t.check(t.rows($$update team_shift_hours set end_time = '10:00' where team = 'compactor' and shift = 'morning'$$) = 1,
               'admin changes working hours');
select t.check((select string_agg(team || ' ' || to_char(deadline, 'HH24:MI'), ', ' order by team)
                  from team_shift_hours where shift = 'evening') = 'market 13:30, street 13:00',
               'evening shifts have their own absence deadline');
select t.check(t.rows($$update team_shift_hours set deadline = '06:00' where team = 'market' and shift = 'morning'$$) = 1,
               'admin changes the absence deadline of one team');
select t.check((select deadline = '00:00' from team_shift_hours where team = 'street' and shift = 'morning'),
               'other teams keep their own deadline');

-- a removed supervisor loses access
select t.check(set_user_role('00000000-0000-0000-0000-000000000002', 'pending') = 'ok', 'admin removes a supervisor');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from workers) = 0, 'former supervisor sees nothing');

-- ── worker role: duty button, offline locations, own account ─────
reset role;
update workers set face_status = 'approved', face_ref = id || '/face_ok.jpg';      -- face tests are further down
-- کاتی کار هەموو ڕۆژ، تا تاقیکردنەوەکان لە هەر کاتێکدا کار بکەن (تاقیکردنەوەی کاتی کار لە خوارەوەیە)
insert into team_shift_hours (team, shift, start_time, end_time)
select t.key, s.key, '00:00', '23:59' from teams t, shifts s
on conflict (team, shift) do update set start_time = '00:00', end_time = '23:59';
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000005', '07500000005@x', '{"name": "ئەحمەد", "phone": "07500000005"}'),
  ('00000000-0000-0000-0000-000000000006', '07500000006@x', '{"name": "سەلام", "phone": "07500000006"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(set_user_role('00000000-0000-0000-0000-000000000005', 'worker') = 'invalid', 'worker role needs a worker record');
select t.check(set_user_role('00000000-0000-0000-0000-000000000005', 'worker', '{}', 1) = 'ok', 'admin links account to worker 1');
select t.check(set_user_role('00000000-0000-0000-0000-000000000006', 'worker', '{}', 1) = 'taken', 'one account per worker');
select t.check(set_user_role('00000000-0000-0000-0000-000000000006', 'worker', '{}', 3) = 'ok', 'admin links worker 3');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, note) values (1, 'deduction', 5000, 'دواکەوتن')$$) = 1, 'admin fines worker 1');

select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1
select t.check((me()->'worker'->>'id')::int = 1, 'worker sees own worker record');
select t.check(jsonb_array_length(me()->'worker'->'shifts') = 2, 'worker sees own two shifts');
select t.check(me()->'worker'->>'team_name' = 'کرێکارانی سەر جادە', 'worker sees own team name');
select t.check((select string_agg(x->>'start' || '-' || (x->>'end'), ',') from jsonb_array_elements(me()->'worker'->'shifts') x)
               = '00:00-23:59,00:00-23:59', 'worker sees the street team''s working hours');
select t.check(t.rows($$update team_shift_hours set end_time = '12:00'$$) = 0, 'workers cannot change hours');
select t.check((select count(*) from workers) = 1, 'worker sees only themself');
select t.check(submit_attendance('street', 'morning', '{}') = 'forbidden', 'workers cannot submit attendance');
select t.check(submit_my_attendance('morning', true) = 'forbidden', 'a worker cannot mark own attendance');
-- قۆناغی ١ (بنەڕەت): کرێکار ناتوانێت دەوام دەستپێبکات
select t.check((features()->>'self_attendance')::boolean = false, 'phase 1 is the default');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000f1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000f1',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '41 minutes', 'lat', 34.63, 'lng', 45.32))) = 0,
  'phase 1: the worker app cannot start duty');
select t.check(not exists (select 1 from duty_sessions where id = 'bbbbbbbb-0000-0000-0000-0000000000f1'), 'phase 1: no session created');
select t.check(set_features('{"self_attendance": true}') = 'forbidden', 'only admin switches the phase');
select t.check((me()->'worker'->>'self_attendance')::boolean = false, 'worker app knows it is phase 1');
-- پایلۆت: تەنها تیمی سەر جادە دەچێتە قۆناغی ٢
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$update teams set self_attendance = true where key = 'street'$$) = 1, 'admin puts the street team in phase 2');
select t.check((select bool_and(self_attendance = (key = 'street')) from my_teams()), 'only the pilot team is in phase 2');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((me()->'worker'->>'self_attendance')::boolean, 'a pilot-team worker sees the work button');
select t.check(t.sys($q$select phase2('street') and not phase2('market')$q$), 'the server lets only the pilot team start duty');
select t.as_user('00000000-0000-0000-0000-000000000001');
update teams set self_attendance = false where key = 'street';
select t.check(set_features('{"self_attendance": true}') = 'ok', 'admin moves everyone to phase 2');
select t.check((select bool_and(self_attendance) from my_teams()), 'phase 2 for every team');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-000000000001', 'session', 'bbbbbbbb-0000-0000-0000-000000000001',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '40 minutes', 'lat', 34.63, 'lng', 45.32, 'acc', 10),
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-000000000002', 'session', 'bbbbbbbb-0000-0000-0000-000000000001',
                     'kind', 'track', 'shift', 'morning', 'at', now() - interval '20 minutes', 'lat', 34.631, 'lng', 45.321))) = 2,
  'worker posts a batch saved offline');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-000000000002', 'session', 'bbbbbbbb-0000-0000-0000-000000000001',
                     'kind', 'track', 'at', now() - interval '20 minutes', 'lat', 34.631, 'lng', 45.321))) = 1,
  'resending the same point is harmless');
select t.check((select count(*) from locations) = 2, 'no duplicate points');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-000000000003', 'session', 'bbbbbbbb-0000-0000-0000-000000000001',
                     'kind', 'end', 'at', now(), 'lat', 34.632, 'lng', 45.322))) = 1, 'worker ends the shift');
select t.check((select ended_at is not null from duty_sessions), 'session is closed');
-- ڕێکەوتی شەفتەکە (نەک ئەمڕۆ): ئەگەر تاقیکردنەوەکە دوای نیوەشەوی عێراق بکرێت، شەفتەکە هی دوێنێیە
select t.check((select count(*) from worker_track(1, (select work_date from duty_sessions))) = 3, 'worker sees own track');
select t.check((select count(*) from worker_track(3)) = 0, 'not someone else''s track');
select t.check(t.rows($$insert into locations(id, session_id, worker_id, recorded_at, lat, lng)
               values (gen_random_uuid(), 'bbbbbbbb-0000-0000-0000-000000000001', 3, now(), 1, 1)$$) = -1,
               'locations only through post_events');
select t.check((select deductions = 5000 and days_absent = case when rest_day(iraq_now()::date) is null then 1 + saturday_penalty else 0 end
                  from my_month(iraq_now()::date) where shift = 'morning'),
               'worker sees own fines and absences');
select t.check((select count(*) from my_month(iraq_now()::date)) = 2, 'worker report has only their own shifts');
select t.check((select count(*) from month_report(iraq_now()::date)) = 0, 'worker cannot see the full report');
select t.check((select count(*) from adjustments) = 2, 'worker sees own overtime and fines');

select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 3 (market)
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-000000000009', 'session', 'bbbbbbbb-0000-0000-0000-000000000001',
                     'kind', 'track', 'at', now(), 'lat', 1, 'lng', 1))) = 0, 'cannot write into another worker''s session');
select t.check((select count(*) from duty_sessions) = 0, 'workers do not see each other');

select t.as_user('00000000-0000-0000-0000-000000000003');                            -- market supervisor
select t.check((select count(*) from worker_track(1)) = 0, 'other team''s supervisor cannot see the track');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select points = 3 and started_at is not null from duty_overview('street') where worker_id = 1),
               'admin sees who started and how many points');
-- 🎯 وردی هەمان خاڵی دوایین (نەک خاڵێکی تر): دوایین خاڵ وردی نەناردووە، بۆیە نەزانراوە
select t.check((select last_lat = 34.632 and last_acc is null from duty_overview('street') where worker_id = 1),
               'unknown accuracy of the last point stays unknown');
select t.check((select started_at is not null from roster('street', 'morning') where worker_id = 1),
               'supervisor list shows the check-in time');

-- ── anti-cheating: selfie, two phones together, supervisor vs app ─
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 (street)
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'cccccccc-0000-0000-0000-000000000001', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '60 minutes',
                     'lat', 34.6400, 'lng', 45.3300, 'photo', '3/fake.jpg'))) = 1, 'start with a photo in someone else''s folder');
select t.check((select photo is null from duty_sessions where id = 'dddddddd-0000-0000-0000-000000000001'),
               'a photo outside the worker''s own folder is ignored');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'cccccccc-0000-0000-0000-000000000002', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'track', 'at', now() - interval '40 minutes', 'lat', 34.6410, 'lng', 45.3310,
                     'photo', '1/dddddddd-0000-0000-0000-000000000001.jpg'),
  jsonb_build_object('id', 'cccccccc-0000-0000-0000-000000000003', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'track', 'at', now() - interval '20 minutes', 'lat', 34.6420, 'lng', 45.3320))) = 2, 'worker keeps posting');
select t.check((select photo = '1/dddddddd-0000-0000-0000-000000000001.jpg' from duty_sessions
                 where id = 'dddddddd-0000-0000-0000-000000000001'), 'own selfie is attached to the session');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('selfies', '1/dddddddd-0000-0000-0000-000000000001.jpg')$$) = 1,
               'worker uploads own selfie');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('selfies', '3/x.jpg')$$) = -1,
               'worker cannot upload into another worker''s folder');

select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 3 (market) carried with worker 1
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'cccccccc-0000-0000-0000-000000000011', 'session', 'dddddddd-0000-0000-0000-000000000003',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '58 minutes', 'lat', 34.64005, 'lng', 45.33005),
  jsonb_build_object('id', 'cccccccc-0000-0000-0000-000000000012', 'session', 'dddddddd-0000-0000-0000-000000000003',
                     'kind', 'track', 'at', now() - interval '39 minutes', 'lat', 34.64105, 'lng', 45.33105),
  jsonb_build_object('id', 'cccccccc-0000-0000-0000-000000000013', 'session', 'dddddddd-0000-0000-0000-000000000003',
                     'kind', 'track', 'at', now() - interval '21 minutes', 'lat', 34.64205, 'lng', 45.33205))) = 3,
  'second phone follows the same path');
select t.check((select count(*) from storage.objects) = 0, 'workers cannot see other selfies');
select t.check(not exists (select 1 from storage.objects where bucket_id = 'selfies'), 'workers do not see their own selfies either');

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select count(*) from storage.objects) = 1, 'admin sees selfies');
select t.check((select photo is not null from duty_overview('street') where worker_id = 1), 'overview shows the selfie');
select t.check((select together >= 3 from together_report() where worker_a = 1 and worker_b = 3),
               'two phones moving together are flagged');
reset role; update teams set works_together = true where key = 'street'; set role authenticated;
select t.check((select count(*) from together_report()) = 0, 'teams that work together are not flagged');
reset role; update teams set works_together = false where key = 'street'; set role authenticated;
select t.check((select kind = 'absent_but_checked_in' from mismatch_report() where worker_id = 1 and shift = 'morning'),
               'supervisor said absent but the phone checked in');
select submit_attendance('market', 'morning', '{}');
select t.check((select count(*) from mismatch_report() where worker_id = 3) = 0, 'present and checked in: no warning');
select t.check(set_user_role('00000000-0000-0000-0000-000000000006', 'pending') = 'ok', 'worker 3 loses the app account');
select t.check((select count(*) from mismatch_report() where kind = 'present_no_checkin') = 0,
               'workers without the app are not reported for not checking in');

select t.as_user('00000000-0000-0000-0000-000000000003');                            -- market supervisor
select t.check((select count(*) from mismatch_report() where team = 'street') = 0, 'supervisors see only their team''s warnings');
select t.check((select count(*) from storage.objects where name like '1/%') = 0, 'other team''s supervisor cannot see the selfie');

-- ── surprise checks ──────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'eeeeeeee-0000-0000-0000-000000000001', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'check_request', 'check', 'ffffffff-0000-0000-0000-000000000001',
                     'at', now() - interval '30 minutes', 'window', 10),
  jsonb_build_object('id', 'eeeeeeee-0000-0000-0000-000000000002', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'check_reply', 'check', 'ffffffff-0000-0000-0000-000000000001',
                     'at', now() - interval '25 minutes', 'lat', 34.64, 'lng', 45.33,
                     'photo', '1/check_ffffffff-0000-0000-0000-000000000001.jpg', 'face', 41.26),
  jsonb_build_object('id', 'eeeeeeee-0000-0000-0000-000000000003', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'check_request', 'check', 'ffffffff-0000-0000-0000-000000000002',
                     'at', now() - interval '15 minutes', 'window', 10),
  jsonb_build_object('id', 'eeeeeeee-0000-0000-0000-000000000004', 'session', 'dddddddd-0000-0000-0000-000000000001',
                     'kind', 'check_request', 'check', 'ffffffff-0000-0000-0000-000000000003',
                     'at', now() - interval '2 minutes', 'window', 10))) = 4, 'worker posts checks offline');
select t.check((select count(*) from locations where kind = 'check') = 1, 'the reply is also a point on the map');
select t.check((select face_score from presence_checks where id = 'ffffffff-0000-0000-0000-000000000001') = 41.3::real,
               'the on-phone face score of the check selfie is saved');

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select string_agg(status, ',' order by requested_at) from checks_report()) = 'answered,missed,waiting',
               'checks: answered in time, missed, still waiting');
select t.check((select photo like '1/check_%' from checks_report() where status = 'answered'), 'reply selfie is kept');

-- ── admin switches: every feature can be turned off ──────────────
select t.check((features()->>'random_checks')::boolean, 'features are on by default');
select t.check(set_features('{"together_alerts": false, "mismatch_alerts": false, "absence_deadline": false,
                              "supervisor_requests": false, "supervisor_adjustments": false, "supervisor_map": false,
                              "worker_sees_money": false, "worker_sees_fines": false, "location_interval": 1,
                              "bogus": true, "random_checks": "yes"}') = 'ok', 'admin turns things off');
select t.check(not (features()->>'together_alerts')::boolean and (features()->>'random_checks')::boolean
               and (features()->>'location_interval')::int = 5 and not features() ? 'bogus',
               'unknown keys and wrong types are ignored, numbers are clamped');
select t.check((select count(*) from together_report()) = 0, 'together alerts off');
select t.check((select count(*) from mismatch_report()) = 0, 'mismatch alerts off');
select t.check(jsonb_array_length(me()->'teams') = 4, 'admin still sees everything');
select t.check((select count(*) from duty_overview('street')) > 0, 'admin keeps the map');

select t.as_user('00000000-0000-0000-0000-000000000002');                            -- re-made street supervisor
reset role; update profiles set role = 'supervisor' where id = '00000000-0000-0000-0000-000000000002';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000000002', 'street') on conflict do nothing;
update team_shift_hours set deadline = '00:00' where team = 'street' and shift = 'morning'; set role authenticated;
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{}') = 'ok', 'deadline off: late sending allowed');
select t.check(request_add_worker('street', 'نوێ', null, '[{"shift": "morning"}]') = 'disabled', 'supervisor requests off');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount) values (1, 'overtime', 1000)$$) = -1,
               'supervisor fines/overtime off');
select t.check((select count(*) from duty_overview('street')) = 0, 'supervisor map off');
select t.check((select count(*) from checks_report()) = 0, 'supervisor check list off');

select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1
select t.check((select count(*) from my_month(iraq_now()::date)) = 0, 'worker money hidden');
select t.check((select count(*) from adjustments) = 0, 'worker fines hidden');

select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(set_features('{"supervisor_map": true}') = 'forbidden', 'only admin changes switches');
select t.check(t.rows($$insert into app_settings(key, value) values ('features', '{"supervisor_map": true}')$$) = -1,
               'settings table is not writable directly');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"supervisor_map": true, "worker_sees_money": true}') = 'ok', 'admin turns things back on');
select t.check((select count(*) from my_month(iraq_now()::date)) = 0 and (features()->>'worker_sees_money')::boolean,
               'switch is back on');

-- ── one account, one phone ───────────────────────────────────────
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000007', '07500000007@x', '{"name": "کەریم", "phone": "07500000007"}');
insert into workers (id, team, name) values (20, 'street', 'کەریم'), (21, 'street', 'هاوڕێ');
insert into worker_shifts (worker_id, shift) values (20, 'morning'), (21, 'morning');
update workers set face_status = 'approved' where id in (20, 21);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select set_user_role('00000000-0000-0000-0000-000000000007', 'worker', '{}', 20);
select set_user_role('00000000-0000-0000-0000-000000000006', 'worker', '{}', 21);
select t.check(bind_device('admin-phone-aaaaaaaaaa') = 'ok', 'admins are never locked');

select t.as_user('00000000-0000-0000-0000-000000000007');                            -- worker 20 on phone A
select t.check(bind_device('short') = 'invalid', 'device id must look real');
select t.check(bind_device('phone-A-1111111111111') = 'ok', 'first phone binds the account');
select t.check(bind_device('phone-A-1111111111111') = 'ok', 'same phone keeps working');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'session', '99999999-0000-0000-0000-000000000001',
               'kind', 'start', 'shift', 'morning', 'at', now(), 'lat', 34.6, 'lng', 45.3)), 'phone-A-1111111111111') = 1, 'posting from the bound phone works');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'session', '99999999-0000-0000-0000-000000000001',
               'kind', 'track', 'at', now(), 'lat', 34.6, 'lng', 45.3)), 'phone-B-2222222222222') = -2, 'another phone is refused');
select t.check(bind_device('phone-B-2222222222222') = 'other_device', 'the account cannot be opened on a friend''s phone');

select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 21 tries phone A
select t.check(bind_device('phone-A-1111111111111') = 'device_taken', 'one phone cannot carry two worker accounts');

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select device_blocked_at is not null from profiles where id = '00000000-0000-0000-0000-000000000007'),
               'admin sees the blocked attempt');
select t.check(reset_device('00000000-0000-0000-0000-000000000007') = 'ok', 'admin allows a new phone');
select t.as_user('00000000-0000-0000-0000-000000000007');
select t.check(reset_device('00000000-0000-0000-0000-000000000007') = 'forbidden', 'only admin resets');
select t.check(bind_device('phone-B-2222222222222') = 'ok', 'after reset the new phone binds');
select t.as_user('00000000-0000-0000-0000-000000000001');
select set_features('{"device_lock": false}');
select t.as_user('00000000-0000-0000-0000-000000000007');
select t.check(bind_device('phone-C-3333333333333') = 'ok' and device_ok('phone-C-3333333333333'), 'switch off: any phone works');
select t.as_user('00000000-0000-0000-0000-000000000001');
select set_features('{"device_lock": true}');

-- ── worker profiles ──────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(t.rows($$update workers set job = 'driver', photo = '1/photo_a.jpg', hire_date = '2024-01-01' where id = 1$$) = 1,
               'admin sets job, photo and hire date');
select t.check(t.rows($$update workers set job = 'boss' where id = 1$$) = -2, 'job is worker or driver');
select t.check(t.rows($$insert into worker_private(worker_id, national_id, address, extra)
               values (1, '199012345678', 'کەلار، گەڕەکی شەهیدان', '[{"label": "جۆری خوێن", "value": "O+"}]')$$) = 1,
               'admin saves private details and custom fields');
select t.check(t.rows($$insert into worker_documents(worker_id, title, path) values (1, 'کارتی نیشتمانی - پێشەوە', '1/id-front.jpg')$$) = 1,
               'admin adds a document');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '1/photo_a.jpg'), ('worker_docs', '1/id-front.jpg')$$) = 2,
               'admin uploads photo and ID card');

select t.as_user('00000000-0000-0000-0000-000000000003');                            -- market supervisor (other team)
select t.check((select count(*) from storage.objects where bucket_id = 'worker_docs') = 0, 'other team sees no files');
reset role; insert into supervisor_teams values ('00000000-0000-0000-0000-000000000003', 'street') on conflict do nothing; set role authenticated;
select t.check((select job = 'driver' and photo is not null from workers where id = 1), 'supervisor sees job and photo');
select t.check((select array_agg(name) from storage.objects where bucket_id = 'worker_docs') = '{1/photo_a.jpg}',
               'supervisor sees the profile photo but not the ID card');
select t.check((select count(*) from worker_private) = 0, 'supervisor cannot read private details');
select t.check((select count(*) from worker_documents) = 0, 'supervisor cannot list documents');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '1/x.jpg')$$) = -1,
               'supervisor cannot upload documents');

select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 21 (not worker 1)
select t.check((select count(*) from worker_private) = 0, 'workers cannot read each other''s details');
reset role; update profiles set role = 'worker', worker_id = 1 where id = '00000000-0000-0000-0000-000000000005'; set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 himself
select t.check((select count(*) from worker_private) = 0, 'worker cannot read own private details (admin only)');
select t.check(my_birth_date() is null, 'worker gets only own birth date (none saved yet)');
select t.check((select count(*) from worker_documents) = 0, 'worker does not see own documents (admin only)');
select t.check((select array_agg(name) from storage.objects where bucket_id = 'worker_docs') = '{1/photo_a.jpg}',
               'worker sees only own profile photo, not the document images');
select t.check(t.rows($$update worker_private set national_id = 'x'$$) = 0, 'worker cannot change own details');

-- ── supervisor profiles ──────────────────────────────────────────
reset role;
insert into workers (id, team, name, phone, job) values (30, 'street', 'چاودێری جادە', '07500000002', 'supervisor');
insert into worker_shifts (worker_id, shift, monthly_salary) values (30, 'morning', 600000);
update profiles set role = 'supervisor' where id = '00000000-0000-0000-0000-000000000002';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000000002', 'street') on conflict do nothing;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(set_user_role('00000000-0000-0000-0000-000000000002', 'supervisor', '{street}', 30) = 'ok',
               'admin links the supervisor account to its profile');
select t.check(t.rows($$insert into worker_private(worker_id, national_id) values (30, '198001010101')$$) = 1, 'supervisor ID saved');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '30/doc_id.jpg')$$) = 1, 'supervisor ID card uploaded');
select t.check((select count(*) from roster('street', 'morning') where worker_id = 30) = 0, 'supervisors are not in the absence list');
select t.check((select count(*) from duty_overview('street') where worker_id = 30 and job = 'supervisor') = 1, 'supervisors are on the map, labelled');
select t.check((select team from workers where id = 30) = 'supervisors', 'supervisors live in the supervisors team');
select t.check((select count(*) from roster('supervisors', 'morning') where worker_id = 30) = 1, 'admin marks supervisors absent too');
select t.check((select count(*) from duty_overview('supervisors') where worker_id = 30) = 1, 'and sees them on the supervisors map');
select t.check((select count(*) from month_report(iraq_now()::date) where worker_id = 30 and monthly_salary = 600000) = 1,
               'supervisor salary is in the monthly report');
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- the supervisor
select t.check((me()->'staff'->>'id')::int = 30, 'supervisor knows its own profile');
select t.check((me()->'teams') = '["street"]', 'still supervises street');
select t.check((select count(*) from worker_private) = 0, 'supervisor reads no private details, not even own');
select t.check(my_birth_date() is null, 'supervisor birth date: only own, none saved');
select t.check((select count(*) from storage.objects where name = '30/doc_id.jpg') = 0, 'supervisor does not see own document images (admin only)');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '30/face_sup.jpg')$$) = 1,
               'supervisor uploads own face photo');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '1/face_x.jpg')$$) = -1,
               'but not into a worker''s folder');
select t.check(submit_face_ref('30/face_sup.jpg') = 'ok', 'supervisor submits own face photo');
select t.check((select face_status from workers where id = 30) = 'pending', 'waits for admin approval');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{}') = 'ok', 'supervisor still sends absences');
select t.check((select present and team = 'supervisors' from attendance
                where worker_id = 30 and shift = 'morning' and work_date = iraq_now()::date),
               'sending the absence list marks the supervisor present (no separate button)');
select t.check(submit_attendance('street', 'evening', '{}') <> 'ok'
               or not exists (select 1 from attendance where worker_id = 30 and shift = 'evening'),
               'not for a shift the supervisor does not have');
select t.check(submit_my_attendance('morning', true) = 'ok', 'supervisor marks own attendance: present');
select t.check((select present from attendance where worker_id = 30 and shift = 'morning' and work_date = iraq_now()::date),
               'saved under the supervisors team for today');
select t.check(submit_my_attendance('nope', true) = 'invalid', 'only own shifts');
reset role; delete from attendance where worker_id = 30; set role authenticated;
select t.check((select count(*) from attendance where worker_id = 30) = 0, 'supervisor is not recorded in attendance');

-- ── face reference, liveness, "this is not them" ─────────────────
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000008', '07500000008@x', '{"name": "نوێ", "phone": "07500000008"}');
insert into workers (id, team, name) values (40, 'street', 'کرێکاری نوێ');
insert into worker_shifts (worker_id, shift) values (40, 'morning');
update profiles set role = 'worker', worker_id = 40 where id = '00000000-0000-0000-0000-000000000008';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000008');                            -- new worker 40
select t.check(me()->'worker'->>'face_status' = 'none', 'a new worker has no reference photo');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'session', '88888888-0000-0000-0000-000000000001',
               'kind', 'start', 'shift', 'morning', 'at', now(), 'lat', 34.6, 'lng', 45.3))) = -3, 'cannot start work before the photo is approved');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '40/face_1.jpg')$$) = 1,
               'worker uploads own reference photo');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '40/doc_1.jpg')$$) = -1,
               'but no other documents');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('worker_docs', '1/face_1.jpg')$$) = -1,
               'and not into another worker''s folder');
select t.check(submit_face_ref('1/face_1.jpg') = 'invalid', 'cannot claim someone else''s photo');
select t.check(submit_face_ref('40/face_1.jpg') = 'ok', 'reference photo submitted');
select t.check(review_face_ref(40, true) = 'forbidden', 'workers cannot approve themselves');

select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check((select count(*) from pending_faces()) = 0 and (select count(*) from all_faces()) = 0,
               'supervisor does not see reference photos (admin only)');
select t.check((select count(*) from storage.objects where name = '40/face_1.jpg') = 0, 'supervisor cannot open it');
select t.check(review_face_ref(40, false) = 'forbidden', 'supervisor cannot review');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select count(*) from pending_faces() where worker_id = 40) = 1, 'admin sees the pending photo');
select t.check((select status from all_faces() where worker_id = 40) = 'pending', 'all_faces lists the photo with its status');
select t.check((select job from all_faces() where worker_id = 40) is not null, 'all_faces returns the job for grouping');
select t.check((select count(*) from storage.objects where name = '40/face_1.jpg') = 1, 'admin can open it');
select t.check(review_face_ref(40, false) = 'ok', 'admin rejects an unclear photo');
select t.as_user('00000000-0000-0000-0000-000000000008');
select t.check(me()->'worker'->>'face_status' = 'rejected', 'worker is told to retake');
select t.check(submit_face_ref('40/face_1.jpg') = 'ok', 'worker retakes');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(review_face_ref(40, true) = 'ok', 'admin approves');
select t.as_user('00000000-0000-0000-0000-000000000008');
select t.check(submit_face_ref('40/face_2.jpg') = 'forbidden', 'an approved photo cannot be swapped by the worker');
select t.check((select count(*) from storage.objects where name = '40/face_1.jpg') = 1,
               'the worker can read their own reference photo (for matching on the phone)');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'session', '88888888-0000-0000-0000-000000000001',
               'kind', 'start', 'shift', 'morning', 'at', now(), 'lat', 34.6, 'lng', 45.3, 'photo', '40/88888888-0000-0000-0000-000000000001.jpg',
               'liveness', false, 'face', 87.5))) = 1, 'after approval work can start');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select face_ref = '40/face_1.jpg' and liveness = false from duty_overview('street') where worker_id = 40),
               'map shows the reference photo and that liveness was not checked');
select t.check((select face_score from duty_overview('street') where worker_id = 40) = 87.5::real,
               'map shows the face score of the start selfie');
select t.check(face_of('{"face": 140}') is null and face_of('{"face": "x"}') is null, 'a bad face score is ignored');
select t.check((select count(*) from storage.objects where name = '40/face_1.jpg') = 1, 'admin can open the reference photo');
select t.check(flag_face(40, '40/88888888-0000-0000-0000-000000000001.jpg', 'ڕووخسارەکە جیاوازە') = 'ok', 'admin flags "this is not them"');
select t.check((select count(*) from face_flags_report() where worker_id = 40) = 1, 'the flag is in the report');
select t.check(reset_face_ref(40) = 'ok', 'admin asks for a new reference photo');
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- a worker
select t.check(flag_face(40, null) = 'forbidden', 'workers cannot flag');
select t.check(reset_face_ref(40) = 'forbidden', 'only admin resets');

-- ── server time, not phone time ──────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1
select t.check(abs(extract(epoch from (server_clock(now() + interval '2 hours')->>'now')::timestamptz - now())) < 5,
               'the app gets the real server time');
reset role;
select t.check((select clock_skew between 7190 and 7210 from profiles where id = '00000000-0000-0000-0000-000000000005'),
               'a phone two hours ahead is recorded');
update profiles set device_id = null where id = '00000000-0000-0000-0000-000000000005';
set role authenticated;
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', '77777777-0000-0000-0000-000000000001', 'session', '66666666-0000-0000-0000-000000000001',
                     'kind', 'start', 'shift', 'morning', 'at', now() + interval '1 day', 'trusted', true, 'lat', 34.6, 'lng', 45.3),
  jsonb_build_object('id', '77777777-0000-0000-0000-000000000002', 'session', '66666666-0000-0000-0000-000000000001',
                     'kind', 'track', 'at', now() - interval '30 days', 'lat', 34.6, 'lng', 45.3))) = 1,
  'a clock in the future is corrected; an event a month old is dropped');
select t.check((select recorded_at <= now() + interval '2 minutes' from locations where id = '77777777-0000-0000-0000-000000000001'),
               'a time in the future is pulled back to now');
select t.check(not exists (select 1 from locations where id = '77777777-0000-0000-0000-000000000002'),
               'an event older than 7 days is not put on a wrong day');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select device_time from duty_overview('street') where worker_id = 1), 'admin sees that the phone clock was used');
select t.check((select clock_skew > 7000 from profiles where id = '00000000-0000-0000-0000-000000000005'), 'admin sees the wrong phone clock');

-- ── no location outside working hours ────────────────────────────
reset role;
-- کاتی کاری بەیانیانی جادە: ٤ کاتژمێر پێش ئێستا تا ٢ کاتژمێر پێش ئێستا
update team_shift_hours
   set start_time = ((now() at time zone 'Asia/Baghdad') - interval '4 hours')::time,
       end_time   = ((now() at time zone 'Asia/Baghdad') - interval '2 hours')::time
 where team = 'street' and shift = 'morning';
delete from team_shift_hours where team = 'compactor' and shift = 'evening';
update profiles set device_id = null where id = '00000000-0000-0000-0000-000000000005';
set role authenticated;
select t.check(t.sys($q$select not in_work_hours('street', 'morning', now())$q$), 'now is outside the street morning hours');
select t.check(t.sys($q$select in_work_hours('street', 'morning', now() - interval '3 hours')$q$), 'three hours ago was inside');
select t.check(t.sys($q$select in_work_hours('street', 'morning', now() - interval '4 hours 30 minutes')$q$), 'up to an hour early is allowed');
select t.check(t.sys($q$select not in_work_hours('compactor', 'evening', now())$q$), 'no hours set means never');
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 (street)
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', '55555555-0000-0000-0000-000000000001', 'session', '44444444-0000-0000-0000-000000000001',
                     'kind', 'start', 'shift', 'morning', 'at', now(), 'trusted', true, 'lat', 34.6, 'lng', 45.3))) = 0,
  'starting work outside working hours is refused');
select t.check((select count(*) from duty_sessions where id = '44444444-0000-0000-0000-000000000001') = 0, 'no session was created');
select t.check((select count(*) from locations where id = '55555555-0000-0000-0000-000000000001') = 0, 'and no location stored');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', '55555555-0000-0000-0000-000000000002', 'session', '44444444-0000-0000-0000-000000000002',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '3 hours', 'trusted', true, 'lat', 34.6, 'lng', 45.3),
  jsonb_build_object('id', '55555555-0000-0000-0000-000000000003', 'session', '44444444-0000-0000-0000-000000000002',
                     'kind', 'track', 'at', now(), 'trusted', true, 'lat', 34.7, 'lng', 45.4),
  jsonb_build_object('id', '55555555-0000-0000-0000-000000000004', 'session', '44444444-0000-0000-0000-000000000002',
                     'kind', 'end', 'at', now(), 'trusted', true, 'lat', 34.7, 'lng', 45.4))) = 2,
  'inside hours accepted; after hours only the end is accepted');
select t.check((select count(*) from locations where session_id = '44444444-0000-0000-0000-000000000002') = 1,
               'only the location inside working hours is stored');
select t.check((select ended_at is not null from duty_sessions where id = '44444444-0000-0000-0000-000000000002'),
               'the session is closed without storing where the worker went');

-- ── leave, leaving early, workers without a phone ────────────────
reset role;
update team_shift_hours set start_time = '00:00', end_time = '23:59' where team = 'street';
update profiles set device_id = null;
insert into workers (id, team, name, has_phone) values (50, 'street', 'مام ڕەسوڵ', false);
insert into worker_shifts (worker_id, shift, monthly_salary) values (50, 'morning', 300000);
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 asks for sick leave
select t.check(request_leave(null, iraq_now()::date, iraq_now()::date, 'sick', 'تا') = 'ok', 'worker requests sick leave');
select t.check(request_leave(null, iraq_now()::date, iraq_now()::date, 'sick') = 'overlap', 'no overlapping requests');
select t.check(request_leave(3, iraq_now()::date, iraq_now()::date, 'sick') = 'forbidden', 'not for someone else');
select t.check(request_leave(null, iraq_now()::date, iraq_now()::date - 1, 'sick') = 'invalid', 'dates must make sense');
select t.check(review_leave((select max(id) from leaves), true) = 'forbidden', 'workers cannot approve');

select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(request_leave(50, iraq_now()::date, iraq_now()::date + 2, 'personal', 'بۆ مام ڕەسوڵ') = 'ok',
               'supervisor requests leave for an elderly worker without a phone');
select t.check(review_leave((select max(id) from leaves), true) = 'forbidden', 'supervisors cannot approve');
select t.check(review_leave((select id from leaves where worker_id = 1), true) = 'ok', 'the team supervisor passes the worker''s request to the admin');

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select count(*) from leaves where status = 'pending') = 2, 'admin sees the pending requests');
select t.check(review_leave((select id from leaves where worker_id = 1), true, 'شیفای بێت') = 'ok', 'admin approves');
select t.check(review_leave((select id from leaves where worker_id = 1), true) = 'already', 'no double review');
select t.check(review_leave((select id from leaves where worker_id = 50), false, 'هەفتەی داهاتوو') = 'ok', 'admin rejects');
select t.check(t.sys($q$select on_leave(1, 'morning', iraq_now()::date)$q$), 'worker 1 is on leave today');
select t.check(t.sys($q$select not on_leave(50, 'morning', iraq_now()::date)$q$), 'a rejected leave does not count');
select t.check((select on_leave from roster('street', 'morning') where worker_id = 1), 'the absence list shows the leave');
select t.check((select has_phone = false from roster('street', 'morning') where worker_id = 50), 'the list shows who has no phone');
select t.check((select bool_and(r.job = w.job) from roster('street', 'morning') r join workers w on w.id = r.worker_id),
               'the list tells drivers from workers');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{1, 50}', iraq_now()::date) = 'ok', 'supervisor sends; worker 1 marked absent by mistake');
select t.check((select count(*) from attendance where worker_id = 1 and work_date = iraq_now()::date and shift = 'morning' and not present) <= 1,
               'leave is not recorded as a new absence');
select t.check((select days_leave >= 1 from month_report(iraq_now()::date) where worker_id = 1 and shift = 'morning'),
               'the report counts leave days');
select t.check((select r.days_absent from month_report(iraq_now()::date) r where r.worker_id = 1 and r.shift = 'morning')
               = (select count(*)::int from attendance a
                   where a.worker_id = 1 and a.shift = 'morning' and not a.present
                     and a.work_date <> iraq_now()::date
                     and date_trunc('month', a.work_date) = date_trunc('month', iraq_now()::date)),
               'a day on approved leave is never an absence (no deduction)');
select t.check((select days_absent = case when rest_day(iraq_now()::date) is null then 1 + saturday_penalty else 0 end
                  from month_report(iraq_now()::date) where worker_id = 50), 'the elderly worker absent without leave is counted');
select t.check(request_leave(50, iraq_now()::date + 10, iraq_now()::date + 11, 'other') = 'ok', 'admin adds a leave');
select t.check((select status = 'approved' from leaves where worker_id = 50 and kind = 'other'), 'admin leaves are approved at once');
select t.check(request_leave(50, iraq_now()::date + 20, iraq_now()::date + 20, 'annual') = 'invalid', 'no annual leave kind');
select t.check(cancel_leave((select id from leaves where worker_id = 50 and kind = 'other')) = 'ok', 'admin can cancel a leave');

-- leaving work early
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 21 (account 006)
reset role; update profiles set device_id = null where id = '00000000-0000-0000-0000-000000000006'; set role authenticated;
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', '33333333-0000-0000-0000-000000000001', 'session', '22222222-0000-0000-0000-000000000001',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '1 hour', 'trusted', true, 'lat', 34.6, 'lng', 45.3),
  jsonb_build_object('id', '33333333-0000-0000-0000-000000000002', 'session', '22222222-0000-0000-0000-000000000001',
                     'kind', 'end', 'at', now(), 'trusted', true, 'reason', 'sick', 'note', 'سەرم دێشێت'))) = 2,
  'worker leaves early because of sickness');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select end_reason = 'sick' and end_note = 'سەرم دێشێت' from duty_overview('street') where worker_id = 21),
               'admin sees why the worker left early');
select t.check((select end_reason = 'sick' from roster('street', 'morning') where worker_id = 21), 'supervisor list shows it too');

-- ── fine reasons: supervisor picks, amount is fixed ──────────────
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(t.rows($$insert into fine_reasons(id, title, amount) values
  (1, 'هێلەکی لەبەر نەکردووە', 5000), (2, 'کارەکەی بە باشی نەکردووە', 10000)$$) = 2, 'admin adds fine reasons');
select t.check(t.rows($$insert into fine_reasons(title, amount) values ('x', 0)$$) = -2, 'amount must be positive');
select set_features('{"supervisor_adjustments": true}');
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check((select count(*) from fine_reasons) = 2, 'supervisor sees the reasons');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, reason_id) values (1, 'deduction', 5000, 1)$$) = 1,
               'supervisor fines with a reason and its amount');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, reason_id) values (1, 'deduction', 50000, 1)$$) = -1,
               'supervisor cannot change the amount');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount) values (1, 'deduction', 2000)$$) = -1,
               'a fine without a reason needs an explanation');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, note) values (1, 'deduction', 2000, 'شووشەی شکاند')$$) = 1,
               'other reason with an explanation is allowed');
select t.check(t.rows($$insert into fine_reasons(title, amount) values ('هی من', 1)$$) = -1, 'supervisors cannot edit the list');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$update fine_reasons set active = false where id = 1$$) = 1, 'admin turns a reason off');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, reason_id) values (1, 'deduction', 5000, 1)$$) = -1,
               'an inactive reason cannot be used');

-- ── supervisors on the map ───────────────────────────────────────
reset role;
update team_shift_hours set start_time = '00:00', end_time = '23:59' where team = 'street';
update team_shift_hours set start_time = '00:00', end_time = '23:59' where team = 'supervisors';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin: phase 1, supervisor tracking off
select t.check(set_features('{"self_attendance": false, "supervisor_tracking": false}') = 'ok', 'phase 1, no supervisor routes');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', '11111111-0000-0000-0000-0000000000f0', 'session', '11111111-1111-0000-0000-0000000000f0',
                     'kind', 'start', 'shift', 'morning', 'at', now(), 'trusted', true, 'lat', 34.64, 'lng', 45.33))) = 0,
  'with supervisor_tracking off a supervisor cannot start in phase 1');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"supervisor_tracking": true}') = 'ok', 'admin turns supervisor routes on');
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor, staff profile 30
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', '11111111-0000-0000-0000-000000000001', 'session', '11111111-1111-0000-0000-000000000001',
                     'kind', 'start', 'shift', 'morning', 'at', now(), 'trusted', true, 'lat', 34.6401, 'lng', 45.3301,
                     'photo', '30/11111111-1111-0000-0000-000000000001.jpg'))) = 1,
  'a supervisor starts work without a reference photo — in phase 1 too (route after sending absences)');
select t.check(t.rows($$insert into storage.objects(bucket_id, name) values ('selfies', '30/11111111-1111-0000-0000-000000000001.jpg')$$) = 1,
               'supervisor uploads own selfie');
select t.check((select count(*) from worker_track(30)) = 1, 'supervisor sees own track');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select job = 'supervisor' and started_at is not null and photo is not null
                  from duty_overview('street') where worker_id = 30), 'admin sees the supervisor on the map');
select t.check((select count(*) from worker_track(30)) = 1, 'and the supervisor''s route');
select t.check((select count(*) from together_report() where worker_a = 30 or worker_b = 30) = 0,
               'supervisors walking with workers are not flagged');
select t.check((select count(*) from roster('street', 'morning') where worker_id = 30) = 0, 'still not in the absence list');
select t.check(set_features('{"self_attendance": true}') = 'ok', 'back to phase 2 for the rest of the tests');

-- ── monthly calendar of one worker ───────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select count(*) from worker_month(1, iraq_now()::date)) =
               2 * extract(day from (date_trunc('month', iraq_now()) + interval '1 month - 1 day'))::int,
               'one row per day of the month for each of the two shifts');
select t.check((select status from worker_month(1, iraq_now()::date) where day = iraq_now()::date and shift = 'morning') = 'leave',
               'today is shown as leave');
select t.check((select status = 'absent' from worker_month(50, iraq_now()::date) where day = iraq_now()::date and shift = 'morning'),
               'an absence is red');
select t.check((select status from worker_month(1, iraq_now()::date) where day = iraq_now()::date + 40) is null,
               'only days of the asked month');
select t.check((select ended_early and end_reason = 'sick' from worker_month(21, iraq_now()::date)
                 where day = iraq_now()::date and shift = 'morning'), 'leaving early is shown on the day');
select t.as_user('00000000-0000-0000-0000-000000000003');                            -- market + street supervisor
select t.check((select count(*) from worker_month(1, iraq_now()::date)) > 0, 'supervisor sees own team calendars');
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- a worker
select t.check((select count(*) from worker_month(1, iraq_now()::date)) = 0, 'workers cannot see other calendars');

-- ── all workers, one month (sheet) ───────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((select count(*) from month_grid(iraq_now()::date)) >= 5, 'one row per worker and shift');
select t.check((select length(codes) from month_grid(iraq_now()::date) limit 1)
               = extract(day from (date_trunc('month', iraq_now()) + interval '1 month - 1 day'))::int,
               'one letter per day of the month');
select t.check((select substr(codes, extract(day from iraq_now())::int, 1) from month_grid(iraq_now()::date)
                 where worker_id = 1 and shift = 'morning') = 'L', 'leave is L');
select t.check((select substr(codes, extract(day from iraq_now())::int, 1) from month_grid(iraq_now()::date, 'street')
                 where worker_id = 50) = 'A', 'absence is A');
select t.check((select extract(day from iraq_now())::int = any(early) from month_grid(iraq_now()::date)
                 where worker_id = 21 and shift = 'morning'), 'early leave days are listed');
select t.check((select count(*) from month_grid(iraq_now()::date) where worker_id = 30 and team <> 'supervisors') = 0, 'supervisors only in their own sheet');
select t.check((select count(*) from month_grid(iraq_now()::date, 'street', true) where worker_id = 30) = 1, 'and named at the top of their team sheet on request');
select t.check((select count(*) from month_grid(iraq_now()::date, null, true) where worker_id = 30) >= 1 or not exists (select 1 from worker_shifts where worker_id = 30), 'supervisors on request');
select t.check((select count(*) from month_grid(iraq_now()::date, 'market') where team <> 'market') = 0, 'team filter');
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- a worker
select t.check((select count(*) from month_grid(iraq_now()::date)) = 0, 'workers cannot see the sheet');

-- ── temporary transfer (substitute) ──────────────────────────────
reset role;
insert into workers (id, team, name) values (60, 'compactor', 'کابیسە ١'), (61, 'compactor', 'کابیسە ٢'), (62, 'street', 'جادە ٦٢');
insert into worker_shifts (worker_id, shift, monthly_salary) values (60, 'morning', 300000), (61, 'morning', 300000), (62, 'morning', 300000);
update team_shift_hours set start_time = '00:00', end_time = '23:59' where shift = 'morning';
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000009', '07500000009@x', '{"name": "چاودێری کابیسە", "phone": "07500000009"}'),
  ('00000000-0000-0000-0000-000000000010', '07500000010@x', '{"name": "جادە ٦٢", "phone": "07500000010"}');
update profiles set role = 'supervisor' where id = '00000000-0000-0000-0000-000000000009';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000000009', 'compactor');
update workers set face_status = 'approved' where id = 62;
update profiles set role = 'worker', worker_id = 62 where id = '00000000-0000-0000-0000-000000000010';
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000009');                            -- compactor supervisor
select t.check((select count(*) from available_workers('compactor', 'morning') where worker_id = 62) = 1,
               'compactor supervisor sees street workers who can help');
select t.check((select count(*) from available_workers('compactor', 'morning') where team = 'compactor') = 0,
               'not its own workers');
select t.check((select count(*) from all_teams()) = 3, 'supervisors can list team names');
select t.check(assign_worker(62, 'compactor', iraq_now()::date - 3, 'morning') = 'invalid', 'supervisors cannot change the past');
select t.check(assign_worker(60, 'compactor', iraq_now()::date, 'morning') = 'same_team', 'already in that team');
select t.check(assign_worker(62, 'compactor', iraq_now()::date, 'morning', 61, 'کابیسە ٢ نەهات') = 'ok',
               'street worker 62 replaces compactor worker 61 today');
select t.check((select borrowed_from = 'کرێکارانی سەر جادە' and replaces_name = 'کابیسە ٢' from roster('compactor', 'morning') where worker_id = 62),
               'the substitute is on the compactor list, marked');
select t.check(submit_attendance('compactor', 'morning', '{61}') = 'ok', 'compactor supervisor sends');
select t.check((select team = 'compactor' and present from attendance
                 where worker_id = 62 and work_date = iraq_now()::date and shift = 'morning'), 'substitute recorded with the compactor');
select t.check((select count(*) from available_workers('compactor', 'morning') where worker_id = 62) = 0,
               'an assigned worker is no longer available');

select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check((select lent_to = 'سەیارەی کابیسە' from roster('street', 'morning') where worker_id = 62),
               'the street list shows the worker is with the compactor today');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{}') = 'ok', 'street supervisor sends');
reset role;
select t.check((select team = 'compactor' from attendance where worker_id = 62 and work_date = iraq_now()::date and shift = 'morning'),
               'the street list does not overwrite the substitute');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000010');                            -- worker 62
select t.check(t.sys($q$select effective_team(62, 'morning', iraq_now()::date) = 'compactor'$q$), 'today the worker belongs to the compactor');
select t.check(t.sys($q$select effective_team(62, 'morning', iraq_now()::date + 1) = 'street'$q$), 'tomorrow back to the street');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'session', gen_random_uuid(),
               'kind', 'start', 'shift', 'morning', 'at', now(), 'trusted', true, 'lat', 34.6, 'lng', 45.3))) = 1,
               'the substitute starts work under the compactor hours');
select t.as_user('00000000-0000-0000-0000-000000000009');
select t.check((select count(*) from duty_overview('compactor')) = 0, 'supervisors have no map (admin only)');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select home_team = 'street' from duty_overview('compactor') where worker_id = 62), 'the compactor map shows the substitute');
select t.as_user('00000000-0000-0000-0000-000000000009');
select t.check(cancel_assignment((select id from assignments where worker_id = 62)) = 'sent', 'the list is sent: the substitute is locked too');
select t.unlock('compactor');
select t.check(cancel_assignment((select id from assignments where worker_id = 62)) = 'ok', 'the transfer can be cancelled');
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- a worker
select t.check(assign_worker(62, 'market', iraq_now()::date) = 'forbidden', 'workers cannot move people');

-- ── 💰 لیستی مووچە ───────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
insert into workers (id, team, name, job) values (70, 'street', 'ژمێریار', 'staff');
insert into workers (id, team, name, job, foreign_worker) values (71, 'street', 'JOHN SAMPLE', 'worker', true);
insert into worker_shifts values (70, 'morning', 500000), (71, 'morning', 300000), (71, 'evening', 150000);
select t.check((select count(*) from roster('street', 'morning') where worker_id = 70) = 0, 'staff are not on the attendance list');
select t.check((select count(*) from roster('street', 'morning') where worker_id = 71) = 1, 'foreign workers are');
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, days, shift, note)
                       values (71, 'overtime', 1, 6, 'morning', '5 هەینی + 1 پشوو')$$) = 1, 'supervisor records overtime in days');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, days, shift)
                       values (71, 'overtime', 1, 2, 'evening')$$) = 1, 'evening overtime in days');
select t.check((select count(*) from payroll(iraq_now()::date)) = 0, 'payroll is admin only');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from adjustments where worker_id = 71 and status = 'pending') = 2, 'supervisor overtime days wait');
select review_adjustment(id, true) from adjustments where worker_id = 71 and status = 'pending';
select t.check((select amount = 60000 from adjustments where worker_id = 71 and shift = 'morning'),
               'overtime amount = morning salary / 30 x days');
select t.check((select amount = 10000 from adjustments where worker_id = 71 and shift = 'evening'),
               'evening days use the evening salary');
select t.check((select overtime_days = 6 and net = 360000 and work_days = 30 and daily = 10000 and foreign_worker
                       and notes like '%ئیزافی 6 ڕۆژ (5 هەینی + 1 پشوو)%'
                  from payroll(iraq_now()::date) where worker_id = 71 and shift = 'morning'), 'payroll row for the foreign worker');
select t.check((select job = 'staff' and net = 500000 from payroll(iraq_now()::date) where worker_id = 70), 'staff are paid in full');
select t.check((select net from payroll(iraq_now()::date) where worker_id = 1 and shift = 'morning')
             = (select net from month_report(iraq_now()::date) where worker_id = 1 and shift = 'morning'),
               'payroll agrees with the monthly report');

-- ── تیمی جیاواز بۆ هەر شەفتێک ─────────────────────────────────────
-- عماد: بەیانیان شۆفێری کابیسە، ئێواران کرێکاری ناوبازاڕ
select t.as_user('00000000-0000-0000-0000-000000000001');
insert into workers (id, team, name, job) values (80, 'compactor', 'عماد لطيف', 'driver');
insert into worker_shifts (worker_id, shift, monthly_salary, team) values (80, 'morning', 400000, null), (80, 'evening', 150000, 'market');
select t.check(t.sys($q$select shift_team(80, 'evening') = 'market' and shift_team(80, 'morning') = 'compactor'$q$), 'team per shift');
select t.check((select count(*) from roster('market', 'evening') where worker_id = 80 and borrowed_from is null and lent_to is null) = 1,
               'on the market evening list as a regular member');
select t.check((select count(*) from roster('compactor', 'evening') where worker_id = 80) = 0, 'not on the compactor evening list');
select t.check((select count(*) from roster('compactor', 'morning') where worker_id = 80) = 1, 'on the compactor morning list');
select t.check((select team from month_report(iraq_now()::date) where worker_id = 80 and shift = 'evening') = 'market',
               'the report shows the evening under the market');
select t.check((select team from month_grid(iraq_now()::date) where worker_id = 80 and shift = 'evening') = 'market', 'grid too');

-- ── 🔑 گۆڕینی پاسۆرد ───────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- a worker
select t.check(admin_set_password('00000000-0000-0000-0000-000000000002', 'x123456') = 'forbidden', 'only admin');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(admin_set_password('00000000-0000-0000-0000-000000000002', '123') = 'invalid', 'too short');
select t.check(admin_set_password('00000000-0000-0000-0000-000000000099', '1234567') = 'not_found', 'unknown user');
select t.check(admin_set_password('00000000-0000-0000-0000-000000000002', 'نوێ-123456') = 'ok', 'admin resets');
reset role;
select t.check((select encrypted_password = extensions.crypt('نوێ-123456', encrypted_password) and encrypted_password like '$2a$%'
                  from auth.users where id = '00000000-0000-0000-0000-000000000002'), 'bcrypt hash that Supabase accepts');
set role authenticated;

-- ── 📅 هەینی و پشوو ────────────────────────────────────────────────
-- کرێکار 90: مووچە 300,000 (ڕۆژێک = 10,000). مانگی ١٢/٢٠٢٦:
--   هەینی 4: کاری کرد (ئیزافی) · هەینی 11: نەهات (ئامادەنەبوون نییە)
--   شەممە 12: ئامادەنەبوون ← هەینی 11 یش ئامادەنەبوون (کۆ ٢)
--   هەینی 18: کاری کرد، شەممە 19: ئامادەنەبوون ← هەینی ئامادەنەبوون نییە چونکە کاری کردووە (کۆ ١)
--   پشووی 25 (سێشەممە): نەهات (ئامادەنەبوون نییە)، 31 (پشوو): کاری کرد (ئیزافی)
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$insert into holidays values ('2026-12-25', 'پشووی تاقیکردنەوە'), ('2026-12-31', 'سەری ساڵ')$$) = 2, 'admin adds holidays');
select t.check(rest_day('2026-12-04') = 'هەینی' and rest_day('2026-12-25') = 'پشووی تاقیکردنەوە'
               and rest_day('2026-12-07') is null, 'rest days');
reset role;
insert into workers (id, team, name) values (90, 'street', 'کرێکاری هەینی');
insert into worker_shifts values (90, 'morning', 300000, null);
insert into attendance (worker_id, team, shift, work_date, present) values
  (90, 'street', 'morning', '2026-12-04', true),  (90, 'street', 'morning', '2026-12-11', false),
  (90, 'street', 'morning', '2026-12-12', false), (90, 'street', 'morning', '2026-12-18', true),
  (90, 'street', 'morning', '2026-12-19', false), (90, 'street', 'morning', '2026-12-25', false),
  (90, 'street', 'morning', '2026-12-31', true),  (90, 'street', 'morning', '2026-12-07', true);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
-- بنەڕەت: هەینی بەشێکە لە ٣٠ ڕۆژەکە ← کارکردن تیایدا ئیزافی نییە
select t.check((select days_absent = 3 and saturday_penalty = 1 and rest_days_worked = 0
                       and overtime = 0 and net = 300000 - 30000
                  from month_report('2026-12-01') where worker_id = 90), 'Friday / Saturday / holiday rules (no Friday overtime)');
select t.check((select notes like '%1 هەینی بە هۆی ئامادەنەبوونی شەممە%' from payroll('2026-12-01') where worker_id = 90), 'payroll explains it');
-- ئەگەر ئەدمین سویچی «ئیزافی هەینی» هەڵبکات
select set_features('{"rest_day_overtime": true}');
select t.check((select rest_days_worked = 3 and overtime = 30000 and net = 300000 from month_report('2026-12-01') where worker_id = 90),
               'optional: Friday/holiday work as overtime');
select t.check((select overtime_days = 3 and notes like '%3 ڕۆژ کار لە هەینی/پشوو%' from payroll('2026-12-01') where worker_id = 90),
               'payroll shows it when on');
select set_features('{"rest_day_overtime": false}');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(t.rows($$insert into holidays values ('2026-12-26', 'نا')$$) = -1, 'supervisors cannot add holidays');

-- ── 🧾 تۆماری گۆڕانکارییەکان ───────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
update attendance set present = true where worker_id = 90 and work_date = '2026-12-12';
select t.check((select summary from audit_log where tbl = 'attendance' order by id desc limit 1)
               = 'کرێکاری هەینی — ئامادەبوون 2026-12-12 (شەفتی بەیانیان): ئامادەنەبوون ← ئامادە', 'attendance change logged');
update worker_shifts set monthly_salary = 350000 where worker_id = 90;
select t.check((select summary from audit_log where tbl = 'worker_shifts' order by id desc limit 1)
               = 'کرێکاری هەینی — شەفتی بەیانیان: مووچە: 300,000 ← 350,000', 'salary change logged');
select t.check((select actor_name is not null from audit_log order by id desc limit 1), 'who did it');
select t.check((select count(*) from audit_log where summary like 'پاسۆردی نوێ%') = 1, 'password reset logged');
update workers set face_status = face_status where id = 90;
select t.check((select tbl from audit_log order by id desc limit 1) <> 'workers', 'no-op profile updates are not logged');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from audit_log) = 0, 'supervisors cannot read the log');
select t.check(t.rows($$delete from audit_log$$) <= 0, 'nobody can erase it');

-- ── 💵 مووچەی دۆلاری ──────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
insert into workers (id, team, name, foreign_worker) values (95, 'street', 'JOHN SAMPLE', true);
insert into worker_shifts (worker_id, shift, monthly_salary, currency) values (95, 'morning', 300, 'USD');
select t.check((select monthly_salary = 0 and notes like '%نرخی دۆلار%دیاری نەکراوە%'
                  from payroll('2026-10-01') where worker_id = 95), 'no rate yet: warned, not paid by mistake');
select t.check(t.rows($$insert into exchange_rates values ('2026-10-01', 1450), ('2026-11-01', 1500)$$) = 2, 'admin sets monthly rates');
select t.check((select monthly_salary = 435000 and notes like '300$ × 1,450%' from payroll('2026-10-01') where worker_id = 95),
               'October at 1,450');
select t.check((select monthly_salary = 450000 from payroll('2026-11-01') where worker_id = 95), 'November at 1,500');
select t.check((select monthly_salary = 450000 from payroll('2027-01-01') where worker_id = 95), 'no new rate: last one is used');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, days, shift, work_date)
                       values (95, 'overtime', 1, 3, 'morning', '2026-11-10')$$) = 1, 'overtime days for a dollar salary');
select t.check((select amount = 45000 from adjustments where worker_id = 95), '3 days x (450,000 / 30)');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(t.rows($$insert into exchange_rates values ('2026-12-01', 1)$$) = -1, 'supervisors cannot set the rate');

-- ── 🍽 دەرماڵەی خواردن، پاداشت، پەڕەی شارەوانی ────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
insert into workers (id, team, name, job, food_allowance, title) values (96, 'street', 'سەرپەرشتیار', 'staff', 100000, 'سەرپەرشتیار');
insert into workers (id, team, name, job, payroll_group) values (97, 'street', 'کارمەندی شارەوانی', 'staff', 'شارەوانی');
insert into worker_shifts (worker_id, shift, monthly_salary) values (96, 'morning', 1750000), (97, 'morning', 300000);
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, shift, work_date) values (96, 'overtime', 50000, 'morning', '2026-10-05')$$) = 1, 'bonus');
select t.check((select net = 1750000 + 100000 + 50000 and food = 100000 and overtime_money = 50000
                  from payroll('2026-10-01') where worker_id = 96), 'food allowance + bonus in the net');
select t.check((select payroll_group = 'شارەوانی' from payroll('2026-10-01') where worker_id = 97), 'municipality sheet');
select t.check((select food = 100000 from month_report('2026-10-01') where worker_id = 96), 'worker account sees the allowance too');

-- ── 🔒 شێوەی مووچە ─────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
update workers set pay_mode = 'fixed' where id = 96;     -- ئیدارە: جێگیر بەڵام لێبڕین/ئیزافی هەیە
update workers set pay_mode = 'locked' where id = 97;    -- شارەوانی: هیچ ناگۆڕێت
reset role;
insert into attendance (worker_id, team, shift, work_date, present) values
  (96, 'street', 'morning', '2026-10-06', false), (97, 'street', 'morning', '2026-10-06', false);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, shift, work_date) values (97, 'deduction', 9000, 'morning', '2026-10-07')$$) = 1, 'a fine on a locked salary is recorded…');
select t.check((select days_absent = 0 and net = 1750000 + 100000 + 50000 from payroll('2026-10-01') where worker_id = 96),
               'fixed: absence not deducted, bonus still counts');
select t.check((select days_absent = 0 and deductions = 0 and net = 300000 from payroll('2026-10-01') where worker_id = 97),
               '…but a locked salary never changes');
update workers set pay_mode = 'attendance' where id = 96;
select t.check((select days_absent = 1 from payroll('2026-10-01') where worker_id = 96), 'back to attendance: absence counts');
update workers set pay_mode = 'fixed' where id = 96;

-- ── ⏳ ئیزافیی چاودێر = پێشنیار ─────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, shift, work_date, note)
                       values (90, 'overtime', 25000, 'morning', '2026-12-08', 'کاری زیادە')$$) = 1, 'supervisor proposes overtime');
select t.check((select status from adjustments where worker_id = 90 and amount = 25000) = 'pending', 'it waits for the admin');
select t.check(t.rows($$insert into adjustments(worker_id, kind, amount, shift, work_date, note)
                       values (90, 'deduction', 7000, 'morning', '2026-12-08', 'کاری خراپ')$$) = 1, 'supervisor fines directly');
select t.check((select status from adjustments where worker_id = 90 and amount = 7000) = 'approved', 'a fine applies at once');
select t.check(review_adjustment((select id from adjustments where worker_id = 90 and amount = 25000), true) = 'forbidden',
               'supervisors cannot approve');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select overtime = 0 and deductions = 7000 from month_report('2026-12-01') where worker_id = 90),
               'pending overtime is not paid yet');
select t.check(review_adjustment((select id from adjustments where worker_id = 90 and amount = 25000), true) = 'ok', 'admin approves');
select t.check((select overtime = 25000 from month_report('2026-12-01') where worker_id = 90), 'now it is paid');
select t.check(review_adjustment((select id from adjustments where worker_id = 90 and amount = 25000), false) = 'already', 'once');


-- ── 🔒 داخستنی مانگ ────────────────────────────────────────────────
reset role;
create function t.err(stmt text) returns text language plpgsql as $$
begin execute stmt; return null; exception when others then return sqlerrm; end $$;
grant execute on function t.err(text) to authenticated;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(close_month('2026-10-01') = 'forbidden', 'only the admin closes a month');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(close_month((iraq_now() + interval '2 months')::date) = 'future', 'a future month cannot be closed');
select t.check(close_month(iraq_now()::date) = 'not_ended', 'the current month cannot be closed before it ends');
select t.check(import_month_payroll(iraq_now()::date, '[{"name": "کەس", "shift": "morning", "net": 1}]', true)->>'status' = 'not_ended',
               'company payroll import cannot close the current month either');
select t.check(not month_closed(iraq_now()::date), '…still open');
select t.check(close_month('2026-10-15') = 'ok', 'admin closes October');
select t.check(close_month('2026-10-01') = 'already', 'once');
select t.check(month_closed('2026-10-31') and not month_closed('2026-11-01'), 'only October is closed');
update worker_shifts set monthly_salary = 2000000 where worker_id = 96;
select t.check((select monthly_salary = 1750000 and net = 1750000 + 100000 + 50000 from payroll('2026-10-01') where worker_id = 96),
               'a closed month keeps its payroll even after a raise');
select t.check((select monthly_salary = 2000000 from payroll('2026-11-01') where worker_id = 96), 'the raise counts from November');
select t.check(t.err($$insert into adjustments(worker_id, kind, amount, shift, work_date) values (96, 'deduction', 1000, 'morning', '2026-10-20')$$)
               like 'month_closed%', 'no new fines in a closed month');
select t.check(t.err($$delete from adjustments where worker_id = 96 and work_date = '2026-10-05'$$) like 'month_closed%',
               'no deleting either');
select t.check(t.err($$insert into adjustments(worker_id, kind, amount, shift, work_date) values (96, 'deduction', 1000, 'morning', '2026-11-20')$$)
               is null, 'November is still open');
select t.check((select count(*) from audit_log where tbl = 'closed_months') = 1, 'closing is in the audit log');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from closed_months where month = '2026-10-01') = 1, 'supervisors see which months are closed');
select t.check(t.rows($$select payroll from closed_months$$) = -1, '…but not the saved payroll');
select t.check(t.rows($$delete from closed_months$$) = -1, 'and cannot reopen it');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(reopen_month('2026-10-01') = 'ok', 'admin reopens October');
select t.check((select monthly_salary = 2000000 from payroll('2026-10-01') where worker_id = 96), 'reopened: live payroll again');
select t.check(t.err($$insert into adjustments(worker_id, kind, amount, shift, work_date) values (96, 'deduction', 1000, 'morning', '2026-10-20')$$)
               is null, 'and editable again');
select t.check(reopen_month('2026-10-01') = 'not_closed', 'reopening an open month');

-- ── 📊 ئامار ──────────────────────────────────────────────────────
select t.check(jsonb_array_length(month_stats(iraq_now()::date)->'teams') > 0, 'admin gets monthly stats');
select t.check((month_stats('2026-10-01')->'top_absent'->0->>'absent')::int >= 1, 'top absentees');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(month_stats(iraq_now()::date) is null, 'supervisors do not get the stats');

-- ── 🧹 سێلفی کۆن ──────────────────────────────────────────────────
reset role;
insert into storage.objects (bucket_id, name, created_at) values
  ('selfies', '1/old.jpg', now() - interval '90 days'), ('selfies', '1/new.jpg', now() - interval '5 days'),
  ('selfies', '1/flagged.jpg', now() - interval '90 days'), ('worker_docs', '1/face_x.jpg', now() - interval '400 days');
insert into face_flags (worker_id, photo) values (1, '1/flagged.jpg');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select array_agg(x) from old_selfies() x) = '{1/old.jpg}', 'only old, unflagged selfies are cleaned up');
select t.check(set_features('{"selfie_keep_days": 1}') = 'ok', 'admin sets how long selfies are kept');
select t.check((features()->>'selfie_keep_days')::int = 14, 'at least 14 days are kept');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from old_selfies()) = 0, 'only the admin');

-- ── 🛰 GPSی ساختە ─────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- a worker
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000f1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000f1',
                     'kind', 'start', 'shift', 'morning', 'at', now(), 'lat', 34.6, 'lng', 45.3, 'mock', true))) = 1,
  'a fake-GPS point is still recorded…');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select mocked > 0 from duty_overview((select team from workers where id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006'))) where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006')),
               '…and flagged for the admin');

-- ── 🚛 سەیارەکان ──────────────────────────────────────────────────
select t.check(t.rows($$insert into vehicles (id, name, plate, driver_id) values (1, 'کابیسە ١', '12345', (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006')), (2, 'کابیسە ٢', null, null)$$) = 2,
               'admin adds vehicles');
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- the driver of vehicle 1
select t.check((select count(*) from vehicles) = 1, 'a driver sees only their own vehicle');
select t.check(t.rows($$insert into vehicle_logs (vehicle_id, trips, fuel_liters, fuel_cost) values (1, 4, 60, 75000)$$) = 1,
               'driver logs trips and fuel');
select t.check(t.rows($$insert into vehicle_logs (vehicle_id, trips) values (2, 1)$$) = -1, 'not for another vehicle');
select t.check(t.rows($$insert into vehicle_logs (vehicle_id, trips, work_date) values (1, 1, '2026-01-01')$$) = -1, 'not for old dates');
select t.check(t.rows($$insert into vehicle_repairs (vehicle_id, description, status, cost) values (1, 'تایەی پەنچەر', 'done', 5)$$) = 1,
               'driver reports a repair');
select t.check((select status = 'open' and cost = 5 and created_by_name is not null from vehicle_repairs), 'still open until the admin closes it');
select t.check(t.rows($$update vehicle_repairs set status = 'done'$$) = 1, 'driver edits own report');
select t.check((select status = 'open' from vehicle_repairs), 'but cannot close it');
select t.as_user('00000000-0000-0000-0000-000000000004');                            -- pending
select t.check((select count(*) from vehicles) = 0, 'others see no vehicles');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$update vehicle_repairs set status = 'done', cost = 25000$$) = 1, 'admin closes the repair');
select t.check((select done_at is not null from vehicle_repairs), 'with the time it was closed');
select t.check((select trips = 4 and fuel_liters = 60 and repair_cost = 25000 and open_repairs = 0
                  from vehicle_month(iraq_now()::date) where vehicle_id = 1), 'monthly vehicle totals');

-- ── 📣 سکاڵاکان ───────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(t.rows($$insert into complaints (area, team) values ('گەڕەکی شەهیدان', 'street')$$) = -1,
               'supervisors cannot record complaints (admin only)');
select t.check((select count(*) from vehicles) = 0, 'supervisors see no vehicles');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$insert into complaints (area, team, status) values ('گەڕەکی شەهیدان', 'street', 'done')$$) = 1,
               'admin records a complaint');
select t.check((select status = 'open' from complaints where team = 'street'), 'it starts open');
select t.check(t.rows($$insert into complaints (area, team) values ('کۆگا', 'compactor')$$) = 1, 'admin records one for the compactor team');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from complaints) = 0, 'supervisors see no complaints');
select t.check(t.rows($$update complaints set status = 'done'$$) = 0, 'supervisors cannot change complaints');
select t.check(t.rows($$delete from complaints$$) = 0, 'only the admin deletes');


-- ── 👥 ئەکاونت بۆ کرێکاران بە یەکجار ───────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
insert into workers (id, team, name, phone) values
  (301, 'market', 'کرێکاری ئەکاونت یەک', '0750 111 2233'),
  (302, 'market', 'کرێکاری ئەکاونت دوو', '9647502223344'),
  (303, 'market', 'ژمارەی هەڵە', '12345');
insert into workers (id, team, name, phone, has_phone) values (304, 'market', 'بێ مۆبایلی زیرەک', '07504445566', false);
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000302', '07502223344@kalar-waste.app', '{"name": "خۆی دروستی کرد", "phone": "07502223344"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(t.err($$select * from admin_create_accounts('market')$$) is not null, 'only the admin creates accounts');
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table acc as select * from admin_create_accounts('market');
select t.check((select status = 'created' and password ~ '^\d{6}$' and phone = '07501112233' from acc where worker_id = 301),
               'new account with a 6-digit password, phone normalised');
select t.check((select status = 'linked' and password is null from acc where worker_id = 302), 'a self-made account is just linked');
select t.check((select status from acc where worker_id = 303) = 'bad_phone', 'a broken phone number is reported');
select t.check(not exists (select 1 from acc where worker_id = 304), 'workers without a smartphone are skipped');
select t.check((select role = 'worker' and worker_id = 301 from profiles where phone = '07501112233'), 'linked as a worker');
reset role;
select t.check((select encrypted_password = extensions.crypt((select password from acc where worker_id = 301), encrypted_password)
                  from auth.users where email = '07501112233@kalar-waste.app'), 'the printed password works');
select t.check((select count(*) from auth.identities i join auth.users u on u.id = i.user_id
                 where u.email = '07501112233@kalar-waste.app' and i.provider = 'email') = 1, 'email identity created');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select status from admin_create_accounts('market') where worker_id = 301) = 'exists', 'running it again changes nothing');
select t.check((select count(*) from audit_log where summary like 'ئەکاونت بۆ%') = 1, 'creation is in the audit log');
-- ستافی ئیدارە بە کۆمەڵ
insert into workers (id, team, name, job, phone, has_phone) values (360, 'market', 'ستافی تاقی', 'staff', '0770 111 2233', true);
create temp table sacc as select * from admin_create_accounts(null, true);
select t.check((select status from sacc where worker_id = 360) = 'created', 'staff get accounts in bulk');
select t.check(not exists (select 1 from sacc s join workers w on w.id = s.worker_id where w.job <> 'staff'), 'the staff run only touches staff');
select t.check((select role from profiles where worker_id = 360) = 'worker', 'staff accounts are worker accounts');
-- لیستی ئامادەبوونی خستنەکار
select t.check(jsonb_array_length(launch_readiness()) = 14, 'readiness has all checks');
select t.check((select (e->>'count')::int from jsonb_array_elements(launch_readiness()) e where e->>'key' = 'admins_no_mfa') >= 1, 'admin without 2FA is listed');
-- 🔐 2FA: ئەدمینێک کە چالاکی کردووە، بێ کۆد ئەدمین نییە
insert into auth.mfa_factors (user_id) values ('00000000-0000-0000-0000-000000000001');
select t.check(not is_admin(), '2FA admin without the code is not admin');
select set_config('test.jwt', '{"aal": "aal2"}', false);
select t.check(is_admin(), '2FA admin with the code is admin');
delete from auth.mfa_factors where user_id = '00000000-0000-0000-0000-000000000001';
select set_config('test.jwt', '', false);
select t.check(is_admin(), 'admin without 2FA works as before');
select t.check((select (e->>'count')::int from jsonb_array_elements(launch_readiness()) e where e->>'key' = 'staff_no_account') >= 0, 'readiness counts staff');
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(t.err($$select launch_readiness()$$) is not null, 'only the admin sees readiness');
select t.as_user('00000000-0000-0000-0000-000000000001');

-- ── 📲 وەشانی نوێی ئەپ ──────────────────────────────────────────────
select t.check(set_release(5, 'app-5.apk', 'چاککردنی پشکنینی ڕووخسار') = 'ok', 'admin publishes a release');
select t.check(set_release(6, '../etc/passwd') = 'invalid', 'only plain apk paths');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((latest_release()->>'build')::int = 5, 'workers see the latest release');
select t.check(set_release(9, 'x.apk') = 'forbidden', 'only the admin publishes');

-- ── 🔔 ئاگادارییەکان ──────────────────────────────────────────────
select t.check(admin_alerts() is null, 'workers get no admin alerts');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((admin_alerts() ? 'not_submitted') and (admin_alerts()->>'complaints')::int >= 0, 'admin gets alert counts');


-- ── 📍 لۆکەیشنی کوژاو و بێدەنگی ───────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000a1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000a1',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '3 hours', 'lat', 34.6, 'lng', 45.3),
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000a2', 'session', 'bbbbbbbb-0000-0000-0000-0000000000a1',
                     'kind', 'gps_off', 'shift', 'morning', 'at', now() - interval '50 minutes'))) = 2,
  'the phone reports that location was switched off');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select to_at is null and minutes between 49 and 51 from location_gaps() where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006') and kind = 'gps_off'),
               'admin sees: location off for 50 minutes, still off');
select t.check(not exists (select 1 from location_gaps() where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006') and kind = 'silent'),
               'not reported twice as silent');
select t.check((admin_alerts()->>'gps_off')::int >= 1, 'it is in the admin alerts');
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000a3', 'session', 'bbbbbbbb-0000-0000-0000-0000000000a1',
                     'kind', 'gps_on', 'shift', 'morning', 'at', now() - interval '20 minutes'))) = 1, 'location back on');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select to_at is not null and minutes between 29 and 31 from location_gaps() where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006') and kind = 'gps_off'),
               'the gap is closed: 30 minutes');
select t.check((select minutes >= 170 from location_gaps() where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006') and kind = 'silent'),
               'no location for hours while on duty → silent');
select t.as_user('00000000-0000-0000-0000-000000000004');
select t.check((select count(*) from location_gaps()) = 0, 'others see nothing');


-- ── 🧍 مۆبایلی وەستاو ← پشکنینی یەکسەر ─────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000b1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000a1',
                     'kind', 'check_request', 'check', 'cccccccc-0000-0000-0000-0000000000b1', 'window', 7,
                     'reason', 'stationary', 'still', 21, 'at', now() - interval '15 minutes'))) = 1,
  'the phone asks for a selfie after standing still');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select reason = 'stationary' and still_minutes = 21 and status = 'missed'
                  from checks_report() where id = 'cccccccc-0000-0000-0000-0000000000b1'),
               'admin sees: stood still 21 minutes, did not answer (phone left behind?)');
select t.check(set_features('{"stationary_minutes": 5}') = 'ok', 'admin sets the minutes');
select t.check((features()->>'stationary_minutes')::int = 10, 'at least 10 minutes');


-- ── 🚛 شۆفێری کابیسە و پاسەوان: بێ پشکنینی مۆبایلی وەستاو ───────────
reset role;
update workers set job = 'driver', team = 'compactor' where id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000006');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check((me()->'worker'->>'no_still_check')::boolean, 'a compactor driver is not checked for standing still');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(not (me()->'worker'->>'no_still_check')::boolean, 'a street worker is');


-- ── 🛣 ڕێڕەوی ورد و «ئێستا لە کوێیە؟» ─────────────────────────────
reset role;
update workers set job = 'worker' where id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 (street)
select t.check((me()->'worker'->>'detailed')::boolean, 'street workers get the detailed route');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000d1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000d1',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '10 minutes', 'lat', 34.6, 'lng', 45.3))) = 1,
  'worker starts');
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000d1', jsonb_build_array(
  jsonb_build_array(extract(epoch from date_trunc('minute', now()) - interval '9 minutes'), 34.6001, 45.3001, 8),
  jsonb_build_array(extract(epoch from date_trunc('minute', now()) - interval '8 minutes'), 34.6004, 45.3002, 8),
  jsonb_build_array(extract(epoch from now() + interval '1 hour'), 1, 1, 8))) = 2,
  'trail points saved, a future point refused');
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000d1', jsonb_build_array(
  jsonb_build_array(extract(epoch from date_trunc('minute', now()) - interval '9 minutes'), 34.6001, 45.3001, 8))) = 0,
  'resending is harmless');
select t.check((select count(*) from worker_track((select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005')) where kind = 'trail') = 2, 'the trail is part of the day''s route');
select t.check(t.rows($$select * from track_points$$) = -1, 'no direct access to the table');
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000d1', jsonb_build_array(
  jsonb_build_array(extract(epoch from now()), 1, 1, 8))) = 0, 'nobody writes into someone else''s session');
select t.check(not (me()->'worker'->>'detailed')::boolean, 'compactor drivers keep the 20-minute points');

select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table lr as select request_locate((select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005')) as id;
select t.check((select id > 0 from lr), 'admin asks: where is he now?');
select t.check(request_locate(2) = -2, 'not on duty: no location (only during work)');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((select array_agg(x) from my_locate_requests() x) = (select array[id] from lr), 'the phone sees the request');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000d2', 'session', 'bbbbbbbb-0000-0000-0000-0000000000d1',
                     'kind', 'locate', 'request', (select id from lr), 'shift', 'morning', 'at', now(), 'lat', 34.61, 'lng', 45.31, 'acc', 6))) = 1,
  'and answers with its position');
select t.check(not exists (select 1 from my_locate_requests()), 'answered once');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select (locate_result(id)->>'lat')::numeric = 34.61 from lr), 'admin sees the answer');
select t.as_user('00000000-0000-0000-0000-000000000004');
select t.check(request_locate((select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005')) = -1, 'strangers cannot ask');
select t.check((select locate_result(id) from lr) is null, 'or read the answer');


-- ── ⏸ کاتی وەستان ────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000e1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000e1',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '180 minutes', 'lat', 34.6000, 'lng', 45.3000))) = 1,
  'a new day of work');
-- ١٠ خولەک ڕۆیشتن، ٢٠ خولەک وەستان (هەمان شوێن، لەرزینی GPS)، پاشان ڕۆیشتن
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000e1', (
  select jsonb_agg(jsonb_build_array(extract(epoch from date_trunc('minute', now()) - make_interval(mins => 179 - m)),
                                     case when m < 10 then 34.6000 + m * 0.0005
                                          when m < 30 then 34.6050 + (m % 2) * 0.00002
                                          else 34.6050 + (m - 29) * 0.0005 end, 45.3000, 8))
    from generate_series(0, 50) m)) > 40, 'the route arrives');
select t.check((select count(*) = 1 and max(minutes) between 19 and 21 from worker_stops((select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005'))), 'one stop of 20 minutes');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select stopped_minutes between 19 and 21 and stops = 1 and detailed from idle_report() where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005')),
               'the daily summary shows 20 minutes stopped');
select t.as_user('00000000-0000-0000-0000-000000000004');
select t.check((select count(*) from worker_stops((select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005'))) = 0, 'strangers see nothing');


-- ── 👥 دوو مۆبایل پێکەوە ← پشکنینی هاوکات ──────────────────────────
reset role;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000077', '07500000077@x', '{"name": "هاوڕێ", "phone": "07500000077"}');
insert into workers (id, team, name, phone, face_status) values (401, 'street', 'هاوڕێی کرێکار', '07500000077', 'approved');
insert into worker_shifts (worker_id, shift, monthly_salary) values (401, 'morning', 330000);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_user_role('00000000-0000-0000-0000-000000000077', 'worker', '{}', 401) = 'ok', 'a second street worker');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000f5',
  'session', 'bbbbbbbb-0000-0000-0000-0000000000f5', 'kind', 'start', 'shift', 'morning', 'at', now() - interval '35 minutes',
  'lat', 34.7, 'lng', 45.4))) = 1, 'worker A starts');
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000f5', (select jsonb_agg(jsonb_build_array(extract(epoch from date_trunc('minute', now()) - make_interval(mins => 31 - m)),
                                     34.7000 + m * 0.0003 + 0, 45.4000, 6)) from generate_series(0, 30) m)) > 25, 'A walks for 30 minutes');
select t.as_user('00000000-0000-0000-0000-000000000077');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000f7',
  'session', 'bbbbbbbb-0000-0000-0000-0000000000f7', 'kind', 'start', 'shift', 'morning', 'at', now() - interval '35 minutes',
  'lat', 34.7, 'lng', 45.4))) = 1, 'worker B starts');
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000f7', (select jsonb_agg(jsonb_build_array(extract(epoch from date_trunc('minute', now()) - make_interval(mins => 31 - m)),
                                     34.7000 + m * 0.0003 + 3e-05, 45.4000, 6)) from generate_series(0, 30) m)) > 25, 'B walks the same way, 3 m apart');
select t.check((select count(*) from my_remote_checks()) = 1, 'B''s phone is asked for a selfie now');
select t.as_user('00000000-0000-0000-0000-000000000005');
create temp table rcA as select * from my_remote_checks();
select t.check((select count(*) = 1 and max(window_minutes) = 3 from rcA), '…and A''s phone at the same time (3 minutes)');
select t.check(post_events(jsonb_build_array(jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000f8',
  'session', 'bbbbbbbb-0000-0000-0000-0000000000f5', 'kind', 'check_request', 'check', (select id from rcA), 'window', 3,
  'shift', 'morning', 'at', now()))) = 1, 'A''s phone shows the check');
select t.check(not exists (select 1 from my_remote_checks()), 'delivered once');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from together_checks()) = 2, 'admin sees the pair with both checks');
select t.check((select status from together_checks() where worker_id = (select worker_id from profiles where id = '00000000-0000-0000-0000-000000000005')) = 'waiting', 'A is still within 3 minutes');
select t.check((select status from together_checks() where worker_id = 401) = 'waiting', 'B has not opened it yet');
select t.check((admin_alerts()->>'together')::int = 1, 'it is in the admin alerts');
select t.as_user('00000000-0000-0000-0000-000000000077');
select t.check(post_track('bbbbbbbb-0000-0000-0000-0000000000f7', jsonb_build_array(
  jsonb_build_array(extract(epoch from now()), 34.709, 45.4, 6))) = 1 and (select count(*) from my_remote_checks()) = 1,
  'not asked twice within the hour');

-- 🚪 زوو ڕۆیشتەوە + 🔔 ئاگادارکردنەوەی کرێکار (کرێکاری 21ی کابیسە، ئەکاونتی 06)
select t.as_user('00000000-0000-0000-0000-000000000003');                            -- market + street supervisor
select t.check(mark_left_early(21, 'morning') = 'forbidden', 'a supervisor cannot mark another team''s worker');
select t.as_user('00000000-0000-0000-0000-000000000009');                            -- compactor supervisor
select t.check(mark_left_early(21, 'nope') = 'invalid', 'unknown shift');
select t.check(mark_left_early(21, 'morning', 'نەخۆش بوو') = 'ok', 'supervisor: the worker came but left early → absent');
select t.check((select not present and note = 'زوو ڕۆیشتەوە — نەخۆش بوو' from attendance
                 where worker_id = 21 and shift = 'morning' and work_date = iraq_now()::date), 'saved as absent with the reason');
select t.check((select absent_note from roster('compactor', 'morning') where worker_id = 21) = 'زوو ڕۆیشتەوە — نەخۆش بوو',
               'the supervisor list shows why');
select t.unlock('compactor');
select t.check(submit_attendance('compactor', 'morning', '{21}') in ('ok', 'closed'), 'resubmitting keeps it absent');
select t.check((select note from attendance where worker_id = 21 and shift = 'morning' and work_date = iraq_now()::date)
               = 'زوو ڕۆیشتەوە — نەخۆش بوو', 'the reason survives a resubmit');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$insert into adjustments(worker_id, shift, kind, amount, note) values (21, 'morning', 'deduction', 5000, 'هێلەک لەبەر نەکردن')$$) = 1,
               'the worker is fined for not wearing the vest');
select t.check(set_features('{"worker_sees_fines": false}') = 'ok', 'fines hidden from workers');
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(not exists (select 1 from my_notices() where kind = 'fine'), 'switch off: no fine notices');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"worker_sees_fines": true}') = 'ok', 'fines shown to workers');
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 21
select t.check(exists (select 1 from my_notices() where kind = 'absent' and work_date = iraq_now()::date
                         and title = 'زوو ڕۆیشتەوە — نەخۆش بوو'), 'the worker is told about the absence');
select t.check(exists (select 1 from my_notices() where kind = 'fine' and title = 'هێلەک لەبەر نەکردن' and amount = 5000),
               'the worker is told about the fine and why');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(not exists (select 1 from my_notices() where title like 'زوو ڕۆیشتەوە — نەخۆش%' or title = 'هێلەک لەبەر نەکردن'),
               'other workers do not see them');

-- 🧾 ڕۆژانی بێ پارەی خۆم: هۆکاری ئامادەنەبوون دەبینێت، هی کەسی تر نا
reset role;
insert into attendance (worker_id, shift, work_date, team, present, note)
select 21, 'morning', date '2026-11-03', team, false, 'نەهات بێ هەواڵ' from workers where id = 21
on conflict (worker_id, shift, work_date) do update set present = false, note = excluded.note;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000006');                            -- worker 21
select t.check(exists (select 1 from my_unpaid_days('2026-11-01')
                        where day = '2026-11-03' and kind = 'absent' and note = 'نەهات بێ هەواڵ'),
               'the worker sees the unpaid day and why');
select t.check(not exists (select 1 from my_unpaid_days('2026-11-01') m where extract(isodow from m.day) = 5
                    and not exists (select 1 from attendance a where a.worker_id = 21 and a.work_date = m.day + 1 and not a.present)),
               'a Friday is unpaid only after a missed Saturday');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(not exists (select 1 from my_unpaid_days('2026-11-01') where note = 'نەهات بێ هەواڵ'),
               'another worker does not see it');

-- 🔋 باتری: لە دەستپێکردن، لە هەر خاڵێک و کاتی کوژاندنەوەی لۆکەیشن
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 (street)
select t.check(post_events(jsonb_build_array(
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000b1', 'session', 'bbbbbbbb-0000-0000-0000-0000000000b1',
                     'kind', 'start', 'shift', 'morning', 'at', now() - interval '6 minutes', 'lat', 34.63, 'lng', 45.32, 'bat', 81),
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000b2', 'session', 'bbbbbbbb-0000-0000-0000-0000000000b1',
                     'kind', 'track', 'shift', 'morning', 'at', now() - interval '4 minutes', 'lat', 34.631, 'lng', 45.32, 'bat', 64),
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000b3', 'session', 'bbbbbbbb-0000-0000-0000-0000000000b1',
                     'kind', 'gps_off', 'shift', 'morning', 'at', now() - interval '3 minutes', 'bat', 63),
  jsonb_build_object('id', 'aaaaaaaa-0000-0000-0000-0000000000b4', 'session', 'bbbbbbbb-0000-0000-0000-0000000000b1',
                     'kind', 'track', 'shift', 'morning', 'at', now() - interval '2 minutes', 'lat', 34.632, 'lng', 45.32, 'bat', 'x'))) = 4,
  'worker posts battery with the events (a bad value is ignored)');
select t.check((select start_battery from duty_sessions where id = 'bbbbbbbb-0000-0000-0000-0000000000b1') = 81, 'battery at start saved');
select t.check((select battery from gps_events where id = 'aaaaaaaa-0000-0000-0000-0000000000b3') = 63, 'battery when location was turned off');
select t.check((select battery from locations where id = 'aaaaaaaa-0000-0000-0000-0000000000b4') is null, 'bad battery value → empty');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(exists (select 1 from location_gaps() g where g.worker_id = 1 and g.kind = 'gps_off' and g.battery = 63),
               'admin sees: location off with 63% battery — not an empty battery');
select t.check((select last_battery from duty_overview('street') where worker_id = 1) = 64, 'admin sees the last battery sent');
reset role;
update locations set accuracy = 100
 where id = (select id from locations where worker_id = 1 order by recorded_at desc limit 1);
set role authenticated;
select t.check((select last_acc = 100 from duty_overview('street') where worker_id = 1),
               'the live map knows how exact the last position is');

-- 📋 دۆخی ئەمڕۆ و 📞 چاودێرەکەم (کرێکاری 21ی کابیسە، ئەکاونتی 06)
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check((select status = 'absent' and note = 'زوو ڕۆیشتەوە — نەخۆش بوو' from my_today() where shift = 'morning'),
               'the worker sees today: absent, left early');
reset role;
update profiles set phone = '07709990000' where id = '00000000-0000-0000-0000-000000000009';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check((select count(*) from my_supervisors() where phone = '07709990000') = 1, 'the worker can call the compactor supervisor');
select t.check(not exists (select 1 from my_supervisors() where phone = '07500000002'), 'not other teams'' supervisors');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((select count(*) from my_today()) = 2, 'worker 1: one line per shift');

-- 💵 ڕۆژی کار لە لیستی ئامادەبوونەوە: شوبات ٢٠٢٦ (٤ هەینی)؛ ٣ ڕۆژ ئامادە ← ٣ + ٤ = ٧ ڕۆژی کار
-- (کرێکاری جێگیرن: پێش ئەم مانگە دامەزراون)
reset role;
insert into workers (id, team, name, created_at) values (195, 'street', 'کرێکاری تاقیکردنەوەی ڕۆژ', '2025-12-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since) values (195, 'morning', 300000, null);
insert into attendance (worker_id, shift, work_date, team, present) values
  (195, 'morning', '2026-02-02', 'street', true), (195, 'morning', '2026-02-03', 'street', true),
  (195, 'morning', '2026-02-04', 'street', true);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select days_absent = 0 and net = 300000 from month_report('2026-02-01') where worker_id = 195),
               'old way: nothing recorded as absent = full 30 days');
select t.check(set_features('{"pay_by_days": true}') = 'ok', 'admin: work days come from the attendance list');
select t.check((select days_absent = 23 and net = 70000 from month_report('2026-02-01') where worker_id = 195),
               'only 3 present days + 4 Fridays are paid (7 × 10,000)');
select t.check((select work_days = 7 from payroll('2026-02-01') where worker_id = 195), 'payroll shows 7 work days, not 30');

-- 📅 شەممە نەهات ← هەینییەکەی پێشووش بێ پارە (شوبات ٢٠٢٦: هەینی ٦، ١٣؛ شەممە ٧، ١٤)
reset role;
insert into workers (id, team, name, created_at) values (194, 'street', 'کرێکاری شەممە', '2025-12-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since) values (194, 'morning', 300000, null);
insert into attendance (worker_id, shift, work_date, team, present) values
  (194, 'morning', '2026-02-02', 'street', true), (194, 'morning', '2026-02-03', 'street', true),
  (194, 'morning', '2026-02-04', 'street', true),
  (194, 'morning', '2026-02-07', 'street', false),                          -- شەممە نەهات، هەینی ٦ کاری نەکرد
  (194, 'morning', '2026-02-13', 'street', true), (194, 'morning', '2026-02-14', 'street', false);  -- هەینی ١٣ کاری کرد
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select days_absent = 24 and saturday_penalty = 1 and net = 60000 from month_report('2026-02-01') where worker_id = 194),
               'missed Saturday 7 costs Friday 6 too; Friday 13 was worked, so Saturday 14 costs nothing more');
select t.check((select days_absent = 23 and saturday_penalty = 0 from month_report('2026-02-01') where worker_id = 195),
               'no Saturday absence: every Friday is paid');

-- ✏️ داوای چاککردن: چاودێر بە هەڵە هاتووی کردووە ← پێشنیار ← ئەدمین پەسەندی دەکات
reset role;
insert into workers (id, team, name) values (196, 'street', 'کرێکاری چاککردن');
insert into worker_shifts (worker_id, shift, monthly_salary) values (196, 'morning', 300000);
insert into attendance (worker_id, shift, work_date, team, present) values (196, 'morning', iraq_now()::date, 'street', true);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(request_correction(196, 'morning', iraq_now()::date, true, 'هەڵە') = 'same', 'already present: nothing to fix');
select t.check(request_correction(196, 'morning', iraq_now()::date, false, '') = 'invalid', 'a reason is required');
select t.check(request_correction(196, 'morning', iraq_now()::date + 1, false, 'هەڵە') = 'invalid', 'no future days');
select t.check(request_correction(196, 'morning', iraq_now()::date, false, 'بە هەڵە هاتووم کرد') = 'ok', 'supervisor proposes absent');
select t.check(request_correction(196, 'morning', iraq_now()::date, false, 'دووبارە') = 'duplicate', 'one pending per day');
select t.check((select count(*) from corrections_list('pending') where worker_id = 196) = 1, 'supervisor sees own request');
select t.check(review_correction((select max(id) from attendance_corrections), true) = 'forbidden', 'supervisor cannot approve');
select t.check((select present from attendance where worker_id = 196 and work_date = iraq_now()::date), 'unchanged before approval');
select t.as_user('00000000-0000-0000-0000-000000000009');                            -- compactor supervisor
select t.check(request_correction(196, 'morning', iraq_now()::date, false, 'هەڵە') = 'forbidden', 'other team cannot request');
select t.check(not exists (select 1 from corrections_list(null) where worker_id = 196), 'other team does not see it');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check((admin_alerts()->>'requests')::int >= 1, 'counted in admin alerts');
select t.check(review_correction((select max(id) from attendance_corrections), true, 'باشە') = 'ok', 'admin approves');
select t.check((select not present from attendance where worker_id = 196 and work_date = iraq_now()::date), 'attendance is now absent');
select t.check(review_correction((select max(id) from attendance_corrections), false) = 'already', 'no double review');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(request_correction(196, 'morning', iraq_now()::date, true, 'هاتبوو') = 'ok', 'propose present again');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(review_correction((select max(id) from attendance_corrections), false, 'نەخێر') = 'ok', 'admin rejects');
select t.check((select not present from attendance where worker_id = 196 and work_date = iraq_now()::date), 'rejected: stays absent');
select t.check((select status = 'rejected' and review_note = 'نەخێر' from attendance_corrections order by id desc limit 1), 'rejection recorded');

-- 📍 شوێنی چاودێر لەگەڵ ناردن
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(submit_attendance('street', 'morning', '{}', null, 35.27, 45.98, 12) = 'ok', 'submit with location');
select t.check((select lat = 35.27 and lng = 45.98 and accuracy = 12 from submissions
                 where team = 'street' and shift = 'morning' and work_date = iraq_now()::date), 'location is saved');
select t.check(submit_attendance('street', 'morning', '{}', null, 999, 45.98) = 'ok', 'bad location still sends');
select t.check((select lat is null from submissions
                 where team = 'street' and shift = 'morning' and work_date = iraq_now()::date), 'bad location is dropped');

-- 🔔 تۆکنی Firebase بۆ ئەدمین
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_push_token('tok-admin-1-xxxxxxxxxxxxxxxxxxxx', 'android', array['repairs']) = 'ok', 'admin saves push token');
select t.check(save_push_token('tok-admin-1-xxxxxxxxxxxxxxxxxxxx', 'android', array['faces']) = 'ok', 'token update is allowed');
select t.check(t.rows($$select * from push_tokens$$) = -1, 'app cannot read tokens directly');
reset role;
select t.check((select off_groups = array['faces'] from push_tokens where token = 'tok-admin-1-xxxxxxxxxxxxxxxxxxxx'), 'off groups updated');
set role authenticated;
select t.check(save_push_token('', 'android') = 'invalid', 'empty token refused');
select t.check(push_ready() = false, 'server not ready before first run');
select t.check(t.rows($$select admin_alerts_data()$$) = -1, 'app cannot call alerts data');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(save_push_token('tok-sup-xxxxxxxxxxxxxxxxxxxxxxx', 'android') = 'ok', 'supervisor saves a push token (only his own notices reach him)');
select t.check(push_ready() = false, 'supervisor never ready');
select t.as_user('00000000-0000-0000-0000-000000000001');
select delete_push_token('tok-admin-1-xxxxxxxxxxxxxxxxxxxx');
reset role;
select t.check(not exists (select 1 from push_tokens where token = 'tok-admin-1-xxxxxxxxxxxxxxxxxxxx'), 'token deleted on sign out');
set role authenticated;

-- 📥 هاوردەکردنی لیستی مووچەی مانگێک لە Excel (کرێکارەکان پێش ئەو مانگە دامەزراون)
reset role;
insert into workers (id, team, name, phone, job, created_at) values
  (950, 'street', 'ئاراز حسن كريم', '07700000950', 'worker', '2025-12-01'),
  (951, 'street', 'دانا عمر', '07700000951', 'driver', '2025-12-01'),
  (952, 'street', 'هیوا حمە فرج', null, 'worker', '2025-12-01'),
  (953, 'street', 'سالح جلال', null, 'worker', '2025-12-01'),
  (954, 'market', 'سالح جلال', '07700000954', 'worker', '2025-12-01');
insert into worker_shifts (worker_id, shift, monthly_salary, since) values
  (950, 'morning', 300000, null), (951, 'evening', 400000, null), (952, 'morning', 300000, null), (953, 'morning', 300000, null),
  (954, 'evening', 300000, null);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(import_month_payroll('2026-06-01', '[{"name":"x","net":1}]', true)->>'status' = 'forbidden', 'import is admin only');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(name_key('ئاراز حسن كريم') = name_key('اراز حسن کریم'), 'name key ignores Arabic/Kurdish spelling');
select t.check(import_month_payroll('2099-01-01', '[{"name":"x","net":1}]', true)->>'status' = 'future', 'future month refused');
create temp table imp as select import_month_payroll('2026-06-01', $$[
  {"name":"اراز حسن کریم","phone":null,"job":"worker","shift":"morning","net":300000,"monthly_salary":300000,"work_days":30},
  {"name":"دانا عمر ئەحمەد","phone":"7700000951","job":"driver","shift":"evening","net":250000,"monthly_salary":400000,"work_days":19,"notes":"x"},
  {"name":"هیوا حمه فرج  محمد","job":"worker","shift":"morning","net":100000},
  {"name":"سالح جلال","phone":"07700000954","job":"worker","shift":"evening","net":10},
  {"name":"سالح جلال","job":"worker","shift":"morning","net":20},
  {"name":"کەسێکی نەناسراو","job":"staff","shift":"morning","payroll_group":"شارەوانی","net":5},
  {"name":"مەریوان کەریم","phone":"07700000950","job":"worker","shift":"morning","net":6},
  {"name":"ئاراز حسن كريم","job":"worker","shift":"morning","net":7},
  {"name":"دانا بورهان","phone":"07700000951","job":"driver","shift":"morning","net":8}
]$$::jsonb) as r;
select t.check((select r->>'status' = 'checked' from imp), 'check only (nothing saved)');
select t.check(not month_closed('2026-06-01'), 'month not closed by a check');
select t.check((select array_agg((m->>'worker_id')::int order by (m->>'i')::int) from imp, jsonb_array_elements(r->'matches') m)
               = array[950, 951, 952, 954, 953, null, null, 950, 951]::int[],
               'matched by name, first names, phone; duplicates by phone and shift; a wrong phone does not bring someone else');
select t.check((select array_agg(m->>'by' order by (m->>'i')::int) from imp, jsonb_array_elements(r->'matches') m)
               = array['name', 'partial', 'partial', 'name', 'name', null, null, 'name', 'phone'], 'match reasons');
-- 🔍 بەراورد لەگەڵ ژمێردنی سیستەم
select t.check((select r->'compare' is not null and (r->'compare'->>'system_rows')::int > 0 from imp), 'check returns a comparison');
select t.check((select (c->>'file_net')::numeric = 300007 and (c->>'system_net')::numeric is not null and (c->>'i')::int = 1
                  from imp, jsonb_array_elements(r->'compare'->'rows') c where (c->>'worker_id')::int = 950 and c->>'shift' = 'morning'),
               'same person twice in a shift is summed and compared with the system');
select t.check((select count(*) = 0 from imp, jsonb_array_elements(r->'compare'->'rows') c
                 where c->>'file_net' is not null and c->>'file_net' = c->>'system_net' and c->>'file_days' = c->>'system_days'),
               'equal rows are not listed');
select t.check((select count(*) > 0 from imp, jsonb_array_elements(r->'compare'->'rows') c where c->>'file_net' is null),
               'people only in the system are listed');
select t.check(name_skel('رێباز بورهان عبدالقادر') = name_skel('ریباز برهان عبدالقادر') and name_key('ئوسامە') = name_key('أوسامة'),
               'spelling variants: vowels, hamza');
select t.check(import_month_payroll('2026-06-01', (select jsonb_agg(x) from jsonb_array_elements('[
  {"name":"اراز حسن کریم","job":"worker","shift":"morning","net":300000,"monthly_salary":300000,"work_days":30},
  {"name":"دانا عمر ئەحمەد","phone":"7700000951","job":"driver","shift":"evening","net":250000,"monthly_salary":400000,"work_days":19},
  {"name":"کەسێکی نەناسراو","job":"staff","shift":"morning","payroll_group":"شارەوانی","net":5}]') x), true)->>'status' = 'ok', 'import saved');
select t.check(month_closed('2026-06-01'), 'imported month is closed');
select t.check(coalesce(import_month_payroll('2026-06-01', '[{"name":"x","net":1}]', true)->'compare', 'null') = 'null'::jsonb, 'no comparison when saving');
select t.check((select count(*) = 3 and sum(net) = 550005 from payroll('2026-06-01')), 'payroll shows the imported list');
select t.check((select days_absent = 11 and work_days = 19 and team = 'street' and phone = '7700000951'
                  from payroll('2026-06-01') where worker_id = 951), 'imported row: days and team');
select t.check((select worker_id = 0 and payroll_group = 'شارەوانی' from payroll('2026-06-01') where name = 'کەسێکی نەناسراو'),
               'unmatched person is kept (no worker)');
select t.check(import_month_payroll('2026-06-01', '[{"name":"x","net":1}]', true)->>'status' = 'already', 'closed month needs replace');
select t.check(import_month_payroll('2026-06-01', '[{"name":"x","net":7}]', true, true)->>'status' = 'ok', 'replace works');
select t.check((select sum(net) = 7 from payroll('2026-06-01')), 'replaced');
select t.check((select count(*) from workers where id between 950 and 954) = 5 and (select count(*) from workers where name = 'x') = 0,
               'no workers added');
select t.check(t.rows($$select _import_payroll('2026-05-01', '[]', true, true, 'x')$$) = -1, 'internal function is not callable');

-- 💰 مێژووی مووچەی کرێکارێک
select t.check(import_month_payroll((date_trunc('month', iraq_now()) - interval '2 months')::date,
  '[{"name":"اراز حسن کریم","job":"worker","shift":"morning","net":123,"work_days":28,"notes":"n"}]', true)->>'status' = 'ok',
  'closed month for history');
select t.check((select count(*) = 1 from worker_pay_history(950, 12) h
                 where h.closed and h.net = 123 and h.work_days = 28 and h.shift = 'morning'
                   and h.month = (date_trunc('month', iraq_now()) - interval '2 months')::date),
               'history shows the closed month from the saved list');
select t.check((select count(*) > 0 from attendance a join worker_pay_history(a.worker_id, 1) h on not h.closed
                 where a.work_date >= date_trunc('month', iraq_now())::date),
               'history shows the open month from the live calculation');
select t.check((select count(*) = 0 from worker_pay_history(950, 0) h where h.month < date_trunc('month', iraq_now())::date),
               'months are limited');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from worker_pay_history(950, 12)) = 0, 'history is admin only');
select t.as_user('00000000-0000-0000-0000-000000000001');

-- 📊 کورتەی هەفتانە
create temp table wk as select weekly_report() as r;
select t.check((select (r->>'to')::date = iraq_now()::date and (r->>'from')::date = iraq_now()::date - 6 from wk), 'week is the last 7 days');
-- بێ مۆڵەت، بێ غیابی هەینی/پشوو و بێ شەفتی «بێ داتا»
select t.check(t.sys($$select (weekly_report_data()->>'present')::int + (weekly_report_data()->>'absent')::int
                  = (select count(*) from attendance_counted(iraq_now()::date - 6, iraq_now()::date) where not nodata and not excused)$$),
               'week counts attendance');
select t.check((select jsonb_array_length(r->'top_absent') <= 5 from wk), 'top absent limited to 5');
select t.check((select (r->>'absent')::int = 0 or jsonb_array_length(r->'top_absent') > 0 from wk), 'top absent listed');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(weekly_report() is null, 'weekly report is admin only');
select t.check(t.rows($$select weekly_report_data()$$) = -1, 'app cannot call weekly data');
select t.as_user('00000000-0000-0000-0000-000000000001');

-- 🗺️ ناوچەی کاری تیم
select t.check(point_in_area('[[0,0],[0,1],[1,1],[1,0]]', 0.5, 0.5) and not point_in_area('[[0,0],[0,1],[1,1],[1,0]]', 1.5, 0.5),
               'point in area');
select t.check(save_team_area('street', '[[34.60,45.30],[34.60,45.31]]') = 'invalid', 'area needs 3 points');
select t.check(save_team_area('nope', '[[34.60,45.30],[34.60,45.31],[34.61,45.31]]') = 'invalid', 'unknown team');
select t.check(save_team_area('street', '[[34.60,45.30],[34.60,45.32],[34.62,45.32],[34.62,45.30]]') = 'ok', 'area saved');
select t.check((select jsonb_array_length(team_areas_list()) = 1), 'areas listed');
reset role;
create temp table ob as select outside_now_count() as n;   -- کرێکارانی تری تاقیکردنەوە
grant select on ob to authenticated;
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
values ('00000000-0000-0000-0000-00000000a950', 950, 'morning', iraq_now()::date, now() - interval '1 hour');
insert into locations (id, session_id, worker_id, recorded_at, lat, lng, accuracy) values
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000a950', 950, now() - interval '50 minutes', 34.61, 45.31, 10),
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000a950', 950, now() - interval '30 minutes', 34.70, 45.31, 500),
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000a950', 950, now() - interval '5 minutes', 34.65, 45.31, 15);
set role authenticated;
select t.check((select out_points = 1 and total_points = 2 and now_outside and team = 'street' and name = 'ئاراز حسن كريم'
                  from outside_area() where worker_id = 950), 'worker outside the team area (inaccurate point ignored)');
reset role;
select t.check(outside_now_count() = (select n from ob), 'a single point outside is not an alert yet (GPS jitter)');
insert into locations (id, session_id, worker_id, recorded_at, lat, lng, accuracy) values
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000a950', 950, now() - interval '4 minutes', 34.66, 45.31, 15),
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000a950', 950, now() - interval '3 minutes', 34.67, 45.31, 15);
select t.check(outside_now_count() = (select n + 1 from ob), 'three latest points outside: alert');
set role authenticated;
select t.check((admin_alerts()->>'outside')::int = (select n + 1 from ob), 'outside counted in alerts');
reset role;
insert into locations (id, session_id, worker_id, recorded_at, lat, lng, accuracy) values
  (gen_random_uuid(), '00000000-0000-0000-0000-00000000a950', 950, now() - interval '1 minute', 34.605, 45.305, 15);
set role authenticated;
select t.check((select not now_outside and out_points = 3 from outside_area() where worker_id = 950), 'back inside: not outside now');
reset role;
select t.check(outside_now_count() = (select n from ob), 'back inside: no alert');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(save_team_area('street', '[]') = 'forbidden' and team_areas_list() is null
               and (select count(*) from outside_area()) = 0, 'areas are admin only');
select t.check(t.rows($$select * from team_areas$$) = -1, 'area table not readable directly');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_team_area('street', '[]') = 'ok', 'area delete ok');
select t.check(jsonb_array_length(team_areas_list()) = 0, 'area deleted');

-- 🔳 چوونەژوورەوە بە QR
select t.check(admin_login_qr(array[301::bigint]) is not null, 'admin makes a qr');
create temp table qr1 as select x->>'qr' as qr, (x->>'worker_id')::bigint as wid from jsonb_array_elements(admin_login_qr(array[301::bigint, 302, 303])) x;
select t.check((select count(*) from qr1) = 2 and (select bool_and(qr ~ '^KWA1:[A-Za-z0-9_-]{32}$') from qr1),
               'qr only for worker accounts (no account → skipped)');
create temp table cards as select x from jsonb_array_elements(admin_new_cards(p_worker => 301)) x;
select t.check((select x->>'password' ~ '^\d{6}$' and x->>'qr' like 'KWA1:%' and x->>'phone' = '07501112233' from cards),
               'new card: password and qr');
select t.check((admin_worker_account(301)->>'qr_at') is not null, 'profile shows the qr date');
reset role;
select t.check((select encrypted_password = extensions.crypt((select x->>'password' from cards), encrypted_password)
                  from auth.users where email = '07501112233@kalar-waste.app'), 'new card password works');
create temp table qh as select encode(extensions.digest(substr((select x->>'qr' from cards), 6), 'sha256'), 'hex') as h,
  (select bool_and(encode(extensions.digest(substr(qr, 6), 'sha256'), 'hex') not in (select token_hash from login_qr)) from qr1
    where wid = 301) as old_gone;
grant select on qh to service_role;
grant usage on schema t to service_role;
grant execute on all functions in schema t to service_role;
select t.check((select old_gone from qh), 'old qr replaced by the new card');
set role service_role;
select t.check((select email from qr_login_lookup((select h from qh))) = '07501112233@kalar-waste.app', 'qr finds the worker');
reset role;
update workers set active = false where id = 301;
set role service_role;
select t.check((select count(*) from qr_login_lookup((select h from qh))) = 0, 'inactive worker cannot log in with qr');
reset role;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) = 1 and bool_and(x->>'password' ~ '^\d{6}$' and x->'qr' = 'null'::jsonb)
                  from jsonb_array_elements(admin_new_cards(p_worker => 301)) x),
               'inactive worker: new password still works from the profile, but no qr');
reset role;
update workers set active = true where id = 301;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(jsonb_array_length(admin_new_cards(p_team => 'market')) >= 1, 'cards for a whole team');
select t.check(admin_revoke_login_qr(301) = 'ok', 'qr revoke ok');
select t.check((admin_worker_account(301)->>'qr_at') is null, 'qr revoked');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(admin_new_cards(p_worker => 301) is null and admin_login_qr(array[301::bigint]) is null
               and admin_revoke_login_qr(301) = 'forbidden', 'qr cards are admin only');
select t.check(t.rows($$select * from login_qr$$) = -1, 'qr table not readable');
select t.check(t.rows($$select * from qr_login_lookup('x')$$) = -1, 'app cannot look up qr');
select t.as_user('00000000-0000-0000-0000-000000000001');

-- 👪 بەڵگەنامەی خێزان
reset role;
insert into worker_documents (worker_id, title, path, relation, person) values (301, 'کارتی نیشتمانی - پێشەوە', '301/a.jpg', 'child', 'سارا');
select t.check(t.err($$insert into worker_documents (worker_id, title, path, relation, person) values (301, 'x', '301/b.jpg', 'spouse', ' ')$$) is not null,
               'family document needs a name');
select t.check(t.err($$insert into worker_documents (worker_id, title, path, relation) values (301, 'x', '301/b.jpg', 'cousin')$$) is not null,
               'unknown relation rejected');
select t.check((select relation = '' and person = '' from worker_documents where worker_id = 301 and path <> '301/a.jpg' limit 1) is not false,
               'old documents belong to the worker');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');

-- 🧰 جل و ئامێر، بەسەرچوونی بەڵگەنامە، مۆڵەت، ڕاپۆرتی چاودێران
insert into worker_equipment (worker_id, item, qty, created_by) values (301, 'جلی کار', 2, 'ئەدمین');
select t.check((select count(*) from worker_equipment where worker_id = 301) = 1, 'admin records equipment');
select t.check(t.err($$insert into worker_equipment (worker_id, item, given_on, returned_on) values (301, 'گسک', '2026-02-02', '2026-01-01')$$) is not null,
               'return date cannot be before the given date');
reset role;
insert into worker_documents (worker_id, title, path, expires_on)
values (301, 'مۆڵەتی شۆفێری - پێشەوە', '301/lic.jpg', iraq_now()::date + 10),
       (301, 'مۆڵەتی شۆفێری - پشتەوە', '301/lic2.jpg', iraq_now()::date + 10),
       (301, 'بڕوانامە', '301/cert.jpg', iraq_now()::date + 200);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from expiring_documents() where worker_id = 301) = 2
               and (select bool_and(days_left = 10) from expiring_documents() where worker_id = 301), 'document expiring in 10 days listed');
select t.check((select count(*) from expiring_documents(365) where worker_id = 301) = 3, 'longer window shows more');
select t.check((admin_alerts()->>'expiring')::int = 1, 'expiring counted in alerts (both sides of a card count once)');
select t.check(not exists (select 1 from supervisor_report() where expected <> on_time + late + missing),
               'supervisor report adds up');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(t.rows($$select * from worker_equipment$$) <= 0, 'others cannot read equipment');
select t.check((select count(*) from expiring_documents()) = 0 and (select count(*) from supervisor_report()) = 0,
               'expiry list and supervisor report are admin only');
select t.as_user('00000000-0000-0000-0000-000000000001');


-- 📊 attendance_coverage: تەنها ئەدمین
select t.check((select coalesce(sum(records), 0) from attendance_coverage('2000-01-01', '2100-01-01'))
               = (select count(*) from attendance), 'coverage counts all attendance for admin');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from attendance_coverage('2000-01-01', '2100-01-01')) = 0, 'coverage is admin only');
select t.as_user('00000000-0000-0000-0000-000000000001');


-- ── 📦 مەخزەن ──────────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- چاودێر، هێشتا بەرپرس نییە
select t.check(not is_store_keeper() and (select count(*) from store_stock()) = 0, 'a plain supervisor has no store access');
select t.check(store_receive((select id from store_items where name = 'گسک'), 10) = 'forbidden', '…and cannot receive');
select t.check(set_store_keeper('00000000-0000-0000-0000-000000000002', true) = 'forbidden', 'only admin assigns keepers');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_store_keeper('00000000-0000-0000-0000-000000000001', true) = 'not_found', 'admins are not keepers');
-- ستاف/کرێکار (ڕۆڵی worker) دەتوانێت بەرپرسی مەخزەن بێت
select t.check(set_store_keeper('00000000-0000-0000-0000-000000000006', true) = 'ok', 'a worker-role account (staff) can be keeper');
select t.check(exists (select 1 from store_keepers() k where k.id = '00000000-0000-0000-0000-000000000006' and k.store_keeper),
               'keeper list shows the staff keeper');
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(is_store_keeper() and (select count(*) from store_stock()) > 0, 'staff keeper reaches the store');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_store_keeper('00000000-0000-0000-0000-000000000006', false) = 'ok', 'keeper turned off');
select t.as_user('00000000-0000-0000-0000-000000000006');
select t.check(not is_store_keeper(), 'no longer keeper');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_store_keeper('00000000-0000-0000-0000-000000000002', true) = 'ok', 'admin makes a supervisor the store keeper');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from store_stock()) = 7, 'seeded items: fuel + 6 items');
select t.check(store_receive((select id from store_items where name = 'گسک'), 10, 50000, 'کڕین') = 'ok', 'keeper receives brooms');
select t.check(store_receive((select id from store_items where kind = 'fuel'), 500) = 'ok', 'keeper receives fuel');
select t.check(store_receive((select id from store_items where name = 'گسک'), -3) = 'invalid', 'negative receive rejected');
reset role; update profiles set role = 'worker', worker_id = 1 where id = '00000000-0000-0000-0000-000000000005'; set role authenticated;
select t.check((store_issue((select id from store_items where name = 'گسک'), 3, 1, null, '', p_scanned => false))->>'status' = 'ok', 'keeper gives 3 brooms to worker 1 (picked by name)');
select t.check((select scanned from store_moves where kind = 'out' order by id desc limit 1) = false, 'name pick recorded as not scanned');
select t.check((select scanned from store_history(p_worker => 1, p_limit => 1)) = false, 'history shows not scanned');
-- پشتڕاستکردنەوەی وەرگرتن
select t.check((select confirm_worker = 1 and confirm_status = 'pending' from store_moves where kind = 'out' order by id desc limit 1),
               'give waits for the worker''s confirmation');
reset role;
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000000005'
                         and key = 'rc-s-' || (select max(id) from store_moves where kind = 'out')),
               'the worker is notified');
set role authenticated;
select t.check(confirm_receipt('store', (select max(id) from store_moves where kind = 'out'), true) = 'forbidden',
               'keeper cannot confirm for a worker who has the app');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((select status = 'pending' and mine from my_receipts() where src = 'store' limit 1), 'worker sees it to confirm');
select t.check(confirm_receipt('store', (select id from my_receipts() where src = 'store' order by at desc limit 1), false, 'نەمگرتووە') = 'ok',
               'worker says not received');
select t.check(confirm_receipt('store', (select id from my_receipts() where src = 'store' order by at desc limit 1), true) = 'done', '…cannot flip back');
reset role;
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000000001'
                         and key = 'rc-no-store-' || (select max(id) from store_moves where kind = 'out')),
               'admin is alerted about the denial');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from receipt_denials()) = 1, 'admin sees the denial list');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select confirm from store_history(p_worker => 1, p_limit => 1)) = 'no', 'history shows the denial');
select t.check(receipt_state('pending', now() - interval '3 days') = 'auto', 'unanswered after 48h counts as received');
select t.check((select on_hand from store_stock() where name = 'گسک') = 7, 'brooms on hand 10 - 3 = 7');
select t.check((store_issue((select id from store_items where name = 'گسک'), 8, 1, null, ''))->>'status' = 'short', 'cannot give more than on hand');
select t.check((store_issue((select id from store_items where name = 'گسک'), 1.5, 1, null, ''))->>'status' = 'whole', 'items given to a worker are whole');
select t.check((store_issue((select id from store_items where name = 'گسک'), 1, 1, 1, ''))->>'status' = 'invalid', 'worker or vehicle, not both');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select qty from worker_equipment where worker_id = 1 and item = 'گسک' order by id desc limit 1) = 3,
               'the brooms are on the worker''s equipment list');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(store_return((select id from store_moves where kind = 'out' and worker_id = 1 order by id desc limit 1)) = 'ok', 'items come back');
select t.check(store_return((select id from store_moves where kind = 'out' and worker_id = 1 order by id desc limit 1)) = 'duplicate', '…only once');
select t.check((select on_hand from store_stock() where name = 'گسک') = 10, 'returned brooms are back in stock');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select returned_on is not null from worker_equipment where worker_id = 1 and item = 'گسک' order by id desc limit 1),
               'returned on the worker''s list too');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((store_lookup('KW-00001'))->>'name' = 'ئەحمەد' and (store_lookup('kw:1'))->>'type' = 'worker', 'badge QR finds the worker');
select t.check((store_lookup('KV:1'))->>'type' = 'vehicle', 'sticker QR finds the vehicle');
select t.check((select count(*) from store_people('ئەحم')) >= 1 and (select count(*) from store_people('1')) = 0, 'search by name (2+ letters)');
select t.check((store_lookup('KWX-1'))->>'status' = 'unknown' and (store_lookup('KW:99999'))->>'status' = 'not_found', 'unknown codes');
select t.check((select (r->>'status') = 'ok' and (r->>'expected')::numeric = 10 and (r->>'diff')::numeric = -1
                  from (select store_adjust((select id from store_items where name = 'گسک'), 9) r) x), 'the keeper counts the stock: 1 missing');
select t.check((select counted = 9 and expected = 10 and diff = -1 from store_counts() limit 1), 'the count is in the count history');
select t.check((store_adjust((select id from store_items where name = 'گسک'), 9))->>'status' = 'same', 'counting again: no difference');

-- کیلۆمەتر: یەک جار دەنووسرێت، پاشان لە ڕێڕەوی شۆفێرەکەوە زیاد دەکرێت
select t.check(set_vehicle_odometer(1, 120000) = 'ok', 'keeper sets the odometer once');
reset role;
update vehicles set odometer_base_at = now() - interval '3 hours' where id = 1;     -- تاقیکردنەوە لە یەک transaction ـدایە
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
values ('00000000-0000-0000-0000-0000000000f1', (select driver_id from vehicles where id = 1), 'morning',
        (now() at time zone 'Asia/Baghdad')::date, now() - interval '2 hours');
insert into track_points (session_id, worker_id, at, lat, lng, acc)
select '00000000-0000-0000-0000-0000000000f1', (select driver_id from vehicles where id = 1), now() - make_interval(mins => 60 - g), 34.60 + g * 0.009, 45.30, 10
  from generate_series(0, 10) g;                                                     -- ~١٠ × ١کم
insert into track_points (session_id, worker_id, at, lat, lng, acc)                  -- لەرزینی GPS و خاڵی ناڕوون
values ('00000000-0000-0000-0000-0000000000f1', (select driver_id from vehicles where id = 1), now() - interval '5 min', 34.69001, 45.30, 10),
       ('00000000-0000-0000-0000-0000000000f1', (select driver_id from vehicles where id = 1), now() - interval '4 min', 35.5, 45.30, 400);
select public.vehicle_km_refresh();
set role authenticated;
select t.check((select odometer from store_vehicles() where id = 1) = 120010, 'odometer grows by the driven km (jitter and bad points ignored)');
select t.check((store_issue((select id from store_items where kind = 'fuel'), 80, null, 1, ''))->>'odometer' = '120010',
               'fuel is recorded with the current km');
select t.check((select scanned from store_moves where kind = 'out' order by id desc limit 1) is null, 'old callers: scanned unknown');
select t.check((select fuel_month from store_vehicles() where id = 1) = 80 and (select on_hand from store_stock() where kind = 'fuel') = 420,
               'fuel this month and fuel left');
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check((select count(*) from store_history()) = 0 and t.rows($$select * from store_moves$$) <= 0, 'other supervisors see nothing');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((store_adjust((select id from store_items where name = 'گسک'), 8, 'ژماردن'))->>'status' = 'ok', 'admin corrects the count');
select t.check((select on_hand from store_stock() where name = 'گسک') = 8, '…and stock follows the count');
-- 📦 کارمەند کەرەستەکانی خۆی و ئاگاداریی دان/گەڕانەوە دەبینێت
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1
select t.check((select count(*) from my_equipment() where item = 'گسک' and qty = 3 and returned_on is not null) = 1,
               'worker sees the brooms (returned) on his own list');
select t.check(exists (select 1 from my_notices() where kind = 'item' and title = 'گسک × 3 دانە')
               and exists (select 1 from my_notices() where kind = 'item_return'), 'given and returned items are notices');
select t.check(save_push_token(repeat('w', 40)) = 'ok', 'a worker can register for push');
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check((select count(*) from my_equipment()) = 0, 'others see nothing of it');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(not has_function_privilege('authenticated', 'public.worker_item_pushes(timestamptz)', 'execute'),
               'item pushes are for the server only');
-- هەر فەنکشنێک کە push-alerts بانگی دەکات دەبێت service_role بتوانێت بیخوێنێتەوە
select t.check(has_function_privilege('service_role', f, 'execute'), 'push-alerts may call ' || f)
  from unnest(array['public.admin_alerts_data()', 'public.weekly_report_data(date)',
                    'public.monthly_report_data(date)', 'public.workshop_alerts_data()',
                    'public.worker_item_pushes(timestamptz)', 'public.push_outbox_take()']) f;
reset role;
select t.check((select count(*) from worker_item_pushes(now() - interval '1 hour')
                 where user_id = '00000000-0000-0000-0000-000000000005' and title = 'کەرەستەت پێدرا') = 1,
               'the server finds the new item for worker 1''s account');
set role authenticated;

-- 📊 ڕاپۆرتی مەخزەن
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table rep as select store_report(iraq_now()::date - 30, iraq_now()::date) r;
select t.check((select r->>'status' = 'ok' and r->>'bucket' = 'day' and (r->'totals'->>'fuel')::numeric = 80
                       and (r->'totals'->>'returned')::numeric = 3 from rep), 'store report: totals for the month');
select t.check((select (w->>'qty')::numeric = 3 and (w->>'value')::numeric = 15000
                       and (w->'items'->0->>'returned')::numeric = 3
                  from rep, jsonb_array_elements(r->'workers') w where (w->>'id')::bigint = 1), 'who took what, with price and returns');
select t.check((select (v->>'fuel')::numeric = 80 from rep, jsonb_array_elements(r->'vehicles') v where (v->>'id')::bigint = 1),
               'fuel per vehicle');
select t.check((select (d->>'fuel')::numeric = 80 from rep, jsonb_array_elements(r->'drivers') d
                 where (d->>'id')::bigint = (select driver_id from vehicles where id = 1)), 'fuel per driver');
select t.check((select sum((x->>'qty')::numeric) from rep, jsonb_array_elements(r->'series') x) = 83, 'series adds up');
select t.check((select store_report(iraq_now()::date - 365, iraq_now()::date)->>'bucket') = 'month', 'a year is shown by month');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((select store_report(iraq_now()::date - 30, iraq_now()::date)->>'status') = 'forbidden', 'workers cannot see the report');
-- 🔁 گۆڕینەوە: دوایین جار + کۆنی شکاو داخراو، تازە درا
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((store_issue((select id from store_items where name = 'گسک'), 1, 1, null, ''))->>'status' = 'ok', 'give a broom');
select t.check((select state = 'open' and days = 0 from store_last_given((select id from store_items where name = 'گسک'), 1) limit 1),
               'the keeper sees the last broom is still with him');
create temp table oldb as select id from store_last_given((select id from store_items where name = 'گسک'), 1) limit 1;
select t.check((store_issue((select id from store_items where name = 'گسک'), 1, 1, null, '', (select id from oldb), 'nope'))->>'status' = 'invalid',
               'a reason is needed');
select t.check((store_issue((select id from store_items where name = 'گسک'), 1, 2, null, '', (select id from oldb), 'broken'))->>'status' = 'not_found',
               'cannot replace someone else''s item');
select t.check((store_issue((select id from store_items where name = 'گسک'), 1, 1, null, '', (select id from oldb), 'broken'))->>'replaced' = 'true',
               'broken broom swapped for a new one');
select t.check((select on_hand from store_stock() where name = 'گسک') = 6, 'the broken one does not go back to stock');
select t.check((select closed_reason = 'broken' from store_moves where id = (select id from oldb)), 'the old one is closed as broken');
select t.check(store_return((select id from oldb)) = 'closed', 'a broken one cannot be returned');
select t.check((store_issue((select id from store_items where name = 'گسک'), 1, 1, null, '', (select id from oldb), 'lost'))->>'status' = 'closed',
               'cannot replace twice');
select t.check((select array_agg(state order by at desc) from store_last_given((select id from store_items where name = 'گسک'), 1))[1:2]
               = array['open', 'broken'], 'history: new one open, old one broken');
select t.check((select closed from store_history(p_worker => 1) where id = (select id from oldb)) = 'broken', 'history shows why');
select t.check((select (r->'totals'->>'replaced')::int from (select store_report(iraq_now()::date - 30, iraq_now()::date) r) x) = 1,
               'the report counts the swap');
select t.check((store_adjust((select id from store_items where name = 'گسک'), 8, 'ژماردن'))->>'status' = 'ok', '(reset the count)');

-- ── 🔧 وەرشە ──────────────────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000003');                            -- چاودێرێکی ئاسایی
select t.check(not is_workshop() and (select count(*) from workshop_vehicles()) = 0, 'a plain supervisor has no workshop access');
select t.check((workshop_save(1, 'repair', 'گۆڕینی فلتەر'))->>'status' = 'forbidden', '…and cannot record repairs');
select t.check(set_workshop('00000000-0000-0000-0000-000000000003', true) = 'forbidden', 'only admin assigns workshop staff');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_workshop('00000000-0000-0000-0000-000000000003', true) = 'ok', 'admin makes a supervisor workshop staff');
select t.check((select workshop from workshop_staff() where id = '00000000-0000-0000-0000-000000000003'), 'listed as workshop staff');
insert into vehicle_repairs (vehicle_id, description) values (1, 'برێک دەنگ دەدات');           -- کێشەیەکی ڕاپۆرتکراو
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check((select open_count from workshop_vehicles() where id = 1) = 1, 'the reported problem shows as open');
select t.check((workshop_save(1, 'oil', 'گۆڕینی زەیت و فلتەر',
                 '[{"name":"زەیتی بزوێنەر","qty":12,"price":9000},{"name":"فلتەری زەیت","qty":1,"price":15000}]'::jsonb,
                 25000, 'وەرشەی ئازاد', 'R-1001', null, null, 130000, p_scanned => true))->>'cost' = '148000',
               'oil change: 12×9000 + 15000 + 25000 labour = 148000');
select t.check((select odometer = 120010 and next_km = 130000 and receipt_no = 'R-1001' and status = 'done'
                  from workshop_history(1) where kind = 'oil'), 'km taken from the vehicle, next oil change kept');
select t.check((select jsonb_array_length(parts) from workshop_history(1) where kind = 'oil') = 2, 'parts listed');
select t.check((select scanned from workshop_history(1) where kind = 'oil') = true, 'scanned vehicle recorded');
select t.check((select oil_next_km from workshop_vehicles() where id = 1) = 130000, 'next oil change on the vehicle card');
select t.check((workshop_save(1, 'repair', 'گۆڕینی پاتی برێک', '[{"name":"پاتی برێک","qty":4,"price":20000}]'::jsonb, 30000,
                 p_repair => (select id from workshop_history(1) where status = 'open')))->>'status' = 'ok',
               'the reported problem is closed by a repair');
select t.check((select scanned from vehicle_repairs where description = 'برێک دەنگ دەدات') is null, 'old callers: scanned unknown');
select t.check((select problem = 'برێک دەنگ دەدات' and work = 'گۆڕینی پاتی برێک' and cost = 110000
                  from workshop_history(1) where work = 'گۆڕینی پاتی برێک'), 'problem and work both kept; 80000 + 30000');
select t.check((select open_count = 0 and count_year = 3 and cost_year = 283000 from workshop_vehicles() where id = 1),
               'nothing open; 3 repairs (with the earlier tyre), 283000 this year');
select t.check((select total from workshop_summary('2000-01-01', '2100-01-01') where vehicle_id = 1) = 283000, 'summary per vehicle');
select t.check((select count(*) from workshop_part_names()) = 3, 'part names for suggestions');
select t.check((workshop_save(1, 'repair', 'x'))->>'status' = 'invalid'
               and (workshop_save(1, 'magic', 'گۆڕین'))->>'status' = 'invalid'
               and (workshop_save(1, 'repair', 'گۆڕین', '[{"name":"","qty":1}]'::jsonb))->>'status' = 'invalid'
               and (workshop_save(1, 'repair', 'گۆڕین', '[{"name":"x","qty":0}]'::jsonb))->>'status' = 'invalid'
               and (workshop_save(1, 'repair', 'گۆڕین', p_photo => '2/a.jpg'))->>'status' = 'invalid'
               and (workshop_save(1, 'repair', 'گۆڕین', p_date => current_date + 5))->>'status' = 'invalid'
               and (workshop_save(99999, 'repair', 'گۆڕین'))->>'status' = 'not_found', 'bad input rejected');
select t.check(workshop_delete((select id from workshop_history(1) where work = 'گۆڕینی پاتی برێک')) = 'not_found',
               'cannot delete a record someone else created');
select t.check(workshop_delete((select id from workshop_history(1) where kind = 'oil')) = 'ok', 'the author can delete their own record');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from workshop_history()) = 0 and t.rows($$select * from vehicle_repair_parts$$) <= 0,
               'other supervisors see no workshop records');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from workshop_history()) = 2, 'admin sees the workshop records');
select t.check(workshop_delete((select id from workshop_history(1) where work = 'گۆڕینی پاتی برێک')) = 'ok', 'admin deletes any record');
select t.check((select count(*) from workshop_history(1)) = 1 and (select count(*) from workshop_part_names()) = 0,
               '…with its parts');

-- ── 🔗 وەرشە و مەخزەن، نرخی گاز، ئاگادارکردنەوە، هەڵەکانی ئەپ ──
select t.as_user('00000000-0000-0000-0000-000000000003');                            -- وەرشە، نەک مەخزەن
select t.check((select avg_price = 5000 and on_hand = 8 from workshop_store_items() where name = 'گسک'),
               'workshop sees store items with their average price (50000 / 10)');
select t.check((workshop_save(1, 'other', 'گسکی ناو ئۆتۆمبێل',
                 jsonb_build_array(jsonb_build_object('name', 'گسک', 'qty', 2, 'price', 5000,
                                                      'item', (select id from workshop_store_items() where name = 'گسک')))))->>'status' = 'ok',
               'a part taken from the store');
select t.check((workshop_save(1, 'other', 'زۆر',
                 jsonb_build_array(jsonb_build_object('name', 'گسک', 'qty', 4, 'item', (select id from workshop_store_items() where name = 'گسک')),
                                   jsonb_build_object('name', 'گسک', 'qty', 3, 'item', (select id from workshop_store_items() where name = 'گسک')))))->>'status' = 'short',
               'two rows of the same item cannot exceed what is left (6)');
select t.check((select (parts->0->>'store')::boolean from workshop_history(1) where work = 'گسکی ناو ئۆتۆمبێل'), 'the part is marked as from the store');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select on_hand from store_stock() where name = 'گسک') = 6, 'store goes down by 2');
select t.check((select count(*) from store_history(p_vehicle => 1) where item = 'گسک') = 1, 'the store history shows it went to the vehicle');
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check(workshop_delete((select id from workshop_history(1) where work = 'گسکی ناو ئۆتۆمبێل')) = 'ok', 'delete the repair');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select on_hand from store_stock() where name = 'گسک') = 8, '…and the parts go back to the store');

select t.check(store_receive((select id from store_items where kind = 'fuel'), 100, 100000) = 'ok', 'priced fuel arrives');
select t.check((select avg_price from store_stock() where kind = 'fuel') = 1000, 'fuel price per litre from priced deliveries');
select t.check((select fuel_month = 80 and fuel_cost_month = 80000 from workshop_vehicles() where id = 1), 'vehicle fuel: 80 L × 1000 = 80000');
select t.check((select km_month from workshop_vehicles() where id = 1) = (select coalesce(sum(km),0) from vehicle_km where vehicle_id = 1 and day >= date_trunc('month', iraq_now())::date), 'km this month');
select t.check((select fuel_cost from workshop_summary('2000-01-01', '2100-01-01') where vehicle_id = 1) = 80000, 'fuel cost in the report');

select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check(save_push_token(repeat('w', 40)) = 'ok', 'workshop staff can receive notifications');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(save_push_token(repeat('k', 40)) = 'ok', 'other supervisors register too (push-alerts sends them only their own item notices)');
reset role;
select t.check(workshop_alerts_data() ? 'open' and workshop_alerts_data() ? 'oil', 'workshop alert data');
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000006');
select log_app_error('Null check operator', 'at x.dart:1', 'android', '1.0.0');
select log_app_error('Null check operator', 'at x.dart:1', 'android', '1.0.0');
select log_app_error('', null);
select t.check(t.rows($$select * from app_errors$$) <= 0 and (select count(*) from app_errors_list()) = 0, 'workers cannot read errors');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from app_errors_list()) = 1 and (select count from app_errors_list() limit 1) = 2,
               'same error counted, not repeated; empty ignored');
select t.check(app_errors_clear() = 'ok', 'admin clears errors');
select t.check((select count(*) from app_errors_list()) = 0, '…cleared');

-- ── 👤 پرۆفایلی ئەدمین ──
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(set_my_name('ناوی نوێ') = 'forbidden', 'supervisor cannot use set_my_name');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_my_name(' ') = 'invalid', 'empty name rejected');
select t.check(set_my_name('  ئەدمینی   سەرەکی ') = 'ok', 'admin renames self');
select t.check(my_name() = 'ئەدمینی سەرەکی', '…name trimmed and saved');

-- ── 👤 داواکاریی ئەکاونت ──
reset role;
insert into workers (id, team, name, phone) values (990, 'street', 'کرێکاری داواکار', '+964 770 555 1234');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000000090', '07705551234@kalar-waste.app', '{"name":"داواکار","phone":"07705551234"}'),
  ('00000000-0000-0000-0000-000000000091', '07709990000@kalar-waste.app', '{"name":"نەناسراو","phone":"07709990000"}');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from account_requests()) = 0, 'supervisor sees no account requests');
select t.check(reject_account('00000000-0000-0000-0000-000000000091') = 'forbidden', 'supervisor cannot reject');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select worker_id from account_requests() where id = '00000000-0000-0000-0000-000000000090') = 990,
               'request matched to the worker with the same phone');
select t.check((select worker_id from account_requests() where id = '00000000-0000-0000-0000-000000000091') is null,
               'unknown phone has no match');
select t.check((admin_alerts() ->> 'accounts')::int >= 2, 'admin alerts count account requests');
select t.check(reject_account('00000000-0000-0000-0000-000000000001') = 'not_found', 'cannot reject an approved account');
select t.check(reject_account('00000000-0000-0000-0000-000000000091') = 'ok', 'admin rejects a request');
select t.check(not exists (select 1 from profiles where id = '00000000-0000-0000-0000-000000000091'), '…account removed');
select t.check(set_user_role('00000000-0000-0000-0000-000000000090', 'worker', '{}', 990) = 'ok', 'approve as worker');
select t.check(not exists (select 1 from account_requests() where id = '00000000-0000-0000-0000-000000000090'),
               '…no longer a request');

-- ── 📱 داوای مۆبایلی نوێ ──
reset role;
update profiles set device_id = 'old-phone-0000000000', device_bound_at = now() where id = '00000000-0000-0000-0000-000000000090';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000090');
select t.check(my_device_request() is null, 'no device request yet');
select t.check(request_new_device() = 'ok', 'worker asks for a new phone');
select t.check(my_device_request() is not null, '…request recorded');
select t.check((select count(*) from device_requests()) = 0, 'worker cannot list device requests');
select t.check(deny_device_request('00000000-0000-0000-0000-000000000090') = 'forbidden', 'worker cannot deny');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select worker_name from device_requests() where id = '00000000-0000-0000-0000-000000000090') = 'کرێکاری داواکار',
               'admin sees the device request with the worker');
select t.check((admin_alerts() ->> 'devices')::int = 1, 'admin alert counts device requests');
select t.check(deny_device_request('00000000-0000-0000-0000-000000000090') = 'ok', 'admin denies');
select t.check((admin_alerts() ->> 'devices')::int = 0, '…request cleared');
select t.check((select device_id from profiles where id = '00000000-0000-0000-0000-000000000090') = 'old-phone-0000000000',
               '…old phone kept');
select t.as_user('00000000-0000-0000-0000-000000000090');
select t.check(request_new_device() = 'ok', 'worker asks again');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(reset_device('00000000-0000-0000-0000-000000000090') = 'ok', 'admin allows the new phone');
select t.check((select device_id is null and device_request_at is null from profiles
                 where id = '00000000-0000-0000-0000-000000000090'), '…unbound and request closed');
select t.as_user('00000000-0000-0000-0000-000000000090');
select t.check(request_new_device() = 'not_bound', 'nothing to ask when not bound');

-- ── 📱 قۆناغی ٢: ئامادەبوونی خۆکاری خاوەن مۆبایل ──
reset role;
update app_settings set value = value || '{"phone_auto_attendance": true, "self_attendance": true}' where key = 'features';
insert into workers (id, team, name, has_phone) values
  (500, 'street', 'مۆبایلدار', true), (501, 'street', 'بێ مۆبایل', false), (502, 'street', 'مۆبایلداری دووەم', true);
insert into worker_shifts (worker_id, shift, monthly_salary) values (500, 'morning', 300000), (501, 'morning', 300000), (502, 'morning', 300000);
-- هەردوو مۆبایلدارەکە ئامادەن: ئەکاونت، مۆبایلی بەستراو و وێنەی پەسەندکراو (سویچەکەش پێش مانگێک هەڵکراوە)
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000005a0', 'w500@test.local'), ('00000000-0000-0000-0000-0000000005a2', 'w502@test.local');
insert into profiles (id, role, worker_id, device_id, device_bound_at)
values ('00000000-0000-0000-0000-0000000005a0', 'worker', 500, 'phone-500-aaaaaaaaaaaa', now() - interval '30 days'),
       ('00000000-0000-0000-0000-0000000005a2', 'worker', 502, 'phone-502-aaaaaaaaaaaa', now() - interval '30 days')
on conflict (id) do update set role = 'worker', worker_id = excluded.worker_id, device_id = excluded.device_id, device_bound_at = excluded.device_bound_at;
update workers set face_status = 'approved', face_reviewed_at = now() - interval '30 days' where id in (500, 502);
update app_settings set value = to_jsonb(iraq_now() - interval '30 days') where key = 'phone_auto_since';
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
values ('cccccccc-0000-0000-0000-000000000500', 500, 'morning', iraq_now()::date, now());
select t.check((select present from attendance where worker_id = 500 and shift = 'morning' and work_date = iraq_now()::date),
               'phone worker is present as soon as he starts work');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.sys($q$select phone_auto(500, 'street') and not phone_auto(501, 'street')$q$), 'only phone workers are automatic');
select t.check(submit_attendance('street', 'morning', '{501}') = 'ok', 'supervisor sends only the workers without a phone');
select t.check((select not present from attendance where worker_id = 501 and shift = 'morning' and work_date = iraq_now()::date),
               '…the one without a phone is absent');
select t.check((select present from attendance where worker_id = 500 and shift = 'morning' and work_date = iraq_now()::date),
               '…the phone worker stays present');
select t.check(not exists (select 1 from attendance where worker_id = 502 and work_date = iraq_now()::date),
               '…a phone worker who has not started is not marked by the supervisor');
select t.check(submit_attendance('street', 'morning', '{500}') = 'ok', 'resend with an override');
select t.check((select not present from attendance where worker_id = 500 and shift = 'morning' and work_date = iraq_now()::date),
               'supervisor can still mark a phone worker absent (pressed start but is not here)');
select t.check(submit_attendance('street', 'morning', '{}') = 'ok', 'resend without it');
select t.check((select present from attendance where worker_id = 500 and shift = 'morning' and work_date = iraq_now()::date),
               '…and undo it');
reset role;
create temp table pa as
  select x::date as d from generate_series(iraq_now()::date - 7, iraq_now()::date - 1, interval '1 day') x
   where rest_day(x::date) is null limit 1;
select t.check(phone_auto_absent((select d from pa)) = 2, 'after the shift, phone workers who never started are absent');
select t.check((select not present and note = auto_absent_note() from attendance
                 where worker_id = 502 and shift = 'morning' and work_date = (select d from pa)), '…with the reason');
select t.check(not exists (select 1 from attendance where worker_id = 501 and work_date = (select d from pa)),
               '…workers without a phone are left to the supervisor');
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
values ('cccccccc-0000-0000-0000-000000000502', 502, 'morning', (select d from pa), now());
select t.check((select present from attendance where worker_id = 502 and shift = 'morning' and work_date = (select d from pa)),
               'a start that reached the server late turns the automatic absence into present');
insert into app_settings (key, value) values ('phone_auto_since', to_jsonb(iraq_now()))
on conflict (key) do update set value = excluded.value;
delete from attendance where worker_id = 502 and work_date = (select d from pa);
delete from duty_sessions where worker_id = 502;
select t.check(phone_auto_absent((select d from pa)) = 0, 'shifts before the switch was turned on are never marked absent');
update app_settings set value = value || '{"phone_auto_attendance": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(set_phone_auto(true) = 'forbidden', 'only admin turns it on');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_phone_auto(true) = 'ok' and set_phone_auto(false) = 'ok', 'admin turns it on and off');

-- ── 🔎 ئاگادارییەکانی مەخزەن، گاز و وەرشە ─────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(store_item_save((select id from store_items where name = 'جزمە'), 'جزمە', 'جووت', 'item', 5, true, 180) = 'ok', 'save life');
select t.check((select life_days from store_stock() where name = 'جزمە') = 180, 'normal life of an item (boots 180 days)');
select t.check(store_item_save(null, 'شتێک', 'دانە', 'item', 0, true, 0) = 'invalid', 'life must be 1+ days');
select t.check((select avg_month from store_stock() where name = 'گسک') >= 0, 'monthly use for the buying suggestion');
select t.check((store_issue((select id from store_items where kind = 'fuel'), 30, null, 1, ''))->>'status' = 'ok', 'fuel twice on the same day');
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check((select count(*) from fuel_anomalies(iraq_now()::date - 1, iraq_now()::date)) = 0, 'only admin sees fuel alerts');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select kind from fuel_anomalies(iraq_now()::date - 1, iraq_now()::date) limit 1) = 'twice', 'admin sees: fuel twice in one day');
select t.as_user('00000000-0000-0000-0000-000000000003');                            -- وەرشە
select t.check(vehicle_shop(1, true, 'بزوێنەر') = 'ok', 'vehicle goes into the workshop');
select t.check(vehicle_shop(1, true) = 'same', '…once');
select t.check((select shop_since is not null and shop_note = 'بزوێنەر' and down_month = 1 from workshop_vehicles() where id = 1),
               'shown as in the workshop, 1 day down');
select t.check(vehicle_shop(1, false) = 'ok', 'back to work');
select t.check((select shop_since is null from workshop_vehicles() where id = 1) and vehicle_shop(1, false) = 'same', '…no longer in the workshop');
select t.check((select down_days from workshop_summary(iraq_now()::date, iraq_now()::date) where vehicle_id = 1) = 1, 'down days in the report');
select t.check((workshop_save(1, 'electric', 'گۆڕینی دینەمۆ', p_date => iraq_now()::date - 10))->>'status' = 'ok', 'an electric repair');
select t.check((workshop_save(1, 'electric', 'دینەمۆ دووبارە'))->>'status' = 'ok', '…and the same 10 days later');
select t.check((select gap = 10 and title = 'دینەمۆ دووبارە' from workshop_repeats() limit 1), 'flagged as a repeat repair');
select t.check((select repeats from workshop_summary(iraq_now()::date - 30, iraq_now()::date) where vehicle_id = 1) = 1, 'repeat count in the report');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from workshop_repeats()) = 0 and vehicle_shop(1, true) = 'forbidden', 'not for other supervisors');
reset role;
select t.check((select jsonb_array_length(d->'fuel') >= 1 and jsonb_array_length(d->'repeat') = 1 from (select workshop_alerts_data() d) x),
               'the push data has the fuel alert and the repeat repair');
update store_items set min_qty = 100 where name = 'گسک';
select t.check((select d->'low' ? 'گسک' from (select workshop_alerts_data() d) x), 'low stock goes to the push data');
update store_items set min_qty = 0 where name = 'گسک';
set role authenticated;

-- ── 📊 ئاماری ئۆتۆمبێل ──────────────────────────────────────────
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.check((workshop_save(1, 'battery', 'گۆڕینی پاتری', '[{"name":"پاتری","qty":1,"price":90000}]'::jsonb))->>'status' = 'ok',
               'a battery change (new kind)');
select t.check((select count(*) from vehicle_stats(1, extract(year from iraq_now()::date)::int)) = 12, 'vehicle stats: 12 months');
select t.check((select (kinds->>'battery')::numeric = 90000 and repairs >= 3
                  from vehicle_stats(1, extract(year from iraq_now()::date)::int)
                 where month = extract(month from iraq_now()::date)), '…cost by kind for this month');
create temp table vs_t as select * from vehicle_stats(1, extract(year from iraq_now()::date)::int);
reset role;
select t.check((select sum(total) from vs_t)
               = (select sum(cost) from vehicle_repairs where vehicle_id = 1 and status = 'done'
                    and extract(year from work_date) = extract(year from iraq_now()::date)), '…totals match the repairs');
set role authenticated;
-- پشتڕاستکردنەوەی شۆفێر بۆ چاکردنەوە
reset role;
create temp table drv_t as select driver_id from vehicles where id = 1;
update vehicles set driver_id = 1 where id = 1;
set role authenticated;
select t.check((workshop_save(1, 'other', 'شوشتنی سەیارە'))->>'status' = 'ok', 'a repair for the driver to confirm');
reset role;
select t.check((select confirm_worker = 1 and confirm_status = 'pending' from vehicle_repairs order by id desc limit 1),
               'repair waits for the driver');
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000000005'
                         and key = 'rc-r-' || (select max(id) from vehicle_repairs)), 'the driver is notified');
update vehicles set driver_id = (select driver_id from drv_t) where id = 1;
set role authenticated;
select t.check((select count(*) from vehicle_stats(999999, 2026)) = 0, '…unknown vehicle: nothing');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from vehicle_stats(1, 2026)) = 0, '…not for other supervisors');


-- ── 🚛 بەڵگەنامەی سەیارە و vehicle_overview ─────────────────────
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows($$update vehicles set model = 'Mercedes', year = 2015, chassis = 'WDB123' where id = 1$$) = 1, 'admin sets vehicle details');
select t.check(t.rows($$insert into vehicle_documents (vehicle_id, kind, title, expires_on) values
                 (1, 'annual', 'ساڵانە', iraq_now()::date + 10), (1, 'annual', 'ساڵانە', iraq_now()::date - 300),
                 (1, 'insurance', 'بیمە', iraq_now()::date + 90)$$) = 3, 'admin adds vehicle documents (no photo needed)');
select t.check((select annual_until = iraq_now()::date + 10 and next_title = 'ساڵانە' and next_until = iraq_now()::date + 10
                       and docs = 3 and model = 'Mercedes'
                  from vehicle_overview() where id = 1), 'overview: newest annual, nearest expiry (old annual ignored)');
reset role;
insert into worker_documents (worker_id, title, path, expires_on)
  select driver_id, 'مۆڵەتی شۆفێری - پێشەوە', 'x/lic.jpg', iraq_now()::date + 5 from vehicles where id = 1;
select t.check((select (d->>'expiring')::int >= 2 from (select admin_alerts_data() d) x), 'expiring alert counts vehicle + licence docs');
set role authenticated;
select t.check((select license_until = iraq_now()::date + 5 and license_docs = 1 from vehicle_overview() where id = 1),
               'overview: driver licence from the driver''s documents');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from vehicle_overview()) = 0, 'overview: admin only');
select t.check(t.rows($$insert into vehicle_documents (vehicle_id, title) values (1, 'x')$$) in (-1, 0), 'others cannot add vehicle docs');

-- ── 📍 شوێنی کارکردن (ئەپی کۆنی سەرپەرشتیار) و شوێنی ناردنی ئامادەبوون (زیاتر لە 50_send_places_test.sql) ──
reset role;
update app_settings set value = value || '{"absence_deadline": false}' where key = 'features';
insert into workers (id, team, name, job) values (600, 'supervisors', 'چاودێری خاڵ', 'supervisor');
insert into worker_shifts (worker_id, shift, monthly_salary) values (600, 'morning', 400000);
update profiles set worker_id = 600 where id = '00000000-0000-0000-0000-000000000002';
set role authenticated;
select t.check((features() ->> 'attendance_point')::boolean = false, 'location point switch is off by default');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(set_attendance_point(600, 34.63, 45.32, 100, 'x') = 'forbidden', 'supervisor cannot set a point');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_attendance_point(600, 34.63, 45.32, 5, '') = 'invalid', 'radius too small is rejected');
select t.check(set_attendance_point(600, 34.63, 45.32, 100, 'بنکەی جادە') = 'ok', 'admin sets a point');
select t.check(set_attendance_point(600, 34.63, 45.32, 120, 'بنکەی جادە') = 'ok', 'admin changes the point');
select t.check((select radius from attendance_points_list() where worker_id = 600) = 120, '…list shows it');
reset role;
update app_settings set value = value || '{"attendance_point": true}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{}') = 'ok' and my_attendance_point() is null, 'a work place never limits where attendance is sent from');
reset role;
update app_settings set value = value || '{"attendance_point": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_send_place(null, array[600]::bigint[], 'circle', 34.63, 45.32, 120, p_label => 'بنکەی جادە') = 'ok', 'admin sets a sending place');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((my_attendance_point() ->> 'radius')::int = 120 and not (my_attendance_point() ->> 'on')::boolean,
               'supervisor sees own point (switch off)');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{}', null, 34.70, 45.40) = 'ok', 'switch off: any place is fine');
select t.unlock('street');
reset role;
update app_settings set value = value || '{"attendance_point": true}' where key = 'features';
set role authenticated;
select t.check(submit_attendance('street', 'morning', '{}') = 'no_location', 'switch on: no location is refused');
select t.check(submit_attendance('street', 'morning', '{}', null, 34.70, 45.40) = 'out_of_point', '…far away is refused');
select t.check(submit_attendance('street', 'morning', '{}', null, 34.6305, 45.3205, 10) = 'ok', '…inside the circle is accepted');
select t.unlock_me(600);
select t.check(submit_my_attendance('morning', true, 34.70, 45.40) = 'out_of_point', 'own attendance: far away refused');
select t.check(submit_my_attendance('morning', false) = 'ok', 'own «not coming» works from anywhere');
select t.check(submit_my_attendance('morning', true, 34.6301, 45.3201, 5) = 'sent', 'own attendance is sent once too');
select t.unlock_me(600);
select t.check(submit_my_attendance('morning', true, 34.6301, 45.3201, 5) = 'ok', 'own attendance inside the circle');
select t.check(submit_my_attendance('morning', true, 34.6301, 45.3201, 5) = 'ok', 'the same answer again is fine (lost reply)');
select t.as_user('00000000-0000-0000-0000-000000000003');
select t.unlock('market');
select t.check(submit_attendance('market', 'morning', '{}') = 'ok', 'a supervisor without a point is not limited');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(submit_attendance('street', 'morning', '{}') = 'ok', 'admin is never limited');
select t.check(clear_attendance_point(600) = 'ok' and clear_send_places(null, array[600]::bigint[]) = 'ok', 'admin removes the point');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.unlock('street');
select t.check(submit_attendance('street', 'morning', '{}', null, 34.70, 45.40) = 'ok', '…then any place is fine again');
select t.check(my_attendance_point() is null, '…and no point is shown');
reset role;
update app_settings set value = value || '{"attendance_point": true}' where key = 'features';
set role authenticated;

-- ── 📍 هێڵی کارکردن و دانانی بە کۆمەڵ ──
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(save_work_place(array[600]::bigint[], 'circle', 34.63, 45.32, 100) = 'forbidden', 'supervisor cannot set a work place');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_work_place(array[600]::bigint[], 'square', 34.63, 45.32, 100) = 'invalid', 'unknown shape');
select t.check(save_work_place(array[600]::bigint[], 'line', p_path => '[[[34.63,45.32]]]', p_buffer => 30) = 'invalid',
               'a line needs two points');
select t.check(save_work_place(array[600]::bigint[], 'line', p_path => '[[[34.63,45.32],["x",45.33]]]', p_buffer => 30) = 'invalid',
               'bad coordinates');
select t.check(save_work_place(array[600]::bigint[], 'line', p_path => '[[[34.63,45.32],[34.63,45.33]]]', p_buffer => 5) = 'invalid',
               'buffer too small');
select t.check(save_work_place(array[600, 99999]::bigint[], 'circle', 34.63, 45.32, 100) = 'invalid', 'unknown worker');
-- دوو کۆڵان: یەکەم ڕۆژهەڵات-ڕۆژئاوا (~٩١٦ م) و دووەم بەشێکی تر
select t.check(save_work_place(array[600, 1, 1]::bigint[], 'line',
                 p_path => '[[[34.63,45.32],[34.63,45.33]],[[34.64,45.32],[34.641,45.32]]]',
                 p_buffer => 30, p_label => ' کۆڵانی مامۆستایان ') = 'ok', 'admin draws a line for two people');
select t.check((select count(*) from attendance_points_list() where worker_id in (600, 1) and shape = 'line'
                  and buffer = 30 and label = 'کۆڵانی مامۆستایان' and radius >= 500) = 2,
               '…stored once each, with an enclosing radius for older apps');
select t.check(save_send_place(null, array[600]::bigint[], 'line',
                 p_path => '[[[34.63,45.32],[34.63,45.33]],[[34.64,45.32],[34.641,45.32]]]', p_buffer => 30) = 'ok', 'attendance can be sent from along a line too');
reset role;
select t.check(abs(path_distance_m('[[[34.63,45.32],[34.63,45.33]]]', 34.63045, 45.325) - 49.8) < 1,
               'distance to the middle of a segment');
select t.check(abs(path_distance_m('[[[34.63,45.32],[34.63,45.33]]]', 34.63, 45.331) - 91.6) < 1,
               'past the end: distance to the end point');
select t.check(path_distance_m('[[[34.63,45.32],[34.63,45.33]],[[34.64,45.32],[34.641,45.32]]]', 34.6405, 45.32) < 1,
               'the second street counts too');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(my_attendance_point() ->> 'shape' = 'line' and jsonb_array_length(my_attendance_point() -> 'path') = 2,
               'own line is visible');
select t.unlock_me(600);
select t.check(submit_my_attendance('morning', true, 34.6302, 45.327, 5) = 'ok', '~22 m from the line: accepted');
select t.unlock_me(600);
select t.check(submit_my_attendance('morning', true, 34.6308, 45.327, 5) = 'out_of_point', '~89 m from the line: refused');
select t.unlock_me(600);
select t.check(submit_my_attendance('morning', true, 34.6306, 45.327, 40) = 'ok', '…but GPS accuracy (≤ 50 m) is allowed for');
select t.unlock_me(600);
select t.check(submit_my_attendance('morning', true, 34.635, 45.325, 500) = 'out_of_point', '…a 500 m accuracy is not an excuse');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_attendance_point(600, 34.63, 45.32, 150) = 'ok', 'an older app sets a circle over a line');
select t.check((select shape = 'circle' and path is null and buffer is null from attendance_points_list() where worker_id = 600),
               '…the line is gone');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(clear_work_places(array[600]::bigint[]) = 'forbidden', 'only the admin clears places');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(clear_work_places(array[600, 1]::bigint[]) = 'ok', 'clear several at once');
select t.check((select count(*) from attendance_points_list() where worker_id in (600, 1)) = 0, '…both are gone');
select t.check(clear_send_places(null, array[600]::bigint[]) = 'ok', '…and the sending place');
reset role;
select t.check(not has_function_privilege('anon',
                 'public.save_work_place(bigint[],text,double precision,double precision,integer,jsonb,integer,text)', 'execute')
               and not has_function_privilege('anon', 'public.clear_work_places(bigint[])', 'execute')
               and not has_function_privilege('anon', 'public.attendance_points_list()', 'execute')
               and not has_function_privilege('authenticated', 'public.path_distance_m(jsonb,double precision,double precision)', 'execute'),
               'work place functions are locked down');
update app_settings set value = value || '{"attendance_point": false, "absence_deadline": true}' where key = 'features';
set role authenticated;

-- 🔒 hardening
reset role;
select t.check(not has_function_privilege('anon', 'public.submit_my_attendance(text,boolean,double precision,double precision,real,timestamptz)', 'execute'),
               'anon cannot submit attendance');
select t.check(not has_function_privilege('anon', 'public.set_attendance_point(bigint,double precision,double precision,integer,text)', 'execute'),
               'anon cannot set an attendance point');
select t.check(has_function_privilege('anon', 'public.features()', 'execute'), 'login screen can still read features');
select t.check(length((select cron_key from push_state where id = 1)) = 48, 'push cron key exists');
select t.check((select file_size_limit from storage.buckets where id = 'releases') is null
               or (select file_size_limit from storage.buckets where id = 'releases') = 104857600, 'releases limit');
insert into login_qr (user_id, token_hash, created_at, created_by)
  select id, 'h' || id, now(), 't' from profiles where role = 'worker' limit 2 on conflict do nothing;
select t.check((retention_cleanup() ? 'track_points'), 'retention cleanup runs');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(admin_revoke_all_login_qr() = -1, 'a supervisor cannot revoke all QR cards');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(admin_revoke_all_login_qr() >= 1, 'admin revokes all QR cards');
reset role;
select t.check((select count(*) from login_qr) = 0, '…and none are left');
set role authenticated;

-- 💰 دانی مووچە بە سکانی QR
reset role; update profiles set role = 'worker', worker_id = 1 where id = '00000000-0000-0000-0000-000000000005'; set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(not is_payer(), 'a worker is not a payer');
select t.check(pay_lookup('KW-00001', '2026-10-01')->>'status' = 'forbidden', 'worker cannot look up pay');
select t.check(pay_record(1, '2026-10-01')->>'status' = 'forbidden', 'worker cannot record pay');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(pay_record(1, '2026-10-01')->>'status' = 'forbidden', 'a supervisor is not a payer by default');
select t.check(set_payer('00000000-0000-0000-0000-000000000002', true) = 'forbidden', 'only admin grants payer');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(pay_record(1, '2026-11-01')->>'status' = 'not_closed', 'no QR payout before the month is closed');
select t.check(close_month('2026-10-15') in ('ok','already'), 'close October for pay: ' || close_month('2026-10-15'));
reset role;
update closed_months set payroll = payroll || '[{"worker_id": 1, "shift": "morning", "net": 400000}, {"worker_id": 1, "shift": "evening", "net": 100000}]'::jsonb
 where month = '2026-10-01';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_payer('00000000-0000-0000-0000-000000000002', true) = 'ok', 'admin makes a payer');
select t.check(exists (select 1 from payers() where id = '00000000-0000-0000-0000-000000000002' and payer), 'payer listed');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(is_payer(), 'now a payer');
select t.check(pay_lookup('kw-1', '2026-10-01')->>'status' = 'ok', 'payer looks up the QR');
select t.check((pay_lookup('KW-00001', '2026-10-01')->>'closed')::boolean, '…month is closed');
select t.check((pay_lookup('KW-00001', '2026-10-01')->>'amount')::numeric = 500000, '…amount is the sum of shifts from the snapshot');
select t.check(pay_lookup('KW-99999', '2026-10-01')->>'status' = 'not_found', 'unknown worker');
select t.check(pay_lookup('hello', '2026-10-01')->>'status' = 'unknown', 'not a card');
select t.check(pay_record(1, '2026-10-01', true)->>'status' = 'ok', 'payer records pay');
select t.check(pay_record(1, '2026-10-15', true)->>'status' = 'already', 'once per month');
select t.check(pay_lookup('KW-00001', '2026-10-01')->>'paid_at' is not null, 'lookup shows already paid');
select t.check((select count(*) from pay_list('2026-10-01')) = 1, 'list has it');
select t.check(pay_expected('2026-10-01') >= 1, 'expected count');
reset role;
select t.check((select count(*) from push_outbox where user_id = '00000000-0000-0000-0000-000000000005' and key like 'pay-%') = 1,
               'the worker is notified');
select t.check((select scanned from salary_payouts where worker_id = 1), 'scanned flag stored');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((select count(*) from salary_payouts) = 1, 'worker sees own payout');
select t.check(t.rows($$insert into salary_payouts(month, worker_id) values ('2026-09-01', 1)$$) = -1, 'no direct insert');
select t.check((select count(*) from pay_list('2026-10-01')) = 0, 'worker cannot list payouts');
select t.as_user('00000000-0000-0000-0000-000000000002');
reset role; update workers set active = true where id = 2; set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(pay_record(2, '2026-10-01', false)->>'status' = 'ok', 'manual pay without scan');
reset role; update salary_payouts set paid_at = now() - interval '2 hours' where worker_id = 2; set role authenticated;
select t.check(pay_undo((select id from pay_list('2026-10-01') where worker_id = 2)) = 'late', 'payer cannot undo after an hour');
select t.check(pay_undo((select id from pay_list('2026-10-01') where worker_id = 1)) = 'ok', 'payer undoes own recent pay');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(pay_undo((select id from pay_list('2026-10-01') where worker_id = 2)) = 'ok', 'admin can always undo');
select t.check(set_payer('00000000-0000-0000-0000-000000000002', false) = 'ok', 'admin removes payer');
select t.check(reopen_month('2026-10-01') = 'ok', 'reopen October again');
reset role; update workers set active = false where id = 2; set role authenticated;
reset role;
select t.check(not has_function_privilege('anon', 'public.pay_record(bigint,date,boolean)', 'execute'), 'anon cannot record pay');
select t.check(not has_function_privilege('authenticated', 'public.pay_amount(bigint,date)', 'execute'), 'pay_amount is internal');
set role authenticated;


-- 🧾 وەسڵی هاتن
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(store_receive((select id from store_items where kind = 'fuel'), 100, 90000, '', 'W-778', 'کۆمپانیای گاز', 'receipts/00000000-0000-0000-0000-000000000001/x_1.jpg') = 'ok',
               'keeper receives fuel with a receipt');
select t.check(store_receive((select id from store_items where kind = 'fuel'), 1, null, '', null, null, '../etc/passwd') = 'invalid',
               'receipt photo path is checked');
select t.check(store_receive((select id from store_items where kind = 'fuel'), 1, null, '', null, null,
               'receipts/00000000-0000-0000-0000-000000000002/x.jpg') = 'invalid',
               'a keeper cannot attach a photo from someone else''s folder');
select t.check((select receipt_no || '|' || supplier from store_receipts(current_date - 1, current_date + 1) where receipt_no = 'W-778')
               = 'W-778|کۆمپانیای گاز', 'receipts list shows number and supplier');

\echo 'ALL TESTS PASSED'
