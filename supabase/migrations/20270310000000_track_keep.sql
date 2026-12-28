-- 🗺️ ڕێڕەوی کارکردن چەند ڕۆژ هەڵدەگیرێت:
--   چاودێر و شۆفێر: 40 ڕۆژ؛ کرێکار (و هەموو ئەوانی تر): 7 ڕۆژ.
--   هەردوو ڕێڕەوی ورد (track_points) و ڕێڕەوی ئاسایی (locations، جۆری track).
--   شوێنی دەستپێک، کۆتایی و پشکنین وەک پێشوو 90 ڕۆژ دەمێننەوە.
--   سویچی track_keep_days ئیتر بەکارنایەت.

-- چەند ڕۆژ ڕێڕەوی ئەم کەسە هەڵدەگیرێت
create or replace function public.track_keep_days(p_worker bigint)
returns int
language sql stable security definer
set search_path = public
as $$
  select case when exists (select 1 from public.workers w where w.id = p_worker and w.job in ('driver', 'supervisor'))
                or exists (select 1 from public.profiles p where p.worker_id = p_worker and p.role = 'supervisor')
              then 40 else 7 end;
$$;
revoke all on function public.track_keep_days(bigint) from public, anon, authenticated;

-- ڕێڕەوی کۆنتر لە ماوەی هەر کەسێک دەسڕێتەوە → ژمارەی سڕاوەکان
create or replace function public._purge_tracks()
returns int
language plpgsql security definer
set search_path = public
as $$
declare n int; m int;
begin
  with k as (select w.id, public.track_keep_days(w.id) as days from public.workers w)
  delete from public.track_points t using k
   where k.id = t.worker_id and t.at < now() - make_interval(days => k.days);
  get diagnostics n = row_count;
  with k as (select w.id, public.track_keep_days(w.id) as days from public.workers w)
  delete from public.locations l using k
   where k.id = l.worker_id and l.kind = 'track' and l.recorded_at < now() - make_interval(days => k.days);
  get diagnostics m = row_count;
  return n + m;
end;
$$;
revoke all on function public._purge_tracks() from public, anon, authenticated;

-- ئەدمین (ئەپ ڕۆژی جارێک بانگی دەکات)
create or replace function public.purge_track_points()
returns int
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return -1; end if;
  return public._purge_tracks();
end;
$$;
revoke all on function public.purge_track_points() from public, anon;
grant execute on function public.purge_track_points() to authenticated;

create or replace function public.retention_cleanup()
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r jsonb := '{}'; n int;
begin
  n := public._purge_tracks(); r := r || jsonb_build_object('track_points', n);
  delete from public.locations where kind <> 'track' and recorded_at < now() - interval '90 days';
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
