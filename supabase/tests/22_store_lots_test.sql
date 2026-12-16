-- 📦 دانی کەرەستە بە کۆمەڵ لە ڕێگەی چاودێرەوە
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into workers (id, team, name, job) values
  (9700, 'supervisors', 'چاودێری لۆت', 'supervisor'),
  (9701, 'street', 'کرێکاری یەک', 'worker'), (9702, 'street', 'کرێکاری دوو', 'worker'),
  (9703, 'street', 'چاودێری تر', 'supervisor');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000009700', '07509700000@x', '{"name": "چاودێری لۆت", "phone": "07509700000"}'),
  ('00000000-0000-0000-0000-000000009703', '07509703000@x', '{"name": "چاودێری تر", "phone": "07509703000"}');
update profiles set role = 'supervisor', worker_id = 9700 where id = '00000000-0000-0000-0000-000000009700';
update profiles set role = 'supervisor', worker_id = 9703 where id = '00000000-0000-0000-0000-000000009703';
insert into store_items (name, unit, kind) values ('هێلەکی لۆت', 'دانە', 'item');
delete from push_outbox;

-- مەخزەندار (ئەدمین): ٥٠ داخل دەکات، ٤٠ دەداتە چاودێر
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(store_receive((select id from store_items where name = 'هێلەکی لۆت'), 50) = 'ok', 'receive 50');
select t.check(exists (select 1 from store_lot_holders() where id = 9700), 'supervisor is a lot holder');
select t.check(store_lot_create((select id from store_items where name = 'هێلەکی لۆت'), 9700, 60) ->> 'status' = 'short', 'cannot give more than stock');
select t.check(store_lot_create((select id from store_items where name = 'هێلەکی لۆت'), 9701, 5) ->> 'status' = 'not_found', 'only supervisors hold lots');
select t.check(store_lot_create((select id from store_items where name = 'هێلەکی لۆت'), 9700, 40, 'بۆ تیمی شەقام') ->> 'status' = 'ok', 'lot of 40');
select t.check((select on_hand from store_stock() where name = 'هێلەکی لۆت') = 10
               and (select held from store_stock() where name = 'هێلەکی لۆت') = 40, 'stock 10, held 40');
select t.as_user('');
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000009700' and key like 'lot-%'), 'holder is notified');

-- چاودێرێکی تر ناتوانێت
select t.as_user('00000000-0000-0000-0000-000000009703');
select t.check((select count(*) from store_lots_list()) = 0, 'other supervisor sees nothing');
select t.check(store_lot_give((select id from store_lots where holder = 9700), 9701) ->> 'status' = 'forbidden', 'other supervisor cannot give');

-- خاوەنی لۆت: سکان ← دان
select t.as_user('00000000-0000-0000-0000-000000009700');
select t.check((select remaining from store_lots_list()) = 40, 'holder sees 40 remaining');
select t.check(store_lot_check((select id from store_lots where holder = 9700), 'KW:9701') ->> 'name' = 'کرێکاری یەک', 'QR resolves the worker');
select t.check(store_lot_check((select id from store_lots where holder = 9700), 'KV:1') ->> 'status' = 'unknown', 'vehicle QR is rejected');
select t.check(store_lot_give((select id from store_lots where holder = 9700), 9701) ->> 'status' = 'ok', 'give to worker 1');
select t.check(store_lot_give((select id from store_lots where holder = 9700), 9701) ->> 'status' = 'has_open', 'double scan is caught');
select t.check((store_lot_check((select id from store_lots where holder = 9700), 'KW:9701') ->> 'this_lot')::boolean, 'check says: got it from this lot');
select t.check(store_lot_give((select id from store_lots where holder = 9700), 9702) ->> 'status' = 'ok', 'give to worker 2');
select t.check(store_lot_give((select id from store_lots where holder = 9700), 9702, 'broken') ->> 'status' = 'ok', 'replace a broken one');
select t.check((select remaining from store_lots_list()) = 37, '37 left with the supervisor');
select t.check((select count(*) from store_lot_given((select id from store_lots where holder = 9700))) = 3, 'three hand-outs listed');

