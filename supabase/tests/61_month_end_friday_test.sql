-- 📅 کۆتا ڕۆژی مانگ هەینییە: یەکەم ڕۆژی مانگی داهاتوو (شەممە) نەهات ← هەینییەکە لە مانگی خۆیدا بێ پارەیە
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
create temp table keep61 as select key, value from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) values ('features', '{}') on conflict (key) do nothing;
update app_settings set value = value || '{"pay_by_days": true, "rest_day_overtime": false, "saturday_takes_friday": true}' where key = 'features';
update app_settings set value = '"2000-01-01"' where key = 'friday_marks_since';

-- حوزەیرانی ٢٠٢٣ (٣٠ ڕۆژ): کۆتا ڕۆژی هەینی ٣٠؛ شەممە ١ی تەممووز
insert into teams (key, name, friday_from) values ('mefa', 'تیمی ئاسایی', null), ('mefm', 'تیمی هەینی', '2023-01-01');
insert into workers (id, team, name, job, pay_mode, created_at)
select v.id, v.team, v.name, 'worker', v.pay, '2022-01-01'
  from (values (6101, 'mefa', 'نەهات', 'attendance'), (6102, 'mefa', 'هات', 'attendance'), (6103, 'mefa', 'مۆڵەت', 'attendance'),
               (6104, 'mefa', 'هەینی کاری کرد', 'attendance'), (6105, 'mefm', 'بازاڕ', 'attendance'), (6106, 'mefa', 'دوو شەفت', 'attendance'),
               (6107, 'mefa', 'مووچەی جێگیر', 'locked'), (6108, 'mefa', 'تۆماری دەستی', 'attendance')) v(id, team, name, pay);
insert into worker_shifts (worker_id, shift, monthly_salary, since) select id, 'morning', 300000, '2022-01-01' from workers where id between 6101 and 6108;
insert into worker_shifts (worker_id, shift, monthly_salary, since) values (6106, 'evening', 300000, '2022-01-01');
insert into auth.users (id, email) values ('00000000-0000-0000-0061-000000006101', 'w6101@test.local');
insert into profiles (id, role, worker_id) values ('00000000-0000-0000-0061-000000006101', 'worker', 6101)
on conflict (id) do update set role = excluded.role, worker_id = excluded.worker_id;
-- لە ١ و ٣ی تەممووز (شەممە و دووشەممە) نەهاتوون، تەنها ٦١٠٢ هەموو ڕۆژێک هاتووە
insert into attendance (worker_id, team, shift, work_date, present)
select w.id, w.team, ws.shift, d::date, w.id = 6102 or ws.shift = 'evening' or d::date not in ('2023-07-01', '2023-07-03')
  from workers w join worker_shifts ws on ws.worker_id = w.id, generate_series('2023-06-01'::date, '2023-07-31'::date, interval '1 day') d
 where w.id between 6101 and 6108 and rest_day(d::date) is null;
insert into attendance (worker_id, team, shift, work_date, present) values (6104, 'mefa', 'morning', '2023-06-30', true);
insert into leaves (worker_id, from_date, to_date, status) values (6103, '2023-07-01', '2023-07-01', 'approved');
insert into shift_work (worker_id, work_date, shift, job, title, monthly_salary) values (6108, '2023-06-30', 'evening', 'worker', 'پاسەوان', 300000);

create or replace function t.pay61(p_worker bigint, p_month date, p_shift text default 'morning') returns text language sql as $$
  select paid_days || ' ' || days_absent || ' ' || saturday_penalty || ' ' || net from month_report(p_month)
   where worker_id = p_worker and shift = p_shift and work_title is null $$;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(t.pay61(6101, '2023-06-01') = '29 1 1 290000', 'absent on the 1st (Saturday): the last Friday is cut in its own month');
select t.check(t.pay61(6101, '2023-07-01') = '28 2 0 280000', '…and not again in the next month: only the 1st and the 3rd');
select t.check(t.pay61(6102, '2023-06-01') = '30 0 0 300000', 'came on that Saturday: nothing is cut');
select t.check(t.pay61(6103, '2023-06-01') = '30 0 0 300000', 'on leave that Saturday: nothing is cut');
select t.check(t.pay61(6104, '2023-06-01') = '30 0 0 300000', 'worked that Friday: nothing is cut');
select t.check(t.pay61(6105, '2023-06-01') = '30 0 0 300000', 'the market works Fridays: nothing is cut');
select t.check(t.pay61(6106, '2023-06-01') = '29 1 1 290000' and t.pay61(6106, '2023-06-01', 'evening') = '30 0 0 300000', 'each shift by itself');
select t.check((select net = 300000 from month_report('2023-06-01') where worker_id = 6107), 'a locked salary is not touched');
select t.check(t.pay61(6108, '2023-06-01') = '30 0 0 300000', 'a Friday written in by hand was worked');
select t.check((select work_days = 29 and notes like '%1 هەینی بە هۆی ئامادەنەبوونی شەممە%' from payroll('2023-06-01') where worker_id = 6101)
           and (select coalesce(notes, '') not like '%هەینی بە هۆی%' from payroll('2023-07-01') where worker_id = 6101), 'the payroll list says it in the right month');
