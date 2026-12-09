-- 🔳 چوونەژوورەوەی کرێکار بە QR (لەسەر کارتی چاپکراو، لەگەڵ ژمارە و پاسۆرد)
--
-- QR ـەکە نیشانەیەکی هەڕەمەکیی ١٩٢ بیتییە ("KWA1:" + ٣٢ پیت). تەنها hash ـی sha256 هەڵدەگیرێت،
-- بۆیە ئەدمینیش دواتر نایبینێتەوە: تەنها کاتی دروستکردنی کارت دەردەکەوێت.
-- کارتی نوێ = پاسۆرد و QR ی نوێ؛ کارتی کۆن یەکسەر کار ناکات.
-- Edge function «qr-login» نیشانەکە دەپشکنێت و session دروست دەکات. قفڵی مۆبایل و سێلفی وەک خۆیان دەمێنن.
-- تەنها کرێکار (نەک چاودێر و ئەدمین).

create table if not exists public.login_qr (
  user_id    uuid primary key references public.profiles(id) on delete cascade,
  token_hash text not null unique,
  created_at timestamptz not null default now(),
  created_by text
);
alter table public.login_qr enable row level security;
revoke all on public.login_qr from anon, authenticated;

-- نیشانەی نوێ بۆ ئەکاونتێک (ناوخۆیی)
create or replace function public._new_login_qr(p_user uuid)
returns text
language plpgsql security definer
set search_path = public, extensions
as $$
declare v_tok text;
begin
  v_tok := translate(encode(extensions.gen_random_bytes(24), 'base64'), '+/', '-_');
  insert into public.login_qr (user_id, token_hash, created_at, created_by)
  values (p_user, encode(extensions.digest(v_tok, 'sha256'), 'hex'), now(), public.my_name())
  on conflict (user_id) do update
    set token_hash = excluded.token_hash, created_at = now(), created_by = excluded.created_by;
  return 'KWA1:' || v_tok;
end;
$$;
revoke all on function public._new_login_qr(uuid) from public, anon, authenticated;

-- QR بۆ ئەکاونتە تازە دروستکراوەکان (پاسۆردیان پێشتر هەیە) → [{worker_id, qr}]
create or replace function public.admin_login_qr(p_workers bigint[])
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r record; v_out jsonb := '[]';
begin
  if not public.is_admin() then return null; end if;
  for r in select p.id, p.worker_id from public.profiles p join public.workers w on w.id = p.worker_id
            where p.worker_id = any(p_workers) and p.role = 'worker' and w.active loop
    v_out := v_out || jsonb_build_object('worker_id', r.worker_id, 'qr', public._new_login_qr(r.id));
  end loop;
  return v_out;
end;
$$;
revoke all on function public.admin_login_qr(bigint[]) from public, anon;
grant execute on function public.admin_login_qr(bigint[]) to authenticated;

-- کارتی نوێ: پاسۆرد + QR ی نوێ بۆ کەسێک یان هەموو کرێکارانی تیمێک کە ئەکاونتیان هەیە
-- → [{worker_id, name, phone, team, password, qr}] (qr تەنها بۆ کرێکار)
create or replace function public.admin_new_cards(p_worker bigint default null, p_team text default null)
returns jsonb
language plpgsql security definer
set search_path = public, extensions, auth
as $$
declare r record; v_pass text; v_out jsonb := '[]'; v_n int := 0;
begin
  if not public.is_admin() then return null; end if;
  if p_worker is null and p_team is null then return '[]'; end if;
  for r in select p.id, p.role, w.id as wid, w.name, w.team, split_part(u.email, '@', 1) as login
             from public.profiles p
             join public.workers w on w.id = p.worker_id
             join auth.users u on u.id = p.id
            where w.active and p.role in ('worker', 'supervisor')
              and (p_worker is null or w.id = p_worker)
              and (p_team is null or (w.team = p_team and p.role = 'worker'))
            order by w.name loop
    v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
    update auth.users set encrypted_password = extensions.crypt(v_pass, extensions.gen_salt('bf')), updated_at = now()
     where id = r.id;
    v_out := v_out || jsonb_build_object('worker_id', r.wid, 'name', r.name, 'phone', r.login, 'team', r.team,
                                         'password', v_pass,
                                         'qr', case when r.role = 'worker' then public._new_login_qr(r.id) end);
    v_n := v_n + 1;
  end loop;
  if v_n > 0 then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'update',
            case when p_worker is not null then 'کارتی نوێ (پاسۆرد و QR) بۆ ' || (select name from public.workers where id = p_worker)
                 else 'کارتی نوێ (پاسۆرد و QR) بۆ ' || v_n || ' کرێکاری تیمی ' || (select name from public.teams where key = p_team) end);
  end if;
  return v_out;
end;
$$;
revoke all on function public.admin_new_cards(bigint, text) from public, anon;
grant execute on function public.admin_new_cards(bigint, text) to authenticated;

-- هەڵوەشاندنەوەی QR (کارت ون بوو) → 'ok' | 'forbidden'
create or replace function public.admin_revoke_login_qr(p_worker bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  delete from public.login_qr q using public.profiles p where q.user_id = p.id and p.worker_id = p_worker;
  if found then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'delete',
            'QR ی چوونەژوورەوە هەڵوەشایەوە بۆ ' || (select name from public.workers where id = p_worker));
  end if;
  return 'ok';
end;
$$;
revoke all on function public.admin_revoke_login_qr(bigint) from public, anon;
grant execute on function public.admin_revoke_login_qr(bigint) to authenticated;

-- ئەکاونتی کەسێک: + qr_at (کەی QR دروست کرا، null = نییە)
create or replace function public.admin_worker_account(p_worker bigint)
returns jsonb
language sql stable security definer
set search_path = public, auth
as $$
  select case when public.is_admin() then
    (select jsonb_build_object('user_id', p.id, 'login', split_part(u.email, '@', 1), 'role', p.role,
                               'device_bound', p.device_id is not null,
                               'qr_at', (select q.created_at from public.login_qr q where q.user_id = p.id))
       from public.profiles p join auth.users u on u.id = p.id where p.worker_id = p_worker limit 1)
  end;
$$;
revoke all on function public.admin_worker_account(bigint) from public, anon;
grant execute on function public.admin_worker_account(bigint) to authenticated;

-- Edge function (service_role): hash → ئیمەیڵ، تەنها کرێکاری چالاک
create or replace function public.qr_login_lookup(p_hash text)
returns table (user_id uuid, email text)
language sql stable security definer
set search_path = public, auth
as $$
  select p.id, u.email
    from public.login_qr q
    join public.profiles p on p.id = q.user_id
    join public.workers w on w.id = p.worker_id
    join auth.users u on u.id = p.id
   where q.token_hash = p_hash and p.role = 'worker' and w.active;
$$;
revoke all on function public.qr_login_lookup(text) from public, anon, authenticated;
grant execute on function public.qr_login_lookup(text) to service_role;
