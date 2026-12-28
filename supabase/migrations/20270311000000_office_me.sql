-- 👔 ستافی ئیدارە لە ئەپی خۆیدا بە پیشەی خۆی دەردەکەوێت، نەک بە کرێکار.
--   هەر تۆمارێک دەبێت تیمێکی هەبێت، بۆیە ستاف لەسەر تیمی «سەر جادە» دانراون؛ ئەو ناوە هی ئەوان نییە.
--   me(): ناونیشانی کار (title) زیاد کرا، و شوێنی ستاف «ئیدارە»ـیە.
create or replace function public.me()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'id', p.id, 'name', p.name, 'phone', p.phone, 'role', p.role,
           'teams', coalesce((select jsonb_agg(t.key order by t.sort)
                                from public.teams t where public.can_team(t.key)), '[]'::jsonb),
           'staff', (select jsonb_build_object('id', w.id, 'name', w.name, 'photo', w.photo, 'job', w.job)
                       from public.workers w where w.id = p.worker_id and p.role in ('worker', 'supervisor')),
           'worker', (select jsonb_build_object(
                               'id', w.id, 'name', w.name, 'team', w.team, 'active', w.active, 'phone', w.phone,
                               'job', w.job, 'title', btrim(coalesce(w.title, '')), 'photo', w.photo,
                               'face_ref', w.face_ref, 'face_status', w.face_status,
                               -- پشکنینی مۆبایلی وەستاو نییە: شۆفێری کابیسە (چاوەڕێی زبڵدان دەکات) و پاسەوان
                               'no_still_check', (w.job = 'driver' and (w.team = 'compactor' or coalesce(w.title, '') like '%کابیسە%'))
                                                 or coalesce(w.title, '') like '%پاسەوان%',
                               -- ڕێڕەوی ورد: کرێکار و چاودێر لە تیمێکی detailed_tracking (شۆفێر نا)
                               'detailed', public.feature_on('detailed_tracking') and w.job in ('worker', 'supervisor')
                                           and coalesce((select t.detailed_tracking from public.teams t where t.key = w.team), true),
                               -- ستافی ئیدارە تیمی نییە (تیمەکەی تەنها جێگرەوەیە): شوێنەکەی ئیدارەیە
                               'team_name', case when w.job = 'staff'
                                                 then 'ئیدارە' || coalesce(' — ' || nullif(btrim(w.payroll_group), ''), '')
                                                 else (select t.name from public.teams t where t.key = w.team) end,
                               -- 🚦 قۆناغی ٢: خۆی دوگمەی کار دادەگرێت
                               'self_attendance', public.phase2(w.team),
                               'shifts', coalesce((select jsonb_agg(jsonb_build_object(
                                                     'key', s.key, 'name', s.name,
                                                     'start', to_char(h.start_time, 'HH24:MI'),
                                                     'end', to_char(h.end_time, 'HH24:MI')) order by s.sort)
                                                    from public.worker_shifts ws
                                                    join public.shifts s on s.key = ws.shift
                                                    left join public.team_shift_hours h
                                                           on h.team = coalesce(ws.team, w.team) and h.shift = ws.shift
                                                   where ws.worker_id = w.id), '[]'::jsonb))
                        from public.workers w
                       where w.id = p.worker_id and p.role in ('worker', 'supervisor')))
    from public.profiles p where p.id = auth.uid();
$$;
