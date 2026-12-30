-- 📍 شوێنی ناردنی ئامادەبوون جیایە لە شوێنی کارکردن
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep50 as select key, value from app_settings where key = 'features';
insert into app_settings (key, value) values ('features', '{"attendance_point": true, "absence_deadline": false, "self_attendance": false}')
on conflict (key) do update set value = app_settings.value || excluded.value;
insert into teams (key, name, sort) values ('spa', 'بازاڕی شوێن', 60), ('spb', 'جادەی شوێن', 61), ('spc', 'بێ شوێن', 62);
insert into team_shift_hours (team, shift, start_time, end_time) values
  ('spa', 'morning', (iraq_now() - interval '1 hour')::time(0), (iraq_now() + interval '2 hours')::time(0)),
  ('spa', 'evening', (iraq_now() + interval '9 hours')::time(0), (iraq_now() + interval '11 hours')::time(0)),
  ('spb', 'evening', (iraq_now() + interval '9 hours')::time(0), (iraq_now() + interval '11 hours')::time(0))
on conflict (team, shift) do update set start_time = excluded.start_time, end_time = excluded.end_time, deadline = null;
insert into workers (id, team, name, job) values
  (5001, 'spa', 'کرێکاری بازاڕ', 'worker'), (5002, 'spa', 'شۆفێری دوو شەفت', 'driver'), (5003, 'supervisors', 'چاودێری بازاڕی شوێن', 'supervisor'),
  (5004, 'spb', 'کرێکاری جادە', 'worker'), (5005, 'spa', 'ستافی شوێن', 'staff'), (5006, 'spa', 'شوێنی تایبەت', 'worker'),
  (5007, 'supervisors', 'چاودێری دوو تیم', 'supervisor'), (5008, 'spc', 'کرێکاری بێ شوێن', 'worker');
insert into worker_shifts (worker_id, shift, team) values
  (5001, 'morning', null), (5002, 'morning', null), (5002, 'evening', 'spb'), (5003, 'morning', null), (5004, 'morning', null),
  (5005, 'morning', null), (5006, 'morning', null), (5007, 'morning', null), (5008, 'morning', null);
insert into auth.users (id, email) select ('00000000-0000-0000-0050-00000000' || w)::uuid, w || '@sp.local' from generate_series(5001, 5008) w;
insert into profiles (id, role, worker_id)
select ('00000000-0000-0000-0050-00000000' || w.id)::uuid, case w.job when 'supervisor' then 'supervisor' else 'worker' end, w.id from workers w where w.id between 5001 and 5008
on conflict (id) do update set role = excluded.role, worker_id = excluded.worker_id;
insert into supervisor_teams (user_id, team) values
  ('00000000-0000-0000-0050-000000005003', 'spa'), ('00000000-0000-0000-0050-000000005007', 'spa'), ('00000000-0000-0000-0050-000000005007', 'spb');
create or replace function t.me(p_worker bigint) returns void language sql as $$ select t.as_user('00000000-0000-0000-0050-00000000' || p_worker) $$;
-- ناوی شوێنەکانی ناردن بۆ کەسێک
create or replace function t.sp(p_worker bigint, p_shift text, p_team text default null) returns text language sql security definer as $$
  select string_agg(s.label, ',' order by s.label) from public.send_places_for(p_worker, p_shift, public.iraq_now()::date, p_team) s;
$$;
grant execute on all functions in schema t to authenticated;

-- ── کێ دەتوانێت، و چی دروستە ──
set role authenticated;
select t.me(5003);
select t.check(save_send_place('[{"team":"spa","shift":"morning"}]', null, 'circle', 34.63, 45.32, 100) = 'forbidden'
               and clear_send_places('[{"team":"spa","shift":"morning"}]', null) = 'forbidden' and (select count(*) from send_places_list()) = 0, 'only the admin sets places');
select t.check(t.rows('select * from send_places') = -1 and t.rows('delete from send_places') = -1, 'the table is not open to anybody');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.rows('select * from send_places') = -1, '…not even to the admin''s app: only through the functions');
select t.check((select bool_and(save_send_place(g::jsonb, w, 'circle', 34.63, 45.32, 100) = 'invalid') from (values
    (null, null::bigint[]), ('[]', '{}'), ('{"team":"spa"}', null), ('["spa"]', null), ('[{"team":"spa"}]', null), ('[{"team":"nope","shift":"morning"}]', null),
    ('[{"team":"spa","shift":"night"}]', null), ('[{"team":"supervisors","shift":"morning"}]', null), (null, '{5001,999999}'),
    ('[{"team":"spa","shift":"morning"},{"team":"nope","shift":"morning"}]', '{5001}')) x(g, w)), 'for whom: unknown or empty is refused');
