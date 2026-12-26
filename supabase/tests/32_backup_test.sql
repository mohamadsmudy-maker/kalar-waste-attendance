-- 💾 یەدەگی تەواو
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into storage.objects (bucket_id, name, metadata) values
  ('worker_docs', '1/id.jpg', '{"size": 1200}'), ('selfies', '1/today.jpg', '{"size": 900}');
create or replace function t.real(p text) returns bigint language plpgsql security definer as $$ declare n bigint; begin execute format('select count(*) from public.%I', p) into n; return n; end $$;
grant execute on function t.real(text) to authenticated;
create temp table names as select tablename::text as n from pg_tables where schemaname = 'public';
grant select on names to authenticated;

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
create temp table ix as select backup_index() as j;
select t.check((select count(*) from names where not (j -> 'tables') ? n and not (j -> 'skipped') ? n) = 0, 'every table is either in the backup or skipped by name') from ix;
select t.check((select bool_and((j -> 'tables') ? n) from unnest(array['closed_months', 'store_moves', 'store_items', 'store_lots', 'worker_equipment', 'vehicle_documents', 'salary_payouts', 'shift_work', 'announcements', 'app_settings', 'attendance', 'adjustments', '_accounts']) n), 'the tables the old backup forgot are in') from ix;
select t.check(not (j -> 'tables') ?| array['login_qr', 'push_tokens'], 'login codes and device tokens never leave') from ix;
select t.check((select bool_and((e.value)::bigint = t.real(e.key)) from jsonb_each_text(j -> 'tables') e where e.key <> '_accounts'), 'the counts are right') from ix;
select t.check(j -> 'files' @> '[{"bucket": "worker_docs", "name": "1/id.jpg", "size": 1200}]' and not j -> 'files' @> '[{"bucket": "selfies"}]', 'documents are listed, selfies are not') from ix;

-- هەموو ڕیزەکان، پەڕە بە پەڕە
select t.check(jsonb_array_length(backup_rows('attendance', 0, 5000)) = t.real('attendance'), 'all attendance rows');
select t.check((select count(distinct x ->> 'id') from generate_series(0, 20) p, lateral jsonb_array_elements(backup_rows('workers', p * 7, 7)) x) = t.real('workers'), 'pages: nothing missing, nothing twice');
select t.check(jsonb_array_length(backup_rows('closed_months')) = t.real('closed_months') and t.real('closed_months') > 0, 'closed months too');
select t.check(jsonb_array_length(backup_rows('worker_shifts', 0, 5000)) = t.real('worker_shifts'), 'a table with a key of two columns');
select t.check((backup_rows('_accounts') -> 0) ? 'email' and not (backup_rows('_accounts') -> 0) ? 'encrypted_password', 'accounts without passwords');
select t.check(t.err('select backup_rows(''login_qr'')') like '%unknown table%' and t.err('select backup_rows(''pg_class'')') like '%unknown table%', 'nothing outside the list');

-- دوایین یەدەگ
select t.check(safety_status() ->> 'backup' is null and (safety_status() ->> 'admins')::int >= 1, 'no backup yet');
select backup_saved(1234, 'Documents');
select t.check(safety_status() #>> '{backup,rows}' = '1234' and (safety_status() #>> '{backup,at}')::timestamptz > now() - interval '1 minute', 'last backup is remembered');
select t.check(not (features() ? 'backup') and not features()::text like '%1234%', 'not in the settings everyone reads');

-- تەنها سەرپەرشتیار
select t.as_user('00000000-0000-0000-0000-000000003100');
select t.check(t.err('select backup_index()') like '%forbidden%' and t.err('select backup_rows(''workers'')') like '%forbidden%'
  and t.err('select backup_saved(1)') like '%forbidden%' and t.err('select safety_status()') like '%forbidden%', 'a supervisor has none of it');
reset role;
select t.check(not has_function_privilege('anon', 'public.backup_rows(text, int, int)', 'execute') and not has_function_privilege('authenticated', 'public._backup_skip()', 'execute'), 'anon has nothing');
\echo '✔ backup'
