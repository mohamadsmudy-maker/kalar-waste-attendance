-- 📥 هاوردەکردنی لیستی مووچەی مانگێک (Excel ـی کۆمپانیا) وەک «مانگی داخراو».
-- ئەپی ئەدمین فایلەکە دەخوێنێتەوە و ڕیزەکان دەنێرێت؛ ئێرە هەر ڕیزێک بە کرێکارێکی سیستەم دەبەستێتەوە
-- (ناو → بەشەکانی ناو و ئێسکی ناو → مۆبایل) و، ئەگەر p_apply، لیستەکە وەک closed_months.payroll هەڵدەگرێت.
-- هیچ کرێکارێک زیاد یان نەگۆڕدرێت.

-- ناوی ڕێکخراو بۆ بەراورد (عەرەبی/کوردی، بێ بۆشایی و هەمزە)
create or replace function public.name_key(p text)
returns text
language sql immutable
set search_path = public
as $$
  -- ي/ى→ی، ك→ک، ة/ە→ه، ڕ→ر، ێ→ی، ۆ/ؤ→و، ڵ→ل، أ/إ/آ/ئ→ا، ص/ث→س، ض/ظ/ذ→ز، ط→ت، بۆشایی لادەبرێت
  --   «ئا» = «ا» (ئاراز = اراز)
  select regexp_replace(regexp_replace(
           translate(lower(coalesce(p, '')),
                     'يىكةەڕێۆڵأإآئھؤصضظذثط',
                     'ییکههریولااااهوسزززست'),
           '[[:space:][:punct:]،؛ـ\u200c\u200d\u064b-\u065f]', '', 'g'), 'ا+', 'ا', 'g');
$$;

-- ئێسکی ناو: بێ پیتە دەنگدارەکان (ا و ه ی) جگە لە یەکەم پیت — «بورهان» = «برهان»، «حیدەر» = «حیدر»
create or replace function public.name_skel(p text)
returns text
language sql immutable
set search_path = public
as $$
  select left(k, 1) || regexp_replace(substr(k, 2), '[اوهی]', '', 'g') from (select public.name_key(p) as k) x;
$$;

create or replace function public._import_payroll(p_month date, p_rows jsonb, p_apply boolean, p_replace boolean, p_by text)
returns jsonb
language plpgsql
set search_path = public
as $$
declare
  m date := date_trunc('month', p_month)::date;
  r jsonb;
  i int := 0;
  wid bigint;
  how text;
  used jsonb := '{}';         -- "shift:worker_id" → true
  matches jsonb := '[]';
  snap jsonb := '[]';
  w record;
  k text;
  ph text;
  nm text;
  sk text;
  cands bigint[];
  step int;
  closed boolean := public.month_closed(m);
