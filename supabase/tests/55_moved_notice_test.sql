-- 🔁 کابیسە کرێکاری سەر جادە دەبات: چاودێری سەر جادە ئاگادار دەبێتەوە، و لیستی نێردراو ڕاست دەبێتەوە
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
update app_settings set value = value || '{"absence_deadline": false, "self_attendance": false, "attendance_point": false, "phone_auto_attendance": false}'::jsonb where key = 'features';
update notice_settings set on_ = true;
insert into teams (key, name) values ('mvroad', 'سەر جادەی تاقی'), ('mvtruck', 'کابیسەی تاقی');
insert into workers (id, team, name) values (5501, 'mvroad', 'جادە یەک'), (5502, 'mvroad', 'جادە دوو'), (5503, 'mvroad', 'جادە سێ'), (5504, 'mvtruck', 'کابیسە یەک');
insert into workers (id, team, name, job) values (5505, 'supervisors', 'چاودێری جادە', 'supervisor'), (5506, 'supervisors', 'چاودێری کابیسە', 'supervisor'),
  (5507, 'supervisors', 'چاودێری ئێوارە', 'supervisor');
insert into worker_shifts (worker_id, shift, monthly_salary) select id, 'morning', 300000 from workers where id between 5501 and 5506;
insert into worker_shifts (worker_id, shift, monthly_salary) values (5507, 'evening', 300000);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000005505', '07500005505@x', '{"name": "چاودێری جادە", "phone": "07500005505"}'),
  ('00000000-0000-0000-0000-000000005506', '07500005506@x', '{"name": "چاودێری کابیسە", "phone": "07500005506"}'),
  ('00000000-0000-0000-0000-000000005507', '07500005507@x', '{"name": "چاودێری ئێوارە", "phone": "07500005507"}');
update profiles set role = 'supervisor', worker_id = right(id::text, 4)::bigint where id::text like '%00000000550_';
insert into supervisor_teams values ('00000000-0000-0000-0000-000000005505', 'mvroad'), ('00000000-0000-0000-0000-000000005506', 'mvtruck'),
  ('00000000-0000-0000-0000-000000005507', 'mvroad');
insert into push_tokens (token, user_id, platform) values ('tok-mv-xxxxxxxxxxxxxxxxxxxxxxxxxxx', '00000000-0000-0000-0000-000000005505', 'android');
create or replace function t.mv(p_worker bigint) returns setof staff_notices language sql security definer as $$
  select s.* from public.staff_notices s join public.profiles p on p.id = s.user_id where p.worker_id = p_worker and s.type = 'moved' $$;
create or replace function t.mvpush(p_like text) returns bigint language sql security definer as $$
  select count(*) from public.push_outbox where user_id = '00000000-0000-0000-0000-000000005505' and key like p_like $$;
create or replace function t.mvsend() returns void language sql security definer as $$
  update public.push_outbox set sent_at = now() where user_id = '00000000-0000-0000-0000-000000005505' $$;
create or replace function t.mvsub(p_team text) returns text language sql security definer as $$
  select absent_count || '/' || total_count from public.submissions where team = p_team and shift = 'morning' and work_date = iraq_now()::date $$;
create or replace function t.mvatt(p_worker bigint) returns text language sql security definer as $$
  select team || ':' || present from public.attendance where worker_id = p_worker and work_date = iraq_now()::date $$;
create or replace function t.mvasg(p_worker bigint) returns bigint language sql security definer as $$
  select id from public.assignments where worker_id = p_worker and work_date = iraq_now()::date $$;
set role authenticated;

-- ١) پێش ناردنی سەر جادە
select t.as_user('00000000-0000-0000-0000-000000005506');
select t.check(assign_worker(5501, 'mvtruck', iraq_now()::date, 'morning', 5504) = 'ok', 'the truck takes a road worker');
select t.check((select count(*) = 1 and bool_and(body like '«جادە یەک» ئەمڕۆ%چوو بۆ «کابیسەی تاقی» لە شوێنی کابیسە یەک، لەلایەن چاودێری کابیسە. لە لیستی تۆدا هەژمار ناکرێت.' and not red) from t.mv(5505)),
               'the road supervisor is told who, where and by whom');
