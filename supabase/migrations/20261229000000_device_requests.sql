-- 📱 داوای ڕێگەپێدانی مۆبایلی نوێ: کرێکارێک کە مۆبایلەکەی گۆڕیوە، لە شاشەی «بەستراوە بە مۆبایلێکی تر»
--    دوگمەیەک دادەگرێت و داواکارییەکەی دەچێتە لای ئەدمین (ئاگادارکردنەوە + بەشی داواکارییەکان).
alter table public.profiles add column if not exists device_request_at timestamptz;

-- کرێکار: داوا دەکات → 'ok' | 'not_bound' | 'not_found'
create or replace function public.request_new_device()
returns text
language plpgsql security definer
set search_path = public
as $$
declare v_dev text;
begin
  select device_id into v_dev from profiles where id = auth.uid();
  if not found then return 'not_found'; end if;
  if v_dev is null then return 'not_bound'; end if;
  update profiles set device_request_at = coalesce(device_request_at, now()) where id = auth.uid();
  return 'ok';
end;
$$;

-- کرێکار: داواکارییەکەم نێردراوە؟ (بۆ پیشاندانی «نێردرا» دوای نوێکردنەوە)
create or replace function public.my_device_request()
returns timestamptz
language sql stable security definer
set search_path = public
as $$ select device_request_at from profiles where id = auth.uid(); $$;

-- ئەدمین: لیستی داواکارییەکان
create or replace function public.device_requests()
returns table (id uuid, name text, phone text, requested_at timestamptz, bound_at timestamptz,
               worker_name text, worker_team text)
language sql stable security definer
set search_path = public
as $$
  select p.id, p.name, p.phone, p.device_request_at, p.device_bound_at, w.name, t.name
    from profiles p
    left join workers w on w.id = p.worker_id
    left join teams t on t.key = w.team
   where public.is_admin() and p.device_request_at is not null and p.device_id is not null
   order by p.device_request_at desc;
$$;

-- ئەدمین: ڕەتکردنەوە (مۆبایلە کۆنەکە وەک خۆی دەمێنێت) → 'ok' | 'forbidden'
create or replace function public.deny_device_request(p_user uuid)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  update profiles set device_request_at = null where id = p_user;
  return 'ok';
end;
$$;

-- ڕێگەدان بە مۆبایلی نوێ داواکارییەکەش دادەخات
create or replace function public.reset_device(p_user uuid)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  update public.profiles set device_id = null, device_bound_at = null, device_blocked_at = null,
                             device_request_at = null where id = p_user;
  return 'ok';
end;
$$;

create or replace function public.admin_alerts_data()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  t time := public.iraq_now()::time;
begin
  return jsonb_build_object(
    -- 🪪 بەڵگەنامەی بەسەرچوو یان لە ماوەی ٣٠ ڕۆژدا بەسەردەچێت (کرێکاری چالاک)
    -- هەردوو ڕووی یەک کارت یەک دەژمێردرێن (وەک لیستەکەی ئەپ)
    'expiring', (select count(distinct (wd.worker_id, wd.relation, wd.person,
                                        replace(replace(wd.title, ' - پێشەوە', ''), ' - پشتەوە', ''), wd.expires_on))
                   from public.worker_documents wd join public.workers w on w.id = wd.worker_id
                  where w.active and wd.expires_on is not null and wd.expires_on <= d + 30),
    -- 🗺️ کرێکاری سەر کار کە ئێستا لە دەرەوەی ناوچەی تیمەکەیەتی
    'outside', public.outside_now_count(),
    'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
    -- 👤 ئەکاونتی نوێ کە چاوەڕێی پەسەندکردنن
    'accounts', (select count(*) from public.profiles where role = 'pending'),
    -- 📱 کرێکار مۆبایلی گۆڕیوە و داوای ڕێگەپێدانی کردووە
    'devices', (select count(*) from public.profiles where device_request_at is not null and device_id is not null),
    'leaves', (select count(*) from public.leaves where status = 'pending'),
    'overtime', (select count(*) from public.adjustments where status = 'pending'),
    'faces', (select count(*) from public.workers where face_status = 'pending'),
    'complaints', (select count(*) from public.complaints where status = 'open'),
    'repairs', (select count(*) from public.vehicle_repairs where status = 'open'),
    'mocked', (select count(distinct d2.worker_id) from public.duty_sessions d2
                where d2.work_date = d
                  and (d2.mocked or exists (select 1 from public.locations l where l.session_id = d2.id and l.mocked))),
    'gps_off', (select count(distinct g.worker_id) from public.location_gaps(d) g where g.kind = 'gps_off'),
    'silent', (select count(*) from public.location_gaps(d) g where g.kind = 'silent'),
    'together', (select count(*) from public.together_events e where e.work_date = d),
    'missed_checks', (select count(*) from public.presence_checks c
                       join public.duty_sessions d3 on d3.id = c.session_id
                      where d3.work_date = d and c.answered_at is null
                        and now() > c.requested_at + make_interval(mins => c.window_minutes)),
    -- تیم/شەفتێک کە کۆتا کاتی ئامادەنەبوونی تێپەڕیوە و نەنێردراوە (هەینی و پشوو نا)
    'not_submitted', (select coalesce(jsonb_agg(tm.name || ' — ' || s.name), '[]')
                        from public.team_shift_hours h
                        join public.teams tm on tm.key = h.team
                        join public.shifts s on s.key = h.shift
                       where h.deadline is not null and t > h.deadline and public.rest_day(d) is null
                         and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                      where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                         and not exists (select 1 from public.submissions sb
                                          where sb.team = h.team and sb.shift = h.shift and sb.work_date = d)));
end;
$$;
revoke all on function public.admin_alerts_data() from public, anon, authenticated;
grant execute on function public.admin_alerts_data() to service_role;

revoke all on function public.request_new_device() from public, anon;
grant execute on function public.request_new_device() to authenticated;
revoke all on function public.my_device_request() from public, anon;
grant execute on function public.my_device_request() to authenticated;
revoke all on function public.device_requests() from public, anon;
grant execute on function public.device_requests() to authenticated;
revoke all on function public.deny_device_request(uuid) from public, anon;
grant execute on function public.deny_device_request(uuid) to authenticated;
revoke all on function public.reset_device(uuid) from public, anon;
grant execute on function public.reset_device(uuid) to authenticated;
