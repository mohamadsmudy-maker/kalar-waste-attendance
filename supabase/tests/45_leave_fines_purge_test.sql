-- 📝 مۆڵەت بە ڕێگەی چاودێر، سنووری ٢ داواکاری لە مانگێکدا، غەرامەی غیاب، و سڕینەوەی مانگی کۆن
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep45 as select key, value from app_settings where key in ('features', 'absence_fine_since', 'backup');
update app_settings set value = value || '{"leave_requests": true, "leave_via_supervisor": true, "leave_monthly": 2}' where key = 'features';
-- ڕۆژە ئاساییەکانی مانگێک (نەک هەینی/پشوو)
create or replace function t.workdays(p_month date) returns date[] language sql as $$
  select array_agg(g::date order by g) from generate_series(p_month, (p_month + interval '1 month')::date - 1, interval '1 day') g
   where public.rest_day(g::date) is null $$;
create or replace function t.fines(p_worker bigint) returns text language sql security definer as $$
  select coalesce(string_agg(extract(day from j.work_date)::int || ':' || j.amount, ',' order by j.work_date), '')
    from public.adjustments j where j.worker_id = p_worker and j.auto = 'absence' $$;
grant execute on all functions in schema t to authenticated;

-- ── ١. مۆڵەت: کرێکار ← چاودێر ← سەرپەرشتیار ──
create temp table m45 as select (date_trunc('month', iraq_now()) + interval '2 months')::date as m;
grant select on m45 to authenticated;
delete from leaves where worker_id = 1 and from_date >= (select m from m45);
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');                            -- worker 1 (street)
select t.check(request_leave(null, (select m + 1 from m45), (select m + 1 from m45), 'sick') = 'need_reason', 'a worker must give the reason');
select t.check(request_leave(null, (select m + 1 from m45), (select m + 1 from m45), 'sick', 'نەخۆشم') = 'ok', 'the worker asks with a reason');
select t.check((select status = 'waiting' and not extra from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), 'it waits for the team supervisor first');
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), true) = 'forbidden', 'the worker cannot pass it on');
select t.as_user('00000000-0000-0000-0000-000000000009');                            -- compactor supervisor
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), true) = 'forbidden', 'another team''s supervisor cannot');
select t.as_user('00000000-0000-0000-0000-000000000002');                            -- street supervisor
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), true, 'ڕاستە') = 'ok', 'the team supervisor passes it on');
select t.check((select status = 'pending' and checked_by = 'چاودێری جادە' and check_note = 'ڕاستە' and reviewed_by is null
                  from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), '…to the admin, with his name');
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), true) = 'forbidden', 'the supervisor cannot approve it himself');
select t.as_user('00000000-0000-0000-0000-000000000001');                            -- admin
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), true) = 'ok', 'the admin approves');
select t.check((select status = 'approved' from leaves where worker_id = 1 and from_date = (select m + 1 from m45)), 'approved');

-- سنووری مانگ: داواکاری سێیەم زیادەیە
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(request_leave(null, (select m + 5 from m45), (select m + 5 from m45), 'personal', 'کاری تایبەت') = 'ok', 'second request');
select t.check(request_leave(null, (select m + 9 from m45), (select m + 9 from m45), 'personal', 'دیسان') = 'ok', 'third request is still sent');
select t.check((select string_agg(extra::text, ',' order by from_date) from leaves where worker_id = 1 and from_date >= (select m from m45)) = 'false,false,true',
               'only the third is over the monthly limit');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 9 from m45)), true) = 'ok', 'the supervisor passes the extra one on');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 9 from m45)), true) = 'need_note', 'an extra leave needs the admin''s reason');
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 9 from m45)), true, 'نەخۆشی دایکی') = 'ok', '…given with a reason');
select t.check((select status = 'approved' and extra and reviewed_by = (select name from profiles where id = auth.uid()) and review_note = 'نەخۆشی دایکی'
                  from leaves where worker_id = 1 and from_date = (select m + 9 from m45)), 'who allowed it and why is kept');
