-- 🔂 هەر کارێک تەنها یەک جار تۆمار دەکرێت، با مۆبایلەکە چەند جارێک بینێرێتەوە.
--
-- کێشەکە: لەسەر ئینتەرنێتی لاواز کارەکە دەگاتە سێرڤەر، بەڵام وەڵامەکەی ناگەڕێتەوە یان زۆر درەنگ دێت.
-- ئەپەکە دووبارە دەینێرێتەوە، و لێبڕین، مەخزەن، وەرشە و تۆماری ئۆتۆمبێل دوو جار تۆمار دەبوون.
--
-- چارەسەر: مۆبایلەکە بۆ هەر کارێک کلیلێک دروست دەکات و کارەکە لە ڕێگەی once() ـەوە دەنێرێت.
-- یەکەم جار کارەکە دەکرێت و وەڵامەکەی هەڵدەگیرێت؛ جارەکانی تر هەمان وەڵام دەدرێتەوە و هیچ دووبارە نابێتەوە.
--
-- فەنکشن و خشتە کۆنەکان دەستیان لێ نەدراوە: وەشانی کۆنی ئەپەکە وەک پێشوو کار دەکات.

create table if not exists public.done_jobs (
  key     uuid primary key,
  user_id uuid not null default auth.uid() references auth.users(id) on delete cascade,
  job     text not null,
  result  jsonb,
  at      timestamptz not null default now()
);
comment on table public.done_jobs is 'کلیلی ئەو کارانەی تۆمار کراون، بۆ ئەوەی دووبارە تۆمار نەبنەوە (once)';
create index if not exists done_jobs_at_idx on public.done_jobs (at);
create index if not exists done_jobs_user_idx on public.done_jobs (user_id);

-- هەر کەس تەنها کلیلەکانی خۆی
alter table public.done_jobs enable row level security;
drop policy if exists own on public.done_jobs;
create policy own on public.done_jobs for all to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
revoke all on public.done_jobs from public, anon, authenticated;
grant select, insert, update, delete on public.done_jobs to authenticated;

-- security invoker: پشکنینی دەسەڵات (RLS ی خشتەکان و پشکنینی ناو فەنکشنەکان) وەک خۆی دەمێنێت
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

-- کلیلی کۆن دوای ٦٠ ڕۆژ پێویست نییە
do $$
begin
  if not exists (select 1 from pg_extension where extname = 'pg_cron') then
    raise warning 'pg_cron نییە: done-jobs دانەنرا';
    return;
  end if;
  perform cron.unschedule('done-jobs') where exists (select 1 from cron.job where jobname = 'done-jobs');
  perform cron.schedule('done-jobs', '41 0 * * *', 'delete from public.done_jobs where at < now() - interval ''60 days''');
end $$;
