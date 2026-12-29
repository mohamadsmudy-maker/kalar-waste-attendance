-- 20270316000000_staff_complaints.sql
--
-- 📣 سکاڵای کارمەندان (یادداشتی سەرپەرشتیار، ٢٩/١٢/٢٠٢٦، خاڵی ٤):
--   کرێکار یان چاودێر سکاڵایەک بە نووسین، وێنە یان دەنگ دەنێرێت. تەنها سەرپەرشتیار (ئەدمین) دەیبینێت.
--   ناردنەکە ناوی نێرەرەکەی لەگەڵدایە (نهێنی نییە)؛ ئەپەکە پێش ناردن ئاگاداری دەکاتەوە.
--   وێنە و دەنگ لە bucketی complaints لە ژێر staff/<uid>/ هەڵدەگیرێن (تەنها ئەدمین دەیانخوێنێتەوە).
--   نێرەر تەنها لیستی سکاڵاکانی خۆی و دۆخەکەیان دەبینێت (نێردرا / بینرا)، نەک تێبینیی سەرپەرشتیار.

create table if not exists public.staff_complaints (
  id            bigserial primary key,
  user_id       uuid references public.profiles(id) on delete set null,
  worker_id     bigint references public.workers(id) on delete set null,
  sender_name   text not null,
  sender_role   text,
  team          text,
  body          text check (body is null or length(body) <= 2000),
  photo         text,
  voice         text,
  voice_seconds int check (voice_seconds is null or voice_seconds between 0 and 600),
  status        text not null default 'new' check (status in ('new', 'seen', 'done')),
  admin_note    text check (admin_note is null or length(admin_note) <= 1000),
  seen_by       text,
  seen_at       timestamptz,
  created_at    timestamptz not null default now(),
  check (body is not null or photo is not null or voice is not null)
);
create index if not exists staff_complaints_status_idx on public.staff_complaints (status, created_at desc);
create index if not exists staff_complaints_user_idx on public.staff_complaints (user_id, created_at desc);
alter table public.staff_complaints enable row level security;
revoke all on public.staff_complaints from anon, authenticated;

-- وێنە و دەنگ: هەمان bucketی سکاڵا (لە یەدەگدا هەیە)، بەڵام دەنگیش وەردەگرێت
update storage.buckets
   set allowed_mime_types = array['image/jpeg', 'image/png', 'image/webp',
                                  'audio/mp4', 'audio/m4a', 'audio/x-m4a', 'audio/aac', 'audio/wav', 'audio/x-wav',
                                  'audio/webm', 'audio/ogg', 'audio/mpeg']
 where id = 'complaints';
-- هەر کەسێک تەنها لە فۆڵدەری خۆیدا (staff/<uid>/...) دادەنێت؛ خوێندنەوە تەنها ئەدمین (complaints_read)
drop policy if exists staff_complaint_upload on storage.objects;
create policy staff_complaint_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'complaints'
              and auth.uid() is not null
              and name like 'staff/' || auth.uid()::text || '/%'
              and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role in ('worker', 'supervisor', 'admin')));

-- → 'ok' | 'forbidden' | 'empty' | 'invalid' | 'limit'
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
       where c.user_id = auth.uid() and c.created_at >= now() - interval '24 hours') >= 5 then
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
revoke all on function public.send_staff_complaint(text, text, text, int) from public, anon;
grant execute on function public.send_staff_complaint(text, text, text, int) to authenticated;

-- سکاڵاکانی خۆم: تەنها دەق و دۆخ (تێبینیی سەرپەرشتیار نا)
create or replace function public.my_staff_complaints()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select coalesce(jsonb_agg(jsonb_build_object(
           'id', c.id, 'created_at', c.created_at, 'body', c.body,
           'photo', c.photo is not null, 'voice', c.voice is not null, 'voice_seconds', c.voice_seconds,
           'status', c.status, 'seen_at', c.seen_at) order by c.created_at desc), '[]'::jsonb)
    from (select * from public.staff_complaints where user_id = auth.uid() order by created_at desc limit 50) c;
