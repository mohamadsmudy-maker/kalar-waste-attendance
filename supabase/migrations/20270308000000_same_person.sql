-- 👤 یەک کەس بە دوو مووچە: نیوەی لە کابیسە و نیوەی لە جادە، یان بەیانیان شۆفێر و ئێواران کرێکار.
--    دوو تۆماری هەمان کەس پێکەوە دەبەسترێن (workers.same_as = تۆمارە سەرەکییەکە)، بۆیە:
--    • یەک باج و یەک سکان: کۆی هەردوو بەشەکە پیشان دەدرێت و بە یەک جار تۆمار دەکرێت؛
--    • کارمەندەکە لە ئەپەکەیدا هەموو بەشەکان و کۆکەیان دەبینێت؛
--    • ڕۆژێک کە لە شوێنەکەی تر کاری کردووە، لە مانگی داخراویشدا «ئامادەنەبوون» نییە.
--    بڕی هیچ مووچەیەک ناگۆڕێت؛ لیستی مووچە هەر دوو ڕیزی جیایە، وەک لیستی کۆمپانیا.

alter table public.workers add column if not exists same_as bigint references public.workers(id) on delete set null;
do $$ begin
  if not exists (select 1 from pg_constraint where conname = 'workers_same_as_check') then
    alter table public.workers add constraint workers_same_as_check check (same_as <> id);
  end if;
end $$;
create index if not exists workers_same_as_idx on public.workers (same_as) where same_as is not null;
comment on column public.workers.same_as is 'هەمان کەس: ژمارەی تۆمارە سەرەکییەکە (دوو مووچە، یەک باج)';

-- ── ناوخۆیی: تۆمارە سەرەکییەکە، هەموو تۆمارەکان، باجی کۆن ─────────────
create or replace function public.person_main(p_worker bigint)
returns bigint
language sql stable security definer
set search_path = public
as $$ select coalesce(w.same_as, w.id) from public.workers w where w.id = p_worker; $$;
revoke all on function public.person_main(bigint) from public, anon, authenticated;

/* هەموو تۆمارەکانی هەمان کەس: خۆی یەکەم، پاشان سەرەکی، پاشان ئەوانی تر */
create or replace function public.person_ids(p_worker bigint)
returns bigint[]
language sql stable security definer
set search_path = public
as $$
  select case when p_worker is null then '{}'::bigint[]
              else coalesce((select array_agg(x.id order by x.id <> p_worker, x.same_as is not null, x.id)
                               from (select coalesce(w.same_as, w.id) as id from public.workers w where w.id = p_worker) k
                               join public.workers x on x.id = k.id or x.same_as = k.id),
                            array[p_worker]) end;
$$;
revoke all on function public.person_ids(bigint) from public, anon, authenticated;

/* باجی کۆنی تۆمارێکی یەکخراو (ناچالاک) ← تۆمارە سەرەکییەکە */
create or replace function public.badge_worker(p_id bigint)
returns bigint
language sql stable security definer
set search_path = public
as $$ select coalesce((select w.same_as from public.workers w where w.id = p_id and not w.active), p_id); $$;
revoke all on function public.badge_worker(bigint) from public, anon, authenticated;

