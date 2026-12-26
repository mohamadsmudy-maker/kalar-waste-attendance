#!/usr/bin/env bash
# 🌍 گواستنەوەی هەموو شتێک بۆ پڕۆژەیەکی نوێی Supabase لە ناوچەیەکی نزیکتر (فرانکفۆرت).
# پڕۆژە کۆنەکە تەنها دەخوێنرێتەوە: هیچی لێ ناگۆڕدرێت و ناسڕدرێتەوە.
#
#   OLD_DB_URL=… NEW_DB_URL=… OLD_SERVICE_KEY=… NEW_SERVICE_KEY=… tool/move_region.sh
#
# (ئاسانتر: GitHub ← Actions ← «Move to a new region»، بڕوانە README)
#
# 1. هەموو supabase/migrations لە پڕۆژە نوێیەکەدا جێبەجێ دەکرێت (خشتە، فەنکشن، دەسەڵات، کارە کاتبۆدانراوەکان).
# 2. پێکهاتەی هەردوولا بەراورد دەکرێت: ئەگەر جیاواز بن، دەوەستێت پێش ئەوەی داتا بگوازرێتەوە.
# 3. داتا و ئەکاونتەکان (بە پاسۆردەوە) لە یەک transaction ـدا: یان هەمووی، یان هیچ.
# 4. وێنە و بەڵگەنامەکان.
# 5. هەر خشتەیەک لە هەردوولا کتومت بەراورد دەکرێت.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${OLD_DB_URL:?}" "${NEW_DB_URL:?}"
PGBIN=${PGBIN:-}
psql_() { "${PGBIN}psql" -X -q -At -v ON_ERROR_STOP=1 "$@"; }
old() { psql_ "$OLD_DB_URL" "$@"; }
new() { psql_ "$NEW_DB_URL" "$@"; }
say() { echo; echo "▸ $*"; }
die() { echo "❌ $*" >&2; exit 1; }
ref() { sed -nE 's#^postgres(ql)?://postgres\.([a-z0-9]{20}):.*#\2#p' <<<"$1"; }
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT; umask 077

[ "$OLD_DB_URL" != "$NEW_DB_URL" ] || die "هەردوو ناونیشانەکە هەمان پڕۆژەن"
[ "$(old -c "select count(*) from public.workers")" -gt 0 ] || die "پڕۆژە کۆنەکە بەتاڵە: ناونیشانەکان ئاڵوگۆڕ کراون؟"