select t.check(review_leave((select id from leaves where worker_id = 1 and from_date = (select m + 5 from m45)), false, 'نا') = 'ok', 'the admin may decide a waiting request too');
select t.check(request_leave(1, (select m + 20 from m45), (select m + 20 from m45), 'other') = 'need_note', 'the admin giving an extra leave writes why');
select t.check(request_leave(1, (select m + 20 from m45), (select m + 20 from m45), 'other', 'بڕیاری بەڕێوەبەر') = 'ok', '…and then it is approved');
select t.check((select status = 'approved' and extra from leaves where worker_id = 1 and from_date = (select m + 20 from m45)), 'extra, approved at once');
-- چاودێر بۆ کرێکارێکی تیمەکەی: ڕاستەوخۆ بۆ سەرپەرشتیار
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(request_leave(2, (select m + 3 from m45), (select m + 3 from m45), 'sick') = 'ok', 'a supervisor asks for a worker of his team');
select t.check((select status = 'pending' and checked_by = 'چاودێری جادە' from leaves where worker_id = 2 and from_date = (select m + 3 from m45)), 'it goes straight to the admin');
reset role;
-- تیمێک بێ چاودێر: ڕاستەوخۆ بۆ سەرپەرشتیار
update app_settings set value = value || '{"leave_via_supervisor": false}' where key = 'features';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000005');
select t.check(request_leave(null, (select m + 25 from m45), (select m + 25 from m45), 'sick', 'تا') = 'ok', 'with the switch off…');
select t.check((select status = 'pending' from leaves where worker_id = 1 and from_date = (select m + 25 from m45)), '…it goes to the admin as before');
reset role;
delete from leaves where worker_id in (1, 2) and from_date >= (select m from m45);

-- ── ٢. غەرامەی غیاب ──
insert into workers (id, team, name) values (4501, 'street', 'غیابی یەک'), (4502, 'street', 'غیابی دوو') on conflict do nothing;
insert into worker_shifts (worker_id, shift, monthly_salary) values (4501, 'morning', 300000), (4502, 'morning', 300000) on conflict do nothing;
delete from closed_months where month = '2025-07-01';
delete from attendance where worker_id in (4501, 4502);
delete from adjustments where worker_id in (4501, 4502);
delete from leaves where worker_id in (4501, 4502);
delete from absence_fine_waivers where worker_id in (4501, 4502);
create temp table w45 as select t.workdays(date '2025-07-01') as d;
grant select on w45 to authenticated;
update app_settings set value = '"2025-07-01"' where key = 'absence_fine_since';
update app_settings set value = value || '{"absence_fine": true, "absence_fine_days": 3, "absence_fine_amount": 5000}' where key = 'features';
insert into attendance (worker_id, shift, work_date, team, present)
select 4501, 'morning', d[i], 'street', i > 5 from w45, generate_series(1, 8) i;              -- 5 days absent, then 3 present
select t.check(t.fines(4501) = extract(day from (select d[4] from w45))::int || ':5000,' || extract(day from (select d[5] from w45))::int || ':5000',
               'after 3 absent days, each day more is a fine of 5,000');
select t.check((select bool_and(created_by_name = 'سیستەم' and kind = 'deduction' and status = 'approved' and note like 'غەرامەی غیاب%')
                  from adjustments where worker_id = 4501 and auto = 'absence'), 'written by the system, as a deduction');
insert into attendance (worker_id, shift, work_date, team, present)
select 4502, 'morning', d[i], 'street', false from w45, generate_series(1, 3) i;
select t.check(t.fines(4502) = '', 'three absent days: no fine');
update attendance set present = true where worker_id = 4501 and work_date = (select d[2] from w45);
select t.check(t.fines(4501) = extract(day from (select d[5] from w45))::int || ':5000', 'he came after all: the count goes down');
insert into leaves (worker_id, from_date, to_date, kind, status) values (4501, (select d[6] from w45), (select d[6] from w45), 'sick', 'approved');
update attendance set present = false where worker_id = 4501 and work_date in (select unnest(d[6:7]) from w45);
select t.check(t.fines(4501) = extract(day from (select d[5] from w45))::int || ':5000,' || extract(day from (select d[7] from w45))::int || ':5000',
               'a day on approved leave is never counted (it is like coming)');
update leaves set status = 'cancelled' where worker_id = 4501;
select t.check(t.fines(4501) = extract(day from (select d[5] from w45))::int || ':5000,' || extract(day from (select d[6] from w45))::int || ':5000,'
                               || extract(day from (select d[7] from w45))::int || ':5000', 'leave cancelled: the day counts again');
-- ئەدمین غەرامەیەک دەسڕێتەوە ← ئەو ڕۆژە دەبەخشرێت
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
delete from adjustments where worker_id = 4501 and auto = 'absence' and work_date = (select d[6] from w45);
select t.check(absence_fines_refresh(date '2025-07-01') >= 2, 'the admin recounts the month');
select t.check(t.fines(4501) = extract(day from (select d[5] from w45))::int || ':5000,' || extract(day from (select d[7] from w45))::int || ':5000',
               'a fine the admin removed does not come back');
