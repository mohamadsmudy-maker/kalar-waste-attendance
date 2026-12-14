-- 📈 مێژووی داپۆشینی گەڕەکەکان: ڕۆژانە، بۆ هەر شەفت و گەڕەکێک
-- لە «کۆڵانە هەڵنەگیراوەکان» پاشەکەوت دەکرێت (ئەدمین)
create table if not exists public.coverage_daily (
  work_date   date   not null,
  shift       text   not null references public.shifts(key) on delete cascade,
  hood        text   not null,
  vehicle_ids bigint[] not null default '{}',
  total_m     real   not null default 0,
  covered_m   real   not null default 0,
  missing     bigint[] not null default '{}',
  updated_at  timestamptz not null default now(),
  primary key (work_date, shift, hood)
);
create index if not exists coverage_daily_date on public.coverage_daily (work_date);
alter table public.coverage_daily enable row level security;
drop policy if exists coverage_daily_read on public.coverage_daily;
create policy coverage_daily_read on public.coverage_daily for select to authenticated using (true);
drop policy if exists coverage_daily_admin on public.coverage_daily;
create policy coverage_daily_admin on public.coverage_daily
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.coverage_daily to authenticated;