-- ── بەستنەوە و جیاکردنەوە (تەنها سەرپەرشتیار) ─────────────────────────
/* سەرەکی: ئەوەی کارایە و ئەکاونتی ئەپی هەیە (ئەگەر چەند: ئەوەی کۆنترە) */
create or replace function public.link_person(p_worker bigint, p_other bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare ids bigint[]; top bigint;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if (select count(*) from workers w where w.id in (p_worker, p_other)) <> 2 then return 'not_found'; end if;
  ids := public.person_ids(p_worker);
  if p_other = any (ids) then return 'already'; end if;
  ids := ids || public.person_ids(p_other);
  select w.id into top from workers w where w.id = any (ids)
   order by w.active desc, exists (select 1 from profiles p where p.worker_id = w.id) desc, w.id limit 1;
  update workers w set same_as = nullif(top, w.id)
   where w.id = any (ids) and w.same_as is distinct from nullif(top, w.id);
  insert into audit_log(actor, actor_name, tbl, action, worker_id, summary, new_row)
  select auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'workers', 'update', top,
         'هەمان کەس، مووچەیان پێکەوە: ' || string_agg(w.name || ' (' || w.id || ')', ' + ' order by w.id <> top, w.id),
         jsonb_build_object('main', top, 'records', to_jsonb(ids))
    from workers w where w.id = any (ids);
  return 'ok';
end;
$$;
revoke all on function public.link_person(bigint, bigint) from public, anon;
grant execute on function public.link_person(bigint, bigint) to authenticated;

create or replace function public.unlink_person(p_worker bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare ids bigint[] := public.person_ids(p_worker);
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if cardinality(ids) < 2 then return 'not_found'; end if;
  -- تۆمارە سەرەکییەکە: هەموویان جیا دەبنەوە؛ ئەوانی تر: تەنها خۆی
  update workers w set same_as = null where w.same_as is not null and (w.id = p_worker or w.same_as = p_worker);
  insert into audit_log(actor, actor_name, tbl, action, worker_id, summary, old_row)
  select auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'workers', 'update', w.id,
         'جیاکرایەوە لە تۆمارەکەی تری: ' || w.name || ' (' || w.id || ')', jsonb_build_object('records', to_jsonb(ids))
    from workers w where w.id = p_worker;
  return 'ok';
end;
$$;
revoke all on function public.unlink_person(bigint) from public, anon;
grant execute on function public.unlink_person(bigint) to authenticated;

/* تۆمارەکانی یەک کەس: سەرپەرشتیار بۆ هەر کەسێک، کارمەند تەنها بۆ خۆی */
create or replace function public.person_records(p_worker bigint default null)
returns table(worker_id bigint, name text, title text, job text, team text, team_name text, active boolean, main boolean)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, coalesce(btrim(w.title), ''), w.job, w.team, coalesce(t.name, w.team), w.active, w.same_as is null
    from unnest(public.person_ids(case when public.is_admin() and p_worker is not null then p_worker
                                       else public.my_staff_id() end)) with ordinality p(id, ord)
    join public.workers w on w.id = p.id
    left join public.teams t on t.key = w.team
   order by p.ord;
$$;
revoke all on function public.person_records(bigint) from public, anon;
grant execute on function public.person_records(bigint) to authenticated;

-- ── 💰 دانی مووچە بە QR: کۆی هەموو تۆمارەکانی ئەو کەسە ─────────────────
create or replace function public.pay_amount(p_worker bigint, p_month date)
returns numeric
language sql stable security definer
set search_path = public
as $$
  select sum((x->>'net')::numeric)
    from public.closed_months c, jsonb_array_elements(c.payroll) x
   where c.month = date_trunc('month', p_month)::date
     and (x->>'worker_id')::bigint = any ((select public.person_ids(p_worker))::bigint[]);
$$;
revoke all on function public.pay_amount(bigint, date) from public, anon, authenticated;

/* بەشەکانی مووچەکە: هەر ڕیزێکی لیستی فەرمی (کار، شەفت، ڕۆژ، بڕ) */
create or replace function public.pay_parts(p_worker bigint, p_month date)
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
             'title', coalesce(nullif(btrim(coalesce(t.x->>'title', '')), ''), tm.name, ''),
             'team', coalesce(tm.name, ''),
             'shift', coalesce(nullif(t.x->>'shift', ''), 'morning'),
             'days', coalesce((t.x->>'work_days')::int, 30),
             'amount', coalesce((t.x->>'net')::numeric, 0))
           order by coalesce(nullif(t.x->>'shift', ''), 'morning') <> 'morning',
                    coalesce((t.x->>'work_days')::int, 30) desc, t.ord), '[]')
    from public.closed_months c
         cross join lateral jsonb_array_elements(c.payroll) with ordinality t(x, ord)
         left join public.teams tm on tm.key = t.x->>'team'
   where c.month = date_trunc('month', p_month)::date
     and (t.x->>'worker_id')::bigint = any ((select public.person_ids(p_worker))::bigint[]);
$$;
revoke all on function public.pay_parts(bigint, date) from public, anon, authenticated;

create or replace function public.pay_lookup(p_code text, p_month date)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; ids bigint[]; r record; m date := date_trunc('month', p_month)::date; p record;
begin
  if not public.is_payer() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
  elsif c ~ '^[0-9]{1,12}$' then
    n := c::bigint;               -- هەڵبژاردن بە دەست (بێ سکان)
  else
    return jsonb_build_object('status', 'unknown');
  end if;
  -- 👤 هەر باجێکی ئەو کەسە بێت (کۆن یان دووەم)، تۆمارە سەرەکییەکە دەکاتەوە
  select w.id, w.name, w.job, w.title, w.team into r from workers w where w.id = public.person_main(n);
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  ids := public.person_ids(r.id);
  select s.paid_at, s.paid_by_name, s.amount into p
    from salary_payouts s where s.month = m and s.worker_id = any (ids) order by s.paid_at limit 1;
  return jsonb_build_object(
    'status', case when exists (select 1 from workers w where w.id = any (ids) and w.active) then 'ok' else 'inactive' end,
    'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team,
    'closed', public.month_closed(m),
    'amount', public.pay_amount(r.id, m), 'parts', public.pay_parts(r.id, m),
    'paid_at', p.paid_at, 'paid_by', p.paid_by_name, 'paid_amount', p.amount);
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
        lbl text; nid bigint; wid bigint; ids bigint[]; prt jsonb;
