-- 🚦 قۆناغی ٢: یاسای ٣٠ خولەک، پاراستن لە وەستان، مۆبایلی نوێ، داخستنی دەوام، سویچی تیم، دەستپێکردن بۆ کەسێکی تر
-- (t.person، t.att، t.iss، t.ev، t.work لە 43_attendance_control_test.sql ـەوە دێن)
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep44 as select key, value from app_settings where key in ('features', 'phone_auto_since');
create temp table d4 as select max(x::date) as d from generate_series(iraq_now()::date - 6, iraq_now()::date - 1, interval '1 day') x where rest_day(x::date) is null;
grant select on d4 to authenticated;
create or replace function t.at(p_day date, p_time text) returns timestamptz language sql as $$ select (p_day + p_time::time) at time zone 'Asia/Baghdad' $$;
create or replace function t.dev(p_worker bigint) returns text language sql as $$ select 'phone-' || p_worker || '-aaaaaaaaaa' $$;
create or replace function t.uid(p_worker bigint) returns text language sql as $$ select '00000000-0000-0000-0043-' || lpad(p_worker::text, 12, '0') $$;
create or replace function t.sid(p_worker bigint, p_n int default 0) returns text language sql as $$ select '44000000-0000-4000-8000-' || lpad((p_worker * 10 + p_n)::text, 12, '0') $$;
-- ئەم کەسە خۆی لەم کاتەدا دەستی پێکرد → «ok» یان هۆکارەکە
create or replace function t.go(p_worker bigint, p_at timestamptz, p_n int default 0, p_shift text default 'morning', p_kind text default 'start') returns text language plpgsql as $$
declare r jsonb;
begin
  perform t.as_user(t.uid(p_worker));
  r := public.post_events_detail(jsonb_build_array(jsonb_build_object('id', '44000000-0000-4000-9000-' || lpad((p_worker * 100 + p_n * 10 + case p_kind when 'start' then 0 when 'end' then 1 else 2 end)::text, 12, '0'),
         'kind', p_kind, 'session', t.sid(p_worker, p_n), 'shift', p_shift, 'at', p_at, 'trusted', true, 'photo', p_worker || '/' || t.sid(p_worker, p_n) || '.jpg',
         'lat', 34.63, 'lng', 45.32, 'acc', 12)), t.dev(p_worker));
  return case when (r ->> 'n')::int = 1 then 'ok' else coalesce(r #>> '{skipped,0,reason}', r ->> 'n') end;
end $$;
-- ئەم هۆکارە لە لیستی پشکنیندایە؟
create or replace function t.has(p_worker bigint, p_day date, p_k text) returns boolean language sql as $$ select p_k = any (string_to_array(coalesce(t.iss(p_worker, p_day), ''), ',')) $$;
create or replace function t.auto_n(p_team text, p_day date) returns int language plpgsql security definer as $$
declare n int; m int; begin
  select count(*) into n from public.attendance a where a.team = p_team and a.work_date = p_day;
  perform public.phone_auto_absent(p_day);
  select count(*) into m from public.attendance a where a.team = p_team and a.work_date = p_day;
  return m - n; end $$;
create or replace function t.hours(p_team text, p_shift text, p_from timestamp, p_to timestamp) returns void language sql security definer as $$
  insert into public.team_shift_hours (team, shift, start_time, end_time) values (p_team, p_shift, p_from::time(0), p_to::time(0))
  on conflict (team, shift) do update set start_time = excluded.start_time, end_time = excluded.end_time, deadline = null;
$$;

-- ── سویچەکان ──
select t.check((select value ? 'late_is_absent' from app_settings where key = 'features') and (features() ->> 'late_minutes')::int = 30
               and (features() ->> 'outage_percent')::int = 50, 'the switches exist');
update app_settings set value = value - array['late_is_absent', 'outage_guard'] where key = 'features';
select t.check((select bool_and((features() ->> k)::boolean) from unnest(array['late_is_absent', 'outage_guard', 'new_phone_wait', 'auto_end', 'start_reminders', 'start_by_supervisor',
                                                                                'start_by_driver']) k), 'they are on unless the admin turns them off');
update app_settings set value = value || '{"self_attendance": false, "phone_auto_attendance": false, "device_lock": true, "face_reference": true, "location_tracking": true, "location_interval": 10,
  "checkin_selfie": true, "liveness": true, "face_match": true, "supervisor_map": true, "supervisor_tracking": true, "mismatch_alerts": true, "attendance_point": false, "absence_deadline": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(set_features('{"outage_percent": 99, "late_is_absent": "no"}') = 'ok', 'the admin changes the percentage');
select t.check((features() ->> 'outage_percent')::int = 90 and (features() ->> 'late_is_absent')::boolean, '…within a sensible range');
select t.check(set_features('{"outage_percent": 50}') = 'ok', '…and back');
reset role;

insert into teams (key, name, self_attendance) values ('pa', 'تیمی دوو', true), ('po', 'تیمی یەک', false), ('pn', 'تیمی شەو', true), ('pb', 'تیمی خۆکار', true), ('ph', 'تیمی وەستاو', true),
  ('pj', 'تیمی بڕیار', true), ('pk', 'تیمی بێ پاراستن', true), ('psa', 'بچووکی یەک', true), ('psb', 'بچووکی دوو', true), ('psc', 'بچووکی سێ', true),
  ('pt', 'تیمی ئێستا', true), ('pw', 'تیمی مۆبایلی نوێ', true), ('pe', 'تیمی کۆتایی', true), ('px', 'تیمی بێ کات', true);
select t.hours(k, 'morning', timestamp '2000-01-01 05:30', timestamp '2000-01-01 11:30') from unnest(array['pa', 'po', 'pb', 'ph', 'pj', 'pk']) k;
select t.hours('pa', 'evening', timestamp '2000-01-01 13:00', timestamp '2000-01-01 16:00'), t.hours('po', 'evening', timestamp '2000-01-01 13:30', timestamp '2000-01-01 16:30');
select t.hours('pn', 'evening', timestamp '2000-01-01 20:00', timestamp '2000-01-01 04:00');
select t.hours('psa', 'morning', timestamp '2000-01-01 14:00', timestamp '2000-01-01 18:00'), t.hours('psb', 'morning', timestamp '2000-01-01 14:30', timestamp '2000-01-01 18:00'),
       t.hours('psc', 'morning', timestamp '2000-01-01 19:00', timestamp '2000-01-01 21:00');
delete from team_shift_hours where team = 'px';

-- ── ڕۆژ و کاتی شەفت ──
select t.check((select bool_and(in_work_hours(k, s, x) = (shift_day(k, s, x) is not null))
                  from d4, (values ('pa', 'morning'), ('pn', 'evening'), ('px', 'morning')) v(k, s), generate_series(t.at(d, '00:00'), t.at(d, '00:00') + interval '2 days', interval '5 minutes') x),
               'the shift day follows exactly the working hours');
select t.check((select shift_day('pn', 'evening', t.at(d, '19:05')) = d and shift_day('pn', 'evening', t.at(d + 1, '02:00')) = d and shift_day('pn', 'evening', t.at(d + 1, '12:00')) is null from d4),
               'a night shift keeps its first day after midnight');
select t.check((select s.start_at = t.at(d, '20:00') and s.end_at = t.at(d + 1, '04:00') from d4, lateral shift_span('pn', 'evening', d) s), 'a night shift ends the next day');
select t.check((select s.start_at is null and s.end_at is null from d4, lateral shift_span('px', 'morning', d) s), 'no hours: no times');

-- ── ⏰ یاسای ٣٠ خولەک ──
select t.person(id, 'pa', 'کەسی ' || id) from generate_series(4401, 4418) id;
update workers set job = 'driver' where id in (4405, 4406);
set role authenticated;
select t.check(t.go(4401, (select t.at(d, '05:20') from d4)) = 'ok', 'before the shift');
select t.check(t.go(4402, (select t.at(d, '06:04') from d4)) = 'ok', 'pressed in time, the selfie took a few minutes');
select t.check(t.go(4403, (select t.at(d, '06:06') from d4)) = 'late', 'half an hour after the start: refused');
select t.check(t.go(4403, (select t.at(d, '06:06') from d4)) = 'late' and t.go(4403, (select t.at(d, '06:20') from d4), 0, 'morning', 'track') = 'late', '…and so is everything after it');
reset role;
select t.check(not exists (select 1 from duty_sessions where worker_id = 4403) and (select count(*) = 1 and min(reason) = 'late' from start_attempts where worker_id = 4403), '…no work session, one attempt');
select t.check((select t.att(4403, d) from d4) = 'absent auto', '…and he is absent');
select t.check((select t.iss(4403, d) is null and not t.has(4402, d, 'late') from d4), 'no «late» is left to decide');
select t.check((select t.att(4402, d) is null and t.att(4401, d) is null from d4), 'whoever came in time belongs to the supervisor''s list');
-- دووبارە دەستپێکردن
set role authenticated;
select t.check(t.go(4404, (select t.at(d, '05:30') from d4)) = 'ok' and t.go(4404, (select t.at(d, '05:50') from d4), 0, 'morning', 'end') = 'ok'
               and t.go(4404, (select t.at(d, '08:00') from d4), 1) = 'ok', 'he already worked in this shift: he may start again');
reset role;
-- سەیارەی گۆڕدراو
insert into vehicles (id, name) values (4401, 'ئۆتۆمبێلی تاقیکردنەوە');
insert into vehicle_swaps (driver_id, to_vehicle, work_date, status, start_at)
select w, 4401, d, 'approved', time '07:00' from d4, unnest(array[4405, 4406]) w;
-- لە تیمێکی ترەوە هێنراوە
update workers set team = 'po' where id = 4407;
insert into assignments (worker_id, work_date, shift, from_team, to_team, created_at) select 4407, d, 'morning', 'po', 'pa', t.at(d, '08:00') from d4;
-- وێنەکە لە کاتی خۆیدا نێردرا، درەنگ پەسەند کرا / دوای کاتەکە نێردرا
update workers set face_submitted_at = (select t.at(d, '05:20') from d4), face_reviewed_at = (select t.at(d, '06:20') from d4) where id = 4409;
update workers set face_submitted_at = (select t.at(d, '07:00') from d4), face_reviewed_at = (select t.at(d, '07:05') from d4) where id = 4410;
insert into leaves (worker_id, from_date, to_date, status) select 4414, d, d, 'approved' from d4;
set role authenticated;
select t.check(t.go(4405, (select t.at(d, '07:25') from d4)) = 'ok' and t.go(4406, (select t.at(d, '07:40') from d4)) = 'late', 'another vehicle with its own time: half an hour from that time');
select t.check(t.go(4407, (select t.at(d, '08:20') from d4)) = 'ok', 'brought from another team at 08:00: half an hour from then');
select t.check(t.go(4409, (select t.at(d, '06:45') from d4)) = 'ok' and t.go(4410, (select t.at(d, '07:10') from d4)) = 'late', 'waiting for the photo is not his fault, sending it late is');
select t.check(t.go(4414, (select t.at(d, '07:00') from d4)) = 'ok', 'on leave, but he came anyway: nobody was waiting for him at a time');
reset role;
select _late_absent(4414, 'pa', 'morning', d) from d4;
select t.check((select t.att(4414, d) is null from d4), '…and he is never absent on a day of leave');
-- لیستی چاودێر و بڕیارەکان
insert into auth.users (id, email) values ('00000000-0000-0000-0044-000000000001', 'sup44@test.local');
insert into profiles (id, role, name) values ('00000000-0000-0000-0044-000000000001', 'supervisor', 'چاودێری دوو') on conflict (id) do update set role = 'supervisor', name = excluded.name;
insert into supervisor_teams (user_id, team) values ('00000000-0000-0000-0044-000000000001', 'pa');
insert into attendance (worker_id, shift, work_date, team, present) select 4411, 'morning', d, 'pa', true from d4;
insert into attendance_corrections (worker_id, shift, work_date, team, present, reason, requested_by, status) select 4411, 'morning', d, 'pa', true, 'مۆبایل', '00000000-0000-0000-0044-000000000001', 'approved' from d4;
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select present is false and absent_note = auto_absent_note() from d4, lateral roster('pa', 'morning', d) where worker_id = 4403), 'the supervisor''s list has him as absent already');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select submit_attendance('pa', 'morning', '{4403}', d) from d4) = 'ok', 'the list is sent (yesterday''s: by the admin)');
select t.check(t.go(4408, (select t.at(d, '07:00') from d4)) = 'late', 'on the list as present by default, but he never started');
select t.check(t.go(4411, (select t.at(d, '08:00') from d4)) = 'ok', 'the admin already decided that he came: he may start');
reset role;
select t.check((select t.att(4408, d) from d4) = 'present', 'the supervisor''s list is not changed behind his back');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select kind from d4, lateral mismatch_report(d) where worker_id = 4408) = 'present_no_checkin', '…the admin sees the difference');
select t.check((select t.att(4403, d) from d4) = 'absent auto' and (select submit_attendance('pa', 'morning', '{}', d) from d4) = 'ok' and (select t.att(4403, d) from d4) = 'present',
               'in a team without the automatic switch the supervisor has the last word');
