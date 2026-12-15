-- 📦 دانی کەرەستە بە کۆمەڵ لە ڕێگەی چاودێرەوە
--   مەخزەندار بۆ نموونە ٤٠ هێلەک دەداتە چاودێرێک ← لەسەر چاودێرەکە تۆمار دەکرێت (store_lots).
--   چاودێر QR ـی کرێکار یەکە یەکە سکان دەکات ← کەرەستەکە دەچێتە سەر ئەکاونتی کرێکار
--   (worker_equipment + store_moves 'out') و لە ژمارەی لای چاودێرەکە کەم دەبێتەوە.
--   ئەوەی دابەش نەکراوە «لای چاودێر»ە: لە مەخزەن ناژمێردرێت (store_on_hand)،
--   تا مەخزەندار لۆتەکە دادەخات و ماوەکە وەردەگرێتەوە.

create table if not exists public.store_lots (
  id         bigserial primary key,
  item_id    bigint not null references public.store_items(id) on delete restrict,
  holder     bigint not null references public.workers(id) on delete restrict,
  qty        int not null check (qty between 1 and 1000),
  given      int not null default 0 check (given >= 0),
  note       text not null default '' check (length(note) <= 200),
  by_name    text,
  at         timestamptz not null default now(),
  closed_at  timestamptz,
  closed_by  text,
  returned   int,
  check (given <= qty)
);
create index if not exists store_lots_holder_idx on public.store_lots (holder, at desc);
create index if not exists store_lots_open_idx on public.store_lots (item_id) where closed_at is null;
alter table public.store_lots enable row level security;
drop policy if exists keeper_read on public.store_lots;
create policy keeper_read on public.store_lots for select using (public.is_store_keeper());
grant select on public.store_lots to authenticated;
revoke insert, update, delete on public.store_lots from anon, authenticated;

alter table public.store_moves add column if not exists lot_id bigint references public.store_lots(id) on delete set null;
create index if not exists store_moves_lot_idx on public.store_moves (lot_id) where lot_id is not null;

-- لای چاودێرەکان (هێشتا دابەش نەکراو)
create or replace function public.store_held(p_item bigint)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select coalesce(sum(qty - given), 0) from store_lots where item_id = p_item and closed_at is null;
$$;
revoke all on function public.store_held(bigint) from public, anon, authenticated;

create or replace function public.store_on_hand(p_item bigint)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select coalesce(sum(case kind when 'out' then -qty else qty end), 0) - public.store_held(p_item)
    from store_moves where item_id = p_item;
$$;
revoke all on function public.store_on_hand(bigint) from public, anon, authenticated;

drop function if exists public.store_stock();
create function public.store_stock()
returns table (item_id bigint, name text, unit text, kind text, min_qty numeric, active boolean,
               in_qty numeric, out_qty numeric, on_hand numeric, month_out numeric, last_at timestamptz,
               avg_price numeric, avg_month numeric, life_days int, held numeric)
language sql stable security definer
set search_path = public
as $$
  select i.id, i.name, i.unit, i.kind, i.min_qty, i.active,
         coalesce(sum(m.qty) filter (where m.kind = 'in'), 0),
         coalesce(sum(m.qty) filter (where m.kind = 'out'), 0),
         coalesce(sum(case m.kind when 'out' then -m.qty else m.qty end), 0) - store_held(i.id),
         coalesce(sum(m.qty) filter (where m.kind = 'out'
                    and m.work_date >= date_trunc('month', now() at time zone 'Asia/Baghdad')::date), 0),
         max(m.at), store_avg_price(i.id),
         round(coalesce(sum(case m.kind when 'out' then m.qty when 'return' then -m.qty else 0 end)
                 filter (where m.work_date > (now() at time zone 'Asia/Baghdad')::date - 90), 0) / 3.0, 1),
         i.life_days, store_held(i.id)
    from store_items i
    left join store_moves m on m.item_id = i.id
   where public.is_store_keeper()
   group by i.id
   order by i.active desc, i.sort, i.name;
