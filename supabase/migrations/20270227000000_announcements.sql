-- 📢 ئاگاداری بۆ کارمەندان: سەرپەرشتیار دەینووسێت، لە سەرەوەی ئەپی کرێکار و چاودێر وەک شریتێکی جووڵاو دەردەکەوێت،
--    و ئەگەر بیەوێت وەک ئاگادارکردنەوە (Push) دەچێتە سەر مۆبایلەکانیان، تەنانەت کاتێک ئەپەکە داخراوە.
--
-- kind:  urgent = بەپەلە (سوور) • pay = مووچە (سەوز) • info = ئاگاداری (شین)
-- teams: null = هەموو کارمەندان؛ ئەگەر نا تەنها ئەندام و چاودێرانی ئەو تیمانە
-- people: ئەگەر هەبێت، تەنها ئەو کەسانە (کەسی تر نایبینێت) — بۆ نموونە ئەوانەی زۆر غیابن
-- ends_at: null = بێ کۆتایی

create table if not exists public.announcements (
  id         bigserial primary key,
  body       text not null check (char_length(body) between 1 and 300),
  kind       text not null default 'info' check (kind in ('urgent', 'pay', 'info')),
  teams      text[],
  people     bigint[],
  active     boolean not null default true,
  ends_at    timestamptz,
  pushes     int not null default 0,
  pushed_at  timestamptz,
  created_by uuid,
  created_by_name text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint announcements_one_audience check (teams is null or people is null)
);
create index if not exists announcements_live_idx on public.announcements (active, ends_at);
alter table public.announcements enable row level security;
revoke all on public.announcements from anon, authenticated;

-- کێ دەیبینێت؟ (ئەکاونتی کرێکار و چاودێری چالاک)
create or replace function public.announce_people(p_teams text[], p_people bigint[])
returns setof uuid language sql stable security definer set search_path = public as $$
  select pr.id
    from public.profiles pr
    join public.workers w on w.id = pr.worker_id and w.active
   where pr.role in ('worker', 'supervisor')
     and case when p_people is not null then w.id = any (p_people)
              when p_teams is null then true
              else w.team = any (p_teams)
                   or exists (select 1 from public.worker_shifts ws where ws.worker_id = w.id and ws.team = any (p_teams))
                   or exists (select 1 from public.supervisor_teams st where st.user_id = pr.id and st.team = any (p_teams)) end;
$$;
revoke all on function public.announce_people(text[], bigint[]) from public, anon, authenticated;

-- ئاگادارییەکانی خۆم: بەپەلە ← مووچە ← ئاگاداری، نوێترین سەرەتا
create or replace function public.my_announcements()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'body', a.body, 'kind', a.kind, 'ends_at', a.ends_at, 'at', a.created_at,
                                               'personal', a.people is not null)
                            order by case a.kind when 'urgent' then 0 when 'pay' then 1 else 2 end, a.created_at desc), '[]'::jsonb)
    from public.announcements a
   where auth.uid() is not null
     and a.active and (a.ends_at is null or a.ends_at > now())
     and exists (select 1 from public.announce_people(a.teams, a.people) u(id) where u.id = auth.uid());
$$;
revoke all on function public.my_announcements() from public, anon;
grant execute on function public.my_announcements() to authenticated;

-- 📱 ئەمە بۆ چەند کەسە و چەندیان ئاگادارکردنەوە وەردەگرن
create or replace function public.announcement_reach(p_teams text[], p_people bigint[] default null)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not public.is_admin() then null else (
    select jsonb_build_object('people', count(*),
                              'phones', count(*) filter (where exists (select 1 from public.push_tokens t where t.user_id = u.id)))
      from public.announce_people(p_teams, p_people) u(id)) end;
$$;
revoke all on function public.announcement_reach(text[], bigint[]) from public, anon;
grant execute on function public.announcement_reach(text[], bigint[]) to authenticated;

