-- 📦 QR ـی «بۆ لایەنی تر» هەتاهەتاییە: هەمان لایەن هەمیشە هەمان QR ـی هەیە.
-- پێشتر دوای ٣٠ ڕۆژ بەسەردەچوو و QR ـی نوێ دروست دەبوو، و لە سەرژمێری مەخزەندا یەک لایەن
-- بە چەند ژمارەیەکی جیا دەردەکەوت. سویچی pickup_qr هێشتا دەتوانێت هەموویان بوەستێنێت.

create or replace function public.pickup_ticket(p_party text)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  v_party text := regexp_replace(btrim(coalesce(p_party, '')), '\s+', ' ', 'g');
  v_staff bigint := public.my_own_staff_id();
  r public.pickup_tickets;
begin
  if not public.is_admin() then
    return jsonb_build_object('status', 'forbidden');
  end if;
  if not public.feature_on('pickup_qr') then
    return jsonb_build_object('status', 'off');
  end if;
  if v_staff is null then
    return jsonb_build_object('status', 'no_staff');
  end if;
  if length(v_party) not between 2 and 120 then
    return jsonb_build_object('status', 'invalid');
  end if;
  select * into r from public.pickup_tickets t
   where t.worker_id = v_staff and lower(t.party) = lower(v_party)
   order by t.created_at desc limit 1;
  if not found then
    insert into public.pickup_tickets (worker_id, party) values (v_staff, v_party) returning * into r;
  end if;
  return jsonb_build_object('status', 'ok', 'id', r.id, 'party', r.party, 'at', r.created_at);
end;
$$;

create or replace function public.store_lookup(p_code text)
returns jsonb
language plpgsql stable security definer
set search_path = public
as $$
declare c text := upper(btrim(coalesce(p_code, ''))); n bigint; r record;
begin
  if not public.is_store_keeper() then return jsonb_build_object('status', 'forbidden'); end if;
  if c ~ '^KW[:\-]0*[0-9]{1,12}$' then
    n := public.badge_worker(substring(c from '[0-9]+$')::bigint);
    select w.id, w.name, w.job, w.title, w.team, w.active, w.photo into r from workers w where w.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.id, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team);
  -- 📦 «بۆ لایەنی تر»: QR ـی سەرپەرشتیار بە ناوی ئەو لایەنەی کەرەستەکەی بۆ دەبات
  elsif c ~ '^KP[:\-]0*[0-9]{1,12}$' then
    select t.id, t.party, t.created_at, w.id wid, w.name, w.job, w.title, w.team, w.active into r
      from pickup_tickets t join workers w on w.id = t.worker_id
     where t.id = substring(c from '[0-9]+$')::bigint;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    if not public.feature_on('pickup_qr') then return jsonb_build_object('status', 'off'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'worker',
                              'id', r.wid, 'name', r.name, 'job', r.job, 'title', r.title, 'team', r.team,
                              'for', r.party, 'ticket', r.id);
  elsif c ~ '^KV[:\-]0*[0-9]{1,12}$' then
    n := substring(c from '[0-9]+$')::bigint;
    select v.id, v.name, v.plate, v.active into r from vehicles v where v.id = n;
    if not found then return jsonb_build_object('status', 'not_found'); end if;
    return jsonb_build_object('status', case when r.active then 'ok' else 'inactive' end, 'type', 'vehicle',
                              'id', r.id, 'name', r.name, 'plate', r.plate,
                              'driver', (select w.name from workers w where w.id = public.receipt_vehicle_driver(r.id)));
  end if;
  return jsonb_build_object('status', 'unknown');
end;
$$;
