-- ── بیرخستنەوەی ئێوارە: چاودێرێک هێشتا کەرەستەی دابەشنەکراوی لایە ──
-- کاتژمێر ١٧ ی عێراق: بۆ هەر چاودێرێک یەک ئاگادارکردنەوە (هەموو بەشە کراوەکانی پێکەوە).
-- بەرپرسانی مەخزەنیش ئەگەر بەشێک زیاتر لە ٣ ڕۆژە کراوەیە ئاگادار دەکرێنەوە.
create or replace function public.lots_evening_alerts()
returns integer
language plpgsql security definer
set search_path = public
as $$
declare
  d date := public.iraq_now()::date;
  n integer := 0;
  k integer;
begin
  insert into public.push_outbox (user_id, key, title, body)
  select pr.id, 'lots-eve-' || d, '📦 کەرەستەی دابەشنەکراو',
         'هێشتا ' || string_agg((l.qty - l.given) || ' ' || i.name, '، ' order by i.name)
           || ' لای تۆیە و دابەش نەکراون. لە «کەرەستەی لای من» سکانی کرێکاران بکە.'
    from public.store_lots l
    join public.store_items i on i.id = l.item_id
    join public.profiles pr on pr.worker_id = l.holder
   where l.closed_at is null and l.qty > l.given
   group by pr.id
  on conflict (user_id, key) do nothing;
  get diagnostics k = row_count;
  n := n + k;

  insert into public.push_outbox (user_id, key, title, body)
  select pr.id, 'lots-old-' || d, '📦 بەشی کراوە لای چاودێران',
         x.cnt || ' بەش زیاتر لە ٣ ڕۆژە کراوەیە (' || x.left_qty || ' دانە دابەش نەکراوە). داخستن یان بەدواداچوون بکە.'
    from (select count(*) cnt, sum(qty - given) left_qty from public.store_lots
           where closed_at is null and qty > given and at < now() - interval '3 days') x
    join public.profiles pr on pr.store_keeper
   where x.cnt > 0
  on conflict (user_id, key) do nothing;
  get diagnostics k = row_count;
  return n + k;
end $$;

revoke all on function public.lots_evening_alerts() from public, anon, authenticated;

-- ١٤:١٣ UTC = ١٧:١٣ ی عێراق
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: lots-evening دانەنرا';
    return;
  end if;
  perform cron.unschedule('lots-evening') where exists (select 1 from cron.job where jobname = 'lots-evening');
  perform cron.schedule('lots-evening', '13 14 * * *', 'select public.lots_evening_alerts()');
end $$;
