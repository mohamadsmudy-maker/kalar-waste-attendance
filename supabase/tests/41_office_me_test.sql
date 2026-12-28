-- 👔 ستافی ئیدارە لە ئەپی خۆیدا: پیشەی خۆی و «ئیدارە»، نەک ناوی تیمەکە
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into workers (id, team, name, job, title, payroll_group) values
  (4101, 'street', 'ستافی تاقیکردنەوە', 'staff', ' نوێنەری تاقیکردنەوە ', null),
  (4102, 'street', 'ستافی دووەم', 'staff', null, 'شارەوانی'),
  (4103, 'street', 'کرێکاری تاقیکردنەوە', 'worker', null, null);
insert into auth.users (id) select ('00000000-0000-0000-0000-00000000' || w)::uuid from generate_series(4101, 4103) w
  on conflict do nothing;
insert into profiles (id, name, phone, role, worker_id)
select ('00000000-0000-0000-0000-00000000' || w)::uuid, '', '', 'worker', w from generate_series(4101, 4103) w
  on conflict (id) do update set role = 'worker', worker_id = excluded.worker_id;

select t.as_user('00000000-0000-0000-0000-000000004101');
select t.check(me()->'worker'->>'job' = 'staff' and me()->'worker'->>'title' = 'نوێنەری تاقیکردنەوە', 'office: own job title');
select t.check(me()->'worker'->>'team_name' = 'ئیدارە', 'office: not shown as a street worker');
select t.as_user('00000000-0000-0000-0000-000000004102');
select t.check(me()->'worker'->>'title' = '' and me()->'worker'->>'team_name' = 'ئیدارە — شارەوانی', 'office of the municipality');
select t.as_user('00000000-0000-0000-0000-000000004103');
select t.check(me()->'worker'->>'team_name' = 'کرێکارانی سەر جادە', 'a worker still sees the team');
reset role;
select t.as_user('');
