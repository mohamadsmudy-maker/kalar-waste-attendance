-- 🎛 سویچەکانی سکاڵا و QR ـی «بۆ لایەنی تر»: سێرڤەر خۆی جێبەجێیان دەکات
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
delete from staff_complaints;
insert into workers (id, team, name, job, title) values (4801, 'street', 'سەرپەرشتیاری ئیدارە', 'staff', 'سەرپەرشتیار')
  on conflict (id) do nothing;
update profiles set worker_id = 4801 where id = '00000000-0000-0000-0000-000000000001';
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(set_features('{"staff_complaints": false, "complaints_per_day": 99, "pickup_qr_days": 0}') = 'ok', 'switches are saved');
select t.check((features() ->> 'complaints_per_day')::int = 20 and (features() ->> 'pickup_qr_days')::int = 1, 'numbers stay in range');

select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker
select t.check(send_staff_complaint('سڵاو') = 'off', 'complaints switched off: nothing is sent');
select t.check(set_features('{"staff_complaints": true}') = 'forbidden', 'a worker cannot switch it back');

select t.as_user('00000000-0000-0000-0000-000000000001');
select set_features('{"staff_complaints": true, "complaint_voice": false, "complaint_photo": false, "complaints_per_day": 2}');
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(send_staff_complaint(null, null, 'staff/00000000-0000-0000-0000-000000000005/a.m4a', 5) = 'part_off', 'voice switched off');
select t.check(send_staff_complaint(null, 'staff/00000000-0000-0000-0000-000000000005/a.jpg') = 'part_off', 'photo switched off');
select t.check(send_staff_complaint('یەک') = 'ok' and send_staff_complaint('دوو') = 'ok', 'text still works');
select t.check(send_staff_complaint('سێ') = 'limit', 'the daily limit follows the setting');

-- 📦 QR ـی «بۆ لایەنی تر»
select t.as_user('00000000-0000-0000-0000-000000000001');
select set_features('{"pickup_qr": true, "pickup_qr_days": 10}');
create temp table k48 as select (pickup_ticket('بەشی ژمێریاری') ->> 'id')::bigint id;
grant select on k48 to authenticated;
reset role;
update pickup_tickets set created_at = now() - interval '11 days' where id = (select id from k48);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- store keeper
select t.check(store_lookup('KP:' || (select id from k48)) ->> 'status' = 'ok', 'the QR does not expire');
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table n48 as select (pickup_ticket('بەشی ژمێریاری') ->> 'id')::bigint id;
grant select on n48 to authenticated;
select t.check((select id from n48) = (select id from k48), 'the same party keeps the same QR, so the store counts it as one');
select set_features('{"pickup_qr": false}');
select t.check(pickup_ticket('بەشی ژمێریاری') ->> 'status' = 'off', 'switched off: no new QR');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(store_lookup('KP:' || (select id from n48)) ->> 'status' = 'off', '…and the store refuses old ones');
select t.check(store_lookup('KW:4801') ->> 'status' = 'ok', 'his own badge QR still works');

reset role;
delete from app_settings where key = 'features';
delete from staff_complaints;
delete from pickup_tickets;
update profiles set worker_id = null where id = '00000000-0000-0000-0000-000000000001';
delete from workers where id = 4801;
