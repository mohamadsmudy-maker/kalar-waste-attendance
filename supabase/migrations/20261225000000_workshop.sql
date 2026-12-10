-- 🔧 وەرشە: چاکردنەوەی ئۆتۆمبێلەکان
--   • هەر ئۆتۆمبێلێک QR ـی ستیکەرەکەی هەیە (KV:id) ← سکان ← مێژووی چاکردنەوەکانی
--   • تۆمارێکی چاکردنەوە: جۆر، چی کرا، پارچەکان (ناو × ژمارە × نرخ)، کرێی وەستا،
--     ژمارەی وەسڵ، وەرشە/دووکان، وێنەی وەسڵ، کیلۆمەتری ئەو کاتە، کیلۆمەتری گۆڕینی داهاتووی زەیت
--   • ئەو کێشانەی پێشتر ڕاپۆرت کراون (status = open) دەکرێت بە چاکردنەوە دابخرێن
-- تەنها ئەدمین و ئەو چاودێرانەی ئەدمین کردوونی بە «بەرپرسی وەرشە».

alter table public.profiles add column if not exists workshop boolean not null default false;

create or replace function public.is_workshop()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.profiles where id = auth.uid() and role = 'supervisor' and workshop);
$$;
revoke all on function public.is_workshop() from public, anon;
grant execute on function public.is_workshop() to authenticated;

-- ── خانە نوێکانی چاکردنەوە ──
alter table public.vehicle_repairs add column if not exists kind text not null default 'repair';
alter table public.vehicle_repairs add column if not exists work text;
alter table public.vehicle_repairs add column if not exists shop text;
alter table public.vehicle_repairs add column if not exists receipt_no text;
alter table public.vehicle_repairs add column if not exists labor numeric(12, 0) not null default 0;
alter table public.vehicle_repairs add column if not exists parts_cost numeric(14, 0) not null default 0;
alter table public.vehicle_repairs add column if not exists odometer int;
alter table public.vehicle_repairs add column if not exists next_km int;
alter table public.vehicle_repairs add column if not exists photo text;
alter table public.vehicle_repairs add column if not exists done_by_name text;
alter table public.vehicle_repairs alter column cost type numeric(14, 0);

do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'vehicle_repairs_kind_check') then
    alter table public.vehicle_repairs add constraint vehicle_repairs_kind_check
      check (kind in ('repair', 'service', 'oil', 'tires', 'electric', 'body', 'other'));
    alter table public.vehicle_repairs add constraint vehicle_repairs_text_check
      check (length(coalesce(work, '')) <= 500 and length(coalesce(shop, '')) <= 80
             and length(coalesce(receipt_no, '')) <= 40 and labor >= 0 and parts_cost >= 0
             and (odometer is null or odometer between 0 and 5000000)
             and (next_km is null or next_km between 0 and 5000000));
  end if;
end $$;

create table if not exists public.vehicle_repair_parts (
  id         bigserial primary key,
  repair_id  bigint not null references public.vehicle_repairs(id) on delete cascade,
  name       text not null check (length(btrim(name)) between 1 and 80),
  qty        numeric(10, 1) not null check (qty > 0 and qty <= 10000),
  unit_price numeric(12, 0) not null default 0 check (unit_price >= 0 and unit_price <= 1000000000)
);
create index if not exists vehicle_repair_parts_idx on public.vehicle_repair_parts (repair_id);
alter table public.vehicle_repair_parts enable row level security;
drop policy if exists parts_read on public.vehicle_repair_parts;
create policy parts_read on public.vehicle_repair_parts for select to authenticated
  using (public.is_workshop() or exists (select 1 from public.vehicle_repairs r
                                          where r.id = repair_id and public.can_vehicle(r.vehicle_id)));
revoke all on public.vehicle_repair_parts from anon;
grant select on public.vehicle_repair_parts to authenticated;

-- بەرپرسی وەرشە دەتوانێت دایبخات و تێچوو دابنێت (وەک ئەدمین)
create or replace function public.vehicle_repairs_guard()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if not public.is_workshop() then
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

-- ── وێنەی وەسڵ ──
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('workshop', 'workshop', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
drop policy if exists workshop_upload on storage.objects;
drop policy if exists workshop_read on storage.objects;
create policy workshop_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'workshop' and public.is_workshop());
create policy workshop_read on storage.objects for select to authenticated
  using (bucket_id = 'workshop' and public.is_workshop());

-- ── ئۆتۆمبێلەکان بۆ وەرشە ──
drop function if exists public.workshop_vehicles();
create function public.workshop_vehicles()
returns table (id bigint, name text, plate text, kind text, active boolean, driver text, odometer int,
               open_count int, count_year int, cost_month numeric, cost_year numeric,
               last_date date, last_title text, oil_next_km int)
