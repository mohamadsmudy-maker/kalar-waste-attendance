-- 📅 کورتەی مانگانە
\set ON_ERROR_STOP 1
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table mr as select monthly_report() as r;
select t.check((select (r->>'from')::date = date_trunc('month', iraq_now()::date - interval '1 month')::date
                   and (r->>'to')::date = date_trunc('month', iraq_now())::date - 1 from mr),
               'monthly report covers the previous month');
select t.check((select (r->>'present')::int + (r->>'absent')::int
                  = (select count(*) from attendance
                      where work_date between (r->>'from')::date and (r->>'to')::date) from mr),
               'monthly report counts attendance');
select t.check((select jsonb_array_length(r->'top_absent') <= 5 from mr), 'monthly top absent limited to 5');
select t.check((select r ? 'repair_cost' and r ? 'fuel_liters' and r ? 'store_in_cost' from mr), 'monthly has vehicle and store numbers');
select t.check((select (monthly_report('2026-03-17')->>'from')::date = '2026-03-01'
                   and (monthly_report('2026-03-17')->>'to')::date = '2026-03-31'), 'any month can be asked');
select t.as_user('00000000-0000-0000-0000-000000000002');
select t.check(monthly_report() is null, 'monthly report is admin only');
select t.check(t.rows($$select monthly_report_data()$$) = -1, 'app cannot call monthly data');
select t.as_user('');
reset role;
