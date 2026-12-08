-- زانیاری کەسی (worker_private) تەنها بۆ ئەدمینە: کرێکار و چاودێر تەنانەت هی خۆشیان نابینن.
drop policy if exists read_own on public.worker_private;

-- کرێکار/چاودێر تەنها ڕۆژی لەدایکبوونی خۆی دەبینێت (نەک ژمارەی کارت، ناونیشان، ...)
create or replace function public.my_birth_date()
returns date
language sql stable security definer
set search_path = public
as $$
  select birth_date from public.worker_private where worker_id = public.my_staff_id();
$$;
revoke all on function public.my_birth_date() from public, anon;
grant execute on function public.my_birth_date() to authenticated;
