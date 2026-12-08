-- supabase/migrations/20261208000000_push.sql
--
-- 🔔 ئاگادارکردنەوەی Firebase (FCM) بۆ ئەدمین، تەنانەت کاتێک ئەپەکە داخراوە.
--
-- ١) ئەپی ئەدمین تۆکنی مۆبایلەکەی لێرە پاشەکەوت دەکات (save_push_token).
-- ٢) هەر ٢ خولەک جارێک pg_cron فەنکشنی push-alerts بانگ دەکات.
-- ٣) فەنکشنەکە ژمارەکان (admin_alerts_data) لەگەڵ جاری پێشوو بەراورد دەکات و تەنها
--    ئەوەی زیادی کردووە بۆ مۆبایلی ئەدمینەکان دەنێرێت.
--
-- پێش جێبەجێکردن: لە خوارەوە <PROJECT_REF> بە ناسنامەی پرۆژەکەت بگۆڕە
-- (لە ناونیشانی Supabase: https://<PROJECT_REF>.supabase.co).
-- ئەم فایلە چەند جار جێبەجێ بکرێت هیچ کێشەیەک نییە.

-- Supabase هەردووکیانی هەیە؛ ئەگەر نەبوون (بۆ نموونە تاقیکردنەوەی ناوخۆیی) تەنها ئاگاداری دەدات
do $$
begin
  create extension if not exists pg_net;
  create extension if not exists pg_cron;
exception when others then
  raise warning 'pg_net / pg_cron نییە: ئاگادارکردنەوەی Firebase کار ناکات (%)', sqlerrm;
end;
$$;

-- ── تۆکنەکان ───────────────────────────────────────────────────────
create table if not exists public.push_tokens (
  token      text primary key,
  user_id    uuid not null references auth.users(id) on delete cascade,
  platform   text not null default 'android',
  off_groups text[] not null default '{}',  -- جۆرە کوژێنراوەکان لەم مۆبایلە
  updated_at timestamptz not null default now()
);
alter table public.push_tokens enable row level security;
revoke all on public.push_tokens from anon, authenticated;

-- ئەپی ئەدمین: تۆکنی ئەم مۆبایلە → 'ok' | 'forbidden'
create or replace function public.save_push_token(p_token text, p_platform text default 'android', p_off text[] default '{}')
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if coalesce(length(p_token), 0) < 20 or length(p_token) > 4096 then return 'invalid'; end if;
  insert into public.push_tokens (token, user_id, platform, off_groups, updated_at)
  values (p_token, auth.uid(), coalesce(p_platform, 'android'), coalesce(p_off, '{}'), now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform,
        off_groups = excluded.off_groups, updated_at = now();
  return 'ok';
end;
$$;
revoke all on function public.save_push_token(text, text, text[]) from public, anon;
grant execute on function public.save_push_token(text, text, text[]) to authenticated;

-- چوونەدەرەوە: تەنها تۆکنی خۆی دەسڕێتەوە
create or replace function public.delete_push_token(p_token text)
returns void
language sql security definer
set search_path = public
as $$ delete from public.push_tokens where token = p_token and user_id = auth.uid(); $$;
revoke all on function public.delete_push_token(text) from public, anon;
grant execute on function public.delete_push_token(text) to authenticated;

-- ── دۆخی فەنکشنەکە ─────────────────────────────────────────────────
create table if not exists public.push_state (
  id            int primary key default 1 check (id = 1),
  counts        jsonb,        -- ژمارەکانی جاری پێشوو
  not_submitted jsonb,
  last_run      timestamptz,
  fcm_ok        boolean not null default false,  -- کلیلی Firebase کار دەکات
  last_error    text
);
alter table public.push_state enable row level security;
revoke all on public.push_state from anon, authenticated;
insert into public.push_state (id) values (1) on conflict do nothing;

-- ئەپ: ئایا سێرڤەر ئاگادارکردنەوە دەنێرێت؟ (ئەگەر نا، ئەپ خۆی بە پشکنینی ناوخۆیی ئاگادار دەکاتەوە)
create or replace function public.push_ready()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin() and coalesce((select fcm_ok and last_run > now() - interval '10 minutes'
                                           from public.push_state where id = 1), false);
$$;
revoke all on function public.push_ready() from public, anon;
grant execute on function public.push_ready() to authenticated;

-- ── ژمارەکان: هەمان admin_alerts بێ پشکنینی ئەدمین (تەنها بۆ فەنکشنی سێرڤەر) ──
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
    'requests', (select count(*) from public.worker_requests where status = 'pending')
                + (select count(*) from public.attendance_corrections where status = 'pending'),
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

-- فەنکشنی push-alerts (service_role) پێویستی بەمانەیە؛ هەندێک پرۆژەی Supabase بە بنەڕەت نایدەن
grant select, update on public.push_state to service_role;
grant select, delete on public.push_tokens to service_role;
grant select (id, role) on public.profiles to service_role;

create or replace function public.admin_alerts()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return null; end if;
  return public.admin_alerts_data();
end;
$$;
revoke all on function public.admin_alerts() from public, anon;
grant execute on function public.admin_alerts() to authenticated;

-- ── هەر ٢ خولەک جارێک ──────────────────────────────────────────────
-- فەنکشنەکە تەنها ئەوە دەنێرێت کە بەڕاستی نوێیە، بۆیە بانگکردنی زیاتر هیچ زیانێکی نییە.
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: push-alerts دانەنرا';
    return;
  end if;
  perform cron.unschedule('push-alerts') where exists (select 1 from cron.job where jobname = 'push-alerts');
  perform cron.schedule('push-alerts', '*/2 * * * *', $cron$
    select net.http_post(
      url := 'https://<PROJECT_REF>.supabase.co/functions/v1/push-alerts',
      headers := '{"Content-Type": "application/json"}'::jsonb,
      body := '{}'::jsonb,
      timeout_milliseconds := 20000
    );
  $cron$);
end;
$$;

-- 📦 وێنەکان: سنووری قەبارە و جۆر (ئەپ تەنها JPEG ی بچووک، ~١٥٠KB، بار دەکات)
update storage.buckets set file_size_limit = 5242880, allowed_mime_types = array['image/jpeg','image/png','image/webp']
 where id in ('selfies', 'worker_docs', 'complaints');