begin
  if not public.is_payer() then return jsonb_build_object('status', 'forbidden'); end if;
  -- 👤 یەک تۆماری دان بۆ هەر کەسێک، بە کۆی هەموو بەشەکانی
  select w.id, w.name into wid, nm from workers w where w.id = public.person_main(p_worker);
  if not found then return jsonb_build_object('status', 'not_found'); end if;
  if m > date_trunc('month', now() + interval '1 month')::date or m < date '2020-01-01' then
    return jsonb_build_object('status', 'invalid');
  end if;
  -- دانی مووچە تەنها دوای داخستنی مانگ کارایە
  if not public.month_closed(m) then return jsonb_build_object('status', 'not_closed'); end if;
  ids := public.person_ids(wid);
  if exists (select 1 from salary_payouts where month = m and worker_id = any (ids)) then
    return jsonb_build_object('status', 'already');
  end if;
  amt := public.pay_amount(wid, m);
  prt := public.pay_parts(wid, m);
  who := coalesce(public.my_name(), 'سیستەم');
  insert into salary_payouts(month, worker_id, amount, scanned, paid_by, paid_by_name)
  values (m, wid, amt, coalesce(p_scanned, false), auth.uid(), who)
  on conflict (month, worker_id) do nothing
  returning salary_payouts.id into nid;
  if nid is null then return jsonb_build_object('status', 'already'); end if;   -- دوو پێدەر لە هەمان چرکەدا

  lbl := mon[extract(month from m)::int] || ' ' || extract(year from m)::int;
  for pid in select pr.id from profiles pr where pr.worker_id = any (ids) and pr.role in ('worker', 'supervisor') loop
    insert into push_outbox(user_id, key, title, body)
    values (pid, 'pay-' || nid, '💰 مووچەکەت وەرگیرا',
            'مووچەی ' || lbl
            || case when amt is not null then ': ' || to_char(round(amt), 'FM999,999,999,990') || ' دینار' else '' end
            || case when jsonb_array_length(prt) > 1 then
                 (select ' (' || string_agg(x->>'title' || ' ' || to_char(round((x->>'amount')::numeric), 'FM999,999,999,990'), ' + ' order by o) || ')'
                    from jsonb_array_elements(prt) with ordinality e(x, o)) else '' end
            || ' • پێدەر: ' || who || '. ئەگەر تۆ وەرتنەگرتووە، دەستبەجێ ئاگاداری ئیدارە بکەرەوە.')
    on conflict (user_id, key) do nothing;
  end loop;

  insert into audit_log(actor, actor_name, tbl, action, worker_id, summary, new_row)
  values (auth.uid(), who, 'salary_payouts', 'insert', wid, 'مووچە درا: ' || nm || ' • ' || lbl,
          jsonb_build_object('month', m, 'amount', amt, 'scanned', coalesce(p_scanned, false), 'parts', prt));
  return jsonb_build_object('status', 'ok', 'id', nid, 'amount', amt);
end;
$$;
revoke all on function public.pay_record(bigint, date, boolean) from public, anon;
grant execute on function public.pay_record(bigint, date, boolean) to authenticated;

drop function if exists public.pay_list(date);   -- ستوونی نوێ: worker_ids
create or replace function public.pay_list(p_month date)
returns table(id bigint, worker_id bigint, name text, team text, amount numeric, scanned boolean, paid_at timestamptz,
              paid_by text, mine boolean, worker_ids bigint[])
language sql stable security definer
set search_path = public
as $$
  select s.id, s.worker_id, w.name, w.team, s.amount, s.scanned, s.paid_at, s.paid_by_name,
         s.paid_by = auth.uid(), public.person_ids(s.worker_id)
    from public.salary_payouts s join public.workers w on w.id = s.worker_id
   where public.is_payer() and s.month = date_trunc('month', p_month)::date
   order by s.paid_at desc;
$$;
revoke all on function public.pay_list(date) from public, anon;
grant execute on function public.pay_list(date) to authenticated;

/* چەند کەس دەبێت مووچە وەربگرن (دوو تۆماری هەمان کەس = یەک) */
create or replace function public.pay_expected(p_month date)
returns int
language sql stable security definer
set search_path = public
as $$
  select case when not public.is_payer() then 0 else
    coalesce(nullif((select count(distinct coalesce(w.same_as, (x->>'worker_id')::bigint))::int
                from public.closed_months c
                     cross join lateral jsonb_array_elements(c.payroll) x
                     left join public.workers w on w.id = (x->>'worker_id')::bigint
               where c.month = date_trunc('month', p_month)::date), 0),
             (select count(distinct coalesce(w.same_as, w.id))::int from public.workers w where w.active)) end;
$$;
revoke all on function public.pay_expected(date) from public, anon;
grant execute on function public.pay_expected(date) to authenticated;

