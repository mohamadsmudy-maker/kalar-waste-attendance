-- 📷 وێنەی کێشە: شۆفێر لەگەڵ داواکاری چاککردنەوە وێنەی کێشەکە دەنێرێت
alter table public.vehicle_repairs add column if not exists problem_photo text;
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'vehicle_repairs_problem_photo_check') then
    alter table public.vehicle_repairs add constraint vehicle_repairs_problem_photo_check
      check (problem_photo is null or length(problem_photo) <= 200);
  end if;
end $$;

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('repair-req', 'repair-req', false, 5242880, array['image/jpeg', 'image/png', 'image/webp'])
on conflict (id) do nothing;

-- ڕێڕەو: <user-id>/<کات>.jpg — هەر کەسێک تەنها لە فۆڵدەری خۆیدا دەنووسێت
drop policy if exists rr_upload on storage.objects;
drop policy if exists rr_read on storage.objects;
create policy rr_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'repair-req' and (storage.foldername(name))[1] = auth.uid()::text);
create policy rr_read on storage.objects for select to authenticated
  using (bucket_id = 'repair-req'
         and (public.is_workshop()
              or (storage.foldername(name))[1] = auth.uid()::text
              or exists (select 1 from public.vehicle_repairs r
                          where r.problem_photo = name and public.can_vehicle(r.vehicle_id))));

-- repair_requests: ستوونی problem_photo زیاد دەکرێت
drop function if exists public.repair_requests(bigint, integer);
create function public.repair_requests(p_vehicle bigint default null, p_limit int default 200)
returns table (id bigint, vehicle_id bigint, vehicle text, plate text, driver text, work_date date, status text,
               req_state text, urgent boolean, description text, work text, kind text, cost numeric,
               created_by_name text, created_at timestamptz, seen_at timestamptz, seen_by text,
               decided_at timestamptz, decided_by text, reject_reason text, reject_note text,
               done_at timestamptz, done_by_name text, events jsonb, problem_photo text)
language sql stable security definer
set search_path = public
as $$
  select r.id, r.vehicle_id, v.name, v.plate, w.name, r.work_date, r.status, r.req_state, r.urgent,
         r.description, r.work, r.kind, r.cost, r.created_by_name, r.created_at, r.seen_at, r.seen_by,
         r.decided_at, r.decided_by, r.reject_reason, r.reject_note, r.done_at, r.done_by_name,
         coalesce((select jsonb_agg(jsonb_build_object('at', e.at, 'kind', e.kind, 'by', e.by_name, 'note', e.note)
                                    order by e.at, e.id)
                     from public.vehicle_repair_events e where e.repair_id = r.id), '[]'::jsonb),
         r.problem_photo
    from public.vehicle_repairs r
    join public.vehicles v on v.id = r.vehicle_id
    left join public.workers w on w.id = v.driver_id
   where (public.is_workshop() or public.can_vehicle(r.vehicle_id))
     and (p_vehicle is null or r.vehicle_id = p_vehicle)
   order by (r.req_state = 'new') desc, (r.req_state = 'seen') desc, r.created_at desc
   limit least(greatest(coalesce(p_limit, 200), 1), 500);
$$;
revoke all on function public.repair_requests(bigint, integer) from public, anon;
grant execute on function public.repair_requests(bigint, integer) to authenticated;