reset role;
-- پشوو، سویچی کوژاوە، چاودێر
insert into holidays (day, name) select d, 'پشووی تاقیکردنەوە' from d4;
select t.check((select start_until(4412, 'pa', 'morning', d) is null from d4), 'no limit on a holiday');
delete from holidays using d4 where day = d;
select t.check((select start_until(4412, 'pa', 'morning', d) = t.at(d, '06:00') from d4), 'the limit is half an hour after the start');
update workers set job = 'supervisor' where id = 4412;
select t.check((select start_until(4412, 'pa', 'morning', d) is null from d4), 'supervisors have no button and no limit');
update workers set job = 'worker' where id = 4412;
select t.check((select start_until(4412, 'po', 'morning', d) is null from d4), 'no limit in phase 1');
-- 🕌 تیمێک کە هەینی کار دەکات: هەمان یاسا
create temp table f4 as select max(x::date) as d from generate_series(iraq_now()::date - 28, iraq_now()::date - 8, interval '1 day') x
 where extract(isodow from x) = 5 and not month_closed(x::date) and not exists (select 1 from holidays h where h.day = x::date);
select t.check((select start_until(4412, 'pa', 'morning', d) is null from f4), 'a Friday off: no limit');
update teams set friday_from = (select d from f4) where key = 'pa';
select t.check((select start_until(4412, 'pa', 'morning', d) = t.at(d, '06:00') and start_too_late(4412, 'pa', 'morning', t.at(d, '06:06')) from f4), 'the team works on Fridays: the same half hour');
select _late_absent(4412, 'pa', 'morning', d) from f4;
select t.check((select t.att(4412, d) = 'absent auto' from f4), '…and absent after it');
delete from attendance using f4 where worker_id = 4412 and work_date = f4.d;
update teams set friday_from = null where key = 'pa';
update app_settings set value = value || '{"late_minutes": 45}' where key = 'features';
select t.check((select start_until(4412, 'pa', 'morning', d) = t.at(d, '06:15') from d4), 'the admin chooses the minutes');
update app_settings set value = value || '{"late_minutes": 30, "late_is_absent": false}' where key = 'features';
set role authenticated;
select t.check(t.go(4413, (select t.at(d, '08:00') from d4)) = 'ok', 'switched off: any time in the shift');
reset role;
select t.check((select t.has(4413, d, 'late') from d4), '…and then «late» is in the review list');
update app_settings set value = value || '{"late_is_absent": true}' where key = 'features';
select t.check((select not t.has(4413, d, 'late') from d4), '…which disappears with the rule');
-- کاتژمێری مۆبایل: دەڵێت لە کاتی خۆیدا بوو، بەڵام دوای کاتەکە گەیشت
select t.work(4415, d, '05:30', '11:30'), t.work(4416, d, '05:30', '11:30') from d4;
update duty_sessions set time_source = 'device', created_at = started_at + interval '50 minutes' where worker_id = 4415;
update duty_sessions set time_source = 'server', created_at = started_at + interval '50 minutes' where worker_id = 4416;
select t.check((select t.iss(4415, d) = 'sent_late' and t.iss(4416, d) is null from d4), 'a start by the phone''s own clock that arrived after the limit is shown to the admin');

