-- 📦 کەرەستەکانی کارمەند لە ئەکاونتەکەی خۆیدا + ئاگادارکردنەوە
--   • my_equipment(): ئەو شتانەی پێی دراوە (لای خۆیەتی / گەڕاندوویەتەوە)
--   • my_notices(): «item» زیاد کرا: دان و گەڕانەوەی کەرەستە لە مەخزەنەوە
--   • save_push_token: کرێکار و چاودێریش تۆکن پاشەکەوت دەکەن (تەنها ئاگاداریی خۆیان دەگات)
--   • worker_item_pushes(): بۆ فەنکشنی push-alerts — جوڵە نوێکانی مەخزەن بۆ کارمەندان

-- ── کەرەستەکانم ──
create or replace function public.my_equipment()
returns table (id bigint, item text, qty int, given_on date, returned_on date, note text, given_by text)
language sql stable security definer
set search_path = public
as $$
  select e.id, e.item, e.qty, e.given_on, e.returned_on, e.note, e.created_by
    from public.worker_equipment e
   where e.worker_id = public.my_staff_id()
   order by (e.returned_on is null) desc, e.given_on desc, e.id desc
   limit 200;
$$;
revoke all on function public.my_equipment() from public, anon;
grant execute on function public.my_equipment() to authenticated;

-- ── ئاگادارییەکان: ئامادەنەبوون + لێبڕین + کەرەستە ──
create or replace function public.my_notices(p_days int default 30)
returns table (kind text, work_date date, shift_name text, title text, amount numeric, at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select * from (
    select 'absent'::text, a.work_date, s.name, coalesce(nullif(a.note, ''), 'ئامادەنەبوون'), null::numeric, a.marked_at
      from public.attendance a
      join public.shifts s on s.key = a.shift
     where a.worker_id = public.my_staff_id() and not a.present
       and a.work_date >= public.iraq_now()::date - least(greatest(p_days, 1), 90)
    union all
    select 'fine', j.work_date, s.name, coalesce(f.title, nullif(btrim(j.note), ''), 'لێبڕین')
             || case when f.title is not null and nullif(btrim(j.note), '') is not null then ' — ' || btrim(j.note) else '' end,
           j.amount, j.created_at
      from public.adjustments j
      left join public.fine_reasons f on f.id = j.reason_id
      left join public.shifts s on s.key = j.shift
     where j.worker_id = public.my_staff_id() and j.kind = 'deduction' and j.status = 'approved'
       and public.feature_on('worker_sees_fines')
       and j.work_date >= public.iraq_now()::date - least(greatest(p_days, 1), 90)
    union all
    -- 📦 دان (out) و گەڕانەوە (return)
    select case m.kind when 'out' then 'item' else 'item_return' end, m.work_date, null::text,
           i.name || ' × ' || trim(trailing '.' from trim(trailing '0' from m.qty::text)) || ' ' || i.unit,
           null::numeric, m.at
      from public.store_moves m
      join public.store_items i on i.id = m.item_id
     where m.worker_id = public.my_staff_id() and m.kind in ('out', 'return')
       and m.at >= now() - make_interval(days => least(greatest(p_days, 1), 90))
  ) x
  order by 6 desc
  limit 100;
$$;
revoke all on function public.my_notices(int) from public, anon;
grant execute on function public.my_notices(int) to authenticated;

-- ── تۆکنی ئاگادارکردنەوە: هەموو بەکارهێنەرێکی چووەژوورەوە ──
-- push-alerts ئاگاداریی ئەدمین تەنها بۆ ئەدمین و ئاگاداریی وەرشە تەنها بۆ بەرپرسی وەرشە دەنێرێت؛
-- کارمەند تەنها ئاگاداریی کەرەستەی خۆی وەردەگرێت.
create or replace function public.save_push_token(p_token text, p_platform text default 'android', p_off text[] default '{}')
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not exists (select 1 from public.profiles where id = auth.uid() and role in ('admin', 'supervisor', 'worker')) then
    return 'forbidden';
  end if;
  if coalesce(length(p_token), 0) < 20 or length(p_token) > 4096 then return 'invalid'; end if;
  insert into public.push_tokens (token, user_id, platform, off_groups, updated_at)
  values (p_token, auth.uid(), coalesce(p_platform, 'android'), coalesce(p_off, '{}'), now())
  on conflict (token) do update
    set user_id = excluded.user_id, platform = excluded.platform,
        off_groups = excluded.off_groups, updated_at = now();
  return 'ok';
end;
$$;
revoke all on function public.save_push_token(text, text, text[]) from public, anon;
grant execute on function public.save_push_token(text, text, text[]) to authenticated;

-- ── جوڵە نوێکانی مەخزەن بۆ ئاگادارکردنەوەی کارمەند (تەنها service_role) ──
alter table public.push_state add column if not exists items_at timestamptz;

create or replace function public.worker_item_pushes(p_since timestamptz)
returns table (user_id uuid, title text, body text, at timestamptz)
language sql stable security definer
set search_path = public
as $$
  select p.id,
         case m.kind when 'out' then 'کەرەستەت پێدرا' else 'کەرەستەکە گەڕێنرایەوە بۆ مەخزەن' end,
         i.name || ' × ' || trim(trailing '.' from trim(trailing '0' from m.qty::text)) || ' ' || i.unit
           || case when m.kind = 'out' and coalesce(m.by_name, '') <> '' then ' • ' || m.by_name else '' end,
         m.at
    from public.store_moves m
    join public.store_items i on i.id = m.item_id
    join public.profiles p on p.worker_id = m.worker_id and p.role in ('worker', 'supervisor')
   where m.kind in ('out', 'return') and m.worker_id is not null
     and m.at > coalesce(p_since, now() - interval '10 minutes')
     and m.at > now() - interval '1 day'
   order by m.at;
$$;
revoke all on function public.worker_item_pushes(timestamptz) from public, anon, authenticated;
