-- 💰 دانی مووچە بە سکانی QR: پێدەر (ئەدمین یان کەسێکی دیاریکراو وەک ڕزگار و نەبەرد)
-- کارتی کرێکار سکان دەکات ← تۆمار دەکرێت ← لە ئێکسڵی مووچە ✓ی سەوز لە شوێنی ئیمزا
-- و ئاگادارکردنەوە بۆ کارمەندەکە دەچێت.

alter table public.profiles add column if not exists payer boolean not null default false;

create or replace function public.is_payer()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.profiles
                  where id = auth.uid() and role in ('supervisor', 'worker') and payer);
$$;
revoke all on function public.is_payer() from public, anon;
grant execute on function public.is_payer() to authenticated;

create or replace function public.set_payer(p_profile uuid, p_on boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  update profiles set payer = coalesce(p_on, false)
   where id = p_profile and role in ('supervisor', 'worker');
  if not found then return 'not_found'; end if;
  return 'ok';
end;
$$;
revoke all on function public.set_payer(uuid, boolean) from public, anon;
grant execute on function public.set_payer(uuid, boolean) to authenticated;

-- لیست بۆ ئەدمین: ستافی چالاک + هەر کەسێکی تر کە ئێستا پێدەرە
create or replace function public.payers()
returns table(id uuid, worker_id bigint, name text, title text, payer boolean)
language sql stable security definer
set search_path = public
as $$
  select p.id, w.id, coalesce(w.name, p.name, p.phone), w.title, coalesce(p.payer, false)
    from public.workers w
    left join public.profiles p on p.worker_id = w.id and p.role in ('supervisor', 'worker')
   where public.is_admin() and w.active and w.job = 'staff'
  union all
  select p.id, w.id, coalesce(w.name, p.name, p.phone), w.title, true
    from public.profiles p
    left join public.workers w on w.id = p.worker_id
   where public.is_admin() and p.payer and p.role in ('supervisor', 'worker')
     and coalesce(w.job, '') <> 'staff'
   order by 5 desc, 3;
$$;
revoke all on function public.payers() from public, anon;
grant execute on function public.payers() to authenticated;

create table if not exists public.salary_payouts (
  id bigint generated always as identity primary key,
  month date not null,
  worker_id bigint not null references public.workers(id) on delete cascade,
  amount numeric,
  scanned boolean not null default true,
  paid_at timestamptz not null default now(),
  paid_by uuid default auth.uid(),
  paid_by_name text,
  unique (month, worker_id)
);
alter table public.salary_payouts enable row level security;
drop policy if exists salary_payouts_read on public.salary_payouts;
create policy salary_payouts_read on public.salary_payouts for select to authenticated
  using (public.is_payer() or worker_id = public.my_worker_id());
revoke all on public.salary_payouts from anon;
revoke insert, update, delete on public.salary_payouts from authenticated;
grant select on public.salary_payouts to authenticated;

-- بڕی مووچە تەنها لە مانگی داخراو (وێنەی مووچە) وەردەگیرێت
create or replace function public.pay_amount(p_worker bigint, p_month date)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select sum((x->>'net')::numeric)
    from public.closed_months c, jsonb_array_elements(c.payroll) x
   where c.month = date_trunc('month', p_month)::date
     and (x->>'worker_id')::bigint = p_worker;
$$;
revoke all on function public.pay_amount(bigint, date) from public, anon, authenticated;

create or replace function public.pay_lookup(p_code text, p_month date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; r record; m date := date_trunc('month', p_month)::date; p record;
begin
  if not public.is_payer() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
  elsif c ~ '^[0-9]{1,12}$' then
    n := c::bigint;               -- هەڵبژاردن بە دەست (بێ سکان)
  else
    return jsonb_build_object('status', 'unknown');
  end if;
  select w.id, w.name, w.job, w.title, w.team, w.active into r from workers w where w.id = n;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  select s.paid_at, s.paid_by_name, s.amount into p from salary_payouts s where s.month = m and s.worker_id = n;
  return jsonb_build_object(
    'status', case when r.active then 'ok' else 'inactive' end,
    'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team,
    'closed', public.month_closed(m),
    'amount', public.pay_amount(n, m),
    'paid_at', p.paid_at, 'paid_by', p.paid_by_name);
end;
$$;
revoke all on function public.pay_lookup(text, date) from public, anon;
grant execute on function public.pay_lookup(text, date) to authenticated;

create or replace function public.pay_record(p_worker bigint, p_month date, p_scanned boolean default true)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare m date := date_trunc('month', p_month)::date; amt numeric; who text; pid uuid; nm text;
        mon text[] := array['کانوونی دووەم','شوبات','ئازار','نیسان','ئایار','حوزەیران','تەممووز','ئاب','ئەیلوول','تشرینی یەکەم','تشرینی دووەم','کانوونی یەکەم'];
        lbl text; nid bigint;
begin
  if not public.is_payer() then return jsonb_build_object('status', 'forbidden'); end if;
  select w.name into nm from workers w where w.id = p_worker;
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if m > date_trunc('month', now() + interval '1 month')::date or m < date '2020-01-01' then
    return jsonb_build_object('status', 'invalid');
  end if;
  if exists (select 1 from salary_payouts where month = m and worker_id = p_worker) then
    return jsonb_build_object('status', 'already');
  end if;
  amt := public.pay_amount(p_worker, m);
  who := coalesce(public.my_name(), 'سیستەم');
  insert into salary_payouts(month, worker_id, amount, scanned, paid_by, paid_by_name)
  values (m, p_worker, amt, coalesce(p_scanned, false), auth.uid(), who)
  returning salary_payouts.id into nid;

  lbl := mon[extract(month from m)::int] || ' ' || extract(year from m)::int;
  for pid in select pr.id from profiles pr where pr.worker_id = p_worker and pr.role in ('worker', 'supervisor') loop
    insert into push_outbox(user_id, key, title, body)
    values (pid, 'pay-' || nid, '💰 مووچەکەت وەرگیرا',
            'مووچەی ' || lbl
            || case when amt is not null then ': ' || to_char(round(amt), 'FM999,999,999,990') || ' دینار' else '' end
            || ' • پێدەر: ' || who || '. ئەگەر تۆ وەرتنەگرتووە، دەستبەجێ ئاگاداری ئیدارە بکەرەوە.')
    on conflict (user_id, key) do nothing;
  end loop;

  insert into audit_log(actor, actor_name, tbl, action, worker_id, summary, new_row)
  values (auth.uid(), who, 'salary_payouts', 'insert', p_worker, 'مووچە درا: ' || nm || ' • ' || lbl,
          jsonb_build_object('month', m, 'amount', amt, 'scanned', coalesce(p_scanned, false)));
  return jsonb_build_object('status', 'ok', 'id', nid, 'amount', amt);
end;
$$;
revoke all on function public.pay_record(bigint, date, boolean) from public, anon;
grant execute on function public.pay_record(bigint, date, boolean) to authenticated;

-- هەڵوەشاندنەوە: ئەدمین هەمیشە، پێدەر تەنها تۆماری خۆی لە ماوەی یەک کاتژمێردا
create or replace function public.pay_undo(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare r record;
begin
  if not public.is_payer() then return 'forbidden'; end if;
  select * into r from salary_payouts where id = p_id;
  if not found then return 'not_found'; end if;
  if not public.is_admin() and (r.paid_by is distinct from auth.uid() or r.paid_at < now() - interval '1 hour') then
    return 'late';
  end if;
  delete from salary_payouts where id = p_id;
  insert into audit_log(actor, actor_name, tbl, action, worker_id, summary, old_row)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'salary_payouts', 'delete', r.worker_id,
          'هەڵوەشاندنەوەی تۆماری مووچە', to_jsonb(r));
  return 'ok';
end;
$$;
revoke all on function public.pay_undo(bigint) from public, anon;
grant execute on function public.pay_undo(bigint) to authenticated;

create or replace function public.pay_list(p_month date)
returns table(id bigint, worker_id bigint, name text, team text, amount numeric, scanned boolean,
              paid_at timestamptz, paid_by text, mine boolean)
language sql stable security definer
set search_path = public
as $$
  select s.id, s.worker_id, w.name, w.team, s.amount, s.scanned, s.paid_at, s.paid_by_name,
         s.paid_by = auth.uid()
    from public.salary_payouts s join public.workers w on w.id = s.worker_id
   where public.is_payer() and s.month = date_trunc('month', p_month)::date
   order by s.paid_at desc;
$$;
revoke all on function public.pay_list(date) from public, anon;
grant execute on function public.pay_list(date) to authenticated;

-- ژمارەی کەسانی مووچەخۆری مانگ (بۆ «X لە Y»)
create or replace function public.pay_expected(p_month date)
returns int
language sql stable security definer
set search_path = public
as $$
  select case when not public.is_payer() then 0 else
    coalesce(nullif((select count(distinct (x->>'worker_id')::bigint)::int
                from public.closed_months c, jsonb_array_elements(c.payroll) x
               where c.month = date_trunc('month', p_month)::date), 0),
             (select count(*)::int from public.workers where active)) end;
$$;
revoke all on function public.pay_expected(date) from public, anon;
grant execute on function public.pay_expected(date) to authenticated;
