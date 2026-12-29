-- 20270317000000_pickup_qr.sql
--
-- 🪪 دوو QR بۆ سەرپەرشتیار (ستافی ئیدارە):
--   ١. «بۆ خۆم»: هەمان QR ـی ناسنامەی کارمەند (KW:<ژمارە>)، دوای بەستنەوەی ئەکاونتەکەی بە تۆماری کارمەندەکەی.
--   ٢. «بۆ لایەنی تر»: سەرپەرشتیار ناوی لایەنەکە دەنووسێت و QR ـێکی KP:<ژمارە> دروست دەبێت (٣٠ ڕۆژ).
--      مەخزەندار سکانی دەکات: کەرەستەکە بە ناوی سەرپەرشتیارەوە دەدرێت و «بۆ: <لایەن>» لە تێبینیدا دەنووسرێت.
--   سەرپەرشتیاریش وەک کارمەندان وەرگرتنەکانی خۆی پشتڕاست دەکاتەوە («وەرگرتنەکانم») و کەرەستەکانی دەبینێت.
--   my_staff_id() نەگۆڕدرا (سەرپەرشتیار لە زۆر شوێندا وەک کارمەند هەژمار نەکرێت)؛ my_own_staff_id() تەنها لێرە.

-- کارمەندی بەستراو بە ئەکاونتی ئێستا، سەرپەرشتیاریش
create or replace function public.my_own_staff_id()
returns bigint
language sql stable security definer
set search_path = public
as $$ select worker_id from public.profiles where id = auth.uid() and role in ('worker', 'supervisor', 'admin'); $$;
revoke all on function public.my_own_staff_id() from public, anon;
grant execute on function public.my_own_staff_id() to authenticated;

create table if not exists public.pickup_tickets (
  id          bigserial primary key,
  worker_id   bigint not null references public.workers(id) on delete cascade,
  party       text not null check (length(btrim(party)) between 2 and 120),
  created_by  uuid default auth.uid(),
  created_at  timestamptz not null default now()
);
create index if not exists pickup_tickets_worker_idx on public.pickup_tickets (worker_id, created_at desc);
alter table public.pickup_tickets enable row level security;
revoke all on public.pickup_tickets from anon, authenticated;

-- QR ـی «بۆ لایەنی تر» → {"status": "ok", "id", "party"} | forbidden | no_staff | invalid
-- هەمان لایەن لە ٣٠ ڕۆژدا هەمان QR ـە (دووبارە دروست نابێتەوە)
create or replace function public.pickup_ticket(p_party text)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  v_party text := regexp_replace(btrim(coalesce(p_party, '')), '\s+', ' ', 'g');
  v_staff bigint := public.my_own_staff_id();
  r public.pickup_tickets;
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;
  if v_staff is null then
    return jsonb_build_object('status', 'no_staff');
  end if;
  if length(v_party) not between 2 and 120 then
    return jsonb_build_object('status', 'invalid');
  end if;
  select * into r from public.pickup_tickets t
   where t.worker_id = v_staff and lower(t.party) = lower(v_party) and t.created_at > now() - interval '25 days'
   order by t.created_at desc limit 1;
  if not found then
    insert into public.pickup_tickets (worker_id, party) values (v_staff, v_party) returning * into r;
  end if;
  return jsonb_build_object('status', 'ok', 'id', r.id, 'party', r.party, 'at', r.created_at);
end;
$$;
revoke all on function public.pickup_ticket(text) from public, anon;
grant execute on function public.pickup_ticket(text) to authenticated;

-- لایەنەکانی پێشوو (بۆ هەڵبژاردنی خێرا)
create or replace function public.my_pickup_parties()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(x.party order by x.at desc), '[]'::jsonb)
    from (select t.party, max(t.created_at) at from public.pickup_tickets t
           where public.is_admin() and t.worker_id = public.my_own_staff_id()
           group by t.party order by 2 desc limit 20) x;
$$;
revoke all on function public.my_pickup_parties() from public, anon;
grant execute on function public.my_pickup_parties() to authenticated;

-- ── وەرگرتنەکان: سەرپەرشتیاری بەستراو بە کارمەندێک خۆی پشتڕاستی دەکاتەوە ──
create or replace function public.receipt_has_app(p_worker bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where worker_id = p_worker and role in ('worker', 'supervisor', 'admin'));
$$;

create or replace function public.receipt_recipients(p_worker bigint)
returns setof uuid
language sql stable security definer
set search_path = public
as $$
  select p.id from public.profiles p
   where p.worker_id = p_worker and p.role in ('worker', 'supervisor', 'admin')
  union
  select st.user_id from public.supervisor_teams st
    join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
    join public.workers w on w.id = p_worker and w.team = st.team
   where not public.receipt_has_app(p_worker);
$$;

create or replace function public.receipt_can(p_worker bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select p_worker is not null and (
    p_worker = public.my_own_staff_id()
    or (not public.receipt_has_app(p_worker)
        and exists (select 1 from public.workers w
                      join public.supervisor_teams st on st.team = w.team and st.user_id = auth.uid()
                      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                     where w.id = p_worker)));
$$;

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
           m.confirm_worker, w.name, m.confirm_worker = public.my_own_staff_id(),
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
           r.confirm_worker, w.name, r.confirm_worker = public.my_own_staff_id(),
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

-- کەرەستەکانی لای خۆم
create or replace function public.my_equipment()
returns table (id bigint, item text, qty int, given_on date, returned_on date, note text, given_by text)
language sql stable security definer
set search_path = public
as $$
  select e.id, e.item, e.qty, e.given_on, e.returned_on, e.note, e.created_by
    from public.worker_equipment e
   where e.worker_id = public.my_own_staff_id()
   order by (e.returned_on is null) desc, e.given_on desc, e.id desc
   limit 200;
$$;

-- ── مەخزەن: سکانی QR ـی «بۆ لایەنی تر» ──
create or replace function public.store_lookup(p_code text)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; r record;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := public.badge_worker(substring(c from '[0-9]+$')::bigint);
    select w.id, w.name, w.job, w.title, w.team, w.active, w.photo into r from workers w where w.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team);
  -- 📦 «بۆ لایەنی تر»: QR ـی سەرپەرشتیار بە ناوی ئەو لایەنەی کەرەستەکەی بۆ دەبات
  elsif c ~ '^KP[:\-]0*[0-9]{1,12}$' then
    select t.id, t.party, t.created_at, w.id wid, w.name, w.job, w.title, w.team, w.active into r
      from pickup_tickets t join workers w on w.id = t.worker_id
     where t.id = substring(c from '[0-9]+$')::bigint;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    if r.created_at < now() - interval '30 days' then return jsonb_build_object('status', 'expired'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.wid, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team,
                              'for', r.party, 'ticket', r.id);
  elsif c ~ '^KV[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select v.id, v.name, v.plate, v.active into r from vehicles v where v.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'vehicle',
                              'id', r.id, 'name', r.name, 'plate', r.plate,
                              'driver', (select w.name from workers w where w.id = public.receipt_vehicle_driver(r.id)));
  end if;
  return jsonb_build_object('status', 'unknown');
end;
$$;
