-- 🎯 کۆنترۆڵی هاتن و شوێن: کێ خۆکارە، دەستپێکردنی تۆمارنەکراو، بێ شوێن، لیستی پشکنین
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create or replace function t.iss(p_worker bigint, p_day date) returns text language sql security definer as $$
  select string_agg(i ->> 'k', ',' order by i ->> 'k') from public._duty_issues(p_day, p_day) x, jsonb_array_elements(x.issues) i where x.worker_id = p_worker;
$$;
create or replace function t.att(p_worker bigint, p_day date) returns text language sql security definer as $$
  select case when a.present then 'present' else 'absent' end || coalesce(' ' || case a.note when public.auto_absent_note() then 'auto'
              when public.review_absent_note() then 'review' else a.note end, '')
    from public.attendance a where a.worker_id = p_worker and a.work_date = p_day and a.shift = 'morning';
$$;
-- کارە خۆکارەکە، تەنها ژمارەی ئەم تیمە (تیمەکانی تاقیکردنەوەی تر نا)
create or replace function t.auto_ac(p_day date) returns int language plpgsql security definer as $$
declare n int; m int; begin
  select count(*) into n from public.attendance a where a.team = 'ac' and a.work_date = p_day;
  perform public.phone_auto_absent(p_day);
  select count(*) into m from public.attendance a where a.team = 'ac' and a.work_date = p_day;
  return m - n; end $$;
create temp table keep43 as select key, value from app_settings where key in ('features', 'phone_auto_since');
-- دوایین ڕۆژی کار پێش ئەمڕۆ
create temp table dd as select max(x::date) as d from generate_series(iraq_now()::date - 6, iraq_now()::date - 1, interval '1 day') x where rest_day(x::date) is null;
grant select on dd to authenticated;

insert into teams (key, name) values ('ac', 'تیمی کۆنترۆڵ'), ('acl', 'تیمی ئێستا'), ('acn', 'تیمی بێ کات');
insert into team_shift_hours (team, shift, start_time, end_time) values
  ('ac', 'morning', '05:30', '11:30'),
  ('acl', 'morning', (iraq_now() - interval '40 minutes')::time(0), (iraq_now() + interval '2 hours')::time(0)),
  ('acl', 'evening', (iraq_now() + interval '5 hours')::time(0), (iraq_now() + interval '7 hours')::time(0)),
  ('acn', 'morning', null, null)
on conflict (team, shift) do update set start_time = excluded.start_time, end_time = excluded.end_time, deadline = null;
update app_settings set value = value || '{"self_attendance": true, "phone_auto_attendance": true, "device_lock": true, "face_reference": true,
  "location_tracking": true, "location_interval": 10, "checkin_selfie": true, "liveness": true, "face_match": true, "face_match_min": 50, "supervisor_map": true}' where key = 'features';
update app_settings set value = to_jsonb(iraq_now() - interval '30 days') where key = 'phone_auto_since';

-- ── کێ دەتوانێت خۆی دەست پێ بکات؟ ──
create or replace function t.person(p_id bigint, p_team text, p_name text, p_state text default 'ready', p_job text default 'worker') returns void
language plpgsql security definer as $$
declare u uuid := ('00000000-0000-0000-0043-' || lpad(p_id::text, 12, '0'))::uuid;
begin
  insert into public.workers (id, team, name, job, has_phone) values (p_id, p_team, p_name, p_job, p_state <> 'no_phone');
  insert into public.worker_shifts (worker_id, shift, monthly_salary) values (p_id, 'morning', 300000);
  update public.workers set face_status = case when p_state = 'no_photo' then 'pending' else 'approved' end, face_reviewed_at = now() - interval '30 days' where id = p_id;
  if p_state not in ('no_phone', 'no_account') then
    insert into auth.users (id, email) values (u, 'w' || p_id || '@test.local');
    insert into public.profiles (id, role, worker_id, device_id, device_bound_at)
    values (u, 'worker', p_id, case when p_state <> 'no_login' then 'phone-' || p_id || '-aaaaaaaaaa' end, now() - interval '30 days')
    on conflict (id) do update set role = 'worker', worker_id = excluded.worker_id, device_id = excluded.device_id, device_bound_at = excluded.device_bound_at;
  end if;
