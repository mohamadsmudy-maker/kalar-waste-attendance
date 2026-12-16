-- پشتڕاستکردنەوەی وەرگرتن
-- هەر کاتێک کەرەستە بە ناوی کرێکارێک یان سەیارەیەکەوە تۆمار کرا (مەخزەن، بەشی چاودێر، گاز، وەرشە)،
-- ئاگادارکردنەوە دەچێت بۆ خۆی (یان شۆفێری سەیارەکە). ئەگەر مۆبایلی نییە، بۆ چاودێرەکەی.
-- «بەڵێ وەرمگرت» یان «نا»؛ «نا» ئەدمین ئاگادار دەکاتەوە. دوای ٤٨ کاتژمێر بێ وەڵام = وەرگیراو (auto).

alter table public.store_moves
  add column if not exists confirm_worker bigint references public.workers(id) on delete set null,
  add column if not exists confirm_status text check (confirm_status in ('pending', 'yes', 'no')),
  add column if not exists confirm_at timestamptz,
  add column if not exists confirm_by text,
  add column if not exists confirm_note text check (char_length(confirm_note) <= 300);

alter table public.vehicle_repairs
  add column if not exists confirm_worker bigint references public.workers(id) on delete set null,
  add column if not exists confirm_status text check (confirm_status in ('pending', 'yes', 'no')),
  add column if not exists confirm_at timestamptz,
  add column if not exists confirm_by text,
  add column if not exists confirm_note text check (char_length(confirm_note) <= 300);

create index if not exists store_moves_confirm_idx on public.store_moves (confirm_worker, at desc)
  where confirm_worker is not null;
create index if not exists vehicle_repairs_confirm_idx on public.vehicle_repairs (confirm_worker, created_at desc)
  where confirm_worker is not null;

-- دۆخی ڕاستەقینە: چاوەڕوان دوای ٤٨ کاتژمێر = auto (وەرگیراو بێ وەڵام)
create or replace function public.receipt_state(p_status text, p_at timestamptz)
returns text
language sql immutable
as $$
  select case when p_status = 'pending' and p_at < now() - interval '48 hours' then 'auto' else p_status end;
$$;

-- کرێکارەکە ئەکاونتی ئەپی هەیە؟
create or replace function public.receipt_has_app(p_worker bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where worker_id = p_worker and role in ('worker', 'supervisor'));
$$;

-- شۆفێری ئێستای سەیارە: گۆڕینی پەسەندکراوی ئەمڕۆ، ئەگەر نا شۆفێری سەرەکی
create or replace function public.receipt_vehicle_driver(p_vehicle bigint)
returns bigint
language sql stable security definer
set search_path = public
as $$
  select coalesce(
    (select s.driver_id from public.vehicle_swaps s
      where s.to_vehicle = p_vehicle and s.status = 'approved' and s.work_date = (public.iraq_now())::date
      order by s.decided_at desc nulls last limit 1),
    (select v.driver_id from public.vehicles v where v.id = p_vehicle));
$$;

-- کێ ئاگادار دەکرێتەوە: خۆی، یان (بێ مۆبایل) چاودێرانی تیمەکەی
create or replace function public.receipt_recipients(p_worker bigint)
returns setof uuid
language sql stable security definer
set search_path = public
as $$
  select p.id from public.profiles p
   where p.worker_id = p_worker and p.role in ('worker', 'supervisor')
  union
  select st.user_id from public.supervisor_teams st
    join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
    join public.workers w on w.id = p_worker and w.team = st.team
   where not public.receipt_has_app(p_worker);
$$;