$$;
revoke all on function public.my_staff_complaints() from public, anon;
grant execute on function public.my_staff_complaints() to authenticated;

-- سەرپەرشتیار: هەموو سکاڵاکان ([p_status] null = هەموو)
create or replace function public.staff_complaints_list(p_status text default null)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  return (select coalesce(jsonb_agg(to_jsonb(c) || jsonb_build_object('phone', w.phone) order by c.created_at desc), '[]'::jsonb)
            from (select * from public.staff_complaints
                   where p_status is null or status = p_status
                   order by created_at desc limit 300) c
            left join public.workers w on w.id = c.worker_id);
end;
$$;
revoke all on function public.staff_complaints_list(text) from public, anon;
grant execute on function public.staff_complaints_list(text) to authenticated;

-- سەرپەرشتیار: بینیم / چارەسەر کرا (و تێبینی) → 'ok' | 'forbidden' | 'not_found' | 'invalid'
create or replace function public.set_staff_complaint(p_id bigint, p_status text, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  if p_status not in ('seen', 'done') then
    return 'invalid';
  end if;
  update public.staff_complaints
     set status = p_status,
         admin_note = coalesce(nullif(btrim(coalesce(p_note, '')), ''), admin_note),
         seen_by = coalesce(seen_by, public.my_name()),
         seen_at = coalesce(seen_at, now())
   where id = p_id;
  return case when found then 'ok' else 'not_found' end;
end;
$$;
revoke all on function public.set_staff_complaint(bigint, text, text) from public, anon;
grant execute on function public.set_staff_complaint(bigint, text, text) to authenticated;

-- 🔢 ژمارەی سکاڵا نوێیەکان لە ئاگادارییەکانی سەرپەرشتیار
create or replace function public.admin_alerts_data()
returns jsonb
language plpgsql stable security definer set search_path = public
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
                  where w.active and wd.expires_on is not null and wd.expires_on <= d + 30)
                + (select count(*) from public.vehicle_documents vd join public.vehicles v on v.id = vd.vehicle_id
                    where v.active and vd.expires_on is not null and vd.expires_on <= d + 30),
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
    -- 📣 سکاڵای کارمەندان کە سەرپەرشتیار هێشتا نەیبینیوە
    'staff_complaints', (select count(*) from public.staff_complaints where status = 'new'),
    'repairs', (select count(*) from public.vehicle_repairs where status = 'open'),
    -- 🚛 گۆڕینی سەیارەی چاوەڕوانی پەسەندکردن (ئەمڕۆ)
    'swaps', (select count(*) from public.vehicle_swaps where status = 'pending' and work_date >= d),
    -- 📦 بەشی کەرەستە کە زیاتر لە ٣ ڕۆژە لای چاودێرە و دابەش نەکراوە
    'lots', (select count(*) from public.store_lots
              where closed_at is null and qty > given and at < now() - interval '3 days'),
    -- 🛰 شوێنی ساختە لە دەوامدا، یان هەوڵی دەستپێکردن بە GPSی ساختە
    'mocked', (select count(*) from (
                 select d2.worker_id from public.duty_sessions d2
                  where d2.work_date = d
                    and (d2.mocked or exists (select 1 from public.locations l where l.session_id = d2.id and l.mocked))
                 union
                 select sa.worker_id from public.start_attempts sa where sa.work_date = d and sa.reason = 'mock') mk),
    'gps_off', (select count(distinct g.worker_id) from public.location_gaps_all(d) g where g.kind = 'gps_off'),
    -- تەنها ئەوانەی ئێستا لە کاتی کاردان
    'silent', (select count(*) from public.location_gaps_all(d) g where g.kind = 'silent' and g.to_at is null),
    -- 👁 هاتنی گومانلێکراو کە هێشتا بڕیاری لەسەر نەدراوە (ئەمڕۆ و دوو ڕۆژی پێشوو)
    'review', (select count(*) from public._duty_issues(d - 2, d) i
                where jsonb_array_length(i.issues) > 0
                  and not exists (select 1 from public.duty_reviews r
                                   where r.worker_id = i.worker_id and r.shift = i.shift and r.work_date = i.work_date)),
    -- 🛟 شەفتێک کە کەم کەسی تێدا دەستی پێکردووە و چاوەڕێی بڕیارە
    'holds', (select count(*) from public.auto_holds ah where ah.decision is null),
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
                       where h.deadline is not null and t > h.deadline and (public.rest_day(d) is null or public.friday_due(h.team, d))
                         and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                                      where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                         and not exists (select 1 from public.submissions sb
                                          where sb.team = h.team and sb.shift = h.shift and sb.work_date = d)));
