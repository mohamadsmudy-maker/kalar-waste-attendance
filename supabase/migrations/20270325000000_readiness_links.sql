-- 🚀 ئامادەبوونی خستنەکار: هەر ناوێک کلیلی خۆی هەیە (ids)، تا کلیک لەسەری ڕاستەوخۆ شوێنی خۆی بکاتەوە.
-- کەس: id ـی کارمەند. ئۆتۆمبێل: id ـی ئۆتۆمبێل. شەفت: «تیم/شەفت». تیم: کلیلی تیم.

create or replace function public.launch_readiness()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
declare
  r jsonb := '[]'::jsonb;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  -- کرێکار و شۆفێری بێ ئەکاونت (کە مۆبایلیان هەیە)
  r := r || (select jsonb_build_object('key', 'workers_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select w.name, w.id::text as id, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.has_phone and w.job in ('worker', 'driver')
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- چاودێری بێ ئەکاونت
  r := r || (select jsonb_build_object('key', 'supervisors_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select w.name, w.id::text as id, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job = 'supervisor'
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- ستافی بێ ئەکاونت
  r := r || (select jsonb_build_object('key', 'staff_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select w.name, w.id::text as id, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job = 'staff'
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- ژمارەی مۆبایلی هەڵە (کەسێک کە دەڵێت مۆبایلی هەیە)
  r := r || (select jsonb_build_object('key', 'bad_phone', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select w.name, w.id::text as id, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.has_phone
                        and regexp_replace(coalesce(w.phone, ''), '\D', '', 'g') !~ '^(964|0)?7\d{9}$') x);
  -- 📱 ئەکاونتی هەیە بەڵام هێشتا لە مۆبایلەکەیەوە نەچووەتە ژوورەوە
  r := r || (select jsonb_build_object('key', 'workers_no_login', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select w.name as name, w.id::text as id, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job in ('worker', 'driver') and public.phone_state(w.id) = 'no_login') x);
  -- 🤳 وێنەی سەرەکیی پەسەندکراوی نییە: ناتوانێت دەست بە کار بکات
  r := r || (select jsonb_build_object('key', 'workers_no_photo', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select w.name as name, w.id::text as id, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job in ('worker', 'driver') and public.phone_state(w.id) = 'no_photo') x);
  -- 🕒 شەفتێک کە کرێکاری تێدایە بەڵام کاتی دەستپێک/کۆتایی نییە: دەستپێکردن تۆمار ناکرێت
  r := r || (select jsonb_build_object('key', 'shifts_no_hours', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select (t.name || ' — ' || s.name) as name, (t.key || '/' || s.key) as id, row_number() over (order by (t.name || ' — ' || s.name)) rn from public.teams t cross join public.shifts s
                       left join public.team_shift_hours h on h.team = t.key and h.shift = s.key
                      where (h.start_time is null or h.end_time is null)
                        and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                     where w.active and w.job in ('worker', 'driver')
                                       and coalesce(ws.team, w.team) = t.key and ws.shift = s.key)) x);
  -- ⏱ شەفتێکی زۆر درێژ: کاتی دەستپێک یان کۆتایی بە هەڵە نووسراوە (دوا کاتی دەستپێکردن و داخستنی دەوام بەم کاتانەیە)
  r := r || (select jsonb_build_object('key', 'shifts_long', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select (t.name || ' — ' || s.name || ' (' || to_char(h.start_time, 'HH24:MI') || '–' || to_char(h.end_time, 'HH24:MI') || ')') as name,
                            (h.team || '/' || h.shift) as id, row_number() over (order by (t.name || ' — ' || s.name)) rn
                       from public.team_shift_hours h join public.teams t on t.key = h.team join public.shifts s on s.key = h.shift
                      where h.team <> 'supervisors'
                        and (case when h.end_time <= h.start_time then interval '24 hours' else interval '0' end + (h.end_time - h.start_time)) > interval '12 hours'
                        and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                     where w.active and w.job in ('worker', 'driver')
                                       and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)) x);
  -- 🗺 تیمێک کە نە ناوچەی کار و نە شوێنی ناردنی ئامادەبوونی هەیە: ناتوانرێت بزانرێت لە شوێنی خۆی دەستی پێکردووە
  r := r || (select jsonb_build_object('key', 'teams_no_area', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select t.name as name, t.key as id, row_number() over (order by t.name) rn from public.teams t
                      where not exists (select 1 from public.team_areas a where a.team = t.key)
                        and exists (select 1 from public.workers w
                                     where w.active and w.job in ('worker', 'driver') and w.team = t.key
                                       and not exists (select 1 from public.attendance_points ap where ap.worker_id = w.id)
                                       and not exists (select 1 from public.send_places sp
                                                        where sp.worker_id = w.id
                                                           or (sp.team = t.key and exists (select 1 from public.worker_shifts ws
                                                                                            where ws.worker_id = w.id and ws.shift = sp.shift))))) x);
  -- سەیارەی بێ شۆفێر
  r := r || (select jsonb_build_object('key', 'vehicles_no_driver', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select v.name, v.id::text as id, row_number() over (order by v.name) rn from public.vehicles v
                      where v.active and v.driver_id is null) x);
  -- سەیارەی بێ گەڕەک
  r := r || (select jsonb_build_object('key', 'vehicles_no_zone', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'),
                'ids', coalesce(jsonb_agg(id order by name) filter (where rn <= 15), '[]'))
               from (select v.name, v.id::text as id, row_number() over (order by v.name) rn from public.vehicles v
                      where v.active and not exists (select 1 from public.vehicle_zones z where z.vehicle_id = v.id)) x);
  -- کۆڵانەکانی شار لەسەر سێرڤەر
  r := r || jsonb_build_object('key', 'streets_not_uploaded',
              'count', case when exists (select 1 from public.city_streets) then 0 else 1 end, 'names', '[]'::jsonb);
  -- بەرپرسی مەخزەن
  r := r || jsonb_build_object('key', 'no_store_keeper',
              'count', case when exists (select 1 from public.profiles where store_keeper) then 0 else 1 end, 'names', '[]'::jsonb);
  -- ئەدمینی بێ 2FA (لە کۆچی دواتر: admins_without_mfa)
  if to_regprocedure('public.admins_without_mfa()') is not null then
    r := r || (select jsonb_build_object('key', 'admins_no_mfa', 'count', count(*),
                  'names', coalesce(jsonb_agg(name order by name), '[]'))
                 from public.admins_without_mfa());
  end if;
  return r;
end;$$;
revoke all on function public.launch_readiness() from public, anon;
grant execute on function public.launch_readiness() to authenticated;