select t.check((select bool_and(save_send_place('[{"team":"spa","shift":"morning"}]', null, s, a, o, r, p::jsonb, b) = 'invalid') from (values
    ('circle', 34.63, 45.32, 5, null, null), ('circle', 34.63, 45.32, 2001, null, null), ('circle', 91, 45.32, 100, null, null), ('circle', null, null, 100, null, null),
    ('square', 34.63, 45.32, 100, null, null), (null, 34.63, 45.32, 100, null, null), ('line', null, null, null, '[[[34.63,45.32]]]', 30),
    ('line', null, null, null, '[[[34.63,45.32],[34.63,45.33]]]', 5), ('line', null, null, null, '[[[34.63,45.32],[34.63,45.33]]]', null)) x(s, a, o, r, p, b)), '…and a bad shape too');
reset role;
select t.check((select count(*) from send_places) = 0, 'nothing was half saved');

-- ── یەک جار بۆ تیم و شەفتێک ──
create temp table au50 as select coalesce(max(id), 0) as id from audit_log;
grant select on au50 to authenticated;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_send_place('[{"team":"spa","shift":"morning"},{"team":"spa","shift":"evening"},{"team":"spa","shift":"morning"}]', null,
                               'circle', 34.70, 45.40, 100, p_label => ' گەراج ') = 'ok', 'one drawing for two shifts (a repeated one is fine)');
select t.check(save_send_place('[{"team":"spa","shift":"morning"}]', null, 'circle', 34.63, 45.32, 100, p_label => 'بنکەی بازاڕ') = 'ok', '…and changing one of them');
select t.check((select jsonb_object_agg(shift, name || ' / ' || label || ' / ' || radius) from send_places_list() where team = 'spa' and worker_id is null)
               = jsonb_build_object('morning', 'بازاڕی شوێن • ' || (select name from shifts where key = 'morning') || ' / بنکەی بازاڕ / 100',
                                    'evening', 'بازاڕی شوێن • ' || (select name from shifts where key = 'evening') || ' / گەراج / 100'), '…each once, with a readable name');
reset role;
select t.check((select array_agg(summary order by id) from audit_log where tbl = 'send_places' and id > (select id from au50))
               = array['شوێنی ناردنی ئامادەبوون دانرا: بازاڕی شوێن (' || audit_shift('morning') || ')، بازاڕی شوێن (' || audit_shift('evening') || ')، بازاڕی شوێن (' || audit_shift('morning') || ')',
                       'شوێنی ناردنی ئامادەبوون دانرا: بازاڕی شوێن (' || audit_shift('morning') || ')'], 'the change log says for whom');

-- ── چاودێر و کارمەندەکانی لە هەمان شوێنەوە دەنێرن، لە شوێنێکی تر کار دەکەن ──
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_work_place(array[5001, 5003]::bigint[], 'circle', 34.66, 45.36, 200, p_label => 'بازاڕ') = 'ok', 'they work somewhere else');
select t.me(5003);
select t.check(submit_attendance('spa', 'morning', '{}') = 'no_location', 'the list: a place is needed');
select t.check(submit_attendance('spa', 'morning', '{}', null, 34.66, 45.36, 5) = 'out_of_point', '…not from the work place');
select t.check(submit_attendance('spa', 'morning', '{}', null, 34.6314, 45.32, 5) = 'out_of_point', '…not 55 m outside the circle');
select t.check(submit_attendance('spa', 'morning', '{}', null, 34.6312, 45.32, 45) = 'ok', '…33 m outside with ±45: allowed for');
select t.unlock_me(5003);   -- ناردنی لیستەکە ئامادەبوونی خۆیشی تۆمار کرد
select t.check(submit_my_attendance('morning', true, 34.66, 45.36, 5) = 'out_of_point', 'his own attendance: the same place');
select t.check(submit_my_attendance('morning', true, 34.63, 45.32, 5) = 'ok', '…and from there it is fine');
reset role;
select t.check(t.sp(5001, 'morning') = 'بنکەی بازاڕ' and t.sp(5003, 'morning') = 'بنکەی بازاڕ' and t.sp(5003, 'morning', 'spa') = 'بنکەی بازاڕ', 'the worker and the supervisor have the same place');
select t.check(point_check(5001, 'morning', iraq_now()::date, null, 34.63, 45.32, 5) = 'ok' and point_check(5001, 'morning', iraq_now()::date, null, 34.66, 45.36, 5) = 'out_of_point', '…not his work place');
select t.check(t.sp(5005, 'morning') is null and point_check(5005, 'morning', iraq_now()::date, null, null, null, null) = 'ok', 'office staff are not limited');
select t.check(t.sp(5004, 'morning') is null and t.sp(5008, 'morning') is null and point_check(5008, 'morning', iraq_now()::date, null, null, null, null) = 'ok', 'a team without a place is not limited');

