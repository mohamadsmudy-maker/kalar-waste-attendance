-- 🔧 بەرپرسی وەرشە: لە ئیدارە (ستاف) هەڵدەبژێردرێت، نەک تەنها چاودێر.
-- هەمان شێوەی بەرپرسی مەخزەن (20270116): ستاف ئەکاونتی ڕۆڵی «worker»ـی هەیە،
-- بۆیە is_workshop و set_workshop هەردوو ڕۆڵ قبوڵ دەکەن.

create or replace function public.is_workshop()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.profiles
                  where id = auth.uid() and role in ('supervisor', 'worker') and workshop);
$$;

create or replace function public.set_workshop(p_profile uuid, p_on boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  update profiles set workshop = coalesce(p_on, false)
   where id = p_profile and role in ('supervisor', 'worker');
  if not found then return 'not_found'; end if;
  return 'ok';
end;
$$;

-- لیست: هەموو ستافی چالاک (بە ئەکاونت یان بێ ئەکاونت) + هەر کەسێکی تر کە ئێستا بەرپرسە
drop function if exists public.workshop_staff();
create function public.workshop_staff()
returns table (id uuid, worker_id bigint, name text, title text, workshop boolean, staff boolean)
language sql stable security definer
set search_path = public
as $$
  select p.id, w.id, coalesce(w.name, p.name, p.phone), w.title,
         coalesce(p.workshop, false), true
    from public.workers w
    left join public.profiles p on p.worker_id = w.id and p.role in ('supervisor', 'worker')
   where public.is_admin() and w.active and w.job = 'staff'
  union all
  select p.id, w.id, coalesce(w.name, p.name, p.phone), w.title, true, false
    from public.profiles p
    left join public.workers w on w.id = p.worker_id
   where public.is_admin() and p.workshop and p.role in ('supervisor', 'worker')
     and coalesce(w.job, '') <> 'staff'
   order by 5 desc, 3;
$$;
revoke all on function public.workshop_staff() from public, anon;
grant execute on function public.workshop_staff() to authenticated;

-- ئاگادارکردنەوەی داواکاری نوێ: بەرپرسی وەرشە لە هەردوو ڕۆڵ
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
       where (p.role = 'admin' or (p.role in ('supervisor', 'worker') and p.workshop)) and p.id is distinct from auth.uid()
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
