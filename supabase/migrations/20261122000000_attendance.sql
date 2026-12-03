-- ═══════════════════════════════════════════════════════════════════
-- 🧹 ئامادەبوونی کرێکارانی خۆڵ و خاشاکی کەلار — داتابەیس
-- ═══════════════════════════════════════════════════════════════════
-- Supabase ← SQL Editor ← ئەم فایلە هەمووی پەیست بکە ← Run.
-- ئاسایە دووبارە جێبەجێ بکرێت.
--
--  • بەکارهێنەران بە ژمارەی مۆبایل و پاسۆرد خۆیان تۆمار دەکەن (Supabase Auth).
--    هەتا ئەدمین ڕۆڵیان پێ نەدات هیچ نابینن.
--  • سێ تیم: سەر جادە، ناوبازاڕ، سەیارەی کابیسە. هەر چاودێرێک بە تیمێک
--    (یان زیاتر) دەبەسترێتەوە (supervisor_teams).
--  • چاودێر تەنها ئامادەنەبوونەکان نیشانە دەکات و دەینێرێت؛ ئەوانی تر «ئامادە».
--  • شەفتی بەیانیان دوای ٥:٣٠ ی بەیانی (کاتی عێراق) دادەخرێت.
--  • هەر کرێکارێک دەتوانێت دوو شەفتی هەبێت بە دوو مووچەی مانگانەی جیا.
--  • زیادکردن/لابردنی کرێکار: داواکاری چاودێر ← پەسەندکردنی ئەدمین.
--  • لێبڕین و ئیزافی کار، ڕاپۆرتی مانگانە (تەنها ئەدمین).
--  • دژی فێڵ: سێلفی لە کاتی دەستپێکردن، پشکنینی لەناکاو (سێلفی لە کاتی کاردا)،
--    دۆزینەوەی «دوو مۆبایل پێکەوە»، و بەراوردی ئامادەنەبوونی چاودێر لەگەڵ ئەپ.
--  • وێنەی سەرەکی (face reference): کرێکار دوای دامەزراندن وێنەیەکی ڕوون دەگرێت و
--    ئەدمین/چاودێر پەسەندی دەکات؛ هەموو سێلفییەک لە تەنیشتیەوە بەراورد دەکرێت و
--    «ئەمە ئەو نییە» ئاگادارییەک دروست دەکات. ئەپ زیندوویی دەپشکنێت (چاوتروکاندن،
--    سووڕاندنی سەر) و ئەنجامەکەی لەگەڵ سێلفی دەنێرێت.
--  • گواستنەوەی کاتی (جێگرەوە): کرێکارێکی تیمێک بۆ ڕۆژێک (و شەفتێک) دەچێتە تیمێکی تر، بۆ
--    نموونە کرێکارێکی سەر جادە لە جیاتی کرێکارێکی ئامادەنەبوونی کابیسە. ئەو ڕۆژە لە لیستی تیمە
--    نوێیەکەدایە، کاتی کار و یاساکانی ئەو تیمە بەسەریدا دەچەسپێت، مووچەکەی خۆی دەمێنێت.
--  • چاودێریش دوگمەی کاری هەیە: لە کاتی کاردا شوێنی دەنێردرێت و لەسەر نەخشە دەردەکەوێت
--    (لە «دوو مۆبایل پێکەوە» دەردەهێنرێت، چونکە لەگەڵ کرێکاران دەڕوات).
--  • هۆکارەکانی لێبڕین (fine_reasons): ئەدمین لیستی هۆکار و بڕ دادەنێت؛ چاودێر تەنها
--    هۆکار هەڵدەبژێرێت و بڕەکە ناگۆڕێت (سێرڤەر دەیپشکنێت). «هۆکاری تر» ڕوونکردنەوەی دەوێت.
--  • جێهێشتنی کار پێش کات (نەخۆشی، کاری تایبەت): هۆکار و کاتەکەی تۆمار دەکرێت.
--  • مۆڵەت: کرێکار/چاودێر داوا دەکات، ئەدمین پەسەندی دەکات؛ ڕۆژانی مۆڵەتی پەسەندکراو
--    بە ئامادەنەبوون هەژمار ناکرێن و لە مووچە نابڕدرێن.
--  • کرێکاری بێ مۆبایل (بەتەمەن): چاودێر بە دەست ئامادەنەبوونیان تۆمار دەکات؛ پێویستیان بە ئەپ نییە.
--  • شوێن تەنها لە کاتی کاردا: سێرڤەر هیچ شوێنێک لە دەرەوەی کاتی کاری تیم و شەفتەکە
--    (یەک کاتژمێر پێش دەستپێک تا ٥ خولەک دوای کۆتایی) وەرناگرێت.
--  • کات و بەروار لە سێرڤەرەوە: ئەپ کاتژمێری خۆی لە سێرڤەر وەردەگرێت (server_clock)؛
--    گۆڕینی کاتی مۆبایل کاری لێ ناکات. ئەو خاڵانەی بە کاتی مۆبایل تۆمار کراون
--    (time_source = 'device') و مۆبایلانەی کاتیان هەڵەیە بۆ ئەدمین دیار دەبن.
--  • یەک ئەکاونت بۆ یەک مۆبایل: ئەکاونتی کرێکار بە یەکەم مۆبایلەوە دەبەسترێتەوە؛
--    لە مۆبایلێکی تر ناکرێتەوە و یەک مۆبایل بۆ دوو ئەکاونت بەکارنایەت.
--  • پرۆفایلی کرێکار و چاودێر: وێنە، پیشە (کرێکار/شۆفێر/چاودێر)، کارتی نیشتمانی و بەڵگەنامەکان،
--    زانیاری کەسی و خانەی زیادەی ئارەزوومەندانە. زانیارییە هەستیارەکان تەنها
--    بۆ ئەدمین و خودی کرێکارەکەن.
--  • کۆنترۆڵ: هەموو تایبەتمەندییەک لە پانێڵی ئەدمین هەڵدەکرێت/دەکوژێنرێتەوە
--    (app_settings ← features). سێرڤەر خۆی ئەمانە جێبەجێ دەکات، نەک تەنها ئەپ.
--  • کرێکار: ئەکاونتی خۆی هەیە، دوگمەی «دەستپێکردنی کار» دادەگرێت، شوێنەکەی
--    لە سەرەتادا و هەر ٢٠ خولەک جارێک دەنێردرێت (بێ ئینتەرنێت هەڵدەگیرێت
--    و دواتر دەنێردرێت). مووچە، ئامادەنەبوون، لێبڕین و ئیزافی خۆی دەبینێت.
--
-- یەکەم ئەدمین: پاش ئەوەی لە ئەپەکە ئەکاونتت دروست کرد، ئەمە جێبەجێ بکە:
--   update public.profiles set role = 'admin' where phone = '07XXXXXXXXX';
-- ═══════════════════════════════════════════════════════════════════

-- ── تیم و شەفت ──────────────────────────────────────────────────
-- works_together: کرێکارەکانی بەیەکەوە کار دەکەن (وەک سەیارەی کابیسە)، بۆیە
-- لە ڕاپۆرتی «دوو مۆبایل پێکەوە» دەردەهێنرێن.
create table if not exists public.teams (
  key            text primary key check (key ~ '^[a-z_]{2,30}$'),
  name           text not null check (length(btrim(name)) between 2 and 60),
  sort           int not null default 0,
  works_together boolean not null default false
);
insert into public.teams (key, name, sort, works_together) values
  ('street',    'کرێکارانی سەر جادە', 1, false),
  ('market',    'ناوبازاڕ',           2, false),
  ('compactor', 'سەیارەی کابیسە',     3, true),
  -- چاودێرانیش وەک کرێکار چاودێری دەکرێن: ئامادەنەبوونیان ئەدمین دەینێرێت، دوگمەی کار و شوێن و پشکنینیان هەیە
  ('supervisors', 'چاودێران',          4, false)
on conflict (key) do nothing;
-- ڕێڕەوی ورد (هەر چەند چرکەیەک) بۆ ئەم تیمە؟ کابیسە نا (ئامێری GPS ـی سەیارەیان هەیە)
do $$ begin
  alter table public.teams add column detailed_tracking boolean not null default true;
  update public.teams set detailed_tracking = false where key = 'compactor';
exception when duplicate_column then null; end $$;
-- 🚦 قۆناغی ٢ بۆ ئەم تیمە (پایلۆت): کرێکارەکانی خۆیان دوگمەی کار دادەگرن، تەنانەت ئەگەر هەمووان لە قۆناغی ١ بن
do $$ begin
  alter table public.teams add column self_attendance boolean not null default false;
exception when duplicate_column then null; end $$;

create table if not exists public.shifts (
  key  text primary key check (key ~ '^[a-z_]{2,30}$'),
  name text not null check (length(btrim(name)) between 2 and 60),
  sort int not null default 0
);
insert into public.shifts (key, name, sort) values
  ('morning', 'شەفتی بەیانیان', 1),
  ('evening', 'شەفتی ئێواران',  2)
on conflict (key) do nothing;

-- کاتەکانی هەر تیمێک لە هەر شەفتێکدا (کاتی عێراق). ئەدمین لە ئەپەکەوە دەیگۆڕێت.
--   start_time / end_time: کاتی کار؛ دوای end_time ناردنی شوێنی کرێکار ڕادەوەستێت.
--   deadline: دوایین کاتی ناردنی ئامادەنەبوون بۆ چاودێر؛ null = تا کۆتایی ڕۆژ.
create table if not exists public.team_shift_hours (
  team       text not null references public.teams(key) on update cascade on delete cascade,
  shift      text not null references public.shifts(key) on update cascade on delete cascade,
  start_time time,
  end_time   time,
  deadline   time,
  primary key (team, shift)
);
insert into public.team_shift_hours (team, shift, start_time, end_time, deadline) values
  ('market',    'morning', '05:30', '11:30', '05:30'),
  ('street',    'morning', '05:30', '11:30', '05:30'),
  ('compactor', 'morning', '05:30', '09:30', '05:30'),
  ('market',    'evening', '13:30', '17:30', '13:30'),
  ('street',    'evening', '13:00', '16:00', '13:00'),
  ('supervisors', 'morning', '05:00', '12:00', null),
  ('supervisors', 'evening', '13:00', '17:30', null)
on conflict (team, shift) do nothing;

-- ── بەکارهێنەران ────────────────────────────────────────────────
create table if not exists public.profiles (
  id         uuid primary key references auth.users(id) on delete cascade,
  name       text,
  phone      text,
  role       text not null default 'pending' check (role in ('pending', 'worker', 'supervisor', 'admin')),
  created_at timestamptz not null default now()
);

create table if not exists public.supervisor_teams (
  user_id uuid not null references public.profiles(id) on delete cascade,
  team    text not null references public.teams(key) on update cascade on delete cascade,
  primary key (user_id, team)
);

-- هەر ئەکاونتێکی نوێ پرۆفایلێکی «چاوەڕوان» وەردەگرێت
create or replace function public.handle_new_user()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  insert into public.profiles (id, name, phone)
  values (new.id,
          nullif(btrim(coalesce(new.raw_user_meta_data->>'name', '')), ''),
          nullif(btrim(coalesce(new.raw_user_meta_data->>'phone', '')), ''))
  on conflict (id) do nothing;
  return new;
end;
$$;
drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created after insert on auth.users
  for each row execute function public.handle_new_user();

-- ── کرێکاران ─────────────────────────────────────────────────────
create table if not exists public.workers (
  id         bigserial primary key,
  team       text not null references public.teams(key) on update cascade,
  name       text not null check (length(btrim(name)) between 2 and 120),
  phone      text check (phone is null or length(phone) <= 30),
  note       text check (note is null or length(note) <= 300),
  active     boolean not null default true,
  created_at timestamptz not null default now(),
  removed_at timestamptz
);
create index if not exists workers_team_idx on public.workers (team, active, name);

-- پرۆفایل (ئەمانە چاودێریش دەیانبینێت): پیشە، وێنە، ڕۆژی دامەزراندن
-- چاودێر (supervisor): پرۆفایل و مووچەی هەیە بەڵام لە لیستی ئامادەنەبوون و نەخشەدا نییە
alter table public.workers add column if not exists job text not null default 'worker'
  check (job in ('worker', 'driver', 'supervisor', 'staff'));
-- staff = ستافی ئیدارە (ژمێریار، فیتەر، پاسەوان...): تەنها لە لیستی مووچەدان، نەک ئامادەنەبوون و نەخشە
alter table public.workers drop constraint if exists workers_job_check;
alter table public.workers add constraint workers_job_check
  check (job in ('worker', 'driver', 'supervisor', 'staff'));
-- کرێکاری بیانی: لە لیستی مووچەدا پەڕەیەکی جیای هەیە
alter table public.workers add column if not exists foreign_worker boolean not null default false;
-- ناونیشانی کار لە لیستی مووچەدا (بۆ نموونە «ژمێریار»، «پاسەوان»)؛ بەتاڵ = بە پێی پیشە
alter table public.workers add column if not exists title text check (title is null or length(title) <= 60);
-- دەرماڵەی خواردن (مانگانە، دینار) — دەخرێتە سەر مووچەی وەرگیراو
alter table public.workers add column if not exists food_allowance numeric(12, 0) not null default 0
  check (food_allowance >= 0);
-- پەڕەی لیستی مووچە ئەگەر جیاواز بێت (بۆ نموونە «شارەوانی»)؛ بەتاڵ = بە پێی پیشە و شەفت
alter table public.workers add column if not exists payroll_group text
  check (payroll_group is null or length(payroll_group) <= 40);
-- شێوەی مووچە:
--   attendance = بە پێی ڕۆژانی کار (ئامادەنەبوون لێی دەبڕدرێت) — کرێکاران و شۆفێران
--   fixed      = جێگیر: ئامادەنەبوون لێی نابڕدرێت، بەڵام لێبڕین و ئیزافی دەستی هەیە — ئیدارە، کرێکارانی بیانی
--   locked     = جێگیر بە تەواوی: هیچ ناگۆڕێت — شارەوانی
alter table public.workers add column if not exists pay_mode text not null default 'attendance'
  check (pay_mode in ('attendance', 'fixed', 'locked'));
alter table public.workers add column if not exists photo text;            -- worker_docs/<id>/photo_*.jpg
alter table public.workers add column if not exists hire_date date;

-- وێنەی سەرەکی بۆ بەراوردکردن: worker_docs/<id>/face_*.jpg
alter table public.workers add column if not exists face_ref text;
alter table public.workers add column if not exists face_status text not null default 'none'
  check (face_status in ('none', 'pending', 'approved', 'rejected'));
alter table public.workers add column if not exists face_submitted_at timestamptz;
alter table public.workers add column if not exists face_reviewed_at timestamptz;
alter table public.workers add column if not exists face_reviewed_by text;

-- مۆبایلی نییە (بۆ نموونە کرێکاری بەتەمەن): ئەپ بەکارنایەنێت؛ چاودێر ئامادەنەبوونی تۆمار دەکات
alter table public.workers add column if not exists has_phone boolean not null default true;

-- زانیاری هەستیار: تەنها ئەدمین و خودی کرێکارەکە
create table if not exists public.worker_private (
  worker_id       bigint primary key references public.workers(id) on delete cascade,
  national_id     text check (national_id is null or length(national_id) <= 40),
  birth_date      date,
  address         text check (address is null or length(address) <= 300),
  emergency_name  text check (emergency_name is null or length(emergency_name) <= 120),
  emergency_phone text check (emergency_phone is null or length(emergency_phone) <= 30),
  -- خانەی زیادە: [{"label": "جۆری خوێن", "value": "O+"}, ...]
  extra           jsonb not null default '[]' check (jsonb_typeof(extra) = 'array'),
  updated_at      timestamptz not null default now()
);

-- بەڵگەنامەکان (کارتی نیشتمانی، بڕوانامە، ...) لە Storage: worker_docs/<id>/<uuid>.jpg
create table if not exists public.worker_documents (
  id         uuid primary key default gen_random_uuid(),
  worker_id  bigint not null references public.workers(id) on delete cascade,
  title      text not null check (length(btrim(title)) between 1 and 120),
  path       text not null,
  created_at timestamptz not null default now()
);
create index if not exists worker_documents_worker_idx on public.worker_documents (worker_id, created_at);

-- ئەکاونتی کرێکار ← تۆماری کرێکار
-- مۆبایلی بەستراو (ناسنامەیەکی هەڕەمەکی کە ئەپ لە مۆبایلەکەدا دروستی دەکات)
alter table public.profiles add column if not exists device_id text;
alter table public.profiles add column if not exists device_bound_at timestamptz;
-- دوایین هەوڵی چوونەژوورەوە لە مۆبایلێکی تر
alter table public.profiles add column if not exists device_blocked_at timestamptz;
-- جیاوازی کاتی مۆبایل لەگەڵ سێرڤەر (چرکە؛ موجەب = مۆبایل لە پێشە)
alter table public.profiles add column if not exists clock_skew int;
alter table public.profiles add column if not exists clock_checked_at timestamptz;
create unique index if not exists profiles_device_idx on public.profiles (device_id) where device_id is not null;

alter table public.profiles add column if not exists worker_id bigint unique
  references public.workers(id) on delete set null;

-- شەفتەکانی هەر کرێکارێک و مووچەی مانگانەی هەر شەفتێک (دینار)
create table if not exists public.worker_shifts (
  worker_id      bigint not null references public.workers(id) on delete cascade,
  shift          text not null references public.shifts(key) on update cascade,
  monthly_salary numeric(12, 0) not null default 0 check (monthly_salary >= 0),
  primary key (worker_id, shift)
);
-- چاودێر هەمیشە لە تیمی «چاودێران» ە (دەسەڵاتەکانی لە supervisor_teams ەوە دێت، نەک workers.team)
create or replace function public.workers_supervisor_team()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if new.job = 'supervisor' then new.team := 'supervisors'; end if;
  return new;
end;
$$;
drop trigger if exists workers_supervisor_team on public.workers;
create trigger workers_supervisor_team before insert or update of job, team on public.workers
  for each row execute function public.workers_supervisor_team();
update public.workers set team = 'supervisors' where job = 'supervisor' and team <> 'supervisors';

-- تیمی ئەم شەفتە ئەگەر جیاواز بێت لە تیمی سەرەکی (بۆ نموونە بەیانیان شۆفێری کابیسە، ئێواران کرێکاری ناوبازاڕ)
alter table public.worker_shifts add column if not exists team text references public.teams(key) on update cascade;
-- دراوی مووچە: دینار (IQD) یان دۆلار (USD — بۆ نموونە کرێکارانی بیانی). دۆلار بە نرخی هەر مانگێک دەکرێتە دینار.
alter table public.worker_shifts add column if not exists currency text not null default 'IQD'
  check (currency in ('IQD', 'USD'));

-- ── داواکاری زیادکردن / لابردن ───────────────────────────────────
create table if not exists public.worker_requests (
  id                bigserial primary key,
  team              text not null references public.teams(key) on update cascade,
  kind              text not null check (kind in ('add', 'remove')),
  worker_id         bigint references public.workers(id) on delete cascade,
  name              text check (name is null or length(btrim(name)) between 2 and 120),
  phone             text check (phone is null or length(phone) <= 30),
  shifts            jsonb,               -- [{"shift": "morning", "salary": 350000}]
  reason            text check (reason is null or length(reason) <= 500),
  status            text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  requested_by      uuid references public.profiles(id) on delete set null,
  requested_by_name text,
  created_at        timestamptz not null default now(),
  reviewed_by       uuid references public.profiles(id) on delete set null,
  reviewed_at       timestamptz,
  review_note       text check (review_note is null or length(review_note) <= 500),
  check ((kind = 'add' and name is not null) or (kind = 'remove' and worker_id is not null))
);
create index if not exists worker_requests_status_idx on public.worker_requests (status, created_at desc);

-- ── داوای چاککردنی ئامادەبوون (چاودێر بە هەڵە هاتوو/نەهاتووی کردووە) ──
create table if not exists public.attendance_corrections (
  id                bigserial primary key,
  worker_id         bigint not null references public.workers(id) on delete cascade,
  shift             text not null references public.shifts(key) on update cascade,
  work_date         date not null,
  team              text not null references public.teams(key) on update cascade,
  present           boolean not null,        -- دۆخی داواکراو (ڕاستەکە)
  reason            text not null check (length(btrim(reason)) between 2 and 500),
  status            text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  requested_by      uuid references public.profiles(id) on delete set null,
  requested_by_name text,
  created_at        timestamptz not null default now(),
  reviewed_by       uuid references public.profiles(id) on delete set null,
  reviewed_at       timestamptz,
  review_note       text check (review_note is null or length(review_note) <= 500)
);
create index if not exists attendance_corrections_status_idx on public.attendance_corrections (status, created_at desc);

-- ── ناردنی ڕۆژانە و تۆماری هەر کرێکارێک ──────────────────────────
create table if not exists public.submissions (
  team              text not null references public.teams(key) on update cascade,
  shift             text not null references public.shifts(key) on update cascade,
  work_date         date not null,
  submitted_by      uuid references public.profiles(id) on delete set null,
  submitted_by_name text,
  submitted_at      timestamptz not null default now(),
  absent_count      int not null default 0,
  total_count       int not null default 0,
  primary key (team, shift, work_date)
);
-- 📍 شوێنی چاودێر لە کاتی ناردنی ئامادەنەبوون
alter table public.submissions add column if not exists lat double precision;
alter table public.submissions add column if not exists lng double precision;
alter table public.submissions add column if not exists accuracy real;

create table if not exists public.attendance (
  worker_id bigint not null references public.workers(id) on delete cascade,
  shift     text not null references public.shifts(key) on update cascade,
  work_date date not null,
  team      text not null references public.teams(key) on update cascade,
  present   boolean not null,
  primary key (worker_id, shift, work_date)
);
create index if not exists attendance_day_idx on public.attendance (team, shift, work_date);
-- هۆکاری ئامادەنەبوون (بۆ نموونە «زوو ڕۆیشتەوە») و کاتی نیشانەکردن (بۆ ئاگادارکردنەوەی کرێکار)
alter table public.attendance add column if not exists note text check (note is null or length(note) <= 200);
alter table public.attendance add column if not exists marked_at timestamptz not null default now();
create index if not exists attendance_month_idx on public.attendance (work_date);

-- ── لێبڕین و ئیزافی کار (بڕ بە دینار) ─────────────────────────────
create table if not exists public.adjustments (
  id              bigserial primary key,
  worker_id       bigint not null references public.workers(id) on delete cascade,
  shift           text references public.shifts(key) on update cascade,
  work_date       date not null default (now() at time zone 'Asia/Baghdad')::date,
  kind            text not null check (kind in ('deduction', 'overtime')),
  amount          numeric(12, 0) not null check (amount > 0),
  note            text check (note is null or length(note) <= 300),
  created_by      uuid default auth.uid() references public.profiles(id) on delete set null,
  created_by_name text,
  created_at      timestamptz not null default now()
);
-- 📷 بەڵگەی لێبڕین: وێنە (لە bucketی complaints، ڕێڕەوی fines/...) و شوێن
alter table public.adjustments add column if not exists photo text;
alter table public.adjustments add column if not exists lat double precision;
alter table public.adjustments add column if not exists lng double precision;

create index if not exists adjustments_month_idx on public.adjustments (work_date, worker_id);

-- هۆکارەکانی لێبڕین و بڕەکانیان (ئەدمین دیاری دەکات)
create table if not exists public.fine_reasons (
  id         bigserial primary key,
  title      text not null check (length(btrim(title)) between 2 and 120),
  amount     numeric(12, 0) not null check (amount > 0),
  active     boolean not null default true,
  sort       int not null default 0,
  created_at timestamptz not null default now()
);
alter table public.adjustments add column if not exists reason_id bigint
  references public.fine_reasons(id) on delete set null;
-- ئیزافی بە ڕۆژ (بۆ نموونە ٥ هەینی + ١ پشووی سەری ساڵ = ٦ ڕۆژ):
-- بڕەکە خۆکارانە = مووچەی ڕۆژێک (مووچەی مانگانەی ئەو شەفتە ÷ ٣٠) × ژمارەی ڕۆژەکان
-- ئیزافیی چاودێر پێشنیارە تا ئەدمین پەسەندی دەکات؛ لێبڕین ڕاستەوخۆ جێبەجێ دەبێت
alter table public.adjustments add column if not exists status text not null default 'approved'
  check (status in ('pending', 'approved', 'rejected'));
alter table public.adjustments add column if not exists reviewed_by text;
alter table public.adjustments add column if not exists reviewed_at timestamptz;
alter table public.adjustments add column if not exists review_note text check (review_note is null or length(review_note) <= 300);
alter table public.adjustments add column if not exists days numeric(4, 1)
  check (days is null or (days > 0 and days <= 31));

-- ── مۆڵەت ────────────────────────────────────────────────────────
-- shift = null: هەموو شەفتەکانی ئەو ڕۆژانە
create table if not exists public.leaves (
  id                bigserial primary key,
  worker_id         bigint not null references public.workers(id) on delete cascade,
  from_date         date not null,
  to_date           date not null,
  shift             text references public.shifts(key) on update cascade,
  kind              text not null default 'other' check (kind in ('sick', 'annual', 'personal', 'other')),
  note              text check (note is null or length(note) <= 500),
  status            text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  requested_by      uuid references public.profiles(id) on delete set null,
  requested_by_name text,
  created_at        timestamptz not null default now(),
  reviewed_by       text,
  reviewed_at       timestamptz,
  review_note       text check (review_note is null or length(review_note) <= 500),
  check (to_date >= from_date and to_date - from_date <= 90)
);
create index if not exists leaves_worker_idx on public.leaves (worker_id, from_date, to_date);
create index if not exists leaves_status_idx on public.leaves (status, created_at desc);

-- ── گواستنەوەی کاتی (جێگرەوە) ──────────────────────────────────────
-- shift = null: هەموو شەفتەکانی ئەو ڕۆژە
create table if not exists public.assignments (
  id                bigserial primary key,
  worker_id         bigint not null references public.workers(id) on delete cascade,
  from_team         text not null references public.teams(key) on update cascade,
  to_team           text not null references public.teams(key) on update cascade,
  work_date         date not null,
  shift             text references public.shifts(key) on update cascade,
  replaces_worker   bigint references public.workers(id) on delete set null,
  note              text check (note is null or length(note) <= 300),
  created_by        uuid references public.profiles(id) on delete set null,
  created_by_name   text,
  created_at        timestamptz not null default now(),
  check (from_team <> to_team)
);
create index if not exists assignments_day_idx on public.assignments (work_date, worker_id);

