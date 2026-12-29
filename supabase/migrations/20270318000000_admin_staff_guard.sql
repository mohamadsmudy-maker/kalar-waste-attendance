-- 20270318000000_admin_staff_guard.sql
--
-- 🛡 سەرپەرشتیار ئێستا بە تۆماری کارمەندێکەوە بەستراوە (بۆ QR ـی وەرگرتن).
-- پاسۆردی نوێ و هەڵوەشاندنەوەی QR ـی چوونەژوورەوە لە پەڕەی ئەو کارمەندەوە
-- نابێت بگاتە ئەکاونتی سەرپەرشتیار خۆی.

create or replace function public.admin_new_password(p_worker bigint)
returns text
language plpgsql
security definer
set search_path to 'public', 'extensions', 'auth'
as $function$
declare v_uid uuid; v_pass text;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  select p.id into v_uid from public.profiles p where p.worker_id = p_worker and p.role <> 'admin' limit 1;
  if v_uid is null then return 'no_account'; end if;
  v_pass := lpad(((('x' || encode(extensions.gen_random_bytes(4), 'hex'))::bit(32)::bigint) % 1000000)::text, 6, '0');
  update auth.users set encrypted_password = extensions.crypt(v_pass, extensions.gen_salt('bf')), updated_at = now() where id = v_uid;
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'update',
          'پاسۆردی نوێ بۆ ' || (select w.name from public.workers w where w.id = p_worker));
  return v_pass;
end;
$function$;

create or replace function public.admin_revoke_login_qr(p_worker bigint)
returns text
language plpgsql
security definer
set search_path to 'public'
as $function$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  delete from public.login_qr q using public.profiles p
   where q.user_id = p.id and p.worker_id = p_worker and p.role <> 'admin';
  if found then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'delete',
            'QR ی چوونەژوورەوە هەڵوەشایەوە بۆ ' || (select name from public.workers where id = p_worker));
  end if;
  return 'ok';
end;
$function$;