-- ── 🧾 «مووچەی من» و «ڕاپۆرت» ─────────────────────────────────────────
create or replace function public.report_shown(p_month date, p_worker bigint default null)
returns setof public.report_type
language plpgsql stable security definer
set search_path = public
as $$
declare
  m date := date_trunc('month', p_month)::date;
  -- کەسێک بە چەند تۆمارەوە: ڕیزەکانی تریشی پێویستن بۆ دیاریکردنی ڕیزی سەرەکی
  one bigint := case when cardinality(public.person_ids(p_worker)) = 1 then p_worker end;
begin
  if not public.month_closed(m) then
    return query select * from public.report_rows(m, p_worker);
    return;
  end if;
  return query
  with o as (
    select t.ord,
           -- ڕیزێک کە بە کرێکارێکەوە نەبەستراوەتەوە: ژمارەیەکی تایبەتی خۆی
           coalesce(nullif((t.x->>'worker_id')::bigint, 0), -t.ord) as wid,
           t.x->>'name' as name, coalesce(t.x->>'team', '') as team,
           coalesce(nullif(t.x->>'shift', ''), 'morning') as shift,
           btrim(coalesce(t.x->>'title', '')) as title, t.x->>'job' as job,
           coalesce((t.x->>'monthly_salary')::numeric, 0) as rate,
           coalesce((t.x->>'work_days')::int, 30) as days,
           coalesce((t.x->>'days_absent')::int, 0) as absent,
           coalesce((t.x->>'days_leave')::int, 0) as leave,
           coalesce((t.x->>'overtime_days')::numeric, 0) as ot_days,
           coalesce((t.x->>'deductions')::numeric, 0) as ded,
           coalesce((t.x->>'food')::numeric, 0) as food,
           coalesce((t.x->>'net')::numeric, 0) as net
      from public.closed_months c, jsonb_array_elements(c.payroll) with ordinality as t(x, ord)
     where c.month = m
  ),
  wd as (
    select s.worker_id, s.shift, s.title, s.monthly_salary as rate, least(30, count(*)) as days
      from public.work_days(m, (m + interval '1 month')::date, one) s
     group by s.worker_id, s.shift, s.team, s.title, s.monthly_salary
  ),
  ms as (
    select s.worker_id, s.shift from public.month_shifts(m, (m + interval '1 month')::date, one) s where s.ended
  ),
  k as (
    select o.*, p.pid,
           -- ڕیزی دووەمی هەمان شەفت (هەینی، گواستنەوە، تۆماری دووەمی هەمان کەس) یان ئیشی شەفت ← وەک کارێکی جیا
           row_number() over (partition by p.pid, o.shift order by o.days desc, o.rate desc, o.ord) > 1
             or exists (select 1 from wd
                         where wd.worker_id = o.wid and wd.shift = o.shift and wd.title = o.title
                           and wd.rate = o.rate and wd.days = o.days) as extra,
           case when o.days >= 30 then o.rate else round(o.rate * o.days / 30.0 / 250) * 250 end as base
      from o
      left join public.workers w on w.id = o.wid
      cross join lateral (select coalesce(w.same_as, o.wid) as pid) p
  ),
  v0 as (
    -- پارەی ڕۆژەکان؛ ئەوەی تری net ئیزافییە (کۆی ڕیزەکە هەمیشە هەر net ـەکەیە)
    select k.*, least(k.base, k.net + k.ded - k.food) as part,
           -- ڕۆژەکانی ڕیزەکانی تری هەمان شەفت: لە شوێنێکی تر کاری کردووە، نەهاتوو نییە
           case when k.extra then 0
                else least(greatest(0, 30 - k.days),
                           coalesce(sum(k.days) filter (where k.extra) over (partition by k.pid, k.shift), 0))::int end as moved
      from k
  ),
  v as (
    select v0.*, g.gone,
           case when g.gone = 0 then 0
                else greatest(0, round(v0.rate * (30 - v0.moved) / 30.0 / 250) * 250 - v0.part) end as cut
      from v0
      cross join lateral (select case when v0.moved = 0 then v0.absent
                                      else least(v0.absent, 30 - v0.days - v0.moved) end as gone) g
  )
  select v.wid, v.name, v.team, v.shift,
         coalesce((select bool_or(w.active) from public.workers w where w.id = v.pid or w.same_as = v.pid), true)
           and (v.extra or not exists (select 1 from ms where ms.worker_id = v.wid and ms.shift = v.shift)),
         (case when v.extra then v.part when v.moved > 0 then v.part + v.cut else v.rate end)::numeric,
         v.days,
         case when v.extra then 0 else v.gone end,
         v.leave,
         (case when v.extra then 0 when v.moved > 0 then v.cut else v.rate - v.part end)::numeric,
         v.ded::numeric,
         (v.net + v.ded - v.food - v.part)::numeric,
         v.net::numeric,
         round(v.ot_days)::int,
         0,
         null::numeric, null::numeric,
         v.food::numeric,
         case when v.extra then coalesce(nullif(v.title, ''), 'ڕیزی زیادە') end,
         case when v.extra then v.job end,
         v.rate::numeric,
         v.days,
         v.moved
    from v
   where p_worker is null or v.wid = p_worker
   order by v.team, v.name, v.wid, v.extra, v.ord;
