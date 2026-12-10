-- 📱 قۆناغی ٢: ئامادەبوونی خاوەن مۆبایل خۆکارە
--   • کرێکار/شۆفێری خاوەن مۆبایل کاتێک گەیشتە لای چاودێر و «دەستپێکردنی کار»ی داگرت ← ئامادە تۆمار دەکرێت.
--   • ئەگەر تا کۆتایی شەفت دوگمەی کاری دانەگرت ← خۆکار ئامادەنەبوو (هەینی و پشوو و مۆڵەت نا).
--   • چاودێر تەنها بێ مۆبایلەکان و خۆی دەنێرێت؛ دەتوانێت خاوەن مۆبایلێک وەک ئامادەنەبوو نیشانە بکات
--     (دوگمەی داگرتووە بەڵام لە شوێنی کار نییە).
--   • سویچ: phone_auto_attendance (بنەڕەت: ناچالاک). ئەدمین بە set_phone_auto چالاکی دەکات؛
--     تەنها ئەو شەفتانە دەگرێتەوە کە دوای چالاککردن دەست پێدەکەن.

create or replace function public.features()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'self_attendance',        false,
           'pay_by_days',            true,   -- ڕۆژی کار لە لیستی ئامادەبوونەوە: ئامادە + هەینی/پشوو + مۆڵەت؛ ڕۆژی بێ تۆمار پارەی نییە  -- قۆناغی ٢: کرێکار خۆی دوگمەی کار دادەگرێت (false = قۆناغی ١: تەنها چاودێر)
           'location_tracking',      true,   -- ناردنی شوێن لە کاتی کاردا
           'location_interval',      20,     -- هەر چەند خولەک جارێک
           'checkin_selfie',         true,   -- سێلفی لە کاتی دەستپێکردن
           'random_checks',          true,   -- پشکنینی لەناکاو
           'random_checks_count',    2,      -- چەند جار لە هەر شەفتێکدا
           'random_check_window',    10,     -- چەند خولەک بۆ وەڵامدانەوە
           'absence_deadline',       true,   -- کۆتا کاتی ئامادەنەبوون جێبەجێ بکرێت
           'together_alerts',        true,   -- ئاگاداری «دوو مۆبایل پێکەوە»
           'mismatch_alerts',        true,   -- ئاگاداری «چاودێر و ئەپ یەک ناڵێن»
           'supervisor_requests',    true,   -- چاودێر داوای زیادکردن/لابردن دەنێرێت
           'supervisor_adjustments', true,   -- چاودێر ئیزافی/لێبڕین تۆمار دەکات
           'supervisor_map',         true,   -- چاودێر نەخشە و ئاگادارییەکان دەبینێت
           'worker_sees_money',      true,   -- کرێکار مووچە و پارەی خۆی دەبینێت
           'worker_sees_fines',      true,   -- کرێکار لێبڕین و ئیزافی خۆی دەبینێت
           'signup',                 true,   -- دروستکردنی ئەکاونتی نوێ
           'device_lock',            true,   -- یەک ئەکاونت بۆ یەک مۆبایل (کرێکاران)
           'leave_requests',         true,   -- کرێکار لە ئەپەکەی خۆیەوە داوای مۆڵەت دەکات
           'leave_password',         true,   -- پاسۆرد بۆ جێهێشتنی کار پێش کات
           'face_reference',         true,   -- وێنەی سەرەکی پەسەندکراو پێش دەستپێکردنی کار
           'liveness',               true,   -- پشکنینی زیندوویی لە کاتی سێلفی
           'rest_day_overtime',      false,  -- کارکردن لە هەینی/پشوو = ئیزافی (بنەڕەت: نا، هەینی بەشێکە لە ٣٠ ڕۆژەکە)
           'block_mock_location',    true,   -- ڕێگری لە GPSی ساختە (Fake GPS)
           'stationary_check',       true,   -- مۆبایل ماوەیەک نەجووڵا ← پشکنینی یەکسەر
           'stationary_minutes',     20,     -- چەند خولەک وەستان
           'detailed_tracking',      true,   -- ڕێڕەوی ورد بەسەر کۆڵانەکاندا (تیمەکانی detailed_tracking)
           'detailed_seconds',       45,     -- هەر چەند چرکە جارێک
           'track_keep_days',        30,     -- ڕێڕەوی ورد چەند ڕۆژ هەڵدەگیرێت
           'stop_radius',            15,     -- ⏸ وەستان: لە ناو چەند مەتردا (GPSی مۆبایل ±٥–٢٠ م هەڵەی هەیە)
           'supervisor_tracking',    true,   -- 🛣 دوای ناردنی غیابات، ڕێڕەوی چاودێر تا کۆتایی شەفت تۆمار دەکرێت (قۆناغی ١یش)
           'face_match',             true,   -- 🤖 بەراوردی خۆکاری سێلفی بە وێنەی سەرەکی (لەسەر مۆبایل)
           'face_match_min',         50,     -- لە خوار ئەم نمرەیە ← «⚠️ لەوانەیە کەسێکی تر بێت»
           'phone_auto_attendance',  false,   -- 📱 قۆناغی ٢: خاوەن مۆبایل بە دوگمەی کار ئامادە دەبێت؛ چاودێر تەنها بێ مۆبایل و خۆی دەنێرێت
           'selfie_keep_days',       60)     -- سێلفی دوای چەند ڕۆژ خۆکار دەسڕدرێتەوە  -- کارکردن لە هەینی/پشوو = ئیزافی (بنەڕەت: نا، هەینی بەشێکە لە ٣٠ ڕۆژەکە)   -- پشکنینی زیندوویی لە کاتی سێلفی   -- یەک ئەکاونت بۆ یەک مۆبایل (کرێکاران)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