-- ── 🎚 ئامادەبوونی خۆکار بۆ یەک تیم ──
select t.person(id, 'pb', 'خۆکار ' || id) from generate_series(4421, 4427) id;
select t.check((select not auto_team('pb') and t.auto_n('pb', d) = 0 from d4), 'not automatic yet');
update teams set phone_auto = true where key = 'pb';
select t.check((select auto_since > iraq_now() - interval '1 minute' from teams where key = 'pb') and auto_team('pb') and not auto_team('pa'), 'only this team, and it remembers since when');
select t.check((select t.auto_n('pb', d) = 0 from d4), 'finished shifts are not touched');
update teams set phone_auto = true where key = 'po';
select t.check(not auto_team('po'), 'a team in phase 1 cannot be automatic');
update teams set phone_auto = false where key = 'po';
update teams set auto_since = iraq_now() - interval '30 days', self_since = iraq_now() - interval '30 days' where key ~ '^p';
set role authenticated;
select t.check((select string_agg(t.go(w, t.at(d, '05:30')), ',') from d4, unnest(array[4421, 4422, 4423, 4424]) w) = 'ok,ok,ok,ok', 'four of seven start');
reset role;
select t.check((select string_agg(t.att(w, d), ',') from d4, unnest(array[4421, 4422, 4423, 4424]) w) = 'present,present,present,present', '…and are present by themselves');
select t.check((select t.auto_n('pb', d) = 3 and t.att(4425, d) = 'absent auto' and t.att(4427, d) = 'absent auto' from d4), 'the others are absent');
select t.check((select t.auto_n('pb', d) = 0 from d4), '…once');
set role authenticated;
select t.check(t.go(4425, (select t.at(d, '05:40') from d4)) = 'ok' and t.go(4426, (select t.at(d, '07:00') from d4)) = 'late', 'a start without internet arrives later; a late one is still late');
reset role;
select t.check((select t.att(4425, d) = 'present' and t.att(4426, d) = 'absent auto' from d4), '…in time: present, late: absent');
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select string_agg(key || ':' || self_attendance || ':' || phone_auto, ',' order by key) from my_teams()) = 'pa:true:false', 'the supervisor''s phone knows the mode of his team');
reset role;

-- ئێستا: کەی بە ئامادەنەبوو دەنووسرێت؟ (لە ڕۆژی پشوودا هیچ نانووسرێت)
-- (پاراستن لە وەستان کوژاوە: تیمەکانی 05:30 لەوانەیە لە هەمان کاتدا بن)
select t.person(4428, 'pt', 'ئێستا');
update app_settings set value = value || '{"outage_guard": false}' where key = 'features';
update teams set phone_auto = true where key = 'pt';
update teams set auto_since = iraq_now() - interval '30 days' where key = 'pt';
select t.hours('pt', 'morning', iraq_now()::timestamp - interval '34 minutes', iraq_now()::timestamp + interval '3 hours');
select phone_auto_absent();
create or replace function t.cur() returns date language sql security definer as $$ select public.shift_day('pt', 'morning', now()) $$;   -- ڕۆژی شەفتی ئێستا
create or replace function t.free(p_day date) returns boolean language sql security definer as $$ select public.rest_day(p_day) is not null $$;
create or replace function t.now_row(p_worker bigint) returns boolean language sql security definer as $$   -- تۆماری شەفتی ئێستا (نەک هی دوێنێ)
  select exists (select 1 from public.attendance a where a.worker_id = p_worker and a.work_date = public.shift_day('pt', 'morning', now())) $$;
