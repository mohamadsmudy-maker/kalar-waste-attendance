-- ⛽ گاز تەنها بە QR ـی ئۆتۆمبێل: باجی کرێکار و شۆفێر قبوڵ ناکرێت، و شۆفێرەکە هەر لە ڕاپۆرتدا دەمێنێت
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into workers (id, team, name, job) values
  (4201, 'street', 'شۆفێری گاز یەک', 'driver'), (4202, 'street', 'شۆفێری گاز دوو', 'driver'),
  (4203, 'street', 'کرێکاری گاز', 'worker');
insert into vehicles (id, name, plate, driver_id) values (4291, 'گاز 1', '42910', 4201), (4292, 'گاز 2', '42920', 4202);
insert into store_items (name, unit, kind) values ('گازی QR', 'لیتر', 'fuel'), ('کەرەستەی QR', 'دانە', 'item');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(store_receive(t.item('گازی QR'), 500) = 'ok' and store_receive(t.item('کەرەستەی QR'), 20) = 'ok', 'gas and items arrive');

-- باج: ڕەت دەکرێتەوە و هیچ تۆمار ناکرێت
select t.check(store_issue(t.item('گازی QR'), 40, p_worker => 4203, p_scanned => true) ->> 'status' = 'vehicle_only', 'no gas on a worker''s badge');
select t.check(store_issue(t.item('گازی QR'), 40, p_worker => 4201, p_scanned => true) ->> 'status' = 'vehicle_only', 'no gas on a driver''s badge either');
select t.check(once('00000000-0000-4000-8000-000000004201', 'store_issue',
                    jsonb_build_object('p_item', t.item('گازی QR'), 'p_qty', 40, 'p_worker', 4201)) ->> 'status' = 'vehicle_only', 'nor through once()');
select t.check(t.n('select store_on_hand(t.item(''گازی QR''))') = 500
               and t.n('select count(*) from store_moves where item_id = t.item(''گازی QR'') and kind = ''out''') = 0, 'nothing was recorded');

-- QR ـی ئۆتۆمبێل: تۆمار دەکرێت، و شۆفێرەکەی دەناسرێتەوە
select t.check(store_lookup('KV-4291') ->> 'driver' = 'شۆفێری گاز یەک', 'the scan shows whose vehicle it is');
select t.check(store_issue(t.item('گازی QR'), 40, p_vehicle => 4291, p_scanned => true) ->> 'status' = 'ok', 'gas on the vehicle''s QR');
select t.check(t.n('select store_on_hand(t.item(''گازی QR''))') = 460, 'the tank goes down');
select t.check((select worker_name from vehicle_fuel_history(4291) limit 1) = 'شۆفێری گاز یەک', 'the vehicle''s history names the driver');

-- ئەمڕۆ شۆفێری دووەم بە پەسەندکراوی ئۆتۆمبێلی یەکەم بەکاردێنێت
select t.check(swap_record(4202, 4291) is not null, 'the second driver uses the first vehicle today');
select t.check(store_lookup('KV-4291') ->> 'driver' = 'شۆفێری گاز دوو', 'the scan shows the driver of today');
select t.check(store_issue(t.item('گازی QR'), 30, p_vehicle => 4291, p_scanned => true) ->> 'status' = 'ok', 'gas for the borrowed vehicle');
select t.check((select worker_name from vehicle_fuel_history(4291) limit 1) = 'شۆفێری گاز دوو', 'the history names the driver of that day');
select t.check((select jsonb_object_agg(d ->> 'id', (d ->> 'liters')::numeric)
                  from jsonb_array_elements(fuel_report(iraq_now()::date, iraq_now()::date) -> 'drivers') d
                 where (d ->> 'id')::bigint in (4201, 4202)) = '{"4201": 40, "4202": 30}'::jsonb, 'gas report by driver: 40 and 30 litres');

-- کەرەستە بە باجی کرێکار وەک خۆی
select t.check(store_issue(t.item('کەرەستەی QR'), 2, p_worker => 4203, p_scanned => true) ->> 'status' = 'ok', 'items still go on a worker''s badge');
reset role;
select t.as_user('');