say "1/5 پێکهاتە لە پڕۆژە نوێیەکەدا"
if [ "$(new -c "select to_regclass('public.workers') is not null")" = f ]; then
  for f in supabase/migrations/*.sql; do
    new -1 -f "$f" > /dev/null 2> "$W/err" || { cat "$W/err" >&2; die "نەکرا: $f"; }
  done
  new -c "comment on schema public is 'kalar-move'"
elif [ "$(new -c "select obj_description('public'::regnamespace)")" != kalar-move ]; then
  die "پڕۆژە نوێیەکە بەتاڵ نییە و بەم ئامرازە دروست نەکراوە؛ دەستی لێ نادرێت"
fi
echo "ok"

say "2/5 بەراوردی پێکهاتە"
SHAPE="
  select 'ستوون ' || c.table_name || '.' || c.column_name || ' ' || c.udt_name
    from information_schema.columns c join pg_tables t on t.schemaname = 'public' and t.tablename = c.table_name
   where c.table_schema = 'public'
  union all
  select 'فەنکشن ' || p.proname || '(' || pg_get_function_identity_arguments(p.oid) || ') ' ||
         md5(regexp_replace(regexp_replace(p.prosrc, '--[^\n]*', '', 'g'), '\s+', '', 'g'))
    from pg_proc p where p.pronamespace = 'public'::regnamespace
     and not exists (select 1 from pg_depend d where d.objid = p.oid and d.deptype = 'e')
     and p.proname <> 'name_key'  -- لە پڕۆژە کۆنەکەدا هەمان پیتەکان ڕاستەوخۆ نووسراون، لێرە بە \\u200c (هەمان مانا)
  union all
  select 'دەسەڵات ' || tablename || ' ' || policyname || ' ' || cmd from pg_policies where schemaname in ('public', 'storage')
  order by 1"
old -c "$SHAPE" > "$W/old"; new -c "$SHAPE" > "$W/new"
if ! diff "$W/old" "$W/new" > "$W/diff"; then
  sed -nE 's/^< /تەنها لە کۆن: /p; s/^> /تەنها لە نوێ: /p' "$W/diff" | head -40
  [ "${ALLOW_DIFF:-}" = 1 ] || die "پێکهاتەکان جیاوازن؛ هیچ داتایەک نەگوازرایەوە"
fi
echo "ok ($(wc -l < "$W/old") شت)"

say "3/5 داتا و ئەکاونتەکان"
dump() { "${PGBIN}pg_dump" "$OLD_DB_URL" --data-only --no-owner --no-privileges "$@"; }
{
  echo "begin;"
  echo "set local session_replication_role = replica;  -- تریگەر و پەیوەندییەکان ڕادەگیرێن"
  new -c "select format('truncate %s cascade;', string_agg(format('public.%I', tablename), ', ')) from pg_tables where schemaname = 'public'"
  echo "delete from auth.identities; delete from auth.users;"
  dump --table=auth.users --table=auth.identities
  dump --schema=public 2> >(grep -v 'circular foreign-key\|^pg_dump: detail\|^pg_dump: hint' >&2)
  echo "commit;"
} | grep -vE '^(SET transaction_timeout|\\(un)?restrict )' > "$W/data.sql"
new -f "$W/data.sql" > /dev/null
# کارە کاتبۆدانراوەکان ناونیشانی پڕۆژەی کۆنیان تێدایە
O=$(ref "$OLD_DB_URL"); N=$(ref "$NEW_DB_URL")
if [ -n "$O" ] && [ -n "$N" ] && [ "$(new -c "select to_regclass('cron.job') is not null")" = t ]; then
  new -c "select cron.alter_job(jobid, command := replace(command, '$O', '$N')) from cron.job where command like '%$O%'" > /dev/null
  echo "کارە کاتبۆدانراوەکان: $(new -c "select count(*) from cron.job")"
fi
echo "ok"

say "4/5 وێنە و بەڵگەنامەکان"
if [ -n "${OLD_SERVICE_KEY:-}" ] && [ -n "${NEW_SERVICE_KEY:-}" ]; then
  old -F $'\t' -c "select bucket_id, name, coalesce(metadata ->> 'mimetype', 'application/octet-stream') from storage.objects order by 1, 2" > "$W/files"
  OLD_API=${OLD_API:-https://$O.supabase.co} NEW_API=${NEW_API:-https://$N.supabase.co} python3 - "$W/files" <<'PY'
import os, sys, urllib.parse, urllib.request
def call(method, base, key, bucket, name, body=None, kind=None):
    q = urllib.request.Request(f"{base}/storage/v1/object/{bucket}/{urllib.parse.quote(name)}", data=body, method=method)
    q.add_header("Authorization", "Bearer " + key); q.add_header("apikey", key)
    if body is not None:
        q.add_header("Content-Type", kind); q.add_header("x-upsert", "true")
    with urllib.request.urlopen(q, timeout=120) as r:
        return r.read()
rows = [l.rstrip("\n").split("\t") for l in open(sys.argv[1], encoding="utf-8") if l.strip()]
bad = 0
for bucket, name, kind in rows:
    try:
        data = call("GET", os.environ["OLD_API"], os.environ["OLD_SERVICE_KEY"], bucket, name)
        call("POST", os.environ["NEW_API"], os.environ["NEW_SERVICE_KEY"], bucket, name, data, kind)
    except Exception as e:
        bad += 1; print("نەگوازرایەوە:", bucket, type(e).__name__, getattr(e, "code", ""))
print(f"{len(rows) - bad} لە {len(rows)} فایل")
sys.exit(1 if bad else 0)
PY
else
  echo "⏭ کلیلەکان نەدراون: وێنەکان نەگوازرانەوە"
fi

say "5/5 پشکنینی کۆتایی"
SUMS="
  select format('select %L || count(*) || '' '' || coalesce(md5(string_agg(x::text, ''|'' order by x::text)), '''') from (select to_jsonb(t) as x from %s t) y;', n || ' ', r)
    from (select tablename as n, format('public.%I', tablename) as r from pg_tables where schemaname = 'public'
          union all select 'auth.users', '(select id, email, encrypted_password, raw_user_meta_data from auth.users)') z
   order by n"
for side in old new; do
  $side -c "$SUMS" > "$W/q"; $side -f "$W/q" > "$W/sum.$side"
done
if ! diff "$W/sum.old" "$W/sum.new" > "$W/diff"; then
  sed -nE 's/^< ([^ ]+ [0-9]+).*/کۆن: \1/p; s/^> ([^ ]+ [0-9]+).*/نوێ: \1/p' "$W/diff"
  die "هەندێک خشتە جیاوازن (لەوانەیە لە کاتی گواستنەوەدا کەسێک ئەپەکەی بەکارهێنابێت): دووبارە بیکارێنە"
fi
echo "✅ $(wc -l < "$W/sum.old") خشتە لە هەردوولا کتومت وەک یەکن"
