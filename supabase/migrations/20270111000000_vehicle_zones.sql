-- 🚛🏘️ گەڕەکی کاری هەر سەیارەیەک بەپێی شەفت
-- ئەدمین دیاری دەکات: کابیسەی 255 لە شەفتی بەیانیان لە گەڕەکی مامۆستایان و خەبات کار دەکات.
create table if not exists public.vehicle_zones (
  vehicle_id bigint not null references public.vehicles(id) on delete cascade,
  shift      text   not null references public.shifts(key) on delete cascade,
  hood       text   not null check (length(btrim(hood)) between 1 and 80),
  updated_at timestamptz not null default now(),
  primary key (vehicle_id, shift, hood)
);
create index if not exists vehicle_zones_hood_idx on public.vehicle_zones (hood);
alter table public.vehicle_zones enable row level security;
drop policy if exists vehicle_zones_read on public.vehicle_zones;
create policy vehicle_zones_read on public.vehicle_zones
  for select to authenticated using (true);
drop policy if exists vehicle_zones_admin on public.vehicle_zones;
create policy vehicle_zones_admin on public.vehicle_zones
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.vehicle_zones to authenticated;