end $$;
select t.person(4301, 'ac', 'ئامادە'), t.person(4302, 'ac', 'بێ مۆبایل', 'no_phone'), t.person(4303, 'ac', 'بێ ئەکاونت', 'no_account'),
       t.person(4304, 'ac', 'نەچووەتە ژوورەوە', 'no_login'), t.person(4305, 'ac', 'بێ وێنە', 'no_photo'),
       t.person(4306, 'ac', 'درەنگ پەسەندکراو'), t.person(4307, 'ac', 'لە مۆڵەت'), t.person(4308, 'ac', 'شۆفێری ئامادە', 'ready', 'driver');
select t.check((select string_agg(phone_state(id), ',' order by id) from workers where id between 4301 and 4308)
               = 'ready,no_phone,no_account,no_login,no_photo,ready,ready,ready', 'who can start by phone');
update workers set face_reviewed_at = ((select d from dd) + time '08:00') at time zone 'Asia/Baghdad' where id = 4306;
insert into leaves (worker_id, from_date, to_date, status) select 4307, d, d, 'approved' from dd;

-- هەر کەسێک تەنها لە یەک لیستدایە: چاودێر، یان خۆکار
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table ros as select r.* from dd, lateral roster('ac', 'morning', d) r;
select t.check((select string_agg(worker_id::text, ',' order by worker_id) from ros where has_phone and not on_leave) = '4301,4308',
               'only people who were ready before the shift are automatic');
select t.check((select phone_state from ros where worker_id = 4305) = 'no_photo', 'the list says why the others are not');
select t.check((select submit_attendance('ac', 'morning', '{4304}', d) from dd) = 'ok', 'the supervisor''s list is sent');
select t.check((select string_agg(a.worker_id::text, ',' order by a.worker_id) from attendance a, dd where a.work_date = d and a.team = 'ac') = '4302,4303,4304,4305,4306',
               'everyone who cannot start by phone is on the supervisor''s list');
reset role;
select t.check((select t.auto_ac(d) from dd) = 2, 'only the ready ones are marked automatically');
select t.check((select string_agg(t.att(w, d), ',' order by w) from dd, unnest(array[4301, 4302, 4303, 4304, 4305, 4306, 4308]) w)
               = 'absent auto,present,present,absent,present,present,absent auto', 'nobody is left out and nobody is in both lists');
select t.check((select t.att(4307, d) is null from dd), 'leave is untouched');
-- لە ڕۆژی دواترەوە ئەو کەسەی درەنگ پەسەند کرا خۆکارە
select t.check((select not phone_auto_on(4306, 'ac', 'morning', d) and phone_auto_on(4306, 'ac', 'morning', iraq_now()::date + 1) from dd),
               'approved after the shift started: automatic from the next shift');

-- هەڵکردنەوەی قۆناغی ٢ شەفتە ڕۆیشتووەکان ناگرێتەوە
delete from attendance a using dd where a.team = 'ac' and a.work_date = d;
update app_settings set value = value || '{"self_attendance": false}' where key = 'features';
update app_settings set value = value || '{"self_attendance": true}' where key = 'features';
select t.check((select t.auto_ac(d) from dd) = 0, 'phase 2 switched off and on again: finished shifts are not touched');
select t.check((select bool_and(not phone_auto_on(w, 'ac', 'morning', d)) from dd, unnest(array[4301, 4308]) w), '…those shifts belong to the supervisor');
-- تەنها یەک تیم لە قۆناغی ٢
update app_settings set value = value || '{"self_attendance": false}' where key = 'features';
update app_settings set value = to_jsonb(iraq_now() - interval '30 days') where key = 'phone_auto_since';
update teams set self_attendance = true where key = 'ac';
select t.check((select self_since > iraq_now() - interval '1 minute' from teams where key = 'ac'), 'a team remembers since when');
select t.check((select t.auto_ac(d) from dd) = 0, '…and its finished shifts are not touched');
update teams set self_since = iraq_now() - interval '30 days' where key = 'ac';
select t.check((select t.auto_ac(d) from dd) = 2, '…the shifts after it are');
update teams set self_attendance = false where key = 'ac';
delete from attendance a using dd where a.team = 'ac' and a.work_date = d;
update app_settings set value = value || '{"self_attendance": true}' where key = 'features';
update app_settings set value = to_jsonb(iraq_now() - interval '30 days') where key = 'phone_auto_since';
-- قۆناغی ٢ بێ سویچی خۆکار: ئەوەی ناتوانێت دەست پێ بکات وەک «نەهاتوو» پیشان نادرێت
update app_settings set value = value || '{"phone_auto_attendance": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select string_agg(worker_id::text, ',' order by worker_id) from dd, lateral roster('ac', 'morning', d) where has_phone) = '4301,4306,4307,4308',
               'without the switch: only people who can start are shown as phone people');
