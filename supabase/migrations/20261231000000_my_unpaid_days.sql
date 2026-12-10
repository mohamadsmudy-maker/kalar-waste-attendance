-- 🧾 کارمەند هۆکاری هەر لێبڕینێک دەبینێت: ڕۆژانی بێ پارە + وێنە و شوێنی بەڵگەی لێبڕین.

-- ── ١. ڕۆژانی بێ پارەی خۆم (ئەم مانگە: تەنها ڕۆژە تێپەڕیوەکان) ──
-- kind: 'absent' = چاودێر وەک ئامادەنەبوو تۆماری کرد (note = هۆکار)
--       'no_record' = هیچ ئامادەبوونێک بۆ ئەو ڕۆژە تۆمار نەکراوە (تەنها کاتێک مووچە بە ڕۆژی کارە)
-- هەینی، پشووی فەرمی و ڕۆژانی مۆڵەتی پەسەندکراو تێیدا نین.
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
    select ws.worker_id, ws.shift
      from public.worker_shifts ws
      join public.workers x on x.id = ws.worker_id
     where ws.worker_id = public.my_staff_id() and x.pay_mode = 'attendance'
  ),
  d as (
    select g.d::date as day
      from m, generate_series(m.d0, least(m.d1, m.today) - 1, interval '1 day') g(d)
     where public.rest_day(g.d::date) is null
  )
  select d.day, w.shift,
         case when a.present is false then 'absent' else 'no_record' end,
         coalesce(a.note, '')
    from w
    cross join d
    left join public.attendance a on a.worker_id = w.worker_id and a.shift = w.shift and a.work_date = d.day
   where coalesce(a.present, false) = false
     and (a.present is false or public.feature_on('pay_by_days'))
     and not public.on_leave(w.worker_id, w.shift, d.day)
   order by d.day desc, w.shift;
$$;
revoke all on function public.my_unpaid_days(date) from public, anon;
grant execute on function public.my_unpaid_days(date) to authenticated;

-- ── ٢. وێنەی بەڵگەی لێبڕینی خۆم (fines/<ژمارەی کارمەند>/...) ──
-- تەنها هی خۆی، و تەنها ئەگەر «کارمەند لێبڕینەکانی دەبینێت» چالاک بێت.
drop policy if exists fines_own_read on storage.objects;
create policy fines_own_read on storage.objects for select to authenticated
  using (bucket_id = 'complaints'
         and public.my_staff_id() is not null
         and public.feature_on('worker_sees_fines')
         and name like 'fines/' || public.my_staff_id()::text || '/%');
