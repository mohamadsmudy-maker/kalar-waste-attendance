-- 📥 نوێکردنەوەی لیستەکان بە Excel: ئۆتۆمبێل، مەخزەن، زانیاری تایبەتی
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into teams (key, name) values ('lsta', 'تیمی لیست');
insert into workers (id, team, name, job) values (3601, 'lsta', 'شۆفێری لیست', 'driver'), (3602, 'lsta', 'کرێکاری لیست', 'worker');
insert into vehicles (id, name, plate, kind) values (3601, 'ئۆتۆمبێلی لیست', '36010', 'truck');
insert into store_items (id, name, unit, kind) values (3601, 'کەرەستەی لیست', 'دانە', 'item');
insert into store_moves (item_id, kind, qty, by_name) values (3601, 'in', 50, 'x');
insert into worker_private (worker_id, national_id, extra) values (3602, '111', '[{"label": "جۆری خوێن", "value": "O+"}]');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003602', '07500003602@x', '{"name": "کرێکاری لیست", "phone": "07500003602"}');
update profiles set role = 'worker', worker_id = 3602 where id = '00000000-0000-0000-0000-000000003602';
-- تاقیکردنەوەکانی پێشوو ژمارەی دیاریکراویان بەکارهێناوە
select setval(pg_get_serial_sequence('public.vehicles', 'id'), (select max(id) from vehicles));
select setval(pg_get_serial_sequence('public.store_items', 'id'), (select max(id) from store_items));

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000003602');
select t.check(vehicles_import('[]') ->> 'status' = 'forbidden', 'worker: vehicles');
select t.check(store_items_import('[]') ->> 'status' = 'forbidden', 'worker: store');
select t.check(private_import('[]') ->> 'status' = 'forbidden', 'worker: private');

select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(vehicles_import($j$[
  {"id": 3601, "active": true, "name": "ئۆتۆمبێلی لیست", "plate": "36011", "kind": "truck", "driver_id": 3601, "year": 2018, "fuel_quota": 300},
  {"id": null, "active": true, "name": "تانکەری لیست", "plate": null, "kind": "tanker", "driver_id": null}
]$j$) = '{"status": "ok", "added": 1, "changed": 1}', 'vehicles saved');
select t.check(store_items_import($j$[
  {"id": 3601, "active": true, "name": "کەرەستەی لیست", "unit": "دانە", "kind": "item", "min_qty": 5, "life_days": 90, "on_hand": 42},
  {"id": null, "active": true, "name": "گازی لیست", "unit": "لیتر", "kind": "fuel", "min_qty": 100, "life_days": 30, "on_hand": 800}
]$j$) = '{"status": "ok", "added": 1, "changed": 1}', 'store saved');
select t.check(private_import($j$[
  {"id": 3602, "active": true, "national_id": "222", "birth_date": "1990-05-21", "address": "کەلار", "emergency_name": null, "emergency_phone": "07501234567"},
  {"id": 3601, "active": true, "national_id": "333", "birth_date": null, "address": null, "emergency_name": null, "emergency_phone": null}
]$j$) = '{"status": "ok", "added": 0, "changed": 2}', 'private saved');
reset role;
select t.check((select plate || driver_id || year || fuel_quota from vehicles where id = 3601) = '3601136012018300', 'vehicle changed');
select t.check(exists (select 1 from vehicles where name = 'تانکەری لیست' and kind = 'tanker'), 'vehicle added');
select t.check(store_on_hand(3601) = 42 and (select min_qty from store_items where id = 3601) = 5, 'count recorded as an adjust');
select t.check((select note from store_moves where item_id = 3601 and kind = 'adjust') = 'ژماردن (Excel)', 'count note');
select t.check((select store_on_hand(id) = 800 and life_days is null from store_items where name = 'گازی لیست'),
  'new fuel with opening stock, no life days');
select t.check((select national_id || birth_date || (extra -> 0 ->> 'value') from worker_private where worker_id = 3602) = '2221990-05-21O+',
  'private changed, extra kept');
select t.check((select national_id from worker_private where worker_id = 3601) = '333', 'private row created');
select t.check(not exists (select 1 from audit_log where tbl = 'worker_private' and summary like '%222%'), 'no private data in the log summary');

-- هەمووی یان هیچی
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
do $$ begin
  perform store_items_import('[{"id": null, "active": true, "name": "نوێی هەڵە", "unit": "دانە", "kind": "item"},
                               {"id": null, "active": true, "name": "کەرەستەی لیست", "unit": "دانە", "kind": "item"}]');
  raise exception 'should have failed';
exception when unique_violation then null;
end $$;
reset role;
select t.check(not exists (select 1 from store_items where name = 'نوێی هەڵە'), 'all or nothing');

-- هەمان کلیل دوو جار
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select once('00000000-0000-4000-8000-000000003699', 'vehicles_import', '{"p_rows": [{"id": null, "active": true, "name": "یەک جار", "kind": "other"}]}');
select once('00000000-0000-4000-8000-000000003699', 'vehicles_import', '{"p_rows": [{"id": null, "active": true, "name": "یەک جار", "kind": "other"}]}');
reset role;
select t.check((select count(*) from vehicles where name = 'یەک جار') = 1, 'added once');
\echo '✔ list imports'