select t.check((select bool_and(o.has_phone = (o.phone_state = 'ready')) from dd, lateral duty_overview('ac', d) o), 'the map page agrees');
reset role;
update app_settings set value = value || '{"phone_auto_attendance": true}' where key = 'features';
update app_settings set value = to_jsonb(iraq_now() - interval '30 days') where key = 'phone_auto_since';

-- ── دەستپێکردنێک کە تۆمار نەکرا ──
select t.person(4311, 'acl', 'کرێکاری ئێستا'), t.person(4312, 'acn', 'کرێکاری بێ کات'), t.person(4313, 'acl', 'کرێکاری دووەم');
insert into worker_shifts (worker_id, shift, monthly_salary) values (4311, 'evening', 100000);
create or replace function t.ev(p_id text, p_kind text, p_session text, p_shift text, p_at timestamptz default now()) returns jsonb language sql as $$
  select jsonb_build_array(jsonb_build_object('id', '43000000-0000-4000-8000-' || lpad(p_id, 12, '0'), 'kind', p_kind, 'session', p_session, 'shift', p_shift,
                                              'at', p_at, 'trusted', true, 'lat', 34.63, 'lng', 45.32, 'acc', 12));
$$;
set role authenticated;
select t.as_user('00000000-0000-0000-0043-000000004311');
select t.check(post_events_detail(t.ev('1', 'start', '43000000-0000-4000-8000-0000000a4311', 'evening'), 'phone-4311-aaaaaaaaaa')
               @> '{"n": 0, "skipped": [{"kind": "start", "reason": "hours", "session": "43000000-0000-4000-8000-0000000a4311"}]}', 'a start outside the hours says so');
select t.check(post_events(t.ev('1', 'start', '43000000-0000-4000-8000-0000000a4311', 'evening'), 'phone-4311-aaaaaaaaaa') = 0, 'old apps still get a number');
select t.check((select count(*) from start_attempts where worker_id = 4311 and reason = 'hours') = 1, 'the refused start is kept once');
select t.check(not exists (select 1 from duty_sessions where worker_id = 4311), '…and is not a work session');
select t.check(post_events_detail(t.ev('2', 'mock', null, 'morning'), 'phone-4311-aaaaaaaaaa') @> '{"n": 1, "skipped": []}', 'a fake GPS attempt is accepted');
select t.check((select count(*) from start_attempts where worker_id = 4311 and reason = 'mock') = 1 and not exists (select 1 from duty_sessions where worker_id = 4311),
               '…as an attempt, not as work');
