-- 🔂 هەر کارێک تەنها یەک جار تۆمار دەکرێت (once)
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into teams (key, name) values ('oncet', 'تیمی یەکجار'), ('oncex', 'تیمی تر');
insert into workers (id, team, name, job) values
  (3100, 'supervisors', 'چاودێری یەکجار', 'supervisor'), (3101, 'oncet', 'کرێکاری یەکجار', 'worker'),
  (3102, 'oncex', 'کرێکاری تیمی تر', 'worker'), (3103, 'oncet', 'شۆفێری یەکجار', 'driver');
insert into worker_shifts (worker_id, shift, monthly_salary) values (3101, 'morning', 300000), (3102, 'morning', 300000), (3103, 'morning', 300000);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003100', '07500003100@x', '{"name": "چاودێری یەکجار", "phone": "07500003100"}'),
  ('00000000-0000-0000-0000-000000003103', '07500003103@x', '{"name": "شۆفێری یەکجار", "phone": "07500003103"}');
update profiles set role = 'supervisor', worker_id = 3100 where id = '00000000-0000-0000-0000-000000003100';
update profiles set role = 'worker', worker_id = 3103 where id = '00000000-0000-0000-0000-000000003103';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000003100', 'oncet');
update app_settings set value = value || '{"supervisor_adjustments": true}'::jsonb where key = 'features';
insert into store_items (name, unit, kind) values ('یەکجار', 'دانە', 'item'), ('یەکجار گاز', 'لیتر', 'fuel');
insert into vehicles (id, name, plate, driver_id) values (3190, 'یەکجار 1', '31900', 3103);
insert into fine_reasons (id, title, amount) values (3199, 'هۆکاری یەکجار', 5000);
create temp table k as select gen_random_uuid() as recv, gen_random_uuid() as issue, gen_random_uuid() as short, gen_random_uuid() as fine,
  gen_random_uuid() as other, gen_random_uuid() as log, gen_random_uuid() as ask, gen_random_uuid() as shop, gen_random_uuid() as lot,
  gen_random_uuid() as give, gen_random_uuid() as back;
grant select on k to authenticated;
create or replace function t.item(p text) returns bigint language sql security definer as $$ select id from public.store_items where name = p $$;
create or replace function t.n(p text) returns bigint language plpgsql security definer as $$ declare v bigint; begin execute p into v; return v; end $$;
grant execute on function t.item(text), t.n(text) to authenticated;

-- مەخزەن: هەمان هاتن دوو جار دەنێردرێت (وەڵامی یەکەم نەگەیشت)
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(once((select recv from k), 'store_receive', jsonb_build_object('p_item', t.item('یەکجار'), 'p_qty', 10, 'p_cost', null, 'p_note', '')) = '"ok"', 'receive: first time');
select t.check(once((select recv from k), 'store_receive', jsonb_build_object('p_item', t.item('یەکجار'), 'p_qty', 10, 'p_cost', null, 'p_note', '')) = '"ok"', 'receive again: the same answer');
select t.check(t.n('select count(*) from store_moves where item_id = t.item(''یەکجار'')') = 1 and t.n('select store_on_hand(t.item(''یەکجار''))') = 10, '…but in the store only once');

-- دان بە کرێکار
select t.check((once((select issue from k), 'store_issue', jsonb_build_object('p_item', t.item('یەکجار'), 'p_qty', 2, 'p_worker', 3101, 'p_vehicle', null, 'p_note', '', 'p_replace', null, 'p_reason', null, 'p_scanned', true)) ->> 'on_hand')::numeric = 8, 'issue: first time');
select t.check((once((select issue from k), 'store_issue', jsonb_build_object('p_item', t.item('یەکجار'), 'p_qty', 2, 'p_worker', 3101, 'p_vehicle', null, 'p_note', '', 'p_replace', null, 'p_reason', null, 'p_scanned', true)) ->> 'on_hand')::numeric = 8, 'issue again: the same answer');
select t.check(t.n('select store_on_hand(t.item(''یەکجار''))') = 8 and t.n('select count(*) from worker_equipment where worker_id = 3101') = 1, '…two pieces left the store, not four');

