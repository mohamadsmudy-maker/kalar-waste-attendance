-- 🔑 پاسۆردی هیچ کەسێک خۆکار ناگۆڕێت
-- (t.person لە 43 و t.uid لە 44_phase_two_test.sql ـەوە دێن)
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');

-- ١. تەنها ئەم فەنکشنانە دەست لە پاسۆرد دەدەن. ئەگەر یەکێکی تر زیاد کرا، ئەم تاقیکردنەوەیە دەوەستێت:
--    دوو یەکەم = پاسۆردی یەکەمی ئەکاونتی تازە، دوو کۆتایی = سەرپەرشتیار بۆ یەک کەس بە دەستی خۆی
select t.check((select array_agg(p.proname::text order by p.proname) from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.prosrc ilike '%encrypted_password%')
               = array['admin_create_account', 'admin_create_accounts', 'admin_new_password', 'admin_set_password'],
               'only these functions can write a password');
select t.check(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.proname in ('admin_create_account', 'admin_create_accounts') and p.prosrc ~* 'update\s+auth\.users'),
               'making accounts never touches an existing one');
select t.check(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                 where n.nspname = 'public' and p.prosrc ~ 'admin_(new|set)_password'),
               'nothing in the database calls them: only the admin, by hand');
select t.check(to_regprocedure('public.admin_new_cards(bigint,text)') is null, 'the old card function (it reset passwords) is gone');

-- ٢. کارت و ئەکاونت: پاسۆردەکان وەک خۆیان دەمێننەوە
insert into teams (key, name) values ('nopw', 'تیمی پاسۆرد');
select t.person(5701, 'nopw', 'کرێکاری یەک'), t.person(5702, 'nopw', 'کرێکاری دوو');
update auth.users set encrypted_password = extensions.crypt('old-' || email, extensions.gen_salt('bf', 4)) where encrypted_password is null or encrypted_password = '';
create temp table pw57 as select id, encrypted_password as h from auth.users;
create temp table staff57 as select worker_id from profiles where role = 'admin' and worker_id is not null limit 1;
create or replace function t.pw_changed() returns bigint language sql as $$
  select count(*) from pw57 k join auth.users u using (id) where u.encrypted_password is distinct from k.h $$;
grant select on staff57 to authenticated;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(jsonb_array_length(admin_qr_cards(p_team => 'nopw')) = 2, 'cards for the whole team');
select t.check((select bool_and(x ->> 'qr' like 'KWA1:%' and not x ? 'password') from jsonb_array_elements(admin_qr_cards(p_team => 'nopw')) x), 'a qr each, no password');
select t.check(jsonb_array_length(admin_qr_cards(p_worker => 5701)) = 1, 'a card for one person');
select t.check(admin_qr_cards() = '[]', 'nobody chosen, nothing done');
select t.check(jsonb_array_length(admin_login_qr(array[5701::bigint, 5702])) = 2, 'qr for new accounts');
select t.check((select count(*) from staff57) = 0 or (select admin_qr_cards(p_worker => worker_id) from staff57) = '[]', 'no card for an admin');
select t.check(admin_revoke_login_qr(5701) = 'ok', 'a lost card is cancelled');
select count(*) from admin_create_accounts('nopw') \g /dev/null
select count(*) from admin_create_account(5701) \g /dev/null
reset role;
select t.check(t.pw_changed() = 0, 'none of this changed a password');
select t.check((select summary like '%پاسۆرد نەگۆڕا%' from audit_log where summary like 'کارتی QR%' order by id desc limit 1), 'the log says so too');

-- ٣. ڕێگەکەی سەرپەرشتیار: یەک کەس، و لە تۆماردا دەنووسرێت
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table new57 as select admin_new_password(5701) as p;
reset role;
select t.check((select p ~ '^\d{6}$' from new57), 'a new password for one person');
select t.check(t.pw_changed() = 1 and (select encrypted_password = extensions.crypt((select p from new57), encrypted_password) from auth.users where id = t.uid(5701)::uuid),
               'only that person''s password changed');
select t.check((select summary like 'پاسۆردی نوێ بۆ %' from audit_log order by id desc limit 1), 'and it is in the log');

-- ٤. کەسی تر ناتوانێت
set role authenticated;
select t.as_user(t.uid(5702));
select t.check(admin_qr_cards(p_worker => 5702) is null and admin_new_password(5702) = 'forbidden' and admin_set_password(t.uid(5702)::uuid, 'x123456') = 'forbidden',
               'workers cannot');
reset role;
select t.check(t.pw_changed() = 1, 'still only the one');
select t.as_user('');
delete from login_qr where user_id in (t.uid(5701)::uuid, t.uid(5702)::uuid);
delete from profiles where worker_id in (5701, 5702);
delete from workers where id in (5701, 5702);
delete from teams where key = 'nopw';