select t.check(post_events_detail(t.ev('3', 'start', '43000000-0000-4000-8000-0000000b4311', 'morning', now() - interval '8 days'), 'phone-4311-aaaaaaaaaa')
               #>> '{skipped,0,reason}' = 'too_old', 'a start older than a week says so');
select t.check(post_events_detail(t.ev('4', 'start', 'not-a-uuid', 'morning'), 'phone-4311-aaaaaaaaaa') #>> '{skipped,0,reason}' = 'error', 'a broken event says so');
select t.check((select count(*) from start_attempts where worker_id = 4311) = 4, '…and none of them disappears');
select t.check(post_events_detail(t.ev('5', 'start', '43000000-0000-4000-8000-0000000c4311', 'morning'), 'phone-4311-aaaaaaaaaa') @> '{"n": 1, "skipped": []}', 'a normal start');
select t.check(post_events_detail(t.ev('5', 'start', '43000000-0000-4000-8000-0000000c4311', 'morning'), 'other-phone-0000000000') ->> 'n' = '-2', 'another phone');
select t.as_user('00000000-0000-0000-0043-000000004312');
select t.check(post_events_detail(t.ev('6', 'start', '43000000-0000-4000-8000-0000000a4312', 'morning'), 'phone-4312-aaaaaaaaaa') #>> '{skipped,0,reason}' = 'no_hours',
               'a shift without hours says so');
select t.check((select count(*) from start_attempts) = 1, 'a worker sees only his own attempts');
select t.as_user('00000000-0000-0000-0043-000000004313');
select t.check(post_events_detail(t.ev('7', 'start', '43000000-0000-4000-8000-0000000c4311', 'morning'), 'phone-4313-aaaaaaaaaa') #>> '{skipped,0,reason}' = 'other_session',
               'somebody else''s session');
select t.check(t.err($$insert into start_attempts (id, worker_id, work_date, at, reason) values (gen_random_uuid(), 4313, current_date, now(), 'mock')$$) is not null, 'nobody writes attempts directly');
reset role;
update app_settings set value = value || '{"self_attendance": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0043-000000004313');
select t.check(post_events_detail(t.ev('8', 'start', '43000000-0000-4000-8000-0000000a4313', 'morning'), 'phone-4313-aaaaaaaaaa') #>> '{skipped,0,reason}' = 'phase1', 'phase 1');
select t.check(not exists (select 1 from start_attempts where id = '43000000-0000-4000-8000-000000000008'), '…is not an incident');
reset role;
update app_settings set value = value || '{"self_attendance": true}' where key = 'features';
update app_settings set value = to_jsonb(iraq_now() - interval '30 days') where key = 'phone_auto_since';
-- کۆتایی دوای کاتی کار: کاتی ڕاستەقینەی خۆی، نەک کاتی گەیشتن
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
select '43000000-0000-4000-8000-0000000e4301', 4301, 'morning', d, (d + time '05:30') at time zone 'Asia/Baghdad' from dd;
set role authenticated;
select t.as_user('00000000-0000-0000-0043-000000004301');
select t.check((select post_events(t.ev('9', 'end', '43000000-0000-4000-8000-0000000e4301', 'morning', (d + time '12:10') at time zone 'Asia/Baghdad'), 'phone-4301-aaaaaaaaaa') from dd) = 1, 'an end after the hours');
select t.check((select s.ended_at = (d + time '12:10') at time zone 'Asia/Baghdad' from duty_sessions s, dd where s.id = '43000000-0000-4000-8000-0000000e4301'), '…keeps its own time');
reset role;
select t.as_user('');
delete from duty_sessions where worker_id = 4301;
delete from attendance a using dd where a.team = 'ac' and a.work_date = d;

-- ── بێ شوێن / لۆکەیشن کوژاوە ──
-- ئێستا: 4311 چل خولەک پێش ئێستا دەستی پێکردووە و شوێنی نەناردووە؛ 4313 لۆکەیشنی کوژاندەوە
update duty_sessions set started_at = now() - interval '39 minutes' where worker_id = 4311;
update locations set recorded_at = now() - interval '39 minutes' where worker_id = 4311;
insert into duty_sessions (id, worker_id, shift, work_date, started_at) values ('43000000-0000-4000-8000-0000000d4313', 4313, 'morning', iraq_now()::date, now() - interval '30 minutes');
insert into gps_events (id, session_id, worker_id, kind, at) values (gen_random_uuid(), '43000000-0000-4000-8000-0000000d4313', 4313, 'off', now() - interval '20 minutes');
select t.check((select kind = 'silent' and to_at is null and minutes = 39 from location_gaps_all() where worker_id = 4311), 'silent right now');
-- ئاگاداریی مۆبایل لە سێرڤەرەوە دێت: هیچ بەکارهێنەرێک نەچووەتە ژوورەوە
select t.check(not is_admin() and (admin_alerts_data() ->> 'silent')::int >= 1 and (admin_alerts_data() ->> 'gps_off')::int >= 1 and (admin_alerts_data() ->> 'mocked')::int >= 1,
               'the phone alerts count them without a signed-in user');
-- ڕۆژی پێشوو: هەمیشە دیارە، نەک تەنها لە کاتی کاردا
select t.person(4323, 'ac', 'پچڕاو');
create or replace function t.work(p_id bigint, p_day date, p_from text, p_to text, p_end boolean default true, p_photo boolean default true, p_n int default 0,
                                  p_lat float default 34.63, p_lng float default 45.32) returns uuid language plpgsql security definer as $$
declare s uuid := gen_random_uuid(); a timestamptz := (p_day + p_from::time) at time zone 'Asia/Baghdad'; b timestamptz := (p_day + p_to::time) at time zone 'Asia/Baghdad';
begin
  insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, ended_at, photo, liveness, face_score, created_at)
  values (s, p_id, 'morning', p_day, a, case when p_end then b end, case when p_photo then p_id || '/x.jpg' end, true, 80, a);
  insert into public.locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy)
  select gen_random_uuid(), s, p_id, case when x = a then 'start' else 'track' end, x, p_lat, p_lng, 15 from generate_series(a, b, interval '10 minutes') x;
  return s;