$$;
revoke all on function public.store_stock() from public, anon;
grant execute on function public.store_stock() to authenticated;

-- ── مەخزەندار: چاودێرەکان (وەرگری لۆت) ──
create or replace function public.store_lot_holders()
returns table (id bigint, name text, title text, team text, has_account boolean, open_lots int)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.title, w.team,
         exists (select 1 from profiles p where p.worker_id = w.id and p.role = 'supervisor'),
         (select count(*)::int from store_lots l where l.holder = w.id and l.closed_at is null)
    from workers w
   where public.is_store_keeper() and w.active and w.job = 'supervisor'
   order by w.name;
$$;
revoke all on function public.store_lot_holders() from public, anon;
grant execute on function public.store_lot_holders() to authenticated;

-- ── مەخزەندار: دانی کەرەستە بە چاودێر ──
create or replace function public.store_lot_create(p_item bigint, p_holder bigint, p_qty int, p_note text default '')
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare it store_items; have numeric; v_id bigint;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if coalesce(p_qty, 0) < 1 or p_qty > 1000 then return jsonb_build_object('status', 'invalid'); end if;
  select * into it from store_items where id = p_item and active;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if it.kind <> 'item' then return jsonb_build_object('status', 'invalid'); end if;
  if not exists (select 1 from workers where id = p_holder and active and job = 'supervisor') then
    return jsonb_build_object('status', 'not_found');
  end if;
  perform pg_advisory_xact_lock(hashtext('store_item'), p_item::int);
  have := store_on_hand(p_item);
  if have < p_qty then return jsonb_build_object('status', 'short', 'on_hand', have); end if;
  insert into store_lots (item_id, holder, qty, note, by_name)
  values (p_item, p_holder, p_qty, left(btrim(coalesce(p_note, '')), 200), public.my_name())
  returning id into v_id;

  insert into public.push_outbox (user_id, key, title, body)
  select p.id, 'lot-' || v_id, '📦 کەرەستە لەسەر تۆ تۆمار کرا',
         format('%s %s %s لە مەخزەن وەرگرت. QR ـی کرێکارەکان سکان بکە بۆ دابەشکردن.', p_qty, it.unit, it.name)
    from profiles p where p.worker_id = p_holder and p.role = 'supervisor'
  on conflict do nothing;
  return jsonb_build_object('status', 'ok', 'id', v_id, 'on_hand', have - p_qty);
end;
$$;
revoke all on function public.store_lot_create(bigint, bigint, int, text) from public, anon;
grant execute on function public.store_lot_create(bigint, bigint, int, text) to authenticated;

-- ── لیستی لۆتەکان: مەخزەندار هەموو؛ چاودێر تەنها هی خۆی ──
create or replace function public.store_lots_list(p_days int default 60)
returns table (id bigint, item_id bigint, item text, unit text, holder bigint, holder_name text, qty int, given int,
               remaining int, note text, by_name text, at timestamptz, closed_at timestamptz, closed_by text,
               returned int, mine boolean)
language sql stable security definer
set search_path = public
as $$
  select l.id, l.item_id, i.name, i.unit, l.holder, w.name, l.qty, l.given,
         case when l.closed_at is null then l.qty - l.given else 0 end,
         l.note, l.by_name, l.at, l.closed_at, l.closed_by, l.returned,
         l.holder = public.my_staff_id()
    from store_lots l
    join store_items i on i.id = l.item_id
    join workers w on w.id = l.holder
   where (public.is_store_keeper() or l.holder = public.my_staff_id())
     and (l.closed_at is null or l.at > now() - make_interval(days => least(greatest(coalesce(p_days, 60), 1), 365)))
   order by (l.closed_at is null) desc, l.at desc
   limit 300;
$$;
revoke all on function public.store_lots_list(int) from public, anon;
grant execute on function public.store_lots_list(int) to authenticated;

