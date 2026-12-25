-- 🔔 ئاگاداریی خۆکار بۆ کارمەندان: غیاب، لێبڕین، مۆڵەت، مووچە، پشوو … خۆیان دەنێردرێن.
-- هەر جۆرێک سویچی خۆی هەیە (notice_settings) و سەرپەرشتیار دەتوانێت هەڵی بکات یان بیکوژێنێتەوە.
-- لە شریتی سەرەوەی ئەپ (my_announcements) دەردەکەون، و ئەگەر مۆبایلەکە تۆمار کرابێت وەک Push دەچن.

create table if not exists public.notice_settings (
  type text primary key,
  on_  boolean not null default true,
  n    int                                -- سنوور (تەنها بۆ many_absent و idle)
);
alter table public.notice_settings enable row level security;
revoke all on public.notice_settings from anon, authenticated;
insert into public.notice_settings (type, n) values
  ('absent', null), ('many_absent', 3), ('idle', 2), ('fine', null), ('overtime', null), ('leave', null),
  ('salary', null), ('holiday', null), ('document', null), ('list_late', null),
  -- ئەوانەی پێشتریش دەنێردران؛ ئێستا سویچیان هەیە
  ('paid', null), ('items', null), ('repairs', null), ('swaps', null), ('streets', null)
on conflict (type) do nothing;

create or replace function public.notice_on(p_type text)
returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select s.on_ from public.notice_settings s where s.type = p_type), false);
$$;
revoke all on function public.notice_on(text) from public, anon, authenticated;

create table if not exists public.staff_notices (
  id         bigserial primary key,
  user_id    uuid not null references public.profiles(id) on delete cascade,
  key        text not null,
  type       text not null,
  red        boolean not null default false,
  body       text not null,
  created_at timestamptz not null default now(),
  ends_at    timestamptz not null,
  unique (user_id, key)
);
create index if not exists staff_notices_live_idx on public.staff_notices (user_id, ends_at);
alter table public.staff_notices enable row level security;
revoke all on public.staff_notices from anon, authenticated;

-- ── ناردن ──
create or replace function public.notify_user(p_user uuid, p_type text, p_key text, p_body text, p_red boolean, p_hours int)
returns void language plpgsql security definer set search_path = public as $$
begin
  if p_user is null or not public.notice_on(p_type) then return; end if;
  insert into public.staff_notices (user_id, key, type, red, body, ends_at)
  values (p_user, p_key, p_type, coalesce(p_red, false), left(p_body, 300), now() + make_interval(hours => p_hours))
  on conflict (user_id, key) do nothing;
  if found and exists (select 1 from public.push_tokens t where t.user_id = p_user) then
    insert into public.push_outbox (user_id, key, title, body)
    values (p_user, 'nt-' || p_key, case when p_red then '🔴 ئاگاداری' else '🟢 ئاگاداری' end, left(p_body, 300))
    on conflict (user_id, key) do nothing;
  end if;
end;
$$;

create or replace function public.notify_staff(p_worker bigint, p_type text, p_key text, p_body text, p_red boolean, p_hours int)
returns void language sql security definer set search_path = public as $$
  select public.notify_user(p.id, p_type, p_key, p_body, p_red, p_hours)
    from public.profiles p where p.worker_id = p_worker and p.role in ('worker', 'supervisor');
$$;

create or replace function public.notify_all_staff(p_type text, p_key text, p_body text, p_red boolean, p_hours int)
returns void language sql security definer set search_path = public as $$
  select public.notify_user(u.id, p_type, p_key, p_body, p_red, p_hours) from public.announce_people(null, null) u(id);
$$;

-- هەڵەیەک ڕاست کرایەوە (غیاب ← ئامادە، لێبڕین سڕایەوە): ئاگادارییەکەش نامێنێت
create or replace function public.unnotify_staff(p_worker bigint, p_key text)
returns void language plpgsql security definer set search_path = public as $$
begin
  delete from public.staff_notices s using public.profiles p
   where p.worker_id = p_worker and s.user_id = p.id and s.key = p_key;
  delete from public.push_outbox o using public.profiles p
   where p.worker_id = p_worker and o.user_id = p.id and o.key = 'nt-' || p_key and o.sent_at is null;
end;
$$;
revoke all on function public.notify_user(uuid, text, text, text, boolean, int), public.notify_staff(bigint, text, text, text, boolean, int),
  public.notify_all_staff(text, text, text, boolean, int), public.unnotify_staff(bigint, text) from public, anon, authenticated;

