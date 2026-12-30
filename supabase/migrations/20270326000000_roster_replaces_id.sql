-- 🔁 جێگرەوە: ژمارەی ئەو کەسەی لە شوێنی دانراوە (replaces_id)، نەک تەنها ناوەکەی.
-- ئەگەر دوو کەس هەمان ناویان هەبێت، ئەپەکە دەزانێت جێگرەوەکە لە شوێنی کامیان کار دەکات.
-- (تەنها ستوونێکی نوێ لە کۆتایی وەڵامەکەدا؛ ئەپی کۆن پشتگوێی دەخات)

drop function if exists public.roster(text, text, date);   -- ستوونێکی نوێ لە وەڵامەکەدا
create or replace function public.roster(p_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, phone text, present boolean, started_at timestamptz, on_leave boolean,
               has_phone boolean, ended_early_at timestamptz, end_reason text, borrowed_from text, lent_to text,
               replaces_name text, assignment_id bigint, absent_note text, job text, phone_state text, started_by text, start_until timestamptz,
               replaces_id bigint)
language sql stable security definer set search_path = public
as $$
  with f as (
    select public.phase2(p_team) as two, public.auto_team(p_team) as auto,
           public.phone_shift_start(p_team, p_shift, coalesce(p_date, public.iraq_now()::date)) as at
  ), x as (
    select w.*, public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) as eff,
           public.shift_team(w.id, p_shift) as home
      from public.workers w
  )
  select w.id, w.name, w.phone, a.present,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
             and (d.shift = p_shift or d.shift is null)),
         public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)),
         -- 📱 لە قۆناغی ٢ـدا: ئایا خۆی دەستپێکردن تۆمار دەکات؟ ئەگەر نا، چاودێر دەینێرێت (ئەپی کۆنیش وای دەبینێت)
         case when w.job = 'supervisor' or not f.two then w.has_phone
              when f.auto then f.at is not null and coalesce(public.phone_ready_for(w.id, p_team, p_shift, coalesce(p_date, public.iraq_now()::date)), false)
              else ps.st = 'ready' end,
         ee.ended_at, ee.end_reason,
         -- جێگرەوە: لە تیمێکی ترەوە هاتووە / ئەمڕۆ لە تیمێکی ترە (ناوی تیم)
         case when w.home <> p_team then (select t.name from public.teams t where t.key = w.home) end,
         case when w.home = p_team and w.eff <> p_team then (select t.name from public.teams t where t.key = w.eff) end,
         asg.replaces_name, asg.id, case when not a.present then a.note end,
         w.job,
         ps.st,
         -- 🤝 کەسێکی تر بە مۆبایلی خۆی دەستی پێکردووە
         (select d.started_by_name from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date) and (d.shift = p_shift or d.shift is null)
           order by d.started_at limit 1),
         -- ⏰ ئەمڕۆ: دوا کاتی دەستپێکردن (null = سنووری نییە)
         case when f.two and w.eff = p_team and coalesce(p_date, public.iraq_now()::date) = public.iraq_now()::date
              then public.start_until(w.id, p_team, p_shift, public.iraq_now()::date) end,
         asg.replaces_id
    from x w
   cross join f
   cross join lateral (select case when w.job <> 'supervisor' then public.phone_state(w.id) end as st) ps
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
    left join lateral (
           select g.id, g.replaces_worker as replaces_id, r.name as replaces_name from public.assignments g
             left join public.workers r on r.id = g.replaces_worker
            where g.worker_id = w.id and g.work_date = coalesce(p_date, public.iraq_now()::date)
              and (g.shift is null or g.shift = p_shift)
            order by g.created_at desc limit 1) asg on true
    left join public.attendance a
           on a.worker_id = w.id and a.shift = p_shift
          and a.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select d.ended_at, d.end_reason from public.duty_sessions d
            where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
              and (d.shift = p_shift or d.shift is null) and d.ended_early
            order by d.ended_at desc limit 1) ee on true
   where (w.home = p_team or w.eff = p_team)
     and public.can_team(p_team)
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and (w.active or a.worker_id is not null)
   order by (w.home <> p_team), w.name;$$;
revoke all on function public.roster(text, text, date) from public, anon;
grant execute on function public.roster(text, text, date) to authenticated;
