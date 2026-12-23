-- 🚚 لیستی ئامادەبوون: پیشەی هەر کەسێک (کرێکار / شۆفێر) تا چاودێر بە جیا ببینێت.
-- تەنها ستوونی job لە کۆتاییدا زیاد کراوە؛ ئەپی کۆن هەر کار دەکات.
drop function if exists public.roster(text, text, date);
create or replace function public.roster(p_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, phone text, present boolean, started_at timestamptz,
               on_leave boolean, has_phone boolean, ended_early_at timestamptz, end_reason text,
               borrowed_from text, lent_to text, replaces_name text, assignment_id bigint, absent_note text, job text)
language sql stable security definer
set search_path = public
as $$
  with x as (
    select w.*, public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) as eff,
           public.shift_team(w.id, p_shift) as home
      from public.workers w
  )
  select w.id, w.name, w.phone, a.present,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
             and (d.shift = p_shift or d.shift is null)),
         public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)),
         w.has_phone,
         ee.ended_at, ee.end_reason,
         -- جێگرەوە: لە تیمێکی ترەوە هاتووە / ئەمڕۆ لە تیمێکی ترە (ناوی تیم)
         case when w.home <> p_team then (select t.name from public.teams t where t.key = w.home) end,
         case when w.home = p_team and w.eff <> p_team then (select t.name from public.teams t where t.key = w.eff) end,
         asg.replaces_name, asg.id, case when not a.present then a.note end,
         w.job
    from x w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
    left join lateral (
           select g.id, r.name as replaces_name from public.assignments g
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
   order by (w.home <> p_team), w.name;
$$;
revoke all on function public.roster(text, text, date) from public, anon;
grant execute on function public.roster(text, text, date) to authenticated;