create or replace function public.notice_day(p date) returns text language sql immutable set search_path = public as $$
  select (array['دووشەممە','سێشەممە','چوارشەممە','پێنجشەممە','هەینی','شەممە','یەکشەممە'])[extract(isodow from p)::int]
         || ' ' || to_char(p, 'DD/MM');
$$;
revoke all on function public.notice_day(date) from public, anon, authenticated;

-- ── ڕووداوەکان ──
-- هیچ هەڵەیەکی ئاگاداری نابێت کارە سەرەکییەکە (ناردنی لیست، لێبڕین، داخستنی مانگ) بوەستێنێت.

-- غیاب، و «زۆر غیاب» لە هەمان مانگدا
create or replace function public.notice_attendance_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_day date := public.iraq_now()::date; v_n int; v_lim int; v_key text;
begin
  v_key := 'absent-' || new.work_date || '-' || new.shift;
  if new.present then
    if tg_op = 'UPDATE' and not old.present then perform public.unnotify_staff(new.worker_id, v_key); end if;
    return null;
  end if;
  if (tg_op = 'UPDATE' and not old.present) or new.work_date < v_day - 1 or new.work_date > v_day
     or public.rest_day(new.work_date) is not null or public.on_leave(new.worker_id, new.shift, new.work_date) then
    return null;
  end if;
  perform public.notify_staff(new.worker_id, 'absent', v_key,
    'لە ' || public.notice_day(new.work_date) || ' (' || coalesce((select s.name from public.shifts s where s.key = new.shift), new.shift)
      || ') وەک ئامادەنەبوو تۆمار کرایت' || coalesce(': ' || nullif(btrim(new.note), ''), '') || '. ئەگەر هەڵەیە بە چاودێرەکەت بڵێ.', true, 24);
  if public.notice_on('many_absent') then
    select n into v_lim from public.notice_settings where type = 'many_absent';
    select count(distinct a.work_date) into v_n from public.attendance a
     where a.worker_id = new.worker_id and not a.present
       and a.work_date >= date_trunc('month', new.work_date)::date and a.work_date <= new.work_date
       and public.rest_day(a.work_date) is null and not public.on_leave(a.worker_id, a.shift, a.work_date);
    if v_n >= coalesce(v_lim, 3) then
      perform public.notify_staff(new.worker_id, 'many_absent', 'many-' || to_char(new.work_date, 'YYYY-MM') || '-' || coalesce(v_lim, 3),
        'لەم مانگەدا ' || v_n || ' ڕۆژ ئامادە نەبوویت. تکایە پابەندی کاتی کارەکەت بە؛ ئەگەر کێشەیەکت هەیە بە چاودێرەکەت بڵێ.', true, 72);
    end if;
  end if;
  return null;
exception when others then
  raise warning 'notice absent: %', sqlerrm;
  return null;
end;
$$;
drop trigger if exists zz_notice_attendance on public.attendance;
create trigger zz_notice_attendance after insert or update of present on public.attendance
  for each row execute function public.notice_attendance_trg();

-- لێبڕین و ئیزافی (تەنها دوای پەسەندکردن)
create or replace function public.notice_adjustment_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_why text; v_amt text;
begin
  if tg_op = 'DELETE' then
    perform public.unnotify_staff(old.worker_id, 'adj-' || old.id);
    return null;
  end if;
  if new.status <> 'approved' or (tg_op = 'UPDATE' and old.status = 'approved') or new.work_date < public.iraq_now()::date - 7 then return null; end if;
  v_why := coalesce(nullif(concat_ws(' — ', (select f.title from public.fine_reasons f where f.id = new.reason_id), nullif(btrim(new.note), '')), ''), '');
  v_amt := to_char(new.amount, 'FM999,999,999') || ' دینار';
  if new.kind = 'deduction' then
    if public.feature_on('worker_sees_fines') then
      perform public.notify_staff(new.worker_id, 'fine', 'adj-' || new.id,
        'لێبڕینی ' || v_amt || ' بۆ ' || public.notice_day(new.work_date) || ' تۆمار کرا' || case when v_why = '' then '' else ': ' || v_why end, true, 48);
    end if;
  else
    perform public.notify_staff(new.worker_id, 'overtime', 'adj-' || new.id,
      'ئیزافی' || case when new.days is not null then ' ' || trim_scale(new.days)::text || ' ڕۆژ'
                       when public.feature_on('worker_sees_money') then ' ' || v_amt else '' end
        || ' بۆ ' || public.notice_day(new.work_date) || ' بۆت نووسرا' || case when v_why = '' then '' else ': ' || v_why end, false, 48);
  end if;
  return null;