-- ڕەتکردنەوە هەڵناگیرێت: دوای هاتنی کەرەستە هەمان کلیل کار دەکات
select t.check(once((select short from k), 'store_issue', jsonb_build_object('p_item', t.item('یەکجار'), 'p_qty', 20, 'p_worker', 3101)) ->> 'status' = 'short', 'not enough in the store');
select t.check(store_receive(t.item('یەکجار'), 100) = 'ok', 'more arrives');
select t.check(once((select short from k), 'store_issue', jsonb_build_object('p_item', t.item('یەکجار'), 'p_qty', 20, 'p_worker', 3101)) ->> 'status' = 'ok', 'a refused job may be sent again');
select t.check(t.n('select store_on_hand(t.item(''یەکجار''))') = 88, 'stock is right');

-- هەمان کلیل بۆ کارێکی تر
select t.check(t.err(format('select once(%L, ''store_receive'', ''{}'')', (select issue from k))) like '%invalid key%', 'a key belongs to one job');
select t.check(t.err(format('select once(%L, ''drop_all'', ''{}'')', gen_random_uuid())) like '%unknown_job%', 'only known jobs');

-- وەرشە
select t.check(once((select shop from k), 'workshop_save', jsonb_build_object('p_vehicle', 3190, 'p_kind', 'repair', 'p_work', 'گۆڕینی برێک', 'p_parts',
  jsonb_build_array(jsonb_build_object('name', 'یەکجار', 'qty', 3, 'price', 1000, 'item', t.item('یەکجار'))), 'p_labor', 5000, 'p_date', null)) ->> 'cost' = '8000', 'workshop: first time');
select t.check(once((select shop from k), 'workshop_save', jsonb_build_object('p_vehicle', 3190, 'p_kind', 'repair', 'p_work', 'گۆڕینی برێک', 'p_parts',
  jsonb_build_array(jsonb_build_object('name', 'یەکجار', 'qty', 3, 'price', 1000, 'item', t.item('یەکجار'))), 'p_labor', 5000, 'p_date', null)) ->> 'cost' = '8000', 'workshop again: the same answer');
select t.check(t.n('select count(*) from vehicle_repairs where vehicle_id = 3190') = 1 and t.n('select store_on_hand(t.item(''یەکجار''))') = 85, '…one repair, parts taken once');

-- بەشی چاودێر (لۆت): دروستکردن، دان، گەڕاندنەوە
select t.check(once((select lot from k), 'store_lot_create', jsonb_build_object('p_item', t.item('یەکجار'), 'p_holder', 3100, 'p_qty', 30, 'p_note', '')) ->> 'status' = 'ok', 'lot: first time');
select t.check(once((select lot from k), 'store_lot_create', jsonb_build_object('p_item', t.item('یەکجار'), 'p_holder', 3100, 'p_qty', 30, 'p_note', '')) ->> 'status' = 'ok', 'lot again');
select t.check(t.n('select count(*) from store_lots where holder = 3100') = 1 and t.n('select store_on_hand(t.item(''یەکجار''))') = 55, '…one lot');
select t.check(once((select back from k), 'store_lot_return', jsonb_build_object('p_lot', t.n('select id from store_lots where holder = 3100'), 'p_qty', 5, 'p_note', '')) ->> 'remaining' = '25', 'return 5');
select t.check(once((select back from k), 'store_lot_return', jsonb_build_object('p_lot', t.n('select id from store_lots where holder = 3100'), 'p_qty', 5, 'p_note', '')) ->> 'remaining' = '25', 'return again: the same answer');
select t.check(t.n('select qty - given from store_lots where holder = 3100') = 25, '…5 came back, not 10');
select t.as_user('00000000-0000-0000-0000-000000003100');
select t.check(once((select give from k), 'store_lot_give', jsonb_build_object('p_lot', t.n('select id from store_lots where holder = 3100'), 'p_worker', 3103)) ->> 'status' = 'ok', 'give from the lot');
select t.check(once((select give from k), 'store_lot_give', jsonb_build_object('p_lot', t.n('select id from store_lots where holder = 3100'), 'p_worker', 3103)) ->> 'status' = 'ok', 'give again: ok, not «he already has one»');
select t.check(t.n('select given from store_lots where holder = 3100') = 1, '…one piece');

