-- 🎯 نەخشە: شوێنی تاوەری مۆبایل پینەکە لە شوێنە وردەکە دوور ناخاتەوە
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into teams (key, name) values ('ppin', 'پینی ورد');
insert into workers (id, team, name, job) select 4900 + w, 'ppin', 'پین ' || w, 'worker' from generate_series(1, 9) w;
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
select ('00000000-0000-0000-0000-00000000490' || w)::uuid, 4900 + w, 'morning', iraq_now()::date, now() - interval '100 minutes'
  from generate_series(1, 9) w;

-- p = [کەس، چەند خولەک پێش ئێستا، lat، lng، ±مەتر، ساختە]. ٠.٠٠٠٤٥° ≈ ٥٠ مەتر
insert into locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy, mocked)
select gen_random_uuid(), ('00000000-0000-0000-0000-00000000490' || p.w)::uuid, 4900 + p.w, 'track',
       date_trunc('minute', now()) - make_interval(mins => p.ago), p.lat, p.lng, p.acc, p.mock
  from (values
    (1, 20, 34.66160, 45.26760, 10, false), (1, 2, 34.66128, 45.26728, 100, false),   -- وەک ڕووداوە ڕاستەقینەکە
    (2, 20, 34.66360, 45.26760, 10, false), (2, 2, 34.66128, 45.26728, 100, false),   -- ٢٦٠ مەتر دوورتر: ڕۆیشتووە
    (3, 70, 34.66160, 45.26760, 10, false), (3, 2, 34.66128, 45.26728, 100, false),   -- شوێنە وردەکە کۆنە
    (4, 20, 34.66160, 45.26760,  5, false), (4, 2, 34.66150, 45.26750,  30, false),   -- نوێترین خۆی ڕوونە
    (5, 40, 34.66160, 45.26760, 10, false), (5, 20, 34.66360, 45.26760, 10, false),
                                            (5, 2, 34.66128, 45.26728, 100, false),   -- دوایین شوێنی ڕوون لە دەرەوەیە
    (6, 90, 34.66160, 45.26760, 10, false), (6, 2, 34.66128, 45.26728, 100, false),   -- شوێنە ڕوونەکەی لە ڕێڕەوەکەدایە
    (7, 20, 34.66160, 45.26760, 10, true),  (7, 2, 34.66128, 45.26728, 100, false),   -- GPSی ساختە
    (8, 20, 34.66160, 45.26760, 10, false), (8, 2, 34.66128, 45.26728, 900, false),   -- تەنها «شوێنی نزیکەیی»
    (9, 20, 34.66160, 45.26760, 10, false), (9, 2, 34.66128, 45.26728, null, false)   -- مۆبایلی کۆن: وردی نازانرێت
  ) p(w, ago, lat, lng, acc, mock);
insert into track_points (session_id, worker_id, at, lat, lng, acc)
values ('00000000-0000-0000-0000-000000004906', 4906, now() - interval '8 minutes', 34.66161, 45.26761, 7);

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
create temp table m49 as
select worker_id - 4900 as w, round(last_lat::numeric, 5) as lat, last_acc as acc, last_at, points from duty_overview('ppin');

select t.check((select lat = 34.66160 from m49 where w = 1), 'a cell tower fix does not pull the pin away from the GPS place');
select t.check((select acc = 100 and last_at = date_trunc('minute', now()) - interval '2 minutes' and points = 2 from m49 where w = 1),
               '…but its time and ± stay, so the doubt is visible');
select t.check((select lat = 34.66128 from m49 where w = 2), 'GPS place outside the circle: he has moved');
select t.check((select lat = 34.66128 from m49 where w = 3), 'an old GPS place (over an hour) is not used');
select t.check((select lat = 34.66150 and acc = 30 from m49 where w = 4), 'a clear newest place is shown as it is');
select t.check((select lat = 34.66128 from m49 where w = 5), 'only the last clear place counts, not an earlier one');
select t.check((select lat = 34.66161 from m49 where w = 6), 'the detailed route knows the clear place too');
select t.check((select lat = 34.66128 from m49 where w = 7), 'a fake GPS place is never used');
select t.check((select lat = 34.66128 from m49 where w = 8), 'approximate location (±900 m): the circle proves nothing');
select t.check((select lat = 34.66128 from m49 where w = 9), 'unknown accuracy: as before');

reset role;
delete from workers where id between 4901 and 4909;
delete from teams where key = 'ppin';