-- ── شەفتەکان جیان ──
insert into send_places (team, shift, lat, lng, radius, label) values ('spb', 'evening', 34.61, 45.30, 80, 'سەر جادە');
select t.check(t.sp(5002, 'morning') = 'بنکەی بازاڕ' and t.sp(5002, 'evening') = 'سەر جادە', 'two shifts in two teams: each its own place');
set role authenticated;
select t.me(5002);
select t.check((select my_send_places() ->> 'on' = 'true' and jsonb_object_agg(r ->> 'shift', r #>> '{places,0,label}') = '{"morning": "بنکەی بازاڕ", "evening": "سەر جادە"}'::jsonb
                       and bool_and(r ->> 'team' is null and jsonb_array_length(r -> 'places') = 1) from jsonb_array_elements(my_send_places() -> 'rows') r), 'the phone gets a place for each shift');
select t.check(my_attendance_point() ->> 'label' = 'بنکەی بازاڕ' and (my_attendance_point() ->> 'on')::boolean, 'an older phone gets the one of the nearest shift');
reset role;
update send_places set label = '' where team = 'spa' and shift = 'morning';
set role authenticated;
select t.check(my_attendance_point() ->> 'label' = 'شوێنی ناردنی ئامادەبوون', '…and what it is, if it has no name');
select t.me(5008);
select t.check(my_attendance_point() is null and my_send_places() -> 'rows' = '[]'::jsonb, 'nothing set: nothing shown');
reset role;
update send_places set label = 'بنکەی بازاڕ' where team = 'spa' and shift = 'morning';

-- ── گواستنەوەی یەک ڕۆژە: هەردوو شوێنەکە دەبێت ──
insert into send_places (team, shift, lat, lng, radius, label) values ('spb', 'morning', 34.61, 45.30, 80, 'سەر جادە');
insert into assignments (worker_id, from_team, to_team, work_date, shift) values (5001, 'spa', 'spb', iraq_now()::date, 'morning'), (5004, 'spb', 'spc', iraq_now()::date, null);
select t.check(t.sp(5001, 'morning') = 'بنکەی بازاڕ,سەر جادە' and point_check(5001, 'morning', iraq_now()::date, null, 34.61, 45.30, 5) = 'ok'
               and point_check(5001, 'morning', iraq_now()::date, null, 34.63, 45.32, 5) = 'ok', 'moved for a day: his own team''s place or the other one''s');
select t.check((select count(*) from send_places_for(5001, 'morning', iraq_now()::date - 1)) = 1, '…only on that day');
select t.check(t.sp(5004, 'morning') is null, 'moved to a team without a place: not limited');
delete from assignments where worker_id in (5001, 5004);

-- ── چاودێری دوو تیم ──
select t.check(t.sp(5007, 'morning') = 'بنکەی بازاڕ,سەر جادە' and t.sp(5007, 'morning', 'spa') = 'بنکەی بازاڕ' and t.sp(5007, 'morning', 'spb') = 'سەر جادە', 'a supervisor of two teams');
set role authenticated;
select t.me(5007);
select t.check(submit_attendance('spb', 'morning', '{}', null, 34.63, 45.32, 5) = 'out_of_point', '…each list from its own team''s place');
select t.check(submit_attendance('spb', 'morning', '{}', null, 34.61, 45.30, 5) = 'ok', '…');
select t.check(my_attendance_point() is null, '…an older phone knows one place only: the server decides');
select t.check((select jsonb_object_agg(coalesce(r ->> 'team', '-') || '/' || (r ->> 'shift'), jsonb_array_length(r -> 'places')) from jsonb_array_elements(my_send_places() -> 'rows') r)
               = '{"-/morning": 2, "spa/morning": 1, "spa/evening": 1, "spb/morning": 1, "spb/evening": 1}'::jsonb, '…a new phone knows them all');
reset role;
delete from send_places where team = 'spb' and shift = 'morning';
select t.check(t.sp(5007, 'morning') is null and t.sp(5007, 'morning', 'spa') = 'بنکەی بازاڕ', 'one of his teams has no place: his own attendance is free, the other list is not');

-- ── شوێنی تایبەتی کەسێک ──
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_send_place(null, array[5006, 5003]::bigint[], 'line', p_path => '[[[34.68,45.38],[34.68,45.39]]]', p_buffer => 30, p_label => 'کۆڵانی خۆی') = 'ok', 'a place of his own');
select t.check((select count(*) from send_places_list() where worker_id in (5003, 5006) and shape = 'line' and buffer = 30 and shift is null and radius > 400
                  and team = case worker_id when 5006 then 'spa' else 'supervisors' end and job in ('worker', 'supervisor')) = 2, '…listed with the person');
