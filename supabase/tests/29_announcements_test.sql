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
create or replace function t.ann(p bigint) returns announcements language sql security definer as $$ select * from public.announcements where id = p $$;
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
insert into an select 'all', (save_announcement(null, E'  مووچەی ئەم مانگە\n  سبەینێ دەدرێت ', 'info', null, 72) ->> 'id')::bigint;
insert into an select 'a', (save_announcement(null, 'تەنها تیمی ئا', 'urgent', '{anna}', null) ->> 'id')::bigint;
insert into an select 'off', (save_announcement(null, 'کوژاوە', 'info', null, 24, false, true) ->> 'id')::bigint;

select t.as_user('00000000-0000-0000-0000-000000002901');
select t.check((select jsonb_array_length(my_announcements()) = 2 and my_announcements() -> 0 ->> 'kind' = 'urgent'
                   and my_announcements() -> 1 ->> 'body' = 'مووچەی ئەم مانگە سبەینێ دەدرێت'), 'team A: both, urgent first, spaces tidied');
select t.as_user('00000000-0000-0000-0000-000000002902');
select t.check((select jsonb_array_length(my_announcements()) = 1 and my_announcements() -> 0 ->> 'kind' = 'info'), 'team B: only the general one');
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
select t.check((select count(*) = 2 and bool_and(user_id = '00000000-0000-0000-0000-000000002901' and title = '🔴 ئاگاداری')
                  from push_outbox where key like 'ann-%'), 'two messages waiting for one phone');
-- 👤 تەنها کەسێک
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
insert into an select 'one', (save_announcement(null, 'تەنها بۆ تۆ', 'info', null, 24, true, true, '{2902,2902}') ->> 'id')::bigint;
select t.check((select people = '{2902}' and teams is null from t.ann((select id from an where k = 'one'))), 'one person, once');
select t.check(save_announcement(null, 'x', 'info', null, 24, true, false, '{}') ->> 'status' = 'invalid', 'an empty list of people is never "everyone"');
select t.check(save_announcement(null, 'x', 'info', '{anna}', 24, true, false, '{2902}') ->> 'status' = 'invalid', 'teams or people, not both');
select t.check(save_announcement(null, 'x', 'info', null, 24, true, false, '{999999}') ->> 'status' = 'invalid', 'unknown person');
select t.check(announcement_reach(null, '{2902}') = '{"people": 1, "phones": 1}'::jsonb, 'reach of one person');
select t.check((select x -> 'names' = '["کرێکاری ب"]'::jsonb from jsonb_array_elements(announcements_list()) x
                 where (x ->> 'id')::bigint = (select id from an where k = 'one')), 'the list says who');
select t.as_user('00000000-0000-0000-0000-000000002902');
select t.check((select count(*) = 1 from jsonb_array_elements(my_announcements()) x where x ->> 'body' = 'تەنها بۆ تۆ' and (x ->> 'personal')::boolean),
               'that person sees it, marked as personal');
select t.as_user('00000000-0000-0000-0000-000000002901');
select t.check(not exists (select 1 from jsonb_array_elements(my_announcements()) x where x ->> 'body' = 'تەنها بۆ تۆ'), 'nobody else does');
select t.check(announcement_staff(30) = '[]'::jsonb, 'workers cannot read the staff list');
reset role;
select t.check((select count(*) = 1 from push_outbox where key like 'ann-' || (select id from an where k = 'one') || '-%'
                 and user_id = '00000000-0000-0000-0000-000000002902'), 'one phone message');
-- 📋 زۆر غیاب / زۆر وەستان
insert into attendance (worker_id, team, shift, work_date, present)
select 2901, 'anna', 'morning', d::date, false from generate_series(iraq_now()::date - 9, iraq_now()::date - 1, interval '1 day') d
on conflict do nothing;
insert into submissions (team, shift, work_date, submitted_by_name, submitted_at)
select 'anna', 'morning', d::date, 'x', now() from generate_series(iraq_now()::date - 9, iraq_now()::date - 1, interval '1 day') d
on conflict do nothing;
insert into duty_sessions (id, worker_id, shift, work_date, started_at) values
  ('00000000-0000-0000-0000-00000000aa01', 2902, 'morning', iraq_now()::date, now() - interval '3 hours');
insert into presence_checks (id, session_id, worker_id, requested_at, window_minutes, reason, still_minutes) values
  ('00000000-0000-0000-0000-00000000ab01', '00000000-0000-0000-0000-00000000aa01', 2902, now() - interval '2 hours', 10, 'stationary', 30),
  ('00000000-0000-0000-0000-00000000ab02', '00000000-0000-0000-0000-00000000aa01', 2902, now() - interval '1 hour', 10, 'stationary', 45),
  ('00000000-0000-0000-0000-00000000ab03', '00000000-0000-0000-0000-00000000aa01', 2902, now() - interval '30 minutes', 10, 'random', null);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table sf as select (x ->> 'id')::bigint as id, x from jsonb_array_elements(announcement_staff(30)) x;
select t.check((select (x ->> 'absent')::int = (select count(*) from generate_series(iraq_now()::date - 9, iraq_now()::date - 1, interval '1 day') d
                                                  where extract(isodow from d) <> 5 and not exists (select 1 from holidays h where h.day = d::date))
                   and (x ->> 'still')::int = 0 and (x ->> 'account')::boolean and (x ->> 'phone')::boolean
                  from sf where id = 2901), 'absences: Fridays and holidays are not counted');
select t.check((select (x ->> 'still')::int = 2 and (x ->> 'still_min')::int = 75 and (x ->> 'absent')::int = 0 from sf where id = 2902),
               'long stops: times and minutes, random checks are not stops');
select t.check((select not (x ->> 'phone')::boolean from sf where id = 2903), 'no phone registered');
select t.check(announcement_delete((select id from an where k = 'one')) = 'ok', 'personal one deleted');
reset role;
-- کۆتایی هات
update announcements set ends_at = now() - interval '1 minute' where id = (select id from an where k = 'all');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000002902');
select t.check(not exists (select 1 from jsonb_array_elements(my_announcements()) x where x ->> 'auto' is null), 'ended: gone from the workers');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(announcement_active((select id from an where k = 'all'), true) = 'ended', 'an ended one needs a new time');
select t.check(announcement_active((select id from an where k = 'a'), false) = 'ok', 'switched off');
select t.check((announcement_active((select id from an where k = 'a'), true) = 'ok'), 'and on');
select t.check(announcement_delete((select id from an where k = 'a')) = 'ok', 'deleted');
select t.check(announcement_delete((select id from an where k = 'a')) = 'not_found', 'only once');
select t.check((select count(*) >= 5 from audit_log where tbl = 'announcements'), 'every change is in the log');
select t.as_user('00000000-0000-0000-0000-000000002901');
select t.check(not exists (select 1 from jsonb_array_elements(my_announcements()) x where x ->> 'auto' is null), 'nothing left to show');
reset role;
select t.check(not exists (select 1 from push_outbox where key like 'ann-%' and sent_at is null), 'deleting also cancels messages that were not sent yet');
delete from announcements;