select t.check(set_features('{"absence_fine_amount": 7600}') = 'ok', 'the admin changes the amount');
select t.check((features() ->> 'absence_fine_amount')::int = 7500, '…rounded to 250');
select t.check(absence_fines_refresh(date '2025-07-01') >= 2 and t.fines(4501) like '%:7500,%:7500', 'a new amount reaches the month''s fines');
select t.check((select string_agg(created_by_name, ',') from adjustments where worker_id = 4501 and auto = 'absence') = 'سیستەم,سیستەم', 'still the system');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(t.rows($$insert into adjustments (worker_id, shift, work_date, kind, amount, note, auto) values (1, 'morning', current_date, 'deduction', 1000, 'بە دەست', 'absence')$$) = 1, 'a supervisor writes a fine…');
select t.check((select bool_and(auto is null and created_by_name = 'چاودێری جادە') from adjustments where worker_id = 1 and amount = 1000 and work_date = current_date),
               'nobody can write a «system» fine by hand');
select t.check(absence_fines_refresh(date '2025-07-01') = -1, 'only the admin recounts');
reset role;
delete from adjustments where worker_id = 1 and amount = 1000 and work_date = current_date;
update app_settings set value = value || '{"absence_fine": false}' where key = 'features';
update attendance set present = present where worker_id = 4501;
select t.check(t.fines(4501) = '', 'switched off: the fines go');
update app_settings set value = value || '{"absence_fine": true}' where key = 'features';
update app_settings set value = '"2025-08-01"' where key = 'absence_fine_since';
select public._absence_fines(4501, 'morning', date '2025-07-01');
select t.check(t.fines(4501) = '', 'nothing before the start date');
insert into leaves (worker_id, from_date, to_date, kind, status) values (4502, date '2025-07-03', date '2025-07-04', 'sick', 'approved');
insert into closed_months (month, payroll) values (date '2025-07-01', '[]') on conflict do nothing;
update app_settings set value = '"2025-07-01"' where key = 'absence_fine_since';
select public._absence_fines(4501, 'morning', date '2025-07-01');
select t.check(t.fines(4501) = '', 'a closed month is not touched');

-- ── ٣. سڕینەوەی مانگی کۆن ──
insert into attendance (worker_id, shift, work_date, team, present)
select 4502, 'morning', d[i] - interval '1 month', 'street', true from w45, generate_series(1, 2) i;     -- June 2025 (not closed)
delete from app_settings where key = 'backup';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(purge_month(date '2025-07-01', '2025-07') ->> 'error' = 'forbidden', 'only the admin deletes');
select t.check(t.err($$select purge_months()$$) is not null, '…or sees the list');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check((select bool_and((e ->> 'allowed')::boolean = (e ->> 'month' = '2025-07-01')) from jsonb_array_elements(purge_months() -> 'months') e
                 where e ->> 'month' in ('2025-06-01', '2025-07-01')), 'a closed old month may be deleted, an open one not');
select t.check(purge_month(date '2025-07-01', '2025-07') ->> 'error' = 'no_backup', 'not without a fresh backup');
select backup_saved(100, 'test');
select t.check(purge_month(date '2025-07-01', '2025-06') ->> 'error' = 'confirm', 'the month must be typed');
select t.check(purge_month(date '2025-06-01', '2025-06') ->> 'error' = 'not_closed', 'not an open month');
select t.check(purge_month(date_trunc('month', iraq_now())::date, to_char(iraq_now(), 'YYYY-MM')) ->> 'error' in ('not_closed', 'too_new'), 'not this month');
select t.check((purge_month(date '2025-07-01', '2025-07') -> 'rows' ->> 'attendance')::int >= 11, 'the month is deleted');
reset role;
select t.check(not exists (select 1 from attendance where work_date >= '2025-07-01' and work_date < '2025-08-01')
               and not exists (select 1 from leaves where worker_id = 4502 and from_date = '2025-07-03'), 'nothing of that month is left');
select t.check((select count(*) from attendance where worker_id = 4502 and work_date < '2025-07-01') = 2, 'other months stay');
select t.check(exists (select 1 from closed_months where month = '2025-07-01'), 'the closed payroll stays');
select t.check(exists (select 1 from audit_log where tbl = 'purge' and summary like '%2025-07%'), 'the deletion is written in the log');
select t.check((select bool_and(t.tgenabled = 'O') from pg_trigger t where t.tgrelid = 'public.attendance'::regclass and not t.tgisinternal), 'the triggers are back on');
select t.check(t.err($$insert into attendance (worker_id, shift, work_date, team, present) values (4502, 'morning', '2025-07-10', 'street', true)$$) like '%month_closed%',
               'the closed month is still guarded');

-- پاککردنەوە
delete from closed_months where month = '2025-07-01';
delete from attendance where worker_id in (4501, 4502);
delete from adjustments where worker_id in (4501, 4502);
delete from leaves where worker_id in (4501, 4502);
delete from absence_fine_waivers where worker_id in (4501, 4502);
delete from worker_shifts where worker_id in (4501, 4502);
delete from workers where id in (4501, 4502);
delete from app_settings where key in ('features', 'absence_fine_since', 'backup');
insert into app_settings (key, value) select key, value from keep45;