exception when others then
  raise warning 'notice adjustment: %', sqlerrm;
  return null;
end;
$$;
drop trigger if exists zz_notice_adjustment on public.adjustments;
create trigger zz_notice_adjustment after insert or update of status or delete on public.adjustments
  for each row execute function public.notice_adjustment_trg();

-- وەڵامی مۆڵەت
create or replace function public.notice_leave_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_when text;
begin
  if new.status not in ('approved', 'rejected') or (tg_op = 'UPDATE' and old.status = new.status) or new.to_date < public.iraq_now()::date - 1 then
    return null;
  end if;
  v_when := public.notice_day(new.from_date) || case when new.to_date > new.from_date then ' تا ' || public.notice_day(new.to_date) else '' end;
  perform public.notify_staff(new.worker_id, 'leave', 'leave-' || new.id || '-' || new.status,
    case when new.status = 'approved' then 'مۆڵەتەکەت پەسەند کرا: ' || v_when
         else 'داوای مۆڵەتەکەت ڕەت کرایەوە (' || v_when || ')' || coalesce(': ' || nullif(btrim(new.review_note), ''), '') end,
    new.status = 'rejected', 48);
  return null;
exception when others then
  raise warning 'notice leave: %', sqlerrm;
  return null;
end;
$$;
drop trigger if exists zz_notice_leave on public.leaves;
create trigger zz_notice_leave after insert or update of status on public.leaves
  for each row execute function public.notice_leave_trg();

-- وەستانی درێژ لە کاتی کاردا: کە گەیشتە سنوورەکە، یەک جار لە ڕۆژێکدا
create or replace function public.notice_idle_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_day date := public.iraq_now()::date; v_n int; v_lim int;
begin
  if new.reason is distinct from 'stationary' or (new.requested_at at time zone 'Asia/Baghdad')::date <> v_day or not public.notice_on('idle') then
    return null;
  end if;
  select n into v_lim from public.notice_settings where type = 'idle';
  select count(*) into v_n from public.presence_checks p
   where p.worker_id = new.worker_id and p.reason = 'stationary' and (p.requested_at at time zone 'Asia/Baghdad')::date = v_day;
  if v_n >= coalesce(v_lim, 2) then
    perform public.notify_staff(new.worker_id, 'idle', 'idle-' || v_day,
      'ئەمڕۆ ' || v_n || ' جار ماوەیەکی زۆر لە یەک شوێن وەستاویت. تکایە بەردەوام بە لە کارەکەت.', true, 10);
  end if;
  return null;
exception when others then
  raise warning 'notice idle: %', sqlerrm;
  return null;
end;
$$;
drop trigger if exists zz_notice_idle on public.presence_checks;
create trigger zz_notice_idle after insert on public.presence_checks
  for each row execute function public.notice_idle_trg();

-- مووچەی مانگ ئامادە کرا (داخستنی مانگ): بۆ هەمووان، یەک جار بۆ هەر مانگێک
create or replace function public.notice_salary_trg()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.month < (date_trunc('month', public.iraq_now()) - interval '1 month')::date then return null; end if;
  perform public.notify_all_staff('salary', 'salary-' || to_char(new.month, 'YYYY-MM'),
    'مووچەی مانگی ' || (array['کانوونی دووەم','شوبات','ئازار','نیسان','ئایار','حوزەیران','تەممووز','ئاب','ئەیلوول','تشرینی یەکەم','تشرینی دووەم','کانوونی یەکەم'])[extract(month from new.month)::int]
      || ' ئامادە کرا.' || case when public.feature_on('worker_sees_money') then ' وردەکارییەکەی لە «ئەکاونتەکەم» ببینە.' else '' end, false, 72);
  return null;
exception when others then
  raise warning 'notice salary: %', sqlerrm;
  return null;
end;
$$;
drop trigger if exists zz_notice_salary on public.closed_months;
create trigger zz_notice_salary after insert on public.closed_months
  for each row execute function public.notice_salary_trg();