select t.check(not t.now_row(4428), 'nobody is absent before his time is over');
select t.hours('pt', 'morning', iraq_now()::timestamp - interval '36 minutes', iraq_now()::timestamp + interval '3 hours');
update app_settings set value = value || '{"late_is_absent": false}' where key = 'features';
select phone_auto_absent();
select t.check(not t.now_row(4428), 'without the rule: only after the shift');
update app_settings set value = value || '{"late_is_absent": true}' where key = 'features';
select phone_auto_absent();
select t.check(t.now_row(4428) = (rest_day(shift_day('pt', 'morning', now())) is null), 'with the rule: 35 minutes after the start');
update teams set phone_auto = false where key = 'pt';
update app_settings set value = value || '{"outage_guard": true}' where key = 'features';

select t.check((select t.auto_n('pb', d) = 0 from f4), 'a Friday off: nobody is marked');
update teams set friday_from = (select d from f4) where key = 'pb';
select t.work(4421, d, '05:30', '11:30'), t.work(4422, d, '05:30', '11:30'), t.work(4423, d, '05:30', '11:30'), t.work(4424, d, '05:30', '11:30') from f4;
select t.check((select t.auto_n('pb', d) = 3 and t.att(4425, d) = 'absent auto' from f4), 'the team works on Fridays: who did not start is absent');
delete from attendance using f4 where team = 'pb' and work_date = f4.d;
delete from duty_sessions using f4 where worker_id between 4421 and 4427 and work_date = f4.d;
update teams set friday_from = null where key = 'pb';

-- ── 🛟 پاراستن لە وەستان ──
select t.person(id, 'ph', 'وەستاو ' || id) from generate_series(4431, 4435) id;
update teams set phone_auto = true where key in ('ph', 'pj', 'pk', 'psa', 'psb', 'psc');
update teams set auto_since = iraq_now() - interval '30 days' where key ~ '^p';
set role authenticated;
select t.check(t.go(4431, (select t.at(d, '05:31') from d4)) = 'ok', 'only one of five starts');
reset role;
select t.check((select t.auto_n('ph', d) = 0 from d4), 'nobody is marked absent');
select t.check((select expected = 5 and started = 1 and cardinality(people) = 5 and decision is null from auto_holds, d4 where team = 'ph' and work_date = d), 'the shift waits for the admin');
select phone_auto_absent(d) from d4;
select t.check((select count(*) from staff_notices n, d4 where n.key = 'hold-' || d || '-ph-morning') = (select count(*) from profiles where role = 'admin')
               and (select bool_and(type = 'holds' and red and body like '%4 کەس%') from staff_notices n, d4 where n.key = 'hold-' || d || '-ph-morning'), 'each admin is told once');
select t.check((admin_alerts_data() ->> 'holds')::int = (select count(*) from auto_holds where decision is null) and (admin_alerts_data() ->> 'holds')::int >= 1, 'and it is on the alerts');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select jsonb_array_length(h -> 'people') = 4 and h ->> 'team_name' = 'تیمی وەستاو' and (h ->> 'expected')::int = 5 and h ->> 'closed' = 'false'
                  from jsonb_array_elements(auto_holds_open()) h where h ->> 'team' = 'ph'), 'with the names');
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check(auto_holds_open() = '[]' and (select auto_hold_decide('ph', 'morning', d, '{}') from d4) = 'forbidden', 'only the admin decides');
select t.check((select string_agg(t.go(w, t.at(d, '05:35')), ',') from d4, unnest(array[4432, 4433]) w) = 'ok,ok', 'the internet is back: two more starts arrive');
reset role;
select t.check((select t.auto_n('ph', d) = 2 and t.att(4434, d) = 'absent auto' and t.att(4433, d) = 'present' from d4), 'now it is a normal shift');
select t.check((select decision = 'released' and started = 3 from auto_holds, d4 where team = 'ph' and work_date = d) and not exists (select 1 from staff_notices n, d4 where n.key = 'hold-' || d || '-ph-morning'),
               '…and the question disappears');
-- بڕیار
select t.person(id, 'pj', 'بڕیار ' || id) from generate_series(4441, 4445) id;
select phone_auto_absent(d) from d4;
select t.check(exists (select 1 from auto_holds where team = 'pj' and decision is null) and not exists (select 1 from attendance where team = 'pj'), 'nobody could start');
insert into closed_months (month) select date_trunc('month', d)::date from d4 on conflict do nothing;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select auto_hold_decide('pj', 'morning', d, '{4442}') from d4) = 'closed', 'not in a closed month');
reset role;
delete from closed_months using d4 where month = date_trunc('month', d)::date;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select auto_hold_decide('pj', 'morning', d, '{4442, 4443, 4401}') from d4) = 'ok', 'the admin says who did not come');
select t.check((select auto_hold_decide('pj', 'morning', d, '{}') from d4) = 'done' and (select auto_hold_decide('pa', 'morning', d, '{}') from d4) = 'not_found', '…once');
reset role;
select t.check((select string_agg(coalesce(t.att(w, d), '-'), ',' order by w) from d4, unnest(array[4441, 4442, 4443, 4444, 4445]) w)
               = (select 'present,absent ' || hold_absent_note() || ',absent ' || hold_absent_note() || ',present,present'), '…the others were there');
select t.check((select decision = 'decided' and decided_by_name is not null from auto_holds where team = 'pj'), 'who decided is kept');
select t.check((select t.auto_n('pj', d) = 0 from d4), 'the automatic run respects it');
set role authenticated;
select t.check(t.go(4442, (select t.at(d, '05:33') from d4)) = 'ok', 'his phone had recorded the start');
reset role;
select t.check((select t.att(4442, d) = 'present' and t.att(4443, d) like 'absent%' from d4), '…so he was there after all');
-- سویچی پاراستن کوژاوە
select t.person(id, 'pk', 'بێ پاراستن ' || id) from generate_series(4446, 4449) id;
update app_settings set value = value || '{"outage_guard": false}' where key = 'features';
select t.check((select t.auto_n('pk', d) = 4 from d4), 'switched off: everybody is absent');
select t.check(not exists (select 1 from auto_holds where team = 'pk'), '…and nothing is held');
update app_settings set value = value || '{"outage_guard": true}' where key = 'features';
-- شەفتی بچووک: لەگەڵ شەفتەکانی هەمان کات
select t.person(id, k, 'بچووک ' || id) from (values (4451, 'psa'), (4452, 'psa'), (4453, 'psb'), (4454, 'psb'), (4455, 'psc'), (4456, 'psc')) v(id, k);
select phone_auto_absent(d) from d4;
select t.check((select string_agg(team, ',' order by team) from auto_holds where team ~ '^ps') = 'psa,psb', 'two small shifts at the same time where nobody started: held');
select t.check((select t.att(4455, d) = 'absent auto' and t.att(4456, d) = 'absent auto' from d4), 'one small shift alone says nothing: normal');
set role authenticated;
select t.check((select t.go(4451, t.at(d, '14:10')) from d4) = 'ok' and (select t.go(4452, t.at(d, '14:10')) from d4) = 'ok', 'everybody of a held shift arrives');
reset role;
select phone_auto_absent(d) from d4;
select t.check((select decision from auto_holds where team = 'psa') = 'released' and (select t.att(4453, d) = 'absent auto' from d4), '…nothing is left to decide');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(backup_index()::text like '%auto_holds%', 'the decisions are in the backup');
reset role;

