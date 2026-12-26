#!/usr/bin/env python3
"""💾 گەڕاندنەوەی یەدەگی ئەپەکە (kalar-YYYY-MM-DD.zip) بۆ داتابەیس.

    python tool/restore_backup.py kalar-2026-12-26.zip > restore.sql
    psql "<Supabase → Connect → Session pooler>" -f restore.sql

بۆ پڕۆژەیەکی نوێی Supabase: سەرەتا هەموو supabase/migrations جێبەجێ بکە، پاشان ئەم فایلە.
ئەگەر داتابەیسەکە بەتاڵ نەبێت، فایلەکە خۆی دەوەستێت و هیچ ناگۆڕێت. --replace: هەموو داتای ئێستا
دەسڕێتەوە و هی یەدەگەکە دادەنێت.

یەدەگەکە پاسۆردی تێدا نییە: دوای گەڕاندنەوە، لە Supabase → Authentication پاسۆردێک بۆ سەرپەرشتیار دابنێ،
پاشان لە ئەپەکەوە (کارمەندان ← ئەکاونتەکان) پاسۆردی نوێ بدە بە ئەوانی تر.
"""
import json
import sys
import zipfile

RESTORE = r"""
do $restore$
declare
  v record; v_rel regclass; v_cols text; v_seq record; v_n bigint;
begin
  if not {replace} and exists (select 1 from public.workers) then
    raise exception 'داتابەیسەکە بەتاڵ نییە؛ هیچ نەگۆڕدرا. ئەگەر دڵنیایت: --replace';
  end if;
  -- ئەکاونتەکان (بێ پاسۆرد)
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
                          raw_app_meta_data, raw_user_meta_data, created_at, updated_at,
                          confirmation_token, recovery_token, email_change, email_change_token_new)
  select x.id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', x.email, '', now(),
         '{{"provider": "email", "providers": ["email"]}}', x.raw_user_meta_data, now(), now(), '', '', '', ''
    from _in i, jsonb_to_recordset(i.j) as x(id uuid, email text, raw_user_meta_data jsonb)
   where i.t = '_accounts'
  on conflict (id) do nothing;
  insert into auth.identities (user_id, provider_id, provider, identity_data, created_at, updated_at)
  select u.id, u.id::text, 'email',
         jsonb_build_object('sub', u.id::text, 'email', u.email, 'email_verified', true, 'phone_verified', false), now(), now()
    from auth.users u join _in i on i.t = '_accounts' and i.j @> jsonb_build_array(jsonb_build_object('id', u.id))
   where not exists (select 1 from auth.identities d where d.user_id = u.id);

  for v in select t, j from _in where t <> '_accounts' order by t loop
    v_rel := to_regclass(format('public.%I', v.t));
    if v_rel is null then
      raise warning 'خشتەی % لەم داتابەیسەدا نییە، پەڕێنرا', v.t;
      continue;
    end if;
    execute format('delete from %s', v_rel);
    if jsonb_array_length(v.j) = 0 then continue; end if;
    -- تەنها ئەو ستوونانەی لە یەدەگەکەدان؛ ستوونی نوێ نرخی بنەڕەتی خۆی وەردەگرێت
    select string_agg(quote_ident(a.attname), ', ' order by a.attnum) into v_cols
      from pg_attribute a
     where a.attrelid = v_rel and a.attnum > 0 and not a.attisdropped and a.attgenerated = '' and (v.j -> 0) ? a.attname;
    execute format('insert into %s (%s) overriding system value select %s from jsonb_populate_recordset(null::%s, $1)',
                   v_rel, v_cols, v_cols, v_rel) using v.j;
    get diagnostics v_n = row_count;
    -- ژمارەی دواتری خۆکار
    for v_seq in
      select a.attname as c, pg_get_serial_sequence(v_rel::text, a.attname) as s
        from pg_attribute a where a.attrelid = v_rel and a.attnum > 0 and not a.attisdropped
    loop
      if v_seq.s is not null then
        execute format('select setval(%L, greatest(coalesce(max(%I), 0), 1), coalesce(max(%I), 0) > 0) from %s',
                       v_seq.s, v_seq.c, v_seq.c, v_rel);
      end if;
    end loop;
    raise notice '%: % ڕیز', v.t, v_n;
  end loop;
end $restore$;
"""


def quote(text):
    """دەقێک لە ناو نیشانەیەکدا کە لە خودی دەقەکەدا نییە"""
    n = 0
    while f"$j{n}$" in text:
        n += 1
    return f"$j{n}${text}$j{n}$"


def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    if len(args) != 1:
        sys.exit(__doc__)
    replace = "--replace" in sys.argv
    out = sys.stdout
    out.reconfigure(encoding="utf-8", newline="\n")
    with zipfile.ZipFile(args[0]) as z:
        names = [n for n in z.namelist() if n.endswith(".json") and not n.startswith("_info")]
        info = json.loads(z.read("_info.json"))
        if info.get("missing"):
            print("⚠ ئەم یەدەگە تەواو نییە:", ", ".join(info["missing"]), file=sys.stderr)
        if "_accounts.json" not in names:
            sys.exit("ئەم فایلە یەدەگێکی کۆنە (بێ لیستی ئەکاونتەکان) و خۆکار ناگەڕێتەوە.")
        out.write("\\set ON_ERROR_STOP on\nbegin;\n")
        out.write("-- پشکنینی پەیوەندی و تریگەرەکان لە کاتی گەڕاندنەوەدا ڕادەگیرێن\n")
        out.write("set local session_replication_role = replica;\n")
        out.write("create temp table _in (t text primary key, j jsonb not null) on commit drop;\n")
        for n in names:
            rows = z.read(n).decode("utf-8")
            json.loads(rows)
            out.write(f"insert into _in values ('{n[:-5]}', {quote(rows)}::jsonb);\n")
        out.write(RESTORE.format(replace="true" if replace else "false"))
        out.write("commit;\n")
    print(f"✔ {len(names)} خشتە، لە {info.get('created_at', '?')}", file=sys.stderr)


if __name__ == "__main__":
    main()
