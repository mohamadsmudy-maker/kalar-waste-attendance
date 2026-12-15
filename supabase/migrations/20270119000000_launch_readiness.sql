-- ── لیستی ئامادەبوونی خستنەکار (ئەدمین) ──
-- هەر ڕیزێک: key، ژمارە، و ناوی تا ١٥ کەس/شت
create or replace function public.launch_readiness()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare
  r jsonb := '[]'::jsonb;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;

  -- کرێکار و شۆفێری بێ ئەکاونت (کە مۆبایلیان هەیە)
  r := r || (select jsonb_build_object('key', 'workers_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.has_phone and w.job in ('worker', 'driver')
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- چاودێری بێ ئەکاونت
  r := r || (select jsonb_build_object('key', 'supervisors_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job = 'supervisor'
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- ستافی بێ ئەکاونت
  r := r || (select jsonb_build_object('key', 'staff_no_account', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.job = 'staff'
                        and not exists (select 1 from public.profiles p where p.worker_id = w.id)) x);
  -- ژمارەی مۆبایلی هەڵە (کەسێک کە دەڵێت مۆبایلی هەیە)
  r := r || (select jsonb_build_object('key', 'bad_phone', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select w.name, row_number() over (order by w.name) rn from public.workers w
                      where w.active and w.has_phone
                        and regexp_replace(coalesce(w.phone, ''), '\D', '', 'g') !~ '^(964|0)?7\d{9}$') x);
  -- سەیارەی بێ شۆفێر
  r := r || (select jsonb_build_object('key', 'vehicles_no_driver', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select v.name, row_number() over (order by v.name) rn from public.vehicles v
                      where v.active and v.driver_id is null) x);
  -- سەیارەی بێ گەڕەک
  r := r || (select jsonb_build_object('key', 'vehicles_no_zone', 'count', count(*),
                'names', coalesce(jsonb_agg(name order by name) filter (where rn <= 15), '[]'))
               from (select v.name, row_number() over (order by v.name) rn from public.vehicles v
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
end;
$$;

revoke all on function public.launch_readiness() from public, anon;
grant execute on function public.launch_readiness() to authenticated;