end $$;
select t.work(4323, d, '05:30', '08:00', false) from dd;
select t.check((select kind = 'silent' and minutes = 210 and to_at = (d + time '11:30') at time zone 'Asia/Baghdad' from dd, lateral location_gaps_all(d) where worker_id = 4323),
               'a phone that stopped yesterday is visible any time');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from dd, lateral location_gaps(d) where worker_id = 4323) = 1, 'the admin sees it');
select t.as_user('00000000-0000-0000-0043-000000004313');
select t.check((select count(*) from location_gaps()) = 0, 'a worker does not');
select t.check(t.err($$select * from location_gaps_all()$$) is not null and t.err($$select * from _duty_issues(current_date, current_date)$$) is not null
               and t.err($$select phone_state(1)$$) is not null and t.err($$select admin_alerts_data()$$) is not null, 'the internal functions are closed');
reset role;
select t.as_user('');

-- ── 👁 لیستی «پێویستی بە سەیرکردنە» ──
insert into team_areas (team, points) values ('ac', '[[34.60, 45.29], [34.60, 45.35], [34.66, 45.35], [34.66, 45.29]]');
select t.person(id, 'ac', 'پشکنین ' || id) from unnest(array[4320, 4321, 4322, 4324, 4325, 4326, 4327, 4328, 4329, 4330, 4331, 4332, 4333, 4334, 4335]) id;
select t.work(4320, d, '05:32', '11:28'), t.work(4321, d, '06:15', '11:30'), t.work(4322, d, '05:30', '07:00'), t.work(4325, d, '05:30', '11:30', p_photo => false),
       t.work(4326, d, '05:30', '11:30'), t.work(4327, d, '05:30', '11:30'), t.work(4328, d, '05:30', '11:30'), t.work(4329, d, '05:30', '11:30'),
       t.work(4330, d, '05:30', '11:30'), t.work(4331, d, '05:30', '11:30'), t.work(4332, d, '05:30', '11:30'), t.work(4334, d, '05:30', '08:00'),
       t.work(4334, d, '08:05', '11:30'), t.work(4335, d, '05:40', '11:30'), t.work(4324, d, '05:30', '11:30', p_lat => 34.63, p_lng => 45.39) from dd;
update duty_sessions set face_score = 20 where worker_id = 4326;
update duty_sessions set liveness = false where worker_id = 4327;
update duty_sessions set mocked = true where worker_id = 4328;
delete from locations l using dd where l.worker_id = 4329 and l.recorded_at < (d + time '06:05') at time zone 'Asia/Baghdad';
delete from locations l using dd where l.worker_id = 4330 and l.recorded_at > (d + time '07:00') at time zone 'Asia/Baghdad' and l.recorded_at < (d + time '09:30') at time zone 'Asia/Baghdad';
update duty_sessions set created_at = started_at + interval '26 hours', time_source = 'device' where worker_id = 4331;
insert into presence_checks (id, session_id, worker_id, requested_at, window_minutes, reason)
select gen_random_uuid(), s.id, 4332, s.started_at + interval '2 hours', 10, 'random' from duty_sessions s where s.worker_id = 4332;
insert into start_attempts (id, worker_id, shift, work_date, at, reason)
select gen_random_uuid(), x.w, 'morning', d, (d + x.a::time) at time zone 'Asia/Baghdad', x.r
  from dd, (values (4333, '04:00', 'hours'), (4333, '04:05', 'hours'), (4335, '05:35', 'mock'), (4320, '04:10', 'hours')) x(w, a, r);
