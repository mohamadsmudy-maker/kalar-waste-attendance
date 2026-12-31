-- 🔁 ڕۆژی یەک جار: دەستپێکردنی دووەم تۆمار نابێت، و سڕینەوەی ئەپ لە کاتی کاردا = ئامادەنەبوو
-- (t.person، t.att لە 43، و t.go، t.sf، t.sid، t.at، t.hours، t.dev، t.uid لە 44_phase_two_test.sql ـەوە دێن)
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep56 as select key, value from app_settings where key in ('features', 'one_start_since');
select t.check((select value #>> '{}' from app_settings where key = 'one_start_since') = (iraq_now()::date + 1)::text and not one_start_on(iraq_now()::date)
               and one_start_on(iraq_now()::date + 1), 'the rule begins the day after it is installed: today is left as it is');
select t.check((features() ->> 'one_start')::boolean, 'it is on unless the admin turns it off');
update app_settings set value = '"2020-01-01"' where key = 'one_start_since';
insert into app_settings (key, value) values ('features', '{}') on conflict (key) do nothing;
update app_settings set value = value || '{"self_attendance": false, "phone_auto_attendance": false, "device_lock": true, "face_reference": true, "checkin_selfie": true, "location_tracking": true,
  "supervisor_tracking": true, "attendance_point": false, "absence_deadline": false, "late_is_absent": true, "late_minutes": 30, "start_by_supervisor": true}' where key = 'features';
create temp table d5 as select max(x::date) as d from generate_series(iraq_now()::date - 6, iraq_now()::date - 1, interval '1 day') x where rest_day(x::date) is null;
grant select on d5 to authenticated;
create or replace function t.ses(p_worker bigint) returns text language sql security definer as $$
  select string_agg(shift || ':' || case when ended_at is null then 'open' else 'ended' end, ',' order by started_at) from public.duty_sessions where worker_id = p_worker $$;
create or replace function t.left_(p_worker bigint, p_dev text default null) returns text language plpgsql as $$
begin perform t.as_user(t.uid(p_worker)); return public.duty_left(coalesce(p_dev, t.dev(p_worker)), 'morning'); end $$;
create or replace function t.tries(p_worker bigint) returns text language sql security definer as $$
  select string_agg(reason, ',' order by at) from public.start_attempts where worker_id = p_worker $$;

insert into teams (key, name, self_attendance) values ('oa', 'تیمی یەک جار', true), ('oauto', 'یەک جاری خۆکار', true), ('onow', 'یەک جاری ئێستا', true);
select t.hours(k, 'morning', timestamp '2000-01-01 05:30', timestamp '2000-01-01 11:30') from unnest(array['oa', 'oauto']) k;
select t.hours('oa', 'evening', timestamp '2000-01-01 13:00', timestamp '2000-01-01 16:00');
select t.person(5601, 'oa', 'تەواوی کرد'), t.person(5602, 'oa', 'سڕییەوە'), t.person(5603, 'oa', 'زوو ڕۆیشت'), t.person(5604, 'oa', 'دوو شەفت'), t.person(5605, 'oa', 'بە مۆبایلی چاودێر'),
       t.person(5606, 'oa', 'پەسەندکراو'), t.person(5607, 'oa', 'مۆڵەتی هەیە'), t.person(5608, 'oa', 'شۆفێر', 'ready', 'driver'), t.person(5609, 'oa', 'سویچ کوژاوە'), t.person(5610, 'oa', 'بێ ئینتەرنێت');
insert into worker_shifts (worker_id, shift, monthly_salary) values (5604, 'evening', 300000);
insert into supervisor_teams (user_id, team) values ('00000000-0000-0000-0044-000000000001', 'oa') on conflict do nothing;
set role authenticated;

-- ١) تەواوی کرد و دووبارە دەستی پێ کردەوە
select t.check((select t.go(5601, t.at(d, '05:35')) = 'ok' and t.go(5601, t.at(d, '11:28'), 0, 'morning', 'end') = 'ok' from d5), 'started and finished');
select t.check((select t.go(5601, t.at(d, '11:29'), 1) from d5) = 'again', 'a second start the same day is not recorded');
select t.check((select t.go(5601, t.at(d, '11:29'), 1, 'morning', 'track') from d5) = 'again', '…nor through a later event of it');
select t.check(t.ses(5601) = 'morning:ended' and (select t.att(5601, d) from d5) is null and t.tries(5601) = 'again', '…and the finished day is not touched');
select t.check((select t.go(5601, t.at(d, '05:35')) from d5) = 'ok', 'the first one sent again (its reply was lost) is still fine');

