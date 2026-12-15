-- 🔒 پێداچوونەوەی ئاسایش و خێرایی (کانوونی یەکەم ٢٠٢٦)
--  1) فەنکشنەکانی شوێنی ئامادەبوون بێ چوونەژوورەوە نەکرێنەوە
--  2) push-alerts تەنها بە کلیلی نهێنیی cron
--  3) سنووری قەبارە بۆ فایلی releases
--  5) هەڵوەشاندنەوەی هەموو QR ـەکانی چوونەژوورەوە بە یەک دوگمە
-- 11) یاساکانی RLS: auth.uid() یەکجار دەژمێردرێت نەک بۆ هەر ڕیزێک
-- 12) index بۆ پەیوەندییە گرنگەکان
-- 13) پاکسازیی خۆکاری داتای کۆن (ڕۆژانە)

-- ── 1 ───────────────────────────────────────────────────────────────
-- features() دەمێنێتەوە بۆ anon چونکە پەڕەی چوونەژوورەوە پێش login دەیخوێنێتەوە (تەنها سویچن).
revoke execute on function public.attendance_points_list() from anon, public;
revoke execute on function public.clear_attendance_point(bigint) from anon, public;
revoke execute on function public.my_attendance_point() from anon, public;
revoke execute on function public.set_attendance_point(bigint, double precision, double precision, integer, text) from anon, public;
revoke execute on function public.submit_my_attendance(text, boolean, double precision, double precision, real) from anon, public;
grant execute on function public.attendance_points_list() to authenticated;
grant execute on function public.clear_attendance_point(bigint) to authenticated;
grant execute on function public.my_attendance_point() to authenticated;
grant execute on function public.set_attendance_point(bigint, double precision, double precision, integer, text) to authenticated;
grant execute on function public.submit_my_attendance(text, boolean, double precision, double precision, real) to authenticated;

-- ── 2 ───────────────────────────────────────────────────────────────
alter table public.push_state
  add column if not exists cron_key text not null default encode(extensions.gen_random_bytes(24), 'hex');

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: push-alerts نوێ نەکرایەوە';
    return;
  end if;
  perform cron.unschedule('push-alerts') where exists (select 1 from cron.job where jobname = 'push-alerts');
  perform cron.schedule('push-alerts', '*/2 * * * *', $cmd$
    select net.http_post(
      url := 'https://lixztsssnibhapwokgpl.supabase.co/functions/v1/push-alerts',
      headers := jsonb_build_object('Content-Type', 'application/json',
                                    'x-cron-key', (select cron_key from public.push_state where id = 1)),
      body := '{}'::jsonb,
      timeout_milliseconds := 20000
    );
  $cmd$);
end $$;

-- ── 3 ───────────────────────────────────────────────────────────────
update storage.buckets
   set file_size_limit = 104857600,  -- 100 MB
       allowed_mime_types = array['application/vnd.android.package-archive', 'application/octet-stream']
 where id = 'releases';

-- ── 5 ───────────────────────────────────────────────────────────────
create or replace function public.admin_revoke_all_login_qr()
returns int
language plpgsql security definer
set search_path = public
as $$
declare n int;
begin
  if not public.is_admin() then return -1; end if;
  delete from public.login_qr;
  get diagnostics n = row_count;
  if n > 0 then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'delete',
            'هەموو QR ـەکانی چوونەژوورەوە هەڵوەشانەوە (' || n || ' کارت)');
  end if;
  return n;
end;
$$;
revoke all on function public.admin_revoke_all_login_qr() from public, anon;
grant execute on function public.admin_revoke_all_login_qr() to authenticated;

-- ── 11 ──────────────────────────────────────────────────────────────
alter policy read_all on public.team_shift_hours using ((select auth.uid()) is not null);
alter policy read_all on public.shifts          using ((select auth.uid()) is not null);
alter policy read_all on public.fine_reasons    using ((select auth.uid()) is not null);
alter policy read_all on public.holidays        using ((select auth.uid()) is not null);
alter policy read_all on public.exchange_rates  using ((select auth.uid()) is not null);
alter policy read_own on public.profiles         using (id = (select auth.uid()) or public.is_admin());
alter policy read_own on public.supervisor_teams using (user_id = (select auth.uid()) or public.is_admin());
alter policy x_change on public.vehicle_logs
  using (public.is_admin() or (created_by = (select auth.uid()) and created_at > now() - interval '3 days'));
