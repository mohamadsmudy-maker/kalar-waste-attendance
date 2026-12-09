-- 🏖 جۆری «مۆڵەتی ساڵانە» لابرا (لە کەلار شتی وا نییە): نەخۆشی، کاری تایبەت، هی تر.
update public.leaves set kind = 'other' where kind = 'annual';
alter table public.leaves drop constraint if exists leaves_kind_check;
alter table public.leaves add constraint leaves_kind_check check (kind in ('sick', 'personal', 'other'));

create or replace function public.request_leave(
  p_worker bigint, p_from date, p_to date, p_kind text, p_note text default null, p_shift text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  v_worker bigint := coalesce(p_worker, public.my_staff_id());
  v_team   text;
  v_admin  boolean := public.is_admin();
begin
  if v_worker is null then
    return 'forbidden';
  end if;
  select team into v_team from public.workers where id = v_worker;
  if not found then
    return 'invalid';
  end if;
  -- کرێکار: تەنها بۆ خۆی؛ چاودێر/ئەدمین: بۆ تیمەکەی
  if not (v_worker = public.my_staff_id() or public.can_team(v_team)) then
    return 'forbidden';
  end if;
  if not v_admin and v_worker = public.my_worker_id() and not public.feature_on('leave_requests') then
    return 'disabled';
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_to - p_from > 90
     or p_kind not in ('sick', 'personal', 'other')
     or (p_shift is not null and not exists (select 1 from public.shifts where key = p_shift))
     or (not v_admin and p_from < public.iraq_now()::date - 7) then
    return 'invalid';
  end if;
  if exists (select 1 from public.leaves l
              where l.worker_id = v_worker and l.status in ('pending', 'approved')
                and l.from_date <= p_to and l.to_date >= p_from
                and (l.shift is null or p_shift is null or l.shift = p_shift)) then
    return 'overlap';
  end if;
  insert into public.leaves (worker_id, from_date, to_date, shift, kind, note, status,
                             requested_by, requested_by_name, reviewed_by, reviewed_at)
  values (v_worker, p_from, p_to, p_shift, p_kind, nullif(btrim(coalesce(p_note, '')), ''),
          case when v_admin then 'approved' else 'pending' end,
          auth.uid(), public.my_name(),
          case when v_admin then public.my_name() end, case when v_admin then now() end);
  return 'ok';
end;
$$;