-- ── ئەو کرێکارانەی لە لۆتێک وەریانگرتووە ──
create or replace function public.store_lot_given(p_lot bigint)
returns table (move_id bigint, worker_id bigint, worker text, title text, at timestamptz, replaced text, by_name text)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.worker_id, w.name, w.title, m.at, m.replace_reason, m.by_name
    from store_moves m
    join store_lots l on l.id = m.lot_id
    left join workers w on w.id = m.worker_id
   where m.lot_id = p_lot and m.kind = 'out'
     and (public.is_store_keeper() or l.holder = public.my_staff_id())
   order by m.at desc;
$$;
revoke all on function public.store_lot_given(bigint) from public, anon;
grant execute on function public.store_lot_given(bigint) to authenticated;

-- ── چاودێر: پێش دان، کرێکارەکە دەناسێتەوە (QR یان id) و دوایین جاری وەرگرتنی ئەم کەرەستەیە ──
create or replace function public.store_lot_check(p_lot bigint, p_code text)
returns jsonb
language plpgsql volatile security definer
set search_path = public
as $$
declare l store_lots; c text := upper(btrim(coalesce(p_code, ''))); n bigint; w workers; last store_moves;
        this_lot boolean;
begin
  select * into l from store_lots where id = p_lot;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if l.holder is distinct from public.my_staff_id() then return jsonb_build_object('status', 'forbidden'); end if;
  if l.closed_at is not null then return jsonb_build_object('status', 'closed'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then n := substring(c from '[0-9]+$')::bigint;
  elsif c ~ '^[0-9]{1,12}$' then n := c::bigint;
  else return jsonb_build_object('status', 'unknown');
  end if;
  select * into w from workers where id = n;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if not w.active then return jsonb_build_object('status', 'inactive', 'name', w.name); end if;
  select * into last from store_moves m
   where m.kind = 'out' and m.item_id = l.item_id and m.worker_id = w.id and m.closed_reason is null
     and not exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id)
   order by m.at desc limit 1;
  this_lot := last.id is not null and coalesce(last.lot_id = p_lot, false);
  return jsonb_build_object(
    'status', 'ok', 'id', w.id, 'name', w.name, 'title', w.title, 'team', w.team, 'job', w.job,
    'has_open', last.id is not null, 'this_lot', this_lot,
    'last_days', case when last.id is not null
                      then ((now() at time zone 'Asia/Baghdad')::date - last.work_date)::int end,
    'last_by', last.by_name);
end;
$$;
revoke all on function public.store_lot_check(bigint, text) from public, anon;
grant execute on function public.store_lot_check(bigint, text) to authenticated;

-- ── چاودێر: دانی یەک دانە بە کرێکار ──
--   ئەگەر کرێکارەکە پێشتر هەمان کەرەستەی هەیە: p_reason (broken/lost/worn/other) پێویستە ←
--   کۆنەکە دادەخرێت (وەک گۆڕینەوە لە مەخزەن). بێ هۆکار ← 'has_open' دەگەڕێتەوە.
create or replace function public.store_lot_give(p_lot bigint, p_worker bigint, p_reason text default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare l store_lots; it store_items; old store_moves; eq bigint; mv bigint; v_by text := public.my_name();
begin
  select * into l from store_lots where id = p_lot for update;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if l.holder is distinct from public.my_staff_id() then return jsonb_build_object('status', 'forbidden'); end if;
  if l.closed_at is not null then return jsonb_build_object('status', 'closed'); end if;
  if l.given >= l.qty then return jsonb_build_object('status', 'empty'); end if;
  if p_reason is not null and p_reason not in ('broken', 'lost', 'worn', 'other') then
    return jsonb_build_object('status', 'invalid');
  end if;
  if not exists (select 1 from workers where id = p_worker and active) then
    return jsonb_build_object('status', 'not_found');
  end if;
  select * into it from store_items where id = l.item_id;

  select * into old from store_moves m
   where m.kind = 'out' and m.item_id = l.item_id and m.worker_id = p_worker and m.closed_reason is null
     and not exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id)
   order by m.at desc limit 1
   for update;
  if old.id is not null and p_reason is null then
    return jsonb_build_object('status', 'has_open', 'this_lot', coalesce(old.lot_id = p_lot, false));
  end if;

  insert into worker_equipment (worker_id, item, qty, note, created_by)
  values (p_worker, it.name, 1,
          left('لە ڕێگەی چاودێر: ' || coalesce(v_by, '') ||
               case when old.id is not null then ' (لە جیاتی کۆنەکە: ' || store_reason_label(p_reason) || ')' else '' end, 200),
          v_by)
  returning id into eq;
  insert into store_moves (item_id, kind, qty, worker_id, equipment_id, note, by_name, lot_id, replaces, replace_reason)
  values (l.item_id, 'out', 1, p_worker, eq, '', v_by, p_lot, old.id, case when old.id is not null then p_reason end)
  returning id into mv;
  if old.id is not null then
    update store_moves set closed_reason = p_reason, closed_at = now() where id = old.id;
    if old.equipment_id is not null then
      update worker_equipment
         set returned_on = greatest(given_on, (now() at time zone 'Asia/Baghdad')::date),
             note = left(btrim(coalesce(note, '') || ' • ' || store_reason_label(p_reason) || '، گۆڕدرایەوە'), 200)
       where id = old.equipment_id and returned_on is null;
    end if;
  end if;
  update store_lots set given = given + 1 where id = p_lot;
  return jsonb_build_object('status', 'ok', 'move', mv, 'remaining', l.qty - l.given - 1);
