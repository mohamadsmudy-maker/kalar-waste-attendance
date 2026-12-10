-- 👤 داواکاریی ئەکاونت: بەشێکی جیا بۆ ئەو کەسانەی خۆیان ئەکاونتیان دروست کردووە و چاوەڕێی پەسەندکردنن.
--   • account_requests(): لیستی چاوەڕوانەکان + ئەو کرێکارەی هەمان ژمارەی مۆبایلی هەیە
--   • reject_account(): ڕەتکردنەوە (ئەکاونتەکە دەسڕێتەوە؛ تەنها ئەگەر هێشتا چاوەڕوان بێت)
--   • admin_alerts_data(): ژمارەی «accounts» (بۆ ئاگادارکردنەوە و لیستی کارەکانی ئەمڕۆ)

-- 07701234567 / +964 770 123 4567 / 7701234567 → 07701234567
create or replace function public.norm_phone(p text)
returns text
language sql immutable
set search_path = public
as $$
  select case
    when d ~ '^964' then '0' || substr(d, 4)
    when d ~ '^7' and length(d) = 10 then '0' || d
    else d end
    from (select regexp_replace(translate(coalesce(p, ''), '٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹', '01234567890123456789'),
                                '\D', '', 'g') d) x;
$$;

create or replace function public.account_requests()
returns table (id uuid, name text, phone text, created_at timestamptz,
               worker_id bigint, worker_name text, worker_team text, worker_job text, worker_taken boolean)
language sql stable security definer
set search_path = public
as $$
  select p.id, p.name, p.phone, p.created_at,
         w.id, w.name, t.name, w.job,
         w.id is not null and exists (select 1 from profiles o where o.worker_id = w.id and o.id <> p.id)
    from profiles p
    left join lateral (select w.* from workers w
                        where w.active and p.phone is not null and length(norm_phone(p.phone)) >= 10
                          and norm_phone(w.phone) = norm_phone(p.phone)
                        order by w.id limit 1) w on true
    left join teams t on t.key = w.team
   where public.is_admin() and p.role = 'pending'
   order by p.created_at desc;
$$;

create or replace function public.reject_account(p_user uuid)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if not exists (select 1 from profiles where id = p_user and role = 'pending') then return 'not_found'; end if;
  delete from auth.users where id = p_user;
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

revoke all on function public.account_requests() from public, anon;
grant execute on function public.account_requests() to authenticated;
revoke all on function public.reject_account(uuid) from public, anon;
grant execute on function public.reject_account(uuid) to authenticated;