select t.check(t.mvpush('nt-moved-%') = 1, '…on the phone too');
select t.check(not exists (select 1 from t.mv(5507)) and not exists (select 1 from t.mv(5506)), 'not the other shift''s supervisor, and not the one who did it');
select t.check(assign_worker(5501, 'mvtruck', iraq_now()::date, 'morning', 5504) = 'ok' and t.mvpush('nt-moved-%') = 1
               and (select count(*) = 1 from t.mv(5505)), 'the same request twice (reply was lost): told once');
select t.check(cancel_assignment(t.mvasg(5501)) = 'ok', 'taken by mistake, given back at once');
select t.check(not exists (select 1 from t.mv(5505)) and t.mvpush('nt-%') = 0, '…before the phone got it: nobody hears anything');

-- ٢) سەر جادە پێشتر ناردوویەتی
select t.as_user('00000000-0000-0000-0000-000000005505');
select t.check(submit_attendance('mvroad', 'morning', '{5502}') = 'ok' and t.mvsub('mvroad') = '1/3', 'the road list is sent first: 1 absent of 3');
select t.check(assign_worker(5503, 'mvtruck', iraq_now()::date, 'morning') = 'sent', 'after sending, the road supervisor cannot send anyone away');
select t.as_user('00000000-0000-0000-0000-000000005506');
select t.check(assign_worker(5501, 'mvtruck', iraq_now()::date, 'morning', 5504) = 'ok', 'but the truck, not sent yet, can still take a worker');
select t.check(t.mvatt(5501) = 'mvtruck:true' and t.mvsub('mvroad') = '1/2', 'he counts for the truck at once and the sent road list is put right');
select t.check((select count(*) = 1 and bool_and(body like '%لیستەکەت نێردراوە؛ ناوی ئەو خۆکار چووە لیستی ئەوان.') from t.mv(5505)), 'the notice says the sent list was changed');
select t.check(assign_worker(5502, 'mvtruck', iraq_now()::date, 'morning') = 'ok' and t.mvatt(5502) = 'mvtruck:false' and t.mvsub('mvroad') = '0/1',
               'one who was absent on the road list: moves as he is, until the truck list is sent');
select t.mvsend();
select t.check(cancel_assignment(t.mvasg(5502)) = 'ok' and t.mvatt(5502) = 'mvroad:false' and t.mvsub('mvroad') = '1/2', 'given back: the road list is as before');
select t.check((select count(*) = 1 from t.mv(5505) where body like '«جادە دوو» گەڕایەوە بۆ لیستەکەت%' and body not like '%تێدا نییە%') and t.mvpush('nt-back-%') = 1,
               'and the road supervisor is told he is back');
select t.check(assign_worker(5502, 'mvtruck', iraq_now()::date, 'morning') = 'ok' and t.mvpush('nt-back-%') = 0
               and (select count(*) = 2 and bool_and(body like '%چوو بۆ%') from t.mv(5505)), 'taken again: only the latest news stays');
select t.check(submit_attendance('mvtruck', 'morning', '{5504}') = 'ok' and t.mvatt(5502) = 'mvtruck:true' and t.mvsub('mvtruck') = '1/3',
               'the truck list decides: both road workers present there');
select t.check(cancel_assignment(t.mvasg(5502)) = 'sent', 'the truck list is locked too');
select t.as_user('00000000-0000-0000-0000-000000005505');
select t.check((select lent_to = 'کابیسەی تاقی' from roster('mvroad', 'morning') where worker_id = 5501), 'the road list shows where he went');
select t.check(jsonb_path_exists(my_announcements(), '$[*] ? (@.auto == "moved")'), 'the notice is in the bar of the app');