select t.check(t.iss(4320, d) is null, 'a normal day is not in the list (even after a start that was too early)') from dd;
select t.check(t.iss(4334, d) is null, 'two sessions in one shift count together') from dd;
select t.check((select jsonb_object_agg(w, t.iss(w, d)) from dd, unnest(array[4321, 4322, 4323, 4324, 4325, 4326, 4327, 4328, 4329, 4330, 4331, 4332, 4333, 4335]) w)
               = '{"4321": "late", "4322": "short", "4323": "lost", "4324": "far", "4325": "no_photo", "4326": "face", "4327": "live", "4328": "mock", "4329": "no_place",
                   "4330": "gap", "4331": "sent_late", "4332": "missed", "4333": "refused", "4335": "mock_try"}'::jsonb, 'each day has exactly its own reason');
select t.check((select jsonb_object_agg(x.worker_id, i - 'k') from dd, lateral _duty_issues(d, d) x, jsonb_array_elements(x.issues) i where x.worker_id in (4321, 4322, 4326, 4333))
               @> '{"4321": {"n": 45}, "4322": {"n": 90, "of": 360}, "4326": {"n": 20}, "4333": {"n": 2, "r": "hours"}}'::jsonb, 'with the numbers');
select t.check((select (i ->> 'n')::int between 3400 and 3900 from dd, lateral _duty_issues(d, d) x, jsonb_array_elements(x.issues) i where x.worker_id = 4324), 'how far from the area');
-- شوێنی خۆی لە ناوچەی تیمەکە گرنگترە
insert into attendance_points (worker_id, lat, lng, radius, label, shape) values (4324, 34.63, 45.39, 200, 'گەراج', 'circle');
select t.check(t.iss(4324, d) is null, 'a person''s own work place comes before the team area') from dd;
delete from attendance_points where worker_id = 4324;
-- دوای سڕینەوەی ڕێڕەو (٧ ڕۆژ بۆ کرێکار) «بێ شوێن» ناوترێت
select t.person(4336, 'ac', 'کۆن');
select t.work(4336, iraq_now()::date - 20, '05:30', '11:30');
delete from locations where worker_id = 4336 and kind = 'track';
select t.check(t.iss(4336, iraq_now()::date - 20) is null, 'old routes that were cleaned up are not reported as missing');
-- شەفتی زۆر درێژ (کاتی هەڵە): نیوەی شەفت لە ٤ کاتژمێر زیاتر نییە
update team_shift_hours set end_time = '23:30' where team = 'ac' and shift = 'morning';
select t.check(t.iss(4320, d) is null, 'a shift with wrong long hours does not flag everybody') from dd;
update team_shift_hours set end_time = '11:30' where team = 'ac' and shift = 'morning';

set role authenticated;
select t.as_user('00000000-0000-0000-0043-000000004313');
select t.check((select count(*) from dd, lateral duty_review(d, d)) = 0 and (select duty_review_set(4321, 'morning', d, 'absent') from dd) = 'forbidden', 'only the admin reviews');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from dd, lateral duty_review(d, d) where team = 'ac') = 14, 'the admin''s list');
select t.check((select count(*) from dd, lateral duty_review(d, d) where present is false) = 0, 'nothing is deducted by itself');
select t.check((select submit_attendance('ac', 'morning', '{4302}', d) from dd) = 'ok', 'the supervisor''s list of that day');
create temp table before43 as select (admin_alerts() ->> 'review')::int as n;
select t.check((select duty_review_set(4321, 'morning', d, 'absent') from dd) = 'ok', 'verdict: he was not here');
select t.check((select t.att(4321, d) from dd) = 'absent review' and (select s.absent_count from submissions s, dd where s.team = 'ac' and s.work_date = d) = 2, '…attendance and the day''s count follow');
select t.check((select (admin_alerts() ->> 'review')::int from before43) = (select n - 1 from before43), '…and it leaves the waiting list');
select t.check((select verdict = 'absent' and reviewed_by is not null and present is false from dd, lateral duty_review(d, d) where worker_id = 4321), '…with who decided');
select t.check((select submit_attendance('ac', 'morning', '{4302}', d) from dd) = 'ok' and (select t.att(4321, d) from dd) = 'absent review', 'sending the list again does not undo it');
select t.check((select duty_review_set(4321, 'morning', d) from dd) = 'ok', 'undo');
select t.check((select t.att(4321, d) from dd) = 'present' and not exists (select 1 from duty_reviews where worker_id = 4321), '…puts everything back');
select t.check((select duty_review_set(4321, 'morning', d, 'absent') from dd) = 'ok' and (select duty_review_set(4321, 'morning', d, 'ok') from dd) = 'ok'
               and (select t.att(4321, d) from dd) = 'present', 'changing the mind to «fine»');
