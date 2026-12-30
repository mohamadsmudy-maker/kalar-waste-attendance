-- 🔁 لیستی تیم: جێگرەوەکە لە شوێنی کێ دانراوە، بە ژمارە (دوو کەس بە هەمان ناو)
\set ON_ERROR_STOP 1
\set QUIET on
reset role;
select t.as_user('');
insert into teams (key, name, sort) values ('rra', 'تیمی جێگرتن', 72), ('rrb', 'تیمی هاتوو', 73);
insert into workers (id, team, name, job, has_phone) values
  (5301, 'rra', 'ئاسۆ هاوناو', 'worker', false),
  (5302, 'rra', 'ئاسۆ هاوناو', 'worker', false),
  (5303, 'rrb', 'جێگرەوەی یەک', 'worker', false),
  (5304, 'rrb', 'جێگرەوەی زیادە', 'worker', false);
insert into worker_shifts (worker_id, shift) values (5301, 'morning'), (5302, 'morning'), (5303, 'morning'), (5304, 'morning');

set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(assign_worker(5303, 'rra', iraq_now()::date, 'morning', 5302, null) = 'ok', 'a substitute for the second namesake');
select t.check(assign_worker(5304, 'rra', iraq_now()::date, 'morning', null, null) = 'ok', 'an extra person for nobody');
select t.check((select (replaces_id, replaces_name) = (5302::bigint, 'ئاسۆ هاوناو') from roster('rra', 'morning') where worker_id = 5303),
               'the list says who exactly he replaces');
select t.check((select replaces_id is null and assignment_id is not null and borrowed_from is not null
                  from roster('rra', 'morning') where worker_id = 5304), '…nobody for the extra person');
select t.check((select count(*) = 2 and bool_and(replaces_id is null and assignment_id is null)
                  from roster('rra', 'morning') where worker_id in (5301, 5302)), 'the team itself replaces nobody');
select t.check((select lent_to = 'تیمی جێگرتن' and replaces_id = 5302 from roster('rrb', 'morning') where worker_id = 5303),
               'his own team sees the same');

-- وەک پێشوو: تەنها بۆ ئەوانەی دەسەڵاتیان لەسەر ئەم تیمە هەیە
select t.as_user('');
select t.check((select count(*) = 0 from roster('rra', 'morning')), 'nobody else reads the list');
reset role;
select t.check(not has_function_privilege('anon', 'public.roster(text, text, date)', 'execute')
               and has_function_privilege('authenticated', 'public.roster(text, text, date)', 'execute'), 'only signed-in people may call it');
delete from assignments where worker_id in (5303, 5304);
delete from workers where id between 5301 and 5304;
delete from teams where key in ('rra', 'rrb');
