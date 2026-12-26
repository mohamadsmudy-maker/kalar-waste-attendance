-- 👥 نوێکردنەوەی لیستی کارمەندان بە Excel: هەمووی پێکەوە، یان هیچی
\set ON_ERROR_STOP 1
reset role;
select t.as_user('');
insert into teams (key, name) values ('stfa', 'تیمی ئا'), ('stfb', 'تیمی بێ');
insert into workers (id, team, name, phone) values (3501, 'stfa', 'کارمەندی یەک', '07500000001'), (3502, 'stfa', 'کارمەندی دوو', null);
insert into worker_shifts (worker_id, shift, monthly_salary, team) values
  (3501, 'morning', 390000, null), (3501, 'evening', 200000, 'stfb'), (3502, 'morning', 390000, null);
insert into auth.users (id, email, raw_user_meta_data) values
  ('00000000-0000-0000-0000-000000003501', '07500003501@x', '{"name": "کارمەندی یەک", "phone": "07500003501"}');
update profiles set role = 'worker', worker_id = 3501 where id = '00000000-0000-0000-0000-000000003501';

set role authenticated;
-- کرێکار ناتوانێت
select t.as_user('00000000-0000-0000-0000-000000003501');
select t.check(staff_import('[{"id": 3502, "name": "x", "job": "worker", "team": "stfa", "active": false, "shifts": []}]') ->> 'status' = 'forbidden',
  'a worker cannot change the list');

select t.as_user('00000000-0000-0000-0000-000000000001');
select t.check(staff_import($j$[
  {"id": 3501, "name": "کارمەندی یەک", "job": "worker", "team": "stfb", "phone": "07501112233", "active": true,
   "shifts": [{"shift": "morning", "salary": 410000, "currency": "IQD"}], "cleared": []},
  {"id": 3502, "name": "کارمەندی دوو", "job": "worker", "team": "stfa", "phone": "", "active": false,
   "shifts": [{"shift": "morning", "salary": 390000, "currency": "IQD"}], "cleared": []},
  {"id": null, "name": "کارمەندی نوێ", "job": "driver", "team": "stfa", "phone": "07509998877", "active": true,
   "shifts": [{"shift": "morning", "salary": 300, "currency": "USD"}], "cleared": []}
]$j$) = '{"status": "ok", "added": 1, "changed": 2}', 'saved');
reset role;
select t.check((select team || phone from workers where id = 3501) = 'stfb07501112233', 'team and phone changed');
select t.check((select monthly_salary from worker_shifts where worker_id = 3501 and shift = 'morning') = 410000, 'salary changed');
select t.check((select team from worker_shifts where worker_id = 3501 and shift = 'evening') = 'stfb',
  'a shift whose column was not in the file keeps its own team and salary');
select t.check((select not active and removed_at is not null from workers where id = 3502), 'leaver is inactive');
select t.check((select currency || monthly_salary from worker_shifts s join workers w on w.id = s.worker_id
                 where w.name = 'کارمەندی نوێ') = 'USD300', 'new driver with a dollar salary');
select t.check((select count(*) from audit_log where summary like 'لیستی کارمەندان بە Excel نوێ کرایەوە: 1 نوێ، 2 گۆڕاو (1 ناچالاک)') = 1, 'logged');

-- شەفتێک کە لە فایلەکەدا بەتاڵە لادەبرێت
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select staff_import('[{"id": 3501, "name": "کارمەندی یەک", "job": "worker", "team": "stfb", "phone": "07501112233", "active": true,
   "shifts": [{"shift": "morning", "salary": 410000}], "cleared": ["evening"]}]');
reset role;
select t.check(not exists (select 1 from worker_shifts where worker_id = 3501 and shift = 'evening'), 'cleared shift removed');

-- یەک هەڵە: هیچ شتێک تۆمار ناکرێت
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
do $$ begin
  perform staff_import('[{"id": null, "name": "کەسی تر", "job": "worker", "team": "stfa", "active": true,
      "shifts": [{"shift": "morning", "salary": 1}]},
    {"id": 3501, "name": "کارمەندی یەک", "job": "worker", "team": "تیمی نییە", "active": true, "shifts": []}]');
  raise exception 'should have failed';
exception when foreign_key_violation then null;
end $$;
reset role;
select t.check(not exists (select 1 from workers where name = 'کەسی تر'), 'all or nothing');
-- هەمان کلیل دوو جار: یەک کەسی نوێ
set role authenticated;
select t.as_user('00000000-0000-0000-0000-000000000001');
select once('00000000-0000-4000-8000-000000003599', 'staff_import', '{"p_rows": [{"id": null, "name": "کەسی یەک جار", "job": "worker",
   "team": "stfa", "active": true, "shifts": [{"shift": "morning", "salary": 1}]}]}');
select t.check(once('00000000-0000-4000-8000-000000003599', 'staff_import', '{"p_rows": [{"id": null, "name": "کەسی یەک جار", "job": "worker",
   "team": "stfa", "active": true, "shifts": [{"shift": "morning", "salary": 1}]}]}') ->> 'added' = '1', 'same answer the second time');
reset role;
select t.check((select count(*) from workers where name = 'کەسی یەک جار') = 1, 'added once');
\echo '✔ staff import'
