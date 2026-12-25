-- 📢 ئاگاداری: کێ دەیبینێت، کۆتایی هاتن، ناردن بۆ مۆبایل، و مافی سەرپەرشتیار
reset role;
insert into teams (key, name) values ('anna', 'تیمی ئا'), ('annb', 'تیمی ب');
insert into workers (id, team, name) values (2901, 'anna', 'کرێکاری ئا'), (2902, 'annb', 'کرێکاری ب'), (2903, 'annb', 'دوو تیم');
insert into worker_shifts (worker_id, shift, monthly_salary, team) values
  (2901, 'morning', 300000, null), (2902, 'morning', 300000, null), (2903, 'morning', 300000, null), (2903, 'evening', 300000, 'anna');
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000002901', '07500002901@x', '{"name": "ئا", "phone": "07500002901"}'),
  ('00000000-0000-0000-0000-000000002902', '07500002902@x', '{"name": "ب", "phone": "07500002902"}'),
  ('00000000-0000-0000-0000-000000002903', '07500002903@x', '{"name": "دوو", "phone": "07500002903"}'),
  ('00000000-0000-0000-0000-000000002904', '07500002904@x', '{"name": "نوێ", "phone": "07500002904"}');
update profiles set role = 'worker', worker_id = 2901 where id = '00000000-0000-0000-0000-000000002901';
update profiles set role = 'worker', worker_id = 2902 where id = '00000000-0000-0000-0000-000000002902';
update profiles set role = 'worker', worker_id = 2903 where id = '00000000-0000-0000-0000-000000002903';
insert into push_tokens (token, user_id, platform) values
  ('tok-ann-a-xxxxxxxxxxxxxxxxxxxxxxxx', '00000000-0000-0000-0000-000000002901', 'android'),
  ('tok-ann-b-xxxxxxxxxxxxxxxxxxxxxxxx', '00000000-0000-0000-0000-000000002902', 'android');
delete from push_outbox where key like 'ann-%';
create temp table an (k text primary key, id bigint); grant all on an to authenticated;
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000002901');
select t.check(save_announcement(null, 'x', 'info', null, null) ->> 'status' = 'forbidden', 'workers cannot write one');
select t.check(announcements_list() = '[]'::jsonb and announcement_reach(null) is null, 'nor read the admin list');
select t.check(t.rows($$select * from announcements$$) = -1, 'the table itself is closed');

select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_announcement(null, '   ', 'info', null, 24) ->> 'status' = 'invalid'
           and save_announcement(null, 'x', 'nope', null, 24) ->> 'status' = 'invalid'
           and save_announcement(null, 'x', 'info', '{nope}', 24) ->> 'status' = 'invalid'
           and save_announcement(null, 'x', 'info', null, 0) ->> 'status' = 'invalid'
           and save_announcement(null, repeat('x', 301), 'info', null, 24) ->> 'status' = 'invalid', 'bad input refused');
insert into an select 'all', (save_announcement(null, E'  مووچەی ئەم مانگە\n  سبەینێ دەدرێت ', 'pay', null, 72) ->> 'id')::bigint;
insert into an select 'a', (save_announcement(null, 'تەنها تیمی ئا', 'urgent', '{anna}', null) ->> 'id')::bigint;
insert into an select 'off', (save_announcement(null, 'کوژاوە', 'info', null, 24, false, true) ->> 'id')::bigint;

select t.as_user('00000000-0000-0000-0000-000000002901');
select t.check((select jsonb_array_length(my_announcements()) = 2 and my_announcements() -> 0 ->> 'kind' = 'urgent'
                   and my_announcements() -> 1 ->> 'body' = 'مووچەی ئەم مانگە سبەینێ دەدرێت'), 'team A: both, urgent first, spaces tidied');
select t.as_user('00000000-0000-0000-0000-000000002902');
select t.check((select jsonb_array_length(my_announcements()) = 1 and my_announcements() -> 0 ->> 'kind' = 'pay'), 'team B: only the general one');
select t.as_user('00000000-0000-0000-0000-000000002903');
select t.check(jsonb_array_length(my_announcements()) = 2, 'someone whose evening shift is in team A sees it too');
select t.as_user('00000000-0000-0000-0000-000000002904');
select t.check(my_announcements() = '[]'::jsonb, 'an account that is not approved yet sees nothing');

reset role;
select t.check(not exists (select 1 from push_outbox where key like 'ann-%'), 'nothing was pushed: not asked for, or switched off');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(announcement_reach('{anna}') = '{"people": 2, "phones": 1}'::jsonb, 'reach: people and phones');
select t.check((save_announcement((select id from an where k = 'a'), 'تەنها تیمی ئا', 'urgent', '{anna}', -1, true, true) ->> 'pushed')::int = 1,
               'push goes only to phones of that team');
select t.check((save_announcement((select id from an where k = 'a'), 'گۆڕدرا', 'urgent', '{anna}', -1, true, false) ->> 'pushed')::int = 0, 'editing does not push again');
select t.check((save_announcement((select id from an where k = 'a'), 'گۆڕدرا', 'urgent', '{anna}', -1, true, true) ->> 'pushed')::int = 1, 'unless asked to');
reset role;
select t.check((select count(*) = 2 and bool_and(user_id = '00000000-0000-0000-0000-000000002901' and title = '🔴 بەپەلە')
                  from push_outbox where key like 'ann-%'), 'two messages waiting for one phone');
-- کۆتایی هات
update announcements set ends_at = now() - interval '1 minute' where id = (select id from an where k = 'all');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000002902');
select t.check(my_announcements() = '[]'::jsonb, 'ended: gone from the workers');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(announcement_active((select id from an where k = 'all'), true) = 'ended', 'an ended one needs a new time');
select t.check(announcement_active((select id from an where k = 'a'), false) = 'ok', 'switched off');
select t.check((announcement_active((select id from an where k = 'a'), true) = 'ok'), 'and on');
select t.check(announcement_delete((select id from an where k = 'a')) = 'ok', 'deleted');
select t.check(announcement_delete((select id from an where k = 'a')) = 'not_found', 'only once');
select t.check((select count(*) >= 5 from audit_log where tbl = 'announcements'), 'every change is in the log');
select t.as_user('00000000-0000-0000-0000-000000002901');
select t.check(my_announcements() = '[]'::jsonb, 'nothing left to show');
reset role;
select t.check(not exists (select 1 from push_outbox where key like 'ann-%' and sent_at is null), 'deleting also cancels messages that were not sent yet');
delete from announcements;
