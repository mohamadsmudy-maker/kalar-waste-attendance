-- 📢 چاودێریش ئاگاداری دەنووسێت: تەنها بۆ تیمەکانی خۆی، و سەرپەرشتیار ئاگادار دەکرێتەوە.
--
-- چاودێر: هەڵبژاردنی «هەموو کارمەندان» یان کەسانی دیاریکراو نییە؛ تەنها ئاگادارییەکانی خۆی دەبینێت و دەیانگۆڕێت.
-- سەرپەرشتیار: هەموو دەبینێت، دەتوانێت هی هەر کەسێک بگۆڕێت یان بیکوژێنێتەوە، و لیستەکە بەپێی نووسەر پاڵاوتن دەکات.

alter table public.announcements add column if not exists by_role text not null default 'admin'
  check (by_role in ('admin', 'supervisor'));

-- چاودێرێک کە دەتوانێت بۆ هەموو ئەو تیمانە بنووسێت
create or replace function public.announce_as_supervisor(p_teams text[])
returns boolean language sql stable security definer set search_path = public as $$
  select not public.is_admin()
     and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'supervisor')
     and p_teams is not null and cardinality(p_teams) > 0
     and not exists (select 1 from unnest(p_teams) t(k) where not public.can_team(k));
$$;
revoke all on function public.announce_as_supervisor(text[]) from public, anon, authenticated;

-- دەتوانێت ئەم ئاگادارییە بگۆڕێت / بیکوژێنێتەوە / بیسڕێتەوە؟
create or replace function public.can_edit_announcement(p_id bigint)
returns boolean language sql stable security definer set search_path = public as $$
  select public.is_admin()
      or exists (select 1 from public.announcements a
                  where a.id = p_id and a.created_by = auth.uid() and a.by_role = 'supervisor'
                    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'supervisor'));
$$;
revoke all on function public.can_edit_announcement(bigint) from public, anon, authenticated;

create or replace function public.announcement_reach(p_teams text[], p_people bigint[] default null)
returns jsonb language sql stable security definer set search_path = public as $$
  select case when not (public.is_admin() or (p_people is null and public.announce_as_supervisor(p_teams))) then null else (
    select jsonb_build_object('people', count(*),
                              'phones', count(*) filter (where exists (select 1 from public.push_tokens t where t.user_id = u.id)))
      from public.announce_people(p_teams, p_people) u(id)) end;
$$;

-- سەرپەرشتیار: هەمووی • چاودێر: تەنها هی خۆی
create or replace function public.announcements_list()
returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce((
    select jsonb_agg(to_jsonb(x) - 'live' order by x.live desc, x.created_at desc)
      from (select a.id, a.body, a.kind, a.teams, a.people, a.active, a.ends_at, a.pushed_at, a.created_by_name, a.created_at,
                   a.by_role, a.created_by = auth.uid() as mine,
                   (select jsonb_agg(w.name order by w.name) from public.workers w where w.id = any (a.people)) as names,
                   (a.active and (a.ends_at is null or a.ends_at > now())) as live
              from public.announcements a
             where public.is_admin()
                or (a.created_by = auth.uid() and a.by_role = 'supervisor'
                    and exists (select 1 from public.profiles p where p.id = auth.uid() and p.role = 'supervisor'))
             order by (a.active and (a.ends_at is null or a.ends_at > now())) desc, a.created_at desc
             limit 100) x), '[]'::jsonb);
$$;