-- لیستی سەرپەرشتیار (٦٠ی کۆتایی، چالاکەکان سەرەتا)
create or replace function public.announcements_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not public.is_admin() then '[]'::jsonb else coalesce((
    select jsonb_agg(to_jsonb(x) - 'live' order by x.live desc, x.created_at desc)
      from (select a.id, a.body, a.kind, a.teams, a.people, a.active, a.ends_at, a.pushed_at, a.created_by_name, a.created_at,
                   (select jsonb_agg(w.name order by w.name) from public.workers w where w.id = any (a.people)) as names,
                   (a.active and (a.ends_at is null or a.ends_at > now())) as live
              from public.announcements a
             order by (a.active and (a.ends_at is null or a.ends_at > now())) desc, a.created_at desc
             limit 60) x), '[]'::jsonb) end;
$$;
revoke all on function public.announcements_list() from public, anon;
grant execute on function public.announcements_list() to authenticated;

-- نووسین یان گۆڕین.
-- p_hours: ماوە لە ئێستاوە؛ null = بێ کۆتایی؛ -1 = وەک خۆی بمێنێتەوە (تەنها بۆ گۆڕین)
-- p_push:  ئێستا وەک ئاگادارکردنەوە بۆ مۆبایلەکانیان بنێردرێت
-- → {status: ok|forbidden|invalid|not_found, id, pushed}
create or replace function public.save_announcement(
  p_id bigint, p_body text, p_kind text, p_teams text[], p_hours int, p_active boolean default true, p_push boolean default false,
  p_people bigint[] default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_body  text := regexp_replace(btrim(coalesce(p_body, '')), '\s+', ' ', 'g');
  v_teams text[] := case when p_teams is null or cardinality(p_teams) = 0 then null else p_teams end;
  v_people bigint[] := (select array_agg(distinct x) from unnest(p_people) x);  -- لیستی بەتاڵ = null
  v_row   public.announcements;
  v_n     int := 0;
begin
  if not public.is_admin() then return jsonb_build_object('status', 'forbidden'); end if;
  if char_length(v_body) not between 1 and 300 or p_kind is null or p_kind not in ('urgent', 'pay', 'info')
     or (p_hours is not null and p_hours <> -1 and p_hours not between 1 and 24 * 90)
     or (p_id is null and p_hours = -1)
     -- «کەسانی دیاریکراو» بە لیستێکی بەتاڵ هەرگیز نابێتە «هەموو کارمەندان»
     or (p_people is not null and (v_people is null or v_teams is not null or cardinality(v_people) > 1000))
     or exists (select 1 from unnest(v_people) t(k) where not exists (select 1 from public.workers x where x.id = t.k))
     or exists (select 1 from unnest(v_teams) t(k) where not exists (select 1 from public.teams x where x.key = t.k)) then
    return jsonb_build_object('status', 'invalid');
  end if;
  if p_id is null then
    insert into public.announcements (body, kind, teams, people, active, ends_at, created_by, created_by_name)
    values (v_body, p_kind, v_teams, v_people, coalesce(p_active, true), now() + make_interval(hours => p_hours), auth.uid(), public.my_name())
    returning * into v_row;
  else
    update public.announcements a
       set body = v_body, kind = p_kind, teams = v_teams, people = v_people, active = coalesce(p_active, true),
           ends_at = case when p_hours = -1 then a.ends_at else now() + make_interval(hours => p_hours) end,
           updated_at = now()
     where a.id = p_id
    returning * into v_row;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
  end if;

  if coalesce(p_push, false) and v_row.active and (v_row.ends_at is null or v_row.ends_at > now()) then
    update public.announcements set pushes = pushes + 1, pushed_at = now() where id = v_row.id returning * into v_row;
    insert into public.push_outbox (user_id, key, title, body)
    select u.id, 'ann-' || v_row.id || '-' || v_row.pushes,
           case v_row.kind when 'urgent' then '🔴 بەپەلە' when 'pay' then '💰 مووچە' else '📢 ئاگاداری' end, v_row.body
      from public.announce_people(v_row.teams, v_row.people) u(id)
     where exists (select 1 from public.push_tokens t where t.user_id = u.id)
    on conflict (user_id, key) do nothing;
    get diagnostics v_n = row_count;
  end if;

  insert into public.audit_log (actor, actor_name, tbl, action, summary, new_row)
  values (auth.uid(), public.my_name(), 'announcements', case when p_id is null then 'insert' else 'update' end,
          (case when p_id is null then 'ئاگاداری نووسرا: ' else 'ئاگاداری گۆڕدرا: ' end) || left(v_body, 120)
            || case when v_people is null then '' else ' (بۆ ' || cardinality(v_people) || ' کەس)' end, to_jsonb(v_row));
  return jsonb_build_object('status', 'ok', 'id', v_row.id, 'pushed', v_n);
end;
$$;
revoke all on function public.save_announcement(bigint, text, text, text[], int, boolean, boolean, bigint[]) from public, anon;
grant execute on function public.save_announcement(bigint, text, text, text[], int, boolean, boolean, bigint[]) to authenticated;

create or replace function public.announcement_active(p_id bigint, p_on boolean)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then return 'forbidden'; end if;
  -- کۆتایی هاتوو هەڵناکرێتەوە: دەبێت ماوەیەکی نوێی بۆ دابنرێت
  if p_on and exists (select 1 from public.announcements a where a.id = p_id and a.ends_at <= now()) then return 'ended'; end if;
  update public.announcements set active = coalesce(p_on, false), updated_at = now() where id = p_id;
  return case when found then 'ok' else 'not_found' end;
end;
$$;
revoke all on function public.announcement_active(bigint, boolean) from public, anon;
grant execute on function public.announcement_active(bigint, boolean) to authenticated;

create or replace function public.announcement_delete(p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare v_body text;
begin
  if not public.is_admin() then return 'forbidden'; end if;
  delete from public.announcements where id = p_id returning body into v_body;
  if not found then return 'not_found'; end if;
  -- ئەوەی هێشتا نەنێردراوە، ناچێتە سەر مۆبایل
  delete from public.push_outbox where sent_at is null and key like 'ann-' || p_id || '-%';
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), public.my_name(), 'announcements', 'delete', 'ئاگاداری سڕایەوە: ' || left(v_body, 120));
  return 'ok';