-- ── 📱 مۆبایلی نوێ ──
select t.person(id, 'pw', 'مۆبایلی نوێ ' || id) from generate_series(4461, 4466) id;
select t.hours('pw', 'morning', iraq_now()::timestamp - interval '20 minutes', iraq_now()::timestamp + interval '3 hours');
update teams set phone_auto = true where key = 'pw';
update teams set auto_since = iraq_now() - interval '30 days' where key = 'pw';
create temp table td as select shift_day('pw', 'morning', now()) as d;
grant select on td to authenticated;
set role authenticated;
select t.as_user(t.uid(4461));
select t.check(request_new_device() = 'ok' and request_new_device() = 'ok', 'he has a new phone');
reset role;
select t.check(phone_state(4461) = 'new_phone' and (select count(*) from start_attempts where worker_id = 4461 and reason = 'new_phone') = 1, 'he waits for the admin');
select t.check((select not phone_auto_on(4461, 'pw', 'morning', d) and phone_auto_on(4462, 'pw', 'morning', d) from td), '…so he is not automatic today');
select t.check((select t.iss(4461, d) from td) = 'refused', 'the admin sees that he tried');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select string_agg(worker_id::text || ':' || phone_state, ',' order by worker_id) from td, lateral roster('pw', 'morning', d) where not has_phone) = '4461:new_phone', 'he is on the supervisor''s list');
select t.check((select (phone_ready_counts('pw') ->> 'new_phone')::int = 1 and (phone_ready_counts('pw') ->> 'ready')::int = 5), 'and in the numbers');
reset role;
update app_settings set value = value || '{"new_phone_wait": false}' where key = 'features';
select t.check(phone_state(4461) = 'ready' and (select phone_auto_on(4461, 'pw', 'morning', d) from td), 'switched off: as before');
update app_settings set value = value || '{"new_phone_wait": true}' where key = 'features';
-- کاتەکە تەواو بوو: ٤٤٦١ پێشتر داوای کردبوو، ٤٤٦٢ ئێستا داوا دەکات
select t.hours('pw', 'morning', iraq_now()::timestamp - interval '70 minutes', iraq_now()::timestamp + interval '3 hours');
update td set d = shift_day('pw', 'morning', now());
update start_attempts set at = now() - interval '45 minutes', work_date = (select d from td) where worker_id = 4461;
update profiles set device_request_at = now() - interval '45 minutes' where worker_id = 4461;
set role authenticated;
select t.as_user(t.uid(4462));
select t.check(request_new_device() = 'ok', 'somebody else asks after the time is over');
reset role;
select t.check((select phone_auto_on(4462, 'pw', 'morning', d) and not phone_auto_on(4461, 'pw', 'morning', d) from td), '…that does not save him');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(reset_device(t.uid(4461)::uuid) = 'ok' and reset_device(t.uid(4462)::uuid) = 'ok', 'the admin allows both phones');
select t.as_user(t.uid(4461));
select t.check(bind_device(t.dev(4461)) = 'ok', 'the first signs in on the new phone');
select t.as_user(t.uid(4462));
select t.check(bind_device(t.dev(4462)) = 'ok', '…and the second');
reset role;
select t.check((select start_until(4461, 'pw', 'morning', d) is null from td) and (start_until(4462, 'pw', 'morning', (select d from td)) is not null) = (rest_day((select d from td)) is null), 'the one who asked in time may start');
set role authenticated;
select t.check(t.go(4461, now()) = 'ok', '…over an hour after the start');
select t.check(t.go(4462, now()) = case when (select rest_day(d) is null from td) then 'late' else 'ok' end, '…the other may not');
reset role;
select t.check((select t.att(4461, d) from td) = 'present', 'present');

-- ── 🏁 کۆتایی لە لایەن سێرڤەرەوە ──
select t.person(id, 'pe', 'کۆتایی ' || id) from generate_series(4471, 4474) id;
select t.person(4475, 'px', 'بێ کات'), t.person(4476, 'px', 'بێ کاتی نوێ');
select t.work(4471, d, '05:30', '08:00', false) from d4;   -- مۆبایلەکە لە ٨:٠٠ وەستا
select t.hours('pe', 'morning', timestamp '2000-01-01 05:30', timestamp '2000-01-01 11:30');
insert into duty_sessions (id, worker_id, shift, work_date, started_at) values (t.sid(4475)::uuid, 4475, 'morning', iraq_now()::date - 1, now() - interval '21 hours'), (t.sid(4476)::uuid, 4476, 'morning', iraq_now()::date, now() - interval '19 hours');
insert into locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy) values (gen_random_uuid(), t.sid(4475)::uuid, 4475, 'track', now() - interval '17 hours', 34.6, 45.3, 10);
update app_settings set value = value || '{"auto_end": false}' where key = 'features';
select duty_auto_end();
select t.check((select bool_and(ended_at is null) from duty_sessions where worker_id in (4471, 4475, 4476)), 'switched off: they stay open');
update app_settings set value = value || '{"auto_end": true}' where key = 'features';
select duty_auto_end();
select t.check((select ended_at = t.at(d, '11:30') and end_auto and not ended_early from duty_sessions, d4 where worker_id = 4471), 'a forgotten session ends with the shift');
select t.check((select end_auto and ended_at = (select max(l.recorded_at) from locations l where l.worker_id = 4475) from duty_sessions where worker_id = 4475) and (select ended_at is null from duty_sessions where worker_id = 4476),
               'without hours: after 20 hours, at the last sign of life');
select t.check((select t.iss(4471, d) from d4) = 'lost', 'the admin still sees that the phone was lost');
select t.check((select kind = 'silent' and minutes = 210 from d4, lateral location_gaps_all(d) where worker_id = 4471), '…and since when');
set role authenticated;
select t.as_user(t.uid(4471));
select t.check(post_events((select jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'end', 'session', s.id, 'shift', 'morning', 'at', t.at(d, '09:15'), 'trusted', true, 'reason', 'sick'))
                              from duty_sessions s, d4 where s.worker_id = 4471), t.dev(4471)) = 1, 'his phone sends the real end later');
