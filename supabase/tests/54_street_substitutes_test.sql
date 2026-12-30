-- 🔁 جێگرەوە تەنها لە کرێکارانی سەر جادە، هەرگیز لە ناوبازاڕ
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into workers (id, team, name, job) values
  (5401, 'street', 'جادەی جێگرەوە', 'worker'), (5402, 'market', 'بازاڕی جێگرەوە', 'worker'), (5403, 'compactor', 'کابیسەی جێگرەوە', 'worker');
insert into worker_shifts (worker_id, shift) values (5401, 'morning'), (5402, 'morning'), (5403, 'morning');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table aw as
select k, array_agg(worker_id order by worker_id) filter (where worker_id between 5401 and 5403) ids
  from (values ('compactor'), ('market'), ('street')) v(k), lateral available_workers(k, 'morning') group by k;
select t.check((select ids = '{5401}' from aw where k = 'compactor'), 'the compactor team gets street workers only');
select t.check((select ids = '{5401}' from aw where k = 'market'), 'so does the market');
select t.check((select ids = '{5403}' from aw where k = 'street'), 'the street team itself: anyone but the market');
reset role;
delete from worker_shifts where worker_id between 5401 and 5403;
delete from workers where id between 5401 and 5403;