select t.check((select duty_review_set(4322, 'morning', d, 'ok') from dd) = 'ok' and (select t.att(4322, d) from dd) = 'present', '«fine» changes nothing');
-- دەستپێکردنی تۆمارنەکراو: کارە خۆکارەکە نەهاتوو دەنووسێت، سەرپەرشتیار دەتوانێت بڵێت «ئامادەبوو»
reset role;
select phone_auto_absent(d) from dd;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select t.att(4333, d) from dd) = 'absent auto', 'a refused start is an automatic absence');
select t.check((select duty_review_set(4333, 'morning', d, 'present') from dd) = 'ok' and (select t.att(4333, d) from dd) = 'present', '…until the admin says he was here');
select t.check((select duty_review_set(4333, 'morning', d) from dd) = 'ok' and (select t.att(4333, d) from dd) = 'absent auto', '…and back');
-- هاتووە بەڵام مۆبایلەکەی کار ناکات: چاودێر داوا دەکات، سەرپەرشتیار پەسەندی دەکات
reset role;
select t.person(4340, 'ac', 'مۆبایل شکاو'), t.person(4341, 'ac', 'بێ مۆبایلی نوێ', 'no_phone'), t.person(4342, 'ac', 'دەستی پێکردووە');
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
select '43000000-0000-4000-8000-0000000e4342', 4342, 'morning', d, (d + time '05:35') at time zone 'Asia/Baghdad' from dd;
delete from attendance a using dd where a.worker_id = 4342 and a.work_date = d;
insert into auth.users (id, email) values ('00000000-0000-0000-0043-000000004399', 'sup4399@test.local');
insert into profiles (id, role) values ('00000000-0000-0000-0043-000000004399', 'supervisor') on conflict (id) do update set role = 'supervisor';
insert into supervisor_teams (user_id, team) values ('00000000-0000-0000-0043-000000004399', 'ac');
set role authenticated;
select t.as_user('00000000-0000-0000-0043-000000004399');
select t.check((select request_correction(4340, 'morning', d, true, 'مۆبایلەکەی کار ناکات') from dd) = 'ok', 'came, but the phone is broken: the supervisor asks');
select t.check((select request_correction(4340, 'morning', d, true, 'مۆبایلەکەی کار ناکات') from dd) = 'duplicate', '…once');
select t.check((select request_correction(4341, 'morning', d, true, 'هات') from dd) = 'same', 'people on the supervisor''s list are present by default');
select t.check((select request_correction(4342, 'morning', d, true, 'هات') from dd) = 'same', '…and so is someone who started');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(review_correction((select max(id) from attendance_corrections where worker_id = 4340), true) = 'ok' and (select t.att(4340, d) from dd) = 'present', '…and the admin approves');
reset role;
select phone_auto_absent(d) from dd;
select t.check((select t.att(4340, d) from dd) = 'present', '…so he is not marked absent later');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
-- کەسێک لەو کاتەوە گۆڕیویەتی: گەڕاندنەوە دەستی لێ نادات
select t.check((select duty_review_set(4325, 'morning', d, 'absent') from dd) = 'ok', 'another verdict');
reset role;
update attendance a set present = true, note = 'دەستکاریی دەستی', marked_at = now() + interval '1 second' from dd where a.worker_id = 4325 and a.work_date = d;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select duty_review_set(4325, 'morning', d) from dd) = 'ok' and (select t.att(4325, d) from dd) = 'present دەستکاریی دەستی', 'a later change by somebody is kept');
select t.check((select duty_review_set(4307, 'morning', d, 'absent') from dd) = 'leave', 'not on a leave day');
select t.check((select duty_review_set(4321, 'morning', d + 30, 'ok') from dd) = 'invalid' and duty_review_set(999999, 'morning', current_date - 1, 'ok') = 'invalid', 'bad input');
reset role;
insert into closed_months (month) select date_trunc('month', d)::date from dd on conflict do nothing;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select duty_review_set(4326, 'morning', d, 'absent') from dd) = 'closed' and (select duty_review_set(4326, 'morning', d, 'ok') from dd) = 'ok', 'a closed month is not changed');
reset role;
delete from closed_months using dd where month = date_trunc('month', d)::date;

