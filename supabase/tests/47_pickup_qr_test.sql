-- 🪪 دوو QR ـی سەرپەرشتیار: بۆ خۆی (KW) و بۆ لایەنی تر (KP)، و پشتڕاستکردنەوەی وەرگرتنەکانی خۆی
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
insert into workers (id, team, name, job, title) values (4701, 'street', 'سەرپەرشتیاری ئیدارە', 'staff', 'سەرپەرشتیار')
  on conflict (id) do nothing;
update profiles set worker_id = null where id = '00000000-0000-0000-0000-000000000001';
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin, not linked yet
select t.check(pickup_ticket('شارەوانی') ->> 'status' = 'no_staff', 'an admin without a staff record has no QR');
reset role;
update profiles set worker_id = 4701 where id = '00000000-0000-0000-0000-000000000001';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(my_own_staff_id() = 4701 and my_staff_id() is null, 'his own staff id, without becoming a worker elsewhere');
select t.check(pickup_ticket(' ') ->> 'status' = 'invalid', 'the party needs a name');
select t.check(pickup_ticket('نوسینگەی  سەرۆکی شارەوانی') ->> 'status' = 'ok', 'a QR for another party');
select t.check(pickup_ticket('نوسینگەی سەرۆکی شارەوانی') ->> 'id' = pickup_ticket('نوسینگەی  سەرۆکی شارەوانی') ->> 'id', 'the same party keeps the same QR');
select t.check(pickup_ticket('نوسینگەی سەرۆکی شارەوانی') ->> 'party' = 'نوسینگەی سەرۆکی شارەوانی', 'spaces are tidied');
select t.check(pickup_ticket('بەشی ژمێریاری') ->> 'id' <> pickup_ticket('نوسینگەی سەرۆکی شارەوانی') ->> 'id', 'another party, another QR');
select t.check(my_pickup_parties() -> 0 #>> '{}' = 'بەشی ژمێریاری' and jsonb_array_length(my_pickup_parties()) = 2, 'recent parties, newest first');
create temp table k47 as select (pickup_ticket('نوسینگەی سەرۆکی شارەوانی') ->> 'id')::bigint id;
grant select on k47 to authenticated;

select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker
select t.check(pickup_ticket('x y') ->> 'status' = 'forbidden', 'workers cannot make one');
select t.check(t.err($$select * from pickup_tickets$$) is not null, 'nor read the tickets');

select t.as_user('00000000-0000-0000-0000-000000000002');                            -- store keeper
select t.check((select l ->> 'status' = 'ok' and (l ->> 'id')::int = 4701 and l ->> 'for' = 'نوسینگەی سەرۆکی شارەوانی'
                  from (select store_lookup('KP:' || (select id from k47)) l) x), 'the store finds the admin and the party');
select t.check((select store_lookup('kp-' || lpad((select id from k47)::text, 5, '0')) ->> 'for') is not null, 'the printed number works too');
select t.check(store_lookup('KP:999999') ->> 'status' = 'not_found', 'unknown ticket');
select t.check((store_lookup('KW:4701') ->> 'name') = 'سەرپەرشتیاری ئیدارە' and not (store_lookup('KW:4701') ? 'for'), 'his own badge QR is for himself');
reset role;
update pickup_tickets set created_at = now() - interval '400 days' where id = (select id from k47);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(store_lookup('KP:' || (select id from k47)) ->> 'status' = 'ok', 'an old QR still works: it never expires');

-- 📦 کەرەستەی دراو بە سەرپەرشتیار: خۆی پشتڕاستی دەکاتەوە
reset role;
insert into store_moves (item_id, kind, qty, worker_id, note, by_name)
select id, 'out', 1, 4701, 'بۆ: بەشی ژمێریاری', 'مەخزەن' from store_items where kind = 'item' order by id limit 1;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select count(*) from my_receipts() r where r.for_id = 4701 and r.mine and r.status = 'pending') = 1, 'the admin sees what he received');
select t.check(confirm_receipt('store', (select max(id) from store_moves where worker_id = 4701), true) = 'ok', '…and confirms it himself');
reset role;
select t.check((select confirm_status = 'yes' from store_moves where worker_id = 4701 order by id desc limit 1), 'confirmed');
select t.check(not exists (select 1 from push_outbox o join profiles p on p.id = o.user_id
                            where o.key = 'rc-s-' || (select max(id) from store_moves where worker_id = 4701) and p.role = 'supervisor'),
               'the team supervisors are not asked for him');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(admin_new_password(4701) = 'no_account', 'a new password from his staff page never touches the admin account');
reset role;
delete from store_moves where worker_id = 4701;
delete from pickup_tickets;
update profiles set worker_id = null where id = '00000000-0000-0000-0000-000000000001';
delete from workers where id = 4701;
