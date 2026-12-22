-- 📊 ڕاپۆرتی ئامادەبوون، لێبڕین، کارمەندان و ئۆتۆمبێل
\set ON_ERROR_STOP 1
-- مانگێکی دوور: ٣ی ئازاری ٢٠٢٥ (دووشەممە) ڕاستەقینە، ٤ی ئازار بێ داتا
insert into workers (team, name) values ('compactor', 'ڕاپۆرت ١'), ('compactor', 'ڕاپۆرت ٢');
insert into attendance (worker_id, shift, work_date, team, present, note)
  select id, 'morning', '2025-03-03'::date, 'compactor', name = 'ڕاپۆرت ١', case when name = 'ڕاپۆرت ١' then null else auto_absent_note() end
    from workers where name like 'ڕاپۆرت _'
  union all
  select id, 'morning', '2025-03-04'::date, 'compactor', false, auto_absent_note() from workers where name like 'ڕاپۆرت _'
  union all
  select id, 'morning', '2025-03-07'::date, 'compactor', false, null from workers where name = 'ڕاپۆرت ١';
insert into adjustments (worker_id, shift, work_date, kind, amount, status, note)
  select id, 'morning', '2025-03-03', 'deduction', 5000, 'approved', 'تاقی' from workers where name = 'ڕاپۆرت ٢';
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table ar as select attendance_report('2025-03-01', '2025-03-31') r;
select t.check((select r->'totals'->>'present' = '1' and r->'totals'->>'absent' = '1' and r->'totals'->>'auto' = '1' from ar),
               'no-data shifts and rest-day absences are not counted');
select t.check((select r->>'nodata' = '1' and r->'nodata_days'->0->>'d' = '2025-03-04' from ar), 'no-data shift is listed');
select t.check((select r->>'prev_from' = '2025-02-01' and r->>'prev_to' = '2025-02-28' from ar), 'previous month range');
select t.check((select (m->'teams'->0->>'absent')::int = 1 and (m->>'nodata')::int = 1
                  from (select month_stats('2025-03-01') m) x), 'month stats use the same rule');
select t.check((monthly_report('2025-03-01')->>'absent')::int = 1, 'monthly report uses the same rule');
select t.check((select r->'ded'->>'sum' = '5000' and r->'reasons'->0->>'why' = 'تاقی' and jsonb_array_length(r->'people') = 1
                  from (select adjust_report('2025-03-01', '2025-03-31') r) x), 'deductions by reason and person');
select t.check((select jsonb_array_length(staff_report()->'rows') = (select count(*) from workers where active)), 'staff report lists active staff');
select t.check(fleet_report('2025-03-01', '2025-03-31')->>'status' = 'ok', 'fleet report');
select t.check(attendance_report('2023-01-01', '2025-03-31')->>'status' = 'range', 'range is limited');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(attendance_report('2025-03-01', '2025-03-31')->>'status' = 'forbidden'
           and adjust_report('2025-03-01', '2025-03-31')->>'status' = 'forbidden'
           and staff_report()->>'status' = 'forbidden', 'people reports are admin only');
select t.check(t.rows($$select * from attendance_counted('2025-03-01', '2025-03-31')$$) = -1, 'helper is not callable');
select t.as_user('');
reset role;
