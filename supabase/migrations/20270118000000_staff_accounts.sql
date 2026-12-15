-- ئەکاونت بە کۆمەڵ بۆ ستافی ئیدارەش (p_staff = true)
drop function if exists public.admin_create_accounts(text);

create or replace function public.admin_create_accounts(p_team text default null, p_staff boolean default false)
returns table (worker_id bigint, name text, phone text, team text, password text, status text)
language plpgsql security definer
set search_path = public, extensions, auth
as $$
#variable_conflict use_column
declare
  w record;
  v_phone text;
  v_email text;
  v_uid uuid;
  v_pass text;
  v_prof public.profiles%rowtype;
  v_created int := 0;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  for w in
    select x.* from public.workers x
     where x.active and x.has_phone and (case when p_staff then x.job = 'staff' else x.job in ('worker', 'driver') end)
       and (p_staff or p_team is null or x.team = p_team)
     order by x.team, x.name
  loop
    worker_id := w.id; name := w.name; team := w.team; password := null;
    -- ژمارە: تەنها ژمارەکان؛ 964… یان 7… دەکرێتە 07…
    v_phone := regexp_replace(coalesce(w.phone, ''), '\D', '', 'g');
    if v_phone like '964%' then v_phone := '0' || substr(v_phone, 4); end if;
    if v_phone ~ '^7\d{9}$' then v_phone := '0' || v_phone; end if;
    phone := v_phone;
    if v_phone !~ '^07\d{9}$' then
      status := 'bad_phone'; return next; continue;
    end if;
    -- پێشتر بەستراوەتەوە؟
    if exists (select 1 from public.profiles p where p.worker_id = w.id) then
      status := 'exists'; return next; continue;
    end if;
    v_email := v_phone || '@kalar-waste.app';
    select u.id into v_uid from auth.users u where lower(u.email) = v_email;
    if v_uid is not null then
      select * into v_prof from public.profiles p where p.id = v_uid;
      if v_prof.worker_id is not null or v_prof.role in ('admin', 'supervisor') then
        status := 'taken'; return next; continue;
      end if;
      update public.profiles set role = 'worker', worker_id = w.id where id = v_uid;
      status := 'linked'; return next; continue;
    end if;
    v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
    v_uid := gen_random_uuid();
    insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                            raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                            confirmation_token, recovery_token, email_change, email_change_token_new)
    values (v_uid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', v_email,
            extensions.crypt(v_pass, extensions.gen_salt('bf')), now(),
            '{"provider": "email", "providers": ["email"]}',
            jsonb_build_object('name', w.name, 'phone', v_phone), now(), now(), '', '', '', '');
    insert into auth.identities (user_id, provider_id, provider, identity_data, created_at, updated_at)
    values (v_uid, v_uid::text, 'email',
            jsonb_build_object('sub', v_uid::text, 'email', v_email, 'email_verified', true, 'phone_verified', false),
            now(), now());
    -- handle_new_user پرۆفایلەکەی دروست کرد
    update public.profiles set role = 'worker', worker_id = w.id, name = coalesce(name, w.name) where id = v_uid;
    v_created := v_created + 1;
    password := v_pass; status := 'created'; return next;
  end loop;
  if v_created > 0 then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'insert',
            'ئەکاونت بۆ ' || v_created || (case when p_staff then ' ستافی ئیدارە' else ' کرێکار' end) || ' دروست کرا' ||
            coalesce(' (' || (select t.name from public.teams t where t.key = p_team) || ')', ''));
  end if;
end;
$$;

revoke all on function public.admin_create_accounts(text, boolean) from public, anon;
grant execute on function public.admin_create_accounts(text, boolean) to authenticated;

