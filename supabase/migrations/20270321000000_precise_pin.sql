-- 20270321000000_precise_pin.sql
--
-- 🎯 نەخشەی کرێکاران: پینەکە لەسەر شوێنی وردە، نەک لەسەر شوێنی تاوەری مۆبایل.
--
-- مۆبایل هەندێک جار شوێنی تاوەر/Wi-Fi دەنێرێت (±١٠٠ مەتر) لە نێوان دوو شوێنی وردی GPS ـدا. تا ئێستا
-- نەخشە هەمیشە نوێترینی پیشان دەدا، بۆیە پینەکە ٥٠ مەتر یان زیاتر لە شوێنە ڕاستەقینەکە دوور دەکەوتەوە.
--
-- ئێستا: ئەگەر نوێترین شوێن ناڕوون بێت (لە ٥٠ مەتر زیاتر) و دوایین شوێنی ڕوونی کاتژمێری پێشوو لە ناو
-- بازنەکەیدا بێت، هیچ نیشانەیەک نییە کە کەسەکە ڕۆیشتبێت ← پینەکە لەسەر شوێنە ڕوونەکە دەمێنێتەوە.
-- کات و ± هی شوێنە نوێیەکەن، تا گومانەکە دیار بمێنێتەوە. ئەگەر لە دەرەوەی بازنەکە بێت، کەسەکە
-- ڕۆیشتووە و شوێنە نوێیەکە پیشان دەدرێت. (±٥٠٠ مەتر زیاتر: بازنەکە هێندە گەورەیە هیچ ناسەلمێنێت.)

create or replace function public.duty_overview(p_team text, p_date date default null)
returns TABLE(worker_id bigint, name text, started_at timestamptz, ended_at timestamptz, points integer, last_at timestamptz, last_lat double precision, last_lng double precision, photo text, face_ref text, liveness boolean, device_time boolean, end_reason text, end_note text, has_phone boolean, on_leave boolean, job text, home_team text, mocked integer, start_battery integer, last_battery integer, last_battery_at timestamptz, face_score real, last_acc real, phone_state text, started_by text)
language sql stable security definer set search_path = public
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
         case when w.job = 'supervisor' or not public.phase2(p_team) then w.has_phone
              else public.phone_state(w.id) = 'ready' end,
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
         last.accuracy,
         case when w.job <> 'supervisor' then public.phone_state(w.id) end,
         -- 🤝 کەسێکی تر بە مۆبایلی خۆی دەستی پێکردووە
         (array_agg(d.started_by_name order by d.started_at) filter (where d.started_by is not null))[1]
    from public.workers w
    left join public.duty_sessions d
           on d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)
    left join lateral (
           select n.recorded_at, coalesce(g.lat, n.lat) as lat, coalesce(g.lng, n.lng) as lng, n.accuracy
             from (select l.recorded_at, l.lat, l.lng, l.accuracy
                     from public.locations l
                     join public.duty_sessions d3 on d3.id = l.session_id
                    where l.worker_id = w.id and d3.work_date = coalesce(p_date, public.iraq_now()::date)
                    order by l.recorded_at desc limit 1) n
             -- 🎯 دوایین شوێنی ڕوون، تەنها کاتێک نوێترین شوێن هی تاوەرە (بڕوانە سەرەتای ئەم فایلە)
             left join lateral (
                    select x.lat, x.lng
                      from (select l.recorded_at as at, l.lat, l.lng
                              from public.locations l
                              join public.duty_sessions d7 on d7.id = l.session_id
                             where l.worker_id = w.id and d7.work_date = coalesce(p_date, public.iraq_now()::date)
                               and l.accuracy <= 50 and not l.mocked and l.recorded_at > n.recorded_at - interval '1 hour'
                            union all
                            select t.at, t.lat::double precision, t.lng::double precision
                              from public.track_points t
                              join public.duty_sessions d8 on d8.id = t.session_id
                             where t.worker_id = w.id and d8.work_date = coalesce(p_date, public.iraq_now()::date)
                               and t.acc <= 50 and t.at > n.recorded_at - interval '1 hour') x
                     where n.accuracy > 50 and n.accuracy <= 500
                     order by x.at desc limit 1) g
                    on sqrt(power((g.lat - n.lat) * 111320, 2)
                            + power((g.lng - n.lng) * 111320 * cos(radians(n.lat)), 2)) <= n.accuracy) last on true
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
   order by min(d.started_at) nulls last, w.name;$$;
revoke all on function public.duty_overview(text, date) from public, anon;
grant execute on function public.duty_overview(text, date) to authenticated;
