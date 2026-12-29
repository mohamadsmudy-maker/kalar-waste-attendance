-- 20270319000000_complaint_pickup_switches.sql
--
-- 🎛 سویچی سەرپەرشتیار بۆ سکاڵا و QR ـی «بۆ لایەنی تر»:
--   staff_complaints / complaint_voice / complaint_photo / complaints_per_day (1–20)
--   pickup_qr / pickup_qr_days (1–90)
-- سێرڤەر خۆی جێبەجێیان دەکات؛ ئەپەکە تەنها دوگمەکان دەشارێتەوە.

create or replace function public.features()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
begin
  return jsonb_build_object(
           'self_attendance',        false,
           'pay_by_days',            true,
           'location_tracking',      true,
           'location_interval',      20,
           'checkin_selfie',         true,
           'random_checks',          true,
           'random_checks_count',    2,
           'random_check_window',    10,
           'absence_deadline',       true,
           'together_alerts',        true,
           'mismatch_alerts',        true,
           'supervisor_requests',    true,
           'supervisor_adjustments', true,
           'supervisor_map',         true,
           'worker_sees_money',      true,
           'worker_sees_fines',      true,
           'signup',                 true,
           'device_lock',            true,
           'leave_requests',         true,
           'leave_password',         true,
           'face_reference',         true,
           'liveness',               true,
           'rest_day_overtime',      false,
           'block_mock_location',    true,
           'stationary_check',       true,
           'stationary_minutes',     20,
           'detailed_tracking',      true,
           'detailed_seconds',       45,
           'track_keep_days',        30,
           'stop_radius',            15,
           'supervisor_tracking',    true,
           'face_match',             true,
           'face_match_min',         50,
           'phone_auto_attendance',  false,
           'late_minutes',           30,
           'late_is_absent',         true,
           'outage_guard',           true,
           'outage_percent',         50,
           'new_phone_wait',         true,
           'auto_end',               true,
           'start_reminders',        true,
           'start_by_supervisor',    true,
           'start_by_driver',        true,
           'attendance_point',       false,
           'selfie_keep_days',       60,
           'leave_via_supervisor',   true,
           'leave_monthly',          2,
           'absence_fine',           true,
           'absence_fine_days',      3,
           'absence_fine_amount',    5000)
         -- jsonb_build_object زیاتر لە ١٠٠ ئارگومێنت وەرناگرێت، بۆیە دوو بەشە
         || jsonb_build_object(
           'staff_complaints',       true,
           'complaint_voice',        true,
           'complaint_photo',        true,
           'complaints_per_day',     5,
           'pickup_qr',              true,
           'pickup_qr_days',         30)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
end;$$;

create or replace function public.set_features(p_values jsonb)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_clean jsonb := '{}';
  k text;
  v jsonb;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  for k, v in select * from jsonb_each(coalesce(p_values, '{}')) loop
    if not (public.features() ? k) or jsonb_typeof(v) <> jsonb_typeof(public.features()->k) then
      continue;
    end if;
    if k = 'location_interval' then v := to_jsonb(least(greatest(v::int, 5), 120)); end if;
    if k = 'random_checks_count' then v := to_jsonb(least(greatest(v::int, 1), 5)); end if;
    if k = 'random_check_window' then v := to_jsonb(least(greatest(v::int, 3), 60)); end if;
    if k = 'selfie_keep_days' then v := to_jsonb(least(greatest(v::int, 14), 365)); end if;
    if k = 'stationary_minutes' then v := to_jsonb(least(greatest(v::int, 10), 120)); end if;
    if k = 'detailed_seconds' then v := to_jsonb(least(greatest(v::int, 15), 300)); end if;
    if k = 'track_keep_days' then v := to_jsonb(least(greatest(v::int, 7), 90)); end if;
    if k = 'stop_radius' then v := to_jsonb(least(greatest(v::int, 3), 100)); end if;
    if k = 'late_minutes' then v := to_jsonb(least(greatest(v::int, 5), 240)); end if;
    if k = 'outage_percent' then v := to_jsonb(least(greatest(v::int, 10), 90)); end if;
    if k = 'face_match_min' then v := to_jsonb(least(greatest(v::int, 20), 95)); end if;
    if k = 'leave_monthly' then v := to_jsonb(least(greatest(v::int, 1), 10)); end if;
    if k = 'absence_fine_days' then v := to_jsonb(least(greatest(v::int, 1), 15)); end if;
    if k = 'absence_fine_amount' then v := to_jsonb(least(greatest(round(v::numeric / 250) * 250, 250), 100000)::int); end if;
    if k = 'complaints_per_day' then v := to_jsonb(least(greatest(v::int, 1), 20)); end if;
    if k = 'pickup_qr_days' then v := to_jsonb(least(greatest(v::int, 1), 90)); end if;
    v_clean := v_clean || jsonb_build_object(k, v);
  end loop;
  insert into public.app_settings (key, value) values ('features', v_clean)
  on conflict (key) do update set value = public.app_settings.value || excluded.value, updated_at = now();
  return 'ok';
end;$$;

