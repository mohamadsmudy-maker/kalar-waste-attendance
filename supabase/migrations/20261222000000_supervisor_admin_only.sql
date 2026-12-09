-- 🔒 نەخشە، سکاڵا، سەیارە و وێنەی سەرەکی تەنها بۆ ئەدمینن؛ چاودێر نایانبینێت.
--   (چاودێر هێشتا دەتوانێت وێنەی لێبڕین (fines/) باربکات؛ شۆفێر هێشتا سەیارەکەی خۆی دەبینێت.)

-- 🗺 نەخشە: هەموو فەنکشنەکانی نەخشە بە feature_on('supervisor_map') ڕێگەی چاودێر دەدەن → هەمیشە ناچالاک
create or replace function public.feature_on(p_key text)
returns boolean
language sql stable
as $$ select p_key <> 'supervisor_map' and coalesce((public.features()->>p_key)::boolean, false); $$;

-- 📣 سکاڵاکان
drop policy if exists c_read on public.complaints;
drop policy if exists c_insert on public.complaints;
drop policy if exists c_update on public.complaints;
create policy c_read on public.complaints for select to authenticated using (public.is_admin());
create policy c_insert on public.complaints for insert to authenticated with check (public.is_admin());
create policy c_update on public.complaints for update to authenticated using (public.is_admin());
drop policy if exists complaints_read on storage.objects;
create policy complaints_read on storage.objects for select to authenticated
  using (bucket_id = 'complaints' and public.is_admin());

-- 🚚 سەیارەکان: ئەدمین، یان شۆفێری خۆی
create or replace function public.can_vehicle(p_vehicle bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.vehicles v
                  where v.id = p_vehicle and v.driver_id is not null and v.driver_id = public.my_staff_id());
$$;

-- 🙂 وێنەی سەرەکی: پەسەندکردن و بینین تەنها ئەدمین
create or replace function public.pending_faces()
returns table (worker_id bigint, name text, team text, face_ref text, photo text, submitted_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.team, w.face_ref, w.photo, w.face_submitted_at
    from public.workers w
   where w.face_status = 'pending' and w.active and public.is_admin()
   order by w.face_submitted_at;
$$;

create or replace function public.all_faces()
returns table (worker_id bigint, name text, team text, face_ref text, photo text, submitted_at timestamptz,
               status text, reviewed_by text, reviewed_at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.team, w.face_ref, w.photo, w.face_submitted_at,
         w.face_status, w.face_reviewed_by, w.face_reviewed_at
    from public.workers w
   where w.face_ref is not null and w.active and public.is_admin()
   order by w.face_submitted_at desc nulls last;
$$;

create or replace function public.review_face_ref(p_worker bigint, p_approve boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.workers where id = p_worker) then
    return 'not_found';
  end if;
  if not public.is_admin() then
    return 'forbidden';
  end if;
  update public.workers
     set face_status = case when p_approve then 'approved' else 'rejected' end,
         face_reviewed_at = now(), face_reviewed_by = public.my_name()
   where id = p_worker and face_ref is not null;
  return case when found then 'ok' else 'not_found' end;
end;
$$;

-- فایلی وێنەی سەرەکی (face_): تەنها خودی کرێکار (بۆ بەراوردی خۆکار) و ئەدمین؛ وێنەی پرۆفایل (photo_) وەک خۆی
drop policy if exists worker_docs_read on storage.objects;
create policy worker_docs_read on storage.objects for select to authenticated
  using (bucket_id = 'worker_docs'
         and (((storage.foldername(objects.name))[1] = public.my_staff_id()::text
               and (storage.filename(objects.name) like 'photo\_%' or storage.filename(objects.name) like 'face\_%'))
              or (storage.filename(objects.name) like 'photo\_%'
                  and exists (select 1 from public.workers w
                               where w.id::text = (storage.foldername(objects.name))[1]
                                 and public.can_worker(w.id)))));
