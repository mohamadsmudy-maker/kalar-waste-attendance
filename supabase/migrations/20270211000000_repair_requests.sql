-- 🔧 داواکاری چاککردنەوە: شۆفێر دەینێرێت ← وەرشە دەیبینێت ← قبوڵ / ڕەتکردنەوە (بە هۆ) ← چاککردنەوە
-- هەموو هەنگاوێک لە مێژوودا دەمێنێتەوە و ئەدمین + شۆفێر ئاگادار دەکرێنەوە.
-- تێبینی: چاککردنەوە کۆنەکان (پێش ئەم گۆڕانکارییە) req_state = accepted ـیان هەیە، ئاگادارکردنەوەیان بۆ نانێردرێت.

alter table public.vehicle_repairs
  add column if not exists req_state    text not null default 'accepted',
  add column if not exists urgent       boolean not null default false,
  add column if not exists seen_at      timestamptz,
  add column if not exists seen_by      text,
  add column if not exists decided_at   timestamptz,
  add column if not exists decided_by   text,
  add column if not exists reject_reason text,
  add column if not exists reject_note  text;

do $$
declare c text;
begin
  for c in select conname from pg_constraint
            where conrelid = 'public.vehicle_repairs'::regclass and contype = 'c'
              and pg_get_constraintdef(oid) like '%status%open%done%' loop
    execute format('alter table public.vehicle_repairs drop constraint %I', c);
  end loop;
  alter table public.vehicle_repairs add constraint vehicle_repairs_status_check
    check (status in ('open', 'done', 'rejected'));
  if not exists (select 1 from pg_constraint where conname = 'vehicle_repairs_req_check') then
    alter table public.vehicle_repairs add constraint vehicle_repairs_req_check
      check (req_state in ('new', 'seen', 'accepted', 'rejected')
             and (reject_reason is null or reject_reason in ('outside', 'no_parts', 'other'))
             and length(coalesce(reject_note, '')) <= 300);
  end if;
end $$;

-- ── مێژووی هەنگاوەکان ──
create table if not exists public.vehicle_repair_events (
  id        bigserial primary key,
  repair_id bigint not null references public.vehicle_repairs(id) on delete cascade,
  at        timestamptz not null default now(),
  kind      text not null check (kind in ('created', 'seen', 'accepted', 'rejected', 'done', 'reopened')),
  by_name   text,
  note      text
);
create index if not exists vehicle_repair_events_idx on public.vehicle_repair_events (repair_id, at);
alter table public.vehicle_repair_events enable row level security;
drop policy if exists vre_read on public.vehicle_repair_events;
create policy vre_read on public.vehicle_repair_events for select to authenticated
  using (public.is_workshop() or exists (select 1 from public.vehicle_repairs r
                                          where r.id = repair_id and public.can_vehicle(r.vehicle_id)));
revoke all on public.vehicle_repair_events from anon;
grant select on public.vehicle_repair_events to authenticated;

create or replace function public.repair_reason_label(p text)
returns text
language sql immutable
as $$
  select case p when 'outside' then 'پێویستە ببرێتە دەرەوە'
                when 'no_parts' then 'ئەشیا دەست ناکەوێت'
                when 'other' then 'هۆی تر' else coalesce(p, '') end;
$$;

-- ── پێش تۆمارکردن: دۆخی داواکاری ──
create or replace function public.vehicle_repairs_request_trg()
returns trigger
language plpgsql
set search_path = public
as $$
begin
  if tg_op = 'INSERT' then
    if not public.is_workshop() then
      new.req_state := 'new';
      new.seen_at := null; new.seen_by := null; new.decided_at := null; new.decided_by := null;
      new.reject_reason := null; new.reject_note := null;
    end if;
    return new;
  end if;
  if not public.is_workshop() then
    -- شۆفێر ناتوانێت دۆخی وەرشە بگۆڕێت
    new.req_state := old.req_state; new.seen_at := old.seen_at; new.seen_by := old.seen_by;
    new.decided_at := old.decided_at; new.decided_by := old.decided_by;
    new.reject_reason := old.reject_reason; new.reject_note := old.reject_note;
    return new;
  end if;
  -- تەواوکردنی چاککردنەوە = قبوڵکراوە
  if new.status = 'done' and old.status <> 'done' and new.req_state in ('new', 'seen') then
    new.req_state := 'accepted';
    new.decided_at := coalesce(new.decided_at, now());
    new.decided_by := coalesce(new.decided_by, public.my_name());
  end if;
  return new;
