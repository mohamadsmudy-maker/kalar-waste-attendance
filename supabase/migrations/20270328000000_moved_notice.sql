-- 🔁 تیمێک (بۆ نموونە کابیسە) کرێکارێکی تیمێکی تر (سەر جادە) دەبات بۆ ئەو ڕۆژە:
--   1) چاودێری تیمەکەی خۆی یەکسەر ئاگادار دەکرێتەوە (شریتی ئەپ + Push)، و ئەگەر گەڕێندرایەوەش
--   2) ئەگەر لیستی سەر جادە پێشتر نێردرابێت، ڕیزی کرێکارەکە یەکسەر دەچێتە لیستی کابیسە،
--      و ژمارەکانی هەردوو لیستەکە ڕاست دەبنەوە (پێشتر تا ناردنی کابیسە هەر لە سەر جادە دەژمێردرا)
--   3) لیستی هەڵبژاردن: ئەوانەی لە لیستە نێردراوەکەی تیمی خۆیاندا ئامادە/ئامادەنەبوون دیارن

insert into public.notice_settings (type) values ('moved') on conflict (type) do nothing;

-- ڕیزی ئامادەبوونی کرێکارەکە دەچێتە لیستی ئەو تیمەی ئەو ڕۆژە لێیەتی (ئامادە/ئامادەنەبوو وەک خۆی دەمێنێتەوە)
create or replace function public._move_attendance(p_worker bigint, p_shift text, p_date date)
returns void
language plpgsql security definer set search_path = public
as $$
declare r record;
begin
  for r in
    select a.shift, a.team as old_team, public.effective_team(a.worker_id, a.shift, a.work_date) as new_team
      from public.attendance a
      join public.workers w on w.id = a.worker_id and w.job in ('worker', 'driver')
     where a.worker_id = p_worker and a.work_date = p_date and (p_shift is null or a.shift = p_shift)
  loop
    continue when r.new_team is null or r.new_team = r.old_team;
    update public.attendance a set team = r.new_team
     where a.worker_id = p_worker and a.shift = r.shift and a.work_date = p_date;
    -- قۆناغی ٢: total_count تەنها ئەوانەن کە چاودێر دەیاننێرێت، بۆیە لێرە دەستکاری ناکرێت
    update public.submissions s
       set total_count = greatest(0, s.total_count + case when public.phase2(s.team) then 0 when s.team = r.new_team then 1 else -1 end),
           absent_count = (select count(*) from public.attendance a
                            where a.team = s.team and a.shift = s.shift and a.work_date = s.work_date and not a.present)
     where s.team in (r.old_team, r.new_team) and s.shift = r.shift and s.work_date = p_date;
  end loop;
end;
$$;
revoke all on function public._move_attendance(bigint, text, date) from public, anon, authenticated;

-- 🔔 بۆ چاودێرانی تیمی خۆی (جگە لەو کەسەی خۆی کارەکەی کردووە): چوو بۆ [p_to]، یان گەڕایەوە ([p_back])
create or replace function public._tell_moved(p_worker bigint, p_from text, p_to text, p_date date, p_shift text,
                                              p_replaces bigint, p_back boolean)
returns void
language plpgsql security definer set search_path = public
as $$
declare
  v_today  date := public.iraq_now()::date;
  v_key    text := p_worker || '-' || p_date || '-' || coalesce(p_shift, 'all');
  v_body   text;
  v_when   text;
  v_told   boolean;   -- پێشتر پێی وترابوو کە چووە
  v_unsent boolean;   -- …بەڵام هێشتا نەگەیشتووەتە مۆبایلەکەی
  u        record;
