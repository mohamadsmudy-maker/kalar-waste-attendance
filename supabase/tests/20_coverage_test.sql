-- 🛰️ داپۆشینی کۆڵانەکان لەسەر سێرڤەر (هەمان نموونەی test/street_coverage_test.dart)
\set ON_ERROR_STOP 1
select t.as_user('');
insert into city_hoods (name, geom) values ('تاقی', extensions.st_transform(extensions.st_geomfromtext(
  'POLYGON((45.320 34.630,45.320 34.6345,45.3255 34.6345,45.3255 34.630,45.320 34.630))', 4326), 32638))
  on conflict (name) do update set geom = excluded.geom;
insert into city_streets (way_id, name, geom) values
  (101, 'شەقامی یەک', extensions.st_geomfromtext('LINESTRING(45.3205 34.631,45.325 34.631)', 4326)),
  (102, 'شەقامی دوو', extensions.st_geomfromtext('LINESTRING(45.3205 34.6335,45.325 34.6335)', 4326)),
  (103, 'دەرەوە', extensions.st_geomfromtext('LINESTRING(45.400 34.700,45.401 34.700)', 4326));
select t.check(streets_rebuild_pieces() > 0, 'pieces built');
select t.check((select count(distinct way_id) from street_pieces) = 2, 'only streets inside hoods become pieces');
select t.check((select max(len) from street_pieces) <= 40.5, 'pieces are at most ~40 m');

insert into workers (id, team, name, job) values (9500, 'compactor', 'شۆفێری تاقی', 'driver');
insert into vehicles (id, name, driver_id) values (9500, '255 تاقی', 9500);
insert into vehicle_zones (vehicle_id, shift, hood) values (9500, 'morning', 'تاقی');
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
  values ('cccccccc-0000-0000-0000-00000000c500', 9500, 'morning', '2026-12-01', '2026-12-01 05:00+03');
-- بە درێژایی شەقامی یەک، هەر ~٣٠ م خاڵێک
insert into locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy)
select gen_random_uuid(), 'cccccccc-0000-0000-0000-00000000c500', 9500, 'track', '2026-12-01 05:10+03'::timestamptz + make_interval(secs => i * 10),
       34.63102, 45.3204 + i * 0.0003, 10
  from generate_series(0, 17) i;

select t.check(coverage_compute('2026-12-01', 'morning') = 1, 'one hood computed');
select t.check((select round(covered_m / total_m * 100) from coverage_daily
                 where work_date = '2026-12-01' and hood = 'تاقی') between 47 and 53, 'about 50% covered');
select t.check((select missing from coverage_daily where work_date = '2026-12-01' and hood = 'تاقی') = '{102}',
               'the untouched street is missing');

insert into street_rules (way_id, kind) values (102, 'narrow');
select coverage_compute('2026-12-01', 'morning');
select t.check((select covered_m = total_m and missing = '{}' from coverage_daily
                 where work_date = '2026-12-01' and hood = 'تاقی'), 'narrow street is not counted');
delete from street_rules where way_id = 102;
insert into street_marks (vehicle_id, work_date, way_id) values (9500, '2026-12-01', 102);
select coverage_compute('2026-12-01', 'morning');
select t.check((select missing = '{}' from coverage_daily where work_date = '2026-12-01' and hood = 'تاقی'),
               'manual mark counts as covered');

-- ناردنی کۆڵان لە ئەپەوە
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(streets_upload('[[201, "تاقیکردنەوە", [34.631, 45.321, 34.632, 45.322]], [0, "بێ ژمارە", [1, 2, 3, 4]]]'::jsonb) = 1,
               'admin uploads streets');
select t.check((select name from city_streets where way_id = 201) = 'تاقیکردنەوە', 'uploaded street saved');
select t.as_user('00000000-0000-0000-0000-000000000002');
do $$ begin
  perform streets_upload('[]'::jsonb);
  raise exception 'FAILED: non-admin upload';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
  raise notice 'ok: non-admin cannot upload';
end $$;
select t.as_user('');
delete from city_streets where way_id = 201;

-- ئاگادارکردنەوە: شۆفێرێک کە ٤ کاتژمێرە کار دەکات و هیچ کۆڵانێکی نەکردووە
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000009500', '07509500000@x', '{"name": "شۆفێری تاقی", "phone": "07509500000"}');
update profiles set role = 'worker', worker_id = 9500 where id = '00000000-0000-0000-0000-000000009500';
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
  values ('cccccccc-0000-0000-0000-00000000c501', 9500, 'morning', iraq_now()::date, now() - interval '4 hours');
select t.check(coverage_alerts() >= 1, 'alerts run');
select t.check((select body like 'هێشتا 2 کۆڵان ماوە%' from push_outbox
                 where user_id = '00000000-0000-0000-0000-000000009500'), 'driver gets a reminder');
select t.check(coverage_alerts() >= 0 and (select count(*) from push_outbox
                 where user_id = '00000000-0000-0000-0000-000000009500') = 1, 'only one reminder per day');
select t.check((select count(*) from push_outbox_take()) >= 1, 'outbox is taken');
select t.check((select count(*) from push_outbox_take()) = 0, 'and not sent twice');