-- دەتوانم بۆ ئەم کەسە پشتڕاستی بکەمەوە؟
create or replace function public.receipt_can(p_worker bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select p_worker is not null and (
    p_worker = public.my_staff_id()
    or (not public.receipt_has_app(p_worker)
        and exists (select 1 from public.workers w
                      join public.supervisor_teams st on st.team = w.team and st.user_id = auth.uid()
                      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                     where w.id = p_worker)));
$$;

-- ── مەخزەن: هەر دانێک (کرێکار یان سەیارە) ──
create or replace function public.receipt_store_trg()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare it public.store_items; wk bigint; who text; vname text;
begin
  if new.kind <> 'out' or (new.worker_id is null and new.vehicle_id is null) then return new; end if;
  -- پارچەکانی وەرشە: لەگەڵ تۆماری چاکردنەوەکە پشتڕاست دەکرێنەوە
  if coalesce(current_setting('app.no_receipt', true), '') = '1' then return new; end if;
  wk := coalesce(new.worker_id, public.receipt_vehicle_driver(new.vehicle_id));
  if wk is null then return new; end if;
  new.confirm_worker := wk;
  new.confirm_status := 'pending';
  select * into it from public.store_items where id = new.item_id;
  select name into who from public.workers where id = wk;
  select v.name || coalesce(' (' || v.plate || ')', '') into vname from public.vehicles v where v.id = new.vehicle_id;

  insert into public.push_outbox (user_id, key, title, body)
  select r, 'rc-s-' || new.id,
         case when new.vehicle_id is not null
              then case when it.kind = 'fuel' then '⛽ گاز بۆ سەیارەکەت تۆمار کرا' else '📦 کەرەستە بۆ سەیارەکەت تۆمار کرا' end
              else '📦 کەرەستە بە ناوی تۆوە تۆمار کرا' end
           || case when public.receipt_has_app(wk) then '' else ' — ' || coalesce(who, '') end,
         format('%s %s %s%s%s • لە لایەن %s. ئەگەر وەرت نەگرتووە، لە ئەپەکە «نا» دابگرە.',
                trim(to_char(new.qty, 'FM999999990.##')), coalesce(it.unit, ''), coalesce(it.name, ''),
                case when vname is null then '' else ' • ' || vname end,
                case when new.odometer is null then '' else ' • ' || new.odometer || ' کم' end,
                coalesce(nullif(new.by_name, ''), 'مەخزەن'))
    from public.receipt_recipients(wk) r
  on conflict (user_id, key) do nothing;
  return new;
end;
$$;

drop trigger if exists receipt_store on public.store_moves;
create trigger receipt_store before insert on public.store_moves
  for each row execute function public.receipt_store_trg();

-- ── وەرشە: چاکردنەوەی تەواوبوو ← شۆفێری سەیارەکە ──
create or replace function public.receipt_repair_trg()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare wk bigint; who text; vname text;
begin
  if new.status <> 'done' or new.confirm_status is not null then return new; end if;
  if tg_op = 'UPDATE' and old.status = 'done' then return new; end if;
  wk := public.receipt_vehicle_driver(new.vehicle_id);
  if wk is null then return new; end if;
  new.confirm_worker := wk;
  new.confirm_status := 'pending';
  select name into who from public.workers where id = wk;
  select v.name || coalesce(' (' || v.plate || ')', '') into vname from public.vehicles v where v.id = new.vehicle_id;

  insert into public.push_outbox (user_id, key, title, body)
  select r, 'rc-r-' || new.id,
         '🔧 چاکردنەوە بۆ سەیارەکەت تۆمار کرا'
           || case when public.receipt_has_app(wk) then '' else ' — ' || coalesce(who, '') end,
         format('%s • %s • %s دینار • لە لایەن %s. ئەگەر ئەمە نەکراوە، لە ئەپەکە «نا» دابگرە.',
                coalesce(vname, ''), left(coalesce(new.work, new.description, ''), 120),
                trim(to_char(coalesce(new.cost, 0), 'FM999,999,999,990')),
                coalesce(nullif(new.done_by_name, ''), 'وەرشە'))
    from public.receipt_recipients(wk) r
  on conflict (user_id, key) do nothing;
  return new;
end;
$$;

drop trigger if exists receipt_repair on public.vehicle_repairs;
create trigger receipt_repair before insert or update of status on public.vehicle_repairs
  for each row execute function public.receipt_repair_trg();

-- پارچەکانی مەخزەن کە وەرشە بەکاریدەهێنێت ئاگادارکردنەوەی جیایان نییە (لەگەڵ چاکردنەوەکەدان)
create or replace function public.workshop_no_receipt()
returns void
language sql volatile
as $$ select set_config('app.no_receipt', '1', true); $$;

-- ── لیستی پشتڕاستکردنەوەکانم (کرێکار، شۆفێر، چاودێر بۆ ئەوانەی مۆبایلیان نییە) ──
create or replace function public.my_receipts(p_days int default 14)
returns table (src text, id bigint, at timestamptz, title text, detail text, for_id bigint, for_name text,
               mine boolean, status text, by_name text, note text)
language sql stable security definer
set search_path = public
as $$
  select * from (
    select 'store'::text, m.id, m.at,
           trim(to_char(m.qty, 'FM999999990.##')) || ' ' || i.unit || ' ' || i.name,
           concat_ws(' • ', v.name || coalesce(' (' || v.plate || ')', ''),
                     case when m.odometer is not null then m.odometer || ' کم' end, nullif(m.note, '')),
           m.confirm_worker, w.name, m.confirm_worker = public.my_staff_id(),
           public.receipt_state(m.confirm_status, m.at), m.by_name, m.confirm_note
      from public.store_moves m
      join public.store_items i on i.id = m.item_id
      join public.workers w on w.id = m.confirm_worker
      left join public.vehicles v on v.id = m.vehicle_id
     where m.confirm_worker is not null and m.at > now() - make_interval(days => least(greatest(p_days, 1), 60))
       and public.receipt_can(m.confirm_worker)
    union all
    select 'repair', r.id, r.created_at,
           coalesce(r.work, r.description),
           concat_ws(' • ', v.name || coalesce(' (' || v.plate || ')', ''),
                     trim(to_char(coalesce(r.cost, 0), 'FM999,999,999,990')) || ' دینار', r.shop),
           r.confirm_worker, w.name, r.confirm_worker = public.my_staff_id(),
           public.receipt_state(r.confirm_status, r.created_at), r.done_by_name, r.confirm_note
      from public.vehicle_repairs r
      join public.vehicles v on v.id = r.vehicle_id
      join public.workers w on w.id = r.confirm_worker
     where r.confirm_worker is not null and r.created_at > now() - make_interval(days => least(greatest(p_days, 1), 60))
       and public.receipt_can(r.confirm_worker)
  ) x (src, id, at, title, detail, for_id, for_name, mine, status, by_name, note)
  order by (x.status = 'pending') desc, x.at desc
  limit 200;
$$;

-- ── وەڵام: بەڵێ / نا ──
create or replace function public.confirm_receipt(p_src text, p_id bigint, p_ok boolean, p_note text default '')
returns text
language plpgsql security definer
set search_path = public
as $$
declare wk bigint; st text; at0 timestamptz; what text; who text;
begin
  if p_src = 'store' then
    select confirm_worker, confirm_status, m.at into wk, st, at0 from public.store_moves m where m.id = p_id;
  elsif p_src = 'repair' then
    select confirm_worker, confirm_status, created_at into wk, st, at0 from public.vehicle_repairs where id = p_id;
  else
    return 'invalid';
  end if;
  if wk is null then return 'not_found'; end if;
  if not public.receipt_can(wk) then return 'forbidden'; end if;
  if char_length(coalesce(p_note, '')) > 300 then return 'invalid'; end if;
  -- «نا» تا ٧ ڕۆژ؛ «بەڵێ» هەر کاتێک تا ئەوکاتەی «نا» نەدرابێت
  if st = 'no' then return 'done'; end if;
  if not p_ok and at0 < now() - interval '7 days' then return 'late'; end if;

  if p_src = 'store' then
    update public.store_moves set confirm_status = case when p_ok then 'yes' else 'no' end, confirm_at = now(),
           confirm_by = public.my_name(), confirm_note = nullif(btrim(coalesce(p_note, '')), '')
     where id = p_id;
    select trim(to_char(m.qty, 'FM999999990.##')) || ' ' || i.unit || ' ' || i.name || ' • ' || coalesce(m.by_name, '')
      into what from public.store_moves m join public.store_items i on i.id = m.item_id where m.id = p_id;
  else
    update public.vehicle_repairs set confirm_status = case when p_ok then 'yes' else 'no' end, confirm_at = now(),
           confirm_by = public.my_name(), confirm_note = nullif(btrim(coalesce(p_note, '')), '')
     where id = p_id;
    select v.name || ': ' || coalesce(r.work, r.description, '') || ' • ' || coalesce(r.done_by_name, '')
      into what from public.vehicle_repairs r join public.vehicles v on v.id = r.vehicle_id where r.id = p_id;
  end if;

  if not p_ok then
    select name into who from public.workers where id = wk;
    insert into public.push_outbox (user_id, key, title, body)
    select p.id, 'rc-no-' || p_src || '-' || p_id,
           case when p_src = 'store' then '❌ وەرگرتن ڕەتکرایەوە' else '❌ چاکردنەوە ڕەتکرایەوە' end,
           format('%s دەڵێت وەری نەگرتووە: %s%s', coalesce(who, ''), coalesce(what, ''),
                  case when nullif(btrim(coalesce(p_note, '')), '') is null then '' else ' • «' || btrim(p_note) || '»' end)
      from public.profiles p where p.role = 'admin'
    on conflict (user_id, key) do nothing;
  end if;
  return 'ok';
end;
$$;

-- ── ئەدمین: ڕەتکراوەکان ──
create or replace function public.receipt_denials(p_days int default 30)
returns table (src text, id bigint, at timestamptz, title text, detail text, for_name text, by_name text,
               note text, confirm_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select 'store'::text, m.id, m.at,
         trim(to_char(m.qty, 'FM999999990.##')) || ' ' || i.unit || ' ' || i.name,
         v.name || coalesce(' (' || v.plate || ')', ''), w.name, m.by_name, m.confirm_note, m.confirm_at
    from public.store_moves m
    join public.store_items i on i.id = m.item_id
    left join public.workers w on w.id = m.confirm_worker
    left join public.vehicles v on v.id = m.vehicle_id
   where public.is_admin() and m.confirm_status = 'no'
     and m.at > now() - make_interval(days => least(greatest(p_days, 1), 365))
  union all
  select 'repair', r.id, r.created_at, coalesce(r.work, r.description),
         v.name || coalesce(' (' || v.plate || ')', '') || ' • ' || trim(to_char(coalesce(r.cost, 0), 'FM999,999,999,990')) || ' دینار',
         w.name, r.done_by_name, r.confirm_note, r.confirm_at
    from public.vehicle_repairs r
    join public.vehicles v on v.id = r.vehicle_id
    left join public.workers w on w.id = r.confirm_worker
   where public.is_admin() and r.confirm_status = 'no'
     and r.created_at > now() - make_interval(days => least(greatest(p_days, 1), 365))
  order by 3 desc;
$$;

revoke all on function public.receipt_state(text, timestamptz), public.receipt_has_app(bigint),
  public.receipt_vehicle_driver(bigint), public.receipt_recipients(bigint), public.receipt_can(bigint),
  public.receipt_store_trg(), public.receipt_repair_trg(), public.workshop_no_receipt(),
  public.my_receipts(int), public.confirm_receipt(text, bigint, boolean, text), public.receipt_denials(int)
  from public, anon;
grant execute on function public.receipt_state(text, timestamptz), public.my_receipts(int),
  public.confirm_receipt(text, bigint, boolean, text), public.receipt_denials(int) to authenticated;


-- ── وەرشە: پارچەکانی مەخزەن ئاگادارکردنەوەی جیایان نییە ──
create or replace function public.workshop_save(
  p_vehicle bigint, p_kind text, p_work text,
  p_parts jsonb default '[]'::jsonb, p_labor numeric default 0,
  p_shop text default '', p_receipt text default '', p_photo text default null,
  p_odometer int default null, p_next_km int default null,
  p_date date default null, p_repair bigint default null, p_scanned boolean default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  today date := (now() at time zone 'Asia/Baghdad')::date;
  d date := coalesce(p_date, today);
  e jsonb; n int := 0; pc numeric := 0; q numeric; pr numeric; nm text;
  odo int; rid bigint; it store_items; have numeric; mv bigint; x jsonb;
begin
  if not public.is_workshop() then return jsonb_build_object('status', 'forbidden'); end if;
  if not exists (select 1 from vehicles where id = p_vehicle) then return jsonb_build_object('status', 'not_found'); end if;
  if p_kind is null or p_kind not in ('repair', 'service', 'oil', 'tires', 'battery', 'electric', 'body', 'other')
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
    -- پارچەی مەخزەن: پێش تۆمارکردن دەپشکنرێت کە بەس هەیە
    if e ? 'item' and e ->> 'item' is not null then
      select * into it from store_items where id = (e ->> 'item')::bigint and active;
      if not found then return jsonb_build_object('status', 'not_found'); end if;
      perform pg_advisory_xact_lock(hashtext('store_item'), it.id::int);
      -- هەموو ڕیزەکانی هەمان کەرەستە پێکەوە
      have := store_on_hand(it.id)
            + coalesce((select sum(s.qty) from store_moves s join vehicle_repair_parts p on p.move_id = s.id
                         where p.repair_id = p_repair and s.item_id = it.id), 0);
      if have < (select sum(round((y ->> 'qty')::numeric, 1)) from jsonb_array_elements(p_parts) y
                  where y ->> 'item' = it.id::text) then
        return jsonb_build_object('status', 'short', 'item', it.name, 'on_hand', store_on_hand(it.id));
      end if;
    end if;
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

  perform public.workshop_no_receipt();
  delete from store_moves where id in (select move_id from vehicle_repair_parts where repair_id = rid);
  delete from vehicle_repair_parts where repair_id = rid;
  for x in select * from jsonb_array_elements(coalesce(p_parts, '[]'::jsonb)) loop
    mv := null;
    if x ? 'item' and x ->> 'item' is not null then
      insert into store_moves (item_id, kind, qty, vehicle_id, odometer, cost, note, by_name)
      values ((x ->> 'item')::bigint, 'out', round((x ->> 'qty')::numeric, 1), p_vehicle, odo,
              nullif(round((x ->> 'qty')::numeric * coalesce((x ->> 'price')::numeric, 0)), 0),
              left('وەرشە: ' || btrim(p_work), 200), public.my_name())
      returning id into mv;
    end if;
    insert into vehicle_repair_parts (repair_id, name, qty, unit_price, item_id, move_id)
    values (rid, btrim(x ->> 'name'), (x ->> 'qty')::numeric, coalesce((x ->> 'price')::numeric, 0),
            (x ->> 'item')::bigint, mv);
  end loop;

  update vehicle_repairs set scanned = p_scanned where id = rid;
  return jsonb_build_object('status', 'ok', 'id', rid, 'cost', pc + round(coalesce(p_labor, 0)), 'odometer', odo);
end;
$$;

drop function if exists public.workshop_history(bigint, int);
create function public.workshop_history(p_vehicle bigint default null, p_limit int default 200)
returns table (id bigint, vehicle_id bigint, vehicle text, work_date date, status text, kind text,
               problem text, work text, shop text, receipt_no text, labor numeric, parts_cost numeric, cost numeric,
               odometer int, next_km int, photo text, reported_by text, done_by text, created_at timestamptz,
               parts jsonb, mine boolean, scanned boolean, confirm text, confirm_note text)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name, r.work_date, r.status, r.kind, r.description, r.work, r.shop, r.receipt_no,
         r.labor, r.parts_cost, r.cost, r.odometer, r.next_km, r.photo, r.created_by_name,
         r.done_by_name, r.created_at,
         coalesce((select jsonb_agg(jsonb_build_object('name', p.name, 'qty', p.qty, 'price', p.unit_price,
                                                       'store', p.item_id is not null) order by p.id)
                     from vehicle_repair_parts p where p.repair_id = r.id), '[]'::jsonb),
         r.created_by = auth.uid() and r.created_at > now() - interval '3 days',
         r.scanned, public.receipt_state(r.confirm_status, r.created_at), r.confirm_note
    from vehicle_repairs r
    join vehicles v on v.id = r.vehicle_id
   where public.is_workshop() and (p_vehicle is null or r.vehicle_id = p_vehicle)
   order by (r.status = 'open') desc, r.work_date desc, r.id desc
   limit least(greatest(coalesce(p_limit, 200), 1), 1000);
$$;
revoke all on function public.workshop_history(bigint, int) from public, anon;
grant execute on function public.workshop_history(bigint, int) to authenticated;

drop function if exists public.store_history(bigint, bigint, bigint, integer);
create function public.store_history(p_item bigint default null, p_worker bigint default null,
  p_vehicle bigint default null, p_limit integer default 100)
 returns table(id bigint, at timestamptz, kind text, item text, unit text, qty numeric, worker_id bigint, worker text,
               vehicle_id bigint, vehicle text, odometer integer, cost numeric, note text, by_name text,
               returned boolean, closed text, replaced text, scanned boolean,
               confirm text, confirm_note text)
 language sql
 stable security definer
 set search_path to 'public'
as $function$
  select m.id, m.at, m.kind, i.name, i.unit, m.qty, m.worker_id, w.name, m.vehicle_id,
         v.name || coalesce(' (' || v.plate || ')', ''), m.odometer, m.cost,
         case when m.note like 'move:%' then '' else m.note end, m.by_name,
         m.kind = 'out' and exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id),
         m.closed_reason, m.replace_reason, m.scanned,
         public.receipt_state(m.confirm_status, m.at), m.confirm_note
    from store_moves m
    join store_items i on i.id = m.item_id
    left join workers w on w.id = m.worker_id
    left join vehicles v on v.id = m.vehicle_id
   where public.is_store_keeper()
     and (p_item is null or m.item_id = p_item)
     and (p_worker is null or m.worker_id = p_worker)
     and (p_vehicle is null or m.vehicle_id = p_vehicle)
   order by m.at desc
   limit least(greatest(coalesce(p_limit, 100), 1), 500);
$function$;

revoke all on function public.store_history(bigint, bigint, bigint, integer) from public, anon;
grant execute on function public.store_history(bigint, bigint, bigint, integer) to authenticated;