language sql stable security definer
set search_path = public
as $$
  with d as (select (now() at time zone 'Asia/Baghdad')::date t)
  select v.id, v.name, v.plate, v.kind, v.active, w.name, vehicle_odometer(v.id),
         (select count(*)::int from vehicle_repairs r where r.vehicle_id = v.id and r.status = 'open'),
         (select count(*)::int from vehicle_repairs r, d where r.vehicle_id = v.id and r.status = 'done'
             and r.work_date >= date_trunc('year', d.t)),
         (select coalesce(sum(r.cost), 0) from vehicle_repairs r, d where r.vehicle_id = v.id and r.status = 'done'
             and r.work_date >= date_trunc('month', d.t)),
         (select coalesce(sum(r.cost), 0) from vehicle_repairs r, d where r.vehicle_id = v.id and r.status = 'done'
             and r.work_date >= date_trunc('year', d.t)),
         l.work_date, l.title,
         (select r.next_km from vehicle_repairs r where r.vehicle_id = v.id and r.status = 'done'
             and r.kind = 'oil' order by r.work_date desc, r.id desc limit 1)
    from vehicles v
    left join workers w on w.id = v.driver_id
    left join lateral (select r.work_date, coalesce(nullif(r.work, ''), r.description) title from vehicle_repairs r
                        where r.vehicle_id = v.id and r.status = 'done'
                        order by r.work_date desc, r.id desc limit 1) l on true
   where public.is_workshop() and (v.active or exists (select 1 from vehicle_repairs r where r.vehicle_id = v.id))
   order by v.active desc, v.name;
$$;

-- ── مێژووی چاکردنەوەی ئۆتۆمبێلێک (یان هەموو) ──
create or replace function public.workshop_history(p_vehicle bigint default null, p_limit int default 200)
returns table (id bigint, vehicle_id bigint, vehicle text, work_date date, status text, kind text,
               problem text, work text, shop text, receipt_no text, labor numeric, parts_cost numeric, cost numeric,
               odometer int, next_km int, photo text, reported_by text, done_by text, created_at timestamptz,
               parts jsonb, mine boolean)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name, r.work_date, r.status, r.kind, r.description, r.work, r.shop, r.receipt_no,
         r.labor, r.parts_cost, r.cost, r.odometer, r.next_km, r.photo, r.created_by_name,
         r.done_by_name, r.created_at,
         coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'qty', p.qty, 'price', p.unit_price) order by p.id)
                     from vehicle_repair_parts p where p.repair_id = r.id), '[]'::jsonb),
         r.created_by = auth.uid() and r.created_at > now() - interval '3 days'
    from vehicle_repairs r
    join vehicles v on v.id = r.vehicle_id
   where public.is_workshop() and (p_vehicle is null or r.vehicle_id = p_vehicle)
   order by (r.status = 'open') desc, r.work_date desc, r.id desc
   limit least(greatest(coalesce(p_limit, 200), 1), 1000);
$$;