reset role;
select t.check((select ended_at = t.at(d, '09:15') and not end_auto and ended_early from duty_sessions, d4 where worker_id = 4471), '…which replaces it');
-- شەفتی ئێستا: ١٠ خولەک دوای کۆتایی
select t.hours('pe', 'morning', iraq_now()::timestamp - interval '3 hours', iraq_now()::timestamp - interval '9 minutes');
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
select t.sid(4472)::uuid, 4472, 'morning', (iraq_now() - interval '3 hours')::date, now() - interval '3 hours';
select duty_auto_end();
select t.check((select ended_at is null from duty_sessions where worker_id = 4472), 'ten minutes to press the button himself');
select t.hours('pe', 'morning', iraq_now()::timestamp - interval '3 hours', iraq_now()::timestamp - interval '11 minutes');
select duty_auto_end();
select t.check((select end_auto and abs(extract(epoch from ended_at - (now() - interval '11 minutes'))) < 5 from duty_sessions where worker_id = 4472), '…then the server does');

-- ── 🤝 دەستپێکردن بۆ کەسێکی تر ──
select t.person(4481, 'pa', 'بێ مۆبایلی یەک', 'no_account'), t.person(4482, 'pa', 'بێ مۆبایلی دوو', 'no_account'), t.person(4483, 'pa', 'مۆبایلدار'), t.person(4484, 'pa', 'شۆفێری تیم', 'ready', 'driver'),
       t.person(4485, 'po', 'هی تیمی یەک', 'no_account'), t.person(4486, 'pb', 'هی تیمی خۆکار', 'no_account'), t.person(4487, 'pa', 'لە مۆڵەتی دوو', 'no_account'), t.person(4488, 'pa', 'درەنگ', 'no_account'),
       t.person(4489, 'pb', 'شۆفێری تیمێکی تر', 'ready', 'driver'), t.person(4490, 'pa', 'بۆ شۆفێر', 'no_account'), t.person(4491, 'px', 'تیمی بێ کات', 'no_account');
insert into leaves (worker_id, from_date, to_date, status) select 4487, d, d, 'approved' from d4;
insert into supervisor_teams (user_id, team) values ('00000000-0000-0000-0044-000000000001', 'pb'), ('00000000-0000-0000-0044-000000000001', 'po'), ('00000000-0000-0000-0044-000000000001', 'px');
create or replace function t.sf(p_worker bigint, p_at timestamptz, p_n int default 0, p_shift text default 'morning', p_photo text default null) returns text language sql as $$
  select public.start_for(t.sid(p_worker, p_n)::uuid, p_worker, p_shift, p_at, true, 34.63, 45.32, 14, coalesce(p_photo, p_worker || '/' || t.sid(p_worker, p_n) || '.jpg'), false,
                          (select p.device_id from public.profiles p where p.id = auth.uid()));
$$;
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select t.sf(4481, t.at(d, '05:45')) from d4) = 'ok', 'the supervisor starts for someone without a phone');
select t.check((select t.sf(4481, t.at(d, '05:45')) from d4) = 'ok' and (select t.sf(4481, t.at(d, '05:50'), 1) from d4) = 'started', 'sent twice: once; a second start: already started');
select t.check((select t.sf(4483, t.at(d, '05:45')) from d4) = 'ok' and (select t.sf(4486, t.at(d, '05:45')) from d4) = 'ok', 'a person whose phone is at home; a person of an automatic team');
select t.check((select t.sf(4488, t.at(d, '06:30')) from d4) = 'late', 'the same half hour');
select t.check((select t.sf(4485, t.at(d, '05:45')) from d4) = 'phase1' and (select t.sf(4482, t.at(d, '15:00')) from d4) = 'hours' and (select t.sf(4491, t.at(d, '05:45')) from d4) = 'no_hours'
               and (select t.sf(4487, t.at(d, '05:45')) from d4) = 'leave' and (select t.sf(4482, t.at(d, '05:45'), 0, 'morning', '4481/x.jpg') from d4) = 'no_photo'
               and t.sf(4482, now() - interval '9 days') = 'too_old' and (select t.sf(4482, t.at(d, '05:45'), 0, 'evening') from d4) = 'forbidden'
               and start_for(null, 4482, 'morning') = 'invalid' and start_for(t.sid(4401)::uuid, 4482, 'morning') = 'invalid', 'every other answer has its reason');
reset role;
select t.check((select s.started_by = '00000000-0000-0000-0044-000000000001' and s.started_by_name = 'چاودێری دوو' and s.photo = '4481/' || s.id || '.jpg' and s.started_at = t.at(d, '05:45')
                       and (select count(*) from locations l where l.session_id = s.id and l.kind = 'start' and l.lat = 34.63) = 1 from duty_sessions s, d4 where s.worker_id = 4481), 'with the photo, the place and who did it');
select t.check((select t.att(4486, d) = 'present' and t.att(4488, d) = 'absent auto' and not exists (select 1 from duty_sessions where worker_id = 4488) from d4), 'present in the automatic team; late is absent');
select duty_auto_end();
select t.check((select ended_at = t.at(d, '11:30') and end_auto from duty_sessions, d4 where worker_id = 4481), 'the server ends it');
select t.check((select t.iss(4481, d) = 'sent_late' from d4), 'a start that reached the server a day later is always shown');
update duty_sessions set created_at = started_at where worker_id in (4481, 4483);
select t.check((select t.iss(4481, d) is null and t.iss(4483, d) = 'other_phone' from d4), 'no false alarms; a person with a working phone is shown to the admin');
select t.check((select i ->> 'by' from d4, lateral _duty_issues(d, d) x, jsonb_array_elements(x.issues) i where x.worker_id = 4483) = 'چاودێری دوو', '…with who did it');
select t.check(not exists (select 1 from d4, lateral location_gaps_all(d) where worker_id in (4481, 4483)), 'no phone, no missing route');
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select started_by from d4, lateral roster('pa', 'morning', d) where worker_id = 4481) = 'چاودێری دوو' and (select started_by from d4, lateral roster('pa', 'morning', d) where worker_id = 4401) is null, 'the list says so');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select string_agg(worker_id || ':' || coalesce(started_by, '-'), ',' order by worker_id) from d4, lateral duty_overview('pa', d) where worker_id in (4401, 4481)) = '4401:-,4481:چاودێری دوو', '…and so does the map page');
select t.as_user('00000000-0000-0000-0044-000000000001');
-- وێنەکە
insert into storage.objects (bucket_id, name) values ('selfies', '4482/x.jpg');
select t.check(t.err($$insert into storage.objects (bucket_id, name) values ('selfies', '4311/x.jpg')$$) is not null and t.err($$insert into storage.objects (bucket_id, name) values ('selfies', 'x/x.jpg')$$) is not null,
               'photos only for people he may start for');