create or replace function public.save_announcement(
  p_id bigint, p_body text, p_kind text, p_teams text[], p_hours int, p_active boolean default true, p_push boolean default false,
  p_people bigint[] default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_body  text := regexp_replace(btrim(coalesce(p_body, '')), '\s+', ' ', 'g');
  v_teams text[] := case when p_teams is null or cardinality(p_teams) = 0 then null else p_teams end;
  v_people bigint[] := (select array_agg(distinct x) from unnest(p_people) x);  -- لیستی بەتاڵ = null
  v_admin boolean := public.is_admin();
  v_row   public.announcements;
  v_n     int := 0;
begin
  -- چاودێر: تەنها بۆ تیمەکانی خۆی، و تەنها ئاگادارییەکانی خۆی دەگۆڕێت
  if not v_admin and not (p_people is null and public.announce_as_supervisor(v_teams)
                          and (p_id is null or public.can_edit_announcement(p_id))) then
    return jsonb_build_object('status', 'forbidden');
  end if;
  if char_length(v_body) not between 1 and 300 or p_kind is null or p_kind not in ('urgent', 'info')
     or (p_hours is not null and p_hours <> -1 and p_hours not between 1 and 24 * 90)
     or (p_id is null and p_hours = -1)
     -- «کەسانی دیاریکراو» بە لیستێکی بەتاڵ هەرگیز نابێتە «هەموو کارمەندان»
     or (p_people is not null and (v_people is null or v_teams is not null or cardinality(v_people) > 1000))
     or exists (select 1 from unnest(v_people) t(k) where not exists (select 1 from public.workers x where x.id = t.k))
     or exists (select 1 from unnest(v_teams) t(k) where not exists (select 1 from public.teams x where x.key = t.k)) then
    return jsonb_build_object('status', 'invalid');
  end if;
  if p_id is null then
    insert into public.announcements (body, kind, teams, people, active, ends_at, created_by, created_by_name, by_role)
    values (v_body, p_kind, v_teams, v_people, coalesce(p_active, true), now() + make_interval(hours => p_hours), auth.uid(),
            public.my_name(), case when v_admin then 'admin' else 'supervisor' end)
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
           case v_row.kind when 'urgent' then '🔴 ئاگاداری' else '🟢 ئاگاداری' end, v_row.body
      from public.announce_people(v_row.teams, v_row.people) u(id)
     where exists (select 1 from public.push_tokens t where t.user_id = u.id)
    on conflict (user_id, key) do nothing;
    get diagnostics v_n = row_count;
  end if;

  -- 🔔 چاودێرێک ئاگادارییەکی نووسی: هەموو سەرپەرشتیارێک دەزانێت
  if not v_admin and p_id is null then
    insert into public.push_outbox (user_id, key, title, body)
    select p.id, 'ann-sup-' || v_row.id, '📢 ' || coalesce(v_row.created_by_name, 'چاودێر') || ' ئاگادارییەکی بڵاو کردەوە',
           v_row.body || ' • ' ||
           (select string_agg(t.name, '، ' order by t.name) from public.teams t where t.key = any (v_row.teams))
      from public.profiles p
     where p.role = 'admin' and exists (select 1 from public.push_tokens t where t.user_id = p.id)
    on conflict (user_id, key) do nothing;
  end if;

  insert into public.audit_log (actor, actor_name, tbl, action, summary, new_row)
  values (auth.uid(), public.my_name(), 'announcements', case when p_id is null then 'insert' else 'update' end,
          (case when p_id is null then 'ئاگاداری نووسرا: ' else 'ئاگاداری گۆڕدرا: ' end) || left(v_body, 120)
            || case when v_people is null then '' else ' (بۆ ' || cardinality(v_people) || ' کەس)' end, to_jsonb(v_row));
  return jsonb_build_object('status', 'ok', 'id', v_row.id, 'pushed', v_n);
end;
$$;

create or replace function public.announcement_active(p_id bigint, p_on boolean)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.can_edit_announcement(p_id) then return 'forbidden'; end if;
  -- کۆتایی هاتوو هەڵناکرێتەوە: دەبێت ماوەیەکی نوێی بۆ دابنرێت
  if p_on and exists (select 1 from public.announcements a where a.id = p_id and a.ends_at <= now()) then return 'ended'; end if;
  update public.announcements set active = coalesce(p_on, false), updated_at = now() where id = p_id;
  return case when found then 'ok' else 'not_found' end;
end;
$$;

create or replace function public.announcement_delete(p_id bigint)
returns text language plpgsql security definer set search_path = public as $$
declare v_body text;
begin
  if not public.can_edit_announcement(p_id) then return 'forbidden'; end if;
  delete from public.announcements where id = p_id returning body into v_body;
  if not found then return 'not_found'; end if;
  -- ئەوەی هێشتا نەنێردراوە، ناچێتە سەر مۆبایل
  delete from public.push_outbox where sent_at is null and key like 'ann-' || p_id || '-%';
  insert into public.audit_log (actor, actor_name, tbl, action, summary)
  values (auth.uid(), public.my_name(), 'announcements', 'delete', 'ئاگاداری سڕایەوە: ' || left(v_body, 120));
  return 'ok';
end;
$$;