end;
$$;
drop trigger if exists vehicle_repairs_request on public.vehicle_repairs;
create trigger vehicle_repairs_request before insert or update on public.vehicle_repairs
  for each row execute function public.vehicle_repairs_request_trg();

-- ── دوای تۆمارکردن: مێژوو + ئاگادارکردنەوە ──
create or replace function public.vehicle_repairs_events_trg()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare vname text; wk bigint; actor text := coalesce(public.my_name(), 'سیستەم');
        reason text;
begin
  select v.name || coalesce(' (' || v.plate || ')', '') into vname from public.vehicles v where v.id = new.vehicle_id;
  wk := public.receipt_vehicle_driver(new.vehicle_id);

  if tg_op = 'INSERT' then
    insert into public.vehicle_repair_events (repair_id, kind, by_name, note)
    values (new.id, 'created', coalesce(new.created_by_name, actor), left(coalesce(new.description, ''), 300));
    if new.req_state = 'new' then
      insert into public.push_outbox (user_id, key, title, body)
      select p.id, 'rq-n-' || new.id,
             case when new.urgent then '🚨 داواکاری چاککردنەوەی بەپەلە' else '🔧 داواکاری چاککردنەوەی نوێ' end,
             format('%s • %s • لە لایەن %s', coalesce(vname, ''), left(coalesce(new.description, ''), 120),
                    coalesce(new.created_by_name, actor))
        from public.profiles p
       where (p.role = 'admin' or (p.role = 'supervisor' and p.workshop)) and p.id is distinct from auth.uid()
      on conflict (user_id, key) do nothing;
    end if;
    return new;
  end if;

  if old.req_state is distinct from new.req_state then
    if new.req_state = 'seen' then
      insert into public.vehicle_repair_events (repair_id, kind, by_name) values (new.id, 'seen', coalesce(new.seen_by, actor));
      insert into public.push_outbox (user_id, key, title, body)
      select r, 'rq-s-' || new.id, '👀 وەرشە داواکارییەکەت بینی',
             format('%s • %s • %s', coalesce(vname, ''), left(coalesce(new.description, ''), 100), coalesce(new.seen_by, actor))
        from (select new.created_by union select public.receipt_recipients(wk)) t(r)
       where r is not null and r is distinct from auth.uid()
      on conflict (user_id, key) do nothing;
    elsif new.req_state = 'accepted' then
      insert into public.vehicle_repair_events (repair_id, kind, by_name) values (new.id, 'accepted', coalesce(new.decided_by, actor));
      insert into public.push_outbox (user_id, key, title, body)
      select r, 'rq-d-' || new.id, '✅ داواکاری چاککردنەوە قبوڵ کرا',
             format('%s • %s • %s', coalesce(vname, ''), left(coalesce(new.description, ''), 100), coalesce(new.decided_by, actor))
        from (select new.created_by union select public.receipt_recipients(wk)
              union select id from public.profiles where role = 'admin') t(r)
       where r is not null and r is distinct from auth.uid()
      on conflict (user_id, key) do nothing;
    elsif new.req_state = 'rejected' then
      reason := public.repair_reason_label(new.reject_reason)
                || case when coalesce(new.reject_note, '') = '' then '' else ' — ' || new.reject_note end;
      insert into public.vehicle_repair_events (repair_id, kind, by_name, note)
      values (new.id, 'rejected', coalesce(new.decided_by, actor), reason);
      insert into public.push_outbox (user_id, key, title, body)
      select r, 'rq-d-' || new.id, '⛔ داواکاری چاککردنەوە ڕەتکرایەوە',
             format('%s • %s • %s', coalesce(vname, ''), left(coalesce(new.description, ''), 80), reason)
        from (select new.created_by union select public.receipt_recipients(wk)
              union select id from public.profiles where role = 'admin') t(r)
       where r is not null and r is distinct from auth.uid()
      on conflict (user_id, key) do nothing;
    end if;
  end if;

  if old.status is distinct from new.status then
    if new.status = 'done' then
      insert into public.vehicle_repair_events (repair_id, kind, by_name, note)
      values (new.id, 'done', coalesce(new.done_by_name, actor), left(coalesce(new.work, ''), 300));
    elsif old.status = 'done' and new.status = 'open' then
      insert into public.vehicle_repair_events (repair_id, kind, by_name) values (new.id, 'reopened', actor);
    end if;
  end if;
  return new;
