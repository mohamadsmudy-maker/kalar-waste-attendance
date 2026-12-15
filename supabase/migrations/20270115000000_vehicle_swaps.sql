-- 🔄 گۆڕینی سەیارە: شۆفێر دەڵێت «سەیارەکەم لەکار کەوتووە، سەیارەی فڵان بەکاردێنم» (و لەوانەیە کاتەکەشی بگۆڕێت)
--    چاودێری تیمەکەی یان ئەدمین پەسەندی دەکات.
--  • کیلۆمەتری ئەو ڕۆژە دەچێتە سەر ئەو سەیارەیەی بەکاری هێناوە
--  • گەڕەکەکانی خۆی (ڕێڕەو) وەک خۆی دەمێنێت: داپۆشین بە مۆبایلی شۆفێرە
--  • تا کاتی دەرچوونەکەی (+ ٢ کاتژمێر) بە خۆکاری «ئامادەنەبوو» نانووسرێت

create table if not exists public.vehicle_swaps (
  id           bigserial primary key,
  work_date    date not null default (public.iraq_now())::date,
  driver_id    bigint not null references public.workers(id) on delete cascade,
  from_vehicle bigint references public.vehicles(id) on delete set null,
  to_vehicle   bigint not null references public.vehicles(id) on delete cascade,
  reason       text not null default 'broken' check (reason in ('broken', 'workshop', 'other')),
  start_at     time,
  note         text check (char_length(note) <= 300),
  status       text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'cancelled')),
  requested_by uuid default auth.uid(),
  decided_by   uuid,
  decided_at   timestamptz,
  decide_note  text check (char_length(decide_note) <= 300),
  created_at   timestamptz not null default now()
);
create unique index if not exists vehicle_swaps_one_active
  on public.vehicle_swaps (driver_id, work_date) where status in ('pending', 'approved');
create index if not exists vehicle_swaps_date on public.vehicle_swaps (work_date);
create index if not exists vehicle_swaps_to on public.vehicle_swaps (to_vehicle, work_date) where status = 'approved';

-- چاودێری تیمی شۆفێرەکە (یان ئەدمین) دەتوانێت بڕیار بدات
create or replace function public.swap_can_decide(p_driver bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.worker_shifts ws where ws.worker_id = p_driver and public.can_team(ws.team))
      or exists (select 1 from public.workers w where w.id = p_driver and w.team is not null and public.can_team(w.team));
$$;

alter table public.vehicle_swaps enable row level security;
drop policy if exists vs_read on public.vehicle_swaps;
create policy vs_read on public.vehicle_swaps for select to authenticated
  using (driver_id = public.my_staff_id() or public.swap_can_decide(driver_id));
revoke insert, update, delete on public.vehicle_swaps from anon, authenticated;
grant select on public.vehicle_swaps to authenticated;

-- ── ناوی سەیارە بۆ دەقی ئاگادارکردنەوە ──
create or replace function public.swap_vname(p_id bigint)
returns text
language sql stable security definer
set search_path = public
as $$
  select coalesce(v.name, '') || coalesce(' (' || nullif(v.plate, '') || ')', '') from public.vehicles v where v.id = p_id;
$$;

create or replace function public.swap_notify_deciders(p_id bigint)
returns void
language plpgsql security definer
set search_path = public
as $$
declare r public.vehicle_swaps;
begin
  select * into r from public.vehicle_swaps where id = p_id;
  insert into public.push_outbox (user_id, key, title, body)
  select distinct p.id, 'swap-' || r.id, '🔄 داوای گۆڕینی سەیارە',
         format('%s: %s لەکار کەوتووە ← %s بەکاردێنێت%s',
                (select name from public.workers where id = r.driver_id),
                coalesce(public.swap_vname(r.from_vehicle), 'سەیارەکەی'),
                public.swap_vname(r.to_vehicle),
                case when r.start_at is null then '' else ' • دەرچوون: ' || to_char(r.start_at, 'HH24:MI') end)
    from public.profiles p
   where p.id is distinct from auth.uid()
     and (p.role = 'admin'
          or (p.role = 'supervisor' and exists (
                select 1 from public.supervisor_teams st
                 where st.user_id = p.id
                   and (st.team in (select ws.team from public.worker_shifts ws where ws.worker_id = r.driver_id)
                        or st.team = (select w.team from public.workers w where w.id = r.driver_id)))))
  on conflict (user_id, key) do nothing;
