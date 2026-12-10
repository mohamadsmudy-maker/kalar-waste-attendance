-- 👤 پرۆفایلی ئەدمین: گۆڕینی ناوی خۆی.
-- (پاسۆردی خۆی لە ئەپەکەوە بە Supabase Auth دەگۆڕدرێت، دوای پشکنینی پاسۆردی ئێستا.)
create or replace function public.set_my_name(p_name text)
returns text
language plpgsql security definer
set search_path = public
as $$
declare n text := regexp_replace(btrim(coalesce(p_name, '')), '\s+', ' ', 'g');
begin
  if not public.is_admin() then return 'forbidden'; end if;
  if length(n) not between 2 and 60 then return 'invalid'; end if;
  update profiles set name = n where id = auth.uid();
  return 'ok';
end;
$$;
revoke all on function public.set_my_name(text) from public, anon;
grant execute on function public.set_my_name(text) to authenticated;
