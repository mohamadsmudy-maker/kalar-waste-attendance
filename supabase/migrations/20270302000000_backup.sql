-- 💾 یەدەگی تەواو بۆ سەرپەرشتیار، و دۆخی پارێزگاری (دوایین یەدەگ، ژمارەی سەرپەرشتیاران).
--
-- پێشتر ئەپەکە خۆی خشتەکانی لە لیستێکی چەسپاوەوە دەخوێندەوە: مانگە داخراوەکانی مووچە، مەخزەن، کەرەستەی
-- کرێکاران، بەڵگەنامەی ئۆتۆمبێل و دانی مووچە تێیدا نەبوون. لێرە هەموو خشتەیەک تێدایە جگە لەوانەی بە ناو
-- لابراون، بۆیە هەر خشتەیەکی نوێ خۆکار دەچێتە ناو یەدەگەکە.

create or replace function public._backup_skip()
returns text[]
language sql immutable
set search_path = public
as $$
  select array[
    'push_tokens', 'push_state', 'push_outbox',  -- ئاگادارکردنەوە: ئامێرەکان خۆیان دووبارە تۆماری دەکەنەوە
    'login_qr',                                  -- نیشانەی چوونەژوورەوە: نابێت بچێتە ناو فایلێک
    'done_jobs', 'app_errors',                   -- کاتی
    'locations', 'track_points'                  -- شوێنەکان: زۆرن و خۆیان دوای ماوەیەک دەسڕدرێنەوە
  ];
$$;
revoke all on function public._backup_skip() from public, anon, authenticated;

-- پێڕست: خشتەکان و ژمارەی ڕیزەکانیان، و لیستی وێنە و بەڵگەنامەکان (سێلفی کاتییە، تێدا نییە)
-- (بە ئەنقەست stable نییە: وەڵامی فەنکشنە stable ـەکان ئەپەکە بۆ کاتی بێ ئینتەرنێت هەڵیدەگرێت،
--  و یەدەگ نابێت هەرگیز لە کۆپییەکی کۆنەوە دروست بکرێت)
create or replace function public.backup_index()
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare r jsonb := '{}'::jsonb; t text; n bigint;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  for t in
    select c.relname from pg_class c join pg_namespace s on s.oid = c.relnamespace
     where s.nspname = 'public' and c.relkind = 'r' and not (c.relname = any (_backup_skip()))
     order by 1
  loop
    execute format('select count(*) from public.%I', t) into n;
    r := r || jsonb_build_object(t, n);
  end loop;
  return jsonb_build_object(
    'tables', r || jsonb_build_object('_accounts', (select count(*) from auth.users)),
    'skipped', to_jsonb(_backup_skip()),
    'files', coalesce((
      select jsonb_agg(jsonb_build_object('bucket', o.bucket_id, 'name', o.name,
                                          'size', coalesce((o.metadata ->> 'size')::bigint, 0))
                       order by o.bucket_id, o.name)
        from storage.objects o
       where o.bucket_id in ('worker_docs', 'complaints', 'store', 'workshop', 'repair-req')), '[]'::jsonb));
end;
$$;
revoke all on function public.backup_index() from public, anon;
grant execute on function public.backup_index() to authenticated;

-- ڕیزەکانی خشتەیەک، پەڕە بە پەڕە و بە ڕیزی کلیلی سەرەکی
create or replace function public.backup_rows(p_table text, p_from int default 0, p_limit int default 2000)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  r jsonb; v_rel regclass; v_order text;
  v_from int := greatest(coalesce(p_from, 0), 0);
  v_lim  int := least(greatest(coalesce(p_limit, 2000), 1), 5000);
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  if p_table = '_accounts' then
    -- ئەکاونتەکان بێ پاسۆرد: دوای گەڕاندنەوە لە ئەپەکەوە پاسۆردی نوێ دەدرێت
    select coalesce(jsonb_agg(to_jsonb(x)), '[]'::jsonb) into r
      from (select u.id, u.email, u.raw_user_meta_data
              from auth.users u order by u.id offset v_from limit v_lim) x;
    return r;
  end if;
  select c.oid into v_rel from pg_class c join pg_namespace s on s.oid = c.relnamespace
   where s.nspname = 'public' and c.relkind = 'r' and c.relname = p_table and not (c.relname = any (_backup_skip()));
  if v_rel is null then
    raise exception 'unknown table' using errcode = '22023';
  end if;
  select string_agg(format('x.%I', a.attname), ', ' order by k.ord) into v_order
    from pg_index i
    cross join lateral unnest(i.indkey::int[]) with ordinality as k(att, ord)
    join pg_attribute a on a.attrelid = i.indrelid and a.attnum = k.att
   where i.indrelid = v_rel and i.indisprimary;
  execute format('select coalesce(jsonb_agg(to_jsonb(y)), ''[]''::jsonb)
                    from (select x.* from %s x order by %s offset %s limit %s) y',
                 v_rel, coalesce(v_order, 'x::text'), v_from, v_lim) into r;
  return r;
end;
$$;
revoke all on function public.backup_rows(text, int, int) from public, anon;
grant execute on function public.backup_rows(text, int, int) to authenticated;

-- یەدەگێک سەرکەوتوو بوو: کەی، کێ، لە کوێ
create or replace function public.backup_saved(p_rows int, p_where text default '')
returns void
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  insert into app_settings (key, value)
  values ('backup', jsonb_build_object('at', now(), 'by', public.my_name(), 'rows', greatest(coalesce(p_rows, 0), 0),
                                       'where', left(btrim(coalesce(p_where, '')), 120)))
  on conflict (key) do update set value = excluded.value, updated_at = now();
end;
$$;
revoke all on function public.backup_saved(int, text) from public, anon;
grant execute on function public.backup_saved(int, text) to authenticated;

-- بۆ «ئامادەبوونی خستنەکار»
create or replace function public.safety_status()
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  return jsonb_build_object(
    'backup', (select value from app_settings where key = 'backup'),
    'admins', (select count(*) from profiles where role = 'admin'),
    'now', now());
end;
$$;
revoke all on function public.safety_status() from public, anon;
grant execute on function public.safety_status() to authenticated;