reset role;
select t.check(t.sp(5006, 'morning') = 'کۆڵانی خۆی' and t.sp(5003, 'morning', 'spa') = 'کۆڵانی خۆی' and t.sp(5001, 'morning') = 'بنکەی بازاڕ', '…comes before the team''s, for him only');
select t.check(point_check(5006, 'morning', iraq_now()::date, null, 34.68, 45.385, 5) = 'ok' and point_check(5006, 'morning', iraq_now()::date, null, 34.63, 45.32, 5) = 'out_of_point', '…instead of the team''s');

-- ── پێداچوونەوەی هاتن: دەستپێکردن لە شوێنی ناردن ئاساییە ──
create or replace function t.far50(p_lat double precision, p_lng double precision, p_worker bigint default 5001) returns int language plpgsql security definer as $$
begin
  delete from public.duty_sessions where id = '50000000-0000-4000-8000-000000005001';
  insert into public.duty_sessions (id, worker_id, shift, work_date, started_at) values ('50000000-0000-4000-8000-000000005001', p_worker, 'morning', public.iraq_now()::date, now() - interval '20 minutes');
  insert into public.locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy)
  values (gen_random_uuid(), '50000000-0000-4000-8000-000000005001', p_worker, 'track', now() - interval '19 minutes', p_lat, p_lng, 5);
  return (select (i ->> 'n')::int from public._duty_issues(public.iraq_now()::date, public.iraq_now()::date) x, jsonb_array_elements(x.issues) i
           where x.worker_id = p_worker and i ->> 'k' = 'far');
end $$;
select t.check(t.far50(34.63, 45.32) is null, 'started at the sending place, works elsewhere: normal');
select t.check(t.far50(34.66, 45.36) is null, 'started at the work place: not far either');
select t.check(t.far50(34.6345, 45.32) between 390 and 410, 'at neither: how far from the nearest one');
delete from attendance_points where worker_id = 5001;
select t.check(t.far50(34.6345, 45.32) between 390 and 410 and t.far50(34.63, 45.32) is null, 'only a sending place is known: still checked');
select t.check(t.far50(34.6345, 45.32, 5008) is null, 'no place at all: nothing to compare with');
insert into send_places (team, shift, lat, lng, radius, label) values ('spb', 'morning', 34.61, 45.30, 80, 'سەر جادە');
insert into assignments (worker_id, from_team, to_team, work_date, shift) values (5001, 'spa', 'spb', iraq_now()::date, 'morning');
select t.check(t.far50(34.61, 45.30) is null and t.far50(34.63, 45.32) is null and t.far50(34.6345, 45.32) between 390 and 410, 'moved that day: either team''s place is normal');
delete from assignments where worker_id = 5001;
select t.check(t.far50(34.61, 45.30) > 1000, '…on another day only his own team''s');
delete from send_places where team = 'spb' and shift = 'morning';
select t.check(t.far50(34.68, 45.385, 5006) is null and t.far50(34.63, 45.32, 5006) > 1000, 'a place of his own: that one, not the team''s');