-- شۆفێر
select t.as_user(t.uid(4484));
select t.check((select t.sf(4490, t.at(d, '05:50')) from d4) = 'ok', 'the driver starts for someone of his team');
select t.check(start_for(gen_random_uuid(), 4482, 'morning', p_photo => '4482/x.jpg', p_device => 'another-phone-0000') = 'other_device', '…from his own phone only');
select t.check((select t.sf(4484, t.at(d, '05:50')) from d4) = 'forbidden' and (select t.sf(4486, t.at(d, '05:50'), 1) from d4) = 'forbidden', 'not for himself, not for another team');
insert into storage.objects (bucket_id, name) values ('selfies', '4490/x.jpg'), ('selfies', '4484/x.jpg');
select t.check(t.err($$insert into storage.objects (bucket_id, name) values ('selfies', '4486/x.jpg')$$) is not null, '…and no photos either');
select t.as_user(t.uid(4401));
select t.check((select t.sf(4482, t.at(d, '05:50')) from d4) = 'forbidden' and (select count(*) from start_people()) = 0, 'a worker cannot');
reset role;
select t.person(4479, 'pa', 'بێ مۆبایلی ڕاستەقینە', 'no_phone');
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select t.sf(4479, t.at(d, '05:50')) from d4) = 'forbidden', 'nobody photographs a person without a phone: the supervisor marks him on the list');
select t.as_user(t.uid(4484));
select t.check((select t.sf(4479, t.at(d, '05:50')) from d4) = 'forbidden' and not exists (select 1 from start_people() where worker_id = 4479), '…nor the driver, and he is not on his list');
select t.as_user(t.uid(4401));
reset role;
update app_settings set value = value || '{"start_by_supervisor": false, "start_by_driver": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select t.sf(4482, t.at(d, '05:50')) from d4) = 'forbidden', 'switched off for supervisors');
select t.as_user(t.uid(4484));
select t.check((select t.sf(4482, t.at(d, '05:50')) from d4) = 'forbidden', '…and drivers');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select t.sf(4482, t.at(d, '05:50')) from d4) = 'ok', 'the admin always can');
reset role;
update app_settings set value = value || '{"start_by_supervisor": true, "start_by_driver": true, "auto_end": false}' where key = 'features';
select duty_auto_end();
select t.check((select end_auto from duty_sessions where worker_id = 4490), 'nobody else can end it: the switch does not matter');
update app_settings set value = value || '{"auto_end": true}' where key = 'features';

-- لیستی شۆفێر و ئەمڕۆ
select t.person(id, 'pt', 'ئەمڕۆ ' || id, s, j) from (values (4492, 'ready', 'driver'), (4493, 'no_account', 'worker'), (4494, 'ready', 'worker')) v(id, s, j);
select t.hours('pt', 'morning', iraq_now()::timestamp - interval '10 minutes', iraq_now()::timestamp + interval '3 hours');
delete from attendance where worker_id = 4428;
set role authenticated;
select t.as_user(t.uid(4492));
select t.check((select string_agg(worker_id || ':' || phone_state, ',' order by ord) from start_people() with ordinality as x(worker_id, name, job, shift, shift_name, phone_state, start_until, ord))
               in ('4493:no_account,4494:ready,4428:ready', '4493:no_account,4428:ready,4494:ready'), 'people whose app is not ready come first');
select t.check((select bool_and(coalesce(abs(extract(epoch from start_until - (now() + interval '20 minutes'))) < 5, t.free(t.cur()))) from start_people()), 'with the time that is left');
select t.check(t.sf(4493, now()) = 'ok', 'he starts one of them');
select t.check(not exists (select 1 from start_people() where worker_id = 4493), '…who leaves the list');
select t.check(request_locate(4493) = -1, 'a driver cannot ask where he is');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(request_locate(4493) = -2, 'he has no phone to ask');
select t.as_user(t.uid(4494));
select t.check((select status = 'pending' and day = iraq_now()::date and started_at is null and coalesce(abs(extract(epoch from start_until - (now() + interval '20 minutes'))) < 5,
                       t.free(day) or day <> t.cur()) from my_today()), 'the worker sees until when he can start');
select t.check(t.go(4494, now()) = 'ok', 'he starts');
select t.check((select started_at is not null and started_by is null and start_until is null from my_today()) or iraq_now()::date <> t.cur(), '…no limit any more');
reset role;