-- ٢) لە کاتی کاردا ئەپەکەی سڕییەوە، دواتر دەستی پێ کردەوە؛ لیستی چاودێر پێشتر بە ئامادە نووسیبووی
select t.check((select t.go(5602, t.at(d, '05:40')) = 'ok' and t.go(5602, t.at(d, '07:00'), 0, 'morning', 'track') = 'ok' from d5), 'at work');
reset role;
insert into attendance (worker_id, shift, work_date, team, present) select 5602, 'morning', d, 'oa', true from d5;
set role authenticated;
select t.check((select t.go(5602, t.at(d, '09:00'), 1, 'morning', 'track') from d5) = 'again' and (select t.att(5602, d) from d5) = 'present', 'only a pressed button proves it');
select t.check((select t.go(5602, t.at(d, '09:00'), 1) from d5) = 'again', 'the first one was still open: the phone had lost it');
select t.check((select t.att(5602, d) from d5) = 'absent سڕینەوەی ئەپ یان دەرچوون لێی لە کاتی کاردا', '…so the day is an absence, with its reason');
reset role;
select t.check((select ended_at = t.at(d, '07:00') and end_auto and end_note = left_app_note() from duty_sessions, d5 where worker_id = 5602), '…and the work ends at the last sign of life');
set role authenticated;

-- ٣) پێش کات ڕۆیشت: جارێکی تر نا، نە خۆی نە بە مۆبایلی چاودێر؛ ڕۆژەکە وەک خۆی دەمێنێتەوە
select t.check((select t.go(5603, t.at(d, '05:40')) from d5) = 'ok', 'at work');
select t.check(post_events((select jsonb_build_array(jsonb_build_object('id', gen_random_uuid(), 'kind', 'end', 'session', t.sid(5603), 'shift', 'morning', 'at', t.at(d, '07:00'), 'trusted', true, 'reason', 'sick')) from d5),
               t.dev(5603)) = 1, 'left early with a reason');
select t.check((select t.go(5603, t.at(d, '08:00'), 1) from d5) = 'again' and (select t.att(5603, d) from d5) is null, 'he cannot come back that day; the reason is for the admin to judge');
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select t.sf(5603, t.at(d, '08:10'), 2) from d5) = 'started', '…nor through the supervisor');

-- ٤) دوو شەفت: هەر یەکێک جارێک
select t.check((select t.go(5604, t.at(d, '05:35')) = 'ok' and t.go(5604, t.at(d, '11:25'), 0, 'morning', 'end') = 'ok' and t.go(5604, t.at(d, '13:05'), 1, 'evening') = 'ok' from d5), 'two shifts: one start for each');
select t.check((select t.go(5604, t.at(d, '13:30'), 2, 'evening') from d5) = 'again', '…and not two for one of them');

-- ٥) چاودێر دەستی بۆ پێ کرد، پاشان مۆبایلی خۆی کاری کردەوە
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check((select t.sf(5605, t.at(d, '05:45')) from d5) = 'ok', 'started by the supervisor');
select t.check((select t.go(5605, t.at(d, '06:30'), 1) from d5) = 'ok' and (select t.att(5605, d) from d5) is null, 'his own phone can still begin, without an absence');
select t.check((select t.go(5605, t.at(d, '07:30'), 2) from d5) = 'again', '…once');

-- ٦) بڕیاری سەرپەرشتیار و مۆڵەت ناگۆڕێن
reset role;
insert into duty_reviews (worker_id, shift, work_date, verdict) select 5606, 'morning', d, 'present' from d5;
set role authenticated;
select t.check((select t.go(5606, t.at(d, '05:40')) = 'ok' and t.go(5606, t.at(d, '08:00'), 1) = 'again' from d5) and (select t.att(5606, d) from d5) is null, 'the admin had decided he was there');
select t.check((select t.go(5607, t.at(d, '05:40')) from d5) = 'ok', 'at work');
reset role;
insert into leaves (worker_id, from_date, to_date, status) select 5607, d, d, 'approved' from d5;
set role authenticated;
select t.check((select t.go(5607, t.at(d, '08:00'), 1) from d5) = 'again' and (select t.att(5607, d) from d5) is null, 'a leave stays a leave');

-- ٧) شۆفێر هەمان یاسای هەیە
select t.check((select t.go(5608, t.at(d, '05:40')) = 'ok' and t.go(5608, t.at(d, '08:00'), 1) = 'again' from d5) and (select t.att(5608, d) from d5) like 'absent %', 'drivers too');

-- چاودێر بۆ کردنەوەی لیستەکەی دەوامی دەوێت: دەتوانێت دووبارە دەست پێ بکاتەوە
reset role;
select t.person(5611, 'oa', 'کرێکاری چاودێر');
update profiles set role = 'supervisor' where worker_id = 5611;
set role authenticated;
select t.check((select t.go(5611, t.at(d, '05:40')) = 'ok' and t.go(5611, t.at(d, '08:00'), 1) = 'ok' from d5) and (select t.att(5611, d) from d5) is null, 'someone who runs a list may start again');