-- ⏰ هەر ١٠ خولەک: پشووی سبەینێ (دوای ٦ی ئێوارە)، بەڵگەنامە (دوای ٩ی بەیانی)، لیستی نەنێردراوی چاودێر
create or replace function public.staff_notice_tick(p_now timestamp default null)
returns void language plpgsql security definer set search_path = public as $$
declare v_now timestamp := coalesce(p_now, public.iraq_now()); d date := v_now::date; t time := v_now::time; r record;
begin
  if t >= '18:00' then
    for r in select h.day, h.name from public.holidays h where h.day = d + 1 loop
      perform public.notify_all_staff('holiday', 'holiday-' || r.day, 'سبەینێ (' || public.notice_day(r.day) || ') پشووە: ' || r.name, false, 28);
    end loop;
  end if;
  if t >= '09:00' and t < '21:00' then
    for r in select wd.id, wd.worker_id, wd.title, wd.expires_on, wd.person,
                    case when wd.expires_on - d <= 1 then 1 when wd.expires_on - d <= 7 then 7 else 30 end as stage
               from public.worker_documents wd join public.workers w on w.id = wd.worker_id and w.active
              where wd.expires_on between d and d + 30 loop
      perform public.notify_staff(r.worker_id, 'document', 'doc-' || r.id || '-' || r.expires_on || '-' || r.stage,
        'بەڵگەنامەی «' || r.title || coalesce(' — ' || nullif(btrim(r.person), ''), '') || '» لە ' || to_char(r.expires_on, 'DD/MM/YYYY')
          || ' بەسەر دەچێت. تکایە نوێی بکەرەوە.', true, 24);
    end loop;
  end if;
  if public.feature_on('absence_deadline') then
    for r in select h.team, h.shift, tm.name as team_name, s.name as shift_name
               from public.team_shift_hours h join public.teams tm on tm.key = h.team join public.shifts s on s.key = h.shift
              where h.deadline is not null and h.team <> 'supervisors' and t > h.deadline and t < h.deadline + interval '2 hours'
                and (public.rest_day(d) is null or public.friday_due(h.team, d))
                and exists (select 1 from public.workers w join public.worker_shifts ws on ws.worker_id = w.id
                             where w.active and coalesce(ws.team, w.team) = h.team and ws.shift = h.shift)
                and not public.list_sent(h.team, h.shift, d) loop
      -- چاودێری ئەو شەفتە؛ ئەگەر شەفتی بۆ دیاری نەکرابێت، هەموو چاودێرانی تیمەکە
      perform public.notify_user(st.user_id, 'list_late', 'late-' || d || '-' || r.team || '-' || r.shift,
        'لیستی ئامادەبوونی «' || r.team_name || ' — ' || r.shift_name || '» نەنێردرا و کاتەکەی تەواو بوو. پەیوەندی بە ئیدارەوە بکە.', true, 10)
        from public.supervisor_teams st join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
       where st.team = r.team
         and (p.worker_id is null or not exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id)
              or exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id and ws.shift = r.shift));
    end loop;
  end if;
  delete from public.staff_notices where ends_at < now() - interval '30 days';
end;
$$;
revoke all on function public.staff_notice_tick(timestamp) from public, anon, authenticated;

-- ── ئەوانەی پێشتر هەبوون: سویچ + شریت ──
create or replace function public.notice_outbox_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_type text := case
    when new.key ~ '^pay-[0-9]+$' then 'paid'
    when new.key ~ '^(rc-s-|lot-|lots-eve-)' then 'items'
    when new.key ~ '^(rc-r-|rq-s-|rq-d-)' then 'repairs'
    when new.key ~ '^(swap-ok-|swap-d-)' then 'swaps'
    when new.key like 'cov-driver-%' then 'streets' end;
begin
  -- تەنها کارمەندان؛ ئەوەی بۆ ئەدمین دەچێت لێرە کۆنترۆڵ ناکرێت
  if v_type is null or not exists (select 1 from public.profiles p where p.id = new.user_id and p.role in ('worker', 'supervisor')) then return new; end if;
  if not public.notice_on(v_type) then return null; end if;
  insert into public.staff_notices (user_id, key, type, red, body, ends_at)
  values (new.user_id, new.key, v_type, new.title ~ '^(❌|⛔)' or v_type = 'streets', left(new.title || ' — ' || new.body, 300), now() + interval '24 hours')
  on conflict (user_id, key) do nothing;
  return new;
exception when others then
  raise warning 'notice outbox: %', sqlerrm;
  return new;
end;
$$;
drop trigger if exists zz_notice_outbox on public.push_outbox;
create trigger zz_notice_outbox before insert on public.push_outbox
  for each row execute function public.notice_outbox_trg();

