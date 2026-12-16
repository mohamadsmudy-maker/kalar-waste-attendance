-- 📦 مەخزەن:
--   ١. گەڕاندنەوەی بەشێک لە لای چاودێر: بۆ نموونە ٤٠ یەلەک درا، ٢٠ گەڕایەوە ← لەسەر چاودێر لادەچێت و دەچێتەوە مەخزەن.
--   ٢. وەسڵی هاتن: ژمارەی وەسڵ، دابینکەر و وێنەی وەسڵ بۆ هەر هاتنێک + لیستی هاتنەکان بۆ ڕاپۆرت.

-- ── ١. گەڕاندنەوە لە چاودێرەوە ──
alter table public.store_lots add column if not exists back int not null default 0 check (back >= 0);

create table if not exists public.store_lot_returns (
  id       bigserial primary key,
  lot_id   bigint not null references public.store_lots(id) on delete cascade,
  qty      int not null check (qty > 0),
  note     text not null default '' check (length(note) <= 200),
  by_name  text,
  at       timestamptz not null default now()
);
create index if not exists store_lot_returns_lot_idx on public.store_lot_returns (lot_id, at desc);
alter table public.store_lot_returns enable row level security;
drop policy if exists keeper_read on public.store_lot_returns;
create policy keeper_read on public.store_lot_returns for select using (public.is_store_keeper());
grant select on public.store_lot_returns to authenticated;
revoke insert, update, delete on public.store_lot_returns from anon, authenticated;

-- → {status: ok|forbidden|not_found|closed|invalid|too_many, returned, remaining, closed}
create or replace function public.store_lot_return(p_lot bigint, p_qty int, p_note text default '')
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare l store_lots; rem int; it text; un text; pid uuid; who text := coalesce(public.my_name(), 'مەخزەن');
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  select * into l from store_lots where id = p_lot for update;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if l.closed_at is not null then return jsonb_build_object('status', 'closed'); end if;
  rem := l.qty - l.given;
  if p_qty is null or p_qty < 1 then return jsonb_build_object('status', 'invalid'); end if;
  if p_qty > rem then return jsonb_build_object('status', 'too_many', 'remaining', rem); end if;

  insert into store_lot_returns (lot_id, qty, note, by_name)
  values (p_lot, p_qty, left(btrim(coalesce(p_note, '')), 200), who);
  if p_qty = rem then
    -- هەمووی گەڕایەوە ← بەشەکە دادەخرێت
    update store_lots set closed_at = now(), closed_by = who, returned = back + rem where id = p_lot;
  else
    update store_lots set qty = qty - p_qty, back = back + p_qty where id = p_lot;
  end if;

  select i.name, i.unit into it, un from store_items i where i.id = l.item_id;
  for pid in select p.id from profiles p where p.worker_id = l.holder and p.role in ('supervisor', 'worker') loop
    insert into push_outbox (user_id, key, title, body)
    values (pid, 'lot-ret-' || currval('store_lot_returns_id_seq'), '📦 ' || it || ' گەڕایەوە بۆ مەخزەن',
            p_qty || ' ' || un || ' ' || it || ' لە لای تۆوە وەرگیرایەوە بۆ مەخزەن • '
            || case when p_qty = rem then 'هیچ لات نەماوە' else 'ماوە لات: ' || (rem - p_qty) end
            || ' • ' || who)
    on conflict (user_id, key) do nothing;
  end loop;
  return jsonb_build_object('status', 'ok', 'returned', p_qty, 'remaining', rem - p_qty, 'closed', p_qty = rem);
end;
$$;
revoke all on function public.store_lot_return(bigint, int, text) from public, anon;
grant execute on function public.store_lot_return(bigint, int, text) to authenticated;

-- داخستن: ماوەکە + ئەوەی پێشتر گەڕاوەتەوە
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
  if l.qty - l.given > 0 then
    insert into store_lot_returns (lot_id, qty, note, by_name)
    values (p_lot, l.qty - l.given, 'داخستن', public.my_name());
  end if;
  update store_lots set closed_at = now(), closed_by = public.my_name(), returned = back + qty - given where id = p_lot;
  return jsonb_build_object('status', 'ok', 'returned', l.qty - l.given);
end;
$$;
revoke all on function public.store_lot_close(bigint) from public, anon;
grant execute on function public.store_lot_close(bigint) to authenticated;