-- ── دەوامی کرێکار و شوێنەکانی ────────────────────────────────────
-- هەر دەوامێک (دوگمەی سەوز) ناسنامەیەکی UUID ی هەیە کە مۆبایل دروستی
-- دەکات، بۆ ئەوەی بێ ئینتەرنێتیش دەست پێ بکات و دواتر بنێردرێت.
create table if not exists public.duty_sessions (
  id         uuid primary key,
  worker_id  bigint not null references public.workers(id) on delete cascade,
  shift      text references public.shifts(key) on update cascade,
  work_date  date not null,
  started_at timestamptz not null,
  ended_at   timestamptz,
  photo      text,                     -- سێلفی لە Storage: selfies/<worker_id>/<session>.jpg
  liveness   boolean,                  -- ئەپ زیندوویی پشکنی (چاوتروکاندن/سووڕاندنی سەر)؟
  created_at timestamptz not null default now()
);
create index if not exists duty_sessions_day_idx on public.duty_sessions (work_date, worker_id);

-- kind: start = دەستپێکردن، track = هەر ٢٠ خولەک، end = کۆتایی
create table if not exists public.locations (
  id          uuid primary key,
  session_id  uuid not null references public.duty_sessions(id) on delete cascade,
  worker_id   bigint not null references public.workers(id) on delete cascade,
  kind        text not null default 'track' check (kind in ('start', 'track', 'end', 'check')),
  recorded_at timestamptz not null,            -- کاتی مۆبایل
  received_at timestamptz not null default now(),
  lat         double precision not null check (lat between -90 and 90),
  lng         double precision not null check (lng between -180 and 180),
  accuracy    real
);
create index if not exists locations_worker_idx on public.locations (worker_id, recorded_at);
create index if not exists locations_session_idx on public.locations (session_id, recorded_at);

-- پشکنینی لەناکاو: لە کاتێکی هەڕەمەکیدا ئەپ داوای سێلفی دەکات؛ ئەگەر لە ماوەی
-- window_minutes دا وەڵام نەدرایەوە، ئاگادارییەک بۆ ئەدمین و چاودێر دەردەکەوێت.
create table if not exists public.presence_checks (
  id             uuid primary key,
  session_id     uuid not null references public.duty_sessions(id) on delete cascade,
  worker_id      bigint not null references public.workers(id) on delete cascade,
  requested_at   timestamptz not null,
  window_minutes int not null default 10 check (window_minutes between 1 and 120),
  answered_at    timestamptz,
  photo          text,
  liveness       boolean
);
alter table public.duty_sessions   add column if not exists liveness boolean;
-- جێهێشتنی کار پێش کات
alter table public.duty_sessions add column if not exists ended_early boolean not null default false;
alter table public.duty_sessions add column if not exists end_reason text
  check (end_reason is null or end_reason in ('sick', 'personal', 'other'));
alter table public.duty_sessions add column if not exists end_note text
  check (end_note is null or length(end_note) <= 300);
-- کاتەکە لە کوێوە هات: server = کاتژمێری سێرڤەر لە ئەپدا، device = کاتی مۆبایل (⚠️)
alter table public.locations add column if not exists time_source text not null default 'server'
  check (time_source in ('server', 'device'));
alter table public.duty_sessions add column if not exists time_source text not null default 'server'
  check (time_source in ('server', 'device'));
alter table public.presence_checks add column if not exists liveness boolean;
-- 🤖 بەراوردی خۆکاری ڕووخسار لەسەر مۆبایل (٠–١٠٠): سێلفی بە وێنەی سەرەکی؛ null = نەپشکنرا
alter table public.duty_sessions   add column if not exists face_score real
  check (face_score is null or face_score between 0 and 100);
alter table public.presence_checks add column if not exists face_score real
  check (face_score is null or face_score between 0 and 100);
-- GPSی ساختە (Fake GPS / mock location) — مۆبایل خۆی دەیناسێتەوە
alter table public.locations add column if not exists mocked boolean not null default false;
alter table public.duty_sessions add column if not exists mocked boolean not null default false;

-- «ئەمە ئەو نییە»: چاودێر یان ئەدمین سێلفییەک نیشانە دەکات
create table if not exists public.face_flags (
  id         bigserial primary key,
  worker_id  bigint not null references public.workers(id) on delete cascade,
  photo      text,                     -- ئەو سێلفییەی نیشانە کراوە
  note       text check (note is null or length(note) <= 300),
  work_date  date not null default (now() at time zone 'Asia/Baghdad')::date,
  flagged_by text,
  created_at timestamptz not null default now()
);
create index if not exists face_flags_day_idx on public.face_flags (work_date);

create index if not exists presence_checks_worker_idx on public.presence_checks (worker_id, requested_at);

-- پشکنین بۆچی: random (هەڕەمەکی) یان stationary (مۆبایل ماوەیەک لە یەک شوێن وەستا)
alter table public.presence_checks add column if not exists reason text not null default 'random'
  check (reason in ('random', 'stationary'));
alter table public.presence_checks add column if not exists still_minutes int;
-- together: دوو مۆبایل پێکەوە بوون ← پشکنینی هاوکات لەسەر هەردووکیان
alter table public.presence_checks drop constraint if exists presence_checks_reason_check;
alter table public.presence_checks add constraint presence_checks_reason_check
  check (reason in ('random', 'stationary', 'together'));

-- 📍 کوژاندنەوە/هەڵکردنەوەی لۆکەیشن لە کاتی کاردا (مۆبایل خۆی دەینێرێت)
create table if not exists public.gps_events (
  id         uuid primary key,
  session_id uuid not null references public.duty_sessions(id) on delete cascade,
  worker_id  bigint not null references public.workers(id) on delete cascade,
  kind       text not null check (kind in ('off', 'on')),
  at         timestamptz not null,
  created_at timestamptz not null default now()
);
create index if not exists gps_events_session_idx on public.gps_events (session_id, at);
-- 🔋 ڕێژەی باتری مۆبایل (٠–١٠٠): لە دەستپێکردن، لە هەر خاڵێکی شوێن و کاتی کوژاندنەوەی لۆکەیشن —
-- بۆ ئەوەی «شەحنی نەما» وەک بیانوو بۆ کوژاندنەوەی لۆکەیشن بەکار نەهێنرێت
alter table public.gps_events add column if not exists battery smallint check (battery between 0 and 100);
alter table public.locations add column if not exists battery smallint check (battery between 0 and 100);
alter table public.duty_sessions add column if not exists start_battery smallint check (start_battery between 0 and 100);

-- 🛣 ڕێڕەوی ورد: شوێن هەر چەند چرکەیەک (بچووک: real بۆ پاشەکەوتکردنی شوێنی داتابەیس)
create table if not exists public.track_points (
  session_id uuid not null references public.duty_sessions(id) on delete cascade,
  worker_id  bigint not null references public.workers(id) on delete cascade,
  at         timestamptz not null,
  lat        real not null check (lat between -90 and 90),
  lng        real not null check (lng between -180 and 180),
  acc        real,
  primary key (session_id, at)
);
create index if not exists track_points_worker_idx on public.track_points (worker_id, at);

create index if not exists track_points_at_idx on public.track_points (at);

-- 👥 دوو مۆبایل پێکەوە (بە ڕێڕەوی ورد) و پشکنینی هاوکات
create table if not exists public.together_events (
  id         bigserial primary key,
  worker_a   bigint not null references public.workers(id) on delete cascade,
  worker_b   bigint not null references public.workers(id) on delete cascade,
  at         timestamptz not null default now(),
  minutes    int not null default 0,
  work_date  date not null default (now() at time zone 'Asia/Baghdad')::date
);
create index if not exists together_events_day_idx on public.together_events (work_date);
-- پشکنینێک کە سێرڤەر داوای دەکات (مۆبایل هەر خولەکێک دەپرسێت)؛ id = ناسنامەی پشکنینەکە لە presence_checks
create table if not exists public.remote_checks (
  id             uuid primary key default gen_random_uuid(),
  worker_id      bigint not null references public.workers(id) on delete cascade,
  event_id       bigint references public.together_events(id) on delete cascade,
  window_minutes int not null default 3,
  created_at     timestamptz not null default now()
);
create index if not exists remote_checks_worker_idx on public.remote_checks (worker_id, created_at desc);

-- 📍 «ئێستا لە کوێیە؟»: ئەدمین/چاودێر داوا دەکات، مۆبایلی کرێکار لە ماوەی خولەکێکدا وەڵام دەداتەوە
create table if not exists public.locate_requests (
  id                bigserial primary key,
  worker_id         bigint not null references public.workers(id) on delete cascade,
  requested_by      uuid default auth.uid(),
  requested_by_name text,
  requested_at      timestamptz not null default now(),
  answered_at       timestamptz,
  lat               double precision,
  lng               double precision,
  accuracy          real
);
create index if not exists locate_requests_worker_idx on public.locate_requests (worker_id, requested_at desc);

-- ── ڕێکخستنی گشتی (سویچەکانی ئەدمین) ─────────────────────────────
create table if not exists public.app_settings (
  key        text primary key,
  value      jsonb not null default '{}',
  updated_at timestamptz not null default now()
);

-- ═══════════════════════════════════════════════════════════════════
-- فەنکشنەکان
-- ═══════════════════════════════════════════════════════════════════

-- ئێستا بە کاتی عێراق
create or replace function public.iraq_now()
returns timestamp
language sql stable
as $$ select now() at time zone 'Asia/Baghdad'; $$;

create or replace function public.is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$ select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin'); $$;

-- سویچەکان: بنەڕەت + ئەوەی ئەدمین گۆڕیویەتی
create or replace function public.features()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'self_attendance',        false,
           'pay_by_days',            true,   -- ڕۆژی کار لە لیستی ئامادەبوونەوە: ئامادە + هەینی/پشوو + مۆڵەت؛ ڕۆژی بێ تۆمار پارەی نییە  -- قۆناغی ٢: کرێکار خۆی دوگمەی کار دادەگرێت (false = قۆناغی ١: تەنها چاودێر)
           'location_tracking',      true,   -- ناردنی شوێن لە کاتی کاردا
           'location_interval',      20,     -- هەر چەند خولەک جارێک
           'checkin_selfie',         true,   -- سێلفی لە کاتی دەستپێکردن
           'random_checks',          true,   -- پشکنینی لەناکاو
           'random_checks_count',    2,      -- چەند جار لە هەر شەفتێکدا
           'random_check_window',    10,     -- چەند خولەک بۆ وەڵامدانەوە
           'absence_deadline',       true,   -- کۆتا کاتی ئامادەنەبوون جێبەجێ بکرێت
           'together_alerts',        true,   -- ئاگاداری «دوو مۆبایل پێکەوە»
           'mismatch_alerts',        true,   -- ئاگاداری «چاودێر و ئەپ یەک ناڵێن»
           'supervisor_requests',    true,   -- چاودێر داوای زیادکردن/لابردن دەنێرێت
           'supervisor_adjustments', true,   -- چاودێر ئیزافی/لێبڕین تۆمار دەکات
           'supervisor_map',         true,   -- چاودێر نەخشە و ئاگادارییەکان دەبینێت
           'worker_sees_money',      true,   -- کرێکار مووچە و پارەی خۆی دەبینێت
           'worker_sees_fines',      true,   -- کرێکار لێبڕین و ئیزافی خۆی دەبینێت
           'signup',                 true,   -- دروستکردنی ئەکاونتی نوێ
           'device_lock',            true,   -- یەک ئەکاونت بۆ یەک مۆبایل (کرێکاران)
           'leave_requests',         true,   -- کرێکار لە ئەپەکەی خۆیەوە داوای مۆڵەت دەکات
           'leave_password',         true,   -- پاسۆرد بۆ جێهێشتنی کار پێش کات
           'face_reference',         true,   -- وێنەی سەرەکی پەسەندکراو پێش دەستپێکردنی کار
           'liveness',               true,   -- پشکنینی زیندوویی لە کاتی سێلفی
           'rest_day_overtime',      false,  -- کارکردن لە هەینی/پشوو = ئیزافی (بنەڕەت: نا، هەینی بەشێکە لە ٣٠ ڕۆژەکە)
           'block_mock_location',    true,   -- ڕێگری لە GPSی ساختە (Fake GPS)
           'stationary_check',       true,   -- مۆبایل ماوەیەک نەجووڵا ← پشکنینی یەکسەر
           'stationary_minutes',     20,     -- چەند خولەک وەستان
           'detailed_tracking',      true,   -- ڕێڕەوی ورد بەسەر کۆڵانەکاندا (تیمەکانی detailed_tracking)
           'detailed_seconds',       45,     -- هەر چەند چرکە جارێک
           'track_keep_days',        30,     -- ڕێڕەوی ورد چەند ڕۆژ هەڵدەگیرێت
           'stop_radius',            15,     -- ⏸ وەستان: لە ناو چەند مەتردا (GPSی مۆبایل ±٥–٢٠ م هەڵەی هەیە)
           'supervisor_tracking',    true,   -- 🛣 دوای ناردنی غیابات، ڕێڕەوی چاودێر تا کۆتایی شەفت تۆمار دەکرێت (قۆناغی ١یش)
           'face_match',             true,   -- 🤖 بەراوردی خۆکاری سێلفی بە وێنەی سەرەکی (لەسەر مۆبایل)
           'face_match_min',         50,     -- لە خوار ئەم نمرەیە ← «⚠️ لەوانەیە کەسێکی تر بێت»
           'selfie_keep_days',       60)     -- سێلفی دوای چەند ڕۆژ خۆکار دەسڕدرێتەوە  -- کارکردن لە هەینی/پشوو = ئیزافی (بنەڕەت: نا، هەینی بەشێکە لە ٣٠ ڕۆژەکە)   -- پشکنینی زیندوویی لە کاتی سێلفی   -- یەک ئەکاونت بۆ یەک مۆبایل (کرێکاران)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
$$;

create or replace function public.feature_on(p_key text)
returns boolean
language sql stable
as $$ select coalesce((public.features()->>p_key)::boolean, false); $$;

-- تەنها ئەدمین؛ تەنها کلیلە ناسراوەکان و جۆری دروست وەردەگیرێن → 'ok' | 'forbidden'
create or replace function public.set_features(p_values jsonb)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_clean jsonb := '{}';
  k text;
  v jsonb;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  for k, v in select * from jsonb_each(coalesce(p_values, '{}')) loop
    if not (public.features() ? k) or jsonb_typeof(v) <> jsonb_typeof(public.features()->k) then
      continue;
    end if;
    if k = 'location_interval' then v := to_jsonb(least(greatest(v::int, 5), 120)); end if;
    if k = 'random_checks_count' then v := to_jsonb(least(greatest(v::int, 1), 5)); end if;
    if k = 'random_check_window' then v := to_jsonb(least(greatest(v::int, 3), 60)); end if;
    if k = 'selfie_keep_days' then v := to_jsonb(least(greatest(v::int, 14), 365)); end if;
    if k = 'stationary_minutes' then v := to_jsonb(least(greatest(v::int, 10), 120)); end if;
    if k = 'detailed_seconds' then v := to_jsonb(least(greatest(v::int, 15), 300)); end if;
    if k = 'track_keep_days' then v := to_jsonb(least(greatest(v::int, 7), 90)); end if;
    if k = 'stop_radius' then v := to_jsonb(least(greatest(v::int, 3), 100)); end if;
    if k = 'face_match_min' then v := to_jsonb(least(greatest(v::int, 20), 95)); end if;
    v_clean := v_clean || jsonb_build_object(k, v);
  end loop;
  insert into public.app_settings (key, value) values ('features', v_clean)
  on conflict (key) do update set value = public.app_settings.value || excluded.value, updated_at = now();
  return 'ok';
end;
$$;

-- ئەدمین، یان چاودێری ئەم تیمە
create or replace function public.can_team(p_team text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1
                   from public.supervisor_teams st
                   join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                  where st.user_id = auth.uid() and st.team = p_team);
$$;

-- تیمی کرێکار لەم شەفتەدا (بێ گواستنەوەی ڕۆژانە): تیمی شەفتەکە، یان تیمی سەرەکی
create or replace function public.shift_team(p_worker bigint, p_shift text)
returns text
language sql stable security definer
set search_path = public
as $$
  select coalesce((select ws.team from public.worker_shifts ws where ws.worker_id = p_worker and ws.shift = p_shift),
                  (select w.team from public.workers w where w.id = p_worker));
$$;

-- بەکارهێنەر دەسەڵاتی هەیە بەسەر ئەم کرێکارەدا؟ (تیمی سەرەکی یان تیمی یەکێک لە شەفتەکانی)
create or replace function public.can_worker(p_worker bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.workers w where w.id = p_worker and public.can_team(w.team))
      or exists (select 1 from public.worker_shifts ws
                  where ws.worker_id = p_worker and ws.team is not null and public.can_team(ws.team));
$$;

create or replace function public.my_name()
returns text
language sql stable security definer
set search_path = public
as $$ select coalesce(name, phone) from public.profiles where id = auth.uid(); $$;

-- کرێکاری بەستراو بەم ئەکاونتە (تەنها بۆ ڕۆڵی worker)
create or replace function public.my_worker_id()
returns bigint
language sql stable security definer
set search_path = public
as $$ select worker_id from public.profiles where id = auth.uid() and role = 'worker'; $$;

-- پرۆفایلی ستافی ئەم ئەکاونتە (کرێکار یان چاودێر) — بۆ بینینی پرۆفایل و بەڵگەنامەکانی خۆی
create or replace function public.my_staff_id()
returns bigint
language sql stable security definer
set search_path = public
as $$ select worker_id from public.profiles where id = auth.uid() and role in ('worker', 'supervisor'); $$;

-- پرۆفایلی بەکارهێنەری ئێستا + تیمەکانی (+ زانیاری کرێکار)
-- 🚦 ئایا ئەم تیمە لە قۆناغی ٢ ـدایە؟ (هەمووان، یان تەنها ئەم تیمە وەک پایلۆت)
create or replace function public.phase2(p_team text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.feature_on('self_attendance')
      or coalesce((select t.self_attendance from public.teams t where t.key = p_team), false);
$$;

create or replace function public.me()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'id', p.id, 'name', p.name, 'phone', p.phone, 'role', p.role,
           'teams', coalesce((select jsonb_agg(t.key order by t.sort)
                                from public.teams t where public.can_team(t.key)), '[]'::jsonb),
           'staff', (select jsonb_build_object('id', w.id, 'name', w.name, 'photo', w.photo, 'job', w.job)
                       from public.workers w where w.id = p.worker_id and p.role in ('worker', 'supervisor')),
           'worker', (select jsonb_build_object(
                               'id', w.id, 'name', w.name, 'team', w.team, 'active', w.active, 'phone', w.phone,
                               'job', w.job, 'photo', w.photo,
                               'face_ref', w.face_ref, 'face_status', w.face_status,
                               -- پشکنینی مۆبایلی وەستاو نییە: شۆفێری کابیسە (چاوەڕێی زبڵدان دەکات) و پاسەوان
                               'no_still_check', (w.job = 'driver' and (w.team = 'compactor' or coalesce(w.title, '') like '%کابیسە%'))
                                                 or coalesce(w.title, '') like '%پاسەوان%',
                               -- ڕێڕەوی ورد: کرێکار و چاودێر لە تیمێکی detailed_tracking (شۆفێر نا)
                               'detailed', public.feature_on('detailed_tracking') and w.job in ('worker', 'supervisor')
                                           and coalesce((select t.detailed_tracking from public.teams t where t.key = w.team), true),
                               'team_name', (select t.name from public.teams t where t.key = w.team),
                               -- 🚦 قۆناغی ٢: خۆی دوگمەی کار دادەگرێت
                               'self_attendance', public.phase2(w.team),
                               'shifts', coalesce((select jsonb_agg(jsonb_build_object(
                                                     'key', s.key, 'name', s.name,
                                                     'start', to_char(h.start_time, 'HH24:MI'),
                                                     'end', to_char(h.end_time, 'HH24:MI')) order by s.sort)
                                                    from public.worker_shifts ws
                                                    join public.shifts s on s.key = ws.shift
                                                    left join public.team_shift_hours h
                                                           on h.team = coalesce(ws.team, w.team) and h.shift = ws.shift
                                                   where ws.worker_id = w.id), '[]'::jsonb))
                        from public.workers w
                       where w.id = p.worker_id and p.role in ('worker', 'supervisor')))
    from public.profiles p where p.id = auth.uid();
$$;

drop function if exists public.my_teams();
create or replace function public.my_teams()
returns table (key text, name text, self_attendance boolean)
language sql stable security definer
set search_path = public
as $$
  select t.key, t.name, public.phase2(t.key) from public.teams t where public.can_team(t.key) order by t.sort, t.key;
$$;

-- تیمی ئەو ڕۆژەی کرێکار: ئەگەر گوازرابێتەوە تیمە نوێیەکە، ئەگەرنا تیمی خۆی
create or replace function public.effective_team(p_worker bigint, p_shift text, p_date date)
returns text
language sql stable security definer
set search_path = public
as $$
  select coalesce(
    (select a.to_team from public.assignments a
      where a.worker_id = p_worker and a.work_date = p_date
        and (a.shift is null or p_shift is null or a.shift = p_shift)
      order by a.created_at desc limit 1),
    public.shift_team(p_worker, p_shift));
$$;

-- ئایا کرێکار لەم ڕۆژە و شەفتەدا مۆڵەتی پەسەندکراوی هەیە؟
create or replace function public.on_leave(p_worker bigint, p_shift text, p_date date)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.leaves l
                  where l.worker_id = p_worker and l.status = 'approved'
                    and p_date between l.from_date and l.to_date
                    and (l.shift is null or l.shift = p_shift));
$$;

-- ── پشووە فەرمییەکان (ئەدمین دیاری دەکات) ──────────────────────────
create table if not exists public.holidays (
  day  date primary key,
  name text not null check (length(btrim(name)) between 2 and 80)
);

-- ڕۆژی پشوو؟ → ناوی پشووەکە، «هەینی»، یان null
--   هەینی و پشوو: نەهاتن ئامادەنەبوون نییە؛ هاتن = ڕۆژێکی ئیزافی.
create or replace function public.rest_day(p_day date)
returns text
language sql stable security definer
set search_path = public
as $$
  select coalesce((select h.name from public.holidays h where h.day = p_day),
                  case when extract(isodow from p_day) = 5 then 'هەینی' end);
$$;

-- ── 💵 نرخی دۆلار بۆ هەر مانگێک (ئەدمین دایدەنێت) ─────────────────
create table if not exists public.exchange_rates (
  month      date primary key check (extract(day from month) = 1),
  usd_iqd    numeric(10, 2) not null check (usd_iqd > 0),
  updated_at timestamptz not null default now()
);

-- نرخی ئەم مانگە؛ ئەگەر دانەنرابێت، دوایین نرخی پێشوو
create or replace function public.usd_rate(p_month date)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select r.usd_iqd from public.exchange_rates r
   where r.month <= date_trunc('month', p_month)::date
   order by r.month desc limit 1;
$$;

-- مووچە بە دینار
create or replace function public.salary_iqd(p_amount numeric, p_currency text, p_month date)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select case when p_currency = 'USD' then round(coalesce(p_amount, 0) * coalesce(public.usd_rate(p_month), 0))
              else coalesce(p_amount, 0) end;
$$;

-- لیستی کرێکارانی تیم + شەفت لەگەڵ تۆماری ڕۆژەکە (بێ مووچە)
-- started_at: کاتی دەستپێکردنی دەوام لە ئەپی کرێکار (ئەگەر هەبێت)
drop function if exists public.roster(text, text, date);
drop function if exists public.roster(text, text, date);
create or replace function public.roster(p_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, phone text, present boolean, started_at timestamptz,
               on_leave boolean, has_phone boolean, ended_early_at timestamptz, end_reason text,
               borrowed_from text, lent_to text, replaces_name text, assignment_id bigint, absent_note text)
language sql stable security definer
set search_path = public
as $$
  with x as (
    select w.*, public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) as eff,
           public.shift_team(w.id, p_shift) as home
      from public.workers w
  )
  select w.id, w.name, w.phone, a.present,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
             and (d.shift = p_shift or d.shift is null)),
         public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)),
         w.has_phone,
         ee.ended_at, ee.end_reason,
         -- جێگرەوە: لە تیمێکی ترەوە هاتووە / ئەمڕۆ لە تیمێکی ترە (ناوی تیم)
         case when w.home <> p_team then (select t.name from public.teams t where t.key = w.home) end,
         case when w.home = p_team and w.eff <> p_team then (select t.name from public.teams t where t.key = w.eff) end,
         asg.replaces_name, asg.id, case when not a.present then a.note end
    from x w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
    left join lateral (
           select g.id, r.name as replaces_name from public.assignments g
             left join public.workers r on r.id = g.replaces_worker
            where g.worker_id = w.id and g.work_date = coalesce(p_date, public.iraq_now()::date)
              and (g.shift is null or g.shift = p_shift)
            order by g.created_at desc limit 1) asg on true
    left join public.attendance a
           on a.worker_id = w.id and a.shift = p_shift
          and a.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select d.ended_at, d.end_reason from public.duty_sessions d
            where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
              and (d.shift = p_shift or d.shift is null) and d.ended_early
            order by d.ended_at desc limit 1) ee on true
   where (w.home = p_team or w.eff = p_team)
     and public.can_team(p_team)
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and (w.active or a.worker_id is not null)
   order by (w.home <> p_team), w.name;
$$;

-- دۆخی ناردنی ئەمڕۆ (کاتی سێرڤەر، نەک مۆبایل)
create or replace function public.day_status(p_team text, p_shift text)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'date',         public.iraq_now()::date,
           'now',          to_char(public.iraq_now(), 'HH24:MI'),
           'deadline',     case when public.feature_on('absence_deadline') then to_char(h.deadline, 'HH24:MI') end,
           'open',         h.deadline is null or public.iraq_now()::time <= h.deadline
                           or not public.feature_on('absence_deadline'),
           'submitted_at', sub.submitted_at,
           'absent_count', sub.absent_count,
           'total_count',  sub.total_count,
           'rest_day',     public.rest_day(public.iraq_now()::date))
    from public.shifts s
    left join public.team_shift_hours h on h.team = p_team and h.shift = s.key
    left join public.submissions sub
           on sub.team = p_team and sub.shift = s.key and sub.work_date = public.iraq_now()::date
   where s.key = p_shift and public.can_team(p_team);