$$;

-- ئایا ئامادەبوونی ئەم کەسە لەم تیمەدا لە ئەپەکەیەوە دێت؟
create or replace function public.phone_auto(p_worker bigint, p_team text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.feature_on('phone_auto_attendance') and public.phase2(p_team)
     and exists (select 1 from public.workers w
                  where w.id = p_worker and w.has_phone and w.job in ('worker', 'driver'));
$$;
revoke all on function public.phone_auto(bigint, text) from public, anon;
grant execute on function public.phone_auto(bigint, text) to authenticated;

-- تێبینیی ئامادەنەبوونی خۆکار (بە هەمان دەق دەناسرێتەوە)
create or replace function public.auto_absent_note()
returns text language sql immutable as $$ select 'دوگمەی دەستپێکردنی کاری دانەگرت'::text $$;

create or replace function public.submit_attendance(
  p_team text, p_shift text, p_absent bigint[], p_date date default null,
  p_lat double precision default null, p_lng double precision default null, p_acc real default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_admin    boolean := public.is_admin();
  v_now      timestamp := public.iraq_now();
  v_date     date := coalesce(p_date, public.iraq_now()::date);
  v_deadline time;
  v_total    int;
  v_absent   int;
begin
  if not public.can_team(p_team) then
    return 'forbidden';
  end if;
  if not exists (select 1 from public.shifts s where s.key = p_shift) then
    return 'invalid';
  end if;
  select h.deadline into v_deadline from public.team_shift_hours h where h.team = p_team and h.shift = p_shift;
  if not v_admin then
    if v_date <> v_now::date then
      return 'forbidden';
    end if;
    if v_deadline is not null and v_now::time > v_deadline and public.feature_on('absence_deadline') then
      return 'closed';
    end if;
  end if;

  -- کرێکارانی چالاک، یان ئەوانەی پێشتر بۆ ئەو ڕۆژە تۆمار کراون
  create temporary table if not exists _roster (worker_id bigint primary key) on commit drop;
  truncate _roster;
  insert into _roster
  select w.id
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where public.effective_team(w.id, p_shift, v_date) = p_team   -- جێگرەوەکانیش؛ گوازراوەکان نا
     and (w.job in ('worker', 'driver') or (w.job = 'supervisor' and p_team = 'supervisors'))
     and not public.on_leave(w.id, p_shift, v_date)       -- مۆڵەتی پەسەندکراو: ئامادەنەبوون نییە
     -- 📱 قۆناغی ٢: خاوەن مۆبایل خۆی ئامادە دەبێت؛ تەنها ئەگەر چاودێر وەک ئامادەنەبوو نیشانەی کردبێت
     and (not public.phone_auto(w.id, p_team) or w.id = any (coalesce(p_absent, '{}'::bigint[])))
     and (w.active or exists (select 1 from public.attendance a
                               where a.worker_id = w.id and a.shift = p_shift and a.work_date = v_date));

  select count(*) into v_total from _roster;
  if v_total = 0 and not public.phase2(p_team) then
    return 'empty';
  end if;

  -- 📱 خاوەن مۆبایلێک کە دوگمەی کاری داگرتووە و چاودێر ئیتر وەک ئامادەنەبوو نیشانەی ناکات: دەگەڕێتەوە ئامادە
  update public.attendance a set present = true, note = null, marked_at = now()
   where a.work_date = v_date and a.shift = p_shift and a.team = p_team and not a.present
     and public.phone_auto(a.worker_id, p_team)
     and not (a.worker_id = any (coalesce(p_absent, '{}'::bigint[])))
     and exists (select 1 from public.duty_sessions d
                  where d.worker_id = a.worker_id and d.work_date = v_date and (d.shift = p_shift or d.shift is null));

  insert into public.attendance (worker_id, shift, work_date, team, present)
  select r.worker_id, p_shift, v_date, p_team,
         not (r.worker_id = any (coalesce(p_absent, '{}'::bigint[])))
    from _roster r
  on conflict (worker_id, shift, work_date)
    do update set present = excluded.present, team = excluded.team,
                  marked_at = case when public.attendance.present is distinct from excluded.present
                                   then now() else public.attendance.marked_at end,
                  note = case when excluded.present then null else public.attendance.note end;

  select count(*) into v_absent
    from public.attendance a
   where a.team = p_team and a.shift = p_shift and a.work_date = v_date and not a.present;

  if p_lat is null or p_lng is null or abs(p_lat) > 90 or abs(p_lng) > 180 then
    p_lat := null; p_lng := null; p_acc := null;
  end if;
  insert into public.submissions (team, shift, work_date, submitted_by, submitted_by_name, submitted_at, absent_count, total_count,
                                  lat, lng, accuracy)
  values (p_team, p_shift, v_date, auth.uid(), public.my_name(), now(), v_absent, v_total, p_lat, p_lng, p_acc)
  on conflict (team, shift, work_date)
    do update set submitted_by = excluded.submitted_by, submitted_by_name = excluded.submitted_by_name,
                  submitted_at = excluded.submitted_at,
                  lat = excluded.lat, lng = excluded.lng, accuracy = excluded.accuracy,
                  absent_count = excluded.absent_count, total_count = excluded.total_count;
  -- 🙋 چاودێر کە ئەمڕۆ لیستەکەی ناردووە، خۆی ئامادەیە (شوێنی ناردنەکەش تۆمار کراوە)
  --   تەنها ئەگەر ئەو شەفتەی هەبێت، مۆڵەت نەبێت، و پێشتر تۆمارێکی نەبێت (ئەدمین دەتوانێت بیگۆڕێت)
  if v_date = public.iraq_now()::date and public.my_staff_id() is not null
     and exists (select 1 from public.workers w where w.id = public.my_staff_id() and w.job = 'supervisor' and w.active)
     and exists (select 1 from public.worker_shifts ws where ws.worker_id = public.my_staff_id() and ws.shift = p_shift)
     and not public.on_leave(public.my_staff_id(), p_shift, v_date) then
    insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
    values (public.my_staff_id(), p_shift, v_date, 'supervisors', true, null, now())
    on conflict (worker_id, shift, work_date) do nothing;
  end if;
  return 'ok';
end;
$$;

-- ▶️ دەستپێکردنی کار ← ئامادە
create or replace function public.duty_auto_present()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare
  v_shift text := new.shift;
  v_team  text;
begin
  if v_shift is null then
    -- شەفتی نەناردووە: ئەگەر تەنها یەک شەفتی هەبێت، ئەوە
    select min(ws.shift) into v_shift from public.worker_shifts ws where ws.worker_id = new.worker_id
    having count(*) = 1;
  end if;
  if v_shift is null then
    return new;
  end if;
  v_team := public.effective_team(new.worker_id, v_shift, new.work_date);
  if v_team is null or not public.phone_auto(new.worker_id, v_team)
     or public.on_leave(new.worker_id, v_shift, new.work_date) then
    return new;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, marked_at)
  values (new.worker_id, v_shift, new.work_date, v_team, true, now())
  on conflict (worker_id, shift, work_date) do update
    set present = true, note = null, marked_at = now()
    -- تەنها ئامادەنەبوونی خۆکار دەگۆڕێت (درەنگ گەیشتنی ڕووداوەکان)، نەک نیشانەی چاودێر
    where not public.attendance.present and public.attendance.note = public.auto_absent_note();
  return new;
end;
$$;
revoke all on function public.duty_auto_present() from public, anon, authenticated;
drop trigger if exists duty_auto_present on public.duty_sessions;
create trigger duty_auto_present after insert on public.duty_sessions
  for each row execute function public.duty_auto_present();

-- ⏹ کۆتایی شەفت: خاوەن مۆبایلێک کە دوگمەی کاری دانەگرتووە ← ئامادەنەبوو
create or replace function public.phone_auto_absent(p_date date default null)
returns int
language plpgsql security definer
set search_path = public
as $$
declare
  v_date date := coalesce(p_date, public.iraq_now()::date);
  v_n    int;
begin
  if public.rest_day(v_date) is not null then
    return 0;
  end if;
  insert into public.attendance (worker_id, shift, work_date, team, present, note, marked_at)
  select w.id, h.shift, v_date, h.team, false, public.auto_absent_note(), now()
    from public.team_shift_hours h
    join public.worker_shifts ws on ws.shift = h.shift
    join public.workers w on w.id = ws.worker_id
   where h.end_time is not null
     and (v_date < public.iraq_now()::date or public.iraq_now()::time > h.end_time)
     and w.active
     and public.effective_team(w.id, h.shift, v_date) = h.team
     and public.phone_auto(w.id, h.team)
     and not public.on_leave(w.id, h.shift, v_date)
     -- تەنها شەفتەکانی دوای چالاککردن
     and (v_date + h.start_time) >= coalesce(
           (select (s.value #>> '{}')::timestamp from public.app_settings s where s.key = 'phone_auto_since'),
           '-infinity'::timestamp)
     and not exists (select 1 from public.duty_sessions d
                      where d.worker_id = w.id and d.work_date = v_date and (d.shift = h.shift or d.shift is null))
  on conflict (worker_id, shift, work_date) do nothing;
  get diagnostics v_n = row_count;
  return v_n;
end;
$$;
revoke all on function public.phone_auto_absent(date) from public, anon, authenticated;

-- 🔘 ئەدمین چالاک/ناچالاکی دەکات؛ کاتی چالاککردن هەڵدەگیرێت
create or replace function public.set_phone_auto(p_on boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  if p_on and not public.feature_on('phone_auto_attendance') then
    insert into public.app_settings (key, value) values ('phone_auto_since', to_jsonb(public.iraq_now()))
    on conflict (key) do update set value = excluded.value, updated_at = now();
  end if;
  return public.set_features(jsonb_build_object('phone_auto_attendance', p_on));
end;
$$;
revoke all on function public.set_phone_auto(boolean) from public, anon;
grant execute on function public.set_phone_auto(boolean) to authenticated;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: ئامادەنەبوونی خۆکاری خاوەن مۆبایل ناکرێت';
    return;
  end if;
  perform cron.unschedule('phone-auto-absent') where exists (select 1 from cron.job where jobname = 'phone-auto-absent');
  perform cron.schedule('phone-auto-absent', '*/10 * * * *', 'select public.phone_auto_absent()');
end;
$$;