begin
  if p_date < v_today - 1 then return; end if;   -- ڕۆژێکی کۆن دواتر ڕاست دەکرێتەوە: بێدەنگ
  v_when := case p_date when v_today then 'ئەمڕۆ' when v_today + 1 then 'سبەینێ' else public.notice_day(p_date) end
            || coalesce(' (' || (select s.name from public.shifts s where s.key = p_shift) || ')', '');
  select '«' || w.name || '» ' ||
         case when p_back then
                'گەڕایەوە بۆ لیستەکەت: ' || v_when || ' چیتر لە «' || t.name || '» نییە.'
                || case when public.list_sent(p_from, p_shift, p_date)
                         and not exists (select 1 from public.attendance a
                                          where a.worker_id = p_worker and a.work_date = p_date and (p_shift is null or a.shift = p_shift))
                        then ' لیستەکەت پێش ئەوە نێردراوە و ناوی ئەوی تێدا نییە؛ بە ئیدارە بڵێ.' else '' end
              else
                v_when || ' چوو بۆ «' || t.name || '»'
                || coalesce(' لە شوێنی ' || (select r.name from public.workers r where r.id = p_replaces), '')
                || coalesce('، لەلایەن ' || public.my_name(), '') || '. '
                || case when public.list_sent(p_from, p_shift, p_date)
                        then 'لیستەکەت نێردراوە؛ ناوی ئەو خۆکار چووە لیستی ئەوان.'
                        else 'لە لیستی تۆدا هەژمار ناکرێت.' end
         end
    into v_body
    from public.workers w join public.teams t on t.key = p_to
   where w.id = p_worker;

  for u in
    select st.user_id as id
      from public.supervisor_teams st
      join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
     where st.team = p_from
       -- چاودێری ئەو شەفتە؛ ئەگەر شەفتی بۆ دیاری نەکرابێت، هەموو چاودێرانی تیمەکە (وەک list_late)
       and (p_shift is null or p.worker_id is null
            or not exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id)
            or exists (select 1 from public.worker_shifts ws where ws.worker_id = p.worker_id and ws.shift = p_shift))
  loop
    -- ئاگادارییە کۆنەکەی هەمان کەس و ڕۆژ چیتر ڕاست نییە
    delete from public.staff_notices n where n.user_id = u.id and n.key in ('moved-' || v_key, 'back-' || v_key);
    v_told := found;
    v_unsent := null;
    delete from public.push_outbox o where o.user_id = u.id and o.key = 'nt-moved-' || v_key returning o.sent_at is null into v_unsent;
    delete from public.push_outbox o where o.user_id = u.id and o.key = 'nt-back-' || v_key;
    continue when u.id is not distinct from auth.uid();
    -- بە هەڵە برا و یەکسەر گەڕێندرایەوە، پێش ئەوەی هیچ بگاتە مۆبایلەکەی: هیچ ناوترێت
    continue when p_back and (not v_told or coalesce(v_unsent, false));
    perform public.notify_user(u.id, 'moved', case when p_back then 'back-' else 'moved-' end || v_key, v_body, false, 24);
  end loop;
exception when others then   -- هەڵەی ئاگاداری نابێت گواستنەوەکە بوەستێنێت
  raise warning 'notice moved: %', sqlerrm;
end;
$$;
revoke all on function public._tell_moved(bigint, text, text, date, text, bigint, boolean) from public, anon, authenticated;

-- هەمان قوفڵی submit_attendance: گواستنەوە و ناردنی لیستێک لە هەمان چرکەدا تێکەڵ نابن
create or replace function public._lock_lists(p_teams text[], p_shift text, p_date date)
returns void
language plpgsql security definer set search_path = public
as $$
declare k bigint;
begin
  for k in
    select distinct hashtextextended('submit/' || t.team || '/' || s.key || '/' || p_date, 0)
      from unnest(p_teams) t(team) cross join public.shifts s
     where t.team is not null and (p_shift is null or s.key = p_shift)
     order by 1
  loop
    perform pg_advisory_xact_lock(k);
  end loop;
end;
$$;
revoke all on function public._lock_lists(text[], text, date) from public, anon, authenticated;