$$;

-- ناردنی ئامادەنەبوون → 'ok' | 'forbidden' | 'closed' | 'invalid' | 'empty'
-- چاودێر: تەنها ئەمڕۆ و پێش deadline (دەتوانێت تا ئەو کاتە دووبارە بینێرێت).
-- ئەدمین: هەر ڕۆژێک و هەر کاتێک.
-- 📍 p_lat/p_lng/p_acc: شوێنی مۆبایلی چاودێر (ئەگەر GPS هەبوو)
drop function if exists public.submit_attendance(text, text, bigint[], date);
create or replace function public.submit_attendance(
  p_team text, p_shift text, p_absent bigint[], p_date date default null,
  p_lat double precision default null, p_lng double precision default null, p_acc real default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_admin    boolean := public.is_admin();
  v_now      timestamp := public.iraq_now();
  v_date     date := coalesce(p_date, public.iraq_now()::date);
  v_deadline time;
  v_total    int;
  v_absent   int;
begin
  if not public.can_team(p_team) then
    return 'forbidden';
  end if;
  if not exists (select 1 from public.shifts s where s.key = p_shift) then
    return 'invalid';
  end if;
  select h.deadline into v_deadline from public.team_shift_hours h where h.team = p_team and h.shift = p_shift;
  if not v_admin then
    if v_date <> v_now::date then
      return 'forbidden';
    end if;
    if v_deadline is not null and v_now::time > v_deadline and public.feature_on('absence_deadline') then
      return 'closed';
    end if;
  end if;

  -- کرێکارانی چالاک، یان ئەوانەی پێشتر بۆ ئەو ڕۆژە تۆمار کراون
  create temporary table if not exists _roster (worker_id bigint primary key) on commit drop;
  truncate _roster;
  insert into _roster
  select w.id
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where public.effective_team(w.id, p_shift, v_date) = p_team   -- جێگرەوەکانیش؛ گوازراوەکان نا
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and not public.on_leave(w.id, p_shift, v_date)       -- مۆڵەتی پەسەندکراو: ئامادەنەبوون نییە
     and (w.active or exists (select 1 from public.attendance a
                               where a.worker_id = w.id and a.shift = p_shift and a.work_date = v_date));

  select count(*) into v_total from _roster;
  if v_total = 0 then
    return 'empty';
  end if;

  insert into public.attendance (worker_id, shift, work_date, team, present)
  select r.worker_id, p_shift, v_date, p_team,
         not (r.worker_id = any (coalesce(p_absent, '{}'::bigint[])))
    from _roster r
  on conflict (worker_id, shift, work_date)
    do update set present = excluded.present, team = excluded.team,
                  marked_at = case when public.attendance.present is distinct from excluded.present
                                   then now() else public.attendance.marked_at end,
                  note = case when excluded.present then null else public.attendance.note end;

  select count(*) into v_absent
    from public.attendance a
   where a.team = p_team and a.shift = p_shift and a.work_date = v_date and not a.present;

  if p_lat is null or p_lng is null or abs(p_lat) > 90 or abs(p_lng) > 180 then
    p_lat := null; p_lng := null; p_acc := null;
  end if;
  insert into public.submissions (team, shift, work_date, submitted_by, submitted_by_name, submitted_at, absent_count, total_count,
                                  lat, lng, accuracy)
  values (p_team, p_shift, v_date, auth.uid(), public.my_name(), now(), v_absent, v_total, p_lat, p_lng, p_acc)
  on conflict (team, shift, work_date)
    do update set submitted_by = excluded.submitted_by, submitted_by_name = excluded.submitted_by_name,
                  submitted_at = excluded.submitted_at,
                  lat = excluded.lat, lng = excluded.lng, accuracy = excluded.accuracy,
                  absent_count = excluded.absent_count, total_count = excluded.total_count;
  -- 🙋 چاودێر کە ئەمڕۆ لیستەکەی ناردووە، خۆی ئامادەیە (شوێنی ناردنەکەش تۆمار کراوە)
  --   تەنها ئەگەر ئەو شەفتەی هەبێت، مۆڵەت نەبێت، و پێشتر تۆمارێکی نەبێت (ئەدمین دەتوانێت بیگۆڕێت)
  if v_date = public.iraq_now()::date and public.my_staff_id() is not null
     and exists (select 1 from public.workers w where w.id = public.my_staff_id() and w.job = 'supervisor' and w.active)
     and exists (select 1 from public.worker_shifts ws where ws.worker_id = public.my_staff_id() and ws.shift = p_shift)
     and not public.on_leave(public.my_staff_id(), p_shift, v_date) then
    insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
    values (public.my_staff_id(), p_shift, v_date, 'supervisors', true, null, now())
    on conflict (worker_id, shift, work_date) do nothing;
  end if;
  return 'ok';
end;
$$;

-- 🚪 کرێکارێک کە ئامادە بوو بەڵام زوو ڕۆیشتەوە ← ئامادەنەبوون بۆ ئەمڕۆ (چاودێر، تەنانەت دوای کۆتا کاتی ناردن)
-- → 'ok' | 'forbidden' | 'invalid' | 'leave' (مۆڵەتی هەیە)
create or replace function public.mark_left_early(p_worker bigint, p_shift text, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_date date := public.iraq_now()::date;
  v_team text;
begin
  if not exists (select 1 from public.worker_shifts ws where ws.worker_id = p_worker and ws.shift = p_shift) then
    return 'invalid';
  end if;
  v_team := public.effective_team(p_worker, p_shift, v_date);
  if v_team is null or not public.can_team(v_team) then
    return 'forbidden';
  end if;
  if public.on_leave(p_worker, p_shift, v_date) then
    return 'leave';
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  values (p_worker, p_shift, v_date, v_team, false,
          left('زوو ڕۆیشتەوە' || coalesce(' — ' || nullif(btrim(p_note), ''), ''), 200), now())
  on conflict (worker_id, shift, work_date)
    do update set present = false, team = excluded.team, note = excluded.note, marked_at = now();
  update public.submissions sb
     set absent_count = (select count(*) from public.attendance a
                          where a.team = sb.team and a.shift = sb.shift and a.work_date = sb.work_date and not a.present)
   where sb.team = v_team and sb.shift = p_shift and sb.work_date = v_date;
  return 'ok';
end;
$$;

-- 🔔 ئاگادارییەکانی کرێکار: ئەو ڕۆژانەی ئامادەنەبوون دراوە یان لێبڕین کراوە (دوایین [p_days] ڕۆژ)
create or replace function public.my_notices(p_days int default 30)
returns table (kind text, work_date date, shift_name text, title text, amount numeric, at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select * from (
    select 'absent'::text, a.work_date, s.name, coalesce(nullif(a.note, ''), 'ئامادەنەبوون'), null::numeric, a.marked_at
      from public.attendance a
      join public.shifts s on s.key = a.shift
     where a.worker_id = public.my_staff_id() and not a.present
       and a.work_date >= public.iraq_now()::date - least(greatest(p_days, 1), 90)
    union all
    select 'fine', j.work_date, s.name, coalesce(f.title, nullif(btrim(j.note), ''), 'لێبڕین')
             || case when f.title is not null and nullif(btrim(j.note), '') is not null then ' — ' || btrim(j.note) else '' end,
           j.amount, j.created_at
      from public.adjustments j
      left join public.fine_reasons f on f.id = j.reason_id
      left join public.shifts s on s.key = j.shift
     where j.worker_id = public.my_staff_id() and j.kind = 'deduction' and j.status = 'approved'
       and public.feature_on('worker_sees_fines')
       and j.work_date >= public.iraq_now()::date - least(greatest(p_days, 1), 90)
  ) x
  order by 6 desc
  limit 100;
$$;

-- 🙋 چاودێر ئامادەبوونی خۆی دەنێرێت (ئەمڕۆ، بۆ شەفتێکی خۆی) → 'ok' | 'forbidden' | 'invalid' | 'leave'
create or replace function public.submit_my_attendance(p_shift text, p_present boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_me   bigint := public.my_staff_id();
  v_date date := public.iraq_now()::date;
begin
  if v_me is null or not exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'supervisor')
     or not exists (select 1 from public.workers w where w.id = v_me and w.job = 'supervisor' and w.active) then
    return 'forbidden';
  end if;
  if p_present is null or not exists (select 1 from public.worker_shifts ws where ws.worker_id = v_me and ws.shift = p_shift) then
    return 'invalid';
  end if;
  if public.on_leave(v_me, p_shift, v_date) then
    return 'leave';
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  values (v_me, p_shift, v_date, 'supervisors', p_present, null, now())
  on conflict (worker_id, shift, work_date)
    do update set present = excluded.present, note = null,
                  marked_at = case when public.attendance.present is distinct from excluded.present
                                   then now() else public.attendance.marked_at end;
  return 'ok';
end;
$$;

-- 📋 دۆخی ئەمڕۆی خۆم بۆ هەر شەفتێک: present | absent | leave | pending (چاودێر هێشتا نەینێردووە)
create or replace function public.my_today()
returns table (shift text, shift_name text, status text, note text)
language sql stable security definer
set search_path = public
as $$
  select ws.shift, s.name,
         case when public.on_leave(w.id, ws.shift, public.iraq_now()::date) then 'leave'
              when a.present then 'present'
              when a.present = false then 'absent'
              else 'pending' end,
         case when a.present = false then a.note end
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id
    join public.shifts s on s.key = ws.shift
    left join public.attendance a
           on a.worker_id = w.id and a.shift = ws.shift and a.work_date = public.iraq_now()::date
   where w.id = public.my_staff_id()
   order by s.sort;
$$;

-- 📞 چاودێرەکانی تیمەکەی خۆم (ناو و ژمارە) بۆ پەیوەندیکردن
create or replace function public.my_supervisors()
returns table (name text, phone text)
language sql stable security definer
set search_path = public
as $$
  select distinct coalesce(sw.name, p.name), coalesce(nullif(p.phone, ''), sw.phone)
    from public.workers w
    join public.supervisor_teams st
      on st.team = w.team
         or st.team = public.effective_team(w.id, null, public.iraq_now()::date)
         or st.team in (select ws.team from public.worker_shifts ws where ws.worker_id = w.id and ws.team is not null)
    join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
    left join public.workers sw on sw.id = p.worker_id
   where w.id = public.my_staff_id()
     and coalesce(nullif(p.phone, ''), sw.phone) is not null;
$$;

-- داواکاری زیادکردنی کرێکار → 'ok' | 'forbidden' | 'invalid'
create or replace function public.request_add_worker(
  p_team text, p_name text, p_phone text, p_shifts jsonb, p_reason text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.can_team(p_team) then
    return 'forbidden';
  end if;
  if not public.is_admin() and not public.feature_on('supervisor_requests') then
    return 'disabled';
  end if;
  if length(btrim(coalesce(p_name, ''))) < 2
     or jsonb_typeof(p_shifts) <> 'array' or jsonb_array_length(p_shifts) = 0
     or exists (select 1 from jsonb_array_elements(p_shifts) e
                 where not exists (select 1 from public.shifts s where s.key = e->>'shift')) then
    return 'invalid';
  end if;
  insert into public.worker_requests (team, kind, name, phone, shifts, reason, requested_by, requested_by_name)
  values (p_team, 'add', btrim(p_name), nullif(btrim(coalesce(p_phone, '')), ''), p_shifts,
          nullif(btrim(coalesce(p_reason, '')), ''), auth.uid(), public.my_name());
  return 'ok';
end;
$$;

-- داواکاری لابردنی کرێکار → 'ok' | 'forbidden' | 'not_found' | 'duplicate'
create or replace function public.request_remove_worker(p_worker_id bigint, p_reason text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_team text;
begin
  select w.team into v_team from public.workers w where w.id = p_worker_id and w.active;
  if not found then
    return 'not_found';
  end if;
  if not public.can_team(v_team) then
    return 'forbidden';
  end if;
  if not public.is_admin() and not public.feature_on('supervisor_requests') then
    return 'disabled';
  end if;
  if exists (select 1 from public.worker_requests r
              where r.worker_id = p_worker_id and r.kind = 'remove' and r.status = 'pending') then
    return 'duplicate';
  end if;
  insert into public.worker_requests (team, kind, worker_id, reason, requested_by, requested_by_name)
  values (v_team, 'remove', p_worker_id, nullif(btrim(coalesce(p_reason, '')), ''), auth.uid(), public.my_name());
  return 'ok';
end;
$$;

-- پەسەندکردن / ڕەتکردنەوەی داواکاری (تەنها ئەدمین)
-- p_shifts: ئەدمین دەتوانێت شەفت و مووچە پێش پەسەندکردن دیاری بکات.
-- → 'ok' | 'forbidden' | 'not_found' | 'already' | 'invalid'
create or replace function public.review_request(
  p_id bigint, p_approve boolean, p_note text default null, p_shifts jsonb default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  r     public.worker_requests%rowtype;
  v_wid bigint;
  v_sh  jsonb;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  select * into r from public.worker_requests where id = p_id for update;
  if not found then
    return 'not_found';
  end if;
  if r.status <> 'pending' then
    return 'already';
  end if;

  if p_approve then
    if r.kind = 'add' then
      v_sh := coalesce(p_shifts, r.shifts);
      if jsonb_typeof(v_sh) <> 'array' or jsonb_array_length(v_sh) = 0 then
        return 'invalid';
      end if;
      insert into public.workers (team, name, phone) values (r.team, r.name, r.phone) returning id into v_wid;
      insert into public.worker_shifts (worker_id, shift, monthly_salary)
      select v_wid, e->>'shift', greatest(coalesce((e->>'salary')::numeric, 0), 0)
        from jsonb_array_elements(v_sh) e
       where exists (select 1 from public.shifts s where s.key = e->>'shift')
      on conflict do nothing;
      update public.worker_requests set worker_id = v_wid, shifts = v_sh where id = r.id;
    else
      update public.workers set active = false, removed_at = now() where id = r.worker_id;
    end if;
  end if;

  update public.worker_requests
     set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = auth.uid(), reviewed_at = now(),
         review_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = r.id;
  return 'ok';
end;
$$;

-- ڕۆڵی بەکارهێنەر (تەنها ئەدمین) → 'ok' | 'forbidden' | 'not_found' | 'invalid' | 'taken'
-- worker: دەبێت p_worker_id بدرێت (هەر کرێکارێک یەک ئەکاونت).
-- 🔑 ئەدمین پاسۆردی بەکارهێنەرێک دەگۆڕێت (کرێکار پاسۆردەکەی بیر چووە؛ ئیمەیڵی ڕاستەقینە نییە بۆ گەڕاندنەوە)
-- → 'ok' | 'forbidden' | 'invalid' (کەمتر لە ٦ پیت) | 'not_found'
create or replace function public.admin_set_password(p_user uuid, p_password text)
returns text
language plpgsql security definer
set search_path = public, extensions, auth
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_password is null or length(p_password) < 6 or length(p_password) > 72 then return 'invalid'; end if;
  update auth.users
     set encrypted_password = extensions.crypt(p_password, extensions.gen_salt('bf')),
         updated_at = now()
   where id = p_user;
  if not found then return 'not_found'; end if;
  if to_regprocedure('public.audit_password(uuid)') is not null then
    execute 'select public.audit_password($1)' using p_user;
  end if;
  return 'ok';
end;
$$;

drop function if exists public.set_user_role(uuid, text, text[]);
create or replace function public.set_user_role(
  p_user uuid, p_role text, p_teams text[] default '{}', p_worker_id bigint default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  if p_role not in ('pending', 'worker', 'supervisor', 'admin') then
    return 'invalid';
  end if;
  if p_user = auth.uid() and p_role <> 'admin' then
    return 'invalid';                 -- ئەدمین خۆی لا نابات
  end if;
  -- worker: پێویستە؛ supervisor: ئارەزوومەندانە (پرۆفایلی ستافی چاودێرەکە)
  if p_role = 'worker' and p_worker_id is null then
    return 'invalid';
  end if;
  if p_role in ('worker', 'supervisor') and p_worker_id is not null then
    if not exists (select 1 from public.workers where id = p_worker_id) then
      return 'invalid';
    end if;
    if exists (select 1 from public.profiles where worker_id = p_worker_id and id <> p_user) then
      return 'taken';
    end if;
  end if;
  update public.profiles
     set role = p_role,
         worker_id = case when p_role in ('worker', 'supervisor') then p_worker_id end
   where id = p_user;
  if not found then
    return 'not_found';
  end if;
  delete from public.supervisor_teams where user_id = p_user;
  if p_role = 'supervisor' then
    insert into public.supervisor_teams (user_id, team)
    select p_user, t from unnest(coalesce(p_teams, '{}')) t
     where exists (select 1 from public.teams where key = t)
    on conflict do nothing;
  end if;
  return 'ok';
end;
$$;

do $$ begin
  create type public.report_type as (
    worker_id bigint, name text, team text, shift text, active boolean,
    monthly_salary numeric, days_present int, days_absent int, days_leave int,
    absence_deduction numeric, deductions numeric, overtime numeric, net numeric);
exception when duplicate_object then null; end $$;
-- ڕۆژانی هەینی/پشوو کە کاری کردووە (ئیزافی) و هەینییەکان کە بە هۆی ئامادەنەبوونی شەممە بوونە ئامادەنەبوون
do $$ begin
  alter type public.report_type add attribute rest_days_worked int;
exception when duplicate_column then null; end $$;
do $$ begin
  alter type public.report_type add attribute saturday_penalty int;
exception when duplicate_column then null; end $$;
-- مووچەی دۆلاری و نرخەکە (بۆ تێبینی لیستی مووچە)
do $$ begin
  alter type public.report_type add attribute salary_usd numeric;
exception when duplicate_column then null; end $$;
do $$ begin
  alter type public.report_type add attribute usd_rate numeric;
exception when duplicate_column then null; end $$;
do $$ begin
  alter type public.report_type add attribute food numeric;
exception when duplicate_column then null; end $$;


-- ڕاپۆرتی مانگانە (ناوخۆیی؛ لە month_report و my_month بەکاردێت). مووچەی ڕۆژێک = مووچەی مانگانە ÷ ٣٠
--   net = مووچە − (ڕۆژانی ئامادەنەبوون × مووچەی ڕۆژێک) − لێبڕینەکان + ئیزافی
-- لێبڕین/ئیزافییەک بێ شەفت دەخرێتە سەر یەکەم شەفتی کرێکارەکە.
create or replace function public.report_rows(p_month date, p_worker bigint default null)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1
  ),
  base as (
    select w.id, w.name, coalesce(ws.team, w.team) as team, ws.shift, w.active,
           public.salary_iqd(ws.monthly_salary, ws.currency, p_month) as monthly_salary,
           case when ws.currency = 'USD' then ws.monthly_salary end as salary_usd,
           w.food_allowance, w.pay_mode,
           row_number() over (partition by w.id order by s.sort, ws.shift) as rn
      from public.workers w
      join public.worker_shifts ws on ws.worker_id = w.id
      join public.shifts s on s.key = ws.shift
  ),
  att as (
    -- ئامادەنەبوونێک کە دواتر مۆڵەتی بۆ پەسەندکرا، ئامادەنەبوون نییە
    select a.worker_id, a.shift, a.work_date, a.present,
           public.rest_day(a.work_date) is not null as rest,
           (not a.present and not public.on_leave(a.worker_id, a.shift, a.work_date)) as missed
      from public.attendance a, m
     where a.work_date >= m.d0 and a.work_date < m.d1
  ),
  rec as (
    select x.worker_id, x.shift,
           count(*) filter (where x.present)::int as p,
           -- ڕۆژانی ئامادە لە ڕۆژی ئاسایی (نەک هەینی/پشوو) — بۆ «ڕۆژی کار لە لیستی ئامادەبوون»
           count(*) filter (where x.present and not x.rest)::int as pw,
           -- نەهاتن لە هەینی/پشوودا ئامادەنەبوون نییە
           count(*) filter (where x.missed and not x.rest)::int as a0,
           -- هاتن لە هەینی/پشوودا = ڕۆژی ئیزافی (تەنها ئەگەر سویچی «ئیزافی هەینی» هەڵکرابێت)
           case when public.feature_on('rest_day_overtime')
                then count(*) filter (where x.present and x.rest) else 0 end::int as ot_days,
           -- ئامادەنەبوونی شەممە: هەینی پێشووتریش ئامادەنەبوونە (ئەگەر لە هەینییەکەدا کاری نەکردبێت)
           count(*) filter (where x.missed and not x.rest and extract(isodow from x.work_date) = 6
                              and not exists (select 1 from public.attendance f
                                               where f.worker_id = x.worker_id and f.shift = x.shift
                                                 and f.work_date = x.work_date - 1 and f.present))::int as sat
      from att x
     group by 1, 2
  ),
  rd as (
    -- ژمارەی هەینی و پشووە فەرمییەکانی ئەم مانگە
    select count(*)::int as n
      from m, generate_series(m.d0, m.d1 - 1, interval '1 day') g(d)
     where public.rest_day(g.d::date) is not null
  ),
  lv as (
    -- ڕۆژانی مۆڵەتی پەسەندکراو لەم مانگەدا (بۆ هەر شەفتێک)؛ nw = تەنها ڕۆژە ئاساییەکان
    select b.id, b.shift, count(distinct g.d)::int as n,
           count(distinct g.d) filter (where public.rest_day(g.d::date) is null)::int as nw
      from base b
      join public.leaves l on l.worker_id = b.id and l.status = 'approved'
                          and (l.shift is null or l.shift = b.shift),
           m,
           generate_series(greatest(l.from_date, m.d0), least(l.to_date, m.d1 - 1), interval '1 day') g(d)
     group by 1, 2
  ),
  adj as (
    select b.id, b.shift,
           coalesce(sum(j.amount) filter (where j.kind = 'deduction'), 0) as ded,
           coalesce(sum(j.amount) filter (where j.kind = 'overtime'), 0)  as ot
      from base b
      join public.adjustments j
        on j.worker_id = b.id
       and (j.shift = b.shift
            or (b.rn = 1 and (j.shift is null
                              or not exists (select 1 from public.worker_shifts x
                                              where x.worker_id = b.id and x.shift = j.shift)))),
           m
     where j.work_date >= m.d0 and j.work_date < m.d1 and j.status = 'approved'
     group by 1, 2
  )
  select b.id, b.name, b.team, b.shift, b.active, b.monthly_salary,
         coalesce(rec.p, 0), c.absent, coalesce(lv.n, 0),
         round(b.monthly_salary / 30.0 * c.absent),
         c.ded,
         c.ot + round(b.monthly_salary / 30.0 * c.rest_ot),
         b.monthly_salary - round(b.monthly_salary / 30.0 * c.absent)
           - c.ded + c.ot + round(b.monthly_salary / 30.0 * c.rest_ot)
           + case when b.rn = 1 then b.food_allowance else 0 end,
         c.rest_ot, c.sat,
         b.salary_usd, case when b.salary_usd is not null then public.usd_rate(p_month) end,
         case when b.rn = 1 then b.food_allowance else 0 end
    from base b
    left join rec on rec.worker_id = b.id and rec.shift = b.shift
    left join adj on adj.id = b.id and adj.shift = b.shift
    left join lv on lv.id = b.id and lv.shift = b.shift
    cross join rd
    -- شێوەی مووچە: جێگیر ← ئامادەنەبوون لێی نابڕدرێت؛ جێگیری تەواو ← لێبڕین و ئیزافیش نا
    -- ڕۆژی کار لە لیستی ئامادەبوونەوە (pay_by_days): ڕۆژی بێ پارە = ٣٠ − (ئامادە + هەینی/پشوو + مۆڵەت)
    cross join lateral (
      select case when b.pay_mode <> 'attendance' then 0
                  when public.feature_on('pay_by_days')
                    then greatest(0, 30 - least(30, coalesce(rec.pw, 0) + rd.n + coalesce(lv.nw, 0)))
                  else coalesce(rec.a0 + rec.sat, 0) end as absent,
             case when b.pay_mode = 'attendance' and not public.feature_on('pay_by_days')
                  then coalesce(rec.sat, 0) else 0 end as sat,
             case when b.pay_mode = 'attendance' then coalesce(rec.ot_days, 0) else 0 end as rest_ot,
             case when b.pay_mode = 'locked' then 0 else coalesce(adj.ded, 0) end as ded,
             case when b.pay_mode = 'locked' then 0 else coalesce(adj.ot, 0) end as ot) c
   where (p_worker is null or b.id = p_worker)
     and (b.active or rec.worker_id is not null or adj.id is not null)
   order by b.team, b.name, b.rn;
$$;

-- ئەدمین: هەموو کرێکاران
create or replace function public.month_report(p_month date)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$ select * from public.report_rows(p_month, null) where public.is_admin(); $$;

-- 💰 لیستی مووچەی مانگانە (هەمان شێوەی لیستی ئێکسڵی کۆمپانیا). تەنها ئەدمین.
--   ڕۆژی کار = ٣٠ − ڕۆژانی ئامادەنەبوون؛ مووچەی ڕۆژانە = مووچەی مانگانە ÷ ٣٠
--   مووچەی وەرگیراو = net ی report_rows (مووچە − ئامادەنەبوون − لێبڕین + ئیزافی)
drop function if exists public.payroll(date);
create or replace function public.payroll_live(p_month date)
returns table (worker_id bigint, name text, job text, title text, foreign_worker boolean, phone text, team text,
               shift text, monthly_salary numeric, days_absent int, days_leave int, work_days int,
               daily numeric, overtime_days numeric, overtime numeric, deductions numeric,
               net numeric, notes text, food numeric, overtime_money numeric, payroll_group text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1
  ),
  r as (select * from public.report_rows(p_month, null) where public.is_admin()),
  first_shift as (
    select distinct on (ws.worker_id) ws.worker_id, ws.shift
      from public.worker_shifts ws join public.shifts s on s.key = ws.shift
     order by ws.worker_id, s.sort, ws.shift
  ),
  adj as (
    -- لێبڕین/ئیزافییەک بێ شەفت (یان شەفتێک کە کرێکار نییەتی) دەچێتە سەر یەکەم شەفت — وەک report_rows
    select j.*, case when exists (select 1 from public.worker_shifts x where x.worker_id = j.worker_id and x.shift = j.shift)
                     then j.shift else f.shift end as eff_shift,
           f2.title as reason
      from public.adjustments j
      join first_shift f on f.worker_id = j.worker_id
      left join public.fine_reasons f2 on f2.id = j.reason_id, m
     where j.work_date >= m.d0 and j.work_date < m.d1 and j.status = 'approved'
  ),
  agg as (
    select a.worker_id, a.eff_shift,
           coalesce(sum(a.days) filter (where a.kind = 'overtime'), 0) as ot_days,
           -- پاداشت: ئیزافی بە پارە (نەک بە ڕۆژ)
           coalesce(sum(a.amount) filter (where a.kind = 'overtime' and a.days is null), 0) as ot_money,
           string_agg(
             case when a.kind = 'overtime'
                  then 'ئیزافی ' || coalesce(trim_scale(a.days)::text || ' ڕۆژ', to_char(a.amount, 'FM999,999,999'))
                  else coalesce(a.reason, 'لێبڕین') || ' ' || to_char(a.amount, 'FM999,999,999') end
             || coalesce(' (' || nullif(btrim(a.note), '') || ')', ''),
             '، ' order by a.work_date, a.id) as txt
      from adj a
     group by 1, 2
  )
  select r.worker_id, r.name, w.job,
         coalesce(nullif(btrim(w.title), ''), case w.job
           when 'driver' then 'شۆفێر'
           -- چاودێر: تیمەکانی کە چاودێرییان دەکات (نەک تیمی «چاودێران»)
           when 'supervisor' then coalesce('چاودێر/' || (select string_agg(t.name, '+' order by t.sort)
                                                            from public.supervisor_teams st
                                                            join public.profiles p on p.id = st.user_id
                                                            join public.teams t on t.key = st.team
                                                           where p.worker_id = w.id), 'چاودێر')
           when 'staff' then 'ستاف'
           else 'ژینگەپارێز' end),
         w.foreign_worker, w.phone, r.team, r.shift, r.monthly_salary,
         r.days_absent, r.days_leave, greatest(0, 30 - r.days_absent),
         round(r.monthly_salary / 30.0), coalesce(agg.ot_days, 0) + r.rest_days_worked, r.overtime, r.deductions, r.net,
         nullif(concat_ws('، ',
           case when r.salary_usd is not null then
             case when r.usd_rate is null then '⚠️ نرخی دۆلار بۆ ئەم مانگە دیاری نەکراوە'
                  else trim_scale(r.salary_usd)::text || '$ × ' ||
                       case when r.usd_rate = trunc(r.usd_rate) then to_char(r.usd_rate, 'FM999,999')
                            else to_char(r.usd_rate, 'FM999,999.0#') end end end,
           case when r.days_absent > 0 then r.days_absent || ' ڕۆژ ئامادەنەبوون' end,
           case when r.saturday_penalty > 0 then r.saturday_penalty || ' هەینی بە هۆی ئامادەنەبوونی شەممە' end,
           case when r.rest_days_worked > 0 then r.rest_days_worked || ' ڕۆژ کار لە هەینی/پشوو' end,
           case when r.days_leave > 0 then r.days_leave || ' ڕۆژ مۆڵەت' end,
           agg.txt), ''),
         r.food, coalesce(agg.ot_money, 0), nullif(btrim(w.payroll_group), '')
    from r
    join public.workers w on w.id = r.worker_id
    join public.shifts s on s.key = r.shift
    left join agg on agg.worker_id = r.worker_id and agg.eff_shift = r.shift
   where r.active or r.days_present + r.days_absent > 0 or r.deductions + r.overtime > 0
   order by case w.job when 'staff' then 0 when 'supervisor' then 0 else 1 end, s.sort, w.name;
$$;

-- ═══════════════════════════════════════════════════════════════════
-- 🔒 داخستنی مانگ: دوای دانی مووچە، ئەدمین مانگەکە دادەخات.
--   • هیچ گۆڕانکارییەک لە ئامادەنەبوون، لێبڕین/ئیزافی، مۆڵەت و گواستنەوەی ئەو مانگەدا ناکرێت
--   • لیستی مووچەکە لە کاتی داخستندا هەڵدەگیرێت و وەک خۆی دەمێنێتەوە
--     (تەنانەت ئەگەر دواتر مووچەی کەسێک بگۆڕدرێت)
--   • ئەدمین دەتوانێت بیکاتەوە (لە تۆماری گۆڕانکارییەکان دەنووسرێت)
-- ═══════════════════════════════════════════════════════════════════
create table if not exists public.closed_months (
  month     date primary key check (month = date_trunc('month', month)::date),
  closed_at timestamptz not null default now(),
  closed_by text,
  payroll   jsonb not null default '[]'
);

create or replace function public.month_closed(p_day date)
returns boolean
language sql stable security definer
set search_path = public
as $$ select exists (select 1 from public.closed_months where month = date_trunc('month', p_day)::date); $$;

-- مانگی داخراو: لیستە هەڵگیراوەکە؛ ئەگەرنا ژمێردنی ئێستا
create or replace function public.payroll(p_month date)
returns table (worker_id bigint, name text, job text, title text, foreign_worker boolean, phone text, team text,
               shift text, monthly_salary numeric, days_absent int, days_leave int, work_days int,
               daily numeric, overtime_days numeric, overtime numeric, deductions numeric,
               net numeric, notes text, food numeric, overtime_money numeric, payroll_group text)
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return;
  end if;
  if public.month_closed(p_month) then
    return query
      select x.worker_id, x.name, x.job, x.title, x.foreign_worker, x.phone, x.team, x.shift, x.monthly_salary, x.days_absent, x.days_leave, x.work_days, x.daily, x.overtime_days, x.overtime, x.deductions, x.net, x.notes, x.food, x.overtime_money, x.payroll_group
        from public.closed_months c,
             rows from (jsonb_to_recordset(c.payroll) as (worker_id bigint, name text, job text, title text, foreign_worker boolean, phone text, team text,
               shift text, monthly_salary numeric, days_absent int, days_leave int, work_days int,
               daily numeric, overtime_days numeric, overtime numeric, deductions numeric,
               net numeric, notes text, food numeric, overtime_money numeric, payroll_group text)) with ordinality as x(worker_id, name, job, title, foreign_worker, phone, team, shift, monthly_salary, days_absent, days_leave, work_days, daily, overtime_days, overtime, deductions, net, notes, food, overtime_money, payroll_group, ord)
       where c.month = date_trunc('month', p_month)::date
       order by x.ord;
    return;
  end if;
  return query select * from public.payroll_live(p_month);
end;
$$;
revoke all on function public.payroll_live(date) from public, anon, authenticated;

-- کرێکار: تەنها خۆی
create or replace function public.my_month(p_month date)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$
  select * from public.report_rows(p_month, public.my_staff_id())
   where public.my_staff_id() is not null and public.feature_on('worker_sees_money');
$$;

-- ── دەوام و شوێن ─────────────────────────────────────────────────

-- ناردنی ڕووداوەکانی ئەپی کرێکار (یەکجار یان بە کۆمەڵ دوای گەڕانەوەی ئینتەرنێت).
-- p_events: [{"id": uuid, "session": uuid, "kind": "start|track|end", "shift": "morning",
--             "at": "2026-11-23T05:02:00Z", "lat": 34.6, "lng": 45.3, "acc": 12}]
-- دووبارە ناردن زیانی نییە (id ی هەر ڕووداوێک یەکجار تۆمار دەکرێت).
-- → ژمارەی ئەو ڕووداوانەی وەرگیران، یان -1 ئەگەر کرێکار نەبێت
-- ── کاتی کار ───────────────────────────────────────────────────────

-- ئایا [p_at] لە کاتی کاری ئەم تیم و شەفتەدایە؟ (کاتی عێراق)
-- یەک کاتژمێر پێش دەستپێک تا ٥ خولەک دوای کۆتایی. شەفتی شەو (کۆتایی < دەستپێک) پشتگیری دەکرێت.
-- ئەگەر کاتی کار دیاری نەکرابێت: false (شوێن نانێردرێت).
create or replace function public.in_work_hours(p_team text, p_shift text, p_at timestamptz)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1
      from public.team_shift_hours h,
           (select (p_at at time zone 'Asia/Baghdad') as l) x,
           generate_series(-1, 0) g(off)
     where h.team = p_team and h.shift = p_shift
       and h.start_time is not null and h.end_time is not null
       and x.l between (x.l::date + g.off + h.start_time) - interval '60 minutes'
                   and (x.l::date + g.off + h.end_time
                        + case when h.end_time <= h.start_time then interval '1 day' else interval '0' end)
                       + interval '5 minutes');
$$;

-- ── کاتی سێرڤەر ────────────────────────────────────────────────────

-- ئەپ کاتی مۆبایلی خۆی دەنێرێت و کاتی ڕاستەقینەی سێرڤەر وەردەگرێتەوە.
-- جیاوازییەکە بۆ ئەدمین تۆمار دەکرێت (کاتی مۆبایل دەستکاری کراوە؟).
create or replace function public.server_clock(p_device_time timestamptz default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  v_now timestamptz := now();
begin
  if p_device_time is not null and auth.uid() is not null then
    update public.profiles
       set clock_skew = round(extract(epoch from p_device_time - v_now))::int,
           clock_checked_at = v_now
     where id = auth.uid();
  end if;
  return jsonb_build_object('now', v_now, 'iraq', to_char(v_now at time zone 'Asia/Baghdad', 'YYYY-MM-DD"T"HH24:MI:SS'));
end;
$$;

-- ── یەک ئەکاونت بۆ یەک مۆبایل ───────────────────────────────────

-- ئایا ئەم مۆبایلە ڕێگەپێدراوە؟ (تەنها بۆ کرێکاران و کاتێک سویچەکە هەڵکرابێت)
create or replace function public.device_ok(p_device text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select coalesce((select p.role <> 'worker' or not public.feature_on('device_lock')
                          or p.device_id is null or p.device_id = p_device
                     from public.profiles p where p.id = auth.uid()), false);
$$;

-- لە کاتی کردنەوەی ئەپ: ئەکاونتەکە بەم مۆبایلەوە دەبەستێتەوە (یەکەم جار)
-- → 'ok' | 'other_device' (ئەکاونتەکە هی مۆبایلێکی ترە)
--   | 'device_taken' (ئەم مۆبایلە هی ئەکاونتێکی ترە) | 'invalid' | 'not_found'
create or replace function public.bind_device(p_device text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_cur  text;
  v_role text;
begin
  select device_id, role into v_cur, v_role from public.profiles where id = auth.uid();
  if not found then
    return 'not_found';
  end if;
  if v_role <> 'worker' or not public.feature_on('device_lock') then
    return 'ok';
  end if;
  if length(coalesce(p_device, '')) < 16 or length(p_device) > 100 then
    return 'invalid';
  end if;
  if v_cur = p_device then
    return 'ok';
  end if;
  if v_cur is not null then
    update public.profiles set device_blocked_at = now() where id = auth.uid();
    return 'other_device';
  end if;
  if exists (select 1 from public.profiles where device_id = p_device and id <> auth.uid()) then
    update public.profiles set device_blocked_at = now() where id = auth.uid();
    return 'device_taken';
  end if;
  update public.profiles set device_id = p_device, device_bound_at = now() where id = auth.uid();
  return 'ok';
end;
$$;

-- ئەدمین: ڕێگە بە مۆبایلی نوێ دەدات (کرێکار مۆبایلەکەی گۆڕیوە) → 'ok' | 'forbidden'
create or replace function public.reset_device(p_user uuid)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  update public.profiles set device_id = null, device_bound_at = null, device_blocked_at = null where id = p_user;
  return 'ok';
end;
$$;

-- 🔋 ڕێژەی باتری لە ڕووداوێکی مۆبایل (bat: ٠–١٠٠)، یان null
create or replace function public.battery_of(e jsonb)
returns smallint
language sql immutable
as $$
  select case when jsonb_typeof(e->'bat') = 'number' and (e->>'bat')::numeric between 0 and 100
              then round((e->>'bat')::numeric)::smallint end;
$$;

-- 🤖 نمرەی ڕووخسار لە ڕووداوێکدا (٠–١٠٠) یان null
create or replace function public.face_of(e jsonb)
returns real
language sql immutable
as $$
  select case when jsonb_typeof(e->'face') = 'number' and (e->>'face')::numeric between 0 and 100
              then round((e->>'face')::numeric, 1)::real end;
$$;

drop function if exists public.post_events(jsonb);
create or replace function public.post_events(p_events jsonb, p_device text default null)
returns int
language plpgsql security definer
set search_path = public
as $$
declare
  -- کرێکار یان چاودێر (پرۆفایلی ستافەکەی)
  v_worker bigint := public.my_staff_id();
  e        jsonb;
  v_at     timestamptz;
  v_n      int := 0;
  v_src    text;
  v_team   text;
  v_shift  text;
  v_exists boolean;
begin
  if v_worker is null then
    return -1;
  end if;
  -- مۆبایلێکی تر: هیچ وەرناگیرێت
  if not public.device_ok(p_device) then
    update public.profiles set device_blocked_at = now() where id = auth.uid();
    return -2;
  end if;
  -- وێنەی سەرەکی هێشتا پەسەند نەکراوە
  if public.feature_on('face_reference')
     and exists (select 1 from public.profiles where id = auth.uid() and role = 'worker')
     and (select face_status from public.workers where id = v_worker) <> 'approved' then
    return -3;
  end if;
  if jsonb_typeof(p_events) <> 'array' then
    return 0;
  end if;
  select team into v_team from public.workers where id = v_worker;
  for e in select * from jsonb_array_elements(p_events) loop
    begin
      -- کات: ئەپ کاتی سێرڤەری بەکارهێناوە (trusted)، یان کاتی مۆبایل (device).
      -- هەرگیز لە داهاتوودا نییە و لە ٣ ڕۆژ کۆنتر نییە.
      v_at := least(greatest((e->>'at')::timestamptz, now() - interval '3 days'), now() + interval '2 minutes');
      v_src := case when coalesce((e->>'trusted')::boolean, false) then 'server' else 'device' end;
      -- تەنها لە کاتی کاردا: لە دەرەوەی کاتی کار هیچ شوێنێک وەرناگیرێت
      select d.shift, true into v_shift, v_exists
        from public.duty_sessions d where d.id = (e->>'session')::uuid and d.worker_id = v_worker;
      if v_exists is null then
        v_shift := (select key from public.shifts where key = e->>'shift');
      end if;
      v_team := public.effective_team(v_worker, v_shift, (v_at at time zone 'Asia/Baghdad')::date);
      if not public.in_work_hours(v_team, v_shift, v_at) then
        if coalesce(v_exists, false) and e->>'kind' = 'end' then
          -- داخستنی دەوام دوای کاتی کار: بەبێ شوێن
          update public.duty_sessions set ended_at = coalesce(ended_at, now()) where id = (e->>'session')::uuid;
          v_n := v_n + 1;
        end if;
        v_exists := null;
        continue;
      end if;
      -- قۆناغی ١: دەوامی نوێ وەرناگیرێت (تەنها چاودێر ئامادەنەبوون دەنێرێت)؛ دەوامێکی کراوە دەتوانێت تەواو ببێت
      --   جگە لە چاودێر (supervisor_tracking): دوای ناردنی غیابات ڕێڕەوەکەی تۆمار دەکرێت
      if not public.phase2(v_team) and not coalesce(v_exists, false)
         and not (public.feature_on('supervisor_tracking')
                  and exists (select 1 from public.workers sw where sw.id = v_worker and sw.job = 'supervisor')) then
        v_exists := null;
        continue;
      end if;
      v_exists := null;
      -- دەوامەکە دروست دەکرێت (ئەگەر «start» هێشتا نەگەیشتبێت، یەکەم ڕووداو دروستی دەکات)
      insert into public.duty_sessions (id, worker_id, shift, work_date, started_at, time_source)
      values ((e->>'session')::uuid, v_worker,
              (select key from public.shifts where key = e->>'shift'),
              (v_at at time zone 'Asia/Baghdad')::date, v_at, v_src)
      on conflict (id) do nothing;
      if not exists (select 1 from public.duty_sessions d
                      where d.id = (e->>'session')::uuid and d.worker_id = v_worker) then
        continue;                     -- دەوامی کەسێکی تر
      end if;
      update public.duty_sessions d
         set photo = coalesce(d.photo,
                              case when e->>'photo' like v_worker::text || '/%' then e->>'photo' end),
             time_source = case when e->>'kind' = 'start' then v_src else d.time_source end,
             mocked = d.mocked or coalesce((e->>'mock')::boolean, false),
             liveness = case when e->>'kind' = 'start' and e ? 'liveness'
                             then (e->>'liveness')::boolean else d.liveness end,
             face_score = case when e->>'kind' = 'start' and public.face_of(e) is not null
                               then public.face_of(e) else d.face_score end,
             start_battery = case when e->>'kind' = 'start' and public.battery_of(e) is not null
                                  then public.battery_of(e) else d.start_battery end,
             started_at = least(d.started_at, v_at),
             ended_at = case when e->>'kind' = 'end' then greatest(coalesce(d.ended_at, v_at), v_at) else d.ended_at end,
             ended_early = case when e->>'kind' = 'end' and e->>'reason' in ('sick', 'personal', 'other')
                                then true else d.ended_early end,
             end_reason = case when e->>'kind' = 'end' and e->>'reason' in ('sick', 'personal', 'other')
                               then e->>'reason' else d.end_reason end,
             end_note = case when e->>'kind' = 'end' and e ? 'note'
                             then left(nullif(btrim(e->>'note'), ''), 300) else d.end_note end
       where d.id = (e->>'session')::uuid;
      -- وەڵامی «ئێستا لە کوێیە؟» ی ئەدمین/چاودێر (شوێنەکەش وەک خاڵێکی ئاسایی تۆمار دەکرێت)
      if e->>'kind' = 'locate' and e ? 'lat' then
        update public.locate_requests r
           set answered_at = v_at, lat = (e->>'lat')::double precision, lng = (e->>'lng')::double precision,
               accuracy = (e->>'acc')::real
         where r.id = (e->>'request')::bigint and r.worker_id = v_worker and r.answered_at is null;
      end if;
      -- لۆکەیشن کوژایەوە / هەڵکرایەوە
      if e->>'kind' in ('gps_off', 'gps_on') then
        insert into public.gps_events (id, session_id, worker_id, kind, at, battery)
        values ((e->>'id')::uuid, (e->>'session')::uuid, v_worker,
                case when e->>'kind' = 'gps_off' then 'off' else 'on' end, v_at, public.battery_of(e))
        on conflict (id) do nothing;
        v_n := v_n + 1;
        continue;
      end if;
      -- پشکنینی لەناکاو: داواکردن (کاتی خۆی) و وەڵام (سێلفی)
      if e->>'kind' = 'check_request' then
        insert into public.presence_checks (id, session_id, worker_id, requested_at, window_minutes, reason, still_minutes)
        values ((e->>'check')::uuid, (e->>'session')::uuid, v_worker, v_at,
                least(greatest(coalesce((e->>'window')::int, 10), 1), 120),
                case when exists (select 1 from public.remote_checks rc
                                   where rc.id = (e->>'check')::uuid and rc.worker_id = v_worker) then 'together'
                     when e->>'reason' = 'stationary' then 'stationary' else 'random' end,
                case when e->>'reason' = 'stationary' then least(greatest(coalesce((e->>'still')::int, 0), 0), 1440) end)
        on conflict (id) do nothing;
        v_n := v_n + 1;
        continue;
      end if;
      if e->>'kind' = 'check_reply' then
        update public.presence_checks c
           set answered_at = coalesce(c.answered_at, v_at),
               photo = coalesce(c.photo, case when e->>'photo' like v_worker::text || '/%' then e->>'photo' end),
               liveness = coalesce(c.liveness, (e->>'liveness')::boolean),
               face_score = coalesce(c.face_score, public.face_of(e))
         where c.id = (e->>'check')::uuid and c.worker_id = v_worker;
      end if;
      if e ? 'lat' and e ? 'lng' and e->>'lat' is not null and e->>'lng' is not null then
        insert into public.locations (id, session_id, worker_id, kind, recorded_at, lat, lng, accuracy, time_source, mocked, battery)
        values ((e->>'id')::uuid, (e->>'session')::uuid, v_worker,
                case when e->>'kind' in ('start', 'end') then e->>'kind'
                     when e->>'kind' = 'check_reply' then 'check' else 'track' end, v_at,
                (e->>'lat')::double precision, (e->>'lng')::double precision, (e->>'acc')::real, v_src,
                coalesce((e->>'mock')::boolean, false), public.battery_of(e))
        on conflict (id) do nothing;
      end if;
      v_n := v_n + 1;
    exception when others then
      raise warning 'post_events: skipped bad event %: %', e, sqlerrm;
    end;
  end loop;
  return v_n;
end;
$$;

-- کرێکارانی تیمێک بۆ ڕۆژێک: کەی دەستی پێکرد، سێلفی، دوایین شوێن، ژمارەی خاڵەکان
drop function if exists public.duty_overview(text, date);
create or replace function public.duty_overview(p_team text, p_date date default null)
returns table (worker_id bigint, name text, started_at timestamptz, ended_at timestamptz,
               points int, last_at timestamptz, last_lat double precision, last_lng double precision,
               photo text, face_ref text, liveness boolean, device_time boolean,
               end_reason text, end_note text, has_phone boolean, on_leave boolean, job text,
               home_team text, mocked int, start_battery int, last_battery int, last_battery_at timestamptz,
               face_score real)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name,
         min(d.started_at), max(d.ended_at),
         (select count(*)::int from public.locations l
           join public.duty_sessions d2 on d2.id = l.session_id
          where l.worker_id = w.id and d2.work_date = coalesce(p_date, public.iraq_now()::date)),
         last.recorded_at, last.lat, last.lng,
         (array_agg(d.photo order by d.started_at) filter (where d.photo is not null))[1],
         w.face_ref,
         (array_agg(d.liveness order by d.started_at) filter (where d.photo is not null))[1],
         -- هیچ کاتێک بە کاتی مۆبایل تۆمار کراوە؟
         coalesce(bool_or(d.time_source = 'device'), false)
           or exists (select 1 from public.locations l2
                       join public.duty_sessions d4 on d4.id = l2.session_id
                      where l2.worker_id = w.id and l2.time_source = 'device'
                        and d4.work_date = coalesce(p_date, public.iraq_now()::date)),
         (array_agg(d.end_reason order by d.ended_at desc) filter (where d.ended_early))[1],
         (array_agg(d.end_note order by d.ended_at desc) filter (where d.ended_early))[1],
         w.has_phone,
         public.on_leave(w.id, null, coalesce(p_date, public.iraq_now()::date))
           or exists (select 1 from public.worker_shifts x
                       where x.worker_id = w.id and public.on_leave(w.id, x.shift, coalesce(p_date, public.iraq_now()::date))),
         w.job,
         -- تیمی خۆی: ئەگەر یەکێک لە شەفتەکانی سەر بەم تیمە بێت، جێگرەوە نییە
         case when exists (select 1 from public.worker_shifts x where x.worker_id = w.id and coalesce(x.team, w.team) = p_team)
              then p_team else w.team end,
         -- چەند خاڵ بە GPSی ساختە نێردراوە
         (select count(*)::int from public.locations l5
           join public.duty_sessions d5 on d5.id = l5.session_id
          where l5.worker_id = w.id and l5.mocked and d5.work_date = coalesce(p_date, public.iraq_now()::date))
           + case when bool_or(d.mocked) then 1 else 0 end,
         -- 🔋 باتری لە دەستپێکردن و دوایین باتری ناردراو
         (array_agg(d.start_battery order by d.started_at) filter (where d.start_battery is not null))[1]::int,
         bat.battery::int, bat.recorded_at,
         -- 🤖 نمرەی بەراوردی سێلفیی دەستپێکردن
         (array_agg(d.face_score order by d.started_at) filter (where d.photo is not null))[1]
    from public.workers w
    left join public.duty_sessions d
           on d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select l.recorded_at, l.lat, l.lng
             from public.locations l
             join public.duty_sessions d3 on d3.id = l.session_id
            where l.worker_id = w.id and d3.work_date = coalesce(p_date, public.iraq_now()::date)
            order by l.recorded_at desc limit 1) last on true
    left join lateral (
           select l.battery, l.recorded_at
             from public.locations l
             join public.duty_sessions d6 on d6.id = l.session_id
            where l.worker_id = w.id and l.battery is not null
              and d6.work_date = coalesce(p_date, public.iraq_now()::date)
            order by l.recorded_at desc limit 1) bat on true
   where (public.effective_team(w.id, null, coalesce(p_date, public.iraq_now()::date)) = p_team
          or exists (select 1 from public.worker_shifts x where x.worker_id = w.id
                       and public.effective_team(w.id, x.shift, coalesce(p_date, public.iraq_now()::date)) = p_team)
          -- چاودێری ئەم تیمە لەسەر نەخشەی تیمەکەشی
          or (w.job = 'supervisor' and exists (select 1 from public.supervisor_teams st
                                                 join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                                                where p.worker_id = w.id and st.team = p_team)))
     and w.active and public.can_team(p_team) and w.job <> 'staff'
     and (public.is_admin() or public.feature_on('supervisor_map'))
   group by w.id, w.name, w.face_ref, w.has_phone, w.job, w.team, last.recorded_at, last.lat, last.lng,
            bat.battery, bat.recorded_at
   order by min(d.started_at) nulls last, w.name;
$$;

-- ── دژی فێڵ ──────────────────────────────────────────────────────

-- دوو مۆبایل پێکەوە: ئەگەر مۆبایلی دوو کرێکار زۆربەی کاتەکە لە یەک شوێن
-- (≤ ٣٠ مەتر، ≤ ١٠ خولەک جیاوازی) بوون، لەوانەیە یەک کەس هەردوو مۆبایلەکەی
-- هەڵگرتبێت. تیمەکانی works_together دەرهێنراون.
create or replace function public.together_report(p_date date default null)
returns table (worker_a bigint, name_a text, team_a text, worker_b bigint, name_b text, team_b text,
               together int, points int)
language sql stable security definer
set search_path = public
as $$
  with pts as (
    select l.worker_id, l.recorded_at, l.lat, l.lng
      from public.locations l
      join public.duty_sessions d on d.id = l.session_id
      join public.workers w on w.id = l.worker_id
      join public.teams t on t.key = public.effective_team(w.id, d.shift, d.work_date)
     where d.work_date = coalesce(p_date, public.iraq_now()::date)
       and not t.works_together
       and w.job in ('worker', 'driver')
       and public.can_worker(w.id)
  ),
  cnt as (select worker_id, count(*) as n from pts group by 1),
  pairs as (
    select a.worker_id as wa, b.worker_id as wb, count(distinct a.recorded_at) as m
      from pts a
      join pts b
        on a.worker_id < b.worker_id
       and abs(extract(epoch from a.recorded_at - b.recorded_at)) <= 600
       and sqrt(power((a.lat - b.lat) * 111320, 2)
                + power((a.lng - b.lng) * 111320 * cos(radians(a.lat)), 2)) <= 30
     group by 1, 2
  )
  select p.wa, wa.name, wa.team, p.wb, wb.name, wb.team, p.m::int, least(ca.n, cb.n)::int
    from pairs p
    join public.workers wa on wa.id = p.wa
    join public.workers wb on wb.id = p.wb
    join cnt ca on ca.worker_id = p.wa
    join cnt cb on cb.worker_id = p.wb
   where p.m >= 3 and p.m >= 0.7 * least(ca.n, cb.n)
     and public.feature_on('together_alerts')
     and (public.is_admin() or public.feature_on('supervisor_map'))
   order by p.m desc;
$$;

-- چاودێر و ئەپ یەک ناڵێن:
--   absent_but_checked_in: چاودێر نووسیویەتی ئامادەنەبوون، بەڵام مۆبایلەکەی دوگمەی داگرتووە
--   present_no_checkin:    چاودێر نووسیویەتی ئامادە، بەڵام دوگمەی دانەگرتووە
-- تەنها بۆ کرێکارانێک کە ئەکاونتی ئەپیان هەیە.
create or replace function public.mismatch_report(p_date date default null)
returns table (worker_id bigint, name text, team text, shift text, kind text, started_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select a.worker_id, w.name, a.team, a.shift,
         case when not a.present then 'absent_but_checked_in' else 'present_no_checkin' end,
         ds.started
    from public.attendance a
    join public.workers w on w.id = a.worker_id
    left join lateral (
           select min(d.started_at) as started from public.duty_sessions d
            where d.worker_id = a.worker_id and d.work_date = a.work_date
              and (d.shift = a.shift or d.shift is null)) ds on true
   where a.work_date = coalesce(p_date, public.iraq_now()::date)
     and public.can_team(a.team)
     and ((not a.present and ds.started is not null) or (a.present and ds.started is null))
     and exists (select 1 from public.profiles p where p.worker_id = a.worker_id and p.role = 'worker')
     and w.has_phone
     and not public.on_leave(a.worker_id, a.shift, a.work_date)
     and public.feature_on('mismatch_alerts')
     and (public.is_admin() or public.feature_on('supervisor_map'))
   order by 5, w.name;
$$;

-- پشکنینە لەناکاوەکانی ڕۆژێک
--   status: answered (لە کاتی خۆیدا)، late (درەنگ)، missed (وەڵام نەدراوە)، waiting (هێشتا کاتی ماوە)
drop function if exists public.checks_report(date);
create or replace function public.checks_report(p_date date default null)
returns table (id uuid, worker_id bigint, name text, team text, requested_at timestamptz,
               answered_at timestamptz, window_minutes int, photo text, status text,
               face_ref text, liveness boolean, reason text, still_minutes int, face_score real)
language sql stable security definer
set search_path = public
as $$
  select c.id, w.id, w.name, w.team, c.requested_at, c.answered_at, c.window_minutes, c.photo,
         case when c.answered_at is not null
                then case when c.answered_at <= c.requested_at + make_interval(mins => c.window_minutes)
                          then 'answered' else 'late' end
              when now() > c.requested_at + make_interval(mins => c.window_minutes) then 'missed'
              else 'waiting' end,
         w.face_ref, c.liveness, c.reason, c.still_minutes, c.face_score
    from public.presence_checks c
    join public.duty_sessions d on d.id = c.session_id
    join public.workers w on w.id = c.worker_id
   where d.work_date = coalesce(p_date, public.iraq_now()::date)
     and public.can_worker(w.id)
     and (public.is_admin() or public.feature_on('supervisor_map'))
   order by c.requested_at;
$$;

-- ── ڕۆژژمێری مانگانەی کرێکارێک ──────────────────────────────────────
-- بۆ هەر ڕۆژێکی مانگ و هەر شەفتێکی کرێکارەکە:
--   status: present | absent | leave | none (هیچ تۆمارێک نییە)
-- ئەدمین، چاودێری تیمەکە، یان خودی کرێکارەکە.
create or replace function public.worker_month(p_worker bigint, p_month date)
returns table (day date, shift text, status text, started_at timestamptz, ended_early boolean, end_reason text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month' - interval '1 day')::date as d1
  ),
  w as (
    select x.id from public.workers x
     where x.id = p_worker and (public.can_team(x.team) or x.id = public.my_staff_id())
  )
  select g.d::date, ws.shift,
         case when public.on_leave(w.id, ws.shift, g.d::date) then 'leave'
              when a.present then 'present'
              when a.present = false then 'absent'
              else 'none' end,
         ds.started, coalesce(ds.early, false), ds.reason
    from w
    join public.worker_shifts ws on ws.worker_id = w.id
    cross join m
    cross join generate_series(m.d0, m.d1, interval '1 day') g(d)
    left join public.attendance a
           on a.worker_id = w.id and a.shift = ws.shift and a.work_date = g.d::date
    left join lateral (
           select min(d.started_at) as started, bool_or(d.ended_early) as early,
                  (array_agg(d.end_reason) filter (where d.ended_early))[1] as reason
             from public.duty_sessions d
            where d.worker_id = w.id and d.work_date = g.d::date and (d.shift = ws.shift or d.shift is null)) ds on true
   order by 1, 2;
$$;

-- خشتەی ئامادەنەبوونی هەموو کرێکاران بۆ مانگێک (بۆ PDF): هەر ڕیزێک کرێکار × شەفت،
--   codes: یەک پیت بۆ هەر ڕۆژێک — P ئامادە، A ئامادەنەبوون، L مۆڵەت، - تۆمار نییە
--   early: ئەو ڕۆژانەی زوو ڕۆیشتووە
-- یەک ڕیز بۆ هەر کرێکارێک، بۆیە ٢٠٠ کرێکار تەنها ٢٠٠ ڕیزە.
-- p_supervisors: چاودێرانیش (بۆ لیستی ئامادەبوونی Excel) — ڕۆژێک P ە ئەگەر دوگمەی کاری داگرتبێت
drop function if exists public.month_grid(date, text);
create or replace function public.month_grid(p_month date, p_team text default null, p_supervisors boolean default false)
returns table (worker_id bigint, name text, team text, shift text, codes text, early int[], job text, title text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month' - interval '1 day')::date as d1
  ),
  ws as (
    select w.id, w.name, coalesce(x.team, w.team) as team, x.shift, s.sort, w.job, w.title
      from public.workers w
      join public.worker_shifts x on x.worker_id = w.id
      join public.shifts s on s.key = x.shift
      cross join m
     where (w.job in ('worker', 'driver') or (w.job = 'supervisor' and coalesce(x.team, w.team) = 'supervisors'))
       and public.can_team(coalesce(x.team, w.team))
       and (p_team is null or coalesce(x.team, w.team) = p_team)
       and (w.active or exists (select 1 from public.attendance a
                                 where a.worker_id = w.id and a.work_date between m.d0 and m.d1))
    union all
    -- p_supervisors: چاودێری هەر تیمێک لە سەرەوەی لیستی ئەو تیمە (بۆ Excel)
    select distinct on (w.id, st.team) w.id, w.name, st.team, x.shift, s.sort, w.job, w.title
      from public.supervisor_teams st
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
      join public.workers w on w.id = p.worker_id and w.active
      join public.worker_shifts x on x.worker_id = w.id
      join public.shifts s on s.key = x.shift
     where p_supervisors and st.team <> 'supervisors'
       and public.can_team(st.team)
       and (p_team is null or st.team = p_team)
     order by 1, 3, 5
  )
  select ws.id, ws.name, ws.team, ws.shift,
         string_agg(case when public.on_leave(ws.id, ws.shift, g.d::date) then 'L'
                         when a.present then 'P'
                         when a.present = false then 'A'
                         -- چاودێرێک کە ئەدمین هێشتا ئامادەنەبوونی بۆ نەناردووە: دوگمەی کاری داگرتووە؟
                         when ws.job = 'supervisor' and exists (select 1 from public.duty_sessions d
                                              where d.worker_id = ws.id and d.work_date = g.d::date) then 'P'
                         else '-' end, '' order by g.d),
         coalesce(array_remove(array_agg(
           case when exists (select 1 from public.duty_sessions d
                              where d.worker_id = ws.id and d.work_date = g.d::date and d.ended_early
                                and (d.shift = ws.shift or d.shift is null))
                then extract(day from g.d)::int end order by g.d), null), '{}'),
         ws.job, ws.title
    from ws
    cross join m
    cross join generate_series(m.d0, m.d1, interval '1 day') g(d)
    left join public.attendance a
           on a.worker_id = ws.id and a.shift = ws.shift and a.work_date = g.d::date
   group by ws.id, ws.name, ws.team, ws.shift, ws.sort, ws.job, ws.title
   order by ws.team, ws.name, ws.sort;
$$;

-- ── گواستنەوەی کاتی (جێگرەوە) ──────────────────────────────────────

-- کرێکارانی تیمەکانی تر کە دەتوانن ئەو ڕۆژە جێگرەوە بن (مۆڵەتیان نییە، گوازراونەتەوە نین)
drop function if exists public.available_workers(text, text, date);
create or replace function public.available_workers(p_to_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, team text, has_phone boolean, started_at timestamptz, team_name text)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, coalesce(ws.team, w.team), w.has_phone,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)),
         (select t.name from public.teams t where t.key = coalesce(ws.team, w.team))
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where w.active and w.job in ('worker', 'driver')
     and coalesce(ws.team, w.team) <> p_to_team
     and (public.is_admin() or public.can_team(p_to_team))
     and not public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date))
     and public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) = coalesce(ws.team, w.team)
   order by 3, w.name;
$$;

-- ناوی هەموو تیمەکان (بۆ هەڵبژاردنی تیم لە گواستنەوەدا؛ نهێنی نییە)
create or replace function public.all_teams()
returns table (key text, name text)
language sql stable security definer
set search_path = public
as $$ select t.key, t.name from public.teams t where auth.uid() is not null and t.key <> 'supervisors' order by t.sort, t.key; $$;

-- گواستنەوەی کرێکارێک بۆ تیمێکی تر بۆ ڕۆژێک
-- ئەدمین، چاودێری تیمی خۆی (قەرزدەر)، یان چاودێری تیمە نوێیەکە (وەرگر).
-- → 'ok' | 'forbidden' | 'invalid' | 'same_team' | 'on_leave'
create or replace function public.assign_worker(
  p_worker bigint, p_to_team text, p_date date, p_shift text default null,
  p_replaces bigint default null, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_team text;
begin
  select team into v_team from public.workers where id = p_worker and active;
  if not found or p_to_team = 'supervisors' or not exists (select 1 from public.teams where key = p_to_team)
     or (p_shift is not null and not exists (select 1 from public.shifts where key = p_shift)) then
    return 'invalid';
  end if;
  if v_team = p_to_team then
    return 'same_team';
  end if;
  if not (public.is_admin() or public.can_team(v_team) or public.can_team(p_to_team)) then
    return 'forbidden';
  end if;
  -- چاودێر: تەنها ئەمڕۆ و سبەی
  if not public.is_admin() and (p_date < public.iraq_now()::date or p_date > public.iraq_now()::date + 1) then
    return 'invalid';
  end if;
  if public.on_leave(p_worker, p_shift, p_date) then
    return 'on_leave';
  end if;
  delete from public.assignments
   where worker_id = p_worker and work_date = p_date
     and (shift is null or p_shift is null or shift = p_shift);
  insert into public.assignments (worker_id, from_team, to_team, work_date, shift, replaces_worker, note,
                                  created_by, created_by_name)
  values (p_worker, v_team, p_to_team, p_date, p_shift, p_replaces, nullif(btrim(coalesce(p_note, '')), ''),
          auth.uid(), public.my_name());
  return 'ok';
end;
$$;

create or replace function public.cancel_assignment(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  delete from public.assignments a
   where a.id = p_id
     and (public.is_admin() or public.can_team(a.from_team) or public.can_team(a.to_team));
  return case when found then 'ok' else 'forbidden' end;
end;
$$;

-- ── مۆڵەت ─────────────────────────────────────────────────────────

-- داواکردنی مۆڵەت: کرێکار بۆ خۆی ([p_worker] = null)، چاودێر بۆ کرێکارانی تیمەکەی،
-- ئەدمین بۆ هەر کەسێک (ڕاستەوخۆ پەسەندکراو).
-- → 'ok' | 'forbidden' | 'disabled' | 'invalid' | 'overlap'
create or replace function public.request_leave(
  p_worker bigint, p_from date, p_to date, p_kind text, p_note text default null, p_shift text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_worker bigint := coalesce(p_worker, public.my_staff_id());
  v_team   text;
  v_admin  boolean := public.is_admin();
begin
  if v_worker is null then
    return 'forbidden';
  end if;
  select team into v_team from public.workers where id = v_worker;
  if not found then
    return 'invalid';
  end if;
  -- کرێکار: تەنها بۆ خۆی؛ چاودێر/ئەدمین: بۆ تیمەکەی
  if not (v_worker = public.my_staff_id() or public.can_team(v_team)) then
    return 'forbidden';
  end if;
  if not v_admin and v_worker = public.my_worker_id() and not public.feature_on('leave_requests') then
    return 'disabled';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 90
     or p_kind not in ('sick', 'annual', 'personal', 'other')
     or (p_shift is not null and not exists (select 1 from public.shifts where key = p_shift))
     or (not v_admin and p_from < public.iraq_now()::date - 7) then
    return 'invalid';
  end if;
  if exists (select 1 from public.leaves l
              where l.worker_id = v_worker and l.status in ('pending', 'approved')
                and l.from_date <= p_to and l.to_date >= p_from
                and (l.shift is null or p_shift is null or l.shift = p_shift)) then
    return 'overlap';
  end if;
  insert into public.leaves (worker_id, from_date, to_date, shift, kind, note, status,
                             requested_by, requested_by_name, reviewed_by, reviewed_at)
  values (v_worker, p_from, p_to, p_shift, p_kind, nullif(btrim(coalesce(p_note, '')), ''),
          case when v_admin then 'approved' else 'pending' end,
          auth.uid(), public.my_name(),
          case when v_admin then public.my_name() end, case when v_admin then now() end);
  return 'ok';
end;
$$;

-- ئەدمین: پەسەندکردن یان ڕەتکردنەوە → 'ok' | 'forbidden' | 'not_found' | 'already'
create or replace function public.review_leave(p_id bigint, p_approve boolean, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  if not exists (select 1 from public.leaves where id = p_id) then
    return 'not_found';
  end if;
  update public.leaves
     set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = public.my_name(), reviewed_at = now(),
         review_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id and status = 'pending';
  return case when found then 'ok' else 'already' end;
end;
$$;

-- هەڵوەشاندنەوە: داواکار (ئەگەر هێشتا چاوەڕوان بێت) یان ئەدمین → 'ok' | 'forbidden'
create or replace function public.cancel_leave(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  update public.leaves set status = 'cancelled'
   where id = p_id
     and (public.is_admin() or (requested_by = auth.uid() and status = 'pending'));
  return case when found then 'ok' else 'forbidden' end;
end;
$$;

-- ── وێنەی سەرەکی ──────────────────────────────────────────────────

-- کرێکار وێنەی سەرەکیی خۆی دەنێرێت (دوای بارکردن بۆ worker_docs/<id>/face_*.jpg)
-- → 'ok' | 'forbidden' | 'invalid'
create or replace function public.submit_face_ref(p_path text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  -- کرێکار یان چاودێر (چاودێریش وەک کرێکار دەست بە کار دەکات)
  v_worker bigint := public.my_staff_id();
begin
  if v_worker is null then
    return 'forbidden';
  end if;
  if p_path is null or p_path not like v_worker::text || '/face\_%' then
    return 'invalid';
  end if;
  if (select face_status from public.workers where id = v_worker) = 'approved' then
    return 'forbidden';               -- پەسەندکراو تەنها ئەدمین دەیگۆڕێت
  end if;
  update public.workers
     set face_ref = p_path, face_status = 'pending', face_submitted_at = now(),
         face_reviewed_at = null, face_reviewed_by = null
   where id = v_worker;
  return 'ok';
end;
$$;

-- ئەدمین یان چاودێری تیمەکە: پەسەندکردن/ڕەتکردنەوە → 'ok' | 'forbidden' | 'not_found'
-- ڕەتکردنەوە = کرێکار دەبێت دووبارە وێنە بگرێت. ئەدمین دەتوانێت دواتریش بیگەڕێنێتەوە بۆ 'none'.
create or replace function public.review_face_ref(p_worker bigint, p_approve boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_team text;
begin
  select team into v_team from public.workers where id = p_worker;
  if not found then
    return 'not_found';
  end if;
  if not public.can_team(v_team) then
    return 'forbidden';
  end if;
  update public.workers
     set face_status = case when p_approve then 'approved' else 'rejected' end,
         face_reviewed_at = now(), face_reviewed_by = public.my_name()
   where id = p_worker and face_ref is not null;
  return case when found then 'ok' else 'not_found' end;
end;
$$;

-- ئەدمین: داوا لە کرێکار دەکات وێنەی سەرەکی نوێ بگرێت
create or replace function public.reset_face_ref(p_worker bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  update public.workers set face_status = 'none', face_reviewed_at = null, face_reviewed_by = null
   where id = p_worker;
  return 'ok';
end;
$$;

-- وێنە سەرەکییەکانی چاوەڕێی پەسەندکردن
create or replace function public.pending_faces()
returns table (worker_id bigint, name text, team text, face_ref text, photo text, submitted_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.team, w.face_ref, w.photo, w.face_submitted_at
    from public.workers w
   where w.face_status = 'pending' and w.active and public.can_worker(w.id)
   order by w.face_submitted_at;
$$;

-- هەموو ئەوانەی وێنەی سەرەکییان ناردووە (هەر دۆخێک)، نوێترین سەرەتا
create or replace function public.all_faces()
returns table (worker_id bigint, name text, team text, face_ref text, photo text, submitted_at timestamptz,
               status text, reviewed_by text, reviewed_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.team, w.face_ref, w.photo, w.face_submitted_at,
         w.face_status, w.face_reviewed_by, w.face_reviewed_at
    from public.workers w
   where w.face_ref is not null and w.active and public.can_worker(w.id)
   order by w.face_submitted_at desc nulls last;
$$;

-- «ئەمە ئەو نییە» → 'ok' | 'forbidden'
create or replace function public.flag_face(p_worker bigint, p_photo text, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.workers w where w.id = p_worker and public.can_worker(w.id)) then
    return 'forbidden';
  end if;
  insert into public.face_flags (worker_id, photo, note, flagged_by)
  values (p_worker, p_photo, nullif(btrim(coalesce(p_note, '')), ''), public.my_name());
  return 'ok';
end;
$$;

create or replace function public.face_flags_report(p_date date default null)
returns table (worker_id bigint, name text, team text, photo text, note text, flagged_by text, created_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select f.worker_id, w.name, w.team, f.photo, f.note, f.flagged_by, f.created_at
    from public.face_flags f
    join public.workers w on w.id = f.worker_id
   where f.work_date = coalesce(p_date, public.iraq_now()::date) and public.can_worker(w.id)
   order by f.created_at;
$$;

-- ڕێڕەوی کرێکارێک لە ڕۆژێکدا (بۆ نەخشە)
create or replace function public.worker_track(p_worker bigint, p_date date default null)
returns table (recorded_at timestamptz, received_at timestamptz, kind text,
               lat double precision, lng double precision, accuracy real)
language sql stable security definer
set search_path = public
as $$
  select x.* from (
    select l.recorded_at, l.received_at, l.kind, l.lat, l.lng, l.accuracy
      from public.locations l
      join public.duty_sessions d on d.id = l.session_id
     where l.worker_id = p_worker
       and d.work_date = coalesce(p_date, public.iraq_now()::date)
    union all
    -- ڕێڕەوی ورد (بەسەر کۆڵانەکاندا)
    select tp.at, tp.at, 'trail', tp.lat::double precision, tp.lng::double precision, tp.acc
      from public.track_points tp
      join public.duty_sessions d on d.id = tp.session_id
     where tp.worker_id = p_worker
       and d.work_date = coalesce(p_date, public.iraq_now()::date)
  ) x
  join public.workers w on w.id = p_worker
   where (public.can_worker(w.id) and (public.is_admin() or public.feature_on('supervisor_map')))
      or p_worker = public.my_staff_id()
   order by x.recorded_at;
$$;

-- فەنکشنەکان تەنها بۆ بەکارهێنەری چووەژوورەوە
do $$
declare f text;
begin
  foreach f in array array[
    'iraq_now()', 'is_admin()', 'can_team(text)', 'can_worker(bigint)', 'shift_team(bigint, text)', 'my_name()', 'me()', 'my_teams()',
    'roster(text, text, date)', 'day_status(text, text)',
    'submit_attendance(text, text, bigint[], date, double precision, double precision, real)', 'mark_left_early(bigint, text, text)', 'my_notices(int)', 'my_today()', 'my_supervisors()', 'submit_my_attendance(text, boolean)',
    'request_add_worker(text, text, text, jsonb, text)', 'request_remove_worker(bigint, text)',
    'review_request(bigint, boolean, text, jsonb)', 'set_user_role(uuid, text, text[], bigint)',
    'month_report(date)', 'my_worker_id()', 'my_month(date)', 'post_events(jsonb, text)',
    'device_ok(text)', 'bind_device(text)', 'reset_device(uuid)', 'my_staff_id()',
    'submit_face_ref(text)', 'review_face_ref(bigint, boolean)', 'reset_face_ref(bigint)', 'pending_faces()', 'all_faces()',
    'flag_face(bigint, text, text)', 'face_flags_report(date)', 'server_clock(timestamptz)',
    'in_work_hours(text, text, timestamptz)', 'on_leave(bigint, text, date)', 'worker_month(bigint, date)', 'month_grid(date, text, boolean)',
    'effective_team(bigint, text, date)', 'available_workers(text, text, date)',
    'assign_worker(bigint, text, date, text, bigint, text)', 'cancel_assignment(bigint)', 'all_teams()',
    'payroll(date)', 'rest_day(date)', 'usd_rate(date)', 'salary_iqd(numeric, text, date)', 'admin_set_password(uuid, text)',
    'request_leave(bigint, date, date, text, text, text)', 'review_leave(bigint, boolean, text)', 'cancel_leave(bigint)',
    'duty_overview(text, date)', 'worker_track(bigint, date)',
    'together_report(date)', 'mismatch_report(date)', 'checks_report(date)',
    'feature_on(text)', 'set_features(jsonb)']
  loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.report_rows(date, bigint) from public, anon, authenticated;
-- سویچەکان نهێنی نین؛ شاشەی چوونەژوورەوەش پێویستی پێیانە (signup)
grant execute on function public.features() to anon, authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- RLS
-- ═══════════════════════════════════════════════════════════════════
alter table public.teams            enable row level security;
alter table public.shifts           enable row level security;
alter table public.profiles         enable row level security;
alter table public.supervisor_teams enable row level security;
alter table public.workers          enable row level security;
alter table public.worker_shifts    enable row level security;
alter table public.worker_requests  enable row level security;
alter table public.submissions      enable row level security;
alter table public.attendance       enable row level security;
alter table public.adjustments      enable row level security;
alter table public.duty_sessions    enable row level security;
alter table public.team_shift_hours enable row level security;
alter table public.presence_checks  enable row level security;
alter table public.app_settings     enable row level security;
alter table public.worker_private   enable row level security;
alter table public.worker_documents enable row level security;
alter table public.face_flags       enable row level security;
alter table public.leaves           enable row level security;
alter table public.fine_reasons     enable row level security;
alter table public.holidays         enable row level security;
alter table public.exchange_rates   enable row level security;
alter table public.assignments      enable row level security;
alter table public.locations        enable row level security;

drop policy if exists read_team   on public.teams;
drop policy if exists admin_write on public.teams;
create policy read_team   on public.teams for select using (public.can_team(key));
create policy admin_write on public.teams for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists read_all    on public.team_shift_hours;
drop policy if exists admin_write on public.team_shift_hours;
create policy read_all    on public.team_shift_hours for select using (auth.uid() is not null);
create policy admin_write on public.team_shift_hours for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists read_all    on public.shifts;
drop policy if exists admin_write on public.shifts;
create policy read_all    on public.shifts for select using (auth.uid() is not null);
create policy admin_write on public.shifts for all using (public.is_admin()) with check (public.is_admin());

-- هەر کەس پرۆفایلی خۆی؛ ئەدمین هەموو. ڕۆڵ تەنها لە set_user_role دەگۆڕێت.
drop policy if exists read_own   on public.profiles;
drop policy if exists update_own on public.profiles;
create policy read_own on public.profiles for select using (id = auth.uid() or public.is_admin());

drop policy if exists read_own on public.supervisor_teams;
create policy read_own on public.supervisor_teams for select using (user_id = auth.uid() or public.is_admin());

drop policy if exists read_team   on public.workers;
drop policy if exists admin_write on public.workers;
create policy read_team   on public.workers for select using (public.can_worker(id) or id = public.my_staff_id());
create policy admin_write on public.workers for all using (public.is_admin()) with check (public.is_admin());

-- مووچە: تەنها ئەدمین (چاودێر لیستەکە لە roster() وەردەگرێت)
drop policy if exists admin_all on public.worker_shifts;
drop policy if exists read_own  on public.worker_shifts;
create policy admin_all on public.worker_shifts for all using (public.is_admin()) with check (public.is_admin());
create policy read_own  on public.worker_shifts for select using (worker_id = public.my_staff_id());

drop policy if exists read_team   on public.worker_requests;
drop policy if exists admin_write on public.worker_requests;
create policy read_team   on public.worker_requests for select using (public.can_team(team));
create policy admin_write on public.worker_requests for all using (public.is_admin()) with check (public.is_admin());

drop policy if exists read_team   on public.submissions;
drop policy if exists admin_write on public.submissions;
create policy read_team   on public.submissions for select using (public.can_team(team));
create policy admin_write on public.submissions for all using (public.is_admin()) with check (public.is_admin());

-- ناردن تەنها لە ڕێگەی submit_attendance() (کە کاتەکە دەپشکنێت)
drop policy if exists read_team   on public.attendance;
drop policy if exists admin_write on public.attendance;
create policy read_team   on public.attendance for select using (public.can_team(team) or worker_id = public.my_staff_id());
create policy admin_write on public.attendance for all using (public.is_admin()) with check (public.is_admin());

-- لێبڕین و ئیزافی: چاودێر بۆ کرێکارانی تیمی خۆی تۆماری دەکات؛ ئەدمین هەمووی
drop policy if exists read_team    on public.adjustments;
drop policy if exists team_insert  on public.adjustments;
drop policy if exists admin_change on public.adjustments;
drop policy if exists admin_delete on public.adjustments;
create policy read_team on public.adjustments for select
  using ((worker_id = public.my_staff_id() and public.feature_on('worker_sees_fines'))
         or public.can_worker(worker_id));
create policy team_insert on public.adjustments for insert
  with check (public.can_worker(worker_id)
              and created_by = auth.uid()
              and (public.is_admin() or public.feature_on('supervisor_adjustments'))
              -- چاودێر: لێبڕین تەنها بە هۆکارێکی لیستەکە و هەمان بڕ، یان «هۆکاری تر» بە ڕوونکردنەوە
              and (public.is_admin() or kind <> 'deduction'
                   or (reason_id is not null
                       and amount = (select f.amount from public.fine_reasons f where f.id = reason_id and f.active))
                   or (reason_id is null and length(btrim(coalesce(note, ''))) >= 3)));
create policy admin_change on public.adjustments for update using (public.is_admin()) with check (public.is_admin());
create policy admin_delete on public.adjustments for delete using (public.is_admin());

-- دەوام و شوێن: کرێکار هی خۆی، چاودێر هی تیمەکەی، ئەدمین هەمووی. نووسین تەنها لە post_events()
drop policy if exists read_team on public.duty_sessions;
drop policy if exists read_team on public.locations;
create policy read_team on public.duty_sessions for select
  using (worker_id = public.my_staff_id()
         or public.can_worker(worker_id));
create policy read_team on public.locations for select
  using (worker_id = public.my_staff_id()
         or public.can_worker(worker_id));

drop policy if exists read_team on public.presence_checks;
create policy read_team on public.presence_checks for select
  using (worker_id = public.my_staff_id()
         or public.can_worker(worker_id));
-- app_settings: تەنها لە ڕێگەی features() و set_features(); هیچ دەستڕاگەیشتنێکی ڕاستەوخۆ نییە

-- گواستنەوەکان: هەردوو تیمەکە دەیبینن؛ نووسین تەنها لە assign_worker()/cancel_assignment()
drop policy if exists read_team on public.assignments;
create policy read_team on public.assignments for select
  using (public.can_team(from_team) or public.can_team(to_team) or worker_id = public.my_staff_id());

-- هۆکارەکانی لێبڕین: هەموو دەیبینن، تەنها ئەدمین دەیگۆڕێت
drop policy if exists read_all    on public.fine_reasons;
drop policy if exists admin_write on public.fine_reasons;
create policy read_all    on public.fine_reasons for select using (auth.uid() is not null);
create policy admin_write on public.fine_reasons for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists read_all    on public.holidays;
drop policy if exists admin_write on public.holidays;
create policy read_all    on public.holidays for select using (auth.uid() is not null);
create policy admin_write on public.holidays for all using (public.is_admin()) with check (public.is_admin());
drop policy if exists read_all    on public.exchange_rates;
drop policy if exists admin_write on public.exchange_rates;
create policy read_all    on public.exchange_rates for select using (auth.uid() is not null);
create policy admin_write on public.exchange_rates for all using (public.is_admin()) with check (public.is_admin());

-- مۆڵەت: کرێکار هی خۆی، چاودێر هی تیمەکەی، ئەدمین هەمووی. نووسین تەنها لە request_leave()/review_leave()
drop policy if exists read_team on public.leaves;
create policy read_team on public.leaves for select
  using (worker_id = public.my_staff_id()
         or public.can_worker(worker_id));

-- face_flags: تەنها لە ڕێگەی flag_face() و face_flags_report()؛ ئەدمین دەتوانێت بیسڕێتەوە
drop policy if exists admin_all on public.face_flags;
create policy admin_all on public.face_flags for all using (public.is_admin()) with check (public.is_admin());

-- پرۆفایل: ئەدمین دەینووسێت؛ کرێکار تەنها هی خۆی دەبینێت؛ چاودێر نایبینێت
drop policy if exists admin_all on public.worker_private;
drop policy if exists read_own  on public.worker_private;
create policy admin_all on public.worker_private for all using (public.is_admin()) with check (public.is_admin());
create policy read_own  on public.worker_private for select using (worker_id = public.my_staff_id());
drop policy if exists admin_all on public.worker_documents;
drop policy if exists read_own  on public.worker_documents;
create policy admin_all on public.worker_documents for all using (public.is_admin()) with check (public.is_admin());
-- بەڵگەنامەکان تەنها ئەدمین (کرێکار بەڵگەنامە و وێنەکانی خۆی نابینێت)

-- ناوی تۆمارکەر خۆکارانە
create or replace function public.adjustments_fill_name()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  new.created_by_name := public.my_name();
  return new;
end;
$$;
-- ئیزافی بە ڕۆژ: بڕەکە لە مووچەی شەفتەکەوە (چاودێر مووچە نابینێت، بۆیە سێرڤەر دەیژمێرێت)
create or replace function public.adjustments_days_amount()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  v_salary numeric;
begin
  if new.days is null then return new; end if;
  if new.kind <> 'overtime' then
    new.days := null;
    return new;
  end if;
  select public.salary_iqd(ws.monthly_salary, ws.currency, new.work_date) into v_salary
    from public.worker_shifts ws join public.shifts s on s.key = ws.shift
   where ws.worker_id = new.worker_id
   order by (ws.shift = new.shift) desc, s.sort
   limit 1;
  new.amount := round(coalesce(v_salary, 0) / 30.0 * new.days);
  if new.amount <= 0 then
    raise exception 'no_salary' using hint = 'مووچەی ئەم کرێکارە دیاری نەکراوە';
  end if;
  return new;
end;
$$;
drop trigger if exists adjustments_days_amount on public.adjustments;
create trigger adjustments_days_amount before insert or update on public.adjustments
  for each row execute function public.adjustments_days_amount();

-- چاودێر ئیزافی تۆمار بکات ← «چاوەڕوان» تا ئەدمین پەسەندی دەکات
create or replace function public.adjustments_status()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    new.status := case when new.kind = 'overtime' and not public.is_admin() then 'pending' else 'approved' end;
    new.reviewed_by := null; new.reviewed_at := null;
  elsif not public.is_admin() then
    new.status := old.status;
  end if;
  return new;
end;
$$;
drop trigger if exists adjustments_status on public.adjustments;
create trigger adjustments_status before insert or update on public.adjustments
  for each row execute function public.adjustments_status();

-- ئەدمین: پەسەندکردن/ڕەتکردنەوەی ئیزافیی پێشنیارکراو → 'ok' | 'forbidden' | 'not_found' | 'already'
create or replace function public.review_adjustment(p_id bigint, p_approve boolean, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if not exists (select 1 from public.adjustments where id = p_id) then return 'not_found'; end if;
  update public.adjustments
     set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = public.my_name(), reviewed_at = now(),
         review_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = p_id and status = 'pending';
  if not found then return 'already'; end if;
  return 'ok';
end;
$$;
revoke all on function public.review_adjustment(bigint, boolean, text) from public, anon;
grant execute on function public.review_adjustment(bigint, boolean, text) to authenticated;

drop trigger if exists adjustments_fill_name on public.adjustments;
create trigger adjustments_fill_name before insert on public.adjustments
  for each row execute function public.adjustments_fill_name();

revoke all on public.teams, public.shifts, public.profiles, public.supervisor_teams, public.workers,
  public.worker_shifts, public.worker_requests, public.submissions, public.attendance, public.adjustments,
  public.duty_sessions, public.locations, public.team_shift_hours, public.presence_checks, public.app_settings,
  public.worker_private, public.worker_documents, public.face_flags, public.leaves, public.fine_reasons,
  public.assignments
  from anon;
grant select on public.assignments to authenticated;
grant select, insert, update, delete on public.fine_reasons to authenticated;
grant select, insert, update, delete on public.holidays to authenticated;
grant select, insert, update, delete on public.exchange_rates to authenticated;
grant usage, select on sequence public.fine_reasons_id_seq to authenticated;
grant select on public.leaves to authenticated;
grant select, delete on public.face_flags to authenticated;
grant select, insert, update, delete on public.worker_private, public.worker_documents to authenticated;
revoke all on public.app_settings from authenticated;
grant select on public.presence_checks to authenticated;
grant select, insert, update, delete on public.team_shift_hours to authenticated;
grant select on public.duty_sessions, public.locations to authenticated;
grant select, insert, update, delete on public.teams, public.shifts, public.workers, public.worker_shifts,
  public.worker_requests, public.submissions, public.attendance, public.adjustments to authenticated;
grant select on public.profiles, public.supervisor_teams to authenticated;
grant usage, select on sequence public.workers_id_seq, public.worker_requests_id_seq,
  public.adjustments_id_seq to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 📸 سێلفییەکان (Supabase Storage، تایبەت — نەک گشتی)
--    selfies/<worker_id>/<session>.jpg
--    کرێکار تەنها لە بوخچەی خۆی بار دەکات؛ ئەدمین و چاودێری تیمەکەی دەیبینن.
-- ═══════════════════════════════════════════════════════════════════
insert into storage.buckets (id, name, public) values ('selfies', 'selfies', false)
on conflict (id) do nothing;

drop policy if exists selfies_upload on storage.objects;
drop policy if exists selfies_read   on storage.objects;
create policy selfies_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'selfies'
              and public.my_staff_id() is not null
              and (storage.foldername(objects.name))[1] = public.my_staff_id()::text);
-- سێلفی: ئەدمین و چاودێری تیمەکە؛ کرێکار سێلفییەکانی خۆی نابینێت (تەنها بار دەکات)
create policy selfies_read on storage.objects for select to authenticated
  using (bucket_id = 'selfies'
         and exists (select 1 from public.workers w
                      where w.id::text = (storage.foldername(objects.name))[1]
                        and public.can_worker(w.id)));

-- ═══════════════════════════════════════════════════════════════════
-- 🪪 وێنە و بەڵگەنامەکانی کرێکار (Storage، تایبەت)
--    worker_docs/<worker_id>/photo_*.jpg  ← وێنەی پرۆفایل (چاودێری تیمەکەش دەیبینێت)
--    worker_docs/<worker_id>/<uuid>.jpg   ← بەڵگەنامە (تەنها ئەدمین و خودی کرێکار)
-- ═══════════════════════════════════════════════════════════════════
insert into storage.buckets (id, name, public) values ('worker_docs', 'worker_docs', false)
on conflict (id) do nothing;

drop policy if exists worker_docs_admin on storage.objects;
drop policy if exists worker_docs_read  on storage.objects;
drop policy if exists worker_docs_face  on storage.objects;
-- کرێکار تەنها وێنەی سەرەکیی خۆی بار دەکات
create policy worker_docs_face on storage.objects for insert to authenticated
  with check (bucket_id = 'worker_docs'
              and public.my_staff_id() is not null
              and (storage.foldername(objects.name))[1] = public.my_staff_id()::text
              and storage.filename(objects.name) like 'face\_%');
create policy worker_docs_admin on storage.objects for all to authenticated
  using (bucket_id = 'worker_docs' and public.is_admin())
  with check (bucket_id = 'worker_docs' and public.is_admin());
create policy worker_docs_read on storage.objects for select to authenticated
  using (bucket_id = 'worker_docs'
         -- خودی کرێکار: وێنەی پرۆفایل و وێنەی سەرەکیی خۆی (بۆ بەراوردی خۆکار)؛ نەک بەڵگەنامە
         and (((storage.foldername(objects.name))[1] = public.my_staff_id()::text
               and (storage.filename(objects.name) like 'photo\_%' or storage.filename(objects.name) like 'face\_%'))
              or ((storage.filename(objects.name) like 'photo\_%' or storage.filename(objects.name) like 'face\_%')
                  and exists (select 1 from public.workers w
                               where w.id::text = (storage.foldername(objects.name))[1]
                                 and public.can_worker(w.id)))));

-- ═══════════════════════════════════════════════════════════════════
-- 🧾 تۆماری گۆڕانکارییەکان (Audit log): کێ، کەی، چی گۆڕی — تەنها ئەدمین دەیبینێت
--   ناردنی ئاسایی ئامادەنەبوونی چاودێر تۆمار ناکرێت (لە submissions دایە)؛
--   گۆڕینی ئامادەنەبوون ← ئامادە (یان بە پێچەوانە)، هەر گۆڕانکارییەکی ئەدمین، پارە، مۆڵەت،
--   کرێکاران، مووچە، ڕۆڵ و ڕێکخستنەکان تۆمار دەکرێن.
-- ═══════════════════════════════════════════════════════════════════
create table if not exists public.audit_log (
  id         bigserial primary key,
  at         timestamptz not null default now(),
  actor      uuid,
  actor_name text,
  tbl        text not null,
  action     text not null check (action in ('insert', 'update', 'delete')),
  worker_id  bigint,
  summary    text not null,
  old_row    jsonb,
  new_row    jsonb
);
create index if not exists audit_log_at_idx on public.audit_log (at desc);
create index if not exists audit_log_worker_idx on public.audit_log (worker_id, at desc);

create or replace function public.audit_money(v text)
returns text language sql immutable as $$ select to_char(coalesce(v, '0')::numeric, 'FM999,999,999'); $$;

create or replace function public.audit_shift(k text)
returns text language sql stable security definer set search_path = public
as $$ select coalesce((select name from public.shifts where key = k), k); $$;
create or replace function public.audit_team(k text)
returns text language sql stable security definer set search_path = public
as $$ select coalesce((select name from public.teams where key = k), k); $$;

create or replace function public.audit_row()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  o jsonb := case when tg_op <> 'INSERT' then to_jsonb(old) end;
  n jsonb := case when tg_op <> 'DELETE' then to_jsonb(new) end;
  r jsonb := coalesce(n, o);
  act text := lower(tg_op);
  w bigint;
  who text;
  s text;
  parts text[] := '{}';
  k text;
  labels jsonb := '{"name":"ناو","phone":"مۆبایل","team":"تیم","job":"پیشە","active":"چالاک","has_phone":"مۆبایلی زیرەک",
                    "title":"ناونیشانی کار","foreign_worker":"بیانی","food_allowance":"دەرماڵەی خواردن","payroll_group":"پەڕەی مووچە","pay_mode":"شێوەی مووچە","hire_date":"دامەزراندن","monthly_salary":"مووچە",
                    "status":"دۆخ","amount":"بڕ","days":"ڕۆژ","role":"ڕۆڵ","value":"بەها","start_time":"دەستپێک",
                    "end_time":"کۆتایی","deadline":"کۆتا کاتی ئامادەنەبوون","note":"تێبینی","currency":"دراو","status":"دۆخ"}';
  pres text;
begin
  w := case tg_table_name when 'workers' then (r->>'id')::bigint else (r->>'worker_id')::bigint end;
  who := coalesce((select name from public.workers where id = w), '');

  if tg_table_name = 'attendance' then
    pres := case when (n->>'present')::boolean then 'ئامادە' else 'ئامادەنەبوون' end;
    if tg_op = 'UPDATE' and (o->>'present') is not distinct from (n->>'present') then return null; end if;
    -- ناردنی ئاسایی چاودێر تۆمار ناکرێت؛ تەنها ئەدمین یان گۆڕینی نیشانە
    if tg_op = 'INSERT' and not public.is_admin() then return null; end if;
    s := 'ئامادەبوون ' || (r->>'work_date') || ' (' || public.audit_shift(r->>'shift') || '): ' ||
         case tg_op when 'INSERT' then pres
                    when 'UPDATE' then case when (o->>'present')::boolean then 'ئامادە' else 'ئامادەنەبوون' end || ' ← ' || pres
                    else 'سڕایەوە' end;
  elsif tg_table_name = 'adjustments' then
    s := case when r->>'kind' = 'deduction' then 'لێبڕین' else 'ئیزافی' end || ' ' ||
         coalesce((r->>'days') || ' ڕۆژ = ', '') || public.audit_money(r->>'amount') || ' د. (' || (r->>'work_date') || ')' ||
         coalesce(' — ' || nullif(r->>'note', ''), '') ||
         case tg_op when 'DELETE' then ' — سڕایەوە' when 'UPDATE' then ' — گۆڕا' else '' end;
  elsif tg_table_name = 'leaves' then
    if tg_op = 'UPDATE' and (o->>'status') is not distinct from (n->>'status') then return null; end if;
    s := 'مۆڵەت ' || (r->>'from_date') || ' → ' || (r->>'to_date') || ': ' ||
         case tg_op when 'INSERT' then 'داواکرا (' || (r->>'status') || ')'
                    when 'UPDATE' then (o->>'status') || ' ← ' || (n->>'status')
                    else 'سڕایەوە' end;
  elsif tg_table_name = 'assignments' then
    s := case tg_op when 'DELETE' then 'هەڵوەشاندنەوەی گواستنەوە ' else 'گواستنەوە ' end ||
         public.audit_team(r->>'from_team') || ' → ' || public.audit_team(r->>'to_team') || ' بۆ ' || (r->>'work_date');
  elsif tg_table_name in ('workers', 'worker_shifts') then
    if tg_op = 'UPDATE' then
      for k in select jsonb_object_keys(labels) loop
        if n ? k and (o->k) is distinct from (n->k) then
          parts := parts || ((labels->>k) || ': ' || coalesce(case when k = 'monthly_salary' then public.audit_money(o->>k) else o->>k end, '—')
                             || ' ← ' || coalesce(case when k = 'monthly_salary' then public.audit_money(n->>k) else n->>k end, '—'));
        end if;
      end loop;
      if cardinality(parts) = 0 then return null; end if;   -- بۆ نموونە تەنها وێنەکە گۆڕا
      s := case when tg_table_name = 'worker_shifts' then public.audit_shift(r->>'shift') || ': ' else '' end || array_to_string(parts, '، ');
    elsif tg_table_name = 'workers' then
      s := case tg_op when 'INSERT' then 'زیادکرا' else 'سڕایەوە' end || ' (' || (r->>'job') || ')';
    else
      s := public.audit_shift(r->>'shift') || ': ' || case tg_op when 'INSERT' then 'زیادکرا، مووچە ' || public.audit_money(r->>'monthly_salary')
                                                       else 'لابرا' end;
    end if;
  elsif tg_table_name = 'profiles' then
    if tg_op <> 'UPDATE' or (o->>'role') is not distinct from (n->>'role') then return null; end if;
    s := 'ڕۆڵی ' || coalesce(n->>'name', n->>'phone', '') || ': ' || (o->>'role') || ' ← ' || (n->>'role');
  elsif tg_table_name = 'supervisor_teams' then
    s := 'چاودێری تیمی ' || public.audit_team(r->>'team') || ' — ' || coalesce((select coalesce(p.name, p.phone) from public.profiles p where p.id = (r->>'user_id')::uuid), '') ||
         case tg_op when 'DELETE' then ': لابرا' else ': زیادکرا' end;
  else
    -- ڕێکخستنەکان: پشوو، هۆکارەکانی لێبڕین، سویچەکان، کاتی کار
    s := case tg_table_name when 'holidays' then 'پشوو' when 'fine_reasons' then 'هۆکاری لێبڕین'
                            when 'app_settings' then 'ڕێکخستن' when 'team_shift_hours' then 'کاتی کار'
                            when 'exchange_rates' then 'نرخی دۆلار' when 'vehicles' then 'سەیارە'
                            when 'vehicle_repairs' then 'چاککردنەوەی سەیارە' when 'complaints' then 'سکاڵا'
                            else tg_table_name end
         || ' — ' || case tg_op when 'INSERT' then 'زیادکرا' when 'UPDATE' then 'گۆڕا' else 'سڕایەوە' end || ': ' ||
         coalesce(r->>'name', r->>'title', r->>'area', r->>'description', r->>'key', (r->>'team') || ' ' || (r->>'shift'), r->>'day',
                  (r->>'month') || ' = ' || (r->>'usd_iqd') || ' دینار', '');
  end if;

  insert into public.audit_log (actor, actor_name, tbl, action, worker_id, summary, old_row, new_row)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), tg_table_name, act, w,
          case when who <> '' and tg_table_name not in ('profiles', 'supervisor_teams') then who || ' — ' else '' end || s,
          o, n);
  return null;
end;
$$;

do $$
declare t text;
begin
  foreach t in array array['attendance', 'adjustments', 'leaves', 'assignments', 'workers', 'worker_shifts',
                           'profiles', 'supervisor_teams', 'holidays', 'fine_reasons', 'app_settings', 'team_shift_hours', 'exchange_rates']
  loop
    execute format('drop trigger if exists audit_%1$s on public.%1$I', t);
    execute format('create trigger audit_%1$s after insert or update or delete on public.%1$I
                    for each row execute function public.audit_row()', t);
  end loop;
end $$;

-- پاسۆرد گۆڕین لە ناو admin_set_password ـەوە تۆمار دەکرێت
create or replace function public.audit_password(p_user uuid)
returns void
language sql security definer
set search_path = public
as $$
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  select auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'update',
         'پاسۆردی نوێ بۆ ' || coalesce(p.name, p.phone, '')
    from public.profiles p where p.id = p_user;
$$;
revoke all on function public.audit_password(uuid) from public, anon, authenticated;
revoke all on function public.audit_row() from public, anon, authenticated;

alter table public.audit_log enable row level security;
drop policy if exists admin_read on public.audit_log;
create policy admin_read on public.audit_log for select using (public.is_admin());
grant select on public.audit_log to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 🔒 داخستنی مانگ (بەردەوام): ڕێگری لە گۆڕانکاری و داخستن/کردنەوە
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.guard_closed_month()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  r jsonb;
  d date;
begin
  -- سڕینەوە/گۆڕینی زنجیرەیی (بۆ نموونە سڕینەوەی کرێکار یان گۆڕینی کلیلی تیم)
  if pg_trigger_depth() > 1 then
    return coalesce(new, old);
  end if;
  foreach r in array array[case when tg_op <> 'INSERT' then to_jsonb(old) end,
                           case when tg_op <> 'DELETE' then to_jsonb(new) end] loop
    continue when r is null;
    foreach d in array array[(r->>'work_date')::date, (r->>'from_date')::date, (r->>'to_date')::date] loop
      if d is not null and public.month_closed(d) then
        raise exception 'month_closed %', to_char(d, 'YYYY-MM') using errcode = 'P0001',
          hint = 'ئەم مانگە داخراوە؛ ئەدمین دەبێت سەرەتا بیکاتەوە';
      end if;
    end loop;
  end loop;
  return coalesce(new, old);
end;
$$;
revoke all on function public.guard_closed_month() from public, anon, authenticated;

do $$
declare t text;
begin
  foreach t in array array['attendance', 'adjustments', 'submissions', 'assignments', 'leaves'] loop
    execute format('drop trigger if exists guard_closed_month on public.%I', t);
    execute format('create trigger guard_closed_month before insert or update or delete on public.%I
                    for each row execute function public.guard_closed_month()', t);
  end loop;
end $$;

-- → 'ok' | 'forbidden' | 'future' | 'already'
create or replace function public.close_month(p_month date)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  m date := date_trunc('month', p_month)::date;
  snap jsonb;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if m > date_trunc('month', public.iraq_now())::date then return 'future'; end if;
  if public.month_closed(m) then return 'already'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) - 'ordinality' order by x.ordinality), '[]') into snap
    from public.payroll_live(m) with ordinality as x;
  insert into public.closed_months (month, closed_by, payroll) values (m, public.my_name(), snap);
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'closed_months', 'insert',
          'مانگی ' || to_char(m, 'YYYY-MM') || ' داخرا (' || jsonb_array_length(snap) || ' ڕیزی مووچە هەڵگیرا)');
  return 'ok';
end;
$$;

create or replace function public.reopen_month(p_month date)
returns text
language plpgsql security definer
set search_path = public
as $$
declare m date := date_trunc('month', p_month)::date;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  delete from public.closed_months where month = m;
  if not found then return 'not_closed'; end if;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'closed_months', 'delete',
          'مانگی ' || to_char(m, 'YYYY-MM') || ' کرایەوە');
  return 'ok';
end;
$$;

alter table public.closed_months enable row level security;
drop policy if exists read_all on public.closed_months;
-- هەمووان دەزانن کام مانگ داخراوە (بۆ ناردنی ئامادەنەبوون)؛ لیستی مووچە تەنها لە payroll()
create policy read_all on public.closed_months for select to authenticated using (true);
revoke all on public.closed_months from anon, authenticated;
grant select (month, closed_at, closed_by) on public.closed_months to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 🧹 سێلفی کۆن: دوای selfie_keep_days ڕۆژ دەسڕدرێتەوە (ئەپی ئەدمین ڕۆژانە دەیکات)
--   وێنەی سەرەکی (worker_docs) و ئەو سێلفییانەی نیشانە کراون («ئەمە ئەو نییە») نامێنن.
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.old_selfies(p_limit int default 500)
returns setof text
language sql stable security definer
set search_path = public
as $$
  select o.name
    from storage.objects o
   where o.bucket_id = 'selfies'
     and public.is_admin()
     and o.created_at < now() - make_interval(days => least(greatest(
           coalesce((public.features()->>'selfie_keep_days')::int, 60), 14), 365))
     and not exists (select 1 from public.face_flags f where f.photo = o.name)
   order by o.created_at
   limit least(greatest(coalesce(p_limit, 500), 1), 1000);
$$;

drop policy if exists selfies_admin_delete on storage.objects;
create policy selfies_admin_delete on storage.objects for delete to authenticated
  using (bucket_id = 'selfies' and public.is_admin());

-- ═══════════════════════════════════════════════════════════════════
-- 📊 ئاماری مانگ بۆ ئەدمین
--   teams: ڕێژەی ئامادەنەبوونی هەر تیمێک (ئەم مانگ و مانگی پێشوو)، چاودێرەکانی،
--          پشکنینی لەناکاو کە وەڵام نەدراونەتەوە، GPSی ساختە
--   top_absent: زۆرترین ئامادەنەبوون؛ days: ئامادەنەبوونی هەر ڕۆژێک
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.month_stats(p_month date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  d0 date := date_trunc('month', p_month)::date;
  d1 date := (date_trunc('month', p_month) + interval '1 month')::date;
  p0 date := (date_trunc('month', p_month) - interval '1 month')::date;
  res jsonb;
begin
  if not public.is_admin() then return null; end if;
  with a as (
    select x.team, x.worker_id, x.work_date, x.present, x.work_date >= d0 as cur
      from public.attendance x
     where x.work_date >= p0 and x.work_date < d1
       and not public.on_leave(x.worker_id, x.shift, x.work_date)
  ),
  t as (
    select tm.key, tm.name, tm.sort,
           count(*) filter (where a.cur and a.present)          as present,
           count(*) filter (where a.cur and not a.present)      as absent,
           count(*) filter (where not a.cur and a.present)      as p_present,
           count(*) filter (where not a.cur and not a.present)  as p_absent,
           count(distinct a.worker_id) filter (where a.cur)     as workers
      from public.teams tm
      left join a on a.team = tm.key
     group by tm.key, tm.name, tm.sort
  ),
  chk as (
    select w.team, count(*) as missed
      from public.presence_checks c
      join public.workers w on w.id = c.worker_id
     where c.requested_at >= d0 and c.requested_at < d1
       and (c.answered_at is null or c.answered_at > c.requested_at + make_interval(mins => c.window_minutes))
       and now() > c.requested_at + make_interval(mins => c.window_minutes)
     group by 1
  ),
  mock as (
    select w.team, count(distinct (d.worker_id, d.work_date)) as days
      from public.duty_sessions d
      join public.workers w on w.id = d.worker_id
     where d.work_date >= d0 and d.work_date < d1
       and (d.mocked or exists (select 1 from public.locations l where l.session_id = d.id and l.mocked))
     group by 1
  ),
  sup as (
    select st.team, string_agg(coalesce(p.name, p.phone), '، ' order by p.name) as names
      from public.supervisor_teams st
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
     group by 1
  ),
  top as (
    select a.worker_id, w.name, w.team, count(*) as absent
      from a join public.workers w on w.id = a.worker_id
     where a.cur and not a.present
     group by 1, 2, 3
     order by 4 desc, 2
     limit 15
  ),
  days as (
    select a.work_date, count(*) filter (where not a.present) as absent, count(*) as total
      from a where a.cur group by 1
  )
  select jsonb_build_object(
    'teams', coalesce((select jsonb_agg(jsonb_build_object(
                 'team', t.key, 'name', t.name, 'supervisors', sup.names, 'workers', t.workers,
                 'present', t.present, 'absent', t.absent,
                 'prev_present', t.p_present, 'prev_absent', t.p_absent,
                 'missed_checks', coalesce(chk.missed, 0), 'mock_days', coalesce(mock.days, 0))
               order by t.sort, t.name)
             from t left join sup on sup.team = t.key
                    left join chk on chk.team = t.key
                    left join mock on mock.team = t.key
            where t.present + t.absent + t.p_present + t.p_absent > 0), '[]'),
    'top_absent', coalesce((select jsonb_agg(jsonb_build_object('worker_id', worker_id, 'name', name,
                 'team', team, 'absent', absent) order by absent desc, name) from top), '[]'),
    'days', coalesce((select jsonb_agg(jsonb_build_object('day', work_date, 'absent', absent, 'total', total)
                 order by work_date) from days), '[]'),
    'pending', jsonb_build_object(
                 'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
                 'leaves', (select count(*) from public.leaves where status = 'pending'),
                 'overtime', (select count(*) from public.adjustments where status = 'pending'),
                 'faces', (select count(*) from public.workers where face_status = 'pending')),
    'closed', public.month_closed(d0))
  into res;
  return res;
end;
$$;

-- ═══════════════════════════════════════════════════════════════════
-- 🚛 سەیارەکان (کابیسە و ...): گەشت، سووتەمەنی و چاککردنەوە
--   ئەدمین سەیارەکان و شۆفێرەکانیان دیاری دەکات.
--   شۆفێر بۆ سەیارەکەی خۆی، و چاودێر بۆ هەموو سەیارەکان، تۆمار دەنووسن.
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.is_supervisor()
returns boolean
language sql stable security definer
set search_path = public
as $$ select exists (select 1 from public.profiles where id = auth.uid() and role = 'supervisor'); $$;

create table if not exists public.vehicles (
  id         bigserial primary key,
  name       text not null check (length(btrim(name)) between 1 and 60),
  plate      text check (plate is null or length(plate) <= 30),
  kind       text not null default 'compactor' check (kind in ('compactor', 'truck', 'loader', 'tanker', 'other')),
  driver_id  bigint references public.workers(id) on delete set null,
  active     boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.vehicle_logs (
  id              bigserial primary key,
  vehicle_id      bigint not null references public.vehicles(id) on delete cascade,
  work_date       date not null default (now() at time zone 'Asia/Baghdad')::date,
  shift           text references public.shifts(key) on update cascade,
  trips           int not null default 0 check (trips between 0 and 60),
  fuel_liters     numeric(8, 1) not null default 0 check (fuel_liters between 0 and 2000),
  fuel_cost       numeric(12, 0) not null default 0 check (fuel_cost >= 0),
  odometer        int check (odometer is null or odometer >= 0),
  note            text check (note is null or length(note) <= 300),
  created_by      uuid default auth.uid() references public.profiles(id) on delete set null,
  created_by_name text,
  created_at      timestamptz not null default now()
);
create index if not exists vehicle_logs_idx on public.vehicle_logs (vehicle_id, work_date);

create table if not exists public.vehicle_repairs (
  id              bigserial primary key,
  vehicle_id      bigint not null references public.vehicles(id) on delete cascade,
  work_date       date not null default (now() at time zone 'Asia/Baghdad')::date,
  description     text not null check (length(btrim(description)) between 2 and 500),
  cost            numeric(12, 0) check (cost is null or cost >= 0),
  status          text not null default 'open' check (status in ('open', 'done')),
  done_at         timestamptz,
  created_by      uuid default auth.uid() references public.profiles(id) on delete set null,
  created_by_name text,
  created_at      timestamptz not null default now()
);
create index if not exists vehicle_repairs_idx on public.vehicle_repairs (vehicle_id, work_date);

create or replace function public.fill_created_by_name()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  new.created_by := auth.uid();
  new.created_by_name := coalesce(public.my_name(), new.created_by_name);
  return new;
end;
$$;
revoke all on function public.fill_created_by_name() from public, anon, authenticated;

-- ئەم بەکارهێنەرە دەتوانێت تۆمار بۆ ئەم سەیارەیە بنووسێت؟
create or replace function public.can_vehicle(p_vehicle bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin() or public.is_supervisor()
      or exists (select 1 from public.vehicles v
                  where v.id = p_vehicle and v.driver_id is not null and v.driver_id = public.my_staff_id());
$$;

alter table public.vehicles        enable row level security;
alter table public.vehicle_logs    enable row level security;
alter table public.vehicle_repairs enable row level security;

drop policy if exists v_read on public.vehicles;
drop policy if exists v_admin on public.vehicles;
create policy v_read on public.vehicles for select to authenticated using (public.can_vehicle(id));
create policy v_admin on public.vehicles for all to authenticated
  using (public.is_admin()) with check (public.is_admin());

do $$
declare t text;
begin
  foreach t in array array['vehicle_logs', 'vehicle_repairs'] loop
    execute format('drop policy if exists x_read on public.%I', t);
    execute format('drop policy if exists x_insert on public.%I', t);
    execute format('drop policy if exists x_change on public.%I', t);
    execute format('drop policy if exists x_delete on public.%I', t);
    execute format('create policy x_read on public.%I for select to authenticated using (public.can_vehicle(vehicle_id))', t);
    execute format('create policy x_insert on public.%I for insert to authenticated
                    with check (public.can_vehicle(vehicle_id)
                                and work_date between (now() at time zone ''Asia/Baghdad'')::date - 3
                                                  and (now() at time zone ''Asia/Baghdad'')::date)', t);
    -- گۆڕین/سڕینەوە: ئەدمین، یان نووسەرەکەی لە ماوەی ٣ ڕۆژدا
    execute format('create policy x_change on public.%I for update to authenticated
                    using (public.is_admin() or (created_by = auth.uid() and created_at > now() - interval ''3 days''))
                    with check (public.can_vehicle(vehicle_id))', t);
    execute format('create policy x_delete on public.%I for delete to authenticated
                    using (public.is_admin() or (created_by = auth.uid() and created_at > now() - interval ''3 days''))', t);
    execute format('drop trigger if exists fill_name on public.%I', t);
    execute format('create trigger fill_name before insert on public.%I
                    for each row execute function public.fill_created_by_name()', t);
    execute format('drop trigger if exists audit_%1$s on public.%1$I', t);
  end loop;
end $$;

-- تەنها ئەدمین دەتوانێت چاککردنەوە تەواو بکات و تێچوو دابنێت
create or replace function public.vehicle_repairs_guard()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if not public.is_admin() then
    if tg_op = 'INSERT' then
      new.status := 'open';
      new.done_at := null;
    else
      new.status := old.status;
      new.done_at := old.done_at;
      new.cost := old.cost;
    end if;
  elsif new.status = 'done' and new.done_at is null then
    new.done_at := now();
  elsif new.status = 'open' then
    new.done_at := null;
  end if;
  return new;
end;
$$;
drop trigger if exists vehicle_repairs_guard on public.vehicle_repairs;
create trigger vehicle_repairs_guard before insert or update on public.vehicle_repairs
  for each row execute function public.vehicle_repairs_guard();

revoke all on public.vehicles, public.vehicle_logs, public.vehicle_repairs from anon;
grant select, insert, update, delete on public.vehicles, public.vehicle_logs, public.vehicle_repairs to authenticated;
grant usage, select on sequence public.vehicles_id_seq, public.vehicle_logs_id_seq, public.vehicle_repairs_id_seq
  to authenticated;

-- کۆی مانگی هەر سەیارەیەک
create or replace function public.vehicle_month(p_month date)
returns table (vehicle_id bigint, name text, plate text, kind text, driver text, days int, trips int,
               fuel_liters numeric, fuel_cost numeric, repairs int, repair_cost numeric, open_repairs int)
language sql stable security definer
set search_path = public
as $$
  with m as (select date_trunc('month', p_month)::date as d0,
                    (date_trunc('month', p_month) + interval '1 month')::date as d1)
  select v.id, v.name, v.plate, v.kind, w.name,
         (select count(distinct l.work_date)::int from public.vehicle_logs l, m
           where l.vehicle_id = v.id and l.work_date >= m.d0 and l.work_date < m.d1),
         (select coalesce(sum(l.trips), 0)::int from public.vehicle_logs l, m
           where l.vehicle_id = v.id and l.work_date >= m.d0 and l.work_date < m.d1),
         (select coalesce(sum(l.fuel_liters), 0) from public.vehicle_logs l, m
           where l.vehicle_id = v.id and l.work_date >= m.d0 and l.work_date < m.d1),
         (select coalesce(sum(l.fuel_cost), 0) from public.vehicle_logs l, m
           where l.vehicle_id = v.id and l.work_date >= m.d0 and l.work_date < m.d1),
         (select count(*)::int from public.vehicle_repairs r, m
           where r.vehicle_id = v.id and r.work_date >= m.d0 and r.work_date < m.d1),
         (select coalesce(sum(r.cost), 0) from public.vehicle_repairs r, m
           where r.vehicle_id = v.id and r.work_date >= m.d0 and r.work_date < m.d1),
         (select count(*)::int from public.vehicle_repairs r where r.vehicle_id = v.id and r.status = 'open')
    from public.vehicles v
    left join public.workers w on w.id = v.driver_id
   where public.can_vehicle(v.id) and (v.active or exists (
           select 1 from public.vehicle_logs l, m where l.vehicle_id = v.id and l.work_date >= m.d0 and l.work_date < m.d1))
   order by v.active desc, v.name;
$$;

-- ═══════════════════════════════════════════════════════════════════
-- 📣 سکاڵاکان: شوێنێک کە زبڵی لێ کۆ نەکراوەتەوە
--   ئەدمین یان چاودێر تۆماری دەکات (لە تەلەفۆنی هاووڵاتییەوە یان لە مەیدان)،
--   بۆ تیمێک دیاری دەکرێت، چاودێری ئەو تیمە دوای چارەسەرکردن «تەواو» دەکات.
-- ═══════════════════════════════════════════════════════════════════
create table if not exists public.complaints (
  id              bigserial primary key,
  created_at      timestamptz not null default now(),
  area            text not null check (length(btrim(area)) between 2 and 120),
  description     text check (description is null or length(description) <= 600),
  team            text references public.teams(key) on update cascade on delete set null,
  lat             double precision check (lat is null or lat between -90 and 90),
  lng             double precision check (lng is null or lng between -180 and 180),
  photo           text,
  source          text not null default 'phone' check (source in ('phone', 'field', 'visit', 'other')),
  citizen_name    text check (citizen_name is null or length(citizen_name) <= 80),
  citizen_phone   text check (citizen_phone is null or length(citizen_phone) <= 30),
  status          text not null default 'open' check (status in ('open', 'done', 'rejected')),
  created_by      uuid default auth.uid() references public.profiles(id) on delete set null,
  created_by_name text,
  resolved_at     timestamptz,
  resolved_by     text,
  resolved_note   text check (resolved_note is null or length(resolved_note) <= 300)
);
create index if not exists complaints_status_idx on public.complaints (status, created_at desc);

drop trigger if exists fill_name on public.complaints;
create trigger fill_name before insert on public.complaints
  for each row execute function public.fill_created_by_name();

create or replace function public.complaints_guard()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    new.status := 'open';
    new.resolved_at := null;
    new.resolved_by := null;
    return new;
  end if;
  -- چاودێر تەنها دۆخ و تێبینی دەگۆڕێت
  if not public.is_admin() then
    new.area := old.area; new.description := old.description; new.team := old.team;
    new.lat := old.lat; new.lng := old.lng; new.photo := old.photo; new.source := old.source;
    new.citizen_name := old.citizen_name; new.citizen_phone := old.citizen_phone;
    new.created_by := old.created_by; new.created_by_name := old.created_by_name; new.created_at := old.created_at;
    if new.status = 'rejected' then new.status := old.status; end if;
  end if;
  if new.status <> old.status then
    if new.status = 'open' then
      new.resolved_at := null; new.resolved_by := null;
    else
      new.resolved_at := now(); new.resolved_by := public.my_name();
    end if;
  end if;
  return new;
end;
$$;
drop trigger if exists complaints_guard on public.complaints;
create trigger complaints_guard before insert or update on public.complaints
  for each row execute function public.complaints_guard();

alter table public.complaints enable row level security;
drop policy if exists c_read on public.complaints;
drop policy if exists c_insert on public.complaints;
drop policy if exists c_update on public.complaints;
drop policy if exists c_delete on public.complaints;
create policy c_read on public.complaints for select to authenticated
  using (public.is_admin() or (public.is_supervisor() and (team is null or public.can_team(team) or created_by = auth.uid())));
create policy c_insert on public.complaints for insert to authenticated
  with check (public.is_admin() or (public.is_supervisor() and (team is null or public.can_team(team))));
create policy c_update on public.complaints for update to authenticated
  using (public.is_admin() or (public.is_supervisor() and team is not null and public.can_team(team)));
create policy c_delete on public.complaints for delete to authenticated using (public.is_admin());
revoke all on public.complaints from anon;
grant select, insert, update, delete on public.complaints to authenticated;
grant usage, select on sequence public.complaints_id_seq to authenticated;

-- وێنەی سکاڵا: complaints/<uuid>.jpg — ئەدمین و چاودێران
insert into storage.buckets (id, name, public) values ('complaints', 'complaints', false)
on conflict (id) do nothing;
drop policy if exists complaints_upload on storage.objects;
drop policy if exists complaints_read on storage.objects;
create policy complaints_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'complaints' and (public.is_admin() or public.is_supervisor()));
-- وێنەی بەڵگەی لێبڕین (fines/...): تەنها ئەدمین؛ چاودێر دەینێرێت بەڵام دواتر نایبینێتەوە
create policy complaints_read on storage.objects for select to authenticated
  using (bucket_id = 'complaints'
         and (public.is_admin() or (public.is_supervisor() and name not like 'fines/%')));

-- ── تۆماری گۆڕانکاری بۆ خشتە نوێیەکان ─────────────────────────────
do $$
declare t text;
begin
  foreach t in array array['vehicles', 'vehicle_repairs', 'complaints'] loop
    execute format('drop trigger if exists audit_%1$s on public.%1$I', t);
    execute format('create trigger audit_%1$s after insert or update or delete on public.%1$I
                    for each row execute function public.audit_row()', t);
  end loop;
end $$;

do $$
declare f text;
begin
  foreach f in array array['month_closed(date)', 'close_month(date)', 'reopen_month(date)', 'old_selfies(integer)',
                           'month_stats(date)', 'is_supervisor()', 'can_vehicle(bigint)', 'vehicle_month(date)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ═══════════════════════════════════════════════════════════════════
-- 👥 دروستکردنی ئەکاونت بۆ کرێکاران بە یەکجار (تەنها ئەدمین)
--   بۆ هەر کرێکار/شۆفێرێکی چالاک کە مۆبایلی زیرەکی هەیە و ژمارەکەی دروستە:
--   ئەکاونت (ژمارە@kalar-waste.app) + پاسۆردی ٦ ژمارەیی هەڕەمەکی، ڕاستەوخۆ بە ڕۆڵی «کرێکار».
--   پاسۆرد تەنها یەکجار دەگەڕێتەوە (بۆ چاپکردنی کارت)؛ لە هیچ شوێنێک هەڵناگیرێت.
--   ئەگەر کرێکار پێشتر خۆی ئەکاونتی دروست کردبێت (چاوەڕوان)، تەنها پێکەوە دەبەسترێن.
--   status: created | linked | exists | bad_phone | taken
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.admin_create_accounts(p_team text default null)
returns table (worker_id bigint, name text, phone text, team text, password text, status text)
language plpgsql security definer
set search_path = public, extensions, auth
as $$
#variable_conflict use_column
declare
  w record;
  v_phone text;
  v_email text;
  v_uid uuid;
  v_pass text;
  v_prof public.profiles%rowtype;
  v_created int := 0;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  for w in
    select x.* from public.workers x
     where x.active and x.has_phone and x.job in ('worker', 'driver')
       and (p_team is null or x.team = p_team)
     order by x.team, x.name
  loop
    worker_id := w.id; name := w.name; team := w.team; password := null;
    -- ژمارە: تەنها ژمارەکان؛ 964… یان 7… دەکرێتە 07…
    v_phone := regexp_replace(coalesce(w.phone, ''), '\D', '', 'g');
    if v_phone like '964%' then v_phone := '0' || substr(v_phone, 4); end if;
    if v_phone ~ '^7\d{9}$' then v_phone := '0' || v_phone; end if;
    phone := v_phone;
    if v_phone !~ '^07\d{9}$' then
      status := 'bad_phone'; return next; continue;
    end if;
    -- پێشتر بەستراوەتەوە؟
    if exists (select 1 from public.profiles p where p.worker_id = w.id) then
      status := 'exists'; return next; continue;
    end if;
    v_email := v_phone || '@kalar-waste.app';
    select u.id into v_uid from auth.users u where lower(u.email) = v_email;
    if v_uid is not null then
      select * into v_prof from public.profiles p where p.id = v_uid;
      if v_prof.worker_id is not null or v_prof.role in ('admin', 'supervisor') then
        status := 'taken'; return next; continue;
      end if;
      update public.profiles set role = 'worker', worker_id = w.id where id = v_uid;
      status := 'linked'; return next; continue;
    end if;
    v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
    v_uid := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                            raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                            confirmation_token, recovery_token, email_change, email_change_token_new)
    values (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', v_email,
            extensions.crypt(v_pass, extensions.gen_salt('bf')), now(),
            '{"provider": "email", "providers": ["email"]}',
            jsonb_build_object('name', w.name, 'phone', v_phone), now(), now(), '', '', '', '');
    insert into auth.identities (user_id, provider_id, provider, identity_data, created_at, updated_at)
    values (v_uid, v_uid::text, 'email',
            jsonb_build_object('sub', v_uid::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
            now(), now());
    -- handle_new_user پرۆفایلەکەی دروست کرد
    update public.profiles set role = 'worker', worker_id = w.id, name = coalesce(name, w.name) where id = v_uid;
    v_created := v_created + 1;
    password := v_pass; status := 'created'; return next;
  end loop;
  if v_created > 0 then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'insert',
            'ئەکاونت بۆ ' || v_created || ' کرێکار دروست کرا' ||
            coalesce(' (' || (select t.name from public.teams t where t.key = p_team) || ')', ''));
  end if;
end;
$$;
revoke all on function public.admin_create_accounts(text) from public, anon;
grant execute on function public.admin_create_accounts(text) to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 👤 ئەکاونت بۆ یەک کەس (ستافی نوێ) — تەنها ئەدمین
--   هەر پیشەیەک: کرێکار/شۆفێر/ستاف ← ڕۆڵی «کرێکار»؛ چاودێر ← «چاودێر» + تیمەکەی.
--   پاسۆرد تەنها یەکجار دەگەڕێتەوە (بۆ کارت). status: created | linked | exists | bad_phone | taken | not_found
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.admin_create_account(p_worker bigint)
returns table (worker_id bigint, name text, phone text, team text, password text, status text)
language plpgsql security definer
set search_path = public, extensions, auth
as $$
#variable_conflict use_column
declare
  w public.workers%rowtype;
  v_phone text; v_email text; v_uid uuid; v_pass text; v_role text;
  v_prof public.profiles%rowtype;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select * into w from public.workers x where x.id = p_worker;
  if not found then
    worker_id := p_worker; status := 'not_found'; return next; return;
  end if;
  worker_id := w.id; name := w.name; team := w.team; password := null;
  v_role := case when w.job = 'supervisor' then 'supervisor' else 'worker' end;
  v_phone := regexp_replace(coalesce(w.phone, ''), '\D', '', 'g');
  if v_phone like '964%' then v_phone := '0' || substr(v_phone, 4); end if;
  if v_phone ~ '^7\d{9}$' then v_phone := '0' || v_phone; end if;
  phone := v_phone;
  if v_phone !~ '^07\d{9}$' then status := 'bad_phone'; return next; return; end if;
  if exists (select 1 from public.profiles p where p.worker_id = w.id) then
    status := 'exists'; return next; return;
  end if;
  v_email := v_phone || '@kalar-waste.app';
  select u.id into v_uid from auth.users u where lower(u.email) = v_email;
  if v_uid is not null then
    select * into v_prof from public.profiles p where p.id = v_uid;
    if v_prof.worker_id is not null or v_prof.role = 'admin' then
      status := 'taken'; return next; return;
    end if;
    update public.profiles set role = v_role, worker_id = w.id where id = v_uid;
    status := 'linked';
  else
    v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
    v_uid := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                            raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                            confirmation_token, recovery_token, email_change, email_change_token_new)
    values (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', v_email,
            extensions.crypt(v_pass, extensions.gen_salt('bf')), now(),
            '{"provider": "email", "providers": ["email"]}',
            jsonb_build_object('name', w.name, 'phone', v_phone), now(), now(), '', '', '', '');
    insert into auth.identities (user_id, provider_id, provider, identity_data, created_at, updated_at)
    values (v_uid, v_uid::text, 'email',
            jsonb_build_object('sub', v_uid::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
            now(), now());
    update public.profiles set role = v_role, worker_id = w.id, name = coalesce(name, w.name), phone = v_phone where id = v_uid;
    password := v_pass; status := 'created';
  end if;
  -- چاودێر: تیمەکەی خۆی (ئەگەر تیمی «چاودێران» نەبێت، ئەدمین لە «بەکارهێنەران» دیاری دەکات)
  if v_role = 'supervisor' and w.team <> 'supervisors' then
    insert into public.supervisor_teams (user_id, team) values (v_uid, w.team) on conflict do nothing;
  end if;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'insert', 'ئەکاونت بۆ ' || w.name || ' دروست کرا');
  return next;
end;
$$;
revoke all on function public.admin_create_account(bigint) from public, anon;
grant execute on function public.admin_create_account(bigint) to authenticated;

-- ئەکاونتی کەسێک: ژمارە، ڕۆڵ و بەستراوی بە مۆبایل (تەنها ئەدمین) — null ئەگەر نەبێت
create or replace function public.admin_worker_account(p_worker bigint)
returns jsonb
language sql stable security definer
set search_path = public, auth
as $$
  select case when public.is_admin() then
    (select jsonb_build_object('user_id', p.id, 'login', split_part(u.email, '@', 1), 'role', p.role,
                               'device_bound', p.device_id is not null)
       from public.profiles p join auth.users u on u.id = p.id where p.worker_id = p_worker limit 1)
  end;
$$;
revoke all on function public.admin_worker_account(bigint) from public, anon;
grant execute on function public.admin_worker_account(bigint) to authenticated;

-- پاسۆردی نوێی هەڕەمەکی بۆ کەسێک (کاتێک کارتەکەی ون بوو) → '123456' | 'forbidden' | 'no_account'
create or replace function public.admin_new_password(p_worker bigint)
returns text
language plpgsql security definer
set search_path = public, extensions, auth
as $$
declare v_uid uuid; v_pass text;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  select p.id into v_uid from public.profiles p where p.worker_id = p_worker limit 1;
  if v_uid is null then return 'no_account'; end if;
  v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
  update auth.users set encrypted_password = extensions.crypt(v_pass, extensions.gen_salt('bf')), updated_at = now() where id = v_uid;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'update',
          'پاسۆردی نوێ بۆ ' || (select w.name from public.workers w where w.id = p_worker));
  return v_pass;
end;
$$;
revoke all on function public.admin_new_password(bigint) from public, anon;
grant execute on function public.admin_new_password(bigint) to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 📲 نوێکردنەوەی ئەپ: ئەدمین APK ـی نوێ بار دەکات (releases/…)، ئەپەکان دەیبینن
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.latest_release()
returns jsonb
language sql stable security definer
set search_path = public
as $$ select value from public.app_settings where key = 'android_release'; $$;
revoke all on function public.latest_release() from public, anon;
grant execute on function public.latest_release() to authenticated;

-- → 'ok' | 'forbidden' | 'invalid'
create or replace function public.set_release(p_build int, p_path text, p_notes text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_build is null or p_build <= 0 or p_path is null or p_path !~ '^[A-Za-z0-9._/-]+\.apk$' then return 'invalid'; end if;
  insert into public.app_settings (key, value)
  values ('android_release', jsonb_build_object('build', p_build, 'path', p_path,
          'notes', left(coalesce(p_notes, ''), 500), 'at', now()))
  on conflict (key) do update set value = excluded.value, updated_at = now();
  return 'ok';
end;
$$;
revoke all on function public.set_release(int, text, text) from public, anon;
grant execute on function public.set_release(int, text, text) to authenticated;

insert into storage.buckets (id, name, public) values ('releases', 'releases', false)
on conflict (id) do nothing;
drop policy if exists releases_read on storage.objects;
drop policy if exists releases_admin on storage.objects;
create policy releases_read on storage.objects for select to authenticated using (bucket_id = 'releases');
create policy releases_admin on storage.objects for all to authenticated
  using (bucket_id = 'releases' and public.is_admin()) with check (bucket_id = 'releases' and public.is_admin());

-- ═══════════════════════════════════════════════════════════════════
-- 📍 بۆشایی شوێن لە کاتی کاردا
--   gps_off: کرێکار لۆکەیشنی کوژاندەوە (لە کەیەوە تا کەی؛ to_at = null ← هێشتا کوژاوەیە)
--   silent:  دەوامەکەی کراوەیە و لە کاتی کاردایە بەڵام ماوەیەکی زۆرە هیچ شوێنێکی نەناردووە
--            (مۆبایل کوژاوە، ئینتەرنێت نییە، ئەپ داخراوە، ...) — ٢ هێندەی ماوەی ناردنی شوێن + ٥ خولەک
-- ═══════════════════════════════════════════════════════════════════
alter table public.gps_events enable row level security;
drop policy if exists read_own_team on public.gps_events;
create policy read_own_team on public.gps_events for select to authenticated
  using (public.can_worker(worker_id) or worker_id = public.my_staff_id());
revoke all on public.gps_events from anon;
grant select on public.gps_events to authenticated;

drop function if exists public.location_gaps(date);
create or replace function public.location_gaps(p_date date default null)
returns table (worker_id bigint, name text, team text, kind text, from_at timestamptz, to_at timestamptz, minutes int,
               battery int)
language sql stable security definer
set search_path = public
as $$
  with day as (select coalesce(p_date, public.iraq_now()::date) as d),
  sess as (
    select ds.*, w.name as wname, public.effective_team(w.id, ds.shift, ds.work_date) as wteam
      from public.duty_sessions ds
      join public.workers w on w.id = ds.worker_id, day
     where ds.work_date = day.d
       and public.can_worker(w.id)
       and (public.is_admin() or public.feature_on('supervisor_map'))
  ),
  offs as (
    select s.worker_id, s.wname, s.wteam, g.at as from_at,
           -- 🔋 باتری کاتی کوژاندنەوە (یان دوایین باتری پێش ئەوە)
           coalesce(g.battery::int, (select l.battery from public.locations l
                                      where l.session_id = g.session_id and l.recorded_at <= g.at and l.battery is not null
                                      order by l.recorded_at desc limit 1)::int) as battery,
           coalesce((select min(g2.at) from public.gps_events g2
                      where g2.session_id = g.session_id and g2.kind = 'on' and g2.at > g.at), s.ended_at) as to_at
      from public.gps_events g join sess s on s.id = g.session_id
     where g.kind = 'off'
  ),
  silent as (
    select s.worker_id, s.wname, s.wteam,
           coalesce((select max(l.recorded_at) from public.locations l where l.session_id = s.id), s.started_at) as last_at,
           -- 🔋 دوایین باتری پێش پچڕانی ئینتەرنێت/شوێن
           coalesce((select l.battery from public.locations l
                      where l.session_id = s.id and l.battery is not null order by l.recorded_at desc limit 1)::int,
                    s.start_battery::int) as battery
      from sess s
     where s.ended_at is null
       and public.feature_on('location_tracking')
       and public.in_work_hours(s.wteam, s.shift, now())
       -- ئەگەر لۆکەیشنی کوژاوە بێت پێشتر وەک gps_off دەردەکەوێت
       and not exists (select 1 from offs o where o.worker_id = s.worker_id and o.to_at is null)
  )
  select o.worker_id, o.wname, o.wteam, 'gps_off', o.from_at, o.to_at,
         greatest(1, round(extract(epoch from coalesce(o.to_at, now()) - o.from_at) / 60))::int, o.battery
    from offs o
  union all
  select x.worker_id, x.wname, x.wteam, 'silent', x.last_at, null::timestamptz,
         round(extract(epoch from now() - x.last_at) / 60)::int, x.battery
    from silent x
   where now() - x.last_at > make_interval(mins => 2 * coalesce((public.features()->>'location_interval')::int, 20) + 5)
   order by 5 desc;
$$;
revoke all on function public.location_gaps(date) from public, anon;
grant execute on function public.location_gaps(date) to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 🔔 ئاگادارییەکانی ئەدمین (ئەپی ئەدمین هەر چەند خولەکێک دەیپشکنێت)
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.admin_alerts()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  t time := public.iraq_now()::time;
begin
  if not public.is_admin() then return null; end if;
  return jsonb_build_object(
    'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
    'leaves', (select count(*) from public.leaves where status = 'pending'),
    'overtime', (select count(*) from public.adjustments where status = 'pending'),
    'faces', (select count(*) from public.workers where face_status = 'pending'),
    'complaints', (select count(*) from public.complaints where status = 'open'),
    'repairs', (select count(*) from public.vehicle_repairs where status = 'open'),
    'mocked', (select count(distinct d2.worker_id) from public.duty_sessions d2
                where d2.work_date = d
                  and (d2.mocked or exists (select 1 from public.locations l where l.session_id = d2.id and l.mocked))),
    'gps_off', (select count(distinct g.worker_id) from public.location_gaps(d) g where g.kind = 'gps_off'),
    'silent', (select count(*) from public.location_gaps(d) g where g.kind = 'silent'),
    'together', (select count(*) from public.together_events e where e.work_date = d),
    'missed_checks', (select count(*) from public.presence_checks c
                       join public.duty_sessions d3 on d3.id = c.session_id
                      where d3.work_date = d and c.answered_at is null
                        and now() > c.requested_at + make_interval(mins => c.window_minutes)),
    -- تیم/شەفتێک کە کۆتا کاتی ئامادەنەبوونی تێپەڕیوە و نەنێردراوە (هەینی و پشوو نا)
    'not_submitted', (select coalesce(jsonb_agg(tm.name || ' — ' || s.name), '[]')
                        from public.team_shift_hours h
                        join public.teams tm on tm.key = h.team
                        join public.shifts s on s.key = h.shift
                       where h.deadline is not null and t > h.deadline and public.rest_day(d) is null
                         and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                      where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                         and not exists (select 1 from public.submissions sb
                                          where sb.team = h.team and sb.shift = h.shift and sb.work_date = d)));
end;
$$;
revoke all on function public.admin_alerts() from public, anon;
grant execute on function public.admin_alerts() to authenticated;

-- ═══════════════════════════════════════════════════════════════════
-- 🛣 ڕێڕەوی ورد و «ئێستا لە کوێیە؟»
-- ═══════════════════════════════════════════════════════════════════
alter table public.track_points enable row level security;
alter table public.locate_requests enable row level security;
revoke all on public.track_points, public.locate_requests from anon, authenticated;

-- مۆبایل: [[چرکەی unix، lat، lng، وردی], ...] → چەند خاڵ وەرگیرا (-1 = نەناسراو، -2 = مۆبایلێکی تر)
create or replace function public.post_track(p_session uuid, p_points jsonb, p_device text default null)
returns int
language plpgsql security definer
set search_path = public
as $$
declare
  v_worker bigint := public.my_staff_id();
  v_sess   public.duty_sessions%rowtype;
  v_team   text;
  p        jsonb;
  v_at     timestamptz;
  v_n      int := 0;
begin
  if v_worker is null then return -1; end if;
  if not public.device_ok(p_device) then return -2; end if;
  select * into v_sess from public.duty_sessions where id = p_session and worker_id = v_worker;
  if not found or jsonb_typeof(p_points) <> 'array' then return 0; end if;
  v_team := public.effective_team(v_worker, v_sess.shift, v_sess.work_date);
  for p in select * from jsonb_array_elements(p_points) limit 500 loop
    begin
      v_at := to_timestamp((p->>0)::double precision);
      -- تەنها لە کاتی کاری ئەم دەوامەدا، نە لە داهاتوو
      continue when v_at > now() + interval '2 minutes' or v_at < v_sess.started_at - interval '5 minutes'
                    or (v_sess.ended_at is not null and v_at > v_sess.ended_at + interval '1 minute')
                    or not public.in_work_hours(v_team, v_sess.shift, v_at);
      insert into public.track_points (session_id, worker_id, at, lat, lng, acc)
      values (p_session, v_worker, v_at, (p->>1)::real, (p->>2)::real, (p->>3)::real)
      on conflict do nothing;
      if found then v_n := v_n + 1; end if;
    exception when others then
      continue;
    end;
  end loop;
  if v_n > 0 then
    perform public.detect_together(v_worker);
  end if;
  return v_n;
end;
$$;

-- ئەدمین: ڕێڕەوی ورد کۆنتر لە track_keep_days دەسڕێتەوە → ژمارەی سڕاوەکان
create or replace function public.purge_track_points()
returns int
language plpgsql security definer
set search_path = public
as $$
declare n int;
begin
  if not public.is_admin() then return -1; end if;
  delete from public.track_points
   where at < now() - make_interval(days => least(greatest(coalesce((public.features()->>'track_keep_days')::int, 30), 7), 90));
  get diagnostics n = row_count;
  return n;
end;
$$;

-- → ژمارەی داواکاری؛ -1 = ڕێگەپێنەدراو، -2 = ئێستا لە کاردا نییە (شوێن تەنها لە کاتی کاردا)
create or replace function public.request_locate(p_worker bigint)
returns bigint
language plpgsql security definer
set search_path = public
as $$
declare v_id bigint;
begin
  if not (public.is_admin() or (public.can_worker(p_worker) and public.feature_on('supervisor_map'))) then
    return -1;
  end if;
  if not exists (select 1 from public.duty_sessions d
                  where d.worker_id = p_worker and d.ended_at is null
                    and d.work_date = public.iraq_now()::date) then
    return -2;
  end if;
  insert into public.locate_requests (worker_id, requested_by_name) values (p_worker, public.my_name())
  returning id into v_id;
  return v_id;
end;
$$;

-- مۆبایلی کرێکار: داواکارییە وەڵامنەدراوەکانی ١٠ خولەکی ڕابردوو
create or replace function public.my_locate_requests()
returns setof bigint
language sql stable security definer
set search_path = public
as $$
  select r.id from public.locate_requests r
   where r.worker_id = public.my_staff_id() and r.answered_at is null
     and r.requested_at > now() - interval '10 minutes';
$$;

create or replace function public.locate_result(p_id bigint)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object('requested_at', r.requested_at, 'answered_at', r.answered_at,
                            'lat', r.lat, 'lng', r.lng, 'accuracy', r.accuracy)
    from public.locate_requests r
   where r.id = p_id
     and (public.is_admin() or (public.can_worker(r.worker_id) and public.feature_on('supervisor_map')));
$$;

do $$
declare f text;
begin
  foreach f in array array['post_track(uuid, jsonb, text)', 'purge_track_points()', 'request_locate(bigint)',
                           'my_locate_requests()', 'locate_result(bigint)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ═══════════════════════════════════════════════════════════════════
-- ⏸ کاتی وەستان لە کاتی کاردا
--   وەستان: هەموو شوێنەکان بۆ ٥ خولەک یان زیاتر لە ناو بازنەیەکی stop_radius مەتریدا مانەوە (بنەڕەت ١٥).
--   ئەگەر ١٥ خولەک هیچ شوێنێک نەهات (لۆکەیشن/مۆبایل کوژاوە)، وەک وەستان ناژمێردرێت
--   (ئەوە لە location_gaps دایە). بە ڕێڕەوی ورد (track_points) وردە؛ بە خاڵی ٢٠ خولەکی نا.
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.worker_stops(p_worker bigint, p_date date default null)
returns table (from_at timestamptz, to_at timestamptz, minutes int, lat double precision, lng double precision)
language plpgsql stable security definer
set search_path = public
as $$
#variable_conflict use_column
declare
  r      record;
  a_lat  double precision;
  a_lng  double precision;
  a_at   timestamptz;
  last_at timestamptz;
  dist   double precision;
  v_day  date := coalesce(p_date, public.iraq_now()::date);
  v_r    double precision := least(greatest(coalesce((public.features()->>'stop_radius')::int, 15), 3), 100);
begin
  if not ((public.can_worker(p_worker) and (public.is_admin() or public.feature_on('supervisor_map')))
          or p_worker = public.my_staff_id()) then
    return;
  end if;
  for r in
    select x.t, x.y, x.x from (
      select tp.at as t, tp.lat::double precision as y, tp.lng::double precision as x
        from public.track_points tp join public.duty_sessions d on d.id = tp.session_id
       where tp.worker_id = p_worker and d.work_date = v_day
      union all
      select l.recorded_at, l.lat, l.lng
        from public.locations l join public.duty_sessions d on d.id = l.session_id
       where l.worker_id = p_worker and d.work_date = v_day and not l.mocked
    ) x order by x.t
  loop
    if a_at is null then
      a_lat := r.y; a_lng := r.x; a_at := r.t; last_at := r.t;
      continue;
    end if;
    dist := sqrt(power((r.y - a_lat) * 111320, 2) + power((r.x - a_lng) * 111320 * cos(radians(a_lat)), 2));
    if dist <= v_r and r.t - last_at <= interval '15 minutes' then
      last_at := r.t;
    else
      if last_at - a_at >= interval '5 minutes' then
        from_at := a_at; to_at := last_at; minutes := round(extract(epoch from last_at - a_at) / 60);
        lat := a_lat; lng := a_lng;
        return next;
      end if;
      a_lat := r.y; a_lng := r.x; a_at := r.t; last_at := r.t;
    end if;
  end loop;
  if a_at is not null and last_at - a_at >= interval '5 minutes' then
    from_at := a_at; to_at := last_at; minutes := round(extract(epoch from last_at - a_at) / 60);
    lat := a_lat; lng := a_lng;
    return next;
  end if;
end;
$$;

-- کۆی هەموو کەسێک بۆ ڕۆژێک: کاتی کار، کاتی وەستان، چەند جار، درێژترین
create or replace function public.idle_report(p_date date default null)
returns table (worker_id bigint, name text, team text, work_minutes int, stopped_minutes int, stops int,
               longest int, detailed boolean)
language sql stable security definer
set search_path = public
as $$
  with day as (select coalesce(p_date, public.iraq_now()::date) as d),
  ws as (
    select ds.worker_id, sum(extract(epoch from coalesce(ds.ended_at, now()) - ds.started_at) / 60) as mins
      from public.duty_sessions ds, day
     where ds.work_date = day.d
     group by 1
  )
  select w.id, w.name, public.effective_team(w.id, null, day.d), round(ws.mins)::int,
         coalesce(sum(s.minutes), 0)::int, count(s.minutes)::int, coalesce(max(s.minutes), 0)::int,
         exists (select 1 from public.track_points tp join public.duty_sessions d2 on d2.id = tp.session_id
                  where tp.worker_id = w.id and d2.work_date = day.d)
    from ws
    join public.workers w on w.id = ws.worker_id
    cross join day
    left join lateral public.worker_stops(w.id, day.d) s on true
   where public.can_worker(w.id) and (public.is_admin() or public.feature_on('supervisor_map'))
   group by w.id, w.name, day.d, ws.mins
   order by 5 desc;
$$;

do $$
declare f text;
begin
  foreach f in array array['worker_stops(bigint, date)', 'idle_report(date)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ═══════════════════════════════════════════════════════════════════
-- 👥 دوو مۆبایل پێکەوە ← پشکنینی هاوکات
--   ئەگەر ڕێڕەوی وردی دوو کەس (لە تیمێک کە works_together نییە) لە ٣٠ خولەکی ڕابردوودا
--   بە بەردەوامی لە ناو ١٥ مەتر و ٩٠ چرکەدا پێکەوە بوو، هەردوو مۆبایل لە هەمان کاتدا داوای سێلفی دەکەن
--   (٣ خولەک). هەمان جووت لە هەر کاتژمێرێکدا تەنها یەکجار.
-- ═══════════════════════════════════════════════════════════════════
create or replace function public.detect_together(p_worker bigint)
returns int
language plpgsql security definer
set search_path = public
as $$
declare
  r record;
  v_event bigint;
  v_n int := 0;
begin
  for r in
    with mine as (
      select tp.at, tp.lat, tp.lng from public.track_points tp
       where tp.worker_id = p_worker and tp.at > now() - interval '30 minutes'
    ),
    near as (
      select o.worker_id, m.at
        from mine m
        join public.track_points o
          on o.worker_id <> p_worker
         and o.at between m.at - interval '90 seconds' and m.at + interval '90 seconds'
         and abs(o.lat - m.lat) < 0.0002 and abs(o.lng - m.lng) < 0.0003
         and sqrt(power((o.lat - m.lat) * 111320, 2) + power((o.lng - m.lng) * 111320 * cos(radians(m.lat)), 2)) <= 15
    )
    select n.worker_id, count(distinct date_trunc('minute', n.at) - make_interval(mins => extract(minute from n.at)::int % 3)) as buckets,
           extract(epoch from max(n.at) - min(n.at)) / 60 as span
      from near n
     group by 1
    having count(distinct date_trunc('minute', n.at) - make_interval(mins => extract(minute from n.at)::int % 3)) >= 6
       and extract(epoch from max(n.at) - min(n.at)) / 60 >= 25
  loop
    -- تیمی بەیەکەوە (کابیسە) نا؛ هەمان جووت لە کاتژمێری ڕابردوودا نا
    continue when exists (select 1 from public.workers w join public.teams t on t.key = w.team
                           where w.id in (p_worker, r.worker_id) and t.works_together);
    continue when exists (select 1 from public.together_events e
                           where e.at > now() - interval '60 minutes'
                             and ((e.worker_a = p_worker and e.worker_b = r.worker_id)
                               or (e.worker_a = r.worker_id and e.worker_b = p_worker)));
    -- هەردووکیان ئێستا لە کاردان؟
    continue when (select count(*) from public.duty_sessions d
                    where d.worker_id in (p_worker, r.worker_id) and d.ended_at is null
                      and d.work_date = public.iraq_now()::date) < 2;
    insert into public.together_events (worker_a, worker_b, minutes)
    values (least(p_worker, r.worker_id), greatest(p_worker, r.worker_id), round(r.span)::int)
    returning id into v_event;
    insert into public.remote_checks (worker_id, event_id) values (p_worker, v_event), (r.worker_id, v_event);
    v_n := v_n + 1;
  end loop;
  return v_n;
end;
$$;
revoke all on function public.detect_together(bigint) from public, anon, authenticated;

-- مۆبایل: پشکنینە نوێیەکانی سێرڤەر (هێشتا نەگەیشتوون)
create or replace function public.my_remote_checks()
returns table (id uuid, window_minutes int)
language sql stable security definer
set search_path = public
as $$
  select rc.id, rc.window_minutes from public.remote_checks rc
   where rc.worker_id = public.my_staff_id()
     and rc.created_at > now() - interval '10 minutes'
     and not exists (select 1 from public.presence_checks c where c.id = rc.id);
$$;

-- ئەدمین/چاودێر: هەر جووتێک + سێلفی و وێنەی سەرەکیی هەردووکیان
--   status: answered | late | missed | waiting | no_response (مۆبایلەکە هەرگیز پشکنینەکەی وەرنەگرت)
create or replace function public.together_checks(p_date date default null)
returns table (event_id bigint, at timestamptz, minutes int, worker_id bigint, name text, team text,
               face_ref text, photo text, liveness boolean, status text, answered_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select e.id, e.at, e.minutes, w.id, w.name, w.team, w.face_ref, c.photo, c.liveness,
         case when c.id is null
                then case when now() > rc.created_at + make_interval(mins => rc.window_minutes + 2)
                          then 'no_response' else 'waiting' end
              when c.answered_at is not null
                then case when c.answered_at <= c.requested_at + make_interval(mins => c.window_minutes)
                          then 'answered' else 'late' end
              when now() > c.requested_at + make_interval(mins => c.window_minutes) then 'missed'
              else 'waiting' end,
         c.answered_at
    from public.together_events e
    join public.remote_checks rc on rc.event_id = e.id
    join public.workers w on w.id = rc.worker_id
    left join public.presence_checks c on c.id = rc.id
   where e.work_date = coalesce(p_date, public.iraq_now()::date)
     and public.can_worker(w.id)
     and (public.is_admin() or public.feature_on('supervisor_map'))
   order by e.at desc, w.name;
$$;

alter table public.together_events enable row level security;
alter table public.remote_checks enable row level security;
revoke all on public.together_events, public.remote_checks from anon, authenticated;

do $$
declare f text;
begin
  foreach f in array array['my_remote_checks()', 'together_checks(date)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

-- ═══════════════════════════════════════════════════════════════════
-- ✏️ داوای چاککردنی ئامادەبوون: چاودێر دوای ناردن/کۆتا کات پێشنیار دەکات، ئەدمین پەسەندی دەکات
-- ═══════════════════════════════════════════════════════════════════
alter table public.attendance_corrections enable row level security;
drop policy if exists read_team on public.attendance_corrections;
create policy read_team on public.attendance_corrections for select using (public.can_team(team));
revoke all on public.attendance_corrections from anon, authenticated;
grant select on public.attendance_corrections to authenticated;

-- → 'ok' | 'forbidden' | 'invalid' | 'closed' (مانگ داخراوە) | 'duplicate' | 'same' (هەمان دۆخە) | 'leave'
create or replace function public.request_correction(
  p_worker bigint, p_shift text, p_date date, p_present boolean, p_reason text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_today date := public.iraq_now()::date;
  v_team  text;
  v_cur   boolean;
begin
  if p_worker is null or p_shift is null or p_date is null or p_present is null
     or length(btrim(coalesce(p_reason, ''))) < 2 or length(p_reason) > 500 then
    return 'invalid';
  end if;
  if p_date > v_today or p_date < v_today - 7 then
    return 'invalid';
  end if;
  if not exists (select 1 from public.worker_shifts ws where ws.worker_id = p_worker and ws.shift = p_shift) then
    return 'invalid';
  end if;
  select a.team, a.present into v_team, v_cur
    from public.attendance a where a.worker_id = p_worker and a.shift = p_shift and a.work_date = p_date;
  v_team := coalesce(v_team, public.effective_team(p_worker, p_shift, p_date));
  if v_team is null or not public.can_team(v_team) then
    return 'forbidden';
  end if;
  if public.month_closed(p_date) then
    return 'closed';
  end if;
  if public.on_leave(p_worker, p_shift, p_date) then
    return 'leave';
  end if;
  if coalesce(v_cur, true) = p_present then
    return 'same';
  end if;
  if exists (select 1 from public.attendance_corrections c
              where c.worker_id = p_worker and c.shift = p_shift and c.work_date = p_date and c.status = 'pending') then
    return 'duplicate';
  end if;
  insert into public.attendance_corrections (worker_id, shift, work_date, team, present, reason, requested_by, requested_by_name)
  values (p_worker, p_shift, p_date, v_team, p_present, btrim(p_reason), auth.uid(), public.my_name());
  return 'ok';
end;
$$;

-- ئەدمین: پەسەندکردن ← تۆماری ئامادەبوون دەگۆڕێت → 'ok' | 'forbidden' | 'not_found' | 'already' | 'closed'
create or replace function public.review_correction(p_id bigint, p_approve boolean, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  r public.attendance_corrections%rowtype;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  select * into r from public.attendance_corrections where id = p_id for update;
  if not found then
    return 'not_found';
  end if;
  if r.status <> 'pending' then
    return 'already';
  end if;
  if p_approve then
    if public.month_closed(r.work_date) then
      return 'closed';
    end if;
    insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
    values (r.worker_id, r.shift, r.work_date, r.team, r.present,
            case when r.present then null else left('چاککردن — ' || r.reason, 200) end, now())
    on conflict (worker_id, shift, work_date)
      do update set present = excluded.present, note = excluded.note, marked_at = now();
    update public.submissions sb
       set absent_count = (select count(*) from public.attendance a
                            where a.team = sb.team and a.shift = sb.shift and a.work_date = sb.work_date and not a.present)
     where sb.team = r.team and sb.shift = r.shift and sb.work_date = r.work_date;
  end if;
  update public.attendance_corrections
     set status = case when p_approve then 'approved' else 'rejected' end,
         reviewed_by = auth.uid(), reviewed_at = now(),
         review_note = nullif(btrim(coalesce(p_note, '')), '')
   where id = r.id;
  return 'ok';
end;
$$;

-- لیستی داواکان (ئەدمین هەمووی؛ چاودێر هی تیمەکانی خۆی)
create or replace function public.corrections_list(p_status text default 'pending')
returns table (id bigint, worker_id bigint, name text, team text, team_name text, shift text, shift_name text,
               work_date date, present boolean, current_present boolean, reason text, status text,
               requested_by_name text, created_at timestamptz, review_note text)
language sql stable security definer
set search_path = public
as $$
  select c.id, c.worker_id, w.name, c.team, t.name, c.shift, s.name, c.work_date, c.present,
         a.present, c.reason, c.status, c.requested_by_name, c.created_at, c.review_note
    from public.attendance_corrections c
    join public.workers w on w.id = c.worker_id
    join public.teams t on t.key = c.team
    join public.shifts s on s.key = c.shift
    left join public.attendance a on a.worker_id = c.worker_id and a.shift = c.shift and a.work_date = c.work_date
   where public.can_team(c.team)
     and (p_status is null or c.status = p_status)
   order by c.created_at desc
   limit 300;
$$;

do $$
declare f text;
begin
  foreach f in array array['request_correction(bigint, text, date, boolean, text)',
                           'review_correction(bigint, boolean, text)', 'corrections_list(text)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