end;
$$;
revoke all on function public.report_shown(date, bigint) from public, anon, authenticated;

create or replace function public.my_month(p_month date)
returns setof public.report_type
language sql stable security definer
set search_path = public
as $$
  -- هەموو تۆمارەکانی خۆم: سەرەتا ڕیزە بنەڕەتییەکان، پاشان کارەکانی تر
  select (r.x).*
    from unnest(public.person_ids(public.my_staff_id())) with ordinality p(id, ord),
         lateral (select x, row_number() over () as n from public.report_shown(p_month, p.id) x) r
   where public.feature_on('worker_sees_money')
   order by (r.x).work_title is not null, p.ord, r.n;
$$;

create or replace function public.my_unpaid_days(p_month date)
returns table(day date, shift text, kind text, note text)
language sql stable security definer
set search_path = public
as $$
  with m as (
    select date_trunc('month', p_month)::date as d0,
           (date_trunc('month', p_month) + interval '1 month')::date as d1,
           (now() at time zone 'Asia/Baghdad')::date as today
  ),
  w as (
    -- هەر شەفتێک بە هەموو تۆمارەکانی هەمان کەسەوە (تۆماری کۆن: تەنها ئەگەر لەو مانگەدا کاری تێدا کردبێت)
    select ws.shift, array_agg(ws.worker_id) as ids
      from m, public.worker_shifts ws
      join public.workers x on x.id = ws.worker_id
     where ws.worker_id = any ((select public.person_ids(public.my_staff_id()))::bigint[]) and x.pay_mode = 'attendance'
       and (ws.worker_id = public.my_staff_id() or x.active
            or exists (select 1 from public.attendance a where a.worker_id = ws.worker_id and a.shift = ws.shift
                                                           and a.work_date >= m.d0 and a.work_date < m.d1))
     group by ws.shift
  ),
  d as (
    select g.d::date as day
      from m, generate_series(m.d0, least(m.d1, m.today) - 1, interval '1 day') g(d)
     where public.rest_day(g.d::date) is null
  ),
  ro as (
    select o.shift, o.day
      from w, m, unnest(w.ids) i, lateral public.rest_days_out(m.d0, m.d1, i) o
     where o.shift = w.shift
     group by o.shift, o.day, w.ids
    having count(distinct i) = cardinality(w.ids)
  ),
  u0 as (
    select d.day, w.shift, a.missed, a.note, false as early
      from w
      cross join d
      cross join lateral (select coalesce(bool_or(t.present), false) as present, count(*) > 0 as missed,
                                 coalesce(max(t.note), '') as note
                            from public.attendance t
                           where t.worker_id = any (w.ids) and t.shift = w.shift and t.work_date = d.day) a
     where not a.present
       and (a.missed or public.feature_on('pay_by_days'))
       and not exists (select 1 from unnest(w.ids) i where public.on_leave(i, w.shift, d.day))
       and not exists (select 1 from public.shift_work s
                        where s.worker_id = any (w.ids) and s.shift = w.shift and s.work_date = d.day)
    union all
    -- 📅 هەینی: شەممەی دواتر نەهات (بێ مۆڵەت) و لە هەینییەکەدا کاری نەکرد
    select distinct a.work_date - 1, w.shift, true, 'شەممەی دوای نەهاتوویت', false
      from w
      join public.attendance a on a.worker_id = any (w.ids) and a.shift = w.shift and a.present = false,
           m
     where a.work_date >= m.d0 and a.work_date < m.d1 and a.work_date <= m.today
       and extract(isodow from a.work_date) = 6 and public.rest_day(a.work_date) is null
       and not exists (select 1 from unnest(w.ids) i where public.on_leave(i, w.shift, a.work_date))
       and not exists (select 1 from public.shift_work s
                        where s.worker_id = any (w.ids) and s.shift = w.shift and s.work_date = a.work_date)
       and not exists (select 1 from public.attendance f
                        where f.worker_id = any (w.ids) and f.shift = w.shift and f.present
                          and f.work_date in (a.work_date - 1, a.work_date))
       and not exists (select 1 from public.shift_work f where f.worker_id = any (w.ids) and f.work_date = a.work_date - 1)
       and not exists (select 1 from ro where ro.shift = w.shift and ro.day = a.work_date - 1)
    union all
    -- هەینی و پشووی پێش دەستپێکردن
    select ro.day, ro.shift, false, 'پێش دەستپێکردنت', true
      from ro, m
     where ro.day < m.today and public.feature_on('pay_by_days')
  ),
  u as (
    select u0.day, u0.shift,
           case when u0.missed then 'absent' else 'no_record' end as kind,
           u0.note,
           count(*) over (partition by u0.shift)
             - case when u0.early then 0 else count(*) filter (where u0.early) over (partition by u0.shift) end as total,
           row_number() over (partition by u0.shift, u0.missed order by u0.day desc) as rnk
      from u0
  ),
  o as materialized (   -- (یەک جار، نەک بۆ هەر ڕۆژێک)
    -- ژمارەی ڕۆژی بێ پارەی ڕیزی سەرەکی لە لیستی داخراو (ڕۆژەکانی شوێنی تر تێیدا نین)
    select r.shift, max(r.days_absent) as absent
      from m, unnest(public.person_ids(public.my_staff_id())) i, lateral public.report_shown(m.d0, i) r
     where public.month_closed(m.d0)
     group by 1
  )
  select u.day, u.shift, u.kind, u.note
    from u, m
   where not public.month_closed(m.d0)
      or exists (select 1 from o
                  where o.shift = u.shift and o.absent > 0
                    and (u.total <= o.absent or (u.kind = 'absent' and u.rnk <= o.absent)))
   order by u.day desc, u.shift;
