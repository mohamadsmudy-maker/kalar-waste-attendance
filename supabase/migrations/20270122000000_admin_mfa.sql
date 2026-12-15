-- ── 🔐 2FA بۆ ئەدمین ──
-- ئەدمینێک کە 2FA ـی چالاک کردووە، تەنها بە دانیشتنی aal2 (پاسۆرد + کۆد) وەک ئەدمین دەناسرێت.
-- ئەدمینێک کە هێشتا 2FA ـی نییە وەک پێشوو کار دەکات.
create or replace function public.is_admin()
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.profiles where id = auth.uid() and role = 'admin')
     and (coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
          or not exists (select 1 from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'));
$$;

-- لیستی ئامادەبوونی خستنەکار: ئەدمینی بێ 2FA
create or replace function public.admins_without_mfa()
returns table (name text)
language sql stable security definer
set search_path = public
as $$
  select coalesce(p.name, '') from public.profiles p
   where p.role = 'admin'
     and not exists (select 1 from auth.mfa_factors f where f.user_id = p.id and f.status = 'verified')
   order by 1;
$$;
revoke all on function public.admins_without_mfa() from public, anon, authenticated;
