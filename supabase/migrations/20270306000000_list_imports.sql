-- 📥 نوێکردنەوەی لیستەکان بە Excel: ئۆتۆمبێل، کەرەستەی مەخزەن، زانیاری تایبەتی کارمەندان.
-- ئەپەکە فایلەکە دەخوێنێتەوە، هەڵەکان دەدۆزێتەوە و تەنها ڕیزە گۆڕاوەکان دەنێرێت:
--   [{id|null, active, <ستوونەکان>}]   id = null: نوێ
-- هەر فەنکشنێک: تەنها ئەدمین، هەمووی پێکەوە یان هیچی، و یەک دێڕ لە audit_log.

-- 🚛 ئۆتۆمبێل و ئامێر
create or replace function public.vehicles_import(p_rows jsonb)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r jsonb; v_id bigint; n_add int := 0; n_chg int := 0;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) > 2000 then
    return jsonb_build_object('status', 'invalid');
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    if r ->> 'id' is null then
      insert into vehicles (name, plate, kind, driver_id, model, year, color, chassis, fuel_quota, note, active)
      values (btrim(r ->> 'name'), nullif(btrim(coalesce(r ->> 'plate', '')), ''), coalesce(r ->> 'kind', 'compactor'),
              (r ->> 'driver_id')::bigint, nullif(btrim(coalesce(r ->> 'model', '')), ''), (r ->> 'year')::int,
              nullif(btrim(coalesce(r ->> 'color', '')), ''), nullif(btrim(coalesce(r ->> 'chassis', '')), ''),
              (r ->> 'fuel_quota')::numeric, nullif(btrim(coalesce(r ->> 'note', '')), ''),
              coalesce((r ->> 'active')::boolean, true));
      n_add := n_add + 1;
    else
      update vehicles
         set name = btrim(r ->> 'name'), plate = nullif(btrim(coalesce(r ->> 'plate', '')), ''),
             kind = coalesce(r ->> 'kind', kind), driver_id = (r ->> 'driver_id')::bigint,
             model = nullif(btrim(coalesce(r ->> 'model', '')), ''), year = (r ->> 'year')::int,
             color = nullif(btrim(coalesce(r ->> 'color', '')), ''), chassis = nullif(btrim(coalesce(r ->> 'chassis', '')), ''),
             fuel_quota = (r ->> 'fuel_quota')::numeric, note = nullif(btrim(coalesce(r ->> 'note', '')), ''),
             active = coalesce((r ->> 'active')::boolean, active)
       where id = (r ->> 'id')::bigint
      returning id into v_id;
      if v_id is null then raise exception 'ئۆتۆمبێلی ژمارە % نییە', r ->> 'id' using errcode = 'P0002'; end if;
      n_chg := n_chg + 1;
    end if;
  end loop;
  insert into audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), public.my_name(), 'vehicles', 'update',
          'لیستی ئۆتۆمبێلەکان بە Excel نوێ کرایەوە: ' || n_add || ' نوێ، ' || n_chg || ' گۆڕاو');
  return jsonb_build_object('status', 'ok', 'added', n_add, 'changed', n_chg);
end;
$$;
revoke all on function public.vehicles_import(jsonb) from public, anon;
grant execute on function public.vehicles_import(jsonb) to authenticated;