$$;

create or replace function public.worker_pay_history(p_worker bigint, p_months int default 12)
returns table(month date, shift text, net numeric, work_days int, notes text, closed boolean)
language plpgsql stable security definer
set search_path = public
as $$
declare
  cur date := date_trunc('month', public.iraq_now())::date;
  m date;
  n int := least(greatest(coalesce(p_months, 12), 1), 36);
  ids bigint[] := public.person_ids(p_worker);
begin
  if not public.is_admin() then
    return;
  end if;
  for k in 0 .. n - 1 loop
    m := (cur - make_interval(months => k))::date;
    if public.month_closed(m) then
      return query
        -- دوو کاری جیاواز لە یەک مانگدا: ناونیشانی هەر یەکەیان لە تێبینییەکەدایە
        select m, x->>'shift', (x->>'net')::numeric, (x->>'work_days')::int,
               nullif(concat_ws(' • ', case when min(btrim(coalesce(x->>'title', ''))) over () <> max(btrim(coalesce(x->>'title', ''))) over ()
                                     then nullif(btrim(coalesce(x->>'title', '')), '') end,
                                nullif(x->>'notes', '')), ''), true
          from public.closed_months c, jsonb_array_elements(c.payroll) x
         where c.month = m and (x->>'worker_id')::bigint = any (ids);
    elsif exists (select 1 from public.attendance a
                   where a.work_date >= m and a.work_date < (m + interval '1 month')::date) then
      return query
        select m, p.shift, p.net, p.work_days,
               nullif(concat_ws(' • ', case when min(btrim(coalesce(p.title, ''))) over () <> max(btrim(coalesce(p.title, ''))) over ()
                                     then nullif(btrim(coalesce(p.title, '')), '') end,
                                nullif(p.notes, '')), ''), false
          from public.payroll_live(m) p
         where p.worker_id = any (ids);
    end if;
  end loop;
end;
$$;

-- ── 📥 هاوردەکردنی لیستی کۆمپانیا ─────────────────────────────────────
-- کەسێک کە دوو ڕیزی هەیە (جادە و کابیسە): هەردووکیان بۆ تۆمارە کاراکەی دەچن، نەک بۆ تۆمارە کۆنە یەکخراوەکە
create or replace function public._import_payroll(p_month date, p_rows jsonb, p_apply boolean, p_replace boolean, p_by text)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  m date := date_trunc('month', p_month)::date;
  r jsonb;
  i int := 0;
  wid bigint;
  how text;
  used jsonb := '{}';         -- "shift:worker_id" → true
  matches jsonb := '[]';
  snap jsonb := '[]';
  w record;
  k text;
  ph text;
  nm text;
  sk text;
  cands bigint[];
  step int;
  closed boolean := public.month_closed(m);
  fpairs jsonb := '[]';       -- ڕیزە بەستراوەکانی فایل، بۆ بەراورد
  cmp jsonb;