begin
  if m > date_trunc('month', public.iraq_now())::date then
    return jsonb_build_object('status', 'future');
  end if;
  if jsonb_typeof(p_rows) <> 'array' or jsonb_array_length(p_rows) = 0 then
    return jsonb_build_object('status', 'empty');
  end if;

  for r in select x from jsonb_array_elements(p_rows) x loop
    i := i + 1;
    wid := null;
    how := null;
    k := public.name_key(r->>'name');
    ph := right(regexp_replace(coalesce(r->>'phone', ''), '\D', '', 'g'), 10);

    -- ١. هەمان ناو. ئەگەر چەند کەس: هەمان مۆبایل، هەمان شەفت، هەمان پیشە، کارا.
    --    هەمان کەس دەکرێت دوو جار لە یەک پەڕەدا بێت (گواستنەوە لە ناو مانگدا)، بەڵام کەسی تر پێش دەخرێت.
    select x.id into wid
      from public.workers x
     where public.name_key(x.name) = k
     order by (used ? ((r->>'shift') || ':' || x.id)),
              (ph <> '' and right(regexp_replace(coalesce(x.phone, ''), '\D', '', 'g'), 10) = ph) desc,
              exists (select 1 from public.worker_shifts s where s.worker_id = x.id and s.shift = r->>'shift') desc,
              (x.job = r->>'job' or (r->>'job' in ('office', 'staff') and x.job in ('staff', 'supervisor'))) desc,
              (x.foreign_worker = coalesce((r->>'foreign_worker')::boolean, false)) desc,
              x.active desc, x.id
     limit 1;
    if wid is not null then how := 'name'; end if;

    -- ٢. سێ یان دوو بەشی یەکەمی ناو، یان ئێسکی ناو (بێ پیتە دەنگدارەکان) — تەنها ئەگەر یەک کەس بوو
    --    (ئەگەر چەند کەس بوون: ئەوانەی ئەم شەفتەیان هەیە)
    if wid is null then
      nm := regexp_replace(btrim(r->>'name'), '\s+', ' ', 'g');
      sk := public.name_skel(nm);
      for step in 1..3 loop
        select array_agg(x.id order by x.id) into cands
          from public.workers x
         where case step
                 when 1 then split_part(nm, ' ', 3) <> ''
                         and public.name_key(split_part(nm, ' ', 1) || split_part(nm, ' ', 2) || split_part(nm, ' ', 3))
                           = public.name_key(split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 1)
                                          || split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 2)
                                          || split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 3))
                 when 2 then split_part(nm, ' ', 2) <> ''
                         and public.name_key(split_part(nm, ' ', 1)) = public.name_key(split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 1))
                         and public.name_key(split_part(nm, ' ', 2)) = public.name_key(split_part(regexp_replace(btrim(x.name), '\s+', ' ', 'g'), ' ', 2))
                 else length(sk) >= 7
                      and (public.name_skel(x.name) = sk
                           or public.name_skel(x.name) like sk || '%'
                           or sk like public.name_skel(x.name) || '%')
               end;
        if cardinality(cands) > 1 then
          select array_agg(c order by c) into cands
            from unnest(cands) c
           where exists (select 1 from public.worker_shifts s where s.worker_id = c and s.shift = r->>'shift');
        end if;
        if cardinality(cands) = 1 then
          wid := cands[1];
          how := 'partial';
          exit;
        end if;
      end loop;
    end if;

    -- ٣. هەمان مۆبایل — تەنها ئەگەر لانیکەم یەک بەشی ناو وەک یەک بێت (مۆبایلی هەڵە کەسێکی تر ناهێنێت)
    if wid is null and length(ph) = 10 then
      select x.id into wid
        from public.workers x
       where right(regexp_replace(coalesce(x.phone, ''), '\D', '', 'g'), 10) = ph
         and exists (select 1
                       from regexp_split_to_table(btrim(r->>'name'), '\s+') a,
                            regexp_split_to_table(btrim(x.name), '\s+') b
                      where public.name_key(a) = public.name_key(b) and length(public.name_key(a)) >= 3)
       order by (used ? ((r->>'shift') || ':' || x.id)), x.id
       limit 1;
      if wid is not null then how := 'phone'; end if;
    end if;

    if wid is not null then
      used := used || jsonb_build_object((r->>'shift') || ':' || wid, true);
    end if;
    select * into w from public.workers where id = wid;
    matches := matches || jsonb_build_array(jsonb_build_object(
      'i', i, 'worker_id', wid, 'worker_name', case when wid is null then null else w.name end, 'by', how));

    snap := snap || jsonb_build_array(jsonb_build_object(
      'worker_id', coalesce(wid, 0),
      'name', r->>'name',
      'job', case when r->>'job' = 'office'
                  then case when w.job in ('staff', 'supervisor') then w.job else 'staff' end
                  else coalesce(nullif(r->>'job', ''), 'worker') end,
      'title', coalesce(nullif(r->>'title', ''), w.title),
      'foreign_worker', coalesce((r->>'foreign_worker')::boolean, false),
      'phone', coalesce(nullif(r->>'phone', ''), w.phone),
      'team', coalesce(w.team, ''),
      'shift', coalesce(nullif(r->>'shift', ''), 'morning'),
      'monthly_salary', coalesce((r->>'monthly_salary')::numeric, 0),
      'days_absent', greatest(0, 30 - coalesce((r->>'work_days')::int, 30)),
      'days_leave', 0,
      'work_days', coalesce((r->>'work_days')::int, 30),
      'daily', coalesce((r->>'daily')::numeric, 0),
      'overtime_days', coalesce((r->>'overtime_days')::numeric, 0),
      'overtime', coalesce((r->>'overtime_money')::numeric, 0),
      'deductions', coalesce((r->>'deductions')::numeric, 0),
      'net', coalesce((r->>'net')::numeric, 0),
      'notes', nullif(r->>'notes', ''),
      'food', coalesce((r->>'food')::numeric, 0),
      'overtime_money', coalesce((r->>'overtime_money')::numeric, 0),
      'payroll_group', nullif(r->>'payroll_group', '')));
  end loop;

  if p_apply then
    if closed and not p_replace then
      return jsonb_build_object('status', 'already', 'matches', matches, 'closed', true);
    end if;
    delete from public.closed_months where month = m;
    insert into public.closed_months (month, closed_by, payroll) values (m, p_by, snap);
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'closed_months', 'insert',
            'لیستی مووچەی مانگی ' || to_char(m, 'YYYY-MM') || ' لە Excel هاوردە کرا ('
            || jsonb_array_length(snap) || ' ڕیز، کۆی '
            || to_char((select sum((x->>'net')::numeric) from jsonb_array_elements(snap) x), 'FM999,999,999,999') || ' د.)');
  end if;

  return jsonb_build_object(
    'status', case when p_apply then 'ok' else 'checked' end,
    'matches', matches,
    'closed', closed,
    'attendance_rows', (select count(*) from public.attendance a
                         where a.work_date >= m and a.work_date < (m + interval '1 month')::date));
end;
$$;

-- تەنها ئەدمین
create or replace function public.import_month_payroll(p_month date, p_rows jsonb, p_apply boolean default false,
                                                       p_replace boolean default false)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;
  return public._import_payroll(p_month, p_rows, p_apply, p_replace,
                                'هاوردەکردنی Excel' || coalesce(' — ' || public.my_name(), ''));
end;
$$;

revoke all on function public._import_payroll(date, jsonb, boolean, boolean, text) from public, anon, authenticated;
revoke all on function public.import_month_payroll(date, jsonb, boolean, boolean) from public, anon;
grant execute on function public.import_month_payroll(date, jsonb, boolean, boolean) to authenticated;
grant execute on function public.name_key(text) to authenticated;
grant execute on function public.name_skel(text) to authenticated;