-- لیست: «taken» = ئەوەی لە سەرەتاوە درا بە چاودێر (qty + back)
drop function if exists public.store_lots_list(int);
create function public.store_lots_list(p_days int default 60)
returns table (id bigint, item_id bigint, item text, unit text, holder bigint, holder_name text, qty int, given int,
               remaining int, note text, by_name text, at timestamptz, closed_at timestamptz, closed_by text,
               returned int, mine boolean, taken int, back int)
language sql stable security definer
set search_path = public
as $$
  select l.id, l.item_id, i.name, i.unit, l.holder, w.name, l.qty, l.given,
         case when l.closed_at is null then l.qty - l.given else 0 end,
         l.note, l.by_name, l.at, l.closed_at, l.closed_by, l.returned,
         l.holder = public.my_staff_id(), l.qty + l.back, l.back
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

create or replace function public.store_lot_returns_list(p_lot bigint)
returns table (id bigint, qty int, note text, by_name text, at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.qty, r.note, r.by_name, r.at
    from store_lot_returns r join store_lots l on l.id = r.lot_id
   where r.lot_id = p_lot and (public.is_store_keeper() or l.holder = public.my_staff_id())
   order by r.at desc;
$$;
revoke all on function public.store_lot_returns_list(bigint) from public, anon;
grant execute on function public.store_lot_returns_list(bigint) to authenticated;

-- ── ٢. وەسڵی هاتن ──
alter table public.store_moves add column if not exists receipt_no text check (receipt_no is null or length(receipt_no) <= 60);
alter table public.store_moves add column if not exists supplier text check (supplier is null or length(supplier) <= 120);
alter table public.store_moves add column if not exists photo text check (photo is null or length(photo) <= 200);

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('store', 'store', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;
drop policy if exists store_upload on storage.objects;
drop policy if exists store_read on storage.objects;
drop policy if exists store_update on storage.objects;
create policy store_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'store' and public.is_store_keeper());
create policy store_update on storage.objects for update to authenticated
  using (bucket_id = 'store' and public.is_store_keeper());
create policy store_read on storage.objects for select to authenticated
  using (bucket_id = 'store' and public.is_store_keeper());

drop function if exists public.store_receive(bigint, numeric, numeric, text);
create or replace function public.store_receive(p_item bigint, p_qty numeric, p_cost numeric default null,
                                                p_note text default '', p_receipt text default null,
                                                p_supplier text default null, p_photo text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000000 then return 'invalid'; end if;
  if not exists (select 1 from store_items where id = p_item and active) then return 'not_found'; end if;
  if p_photo is not null and p_photo !~ '^receipts/[A-Za-z0-9_\-/.]{1,180}$' then return 'invalid'; end if;
  insert into store_moves (item_id, kind, qty, cost, note, by_name, receipt_no, supplier, photo)
  values (p_item, 'in', round(p_qty, 1), nullif(p_cost, 0), left(btrim(coalesce(p_note, '')), 200), public.my_name(),
          nullif(left(btrim(coalesce(p_receipt, '')), 60), ''), nullif(left(btrim(coalesce(p_supplier, '')), 120), ''),
          p_photo);
  return 'ok';
end;
$$;
revoke all on function public.store_receive(bigint, numeric, numeric, text, text, text, text) from public, anon;
grant execute on function public.store_receive(bigint, numeric, numeric, text, text, text, text) to authenticated;

-- لیستی هاتنەکان (بۆ ڕاپۆرت): کەی، چی، چەند، نرخ، وەسڵ، دابینکەر، وێنە
create or replace function public.store_receipts(p_from date, p_to date)
returns table (id bigint, at timestamptz, work_date date, item_id bigint, item text, unit text, kind text, qty numeric,
               cost numeric, receipt_no text, supplier text, photo text, note text, by_name text)
language sql stable security definer
set search_path = public
as $$
  select m.id, m.at, m.work_date, m.item_id, i.name, i.unit, i.kind, m.qty, m.cost, m.receipt_no, m.supplier,
         m.photo, m.note, m.by_name
    from store_moves m join store_items i on i.id = m.item_id
   where public.is_store_keeper() and m.kind = 'in'
     and m.work_date between p_from and p_to
   order by m.at desc
   limit 1000;
$$;
revoke all on function public.store_receipts(date, date) from public, anon;
grant execute on function public.store_receipts(date, date) to authenticated;