begin
  if m > date_trunc('month', public.iraq_now())::date then
    return jsonb_build_object('status', 'future');
  end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    return jsonb_build_object('status', 'empty');
  end if;

  for r in select x from jsonb_array_elements(p_rows) x loop
    i := i + 1;
    wid := null;
    how := null;
    k := public.name_key(r->>'name');
    ph := right(regexp_replace(coalesce(r->>'phone', ''), '\D', '', 'g'), 10);

    -- ١. هەمان ناو. ئەگەر چەند کەس: هەمان مۆبایل، هەمان شەفت، هەمان پیشە، کارا.
    --    هەمان کەس دەکرێت دوو جار لە یەک پەڕەدا بێت (گواستنەوە لە ناو مانگدا)، بەڵام کەسی تر پێش دەخرێت.
    select x.id into wid
      from public.workers x
     where public.name_key(x.name) = k and (x.active or x.same_as is null)
     order by (used ? ((r->>'shift') || ':' || x.id)),
              (ph <> '' and right(regexp_replace(coalesce(x.phone, ''), '\D', '', 'g'), 10) = ph) desc,
              exists (select 1 from public.worker_shifts s where s.worker_id = x.id and s.shift = r->>'shift') desc,
              (x.job = r->>'job' or (r->>'job' in ('office', 'staff') and x.job in ('staff', 'supervisor'))) desc,
              (x.foreign_worker = coalesce((r->>'foreign_worker')::boolean, false)) desc,
              x.active desc, x.id
     limit 1;
    if wid is not null then how := 'name'; end if;

    -- ٢. سێ یان دوو بەشی یەکەمی ناو، یان ئێسکی ناو (بێ پیتە دەنگدارەکان) — تەنها ئەگەر یەک کەس بوو
    --    (ئەگەر چەند کەس بوون: ئەوانەی ئەم شەفتەیان هەیە)
    if wid is null then
      nm := regexp_replace(btrim(r->>'name'), '\s+', ' ', 'g');
      sk := public.name_skel(nm);
      for step in 1..3 loop
        select array_agg(x.id order by x.id) into cands
          from public.workers x
         where (x.active or x.same_as is null) and case step
                 when 1 then split_part(nm, ' ', 3) <> ''
                         and public.name_key(split_part(nm, ' ', 1) || split_part(nm, ' ', 2) || split_part(nm, ' ', 3))
                           = public.name_key(split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 1)
                                          || split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 2)
                                          || split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 3))
                 when 2 then split_part(nm, ' ', 2) <> ''
                         and public.name_key(split_part(nm, ' ', 1)) = public.name_key(split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 1))
                         and public.name_key(split_part(nm, ' ', 2)) = public.name_key(split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 2))
                 else length(sk) >= 7
                      and (public.name_skel(x.name) = sk
                           or public.name_skel(x.name) like sk || '%'
                           or sk like public.name_skel(x.name) || '%')
               end;
        if cardinality(cands) > 1 then
          select array_agg(c order by c) into cands
            from unnest(cands) c
           where exists (select 1 from public.worker_shifts s where s.worker_id = c and s.shift = r->>'shift');
        end if;
        if cardinality(cands) = 1 then
          wid := cands[1];
          how := 'partial';
          exit;
        end if;
      end loop;
    end if;

    -- ٣. هەمان مۆبایل — تەنها ئەگەر لانیکەم یەک بەشی ناو وەک یەک بێت (مۆبایلی هەڵە کەسێکی تر ناهێنێت)
    if wid is null and length(ph) = 10 then
      select x.id into wid
        from public.workers x
       where right(regexp_replace(coalesce(x.phone, ''), '\D', '', 'g'), 10) = ph
         and (x.active or x.same_as is null)
         and exists (select 1
                       from regexp_split_to_table(btrim(r->>'name'), '\s+') a,
                            regexp_split_to_table(btrim(x.name), '\s+') b
                      where public.name_key(a) = public.name_key(b) and length(public.name_key(a)) >= 3)
       order by (used ? ((r->>'shift') || ':' || x.id)), x.id
       limit 1;
      if wid is not null then how := 'phone'; end if;
    end if;

    if wid is not null then
      used := used || jsonb_build_object((r->>'shift') || ':' || wid, true);
      fpairs := fpairs || jsonb_build_array(jsonb_build_object(
        'i', i, 'wid', wid, 'name', r->>'name', 'shift', coalesce(nullif(r->>'shift', ''), 'morning'),
        'net', coalesce((r->>'net')::numeric, 0), 'days', coalesce((r->>'work_days')::int, 30)));
    end if;
    select * into w from public.workers where id = wid;
    matches := matches || jsonb_build_array(jsonb_build_object(
      'i', i, 'worker_id', wid, 'worker_name', case when wid is null then null else w.name end, 'by', how));

    snap := snap || jsonb_build_array(jsonb_build_object(
      'worker_id', coalesce(wid, 0),
      'name', r->>'name',
      'job', case when r->>'job' = 'office'
                  then case when w.job in ('staff', 'supervisor') then w.job else 'staff' end
                  else coalesce(nullif(r->>'job', ''), 'worker') end,
      'title', coalesce(nullif(r->>'title', ''), w.title),
      'foreign_worker', coalesce((r->>'foreign_worker')::boolean, false),
      'phone', coalesce(nullif(r->>'phone', ''), w.phone),
      'team', coalesce(w.team, ''),
      'shift', coalesce(nullif(r->>'shift', ''), 'morning'),
      'monthly_salary', coalesce((r->>'monthly_salary')::numeric, 0),
      'days_absent', greatest(0, 30 - coalesce((r->>'work_days')::int, 30)),
      'days_leave', 0,
      'work_days', coalesce((r->>'work_days')::int, 30),
      'daily', coalesce((r->>'daily')::numeric, 0),
      'overtime_days', coalesce((r->>'overtime_days')::numeric, 0),
      'overtime', coalesce((r->>'overtime_money')::numeric, 0),
      'deductions', coalesce((r->>'deductions')::numeric, 0),
      'net', coalesce((r->>'net')::numeric, 0),
      'notes', nullif(r->>'notes', ''),
      'food', coalesce((r->>'food')::numeric, 0),
      'overtime_money', coalesce((r->>'overtime_money')::numeric, 0),
      'payroll_group', nullif(r->>'payroll_group', '')));
  end loop;

  if p_apply then
    -- مانگی ئێستا تا کۆتایی نەیەت داناخرێت (بەراورد کردن ئاساییە)
    if m = date_trunc('month', public.iraq_now())::date then
      return jsonb_build_object('status', 'not_ended', 'matches', matches);
    end if;
    if closed and not p_replace then
      return jsonb_build_object('status', 'already', 'matches', matches, 'closed', true);
    end if;
    delete from public.closed_months where month = m;
    insert into public.closed_months (month, closed_by, payroll) values (m, p_by, snap);
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'closed_months', 'insert',
            'لیستی مووچەی مانگی ' || to_char(m, 'YYYY-MM') || ' لە Excel هاوردە کرا ('
            || jsonb_array_length(snap) || ' ڕیز، کۆی '
            || to_char((select sum((x->>'net')::numeric) from jsonb_array_elements(snap) x), 'FM999,999,999,999') || ' د.)');
  end if;

  -- 🔍 بەراورد لەگەڵ ژمێردنی سیستەم (ئامادەبوون، مۆڵەت، لێبڕین و ئیزافی): کەس + شەفت
  if not p_apply then
    begin
      with f as (
        select (x->>'wid')::bigint as f_wid, x->>'shift' as f_shift, min((x->>'i')::int) as f_i, min(x->>'name') as f_name,
               sum((x->>'net')::numeric) as f_net, sum((x->>'days')::int) as f_days
          from jsonb_array_elements(fpairs) x
         group by 1, 2
      ),
      s as (
        select p.worker_id as s_wid, p.shift as s_shift, min(p.name) as s_name, sum(p.net) as s_net, sum(p.work_days) as s_days
          from public.payroll_live(m) p
         group by 1, 2
      ),
      j as (
        select coalesce(f_wid, s_wid) as j_wid, coalesce(f_shift, s_shift) as j_shift, f_i,
               coalesce(s_name, f_name) as j_name, f_net, s_net, f_days, s_days
          from f full join s on s_wid = f_wid and s_shift = f_shift
      )
      select jsonb_build_object(
               'system_total', (select coalesce(sum(s_net), 0) from s),
               'system_rows', (select count(*) from s),
               'same', count(*) filter (where f_net = s_net and f_days = s_days),
               'rows', coalesce(jsonb_agg(jsonb_build_object(
                          'i', f_i, 'worker_id', j_wid, 'name', j_name, 'shift', j_shift,
                          'file_net', f_net, 'system_net', s_net, 'file_days', f_days, 'system_days', s_days)
                        order by abs(coalesce(f_net, 0) - coalesce(s_net, 0)) desc, j_name)
                        filter (where f_net is distinct from s_net or f_days is distinct from s_days), '[]'))
        into cmp
        from j;
    exception when others then
      cmp := jsonb_build_object('error', sqlerrm);
    end;
  end if;

  return jsonb_build_object(
    'status', case when p_apply then 'ok' else 'checked' end,
    'compare', cmp,
    'matches', matches,
    'closed', closed,
    'attendance_rows', (select count(*) from public.attendance a
                         where a.work_date >= m and a.work_date < (m + interval '1 month')::date));
end;
$$;
revoke all on function public._import_payroll(date, jsonb, boolean, boolean, text) from public, anon, authenticated;

-- ── 📦 مەخزەن: باجی کۆنی تۆمارێکی یەکخراویش کار دەکات ─────────────────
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
  elsif c ~ '^KV[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select v.id, v.name, v.plate, v.active into r from vehicles v where v.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'vehicle',
                              'id', r.id, 'name', r.name, 'plate', r.plate);
  end if;
  return jsonb_build_object('status', 'unknown');
end;
$$;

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
  select * into w from workers where id = public.badge_worker(n);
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