create or replace function public.assign_worker(
  p_worker bigint, p_to_team text, p_date date, p_shift text default null,
  p_replaces bigint default null, p_note text default null, p_at timestamptz default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_team text;
  v_day  date := (public.action_time(p_at) at time zone 'Asia/Baghdad')::date;
  v_same boolean;   -- هەمان گواستنەوە پێشتر گەیشتووە (وەڵامەکەی ون بووبوو): دووبارە ئاگاداری ناچێت
begin
  -- تیمی خۆی لەم شەفتەدا (شەفتی بەیانی و ئێوارە لەوانەیە دوو تیم بن)
  select public.shift_team(w.id, p_shift) into v_team from public.workers w where w.id = p_worker and w.active;
  if not found or p_to_team = 'supervisors' or not exists (select 1 from public.teams where key = p_to_team)
     or (p_shift is not null and not exists (select 1 from public.shifts where key = p_shift)) then
    return 'invalid';
  end if;
  if v_team = p_to_team then
    return 'same_team';
  end if;
  if not (public.is_admin() or public.can_team(v_team) or public.can_team(p_to_team)) then
    return 'forbidden';
  end if;
  -- چاودێر: تەنها ئەمڕۆ و سبەی
  if not public.is_admin() and (v_day is null or p_date < v_day or p_date > v_day + 1) then
    return 'invalid';
  end if;
  perform public._lock_lists(array[v_team, p_to_team], p_shift, p_date);
  -- 🔒 لیستی تیمە نوێیەکە نێردراوە: چاودێر چیتر ناتوانێت کەس بهێنێت یان بینێرێت.
  -- (ئەگەر تەنها لیستی تیمی خۆی نێردرابێت، چاودێری تیمە نوێیەکە هەر دەتوانێت بیبات)
  if not public.is_admin()
     and (public.list_sent(p_to_team, p_shift, p_date)
          or (not public.can_team(p_to_team) and public.list_sent(v_team, p_shift, p_date))) then
    return 'sent';
  end if;
  if public.on_leave(p_worker, p_shift, p_date) then
    return 'on_leave';
  end if;
  v_same := exists (select 1 from public.assignments g
                     where g.worker_id = p_worker and g.work_date = p_date and g.shift is not distinct from p_shift
                       and g.to_team = p_to_team and g.replaces_worker is not distinct from p_replaces);
  delete from public.assignments
   where worker_id = p_worker and work_date = p_date
     and (shift is null or p_shift is null or shift = p_shift);
  insert into public.assignments (worker_id, from_team, to_team, work_date, shift, replaces_worker, note,
                                  created_by, created_by_name)
  values (p_worker, v_team, p_to_team, p_date, p_shift, p_replaces, nullif(btrim(coalesce(p_note, '')), ''),
          auth.uid(), public.my_name());
  perform public._move_attendance(p_worker, p_shift, p_date);
  if not v_same then
    perform public._tell_moved(p_worker, v_team, p_to_team, p_date, p_shift, p_replaces, false);
  end if;
  return 'ok';
end;
$$;
revoke all on function public.assign_worker(bigint, text, date, text, bigint, text, timestamptz) from public, anon;
grant execute on function public.assign_worker(bigint, text, date, text, bigint, text, timestamptz) to authenticated;

create or replace function public.cancel_assignment(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  g public.assignments;
begin
  select * into g from public.assignments a
   where a.id = p_id and (public.is_admin() or public.can_team(a.from_team) or public.can_team(a.to_team));
  if not found then return 'forbidden'; end if;
  perform public._lock_lists(array[g.from_team, g.to_team], g.shift, g.work_date);
  -- 🔒 لیستەکە نێردراوە
  if not public.is_admin()
     and (public.list_sent(g.to_team, g.shift, g.work_date)
          or (not public.can_team(g.to_team) and public.list_sent(g.from_team, g.shift, g.work_date))) then
    return 'sent';
  end if;
  delete from public.assignments a where a.id = p_id;
  if not found then return 'forbidden'; end if;
  perform public._move_attendance(g.worker_id, g.shift, g.work_date);
  perform public._tell_moved(g.worker_id, g.from_team, g.to_team, g.work_date, g.shift, null, true);
  return 'ok';
end;
$$;
revoke all on function public.cancel_assignment(bigint) from public, anon;
grant execute on function public.cancel_assignment(bigint) to authenticated;

-- [marked]: لە لیستە نێردراوەکەی تیمی خۆیدا (true ئامادە، false ئامادەنەبوو، null هێشتا نەنێردراوە)
drop function if exists public.available_workers(text, text, date);   -- ستوونێکی نوێ لە وەڵامەکەدا
create or replace function public.available_workers(p_to_team text, p_shift text, p_date date default null)
returns table (worker_id bigint, name text, team text, has_phone boolean, started_at timestamptz, team_name text, marked boolean)
language sql stable security definer
set search_path = public
as $$
  select w.id, w.name, coalesce(ws.team, w.team), w.has_phone,
         (select min(d.started_at) from public.duty_sessions d
           where d.worker_id = w.id and d.work_date = coalesce(p_date, public.iraq_now()::date)),
         (select t.name from public.teams t where t.key = coalesce(ws.team, w.team)),
         (select a.present from public.attendance a
           where a.worker_id = w.id and a.shift = p_shift and a.work_date = coalesce(p_date, public.iraq_now()::date))
    from public.workers w
    join public.worker_shifts ws on ws.worker_id = w.id and ws.shift = p_shift
   where w.active and w.job in ('worker', 'driver')
     and coalesce(ws.team, w.team) <> p_to_team
     -- سەر جادە بۆ هەموو تیمەکان؛ ناوبازاڕ هەرگیز
     and case when p_to_team = 'street' then coalesce(ws.team, w.team) <> 'market'
              else coalesce(ws.team, w.team) = 'street' end
     and (public.is_admin() or public.can_team(p_to_team))
     and not public.on_leave(w.id, p_shift, coalesce(p_date, public.iraq_now()::date))
     and public.effective_team(w.id, p_shift, coalesce(p_date, public.iraq_now()::date)) = coalesce(ws.team, w.team)
   order by 3, w.name;
$$;
revoke all on function public.available_workers(text, text, date) from public, anon;
grant execute on function public.available_workers(text, text, date) to authenticated;
