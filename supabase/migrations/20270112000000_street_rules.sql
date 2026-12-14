-- 🛣️ دەستکاریی کۆڵانەکان لە «ڕێڕەوی کۆڵانەکان»
-- street_rules: هەمیشەیی — کۆڵانێک سەیارەی پێدا ناچێت (تەسکە، بە پێ دەکرێت، داخراوە…) ← ناژمێردرێت
-- street_marks: ڕۆژانە — ئەدمین دەڵێت ئەم کۆڵانە ئەمڕۆ کراوە (بە دەست) بۆ سەیارەیەک
create table if not exists public.street_rules (
  way_id     bigint primary key,
  kind       text not null check (kind in ('narrow','foot','closed','other')),
  note       text not null default '' check (length(note) <= 200),
  updated_at timestamptz not null default now(),
  updated_by uuid default auth.uid()
);
alter table public.street_rules enable row level security;
drop policy if exists street_rules_read on public.street_rules;
create policy street_rules_read on public.street_rules for select to authenticated using (true);
drop policy if exists street_rules_admin on public.street_rules;
create policy street_rules_admin on public.street_rules
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.street_rules to authenticated;

create table if not exists public.street_marks (
  vehicle_id bigint not null references public.vehicles(id) on delete cascade,
  work_date  date   not null,
  way_id     bigint not null,
  note       text   not null default '' check (length(note) <= 200),
  created_at timestamptz not null default now(),
  created_by uuid default auth.uid(),
  primary key (vehicle_id, work_date, way_id)
);
alter table public.street_marks enable row level security;
drop policy if exists street_marks_read on public.street_marks;
create policy street_marks_read on public.street_marks for select to authenticated using (true);
drop policy if exists street_marks_admin on public.street_marks;
create policy street_marks_admin on public.street_marks
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.street_marks to authenticated;
