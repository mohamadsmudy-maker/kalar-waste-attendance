-- 📢 چاودێر بۆ تیمەکانی خۆی ئاگاداری دەنووسێت، و سەرپەرشتیار ئاگادار دەکرێتەوە
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into teams (key, name) values ('sanna', 'تیمی ئا'), ('sannb', 'تیمی بێ');
insert into workers (id, team, name, job) values (3300, 'supervisors', 'چاودێری ئا', 'supervisor'), (3301, 'sanna', 'کرێکاری ئا', 'worker'),
  (3302, 'sannb', 'کرێکاری بێ', 'worker'), (3303, 'supervisors', 'چاودێری بێ', 'supervisor');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003300', '07500003300@x', '{"name": "چاودێری ئا", "phone": "07500003300"}'),
  ('00000000-0000-0000-0000-000000003301', '07500003301@x', '{"name": "کرێکاری ئا", "phone": "07500003301"}'),
  ('00000000-0000-0000-0000-000000003302', '07500003302@x', '{"name": "کرێکاری بێ", "phone": "07500003302"}'),
  ('00000000-0000-0000-0000-000000003303', '07500003303@x', '{"name": "چاودێری بێ", "phone": "07500003303"}');
update profiles set role = 'supervisor', worker_id = 3300 where id = '00000000-0000-0000-0000-000000003300';
update profiles set role = 'worker', worker_id = 3301 where id = '00000000-0000-0000-0000-000000003301';
update profiles set role = 'worker', worker_id = 3302 where id = '00000000-0000-0000-0000-000000003302';
update profiles set role = 'supervisor', worker_id = 3303 where id = '00000000-0000-0000-0000-000000003303';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000003300', 'sanna'), ('00000000-0000-0000-0000-000000003303', 'sannb');
insert into push_tokens (token, user_id, platform) values
  ('tok-ann-admin-xxxxxxxxxxxxxxxxxxxxxxxxx', '00000000-0000-0000-0000-000000000001', 'android'),
  ('tok-ann-w1-xxxxxxxxxxxxxxxxxxxxxxxxxxxx', '00000000-0000-0000-0000-000000003301', 'android');
delete from push_outbox;
create temp table ids (k text primary key, id bigint);
grant all on ids to authenticated;

set role authenticated;
-- چاودێر: بۆ تیمی خۆی
select t.as_user('00000000-0000-0000-0000-000000003300');
select t.check(save_announcement(null, 'سبەینێ زووتر دەست پێ دەکەین', 'info', array['sanna'], 24, true, true) ->> 'status' = 'ok', 'supervisor posts for his team');
insert into ids select 'a', max(id) from announcements_list() x(j), jsonb_array_elements(j) e(r), lateral (select (r ->> 'id')::bigint id) z;
select t.check(save_announcement(null, 'بۆ هەمووان', 'info', null, 24) ->> 'status' = 'forbidden', 'not for everyone');
select t.check(save_announcement(null, 'بۆ تیمی تر', 'info', array['sannb'], 24) ->> 'status' = 'forbidden', 'not for another team');
select t.check(save_announcement(null, 'بۆ کەسێک', 'info', null, 24, true, false, array[3301]::bigint[]) ->> 'status' = 'forbidden', 'not for chosen people');
select t.check(announcement_reach(array['sanna']) ->> 'people' = '2' and announcement_reach(array['sannb']) is null, 'reach: only his teams');
select t.check(jsonb_array_length(announcements_list()) = 1 and (announcements_list() -> 0 ->> 'mine')::boolean, 'sees only his own');

reset role;
select t.as_user('');
select t.check((select by_role from announcements where id = (select id from ids where k = 'a')) = 'supervisor', 'stored as written by a supervisor');
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000000001' and key like 'ann-sup-%' and body like '%تیمی ئا%'), 'the admin is notified, with the team');
select t.check(exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000003301' and key like 'ann-%-1'), 'his worker gets it');
select t.check(not exists (select 1 from push_outbox where user_id = '00000000-0000-0000-0000-000000003302'), 'the other team does not');
set role authenticated;

-- کرێکار هەر دەیبینێت، هی تیمی تر نایبینێت
select t.as_user('00000000-0000-0000-0000-000000003301');
select t.check(my_announcements() -> 0 ->> 'body' = 'سبەینێ زووتر دەست پێ دەکەین', 'worker of the team sees it');
select t.check(save_announcement(null, 'کرێکار', 'info', array['sanna'], 24) ->> 'status' = 'forbidden', 'a worker cannot post');
select t.as_user('00000000-0000-0000-0000-000000003302');
select t.check(jsonb_array_length(my_announcements()) = 0, 'other team sees nothing');

-- چاودێرێکی تر: نە دەیبینێت، نە دەیگۆڕێت
select t.as_user('00000000-0000-0000-0000-000000003303');
select t.check(jsonb_array_length(announcements_list()) = 0, 'another supervisor sees none of it');
select t.check(announcement_active((select id from ids where k = 'a'), false) = 'forbidden'
  and announcement_delete((select id from ids where k = 'a')) = 'forbidden'
  and save_announcement((select id from ids where k = 'a'), 'گۆڕین', 'info', array['sannb'], -1) ->> 'status' = 'forbidden', 'and cannot change it');

-- خاوەنەکەی دەیگۆڕێت، بەڵام نایباتە تیمێکی تر
select t.as_user('00000000-0000-0000-0000-000000003300');
select t.check(save_announcement((select id from ids where k = 'a'), 'سبەینێ کاتژمێر 5', 'urgent', array['sanna'], -1) ->> 'status' = 'ok', 'owner edits it');
select t.check(save_announcement((select id from ids where k = 'a'), 'x', 'info', array['sanna', 'sannb'], -1) ->> 'status' = 'forbidden', 'not into another team');
select t.check(announcement_active((select id from ids where k = 'a'), false) = 'ok', 'owner switches it off');

-- سەرپەرشتیار: هەمووی دەبینێت و دەیگۆڕێت
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_announcement(null, 'هی سەرپەرشتیار', 'info', null, 24) ->> 'status' = 'ok', 'admin posts for everyone');
select t.check((select count(*) from jsonb_array_elements(announcements_list()) e where e ->> 'by_role' = 'supervisor' and e ->> 'created_by_name' = 'چاودێری ئا') = 1
  and (select count(*) from jsonb_array_elements(announcements_list()) e where e ->> 'by_role' = 'admin') >= 1, 'admin sees both, with who wrote them');
select t.check(announcement_active((select id from ids where k = 'a'), true) = 'ok', 'admin can switch a supervisor''s back on');
reset role;
select t.check((select count(*) from push_outbox where key like 'ann-sup-%') = 1, 'the admin is not notified about his own or about edits');
select t.check(not has_function_privilege('authenticated', 'public.announce_as_supervisor(text[])', 'execute')
  and not has_function_privilege('authenticated', 'public.can_edit_announcement(bigint)', 'execute'), 'helpers are not callable');
\echo '✔ supervisor announcements'