create or replace function public.send_staff_complaint(p_body text default null, p_photo text default null,
                                                       p_voice text default null, p_seconds int default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_me     public.profiles;
  v_body   text := nullif(btrim(coalesce(p_body, '')), '');
  v_dir    text := 'staff/' || auth.uid()::text || '/';
  v_worker bigint;
  v_name   text;
  v_team   text;
  v_id     bigint;
  v_admin  uuid;
begin
  select * into v_me from public.profiles where id = auth.uid();
  if auth.uid() is null or v_me.id is null or v_me.role not in ('worker', 'supervisor', 'admin') then
    return 'forbidden';
  end if;
  if not public.feature_on('staff_complaints') then
    return 'off';
  end if;
  if (p_voice is not null and not public.feature_on('complaint_voice'))
     or (p_photo is not null and not public.feature_on('complaint_photo')) then
    return 'part_off';
  end if;
  if v_body is null and p_photo is null and p_voice is null then
    return 'empty';
  end if;
  if length(coalesce(v_body, '')) > 2000
     or (p_photo is not null and (p_photo not like v_dir || '%' or p_photo like '%..%'))
     or (p_voice is not null and (p_voice not like v_dir || '%' or p_voice like '%..%')) then
    return 'invalid';
  end if;
  -- زۆر ناردن لە یەک ڕۆژدا ناکرێت
  if (select count(*) from public.staff_complaints c
       where c.user_id = auth.uid() and c.created_at >= now() - interval '24 hours') >= coalesce((public.features()->>'complaints_per_day')::int, 5) then
    return 'limit';
  end if;
  v_worker := public.my_staff_id();
  select w.name, w.team into v_name, v_team from public.workers w where w.id = v_worker;
  insert into public.staff_complaints (user_id, worker_id, sender_name, sender_role, team, body, photo, voice, voice_seconds)
  values (auth.uid(), v_worker, coalesce(nullif(v_name, ''), public.my_name(), 'بێ ناو'), v_me.role,
          (select t.name from public.teams t where t.key = v_team),
          v_body, p_photo, p_voice, case when p_voice is not null then least(greatest(coalesce(p_seconds, 0), 0), 600) end)
  returning id into v_id;
  -- 🔔 مۆبایلی سەرپەرشتیاران
  for v_admin in select p.id from public.profiles p
                  where p.role = 'admin' and p.id <> auth.uid()
                    and exists (select 1 from public.push_tokens t where t.user_id = p.id) loop
    insert into public.push_outbox (user_id, key, title, body)
    values (v_admin, 'sc-' || v_id, '📣 سکاڵای کارمەند',
            coalesce(nullif(v_name, ''), public.my_name(), 'کارمەندێک') || ': '
              || coalesce(left(v_body, 140), case when p_voice is not null then 'سکاڵای دەنگی' else 'وێنە' end))
    on conflict (user_id, key) do nothing;
  end loop;
  return 'ok';
end;
$$;

create or replace function public.pickup_ticket(p_party text)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  v_party text := regexp_replace(btrim(coalesce(p_party, '')), '\s+', ' ', 'g');
  v_staff bigint := public.my_own_staff_id();
  r public.pickup_tickets;
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;
  if not public.feature_on('pickup_qr') then
    return jsonb_build_object('status', 'off');
  end if;
  if v_staff is null then
    return jsonb_build_object('status', 'no_staff');
  end if;
  if length(v_party) not between 2 and 120 then
    return jsonb_build_object('status', 'invalid');
  end if;
  select * into r from public.pickup_tickets t
   where t.worker_id = v_staff and lower(t.party) = lower(v_party) and t.created_at > now() - make_interval(days => greatest(coalesce((public.features()->>'pickup_qr_days')::int, 30) - 5, 1))
   order by t.created_at desc limit 1;
  if not found then
    insert into public.pickup_tickets (worker_id, party) values (v_staff, v_party) returning * into r;
  end if;
  return jsonb_build_object('status', 'ok', 'id', r.id, 'party', r.party, 'at', r.created_at);
end;
$$;

create or replace function public.store_lookup(p_code text)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; r record;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := public.badge_worker(substring(c from '[0-9]+$')::bigint);
    select w.id, w.name, w.job, w.title, w.team, w.active, w.photo into r from workers w where w.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team);
  -- 📦 «بۆ لایەنی تر»: QR ـی سەرپەرشتیار بە ناوی ئەو لایەنەی کەرەستەکەی بۆ دەبات
  elsif c ~ '^KP[:\-]0*[0-9]{1,12}$' then
    select t.id, t.party, t.created_at, w.id wid, w.name, w.job, w.title, w.team, w.active into r
      from pickup_tickets t join workers w on w.id = t.worker_id
     where t.id = substring(c from '[0-9]+$')::bigint;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    if not public.feature_on('pickup_qr') then return jsonb_build_object('status', 'off'); end if;
    if r.created_at < now() - make_interval(days => coalesce((public.features()->>'pickup_qr_days')::int, 30)) then return jsonb_build_object('status', 'expired'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.wid, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team,
                              'for', r.party, 'ticket', r.id);
  elsif c ~ '^KV[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select v.id, v.name, v.plate, v.active into r from vehicles v where v.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'vehicle',
                              'id', r.id, 'name', r.name, 'plate', r.plate,
                              'driver', (select w.name from workers w where w.id = public.receipt_vehicle_driver(r.id)));
  end if;
  return jsonb_build_object('status', 'unknown');
end;
$$;
