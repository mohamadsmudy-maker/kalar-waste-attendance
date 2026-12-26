-- 👥 نوێکردنەوەی لیستی کارمەندان بە Excel: هەموو گۆڕانکارییەکان پێکەوە، یان هیچیان.
-- ئەپەکە فایلەکە دەخوێنێتەوە، بەراوردی دەکات و تەنها ئەوانەی گۆڕاون دەنێرێت:
--   [{id|null, name, job, team, phone, active, shifts: [{shift, salary, currency}], cleared: [shift]}]
-- id = null: کارمەندی نوێ. cleared: ئەو شەفتانەی مووچەیان لە فایلەکەدا بەتاڵە.
-- تیمی تایبەتی شەفتێک (worker_shifts.team) دەستی لێ نادرێت.

create or replace function public.staff_import(p_rows jsonb)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  r jsonb; x jsonb; v_id bigint; v_on boolean;
  n_add int := 0; n_chg int := 0; n_off int := 0;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if jsonb_typeof(p_rows) is distinct from 'array' or jsonb_array_length(p_rows) > 3000 then
    return jsonb_build_object('status', 'invalid');
  end if;

  for r in select * from jsonb_array_elements(p_rows) loop
    v_on := coalesce((r ->> 'active')::boolean, true);
    if r ->> 'id' is null then
      insert into workers (name, job, team, phone, active)
      values (btrim(r ->> 'name'), r ->> 'job', r ->> 'team', nullif(btrim(coalesce(r ->> 'phone', '')), ''), v_on)
      returning id into v_id;
      n_add := n_add + 1;
    else
      update workers w
         set name = btrim(r ->> 'name'), job = r ->> 'job', team = r ->> 'team',
             phone = nullif(btrim(coalesce(r ->> 'phone', '')), ''),
             active = v_on,
             removed_at = case when v_on then null when w.active then now() else w.removed_at end
       where w.id = (r ->> 'id')::bigint
      returning id into v_id;
      if v_id is null then
        raise exception 'کارمەندی ژمارە % نەدۆزرایەوە', r ->> 'id' using errcode = 'P0002';
      end if;
      n_chg := n_chg + 1;
      if not v_on then n_off := n_off + 1; end if;
    end if;

    delete from worker_shifts
     where worker_id = v_id and shift in (select jsonb_array_elements_text(coalesce(r -> 'cleared', '[]'::jsonb)));
    for x in select * from jsonb_array_elements(coalesce(r -> 'shifts', '[]'::jsonb)) loop
      insert into worker_shifts (worker_id, shift, monthly_salary, currency)
      values (v_id, x ->> 'shift', (x ->> 'salary')::numeric, coalesce(x ->> 'currency', 'IQD'))
      on conflict (worker_id, shift) do update set monthly_salary = excluded.monthly_salary, currency = excluded.currency;
    end loop;
  end loop;

  insert into audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), public.my_name(), 'workers', 'update',
          'لیستی کارمەندان بە Excel نوێ کرایەوە: ' || n_add || ' نوێ، ' || n_chg || ' گۆڕاو'
            || case when n_off > 0 then ' (' || n_off || ' ناچالاک)' else '' end);
  return jsonb_build_object('status', 'ok', 'added', n_add, 'changed', n_chg);
end;
$$;
revoke all on function public.staff_import(jsonb) from public, anon;
grant execute on function public.staff_import(jsonb) to authenticated;

-- ئینتەرنێتی لاواز: هەمان فایل دوو جار کارمەندی نوێ زیاد ناکات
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