-- ── تۆمارکردنی چاکردنەوە (نوێ، یان داخستنی کێشەیەکی ڕاپۆرتکراو) ──
create or replace function public.workshop_save(
  p_vehicle bigint, p_kind text, p_work text,
  p_parts jsonb default '[]'::jsonb, p_labor numeric default 0,
  p_shop text default '', p_receipt text default '', p_photo text default null,
  p_odometer int default null, p_next_km int default null,
  p_date date default null, p_repair bigint default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  today date := (now() at time zone 'Asia/Baghdad')::date;
  d date := coalesce(p_date, today);
  e jsonb; n int := 0; pc numeric := 0; q numeric; pr numeric; nm text;
  odo int; rid bigint;
begin
  if not public.is_workshop() then return jsonb_build_object('status', 'forbidden'); end if;
  if not exists (select 1 from vehicles where id = p_vehicle) then return jsonb_build_object('status', 'not_found'); end if;
  if p_kind is null or p_kind not in ('repair', 'service', 'oil', 'tires', 'electric', 'body', 'other')
     or length(btrim(coalesce(p_work, ''))) not between 2 and 500
     or coalesce(p_labor, 0) < 0 or coalesce(p_labor, 0) > 1000000000
     or length(coalesce(p_shop, '')) > 80 or length(coalesce(p_receipt, '')) > 40
     or d > today or (d < today - 60 and not public.is_admin())
     or (p_odometer is not null and p_odometer not between 0 and 5000000)
     or (p_next_km is not null and p_next_km not between 0 and 5000000)
     or (p_photo is not null and (length(p_photo) > 200 or p_photo !~ ('^' || p_vehicle || '/')))
     or jsonb_typeof(coalesce(p_parts, '[]'::jsonb)) <> 'array' or jsonb_array_length(coalesce(p_parts, '[]'::jsonb)) > 40 then
    return jsonb_build_object('status', 'invalid');
  end if;

  for e in select * from jsonb_array_elements(coalesce(p_parts, '[]'::jsonb)) loop
    nm := btrim(coalesce(e ->> 'name', ''));
    begin
      q := (e ->> 'qty')::numeric; pr := coalesce((e ->> 'price')::numeric, 0);
    exception when others then return jsonb_build_object('status', 'invalid');
    end;
    if length(nm) not between 1 and 80 or q is null or q <= 0 or q > 10000 or pr < 0 or pr > 1000000000 then
      return jsonb_build_object('status', 'invalid');
    end if;
    pc := pc + round(q * pr);
  end loop;

  odo := coalesce(p_odometer, vehicle_odometer(p_vehicle));

  if p_repair is not null then
    update vehicle_repairs set
        status = 'done', kind = p_kind, work = btrim(p_work), shop = nullif(btrim(coalesce(p_shop, '')), ''),
        receipt_no = nullif(btrim(coalesce(p_receipt, '')), ''), labor = round(coalesce(p_labor, 0)),
        parts_cost = pc, cost = pc + round(coalesce(p_labor, 0)), odometer = odo, next_km = p_next_km,
        photo = coalesce(p_photo, photo), work_date = d, done_by_name = public.my_name()
     where id = p_repair and vehicle_id = p_vehicle and status = 'open'
     returning id into rid;
    if rid is null then return jsonb_build_object('status', 'not_found'); end if;
  else
    insert into vehicle_repairs (vehicle_id, work_date, description, status, kind, work, shop, receipt_no,
                                 labor, parts_cost, cost, odometer, next_km, photo, done_by_name)
    values (p_vehicle, d, btrim(p_work), 'done', p_kind, btrim(p_work), nullif(btrim(coalesce(p_shop, '')), ''),
            nullif(btrim(coalesce(p_receipt, '')), ''), round(coalesce(p_labor, 0)), pc, pc + round(coalesce(p_labor, 0)),
            odo, p_next_km, p_photo, public.my_name())
    returning id into rid;
  end if;

  delete from vehicle_repair_parts where repair_id = rid;
  insert into vehicle_repair_parts (repair_id, name, qty, unit_price)
  select rid, btrim(x ->> 'name'), (x ->> 'qty')::numeric, coalesce((x ->> 'price')::numeric, 0)
    from jsonb_array_elements(coalesce(p_parts, '[]'::jsonb)) x;

  return jsonb_build_object('status', 'ok', 'id', rid, 'cost', pc + round(coalesce(p_labor, 0)), 'odometer', odo);
end;
$$;

-- ── سڕینەوە: ئەدمین، یان نووسەرەکەی لە ماوەی ٣ ڕۆژدا ──
create or replace function public.workshop_delete(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_workshop() then return 'forbidden'; end if;
  delete from vehicle_repairs
   where id = p_id and (public.is_admin() or (created_by = auth.uid() and created_at > now() - interval '3 days'));
  if not found then return 'not_found'; end if;
  return 'ok';
end;
$$;

-- ── ڕاپۆرت: تێچووی هەر ئۆتۆمبێلێک لە ماوەیەکدا ──
drop function if exists public.workshop_summary(date, date);
create function public.workshop_summary(p_from date, p_to date)
returns table (vehicle_id bigint, vehicle text, plate text, repairs int, parts numeric, labor numeric, total numeric)
language sql stable security definer
set search_path = public
as $$
  select v.id, v.name, v.plate, count(r.id)::int, coalesce(sum(r.parts_cost), 0), coalesce(sum(r.labor), 0),
         coalesce(sum(r.cost), 0)
    from vehicles v
    join vehicle_repairs r on r.vehicle_id = v.id and r.status = 'done' and r.work_date between p_from and p_to
   where public.is_workshop()
   group by v.id, v.name, v.plate
   order by 7 desc;
$$;

-- ناوی ئەو پارچانەی پێشتر بەکارهاتوون (بۆ پێشنیار کاتی نووسین)
create or replace function public.workshop_part_names()
returns table (name text, last_price numeric)
language sql stable security definer
set search_path = public
as $$
  select distinct on (lower(p.name)) p.name, p.unit_price
    from vehicle_repair_parts p join vehicle_repairs r on r.id = p.repair_id
   where public.is_workshop()
   order by lower(p.name), r.work_date desc, p.id desc
   limit 400;
$$;

-- ── بەرپرسانی وەرشە (تەنها ئەدمین) ──
create or replace function public.set_workshop(p_profile uuid, p_on boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  update profiles set workshop = coalesce(p_on, false) where id = p_profile and role = 'supervisor';
  if not found then return 'not_found'; end if;
  return 'ok';
end;
$$;

create or replace function public.workshop_staff()
returns table (id uuid, name text, workshop boolean)
language sql stable security definer
set search_path = public
as $$
  select p.id, coalesce(p.name, p.phone), p.workshop from profiles p
   where public.is_admin() and p.role = 'supervisor' order by 2;
$$;

do $$
declare f text;
begin
  foreach f in array array['workshop_vehicles()', 'workshop_history(bigint, integer)',
    'workshop_save(bigint, text, text, jsonb, numeric, text, text, text, integer, integer, date, bigint)',
    'workshop_delete(bigint)', 'workshop_summary(date, date)', 'workshop_part_names()',
    'set_workshop(uuid, boolean)', 'workshop_staff()'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;

drop trigger if exists audit_vehicle_repairs on public.vehicle_repairs;
create trigger audit_vehicle_repairs after insert or update or delete on public.vehicle_repairs
  for each row execute function public.audit_row();
