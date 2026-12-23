-- 🎯 نەخشەی ڕاستەوخۆ: وردی دوایین شوێن (±مەتر)، تا شوێنێکی ناڕوون وەک شوێنێکی ورد دەرنەکەوێت.
-- تەنها ستوونی last_acc زیاد کراوە (لە کۆتاییدا)؛ هەموو شتەکانی تری فەنکشنەکە وەک خۆیانن.
-- جۆری ئەنجامەکە دەگۆڕێت، بۆیە دەبێت لاببرێت و دووبارە دروست بکرێت.
drop function if exists public.duty_overview(text, date);
create or replace function public.duty_overview(p_team text, p_date date default null)
returns table (worker_id bigint, name text, started_at timestamptz, ended_at timestamptz,
               points int, last_at timestamptz, last_lat double precision, last_lng double precision,
               photo text, face_ref text, liveness boolean, device_time boolean,
               end_reason text, end_note text, has_phone boolean, on_leave boolean, job text,
               home_team text, mocked int, start_battery int, last_battery int, last_battery_at timestamptz,
               face_score real, last_acc real)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name,
         min(d.started_at), max(d.ended_at),
         (select count(*)::int from public.locations l
           join public.duty_sessions d2 on d2.id = l.session_id
          where l.worker_id = w.id and d2.work_date = coalesce(p_date, public.iraq_now()::date)),
         last.recorded_at, last.lat, last.lng,
         (array_agg(d.photo order by d.started_at) filter (where d.photo is not null))[1],
         w.face_ref,
         (array_agg(d.liveness order by d.started_at) filter (where d.photo is not null))[1],
         -- هیچ کاتێک بە کاتی مۆبایل تۆمار کراوە؟
         coalesce(bool_or(d.time_source = 'device'), false)
           or exists (select 1 from public.locations l2
                       join public.duty_sessions d4 on d4.id = l2.session_id
                      where l2.worker_id = w.id and l2.time_source = 'device'
                        and d4.work_date = coalesce(p_date, public.iraq_now()::date)),
         (array_agg(d.end_reason order by d.ended_at desc) filter (where d.ended_early))[1],
         (array_agg(d.end_note order by d.ended_at desc) filter (where d.ended_early))[1],
         w.has_phone,
         public.on_leave(w.id, null, coalesce(p_date, public.iraq_now()::date))
           or exists (select 1 from public.worker_shifts x
                       where x.worker_id = w.id and public.on_leave(w.id, x.shift, coalesce(p_date, public.iraq_now()::date))),
         w.job,
         -- تیمی خۆی: ئەگەر یەکێک لە شەفتەکانی سەر بەم تیمە بێت، جێگرەوە نییە
         case when exists (select 1 from public.worker_shifts x where x.worker_id = w.id and coalesce(x.team, w.team) = p_team)
              then p_team else w.team end,
         -- چەند خاڵ بە GPSی ساختە نێردراوە
         (select count(*)::int from public.locations l5
           join public.duty_sessions d5 on d5.id = l5.session_id
          where l5.worker_id = w.id and l5.mocked and d5.work_date = coalesce(p_date, public.iraq_now()::date))
           + case when bool_or(d.mocked) then 1 else 0 end,
         -- 🔋 باتری لە دەستپێکردن و دوایین باتری ناردراو
         (array_agg(d.start_battery order by d.started_at) filter (where d.start_battery is not null))[1]::int,
         bat.battery::int, bat.recorded_at,
         -- 🤖 نمرەی بەراوردی سێلفیی دەستپێکردن
         (array_agg(d.face_score order by d.started_at) filter (where d.photo is not null))[1],
         -- 🎯 وردی دوایین شوێن (±مەتر)
         last.accuracy
    from public.workers w
    left join public.duty_sessions d
           on d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select l.recorded_at, l.lat, l.lng, l.accuracy
             from public.locations l
             join public.duty_sessions d3 on d3.id = l.session_id
            where l.worker_id = w.id and d3.work_date = coalesce(p_date, public.iraq_now()::date)
            order by l.recorded_at desc limit 1) last on true
    left join lateral (
           select l.battery, l.recorded_at
             from public.locations l
             join public.duty_sessions d6 on d6.id = l.session_id
            where l.worker_id = w.id and l.battery is not null
              and d6.work_date = coalesce(p_date, public.iraq_now()::date)
            order by l.recorded_at desc limit 1) bat on true
   where (public.effective_team(w.id, null, coalesce(p_date, public.iraq_now()::date)) = p_team
          or exists (select 1 from public.worker_shifts x where x.worker_id = w.id
                       and public.effective_team(w.id, x.shift, coalesce(p_date, public.iraq_now()::date)) = p_team)
          -- چاودێری ئەم تیمە لەسەر نەخشەی تیمەکەشی
          or (w.job = 'supervisor' and exists (select 1 from public.supervisor_teams st
                                                 join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                                                where p.worker_id = w.id and st.team = p_team)))
     and w.active and public.can_team(p_team) and w.job <> 'staff'
     and (public.is_admin() or public.feature_on('supervisor_map'))
   group by w.id, w.name, w.face_ref, w.has_phone, w.job, w.team, last.recorded_at, last.lat, last.lng, last.accuracy,
            bat.battery, bat.recorded_at
   order by min(d.started_at) nulls last, w.name;
$$;
revoke all on function public.duty_overview(text, date) from public, anon;
grant execute on function public.duty_overview(text, date) to authenticated;
