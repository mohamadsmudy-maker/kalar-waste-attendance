-- 🔒 یەک جار ناردن + 📴 کارە بێ-ئینتەرنێتەکان بە کاتی ڕاستەقینەی خۆیان
-- (جیا لە تێستەکانی تر: تیم و شەفتی خۆی، دوو چاودێر)
reset role;
update app_settings set value = value || '{"absence_deadline": true, "self_attendance": false, "attendance_point": false, "phone_auto_attendance": false}'::jsonb where key = 'features';
insert into teams (key, name) values ('lock', 'تیمی قوفڵ'), ('locktwo', 'تیمی دووەم');
insert into workers (id, team, name) values (2701, 'lock', 'یەک'), (2702, 'lock', 'دوو'), (2703, 'locktwo', 'سێ'), (2704, 'locktwo', 'چوار');
insert into worker_shifts (worker_id, shift, monthly_salary)
  select id, 'morning', 300000 from workers where id between 2701 and 2704;
insert into team_shift_hours (team, shift, deadline) values ('lock', 'morning', '11:00'), ('locktwo', 'morning', '23:59:59')
  on conflict (team, shift) do update set deadline = excluded.deadline;
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000002700', '07500002700@x', '{"name": "چاودێری قوفڵ", "phone": "07500002700"}'),
  ('00000000-0000-0000-0000-000000002701', '07500002701@x', '{"name": "چاودێری دووەم", "phone": "07500002701"}');
update profiles set role = 'supervisor' where id = '00000000-0000-0000-0000-000000002700';
update profiles set role = 'supervisor' where id = '00000000-0000-0000-0000-000000002701';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000002700', 'lock'), ('00000000-0000-0000-0000-000000002701', 'locktwo');
-- دوێنێ کاتژمێر 10 (پێش کۆتا کات) و 12 (دوای کۆتا کات) بە کاتی کەلار
create temp table yt as select (iraq_now()::date - 1) as d,
  ((iraq_now()::date - 1) + time '10:00') at time zone 'Asia/Baghdad' as early,
  ((iraq_now()::date - 1) + time '12:00') at time zone 'Asia/Baghdad' as late;
grant select on yt to authenticated;
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000002700');
select t.check(submit_attendance('lock', 'morning', '{2701}', p_date => (select d from yt)) = 'forbidden', 'online: yesterday is still refused');
select t.check(submit_attendance('lock', 'morning', '{2701}', p_date => (select d from yt), p_at => (select late from yt)) = 'closed',
               'offline but pressed after the deadline: refused');
select t.check(submit_attendance('lock', 'morning', '{2701}', p_date => (select d from yt), p_at => now() - interval '8 days') = 'too_old',
               'older than a week: refused');
select t.check(submit_attendance('lock', 'morning', '{2701}', p_date => (select d from yt), p_at => (select early from yt), p_trusted => false) = 'ok',
               'pressed in time without internet, arrives the next day: accepted');
select t.check((select submitted_at = (select early from yt) and received_at > submitted_at and device_time
                  from submissions where team = 'lock' and work_date = (select d from yt)),
               'kept: the real time, when it arrived, and that the clock was the phone''s');
select t.check((select not present from attendance where worker_id = 2701 and work_date = (select d from yt)), 'saved on the day it was done');
select t.check(submit_attendance('lock', 'morning', '{2701}', p_date => (select d from yt), p_at => (select early from yt) + interval '20 seconds') = 'ok',
               'the same list again (reply was lost): fine');
select t.check(submit_attendance('lock', 'morning', '{2702}', p_date => (select d from yt), p_at => (select early from yt) + interval '30 minutes') = 'sent',
               'a different, later list for the same day: locked');
select t.check((select present from attendance where worker_id = 2702 and work_date = (select d from yt)), '…and nothing changed');
select t.check(request_correction(2701, 'morning', (select d from yt), true, 'بە هەڵە نیشانە کرا') = 'ok', 'a mistake goes to the admin as a request');

-- جێگرەوە
select t.as_user('00000000-0000-0000-0000-000000002701');
select t.check(assign_worker(2701, 'locktwo', (select d from yt), 'morning') = 'invalid', 'online: no replacement for yesterday');
select t.check(assign_worker(2701, 'locktwo', (select d from yt), 'morning', 2703, null, (select early from yt)) = 'ok',
               'a replacement made without internet still arrives');
select t.check(assign_worker(2702, 'locktwo', iraq_now()::date, 'morning', 2703) = 'ok', 'replacement before sending');
select t.check(submit_attendance('locktwo', 'morning', '{2703}') = 'ok', 'list sent');
select t.check(assign_worker(2701, 'locktwo', iraq_now()::date, 'morning', 2704) = 'sent', 'no replacement after sending');
select t.check(cancel_assignment((select id from assignments where worker_id = 2702 and work_date = iraq_now()::date)) = 'sent',
               'no undo after sending');
select t.check(assign_worker(2704, 'lock', iraq_now()::date, 'morning') = 'sent', 'and nobody can be sent away');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(submit_attendance('locktwo', 'morning', '{}') = 'ok', 'the admin can still change a sent list');
select t.check(assign_worker(2701, 'locktwo', iraq_now()::date, 'morning', 2704) = 'ok', '…and replacements');

reset role;
select t.check(action_time(now() + interval '3 hours') <= now(), 'a phone clock in the future is pulled back to now');
select t.check(not has_function_privilege('anon', 'public.submit_attendance(text,text,bigint[],date,double precision,double precision,real,timestamptz,boolean)', 'execute'),
               'anon cannot submit a list');
select t.check((select count(*) from pg_proc where pronamespace = 'public'::regnamespace
                  and proname in ('submit_attendance', 'submit_my_attendance', 'assign_worker', 'cancel_assignment')) = 4,
               'one version of each function (old apps call the same one)');
