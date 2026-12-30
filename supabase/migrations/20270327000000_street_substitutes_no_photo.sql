-- 🔁 جێگرەوە تەنها لە «کرێکارانی سەر جادە» دێت، هەرگیز لە ناوبازاڕ.
--    (بۆ تیمی سەر جادە خۆی: هەر تیمێک جگە لە ناوبازاڕ)
-- 📵 کەسێک کە مۆبایلی نییە وێنەی ناگیرێت: چاودێر تەنها لە لیستەکەدا ئامادە/ئامادەنەبووی دەنێرێت.

create or replace function public.available_workers(p_to_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, team text, has_phone boolean, started_at timestamptz, team_name text)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, coalesce(ws.team, w.team), w.has_phone,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)),
         (select t.name from public.teams t where t.key = coalesce(ws.team, w.team))
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where w.active and w.job in ('worker', 'driver')
     and coalesce(ws.team, w.team) <> p_to_team
     -- سەر جادە بۆ هەموو تیمەکان؛ ناوبازاڕ هەرگیز
     and case when p_to_team = 'street' then coalesce(ws.team, w.team) <> 'market'
              else coalesce(ws.team, w.team) = 'street' end
     and (public.is_admin() or public.can_team(p_to_team))
     and not public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date))
     and public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) = coalesce(ws.team, w.team)
   order by 3, w.name;
$$;
revoke all on function public.available_workers(text, text, date) from public, anon;
grant execute on function public.available_workers(text, text, date) to authenticated;

-- ئایا من دەتوانم لەم شەفت و ڕۆژەدا بۆ ئەم کەسە دەست پێ بکەم؟ (تەنها ئەوەی مۆبایلی هەیە بەڵام ئەپەکەی ئامادە نییە)
create or replace function public._can_start_for(p_worker bigint, p_shift text, p_date date)
returns boolean
language sql stable security definer set search_path = public
as $$
  select exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
                  where w.id = p_worker and w.active and w.job in ('worker', 'driver') and w.has_phone)
     and p_worker is distinct from public.my_staff_id()
     and (public.is_admin()
          -- چاودێری تیمەکە (تیمی ئەو ڕۆژەی، نەک تەنها تیمی خۆی)
          or (public.feature_on('start_by_supervisor') and public.is_supervisor() and public.can_team(public.effective_team(p_worker, p_shift, p_date)))
          -- شۆفێری هەمان تیم و هەمان شەفت
          or (public.feature_on('start_by_driver')
              and exists (select 1 from public.workers me join public.worker_shifts ms on ms.worker_id = me.id and ms.shift = p_shift
                           where me.id = public.my_staff_id() and me.active and me.job = 'driver'
                             and public.effective_team(me.id, p_shift, p_date) = public.effective_team(p_worker, p_shift, p_date))));
$$;
revoke all on function public._can_start_for(bigint, text, date) from public, anon, authenticated;

-- شۆفێر: ئەو هاوکارانەی دەتوانێت دەستپێکردنیان بۆ تۆمار بکات (بێ مۆبایل نا)
create or replace function public.start_people()
returns table (worker_id bigint, name text, job text, shift text, shift_name text, phone_state text, start_until timestamptz)
language sql stable security definer set search_path = public
as $$
  with mine as (
    select ws.shift, e.team, x.day
      from public.workers me
      join public.worker_shifts ws on ws.worker_id = me.id
     cross join lateral (select public.effective_team(me.id, ws.shift, public.iraq_now()::date) as team) e
     cross join lateral (select public.shift_day(e.team, ws.shift, now()) as day) x
     where me.id = public.my_staff_id() and me.active and me.job = 'driver'
       and public.feature_on('start_by_driver') and x.day is not null and public.phase2(e.team)
  )
  select w.id, w.name, w.job, m.shift, s.name, public.phone_state(w.id), public.start_until(w.id, m.team, m.shift, m.day)
    from mine m
    join public.shifts s on s.key = m.shift
    join public.worker_shifts ws on ws.shift = m.shift
    join public.workers w on w.id = ws.worker_id and w.active and w.job in ('worker', 'driver') and w.id <> public.my_staff_id()
                         and w.has_phone
   where public.effective_team(w.id, m.shift, m.day) = m.team
     and not public.on_leave(w.id, m.shift, m.day)
     and not exists (select 1 from public.duty_sessions d
                      where d.worker_id = w.id and d.work_date = m.day and (d.shift = m.shift or d.shift is null))
   order by s.sort, public.phone_state(w.id) = 'ready', w.name;
$$;
revoke all on function public.start_people() from public, anon;
grant execute on function public.start_people() to authenticated;