-- ٨) بێ ئینتەرنێت: ڕووداوەکانی یەک دەوام دواتر پێکەوە دەگەن
select t.as_user(t.uid(5610));
select t.check((select (post_events_detail(jsonb_build_array(
    jsonb_build_object('id', gen_random_uuid(), 'kind', 'start', 'session', t.sid(5610), 'shift', 'morning', 'at', t.at(d, '05:40'), 'trusted', false),
    jsonb_build_object('id', gen_random_uuid(), 'kind', 'track', 'session', t.sid(5610), 'shift', 'morning', 'at', t.at(d, '08:00'), 'trusted', false, 'lat', 34.6, 'lng', 45.3),
    jsonb_build_object('id', gen_random_uuid(), 'kind', 'end', 'session', t.sid(5610), 'shift', 'morning', 'at', t.at(d, '11:28'), 'trusted', false)), t.dev(5610)) ->> 'n')::int from d5) = 3
    and t.ses(5610) = 'morning:ended', 'a whole day without internet is one start');

-- ٩) لیستی چاودێر ئەو ڕۆژە ناکاتەوە بە ئامادە؛ سەرپەرشتیار دەتوانێت
reset role;
insert into attendance (worker_id, shift, work_date, team, present, note) values (5601, 'morning', iraq_now()::date, 'oa', false, left_app_note()), (5608, 'morning', iraq_now()::date, 'oa', false, null);
set role authenticated;
select t.as_user('00000000-0000-0000-0044-000000000001');
select t.check(submit_attendance('oa', 'morning', '{5603}') = 'ok', 'the list is sent');
select t.check(t.att(5601, iraq_now()::date) like 'absent سڕینەوە%' and t.att(5603, iraq_now()::date) = 'absent' and t.att(5608, iraq_now()::date) = 'present' and t.att(5602, iraq_now()::date) = 'present',
               'the one who deleted the app stays absent, everybody else is as the list says');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(submit_attendance('oa', 'morning', '{5603}', iraq_now()::date) = 'ok' and t.att(5601, iraq_now()::date) = 'present', 'the admin can make him present');

-- ١٠) ئەپەکە خۆی دەیڵێت: کرایەوە و هیچ دەوامێکی تێدا نییە
reset role;
select t.hours('onow', 'morning', iraq_now()::timestamp - interval '2 hours', iraq_now()::timestamp + interval '2 hours');
select t.person(5621, 'onow', 'سڕییەوە ئێستا'), t.person(5622, 'onow', 'تەواوی کرد ئێستا'), t.person(5623, 'onow', 'دەستی پێ نەکردووە'), t.person(5624, 'onow', 'بە مۆبایلی چاودێر ئێستا');
insert into duty_sessions (id, worker_id, shift, work_date, started_at, ended_at, started_by)
select t.sid(w)::uuid, w, 'morning', (iraq_now() - interval '2 hours')::date, now() - interval '110 minutes', case when w = 5622 then now() - interval '5 minutes' end,
       case when w = 5624 then '00000000-0000-0000-0044-000000000001'::uuid end from unnest(array[5621, 5622, 5624]) w;
create temp table now5 as select (iraq_now() - interval '2 hours')::date as d, work_day('onow', (iraq_now() - interval '2 hours')::date) as due;
grant select on now5 to authenticated;
set role authenticated;
select t.check(t.left_(5621, 'another-phone-0000') = 'none' and t.ses(5621) = 'morning:open', 'from another phone or a computer it means nothing');
select t.check(t.left_(5622) = 'none' and t.left_(5623) = 'none' and t.left_(5624) = 'none', 'finished, not started, or started by the supervisor: nothing');
select t.as_user(t.uid(5621));
select t.check(duty_left(t.dev(5621), 'evening') = 'none' and t.ses(5621) = 'morning:open', 'the other shift is not touched');
select t.check(t.left_(5621) = 'left' and t.ses(5621) = 'morning:ended', 'the app was deleted while at work');
select t.check((select t.att(5621, d) is not distinct from case when due then 'absent سڕینەوەی ئەپ یان دەرچوون لێی لە کاتی کاردا' end from now5), '…an absence on a working day');
select t.check(t.left_(5621) = 'none', 'once');
select t.check(t.go(5621, now(), 1) = 'again', '…and he cannot start again');

-- ١١) سویچەکە
reset role;
update app_settings set value = value || '{"one_start": false}' where key = 'features';
set role authenticated;
select t.check((select t.go(5609, t.at(d, '05:40')) = 'ok' and t.go(5609, t.at(d, '08:00'), 1) = 'ok' from d5) and (select t.att(5609, d) from d5) is null, 'switched off: as before');
select t.check(t.err($$select _left_absent(5609, 'morning', current_date)$$) is not null and t.err($$select _started_before(5609, 'morning', current_date, gen_random_uuid(), true)$$) is not null
               and t.err($$select one_start_on(current_date)$$) is not null, 'the internal functions are closed');
reset role;
select t.as_user('');
delete from app_settings where key in ('features', 'one_start_since');
insert into app_settings (key, value) select key, value from keep56;