-- 📦 کەرەستەکانی مەخزەن؛ «بڕی ئێستا» (on_hand) ئەگەر نێردرابێت وەک ژماردن تۆمار دەکرێت
create or replace function public.store_items_import(p_rows jsonb)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r jsonb; v_id bigint; v_kind text; have numeric; a numeric; n_add int := 0; n_chg int := 0; n_cnt int := 0;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) > 2000 then
    return jsonb_build_object('status', 'invalid');
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    v_kind := coalesce(r ->> 'kind', 'item');
    if exists (select 1 from store_items where lower(btrim(name)) = lower(btrim(r ->> 'name'))
                and id is distinct from (r ->> 'id')::bigint) then
      raise exception 'کەرەستەی «%» پێشتر هەیە', r ->> 'name' using errcode = '23505';
    end if;
    if r ->> 'id' is null then
      insert into store_items (name, unit, kind, min_qty, life_days, active)
      values (btrim(r ->> 'name'), btrim(r ->> 'unit'), v_kind, coalesce((r ->> 'min_qty')::numeric, 0),
              case when v_kind = 'item' then (r ->> 'life_days')::int end, coalesce((r ->> 'active')::boolean, true))
      returning id into v_id;
      n_add := n_add + 1;
    else
      update store_items
         set name = btrim(r ->> 'name'), unit = btrim(r ->> 'unit'), kind = v_kind,
             min_qty = coalesce((r ->> 'min_qty')::numeric, 0),
             life_days = case when v_kind = 'item' then (r ->> 'life_days')::int end,
             active = coalesce((r ->> 'active')::boolean, active)
       where id = (r ->> 'id')::bigint
      returning id into v_id;
      if v_id is null then raise exception 'کەرەستەی ژمارە % نییە', r ->> 'id' using errcode = 'P0002'; end if;
      n_chg := n_chg + 1;
    end if;
    if r ? 'on_hand' and r ->> 'on_hand' is not null then
      a := round((r ->> 'on_hand')::numeric, 1);
      if a < 0 or a > 1000000 then raise exception 'بڕی «%» هەڵەیە', r ->> 'name' using errcode = '22023'; end if;
      perform pg_advisory_xact_lock(hashtext('store_item'), v_id::int);
      have := store_on_hand(v_id);
      if a <> have then
        insert into store_moves (item_id, kind, qty, counted, note, by_name)
        values (v_id, 'adjust', a - have, a, 'ژماردن (Excel)', public.my_name());
        n_cnt := n_cnt + 1;
      end if;
    end if;
  end loop;
  insert into audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), public.my_name(), 'store_items', 'update',
          'کەرەستەکانی مەخزەن بە Excel نوێ کرانەوە: ' || n_add || ' نوێ، ' || n_chg || ' گۆڕاو'
            || case when n_cnt > 0 then '، ' || n_cnt || ' ژماردن' else '' end);
  return jsonb_build_object('status', 'ok', 'added', n_add, 'changed', n_chg);
end;
$$;
revoke all on function public.store_items_import(jsonb) from public, anon;
grant execute on function public.store_items_import(jsonb) to authenticated;

-- 🔒 زانیاری تایبەتی کارمەندان (تەنها گۆڕین، زیادکردن نییە)؛ «extra» دەستی لێ نادرێت
create or replace function public.private_import(p_rows jsonb)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r jsonb; n_chg int := 0;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) > 3000 then
    return jsonb_build_object('status', 'invalid');
  end if;
  for r in select * from jsonb_array_elements(p_rows) loop
    if r ->> 'id' is null or not exists (select 1 from workers where id = (r ->> 'id')::bigint) then
      raise exception 'کارمەندی ژمارە % نییە', r ->> 'id' using errcode = 'P0002';
    end if;
    insert into worker_private (worker_id, national_id, birth_date, address, emergency_name, emergency_phone, updated_at)
    values ((r ->> 'id')::bigint, nullif(btrim(coalesce(r ->> 'national_id', '')), ''), (r ->> 'birth_date')::date,
            nullif(btrim(coalesce(r ->> 'address', '')), ''), nullif(btrim(coalesce(r ->> 'emergency_name', '')), ''),
            nullif(btrim(coalesce(r ->> 'emergency_phone', '')), ''), now())
    on conflict (worker_id) do update
       set national_id = excluded.national_id, birth_date = excluded.birth_date, address = excluded.address,
           emergency_name = excluded.emergency_name, emergency_phone = excluded.emergency_phone, updated_at = now();
    n_chg := n_chg + 1;
  end loop;
  -- ژمارەکان، نەک زانیارییەکان: audit_log زانیاری هەستیار هەڵناگرێت
  insert into audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), public.my_name(), 'worker_private', 'update',
          'زانیاری تایبەتی ' || n_chg || ' کارمەند بە Excel نوێ کرایەوە');
  return jsonb_build_object('status', 'ok', 'added', 0, 'changed', n_chg);
end;
$$;
revoke all on function public.private_import(jsonb) from public, anon;
grant execute on function public.private_import(jsonb) to authenticated;

-- ئینتەرنێتی لاواز: هەمان فایل دوو جار تۆمار ناکرێت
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