end;
$$;
revoke all on function public.announcement_delete(bigint) from public, anon;
grant execute on function public.announcement_delete(bigint) to authenticated;

-- 👥 هەڵبژاردنی کەسەکان: هەموو کارمەندی چالاک لەگەڵ ژمارەی غیاب و وەستان لە [p_days] ڕۆژی ڕابردوودا.
-- غیاب: هەمان ژماردنی ڕاپۆرت (مۆڵەت، هەینی و ڕۆژی بێ لیست ناژمێردرێن).
-- وەستان: ئەو جارانەی مۆبایل لە کاتی کاردا ماوەیەکی زۆر لە یەک شوێن وەستاوە.
create or replace function public.announcement_staff(p_days int default 30)
returns jsonb language sql stable security definer set search_path = public as $$
  with d as (select public.iraq_now()::date - least(greatest(coalesce(p_days, 30), 1), 90) as f, public.iraq_now()::date as t),
  ab as materialized (
    select c.worker_id, count(distinct c.work_date)::int as n
      from d, public.attendance_counted(d.f, d.t) c
     where not c.present and not c.nodata and not c.excused
     group by 1
  ),
  st as materialized (
    select p.worker_id, count(*)::int as n, coalesce(sum(p.still_minutes), 0)::int as m
      from public.presence_checks p, d
     where p.reason = 'stationary' and (p.requested_at at time zone 'Asia/Baghdad')::date between d.f and d.t
     group by 1
  )
  select case when not public.is_admin() then '[]'::jsonb else coalesce((
    select jsonb_agg(jsonb_build_object(
             'id', w.id, 'name', w.name, 'job', w.job, 'team', w.team,
             'absent', coalesce(ab.n, 0), 'still', coalesce(st.n, 0), 'still_min', coalesce(st.m, 0),
             'account', exists (select 1 from public.profiles p where p.worker_id = w.id and p.role in ('worker', 'supervisor')),
             'phone', exists (select 1 from public.profiles p join public.push_tokens k on k.user_id = p.id
                               where p.worker_id = w.id and p.role in ('worker', 'supervisor'))) order by w.name)
      from public.workers w
      left join ab on ab.worker_id = w.id
      left join st on st.worker_id = w.id
     where w.active), '[]'::jsonb) end;
$$;
revoke all on function public.announcement_staff(int) from public, anon;
grant execute on function public.announcement_staff(int) to authenticated;
