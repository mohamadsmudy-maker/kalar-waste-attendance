-- 🔒 داخستنی مانگ تەنها دوای کۆتایی هاتنی مانگ؛ دانی مووچە بە QR تەنها دوای داخستن.

create or replace function public.close_month(p_month date)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  m date := date_trunc('month', p_month)::date;
  snap jsonb;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if m > date_trunc('month', public.iraq_now())::date then return 'future'; end if;
  -- مانگ تەنها دوای کۆتایی هاتنی تەواوی دادەخرێت
  if m = date_trunc('month', public.iraq_now())::date then return 'not_ended'; end if;
  if public.month_closed(m) then return 'already'; end if;
  select coalesce(jsonb_agg(to_jsonb(x) - 'ordinality' order by x.ordinality), '[]') into snap
    from public.payroll_live(m) with ordinality as x;
  insert into public.closed_months (month, closed_by, payroll) values (m, public.my_name(), snap);
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'closed_months', 'insert',
          'مانگی ' || to_char(m, 'YYYY-MM') || ' داخرا (' || jsonb_array_length(snap) || ' ڕیزی مووچە هەڵگیرا)');
  return 'ok';
end;
$$;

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
  -- دانی مووچە تەنها دوای داخستنی مانگ کارایە
  if not public.month_closed(m) then return jsonb_build_object('status', 'not_closed'); end if;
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
