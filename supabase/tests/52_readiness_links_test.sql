-- 🚀 ئامادەبوونی خستنەکار: هەر ناوێک کلیلی خۆی هەیە
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into teams (key, name, sort) values ('rdl', 'تیمی کلیل', 71);
insert into workers (id, team, name, job, has_phone, phone) values
  (5201, 'rdl', 'کلیلی یەک', 'worker', true, '07701234567'),
  (5202, 'rdl', 'کلیلی دوو', 'worker', true, '123');
insert into worker_shifts (worker_id, shift) values (5201, 'morning'), (5202, 'morning');
delete from team_shift_hours where team = 'rdl';
insert into vehicles (id, name, active) values (5203, 'ئۆتۆمبێلی کلیل', true);

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table rl as
  select e ->> 'key' as key, n.name, i.id
    from jsonb_array_elements(launch_readiness()) e
    cross join lateral jsonb_array_elements_text(e -> 'names') with ordinality n(name, o)
    left join lateral jsonb_array_elements_text(coalesce(e -> 'ids', '[]')) with ordinality i(id, o2) on i.o2 = n.o;
reset role;
select t.check(not exists (select 1 from rl where key <> 'admins_no_mfa' and id is null), 'every name has its key');
select t.check((select id from rl where key = 'workers_no_account' and name = 'کلیلی یەک') = '5201', 'a person: his id');
select t.check((select id from rl where key = 'bad_phone' and name = 'کلیلی دوو') = '5202', '…the one with the wrong number');
select t.check(not exists (select 1 from rl r join workers w on w.id::text = r.id
                            where r.key in ('workers_no_account', 'supervisors_no_account', 'staff_no_account', 'bad_phone',
                                            'workers_no_login', 'workers_no_photo') and w.name <> r.name), 'each person key matches the name');
select t.check((select id from rl where key = 'shifts_no_hours' and name like 'تیمی کلیل — %') = 'rdl/morning', 'a shift: team/shift');
select t.check((select id from rl where key = 'teams_no_area' and name = 'تیمی کلیل') = 'rdl', 'a team: its key');
select t.check((select id from rl where key = 'vehicles_no_driver' and name = 'ئۆتۆمبێلی کلیل') = '5203'
               and (select id from rl where key = 'vehicles_no_zone' and name = 'ئۆتۆمبێلی کلیل') = '5203', 'a vehicle: its id');
delete from vehicles where id = 5203;
delete from workers where id in (5201, 5202);
delete from teams where key = 'rdl';