end;
$$;
revoke all on function public.vehicle_repairs_events_trg() from public, anon, authenticated;
drop trigger if exists vehicle_repairs_events on public.vehicle_repairs;
create trigger vehicle_repairs_events after insert or update on public.vehicle_repairs
  for each row execute function public.vehicle_repairs_events_trg();

-- ── وەرشە: بینیم ──
create or replace function public.repair_mark_seen(p_id bigint)
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_workshop() then raise exception 'تەنها وەرشە'; end if;
  update public.vehicle_repairs
     set req_state = 'seen', seen_at = now(), seen_by = public.my_name()
   where id = p_id and req_state = 'new';
end;
$$;

-- ── وەرشە: قبوڵ / ڕەتکردنەوە ──
create or replace function public.repair_decide(p_id bigint, p_decision text, p_reason text default null, p_note text default null)
returns void
language plpgsql security definer
set search_path = public
as $$
declare r public.vehicle_repairs; n text := nullif(btrim(coalesce(p_note, '')), '');
begin
  if not public.is_workshop() then raise exception 'تەنها وەرشە'; end if;
  select * into r from public.vehicle_repairs where id = p_id for update;
  if not found then raise exception 'داواکاری نەدۆزرایەوە'; end if;
  if r.status = 'done' then raise exception 'ئەم چاککردنەوەیە تەواو بووە'; end if;
  if p_decision = 'accept' then
    update public.vehicle_repairs
       set req_state = 'accepted', status = 'open', decided_at = now(), decided_by = public.my_name(),
           reject_reason = null, reject_note = null,
           seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, public.my_name())
     where id = p_id;
  elsif p_decision = 'reject' then
    if p_reason is null or p_reason not in ('outside', 'no_parts', 'other') then raise exception 'هۆی ڕەتکردنەوە دیاری بکە'; end if;
    if p_reason = 'other' and (n is null or length(n) < 2) then raise exception 'هۆکەی بنووسە'; end if;
    update public.vehicle_repairs
       set req_state = 'rejected', status = 'rejected', decided_at = now(), decided_by = public.my_name(),
           reject_reason = p_reason, reject_note = left(n, 300),
           seen_at = coalesce(seen_at, now()), seen_by = coalesce(seen_by, public.my_name())
     where id = p_id;
  else
    raise exception 'بڕیار نادروستە';
  end if;
end;
$$;

-- ── لیستی داواکاری + مێژوو (وەرشە/ئەدمین: هەموو · شۆفێر: تەنها سەیارەکەی خۆی) ──
drop function if exists public.repair_requests(bigint, integer);
create function public.repair_requests(p_vehicle bigint default null, p_limit int default 200)
returns table (id bigint, vehicle_id bigint, vehicle text, plate text, driver text, work_date date, status text,
               req_state text, urgent boolean, description text, work text, kind text, cost numeric,
               created_by_name text, created_at timestamptz, seen_at timestamptz, seen_by text,
               decided_at timestamptz, decided_by text, reject_reason text, reject_note text,
               done_at timestamptz, done_by_name text, events jsonb)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name, v.plate, w.name, r.work_date, r.status, r.req_state, r.urgent,
         r.description, r.work, r.kind, r.cost, r.created_by_name, r.created_at, r.seen_at, r.seen_by,
         r.decided_at, r.decided_by, r.reject_reason, r.reject_note, r.done_at, r.done_by_name,
         coalesce((select jsonb_agg(jsonb_build_object('at', e.at, 'kind', e.kind, 'by', e.by_name, 'note', e.note)
                                    order by e.at, e.id)
                     from public.vehicle_repair_events e where e.repair_id = r.id), '[]'::jsonb)
    from public.vehicle_repairs r
    join public.vehicles v on v.id = r.vehicle_id
    left join public.workers w on w.id = v.driver_id
   where (public.is_workshop() or public.can_vehicle(r.vehicle_id))
     and (p_vehicle is null or r.vehicle_id = p_vehicle)
   order by (r.req_state = 'new') desc, (r.req_state = 'seen') desc, r.created_at desc
   limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;

do $$
declare f text;
begin
  foreach f in array array['repair_mark_seen(bigint)', 'repair_decide(bigint, text, text, text)',
                           'repair_requests(bigint, integer)'] loop
    execute format('revoke all on function public.%s from public, anon', f);
    execute format('grant execute on function public.%s to authenticated', f);
  end loop;
end $$;
