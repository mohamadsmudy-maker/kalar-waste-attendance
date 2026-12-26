-- 📋 خشتەی مانگ: ڕۆژی کار لە تیمێکی تر پیتی T ی هەیە
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into teams (key, name) values ('mga', 'خشتە ئا'), ('mgb', 'خشتە بێ');
insert into workers (id, team, name) values (3401, 'mga', 'گوازراو');
insert into worker_shifts (worker_id, shift, monthly_salary) values (3401, 'morning', 300000);
create temp table dd as select date_trunc('month', iraq_now())::date as d0;
grant select on dd to authenticated;
insert into attendance (worker_id, team, shift, work_date, present) select 3401, 'mga', 'morning', d0, true from dd;
insert into attendance (worker_id, team, shift, work_date, present) select 3401, 'mgb', 'morning', d0 + 1, true from dd;
insert into attendance (worker_id, team, shift, work_date, present) select 3401, 'mgb', 'morning', d0 + 2, false from dd;
insert into assignments (worker_id, from_team, to_team, work_date, shift) select 3401, 'mga', 'mgb', d0 + 3, 'morning' from dd;
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(left((select codes from month_grid((select d0 from dd), 'mga') where worker_id = 3401), 4) = 'PTAT',
  'own team P, worked in another team T, absent there A, moved without a list yet T');
reset role;
\echo '✔ month grid moved'
