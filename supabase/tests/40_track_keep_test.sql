-- 🗺️ ڕێڕەو: چاودێر و شۆفێر 40 ڕۆژ، کرێکار 7 ڕۆژ. شوێنی دەستپێک و کۆتایی 90 ڕۆژ.
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into teams (key, name) values ('tkst', 'ڕێڕەوی تاقیکردنەوە');
insert into workers (id, team, name, job) values
  (4001, 'tkst', 'ڕێڕەو کرێکار', 'worker'),
  (4002, 'tkst', 'ڕێڕەو شۆفێر', 'driver'),
  (4003, 'tkst', 'ڕێڕەو چاودێر', 'supervisor');
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
select ('00000000-0000-0000-0000-00000000400' || w)::uuid, 4000 + w, 'morning', current_date, now() from generate_series(1, 3) w;
-- 5، 10، 39 و 45 ڕۆژ پێش ئێستا
insert into track_points (session_id, worker_id, at, lat, lng)
select ('00000000-0000-0000-0000-00000000400' || w)::uuid, 4000 + w, now() - make_interval(days => d), 34.6, 45.3
  from generate_series(1, 3) w, unnest(array[5, 10, 39, 45]) d;
insert into locations (id, session_id, worker_id, kind, recorded_at, lat, lng)
select gen_random_uuid(), ('00000000-0000-0000-0000-00000000400' || w)::uuid, 4000 + w, k, now() - make_interval(days => d), 34.6, 45.3
  from generate_series(1, 3) w, unnest(array[5, 10, 39, 45]) d, unnest(array['track', 'start']) k;

select t.check(track_keep_days(4001) = 7 and track_keep_days(4002) = 40 and track_keep_days(4003) = 40, 'days per person');
select t.check(retention_cleanup() ? 'track_points', 'the nightly cleanup runs');
select t.check((select array_agg(extract(day from now() - at)::int order by at desc) from track_points where worker_id = 4001) = array[5],
               'worker: 7 days of route');
select t.check((select count(*) from track_points where worker_id = 4002) = 3 and (select count(*) from track_points where worker_id = 4003) = 3,
               'driver and supervisor: 40 days of route');
select t.check((select count(*) from locations where worker_id = 4001 and kind = 'track') = 1
               and (select count(*) from locations where worker_id = 4002 and kind = 'track') = 3, 'the plain route too');
select t.check((select count(*) from locations where worker_id = 4001 and kind = 'start') = 4, 'start points stay 90 days');
reset role;
