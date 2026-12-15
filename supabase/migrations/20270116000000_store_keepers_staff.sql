-- 📦 بەرپرسی مەخزەن: لە ئیدارە (ستاف) هەڵدەبژێردرێت نەک تەنها چاودێر.
-- ستاف ئەکاونتی ڕۆڵی «worker»ـی هەیە، بۆیە is_store_keeper هەردوو ڕۆڵ قبوڵ دەکات.

create or replace function public.is_store_keeper()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select public.is_admin()
      or exists (select 1 from public.profiles
                  where id = auth.uid() and role in ('supervisor', 'worker') and store_keeper);
$$;

create or replace function public.set_store_keeper(p_profile uuid, p_on boolean)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  update profiles set store_keeper = coalesce(p_on, false)
   where id = p_profile and role in ('supervisor', 'worker');
  if not found then return 'not_found'; end if;
  return 'ok';
end;
$$;

-- لیست: هەموو ستافی چالاک (بە ئەکاونت یان بێ ئەکاونت) + هەر کەسێکی تر کە ئێستا بەرپرسە
drop function if exists public.store_keepers();
create function public.store_keepers()
returns table(id uuid, worker_id bigint, name text, title text, store_keeper boolean, staff boolean)
language sql stable security definer
set search_path = public
as $$
  select p.id, w.id, coalesce(w.name, p.name, p.phone), w.title,
         coalesce(p.store_keeper, false), coalesce(w.job = 'staff', false)
    from public.workers w
    left join public.profiles p on p.worker_id = w.id and p.role in ('supervisor', 'worker')
   where public.is_admin() and w.active and w.job = 'staff'
  union all
  select p.id, w.id, coalesce(w.name, p.name, p.phone), w.title, true, false
    from public.profiles p
    left join public.workers w on w.id = p.worker_id
   where public.is_admin() and p.store_keeper and p.role in ('supervisor', 'worker')
     and coalesce(w.job, '') <> 'staff'
   order by 5 desc, 3;
$$;
revoke all on function public.store_keepers() from public, anon;
grant execute on function public.store_keepers() to authenticated;