-- ٣) سەرپەرشتیار هەردوو لیستی نێردراو ڕاست دەکاتەوە
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(cancel_assignment(t.mvasg(5502)) = 'ok' and t.mvatt(5502) = 'mvroad:true' and t.mvsub('mvtruck') = '1/2' and t.mvsub('mvroad') = '0/2',
               'the admin undoes it: both sent lists are right');
select t.check(assign_worker(5503, 'mvtruck', iraq_now()::date - 3, 'morning') in ('ok', 'month_closed'), 'an old day put right later');
select t.check(not exists (select 1 from t.mv(5505) where body like '%جادە سێ%'), '…is quiet');

-- ٤) لیستی جادە نێردراوە و ناوی ئەوی تێدا نەبووە
reset role;
delete from submissions where team in ('mvroad', 'mvtruck'); delete from attendance where worker_id between 5501 and 5504;
delete from assignments where worker_id between 5501 and 5504; delete from staff_notices where type = 'moved';
delete from push_outbox where key like 'nt-moved-%' or key like 'nt-back-%';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000005506');
select t.check(assign_worker(5501, 'mvtruck', iraq_now()::date, 'morning') = 'ok', 'taken first');
select t.as_user('00000000-0000-0000-0000-000000005505');
select t.check(submit_attendance('mvroad', 'morning', '{}') = 'ok' and t.mvsub('mvroad') = '0/2' and t.mvatt(5501) is null, 'then the road list is sent without him');
select t.mvsend();
select t.as_user('00000000-0000-0000-0000-000000005506');
select t.check(cancel_assignment(t.mvasg(5501)) = 'ok' and (select bool_and(body like '%ناوی ئەوی تێدا نییە؛ بە ئیدارە بڵێ.') from t.mv(5505)),
               'given back after that: the supervisor knows his name is not in the sent list');

-- ٥) سویچی سەرپەرشتیار
reset role;
delete from staff_notices where type = 'moved'; update notice_settings set on_ = false where type = 'moved';
set role authenticated;
select t.check(assign_worker(5503, 'mvtruck', iraq_now()::date, 'morning') = 'ok' and not exists (select 1 from t.mv(5505)), 'switched off: moved, but no notice');
select t.check(t.mvatt(5503) = 'mvtruck:true' and t.mvsub('mvroad') = '0/1', '…and the lists are still put right');
reset role;
update notice_settings set on_ = true where type = 'moved';

-- ٦) لیستی هەڵبژاردن: لە لیستی تیمی خۆی چی نووسراوە
insert into workers (id, team, name) values (5511, 'street', 'نووسراوی ئامادە'), (5512, 'street', 'نووسراوی نەهاتوو'), (5513, 'street', 'نەنووسراو');
insert into worker_shifts (worker_id, shift) select id, 'morning' from workers where id between 5511 and 5513;
insert into attendance (worker_id, team, shift, work_date, present) values (5511, 'street', 'morning', iraq_now()::date, true), (5512, 'street', 'morning', iraq_now()::date, false);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select array_agg(coalesce(marked::text, '-') order by worker_id) = '{true,false,-}' from available_workers('compactor', 'morning') where worker_id between 5511 and 5513),
               'the picker knows who is present, absent or not sent yet');
select t.check(not has_function_privilege('_tell_moved(bigint,text,text,date,text,bigint,boolean)', 'execute')
               and not has_function_privilege('_move_attendance(bigint,text,date)', 'execute')
               and not has_function_privilege('_lock_lists(text[],text,date)', 'execute'), 'helpers cannot be called from outside');

-- ٧) تیمی شەفتەکە: بەیانی لە تیمێک، ئێوارە لە تیمێکی تر
reset role;
insert into worker_shifts (worker_id, shift, team) values (5504, 'evening', 'mvroad');
delete from staff_notices where type = 'moved';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000005506');
select t.check(assign_worker(5504, 'mvtruck', iraq_now()::date, 'evening') = 'ok', 'his evening team is the road: the truck can take him in the evening');
select t.check((select count(*) = 1 from t.mv(5507)) and not exists (select 1 from t.mv(5505)), '…and the evening road supervisor is told');
reset role;
delete from workers where id between 5501 and 5513;