end $$;

-- ── شۆفێر داوا دەکات ──
create or replace function public.swap_request(p_to bigint, p_start time default null,
                                               p_reason text default 'broken', p_note text default null)
returns bigint
language plpgsql security definer
set search_path = public
as $$
declare
  me bigint := public.my_staff_id();
  d date := public.iraq_now()::date;
  v_from bigint;
  v_id bigint;
  v_old public.vehicle_swaps;
begin
  if me is null then raise exception 'not a driver'; end if;
  select id into v_from from public.vehicles where driver_id = me and active order by id limit 1;
  if v_from is null then raise exception 'no vehicle'; end if;
  if p_to = v_from then raise exception 'same vehicle'; end if;
  if not exists (select 1 from public.vehicles where id = p_to and active) then raise exception 'vehicle not found'; end if;

  select * into v_old from public.vehicle_swaps
   where driver_id = me and work_date = d and status in ('pending', 'approved');
  if found then
    -- داوایەکی تر جێی کۆنەکە دەگرێتەوە و دووبارە پەسەندکردنی دەوێت
    update public.vehicle_swaps set status = 'cancelled', decided_by = auth.uid(), decided_at = now()
     where id = v_old.id;
  end if;

  insert into public.vehicle_swaps (work_date, driver_id, from_vehicle, to_vehicle, reason, start_at, note)
  values (d, me, v_from, p_to, coalesce(nullif(p_reason, ''), 'broken'), p_start, nullif(trim(p_note), ''))
  returning id into v_id;
  perform public.swap_notify_deciders(v_id);
  return v_id;
end $$;

-- ── چاودێر / ئەدمین بۆ شۆفێرێک تۆماری دەکات (یەکسەر پەسەندکراو) ──
create or replace function public.swap_record(p_driver bigint, p_to bigint, p_start time default null,
                                              p_reason text default 'broken', p_note text default null)
returns bigint
language plpgsql security definer
set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  v_from bigint;
  v_id bigint;
begin
  if not public.swap_can_decide(p_driver) then raise exception 'forbidden'; end if;
  select id into v_from from public.vehicles where driver_id = p_driver and active order by id limit 1;
  if p_to is not distinct from v_from then raise exception 'same vehicle'; end if;
  if not exists (select 1 from public.vehicles where id = p_to and active) then raise exception 'vehicle not found'; end if;
  update public.vehicle_swaps set status = 'cancelled', decided_by = auth.uid(), decided_at = now()
   where driver_id = p_driver and work_date = d and status in ('pending', 'approved');
  insert into public.vehicle_swaps (work_date, driver_id, from_vehicle, to_vehicle, reason, start_at, note,
                                    status, decided_by, decided_at)
  values (d, p_driver, v_from, p_to, coalesce(nullif(p_reason, ''), 'broken'), p_start, nullif(trim(p_note), ''),
          'approved', auth.uid(), now())
  returning id into v_id;
  insert into public.push_outbox (user_id, key, title, body)
  select p.id, 'swap-ok-' || v_id, '🔄 گۆڕینی سەیارە تۆمار کرا',
         format('ئەمڕۆ %s بەکاردێنیت%s', public.swap_vname(p_to),
                case when p_start is null then '' else ' • دەرچوون: ' || to_char(p_start, 'HH24:MI') end)
    from public.profiles p where p.worker_id = p_driver
  on conflict (user_id, key) do nothing;
  return v_id;
end $$;