-- ── 👥 کەسێک لە دوو تیمدا ──
select t.person(4495, 'po', 'دوو تیم'), t.person(4496, 'pa', 'دوو تیمی تر'), t.person(4497, 'po', 'یەک تیم');
insert into worker_shifts (worker_id, shift, team, monthly_salary) values (4495, 'evening', 'pa', 100000), (4496, 'evening', 'po', 100000);
set role authenticated;
select t.as_user(t.uid(4495));
select t.check((me() #>> '{worker,self_attendance}')::boolean and (select string_agg(s ->> 'key' || ':' || (s ->> 'self') || ':' || (s ->> 'start'), ',' order by s ->> 'key') from jsonb_array_elements(me() #> '{worker,shifts}') s)
               = 'evening:true:13:00,morning:false:05:30', 'the button is for the shift whose team is in phase 2');
select t.as_user(t.uid(4496));
select t.check((me() #>> '{worker,self_attendance}')::boolean and (select string_agg(s ->> 'key' || ':' || (s ->> 'self') || ':' || (s ->> 'start'), ',' order by s ->> 'key') from jsonb_array_elements(me() #> '{worker,shifts}') s)
               = 'evening:false:13:30,morning:true:05:30', '…with the hours of the right team');
select t.as_user(t.uid(4497));
select t.check(not (me() #>> '{worker,self_attendance}')::boolean, 'phase 1 only: no button');
reset role;

-- ── ⏰ کاتەکانی هەفتەی داهاتوو بۆ مۆبایلەکە (داخستنی دوگمە و بیرخستنەوە بێ ئینتەرنێت) ──
select t.person(4501, 'pa', 'کاتەکانم'), t.person(4502, 'po', 'قۆناغی یەک');
insert into worker_shifts (worker_id, shift) values (4501, 'evening');
insert into leaves (worker_id, shift, from_date, to_date, status) values (4501, 'evening', iraq_now()::date + 2, iraq_now()::date + 3, 'approved');
create temp table w4 as   -- ئەوەی چاوەڕێ دەکرێت: ڕۆژانی کار، بێ مۆڵەتەکە، کە هێشتا تەواو نەبوون
  select x::date as d, v.s, t.at(x::date, v.f) as at, t.at(x::date, v.u) as until, t.at(x::date, v.e) as fin
    from generate_series(iraq_now()::date - 1, iraq_now()::date + 7, interval '1 day') x, (values ('morning', '05:30', '06:00', '11:30'), ('evening', '13:00', '13:30', '16:00')) v(s, f, u, e)
   where rest_day(x::date) is null and t.at(x::date, v.e) > now() and not (v.s = 'evening' and x::date between iraq_now()::date + 2 and iraq_now()::date + 3);
grant select on w4 to authenticated;
create or replace function t.starts() returns table (day date, shift text, at timestamptz, until timestamptz, fin timestamptz, started boolean) language sql as $$
  select (e ->> 'day')::date, e ->> 'shift', (e ->> 'at')::timestamptz, (e ->> 'until')::timestamptz, (e ->> 'end')::timestamptz, (e ->> 'started')::boolean
    from jsonb_array_elements(public.my_starts() -> 'starts') e $$;
set role authenticated;
select t.as_user(t.uid(4501));
select t.check((select count(*) from w4) > 3 and not exists (select day, shift, at, until, fin from t.starts() except select d, s, at, until, fin from w4)
               and not exists (select d, s, at, until, fin from w4 except select day, shift, at, until, fin from t.starts()), 'every working shift of the week, without days off and leave, with its limit');
select t.check((select bool_and(not started) from t.starts()) and (my_starts() ->> 'from')::date = iraq_now()::date - 1 and (my_starts() ->> 'to')::date = iraq_now()::date + 7 and (my_starts() ->> 'late')::int = 30
               and (my_starts() #>> '{starts,0,name}') is not null, 'not started yet; the phone knows which days it covers');
reset role;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select count(*) > 5 and bool_and(r.start_until is not distinct from public.start_until(r.worker_id, 'pa', 'morning', iraq_now()::date))
                       and (rest_day(iraq_now()::date) is not null or count(r.start_until) > 0) from roster('pa', 'morning') r where r.lent_to is null)
               and (select bool_and(r.start_until is null) from d4, lateral roster('pa', 'morning', d) r), 'the supervisor''s list has the last time of everyone today; an old day has none');
select t.as_user(t.uid(4501));
insert into duty_sessions (id, worker_id, shift, work_date, started_at) select t.sid(4501)::uuid, 4501, s, d, at from w4 order by at limit 1;
insert into attendance (worker_id, shift, work_date, team, present) select 4501, s, d, 'pa', true from w4 order by at offset 1 limit 1;
insert into attendance_corrections (worker_id, shift, work_date, team, present, reason, requested_by, status)
select 4501, s, d, 'pa', true, 'مۆبایل', '00000000-0000-0000-0044-000000000001', 'approved' from w4 order by at offset 1 limit 1;
set role authenticated;
select t.check((select string_agg(started || ':' || (until is null), ',' order by at) from (select * from t.starts() order by at limit 3) x) = 'true:true,false:true,false:false',
               'a started shift and one that the admin already decided have no limit any more');
reset role;
delete from duty_sessions where worker_id = 4501;
delete from attendance where worker_id = 4501;
delete from attendance_corrections where worker_id = 4501;
update app_settings set value = value || '{"late_is_absent": false}' where key = 'features';
set role authenticated;
select t.check((select count(*) = (select count(*) from w4) and bool_and(until is null) from t.starts()), 'the rule is off: only the reminders are left');
reset role;
update app_settings set value = value || '{"late_is_absent": true}' where key = 'features';
update workers set job = 'supervisor' where id = 4501;
set role authenticated;
select t.check((select count(*) = 0 from t.starts()), 'a supervisor has no button');
select t.as_user(t.uid(4502));
select t.check((select count(*) = 0 from t.starts()), 'nor does a worker in phase 1');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) = 0 from t.starts()), 'nor the admin');
reset role;

-- ── ⏳ ئاگاداری: کێ هێشتا دەستی پێ نەکردووە؟ ──
delete from staff_notices where type = 'not_started';
create or replace function t.nostart(p_team text, p_at text) returns text language plpgsql security definer as $$
begin
  perform public.staff_notice_tick((select d from d4) + p_at::time);
  return (select string_agg(n.body, ' | ') from public.staff_notices n where n.type = 'not_started' and n.key like '%-' || p_team || '-morning');
end $$;
grant select on d4 to public;
select t.check(t.nostart('pa', '05:39') is null, 'not in the first ten minutes');
select t.check(t.nostart('pa', '05:45') like 'تیمی دوو — %کەس هێشتا دەستیان بە کار نەکردووە: %کەسی 4417%. تا 6:00 ب.ن کاتیان هەیە.', 'the supervisor hears who is missing and until when');
select t.check(t.nostart('pa', '05:45') not like '%کەسی 4401%' and t.nostart('pa', '05:45') not like '%بێ مۆبایل%' and t.nostart('pa', '05:45') not like '%کەسی 4405%', 'only people who can still start by themselves');
select t.check((select count(*) from staff_notices where type = 'not_started' and key like '%-pa-morning') = 1
               and (select user_id from staff_notices where type = 'not_started' and key like '%-pa-morning') = '00000000-0000-0000-0044-000000000001', 'once, and only to the team''s supervisor');
select t.check(t.nostart('po', '05:45') is null, 'not in phase 1');
delete from staff_notices where type = 'not_started';
select t.check(t.nostart('pa', '06:01') is null, 'not after the time is over');
update notice_settings set on_ = false where type = 'not_started';
select t.check(t.nostart('pa', '05:45') is null, 'the admin can turn it off');
update notice_settings set on_ = true where type = 'not_started';
select t.check(clock_text(t.at(date '2026-01-01', '05:30')) = '5:30 ب.ن' and clock_text(t.at(date '2026-01-01', '00:05')) = '12:05 ب.ن' and clock_text(t.at(date '2026-01-01', '17:09')) = '5:09 د.ن', 'the time as the app writes it');

-- ── ئامادەیی و دەسەڵات ──
update team_shift_hours set end_time = '23:30' where team = 'pa' and shift = 'morning';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select (e ->> 'count')::int >= 1 and e ->> 'names' like '%تیمی دوو%05:30–23:30%' from jsonb_array_elements(launch_readiness()) e where e ->> 'key' = 'shifts_long'), 'a shift of 18 hours is a mistake: the readiness page says so');
select t.as_user(t.uid(4401));
select t.check(t.err($$select * from auto_holds$$) is not null and t.err($$select phone_auto_absent()$$) is not null and t.err($$select duty_auto_end()$$) is not null
               and t.err($$select start_until(4401, 'pa', 'morning', current_date)$$) is not null and t.err($$select * from _auto_people('pa', 'morning', current_date)$$) is not null
               and t.err($$select _late_absent(4401, 'pa', 'morning', current_date)$$) is not null and t.err($$select _log_new_phone(4401, now())$$) is not null
               and t.err($$select _can_start_for(4401, 'morning', current_date)$$) is not null, 'the internal functions are closed');
select t.check(not can_start_for(4402), 'a worker may not start for others');
reset role;
select t.as_user('');
update app_settings a set value = k.value from keep44 k where k.key = a.key;