select t.as_user('');
select t.check((select count(*) from worker_equipment where worker_id = 9701 and item = 'هێلەکی لۆت' and returned_on is null) = 1, 'worker 1 has it on his account');
select t.check((select count(*) from worker_equipment where worker_id = 9702 and item = 'هێلەکی لۆت' and returned_on is null) = 1, 'worker 2: old one closed, new one open');
select t.check((select count(*) from store_moves m join store_items i on i.id = m.item_id
                 where i.name = 'هێلەکی لۆت' and m.kind = 'out' and m.closed_reason = 'broken') = 1, 'old move closed as broken');

-- هەڵوەشاندنەوەی هەڵە
select t.as_user('00000000-0000-0000-0000-000000009700');
select t.check(store_lot_undo((select max(id) from store_moves where worker_id = 9702 and lot_id is not null)) = 'ok', 'undo the replacement');
select t.as_user('');
select t.check((select count(*) from worker_equipment where worker_id = 9702 and item = 'هێلەکی لۆت' and returned_on is null) = 1
               and (select count(*) from store_moves where worker_id = 9702 and closed_reason is not null) = 0, 'old one reopened');
select t.check((select given from store_lots where holder = 9700) = 2, 'given back to 2');

-- بیرخستنەوەی ئێوارە بۆ چاودێر
select t.as_user('');
select lots_evening_alerts();
select t.check((select body from push_outbox o join profiles p on p.id = o.user_id
                 where p.worker_id = 9700 and o.key like 'lots-eve-%') like '%38 هێلەکی لۆت%', 'holder reminded of 38 left');
select t.check(lots_evening_alerts() = 0, 'reminder only once a day');

-- مەخزەندار بەشێک وەردەگرێتەوە (٢٠ لە ٣٨) ← لەسەر چاودێر لادەچێت و دەچێتە مەخزەن
select t.as_user('00000000-0000-0000-0000-000000009700');
select t.check(store_lot_return((select id from store_lots where holder = 9700), 5) ->> 'status' = 'forbidden', 'the supervisor cannot book a return himself');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select on_hand from store_stock() where name = 'هێلەکی لۆت') = 10, 'stock unchanged by hand-outs');
select t.check(store_lot_return((select id from store_lots where holder = 9700), 39) ->> 'status' = 'too_many', 'cannot return more than he holds');
select t.check(store_lot_return((select id from store_lots where holder = 9700), 0) ->> 'status' = 'invalid', 'zero is invalid');
select t.check(store_lot_return((select id from store_lots where holder = 9700), 20, 'زیادە بوو') ->> 'status' = 'ok', 'return 20 of 38');
select t.check((select on_hand from store_stock() where name = 'هێلەکی لۆت') = 30
               and (select held from store_stock() where name = 'هێلەکی لۆت') = 18, 'stock 30, still held 18');
select t.check((select remaining from store_lots_list() where holder = 9700) = 18
               and (select taken from store_lots_list() where holder = 9700) = 40
               and (select back from store_lots_list() where holder = 9700) = 20, 'list: taken 40, back 20, remaining 18');
select t.check((select count(*) from store_lot_returns_list((select id from store_lots where holder = 9700))) = 1, 'return is logged');
select t.as_user('');
select t.check(exists (select 1 from push_outbox o join profiles p on p.id = o.user_id
                        where p.worker_id = 9700 and o.key like 'lot-ret-%' and o.body like '%ماوە لات: 18%'), 'supervisor is told');
select t.as_user('00000000-0000-0000-0000-000000009700');
select t.check((select remaining from store_lots_list()) = 18, 'supervisor sees 18 left');
select t.check((select count(*) from store_lot_returns_list((select id from store_lots where holder = 9700))) = 1, 'supervisor sees the return');

-- مەخزەندار دادەخات ← ١٨ ـی ماوە دەگەڕێتەوە
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((store_lot_close((select id from store_lots where holder = 9700)) ->> 'returned')::int = 18, '18 returned on close');
select t.check((select returned from store_lots where holder = 9700) = 38, 'total returned 38');
select t.check((select on_hand from store_stock() where name = 'هێلەکی لۆت') = 48
               and (select held from store_stock() where name = 'هێلەکی لۆت') = 0, 'stock 48 after close');
select t.as_user('00000000-0000-0000-0000-000000009700');
select t.check(store_lot_give((select id from store_lots where holder = 9700), 9701, 'lost') ->> 'status' = 'closed', 'closed lot cannot give');
select t.as_user('');