alter policy x_delete on public.vehicle_logs
  using (public.is_admin() or (created_by = (select auth.uid()) and created_at > now() - interval '3 days'));
alter policy x_change on public.vehicle_repairs
  using (public.is_admin() or (created_by = (select auth.uid()) and created_at > now() - interval '3 days'));
alter policy x_delete on public.vehicle_repairs
  using (public.is_admin() or (created_by = (select auth.uid()) and created_at > now() - interval '3 days'));
alter policy team_insert on public.adjustments with check (
  public.can_worker(worker_id) and created_by = (select auth.uid())
  and (public.is_admin() or public.feature_on('supervisor_adjustments'))
  and (public.is_admin() or kind <> 'deduction'
       or (reason_id is not null and amount = (select f.amount from public.fine_reasons f
                                                where f.id = adjustments.reason_id and f.active))
       or (reason_id is null and length(btrim(coalesce(note, ''))) >= 3)));

-- ── 12 ──────────────────────────────────────────────────────────────
create index if not exists adjustments_worker_idx            on public.adjustments (worker_id);
create index if not exists assignments_worker_idx            on public.assignments (worker_id);
create index if not exists attendance_corrections_worker_idx on public.attendance_corrections (worker_id);
create index if not exists duty_sessions_worker_idx          on public.duty_sessions (worker_id);
create index if not exists gps_events_worker_idx             on public.gps_events (worker_id);
create index if not exists face_flags_worker_idx             on public.face_flags (worker_id);
create index if not exists worker_requests_worker_idx        on public.worker_requests (worker_id);
create index if not exists worker_shifts_team_idx            on public.worker_shifts (team);
create index if not exists supervisor_teams_team_idx         on public.supervisor_teams (team);
create index if not exists vehicles_driver_idx               on public.vehicles (driver_id);
create index if not exists push_tokens_user_idx              on public.push_tokens (user_id);
create index if not exists together_events_a_idx             on public.together_events (worker_a);
create index if not exists together_events_b_idx             on public.together_events (worker_b);
create index if not exists store_moves_equipment_idx         on public.store_moves (equipment_id);
create index if not exists vehicle_swaps_from_idx            on public.vehicle_swaps (from_vehicle);

-- ── 13 ──────────────────────────────────────────────────────────────
-- ئامادەبوون، مووچە، لێبڕین، کورتەی داپۆشین و audit_log هەرگیز ناسڕدرێنەوە.
create or replace function public.retention_cleanup()
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r jsonb := '{}'; n int;
begin
  delete from public.track_points
   where at < now() - make_interval(days => least(greatest(coalesce((public.features()->>'track_keep_days')::int, 30), 7), 90));
  get diagnostics n = row_count; r := r || jsonb_build_object('track_points', n);
  delete from public.locations where recorded_at < now() - interval '90 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('locations', n);
  delete from public.gps_events where at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('gps_events', n);
  delete from public.together_events where at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('together_events', n);
  delete from public.presence_checks where requested_at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('presence_checks', n);
  delete from public.remote_checks where created_at < now() - interval '180 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('remote_checks', n);
  delete from public.locate_requests where requested_at < now() - interval '30 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('locate_requests', n);
  delete from public.app_errors where coalesce(last_at, at) < now() - interval '90 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('app_errors', n);
  delete from public.push_outbox where sent_at is not null and sent_at < now() - interval '30 days';
  get diagnostics n = row_count; r := r || jsonb_build_object('push_outbox', n);
  return r;
end;
$$;
revoke all on function public.retention_cleanup() from public, anon, authenticated;

do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: retention دانەنرا';
    return;
  end if;
  perform cron.unschedule('retention') where exists (select 1 from cron.job where jobname = 'retention');
  perform cron.schedule('retention', '23 0 * * *', 'select public.retention_cleanup()');
end $$;