-- لێبڕین: ڕێساکانی خشتەکە (RLS) هەر کاردەکەن
select t.check((once((select fine from k), 'adjustments', jsonb_build_object('worker_id', 3101, 'kind', 'deduction', 'amount', 5000, 'reason_id', 3199, 'work_date', iraq_now()::date, 'shift', 'morning', 'note', null, 'lat', 34.6, 'lng', 45.3)) #>> '{workers,name}') = 'کرێکاری یەکجار', 'fine: the answer carries the worker for printing');
select t.check((once((select fine from k), 'adjustments', jsonb_build_object('worker_id', 3101, 'kind', 'deduction', 'amount', 5000, 'reason_id', 3199, 'work_date', iraq_now()::date, 'shift', 'morning', 'note', null, 'lat', 34.6, 'lng', 45.3)) #>> '{fine_reasons,title}') = 'هۆکاری یەکجار', 'fine again: the same row');
select t.check(t.n('select count(*) from adjustments where worker_id = 3101') = 1 and t.n('select sum(amount) from adjustments where worker_id = 3101') = 5000, '…the worker pays once');
select t.check(t.err(format('select once(%L, ''adjustments'', %L)', (select other from k), jsonb_build_object('worker_id', 3102, 'kind', 'deduction', 'amount', 5000, 'reason_id', 3199, 'work_date', iraq_now()::date))) like '%row-level security%', 'another team: refused as before');
select t.check(t.err(format('select once(%L, ''adjustments'', %L)', gen_random_uuid(), jsonb_build_object('worker_id', 3101, 'kind', 'deduction', 'amount', 1, 'reason_id', 3199, 'work_date', iraq_now()::date))) like '%row-level security%', 'a different amount than the list: refused as before');
select t.check(not exists (select 1 from done_jobs where key = (select other from k)), 'a refused job leaves no key');

-- کەسێکی تر ناتوانێت کلیلی من ببینێت یان بەکاری بهێنێت
select t.as_user('00000000-0000-0000-0000-000000003103');
select t.check((select count(*) from done_jobs) = 0, 'others see none of my keys');
select t.check(t.err(format('select once(%L, ''adjustments'', ''{}'')', (select fine from k))) like '%invalid key%', 'and cannot replay them');

-- شۆفێر: تۆماری ڕۆژ و داواکاری چاککردنەوە
select t.check(once((select log from k), 'vehicle_logs', jsonb_build_object('vehicle_id', 3190, 'work_date', iraq_now()::date, 'shift', 'morning', 'trips', 3, 'fuel_liters', 40, 'fuel_cost', 40000, 'odometer', null, 'note', null)) = '"ok"', 'log: first time');
select t.check(once((select log from k), 'vehicle_logs', jsonb_build_object('vehicle_id', 3190, 'work_date', iraq_now()::date, 'shift', 'morning', 'trips', 3, 'fuel_liters', 40, 'fuel_cost', 40000, 'odometer', null, 'note', null)) = '"ok"', 'log again');
select t.check(t.n('select sum(trips) from vehicle_logs where vehicle_id = 3190') = 3, '…three trips, not six');
select t.check(once((select ask from k), 'vehicle_repairs', jsonb_build_object('vehicle_id', 3190, 'description', 'دەنگی لێدێت', 'urgent', true)) = '"ok"', 'driver asks for a repair');
select t.check(once((select ask from k), 'vehicle_repairs', jsonb_build_object('vehicle_id', 3190, 'description', 'دەنگی لێدێت', 'urgent', true)) = '"ok"', 'asks again');
select t.check(t.n('select count(*) from vehicle_repairs where vehicle_id = 3190 and status = ''open'' and urgent') = 1, '…one request');

-- بێ چوونەژوورەوە
select t.as_user('');
select t.check(t.err(format('select once(%L, ''vehicle_logs'', ''{}'')', gen_random_uuid())) like '%forbidden%', 'signed out: refused');
reset role;
select t.check(not has_function_privilege('anon', 'public.once(uuid, text, jsonb)', 'execute') and not has_table_privilege('anon', 'public.done_jobs', 'select'), 'anon has nothing here');
\echo '✔ once'
