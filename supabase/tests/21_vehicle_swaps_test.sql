-- 🔄 گۆڕینی سەیارە: شۆفێر داوا دەکات، چاودێری کابیسە پەسەندی دەکات، کیلۆمەتر دەچێتە سەر سەیارەی بەکارهاتوو
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into workers (id, team, name, job) values (9600, 'compactor', 'شۆفێری A', 'driver'), (9601, 'compactor', 'شۆفێری B', 'driver');
insert into worker_shifts (worker_id, shift, monthly_salary) values (9600, 'morning', 1), (9601, 'morning', 1);
insert into vehicles (id, name, driver_id) values (9600, 'A کابیسە', 9600), (9601, 'B کابیسە', 9601), (9602, 'C بێ شۆفێر', null);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000009600', '07509600000@x', '{"name": "شۆفێری A", "phone": "07509600000"}');
update profiles set role = 'worker', worker_id = 9600 where id = '00000000-0000-0000-0000-000000009600';
delete from push_outbox;

-- شۆفێر A: سەیارەکەم خراپ بوو، B بەکاردێنم، کاتژمێر ٢٣:٠٠ دەردەچم
select t.as_user('00000000-0000-0000-0000-000000009600');
do $$ begin
  perform swap_request(9600, null, 'broken', null);
  raise exception 'FAILED: same vehicle';
exception when others then
  if sqlerrm like 'FAILED%' then raise; end if;
end $$;
select t.check(swap_request(9601, '23:00', 'broken', 'برێک') > 0, 'driver asks for a swap');
select t.check((select count(*) from swaps_list()) = 1, 'driver sees his request');
select t.check((select status from swaps_list()) = 'pending' and not (select can_decide from swaps_list()), 'pending, driver cannot decide');
select t.check(swap_decide((select id from vehicle_swaps where driver_id = 9600), true) = 'forbidden', 'driver cannot approve himself');
select t.check((select count(*) from swap_vehicle_options()) >= 3, 'driver can list vehicles');

select t.as_user('');
select t.check((select count(*) from push_outbox o join profiles p on p.id = o.user_id
                 where o.key like 'swap-%' and p.id = '00000000-0000-0000-0000-000000000009') = 1,
               'compactor supervisor is notified');
select t.check(not exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000000002' and key like 'swap-%'),
               'street supervisor is not notified');

-- چاودێری شەقام ناتوانێت، چاودێری کابیسە دەتوانێت
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check((select count(*) from swaps_list()) = 0, 'street supervisor does not see it');
select t.check(swap_decide((select id from vehicle_swaps where driver_id = 9600), true) = 'forbidden', 'street supervisor cannot approve');
select t.as_user('00000000-0000-0000-0000-000000000009');
select t.check((select can_decide from swaps_list() where driver_id = 9600), 'compactor supervisor can decide');
select t.check(swap_decide((select id from vehicle_swaps where driver_id = 9600), true, null) = 'ok', 'approved');
select t.check(swap_decide((select id from vehicle_swaps where driver_id = 9600), false, null) = 'done', 'cannot decide twice');
select t.as_user('');
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000009600' and key like 'swap-d-%'),
               'driver is told it was approved');

-- کیلۆمەتر: ڕێڕەوی A (~٢.٧ کم) دەچێتە سەر B نەک A
insert into duty_sessions (id, worker_id, shift, work_date, started_at)
  values ('cccccccc-0000-0000-0000-00000000c600', 9600, 'morning', iraq_now()::date, now());
insert into track_points (session_id, worker_id, at, lat, lng, acc)
select 'cccccccc-0000-0000-0000-00000000c600', 9600, (iraq_now()::date + time '10:00') at time zone 'Asia/Baghdad' + make_interval(mins => i), 34.63, 45.30 + i * 0.003, 5
  from generate_series(0, 9) i;
select t.check(vehicle_day_km(9600, iraq_now()::date) = 0, 'broken vehicle gets no km');
select t.check(vehicle_day_km(9601, iraq_now()::date) between 2.4 and 3.0, 'the used vehicle gets the km');

-- شۆفێر داوایەکی نوێ دەکات ← کۆنەکە هەڵدەوەشێتەوە و دووبارە پەسەندکردنی دەوێت
select t.as_user('00000000-0000-0000-0000-000000009600');
select t.check(swap_request(9602, null, 'workshop', null) > 0, 'new request replaces the old one');
select t.as_user('');
select t.check((select count(*) from vehicle_swaps where driver_id = 9600 and status in ('pending', 'approved')) = 1, 'only one active');
select t.check(vehicle_day_km(9600, iraq_now()::date) between 2.4 and 3.0, 'pending swap does not move km');

-- چاودێر بۆ شۆفێر تۆماری دەکات ← یەکسەر پەسەندکراو
select t.as_user('00000000-0000-0000-0000-000000000009');
select t.check(swap_record(9600, 9601, '22:00', 'broken', null) > 0, 'supervisor records a swap');
select t.check((select status from vehicle_swaps where driver_id = 9600 order by id desc limit 1) = 'approved', 'recorded = approved');
select t.check(swap_cancel((select id from vehicle_swaps where driver_id = 9600 order by id desc limit 1)) = 'ok', 'supervisor cancels');
select t.as_user('');
delete from duty_sessions where worker_id = 9600;