select t.check((select right(codes, 2) = 'PA' from month_grid('2023-06-01', 'mefa') where worker_id = 6101)
           and (select right(codes, 2) = 'PP' from month_grid('2023-06-01', 'mefa') where worker_id = 6102), 'the month sheet agrees with the pay');
select t.check((select status = 'absent' and end_reason = 'saturday' from worker_month(6101, '2023-06-01') where day = '2023-06-30'), 'his calendar too');
select t.as_user('00000000-0000-0000-0061-000000006101');
select t.check((select string_agg(day::text || ' ' || note, ',') = '2023-06-30 شەممەی دوای نەهاتوویت' from my_unpaid_days('2023-06-01')), 'he sees it in that month');
select t.check((select string_agg(day::text, ',' order by day) = '2023-07-01,2023-07-03' from my_unpaid_days('2023-07-01')), '…and not in the next one');
select t.as_user('00000000-0000-0000-0000-000000000001');
-- ٢٨ و ٣١ ڕۆژ: شوباتی ٢٠٢٥ و تشرینی یەکەمی ٢٠٢٥یش بە هەینی کۆتایی دێن
reset role;
insert into attendance (worker_id, team, shift, work_date, present)
select w.id, w.team, 'morning', d::date, not (w.id = 6101 and d::date in ('2025-03-01', '2025-11-01'))
  from workers w, generate_series('2025-02-01'::date, '2025-11-30'::date, interval '1 day') d
 where w.id in (6101, 6102) and rest_day(d::date) is null;
set role authenticated;
select t.check((select a.paid_days = b.paid_days - 1 and a.saturday_penalty = 1 from month_report('2025-02-01') a, month_report('2025-02-01') b
                 where a.worker_id = 6101 and b.worker_id = 6102), 'February: one day less than the one who came');
select t.check((select saturday_penalty = 1 and paid_days = 29 from month_report('2025-10-01') where worker_id = 6101),
               'a month of 31 days: that Friday costs a day there too');

-- سویچ
select t.check(set_features('{"saturday_takes_friday": false}') = 'ok', 'switch off');
select t.check(t.pay61(6101, '2023-06-01') = '30 0 0 300000', 'off: that Friday is paid');
select t.check(set_features('{"saturday_takes_friday": true}') = 'ok', 'switch on');

-- داخستن: تا شەممەکە تەواو نەبێت داناخرێت
reset role;
begin;
create or replace function public.iraq_now() returns timestamp language sql stable set search_path = public as $$ select '2023-07-01 18:00'::timestamp $$;
set local role authenticated;
select t.check(close_month('2023-06-01') = 'not_ended', 'on that Saturday the month cannot be closed yet');
select t.check(close_month('2023-05-01') = 'ok', 'a month that ended on another day can');
reset role;
create or replace function public.iraq_now() returns timestamp language sql stable set search_path = public as $$ select '2023-07-02 08:00'::timestamp $$;
set local role authenticated;
select t.check(close_month('2023-06-01') = 'ok', 'the day after, it can');
select t.check((select paid_days = 29 and net = 290000 from month_report('2023-06-01') where worker_id = 6101), '…with that Friday cut');
reset role;
select t.check((select (x->>'net')::numeric = 290000 and (x->>'work_days')::int = 29 from closed_months c, jsonb_array_elements(c.payroll) x
                 where c.month = '2023-06-01' and (x->>'worker_id')::bigint = 6101), 'the kept list has it');
-- دوای داخستنی مانگی ٦ سویچەکە کوژێنرایەوە: لیستەکەی هەر ✗ ـە
update app_settings set value = value || '{"saturday_takes_friday": false}' where key = 'features';
select t.check((select not present from friday_marks('2023-06-30', '2023-06-30', 6101)), 'closed while on: its last Friday stays ✗ though the next month is off');
rollback;
select t.check(iraq_now()::date > '2026-01-01' and not month_closed('2023-06-01'), 'put back');

delete from shift_work where worker_id between 6101 and 6108;
delete from attendance where worker_id between 6101 and 6108;
delete from leaves where worker_id between 6101 and 6108;
delete from profiles where worker_id between 6101 and 6108;
delete from worker_shifts where worker_id between 6101 and 6108;
delete from ended_shifts where worker_id between 6101 and 6108;
delete from workers where id between 6101 and 6108;
delete from teams where key in ('mefa', 'mefm');
delete from app_settings where key in ('features', 'friday_marks_since');
insert into app_settings (key, value) select key, value from keep61;