end;
$$;
revoke all on function public.store_lot_give(bigint, bigint, text) from public, anon;
grant execute on function public.store_lot_give(bigint, bigint, text) to authenticated;

-- ── چاودێر: هەڵوەشاندنەوەی دانێک (هەڵە سکان) — تەنها هەمان ڕۆژ ──
create or replace function public.store_lot_undo(p_move bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare m store_moves; l store_lots; old store_moves;
begin
  select * into m from store_moves where id = p_move and kind = 'out' and lot_id is not null;
  if not found then return 'not_found'; end if;
  select * into l from store_lots where id = m.lot_id for update;
  if l.holder is distinct from public.my_staff_id() and not public.is_store_keeper() then return 'forbidden'; end if;
  if l.closed_at is not null then return 'closed'; end if;
  if m.work_date <> (now() at time zone 'Asia/Baghdad')::date then return 'too_late'; end if;
  if m.closed_reason is not null
     or exists (select 1 from store_moves r where r.kind = 'return' and r.note = 'move:' || m.id)
     or exists (select 1 from store_moves x where x.replaces = m.id) then
    return 'used';
  end if;
  if m.replaces is not null then
    select * into old from store_moves where id = m.replaces;
    update store_moves set closed_reason = null, closed_at = null where id = old.id;
    if old.equipment_id is not null then
      update worker_equipment set returned_on = null,
             note = regexp_replace(note, ' • [^•]*، گۆڕدرایەوە$', '')
       where id = old.equipment_id;
    end if;
  end if;
  delete from store_moves where id = m.id;
  if m.equipment_id is not null then delete from worker_equipment where id = m.equipment_id; end if;
  update store_lots set given = given - 1 where id = l.id;
  return 'ok';
end;
$$;
revoke all on function public.store_lot_undo(bigint) from public, anon;
grant execute on function public.store_lot_undo(bigint) to authenticated;

-- ── مەخزەندار: داخستنی لۆت؛ ماوەکە دەگەڕێتەوە ناو مەخزەن ──
create or replace function public.store_lot_close(p_lot bigint)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare l store_lots;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  select * into l from store_lots where id = p_lot for update;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if l.closed_at is not null then return jsonb_build_object('status', 'closed'); end if;
  update store_lots set closed_at = now(), closed_by = public.my_name(), returned = qty - given where id = p_lot;
  return jsonb_build_object('status', 'ok', 'returned', l.qty - l.given);
end;
$$;
revoke all on function public.store_lot_close(bigint) from public, anon;
grant execute on function public.store_lot_close(bigint) to authenticated;