-- ── دەرچوون لە ناوچەی تیم: لە شوێنی ناردن کۆدەبنەوە ──
insert into team_areas (team, points) values ('spa', '[[34.65,45.35],[34.65,45.37],[34.67,45.37],[34.67,45.35]]');
delete from duty_sessions where worker_id between 5001 and 5008;
create temp table o50 as select outside_now_count() as n;
insert into duty_sessions (id, worker_id, shift, work_date, started_at) values ('50000000-0000-4000-8000-000000005001', 5001, 'morning', iraq_now()::date, now() - interval '30 minutes');
insert into locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy)
select gen_random_uuid(), '50000000-0000-4000-8000-000000005001', 5001, 'track', now() - make_interval(mins => 20 - m), 34.63, 45.32, 5 from generate_series(1, 3) m;
select t.check(outside_now_count() = (select n from o50) and not exists (select 1 from outside_area_data() where worker_id = 5001), 'waiting at the sending place is not «outside the area»');
insert into locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy)
select gen_random_uuid(), '50000000-0000-4000-8000-000000005001', 5001, 'track', now() - make_interval(mins => 10 - m), 34.60, 45.30, 5 from generate_series(1, 3) m;
select t.check(outside_now_count() = (select n + 1 from o50) and (select out_points = 3 and total_points = 6 and now_outside from outside_area_data() where worker_id = 5001), '…but anywhere else is');
delete from duty_sessions where worker_id between 5001 and 5008;

-- ── ئامادەیی ──
create or replace function t.noarea(p_team text) returns boolean language sql security definer as $$
  select exists (select 1 from jsonb_array_elements(public.launch_readiness()) e, jsonb_array_elements_text(e -> 'names') n where e ->> 'key' = 'teams_no_area' and n = p_team) $$;
delete from team_areas where team = 'spa';
update workers set active = false where id not between 5001 and 5008 and active;
grant execute on all functions in schema t to authenticated;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(not t.noarea('بازاڕی شوێن') and t.noarea('بێ شوێن') and t.noarea('جادەی شوێن'), 'readiness: a sending place counts as a known place (for the shift it is for)');

-- ── لابردن ──
select t.check(clear_send_places('[{"team":"spa","shift":"evening"}]', array[5003]::bigint[]) = 'ok', 'removing some');
select t.check((select array_agg(x order by x) from (select coalesce(worker_id::text, team || '/' || shift) as x from send_places_list()) l)
               = array['5006', 'spa/morning', 'spb/evening'], '…leaves the others');
select t.check(clear_send_places('[{"team":"spa","shift":"evening"}]', null) = 'ok' and clear_send_places(null, null) = 'invalid', 'nothing to remove is fine; nobody named is not');
reset role;
select t.check((select array_agg(action || ' ' || summary) from audit_log where tbl = 'send_places' and action = 'delete')
               @> array['delete شوێنی ناردنی ئامادەبوون لابرا: بازاڕی شوێن (' || audit_shift('evening') || ')، چاودێری بازاڕی شوێن'], '…and it is in the change log');
select t.check(t.sp(5003, 'morning') = 'بنکەی بازاڕ', 'without his own place: the team''s again');
update teams set key = 'spz' where key = 'spa';
select t.check((select team from send_places where label = 'بنکەی بازاڕ') = 'spz', 'renaming a team keeps its place');
delete from workers where id = 5006;
select t.check(not exists (select 1 from send_places where worker_id = 5006), 'deleting a person deletes his place');

-- ── پارێزراوی و یەدەگ ──
select t.check(not bool_or(has_function_privilege('anon', f, 'execute')), 'closed to visitors') from unnest(array['public.my_send_places()', 'public.send_places_list()',
  'public.save_send_place(jsonb,bigint[],text,double precision,double precision,integer,jsonb,integer,text)', 'public.clear_send_places(jsonb,bigint[])', 'public.my_attendance_point()',
  'public.save_work_place(bigint[],text,double precision,double precision,integer,jsonb,integer,text)']) f;
select t.check(not bool_or(has_function_privilege('authenticated', f, 'execute')), 'helpers are internal') from unnest(array['public.send_places_for(bigint,text,date,text)',
  'public.point_check(bigint,text,date,text,double precision,double precision,real)', 'public._place_shape(text,double precision,double precision,integer,jsonb,integer)', 'public._send_for(jsonb,bigint[])',
  'public.place_off_m(text,double precision,double precision,integer,jsonb,integer,double precision,double precision)', 'public._duty_issues(date,date)', 'public.outside_now_count()', 'public.outside_area_data(date)']) f;
select t.check(to_regprocedure('public.point_check(bigint,double precision,double precision,real)') is null, 'the old check is gone');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((backup_index() -> 'tables') ? 'send_places', 'in the backup');
reset role;
delete from app_settings where key = 'features';
insert into app_settings (key, value) select key, value from keep50;
