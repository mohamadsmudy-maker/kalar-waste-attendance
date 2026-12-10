-- 🧑‍⚖️ خۆناساندن: all_faces پیشەی کەسەکەش دەگەڕێنێتەوە، بۆ ئەوەی ئەدمین بەپێی گرووپ ببینێت
-- (چاودێران، کرێکارانی هەر تیمێک، شۆفێران، ئیدارە).
drop function if exists public.all_faces();
create function public.all_faces()
returns table (worker_id bigint, name text, team text, face_ref text, photo text, submitted_at timestamptz,
               status text, reviewed_by text, reviewed_at timestamptz, job text)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, w.team, w.face_ref, w.photo, w.face_submitted_at,
         w.face_status, w.face_reviewed_by, w.face_reviewed_at,
         case
           when w.job = 'supervisor' or w.team = 'supervisors'
             or exists (select 1 from public.profiles p where p.worker_id = w.id and p.role = 'supervisor')
             then 'supervisor'
           else coalesce(w.job, 'worker')
         end
    from public.workers w
   where w.face_ref is not null and w.active and public.is_admin()
   order by w.face_submitted_at desc nulls last;
$$;
revoke all on function public.all_faces() from public, anon;
grant execute on function public.all_faces() to authenticated;