-- ── ئامادەیی ──
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table rd as select e ->> 'key' as key, (e ->> 'count')::int as n, e -> 'names' as names from jsonb_array_elements(launch_readiness()) e;
-- تەنها ١٥ ناوی یەکەم دەنێردرێت و ڕیزبەندیی پیت لە هەر سێرڤەرێک جیاوازە: هەموو ناوەکان بەراورد دەکرێن، نەک یەک ناو
reset role;
create temp table rx as
select 'workers_no_login' as key, w.name from workers w where w.active and w.job in ('worker', 'driver') and phone_state(w.id) = 'no_login'
union all
select 'workers_no_photo', w.name from workers w where w.active and w.job in ('worker', 'driver') and phone_state(w.id) = 'no_photo'
union all
select 'shifts_no_hours', tm.name || ' — ' || s.name from teams tm cross join shifts s
 where not exists (select 1 from team_shift_hours h where h.team = tm.key and h.shift = s.key and h.start_time is not null and h.end_time is not null)
   and exists (select 1 from workers w join worker_shifts ws on ws.worker_id = w.id
                where w.active and w.job in ('worker', 'driver') and coalesce(ws.team, w.team) = tm.key and ws.shift = s.key)
union all
select 'teams_no_area', tm.name from teams tm
 where not exists (select 1 from team_areas a where a.team = tm.key)
   and exists (select 1 from workers w where w.active and w.job in ('worker', 'driver') and w.team = tm.key
                 and not exists (select 1 from attendance_points ap where ap.worker_id = w.id)
                 and not exists (select 1 from send_places sp where sp.worker_id = w.id or sp.team = tm.key));
create or replace function t.rd_ok(p_key text) returns boolean language sql as $$
  select n = (select count(*) from rx where rx.key = p_key)
         and names = (select coalesce(jsonb_agg(x.name order by x.name), '[]') from (select rx.name from rx where rx.key = p_key order by rx.name limit 15) x)
    from rd where rd.key = p_key;
$$;
select t.check((select count(*) from rx where (key, name) in (('workers_no_login', 'نەچووەتە ژوورەوە'), ('workers_no_photo', 'بێ وێنە'))) = 2
               and t.rd_ok('workers_no_login') and t.rd_ok('workers_no_photo'), 'who is not ready, and why');
select t.check(exists (select 1 from rx where key = 'shifts_no_hours' and name = 'تیمی بێ کات — ' || (select name from shifts where key = 'morning'))
               and t.rd_ok('shifts_no_hours'), 'a shift without hours');
select t.check(exists (select 1 from rx where key = 'teams_no_area' and name = 'تیمی ئێستا')
               and not exists (select 1 from rx where key = 'teams_no_area' and name = 'تیمی کۆنترۆڵ')
               and t.rd_ok('teams_no_area'), 'a team without an area');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select (c ->> 'people')::int = (c ->> 'ready')::int + (c ->> 'no_phone')::int + (c ->> 'no_account')::int + (c ->> 'no_login')::int + (c ->> 'no_photo')::int
                       and (c ->> 'no_login')::int = (select n from rd where key = 'workers_no_login') from (select phone_ready_counts() as c) x), 'the numbers before switching on');
select t.check((select (c ->> 'people')::int = (select count(*) from workers w where w.active and w.job in ('worker', 'driver') and w.team = 'ac')
                       and (c ->> 'no_photo')::int = 1 and (c ->> 'no_login')::int = 1 from (select phone_ready_counts('ac') as c) x), '…and for one team');
select t.check((features() ->> 'late_minutes')::int = 30, 'late: 30 minutes unless changed');
select t.check(set_features('{"late_minutes": 1}') = 'ok', 'the admin changes it');
select t.check((features() ->> 'late_minutes')::int = 5, '…within a sensible range');
select t.check(set_features('{"late_minutes": 30}') = 'ok', '…and back');
select t.as_user('00000000-0000-0000-0043-000000004313');
select t.check(phone_ready_counts() is null, 'only the admin sees the numbers');
reset role;
select t.as_user('');
select t.check(retention_cleanup() ? 'start_attempts', 'old attempts are cleaned up');
update app_settings a set value = k.value from keep43 k where k.key = a.key;
