-- 📣 سکاڵای کارمەندان: کرێکار/چاودێر دەنێرێت، تەنها سەرپەرشتیار دەیبینێت
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
delete from staff_complaints;
set role authenticated;

select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1
select t.check(send_staff_complaint() = 'empty', 'an empty complaint is not sent');
select t.check(send_staff_complaint('  ') = 'empty', '…nor only spaces');
select t.check(send_staff_complaint(null, 'staff/00000000-0000-0000-0000-000000000002/x.jpg') = 'invalid', 'a file from another person''s folder is refused');
select t.check(send_staff_complaint(null, null, 'staff/00000000-0000-0000-0000-000000000005/../x.m4a') = 'invalid', 'no climbing out of the folder');
select t.check(send_staff_complaint('چاودێرەکەمان هەمیشە دوا دەکەوێت') = 'ok', 'a worker sends a written complaint');
select t.check(send_staff_complaint(null, 'staff/00000000-0000-0000-0000-000000000005/a.jpg',
                                    'staff/00000000-0000-0000-0000-000000000005/a.m4a', 42) = 'ok', '…and one with a photo and a voice');
select t.check(jsonb_array_length(my_staff_complaints()) = 2, 'the worker sees his own two');
select t.check((my_staff_complaints() -> 0 ->> 'voice_seconds')::int = 42 and (my_staff_complaints() -> 0 ->> 'photo')::boolean, 'with the voice length and a photo mark');
select t.check(not (my_staff_complaints() -> 0 ? 'admin_note'), 'the admin''s note is not shown to the sender');
select t.check(t.err($$select staff_complaints_list()$$) is not null, 'a worker cannot read the list');
select t.check(t.err($$select * from staff_complaints$$) is not null, 'nor the table');
select t.check(set_staff_complaint(1, 'seen') = 'forbidden', 'nor mark one');

select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(t.err($$select staff_complaints_list()$$) is not null, 'a team supervisor cannot read them either');
select t.check(jsonb_array_length(my_staff_complaints()) = 0, 'he sees none of the worker''s');
select t.check(send_staff_complaint('کەرەستە کەمە') = 'ok', 'a supervisor can complain too');

select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(jsonb_array_length(staff_complaints_list()) = 3, 'the admin sees all three');
select t.check(jsonb_array_length(staff_complaints_list('new')) = 3, 'all are new');
select t.check((admin_alerts() ->> 'staff_complaints')::int = 3, 'the new ones are counted in the admin alerts');
select t.check((select string_agg(x ->> 'sender_role', ',' order by (x ->> 'id')::bigint) from jsonb_array_elements(staff_complaints_list()) x)
               = 'worker,worker,supervisor', 'who sent each is known');
select t.check((staff_complaints_list() -> 2 ->> 'sender_name') <> '', 'with the sender''s name');
select t.check(set_staff_complaint((select (x ->> 'id')::bigint from jsonb_array_elements(staff_complaints_list()) x
                                     where x ->> 'body' like 'چاودێر%'), 'seen') = 'ok', 'the admin opens one');
select t.check(set_staff_complaint((select (x ->> 'id')::bigint from jsonb_array_elements(staff_complaints_list()) x
                                     where x ->> 'body' like 'کەرەستە%'), 'done', 'کەرەستەی نوێ نێردرا') = 'ok', '…and closes another with a note');
select t.check(set_staff_complaint(1, 'new') = 'invalid', 'a status cannot go back to new');
select t.check(set_staff_complaint(-1, 'seen') = 'not_found', 'unknown complaint');
select t.check((admin_alerts() ->> 'staff_complaints')::int = 1, 'only the unread one is still counted');
select t.check((select x ->> 'admin_note' from jsonb_array_elements(staff_complaints_list('done')) x) = 'کەرەستەی نوێ نێردرا'
               and (select x ->> 'seen_by' from jsonb_array_elements(staff_complaints_list('done')) x) is not null, 'the note and who read it are kept');

select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check((select string_agg(x ->> 'status', ',' order by (x ->> 'id')::bigint) from jsonb_array_elements(my_staff_complaints()) x) = 'seen,new',
               'the worker sees that his complaint was read');
-- زۆر ناردن لە ٢٤ کاتژمێردا
select send_staff_complaint('٣');
select send_staff_complaint('٤');
select send_staff_complaint('٥');
select t.check(send_staff_complaint('٦') = 'limit', 'no more than five a day');
-- ناردن بە once: هەمان کلیل یەک جار
reset role;
delete from staff_complaints where body in ('٣', '٤', '٥');
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');
select once('11111111-2222-4333-8444-555555555555', 'staff_complaint', '{"p_body": "دووبارە"}');
select t.check(once('11111111-2222-4333-8444-555555555555', 'staff_complaint', '{"p_body": "دووبارە"}') #>> '{}' = 'ok', 'a retry answers the same');
select t.check((select count(*) from jsonb_array_elements(my_staff_complaints()) x where x ->> 'body' = 'دووبارە') = 1, '…and is saved once');

select t.as_user('');                                                                -- anonymous
select t.check(send_staff_complaint('x') = 'forbidden', 'signed-out people cannot send');

-- 🗂 وێنە و دەنگ: هەر کەسێک لە فۆڵدەری خۆیدا، تەنها ئەدمین دەیخوێنێتەوە
reset role;
select t.check((select allowed_mime_types @> array['audio/mp4', 'audio/wav', 'image/jpeg'] from storage.buckets where id = 'complaints'),
               'the bucket takes voice and photos');
select t.check(exists (select 1 from pg_policies where schemaname = 'storage' and policyname = 'staff_complaint_upload'), 'upload policy for staff/<uid>/');
reset role;
delete from staff_complaints;
