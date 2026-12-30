-- 🏁 شوێنی کۆتایی کار بۆ هەر کەسێک
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into teams (key, name, sort) values ('epa', 'تیمی کۆتایی', 70);
insert into team_shift_hours (team, shift, start_time, end_time) values
  ('epa', 'morning', (iraq_now() - interval '3 hours')::time(0), (iraq_now() + interval '3 hours')::time(0))
on conflict (team, shift) do update set start_time = excluded.start_time, end_time = excluded.end_time, deadline = null;
insert into workers (id, team, name, job) values (5101, 'epa', 'کرێکاری کۆتایی', 'worker'), (5102, 'epa', 'کرێکاری خۆکار', 'worker');
insert into worker_shifts (worker_id, shift) values (5101, 'morning'), (5102, 'morning');
insert into auth.users (id, email) values ('00000000-0000-0000-0051-000000005101', '5101@ep.local');
insert into profiles (id, role, worker_id) values ('00000000-0000-0000-0051-000000005101', 'worker', 5101)
on conflict (id) do update set role = excluded.role, worker_id = excluded.worker_id;

-- ── کێ دەتوانێت ──
set role authenticated;
select t.as_user('00000000-0000-0000-0051-000000005101');
select t.check(save_end_place(array[5101]::bigint[], 'circle', 34.70, 45.40, 100) = 'forbidden' and clear_end_places(array[5101]::bigint[]) = 'forbidden'
               and (select count(*) from end_places_list()) = 0, 'only the admin sets it');
select t.check(t.rows('select * from end_places') = -1, 'the table is closed');
select t.check(my_end_place() is null, 'nothing set: the system ends the work');
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(save_end_place(array[5101, 999999]::bigint[], 'circle', 34.70, 45.40, 100) = 'invalid'
               and save_end_place(array[5101]::bigint[], 'circle', 34.70, 45.40, 5) = 'invalid'
               and save_end_place('{}'::bigint[], 'circle', 34.70, 45.40, 100) = 'invalid', 'unknown person or bad shape is refused');
select t.check(save_end_place(array[5101]::bigint[], 'circle', 34.70, 45.40, 100, p_label => 'گەراج') = 'ok', 'an end place for one person');
select t.check((select count(*) from end_places_list() where worker_id = 5101 and label = 'گەراج' and team = 'epa') = 1, '…listed');
select t.as_user('00000000-0000-0000-0051-000000005101');
select t.check(my_end_place() ->> 'label' = 'گەراج' and (my_end_place() ->> 'radius')::int = 100, 'his phone knows it');
reset role;
select t.check((select summary from audit_log where tbl = 'end_places' order by id desc limit 1) = 'شوێنی کۆتایی کار دانرا: کرێکاری کۆتایی', 'the change log says for whom');

-- ── پێداچوونەوە ──
create or replace function t.end51(p_worker bigint, p_lat double precision, p_lng double precision, p_auto boolean default false) returns jsonb language plpgsql security definer as $$
begin
  delete from public.duty_sessions where worker_id = p_worker;
  insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, ended_at, end_auto)
  values (('51000000-0000-4000-8000-00000000' || p_worker)::uuid, p_worker, 'morning', public.iraq_now()::date, now() - interval '3 hours', now() - interval '5 minutes', p_auto);
  insert into public.locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy)
  values (gen_random_uuid(), ('51000000-0000-4000-8000-00000000' || p_worker)::uuid, p_worker, 'track', now() - interval '170 minutes', 34.60, 45.30, 5),
         (gen_random_uuid(), ('51000000-0000-4000-8000-00000000' || p_worker)::uuid, p_worker, 'track', now() - interval '8 minutes', p_lat, p_lng, 5);
  return (select i from public._duty_issues(public.iraq_now()::date, public.iraq_now()::date) x, jsonb_array_elements(x.issues) i
           where x.worker_id = p_worker and i ->> 'k' = 'end_away');
end $$;
select t.check(t.end51(5101, 34.70, 45.40) is null, 'ended at his end place: fine');
select t.check((t.end51(5101, 34.65, 45.40) ->> 'n')::int between 5400 and 5500 and not (t.end51(5101, 34.65, 45.40) ->> 'auto')::boolean, 'ended somewhere else: shown, with how far');
select t.check((t.end51(5101, 34.65, 45.40, true) ->> 'auto')::boolean, 'the system ended it while he was away: shown as such');
select t.check(t.end51(5102, 34.65, 45.40) is null, 'no end place: never shown');

-- ── خۆکار کردنەوە ──
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(clear_end_places(array[5101]::bigint[]) = 'ok', 'back to automatic');
select t.check((select count(*) from end_places_list()) = 0, '…gone from the list');
select t.check((backup_index() -> 'tables') ? 'end_places', 'in the backup');
reset role;
select t.check(t.end51(5101, 34.65, 45.40) is null, '…and no longer checked');
select t.check(not bool_or(has_function_privilege('anon', f, 'execute')), 'closed to visitors') from unnest(array['public.my_end_place()', 'public.end_places_list()',
  'public.save_end_place(bigint[],text,double precision,double precision,integer,jsonb,integer,text)', 'public.clear_end_places(bigint[])']) f;
delete from duty_sessions where worker_id in (5101, 5102);
delete from workers where id in (5101, 5102);
delete from teams where key = 'epa';