create or replace function public.worker_item_pushes(p_since timestamptz)
returns table (user_id uuid, title text, body text, at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select p.id,
         case m.kind when 'out' then 'کەرەستەت پێدرا' else 'کەرەستەکە گەڕێنرایەوە بۆ مەخزەن' end,
         i.name || ' × ' || trim(trailing '.' from trim(trailing '0' from m.qty::text)) || ' ' || i.unit
           || case when m.kind = 'out' and coalesce(m.by_name, '') <> '' then ' • ' || m.by_name else '' end,
         m.at
    from public.store_moves m
    join public.store_items i on i.id = m.item_id
    join public.profiles p on p.worker_id = m.worker_id and p.role in ('worker', 'supervisor')
   where m.kind in ('out', 'return') and m.worker_id is not null
     and public.notice_on('items')
     and m.at > coalesce(p_since, now() - interval '10 minutes')
     and m.at > now() - interval '1 day'
   order by m.at;
$$;
revoke all on function public.worker_item_pushes(timestamptz) from public, anon, authenticated;
grant execute on function public.worker_item_pushes(timestamptz) to service_role;

-- ── شریتی ئەپ: نووسراوەکان + خۆکارەکان (ژمارەی خۆکار نەرێنییە) ──
create or replace function public.my_announcements()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'body', x.body, 'kind', x.kind, 'ends_at', x.ends_at, 'at', x.created_at,
                                               'personal', x.personal, 'auto', x.auto)
                            order by (x.kind = 'urgent') desc, x.created_at desc), '[]'::jsonb)
    from (select a.id, a.body, a.kind, a.ends_at, a.created_at, a.people is not null as personal, null::text as auto
            from public.announcements a
           where a.active and (a.ends_at is null or a.ends_at > now())
             and exists (select 1 from public.announce_people(a.teams, a.people) u(id) where u.id = auth.uid())
          union all
          (select -s.id, s.body, case when s.red then 'urgent' else 'info' end, s.ends_at, s.created_at,
                  s.type not in ('salary', 'holiday'), s.type
             from public.staff_notices s
            where s.user_id = auth.uid() and s.ends_at > now() and public.notice_on(s.type)
            order by s.created_at desc limit 20)) x
   where auth.uid() is not null;
$$;
revoke all on function public.my_announcements() from public, anon;
grant execute on function public.my_announcements() to authenticated;

-- ── کۆنترۆڵ ──
create or replace function public.notice_settings_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not public.is_admin() then '[]'::jsonb else coalesce((
    select jsonb_agg(jsonb_build_object('type', s.type, 'on', s.on_, 'n', s.n,
             'sent', (select count(*) from public.staff_notices x where x.type = s.type and x.created_at > now() - interval '30 days')))
      from public.notice_settings s), '[]'::jsonb) end;
$$;
revoke all on function public.notice_settings_list() from public, anon;
grant execute on function public.notice_settings_list() to authenticated;

-- [p_n]: null = وەک خۆی
create or replace function public.set_notice(p_type text, p_on boolean, p_n int default null)
returns text language plpgsql security definer set search_path = public as $$
declare v public.notice_settings;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if p_on is null or (p_n is not null and (p_type not in ('many_absent', 'idle') or p_n not between 1 and 15)) then return 'invalid'; end if;
  update public.notice_settings s set on_ = p_on, n = coalesce(p_n, s.n) where s.type = p_type returning * into v;
  if not found then return 'invalid'; end if;
  insert into public.audit_log (actor, actor_name, tbl, action, summary, new_row)
  values (auth.uid(), public.my_name(), 'announcements', 'update',
          'ئاگاداریی خۆکار «' || p_type || '»: ' || case when p_on then 'چالاک' else 'ناچالاک' end || coalesce(' (سنوور ' || v.n || ')', ''), to_jsonb(v));
  return 'ok';
end;
$$;
revoke all on function public.set_notice(text, boolean, int) from public, anon;
grant execute on function public.set_notice(text, boolean, int) to authenticated;

-- ئەپی کارمەند: کام جۆر چالاکە (ئاگادارکردنەوەی ناوخۆیی کاتێک Firebase کار ناکات)
create or replace function public.notices_on()
returns text[] language sql stable security definer set search_path = public as $$
  select coalesce(array_agg(s.type order by s.type), '{}') from public.notice_settings s where s.on_ and auth.uid() is not null;
$$;
revoke all on function public.notices_on() from public, anon;
grant execute on function public.notices_on() to authenticated;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: staff-notices دانەنرا';
    return;
  end if;
  perform cron.unschedule('staff-notices') where exists (select 1 from cron.job where jobname = 'staff-notices');
  perform cron.schedule('staff-notices', '4-59/10 * * * *', 'select public.staff_notice_tick()');
end $$;