-- ── پەسەندکردن / ڕەتکردنەوە ──
create or replace function public.swap_decide(p_id bigint, p_ok boolean, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare r public.vehicle_swaps;
begin
  select * into r from public.vehicle_swaps where id = p_id;
  if not found then return 'not_found'; end if;
  if not public.swap_can_decide(r.driver_id) then return 'forbidden'; end if;
  if r.status <> 'pending' then return 'done'; end if;
  update public.vehicle_swaps
     set status = case when p_ok then 'approved' else 'rejected' end,
         decided_by = auth.uid(), decided_at = now(), decide_note = nullif(trim(p_note), '')
   where id = p_id;
  insert into public.push_outbox (user_id, key, title, body)
  select p.id, 'swap-d-' || p_id,
         case when p_ok then '✅ گۆڕینی سەیارە پەسەند کرا' else '❌ گۆڕینی سەیارە ڕەت کرایەوە' end,
         case when p_ok then format('دەتوانیت %s بەکاربهێنیت', public.swap_vname(r.to_vehicle))
              else coalesce(nullif(trim(p_note), ''), 'پەیوەندی بە چاودێرەکەت بکە') end
    from public.profiles p where p.worker_id = r.driver_id
  on conflict (user_id, key) do nothing;
  return 'ok';
end $$;

-- ── هەڵوەشاندنەوە: شۆفێر (تا پەسەند نەکراوە) یان چاودێر/ئەدمین ──
create or replace function public.swap_cancel(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare r public.vehicle_swaps;
begin
  select * into r from public.vehicle_swaps where id = p_id;
  if not found then return 'not_found'; end if;
  if not ((r.driver_id = public.my_staff_id() and r.status = 'pending')
          or (public.swap_can_decide(r.driver_id) and r.status in ('pending', 'approved'))) then
    return 'forbidden';
  end if;
  update public.vehicle_swaps set status = 'cancelled', decided_by = auth.uid(), decided_at = now() where id = p_id;
  return 'ok';
end $$;

-- ── لیست: شۆفێر هی خۆی، چاودێر هی تیمەکانی، ئەدمین هەمووی ──
create or replace function public.swaps_list(p_date date default null, p_days integer default 1)
returns table (id bigint, work_date date, driver_id bigint, driver text, from_vehicle bigint, from_name text,
               to_vehicle bigint, to_name text, to_driver text, reason text, start_at time, note text, status text,
               decided_by text, decided_at timestamptz, decide_note text, created_at timestamptz,
               can_decide boolean, mine boolean)
language sql stable security definer
set search_path = public
as $$
  select s.id, s.work_date, s.driver_id, w.name, s.from_vehicle, public.swap_vname(s.from_vehicle),
         s.to_vehicle, public.swap_vname(s.to_vehicle), tw.name, s.reason, s.start_at, s.note, s.status,
         coalesce(nullif(dp.name, ''), dw.name, case when dp.role = 'admin' then 'ئەدمین' end), s.decided_at, s.decide_note,
         s.created_at, public.swap_can_decide(s.driver_id), s.driver_id = public.my_staff_id()
    from public.vehicle_swaps s
    join public.workers w on w.id = s.driver_id
    left join public.vehicles tv on tv.id = s.to_vehicle
    left join public.workers tw on tw.id = tv.driver_id
    left join public.profiles dp on dp.id = s.decided_by
    left join public.workers dw on dw.id = dp.worker_id
   where s.work_date between coalesce(p_date, public.iraq_now()::date) - greatest(coalesce(p_days, 1), 1) + 1
                         and coalesce(p_date, public.iraq_now()::date)
     and (s.driver_id = public.my_staff_id() or public.swap_can_decide(s.driver_id))
   order by (s.status = 'pending') desc, s.work_date desc, s.created_at desc;
$$;

-- ── هەڵبژاردنی سەیارە (شۆفێر دەتوانێت هەموو سەیارە چالاکەکان ببینێت) ──
create or replace function public.swap_vehicle_options()
returns table (id bigint, name text, plate text, kind text, driver_id bigint, driver text, used_today integer)
language sql stable security definer
set search_path = public
as $$
  select v.id, v.name, v.plate, v.kind, v.driver_id, w.name,
         (select count(*)::int from public.vehicle_swaps s
           where s.to_vehicle = v.id and s.work_date = public.iraq_now()::date and s.status in ('pending', 'approved'))
    from public.vehicles v
    left join public.workers w on w.id = v.driver_id
   where v.active and auth.uid() is not null
   order by v.name;
$$;

revoke all on function public.swap_can_decide(bigint), public.swap_vname(bigint), public.swap_notify_deciders(bigint),
  public.swap_request(bigint, time, text, text), public.swap_record(bigint, bigint, time, text, text),
  public.swap_decide(bigint, boolean, text), public.swap_cancel(bigint), public.swaps_list(date, integer),
  public.swap_vehicle_options() from public, anon;
revoke all on function public.swap_notify_deciders(bigint) from authenticated;
grant execute on function public.swap_can_decide(bigint), public.swap_vname(bigint),
  public.swap_request(bigint, time, text, text), public.swap_record(bigint, bigint, time, text, text),
  public.swap_decide(bigint, boolean, text), public.swap_cancel(bigint), public.swaps_list(date, integer),
  public.swap_vehicle_options() to authenticated;

-- ── کیلۆمەتر: ڕێڕەوی شۆفێر لەو ڕۆژەدا دەچێتە سەر ئەو سەیارەیەی بەکاری هێناوە ──
create or replace function public.vehicle_day_km(p_vehicle bigint, p_day date)
returns numeric
language sql stable security definer
set search_path = public
as $$
  with v as (
    select driver_id, coalesce(odometer_base_at, '-infinity'::timestamptz) since from vehicles where id = p_vehicle
  ), drv as (
    -- شۆفێری خۆی، ئەگەر ئەو ڕۆژە سەیارەیەکی تری بەکار نەهێنابێت
    select v.driver_id w from v
     where v.driver_id is not null
       and not exists (select 1 from vehicle_swaps s where s.driver_id = v.driver_id and s.work_date = p_day
                          and s.status = 'approved' and s.to_vehicle <> p_vehicle)
    union
    -- شۆفێرانی تر کە ئەم سەیارەیەیان بەکار هێناوە
    select s.driver_id from vehicle_swaps s
     where s.to_vehicle = p_vehicle and s.work_date = p_day and s.status = 'approved'
  ), p as (
    select t.worker_id w, t.at, t.lat::double precision lat, t.lng::double precision lng
      from track_points t, v
     where t.worker_id in (select w from drv)
       and (t.at at time zone 'Asia/Baghdad')::date = p_day
       and t.at > v.since
       and coalesce(t.acc, 0) <= 50
  ), s as (
    select geo_km(lag(lat) over w, lag(lng) over w, lat, lng) d,
           extract(epoch from at - lag(at) over w) / 3600.0 h
      from p window w as (partition by p.w order by at)
  )
  select coalesce(round(sum(d)::numeric, 2), 0)
    from s
   where d is not null and d >= 0.025 and (h <= 0 or d / nullif(h, 0) <= 130);
$$;
revoke all on function public.vehicle_day_km(bigint, date) from public, anon, authenticated;

-- ── ئامادەنەبوونی خۆکار: شۆفێرێک کە بە گۆڕینی سەیارە دواتر دەردەچێت، تا ٢ کاتژمێر دوای ئەو کاتە ناژمێردرێت ──
create or replace function public.phone_auto_absent(p_date date default null)
returns integer
language plpgsql security definer
set search_path = public
as $$
declare
  v_date date := coalesce(p_date, public.iraq_now()::date);
  v_n    int;
begin
  if public.rest_day(v_date) is not null then
    return 0;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  select w.id, h.shift, v_date, h.team, false, public.auto_absent_note(), now()
    from public.team_shift_hours h
    join public.worker_shifts ws on ws.shift = h.shift
    join public.workers w on w.id = ws.worker_id
   where h.end_time is not null
     and (v_date < public.iraq_now()::date or public.iraq_now()::time > h.end_time)
     and w.active
     and public.effective_team(w.id, h.shift, v_date) = h.team
     and public.phone_auto(w.id, h.team)
     and not public.on_leave(w.id, h.shift, v_date)
     and (v_date + h.start_time) >= coalesce(
           (select (s.value #>> '{}')::timestamp from public.app_settings s where s.key = 'phone_auto_since'),
           '-infinity'::timestamp)
     and not exists (select 1 from public.duty_sessions d
                      where d.worker_id = w.id and d.work_date = v_date and (d.shift = h.shift or d.shift is null))
     and not exists (select 1 from public.vehicle_swaps x
                      where x.driver_id = w.id and x.work_date = v_date and x.status in ('pending', 'approved')
                        and x.start_at is not null
                        and (v_date + x.start_at + interval '2 hours') > public.iraq_now())
  on conflict (worker_id, shift, work_date) do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke all on function public.phone_auto_absent(date) from public, anon, authenticated;
