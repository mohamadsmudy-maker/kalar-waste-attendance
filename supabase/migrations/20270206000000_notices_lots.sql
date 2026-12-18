-- 🔔 چاودێر: کەرەستەی دراو پێی بۆ دابەشکردن (لۆت) لە ئاگادارکردنەوەکانیدا دەردەکەوێت
create or replace function public.my_notices(p_days int default 30)
returns table (kind text, work_date date, shift_name text, title text, amount numeric, at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select * from (
    select 'absent'::text, a.work_date, s.name, coalesce(nullif(a.note, ''), 'ئامادەنەبوون'), null::numeric, a.marked_at
      from public.attendance a
      join public.shifts s on s.key = a.shift
     where a.worker_id = public.my_staff_id() and not a.present
       and a.work_date >= public.iraq_now()::date - least(greatest(p_days, 1), 90)
    union all
    select 'fine', j.work_date, s.name, coalesce(f.title, nullif(btrim(j.note), ''), 'لێبڕین')
             || case when f.title is not null and nullif(btrim(j.note), '') is not null then ' — ' || btrim(j.note) else '' end,
           j.amount, j.created_at
      from public.adjustments j
      left join public.fine_reasons f on f.id = j.reason_id
      left join public.shifts s on s.key = j.shift
     where j.worker_id = public.my_staff_id() and j.kind = 'deduction' and j.status = 'approved'
       and public.feature_on('worker_sees_fines')
       and j.work_date >= public.iraq_now()::date - least(greatest(p_days, 1), 90)
    union all
    select case m.kind when 'out' then 'item' else 'item_return' end, m.work_date, null::text,
           i.name || ' × ' || trim(trailing '.' from trim(trailing '0' from m.qty::text)) || ' ' || i.unit,
           null::numeric, m.at
      from public.store_moves m
      join public.store_items i on i.id = m.item_id
     where m.worker_id = public.my_staff_id() and m.kind in ('out', 'return')
       and m.at >= now() - make_interval(days => least(greatest(p_days, 1), 90))
    union all
    select 'item', (l.at at time zone 'Asia/Baghdad')::date, null::text,
           i.name || ' × ' || (l.qty + l.back) || ' ' || i.unit || ' بۆ دابەشکردن',
           null::numeric, l.at
      from public.store_lots l
      join public.store_items i on i.id = l.item_id
     where l.holder = public.my_staff_id()
       and l.at >= now() - make_interval(days => least(greatest(p_days, 1), 90))
  ) x
  order by 6 desc
  limit 100;
$$;