end;$$;
revoke all on function public.admin_alerts_data() from public, anon, authenticated;
grant execute on function public.admin_alerts_data() to service_role;

-- 🔂 ئینتەرنێتی لاواز: هەمان سکاڵا دوو جار نانێردرێت
create or replace function public.once(p_key uuid, p_job text, p_args jsonb)
returns jsonb
language plpgsql security invoker
set search_path = public
as $$
declare
  a     jsonb := coalesce(p_args, '{}'::jsonb);
  r     jsonb;
  ok    boolean := true;
  v_old done_jobs;
  v_id  bigint;
begin
  if auth.uid() is null or p_key is null then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  -- هەمان کلیل لە هەمان کاتدا: لێرە چاوەڕێی یەکەمیان دەکات تا تەواو دەبێت
  insert into done_jobs (key, job) values (p_key, p_job) on conflict (key) do nothing;
  if not found then
    select * into v_old from done_jobs where key = p_key;
    if v_old.key is null or v_old.job <> p_job then
      raise exception 'invalid key' using errcode = '22023';
    end if;
    return v_old.result;
  end if;

  case p_job
    when 'store_receive' then
      r := to_jsonb(store_receive(
        p_item => (a ->> 'p_item')::bigint, p_qty => (a ->> 'p_qty')::numeric, p_cost => (a ->> 'p_cost')::numeric,
        p_note => a ->> 'p_note', p_receipt => a ->> 'p_receipt', p_supplier => a ->> 'p_supplier',
        p_photo => a ->> 'p_photo'));
      ok := r #>> '{}' = 'ok';

    when 'store_issue' then
      r := store_issue(
        p_item => (a ->> 'p_item')::bigint, p_qty => (a ->> 'p_qty')::numeric, p_worker => (a ->> 'p_worker')::bigint,
        p_vehicle => (a ->> 'p_vehicle')::bigint, p_note => a ->> 'p_note', p_replace => (a ->> 'p_replace')::bigint,
        p_reason => a ->> 'p_reason', p_scanned => (a ->> 'p_scanned')::boolean);
      ok := r ->> 'status' = 'ok';

    when 'store_lot_create' then
      r := store_lot_create(
        p_item => (a ->> 'p_item')::bigint, p_holder => (a ->> 'p_holder')::bigint, p_qty => (a ->> 'p_qty')::int,
        p_note => a ->> 'p_note');
      ok := r ->> 'status' = 'ok';

    when 'store_lot_give' then
      r := store_lot_give(
        p_lot => (a ->> 'p_lot')::bigint, p_worker => (a ->> 'p_worker')::bigint, p_reason => a ->> 'p_reason');
      ok := r ->> 'status' = 'ok';

    when 'store_lot_return' then
      r := store_lot_return(p_lot => (a ->> 'p_lot')::bigint, p_qty => (a ->> 'p_qty')::int, p_note => a ->> 'p_note');
      ok := r ->> 'status' = 'ok';

    when 'workshop_save' then
      r := workshop_save(
        p_vehicle => (a ->> 'p_vehicle')::bigint, p_kind => a ->> 'p_kind', p_work => a ->> 'p_work',
        p_parts => nullif(a -> 'p_parts', 'null'::jsonb), p_labor => (a ->> 'p_labor')::numeric,
        p_shop => a ->> 'p_shop', p_receipt => a ->> 'p_receipt', p_photo => a ->> 'p_photo',
        p_odometer => (a ->> 'p_odometer')::int, p_next_km => (a ->> 'p_next_km')::int,
        p_date => (a ->> 'p_date')::date, p_repair => (a ->> 'p_repair')::bigint,
        p_scanned => (a ->> 'p_scanned')::boolean);
      ok := r ->> 'status' = 'ok';

    when 'adjustments' then
      insert into adjustments (worker_id, kind, amount, work_date, shift, note, reason_id, days, photo, lat, lng)
      select x.worker_id, x.kind, x.amount, coalesce(x.work_date, iraq_now()::date), x.shift, x.note, x.reason_id,
             x.days, x.photo, x.lat, x.lng
        from jsonb_to_record(a) as x(worker_id bigint, kind text, amount numeric, work_date date, shift text, note text,
                                     reason_id bigint, days numeric, photo text, lat double precision, lng double precision)
      returning id into v_id;
      -- هەمان شێوەی select=*,workers(name,team),fine_reasons(title)
      select to_jsonb(j) || jsonb_build_object(
               'workers', (select jsonb_build_object('name', w.name, 'team', w.team) from workers w where w.id = j.worker_id),
               'fine_reasons', (select jsonb_build_object('title', f.title) from fine_reasons f where f.id = j.reason_id))
        into r from adjustments j where j.id = v_id;

    when 'vehicle_logs' then
      insert into vehicle_logs (vehicle_id, work_date, shift, trips, fuel_liters, fuel_cost, odometer, note)
      select x.vehicle_id, coalesce(x.work_date, iraq_now()::date), x.shift, coalesce(x.trips, 0),
             coalesce(x.fuel_liters, 0), coalesce(x.fuel_cost, 0), x.odometer, x.note
        from jsonb_to_record(a) as x(vehicle_id bigint, work_date date, shift text, trips int, fuel_liters numeric,
                                     fuel_cost numeric, odometer int, note text);
      r := to_jsonb('ok'::text);

    when 'vehicle_repairs' then
      insert into vehicle_repairs (vehicle_id, description, urgent, problem_photo)
      select x.vehicle_id, x.description, coalesce(x.urgent, false), x.problem_photo
        from jsonb_to_record(a) as x(vehicle_id bigint, description text, urgent boolean, problem_photo text);
      r := to_jsonb('ok'::text);

    when 'staff_import' then
      r := staff_import(p_rows => a -> 'p_rows');
      ok := r ->> 'status' = 'ok';

    when 'vehicles_import' then
      r := vehicles_import(p_rows => a -> 'p_rows');
      ok := r ->> 'status' = 'ok';

    when 'store_items_import' then
      r := store_items_import(p_rows => a -> 'p_rows');
      ok := r ->> 'status' = 'ok';

    when 'private_import' then
      r := private_import(p_rows => a -> 'p_rows');
      ok := r ->> 'status' = 'ok';

    when 'staff_complaint' then
      r := to_jsonb(send_staff_complaint(
        p_body => a ->> 'p_body', p_photo => a ->> 'p_photo', p_voice => a ->> 'p_voice',
        p_seconds => (a ->> 'p_seconds')::int));
      ok := r #>> '{}' = 'ok';

    else
      raise exception 'unknown_job' using errcode = '22023';
  end case;

  if ok then
    update done_jobs set result = r where key = p_key;
  else
    -- ڕەتکرایەوە (بۆ نموونە «ئەوەندە نییە»): دوای چاککردن هەمان کار دەکرێت دووبارە بنێردرێت
    delete from done_jobs where key = p_key;
  end if;
  return r;
end;
$$;
revoke all on function public.once(uuid, text, jsonb) from public, anon;
grant execute on function public.once(uuid, text, jsonb) to authenticated;
