-- 20270315000000_leave_fines_purge.sql
--
-- 📝 یاسا نوێکانی سەرپەرشتیار (٢٩/١٢/٢٠٢٦):
--   ١. 🗑 سڕینەوەی مانگە کۆنەکان: سەرپەرشتیار مانگێکی داخراو (کۆنتر لە ٣ مانگ) دەسڕێتەوە، تەنها دوای یەدەگێکی
--      تەواو لە ٢٤ کاتژمێری ڕابردوودا. مووچەی داخراوی ئەو مانگە (closed_months) و دانی مووچە دەمێننەوە.
--   ٢. 🏖 مۆڵەت بە ڕێگەی چاودێر: کرێکار ← چاودێری تیمەکەی (waiting) ← سەرپەرشتیار (pending) ← پەسەندکراو.
--      مۆڵەتی پەسەندکراو بە هاتوو هەژمار دەکرێت (پێشتریش وابوو: لە مووچە نابڕدرێت).
--      هەر کەسێک لە مانگێکدا ٢ داواکاری مۆڵەتی هەیە. زیاتر لەوە (extra) تەنها سەرپەرشتیار پەسەندی دەکات و
--      دەبێت هۆکارەکە بنووسێت؛ ناو و هۆکارەکەی لەسەر مۆڵەتەکە دەمێنێت. کرێکار دەبێت هۆکاری مۆڵەت بنووسێت.
--   ٣. 💸 غەرامەی غیاب: کەسێک لە مانگێکدا زیاتر لە ٣ ڕۆژ نەهات، بۆ هەر ڕۆژێکی دوای ٣ ـەم، جگە لە ڕۆژانەکە،
--      ٥٬٠٠٠ دینار غەرامە دەکرێت. وەک لێبڕینێکی «سیستەم» (adjustments.auto = 'absence') دەنووسرێت و هەر کاتێک
--      ئامادەبوون یان مۆڵەت گۆڕا دووبارە دەژمێردرێتەوە. ئەگەر سەرپەرشتیار یەکێکیان بسڕێتەوە، بۆ ئەو ڕۆژە
--      دەبەخشرێت (absence_fine_waivers) و دووبارە نانووسرێتەوە. لە ١/١/٢٠٢٧ـەوە دەست پێ دەکات.

-- ── ٠. سویچەکان ──────────────────────────────────────────────────────
-- ⚡ plpgsql: پلانەکەیان لە پەیوەندییەکەدا دەمێنێتەوە (بۆ هەر کەسێکی لیستێک چەند جارێک بانگ دەکرێن)
create or replace function public.features()
returns jsonb
language plpgsql stable security definer set search_path = public
as $$
begin
  return jsonb_build_object(
           'self_attendance',        false,
           'pay_by_days',            true,
           'location_tracking',      true,
           'location_interval',      20,
           'checkin_selfie',         true,
           'random_checks',          true,
           'random_checks_count',    2,
           'random_check_window',    10,
           'absence_deadline',       true,
           'together_alerts',        true,
           'mismatch_alerts',        true,
           'supervisor_requests',    true,
           'supervisor_adjustments', true,
           'supervisor_map',         true,
           'worker_sees_money',      true,
           'worker_sees_fines',      true,
           'signup',                 true,
           'device_lock',            true,
           'leave_requests',         true,
           'leave_password',         true,
           'face_reference',         true,
           'liveness',               true,
           'rest_day_overtime',      false,
           'block_mock_location',    true,
           'stationary_check',       true,
           'stationary_minutes',     20,
           'detailed_tracking',      true,
           'detailed_seconds',       45,
           'track_keep_days',        30,
           'stop_radius',            15,
           'supervisor_tracking',    true,
           'face_match',             true,
           'face_match_min',         50,
           'phone_auto_attendance',  false,
           'late_minutes',           30,
           'late_is_absent',         true,
           'outage_guard',           true,
           'outage_percent',         50,
           'new_phone_wait',         true,
           'auto_end',               true,
           'start_reminders',        true,
           'start_by_supervisor',    true,
           'start_by_driver',        true,
           'attendance_point',       false,
           'selfie_keep_days',       60,
           'leave_via_supervisor',   true,
           'leave_monthly',          2,
           'absence_fine',           true,
           'absence_fine_days',      3,
           'absence_fine_amount',    5000)
         || coalesce((select value from public.app_settings where key = 'features'), '{}');
end;$$;
create or replace function public.feature_on(p_key text)
returns boolean
language plpgsql stable set search_path = public
as $$ begin return p_key <> 'supervisor_map' and coalesce((public.features()->>p_key)::boolean, false); end; $$;
create or replace function public.set_features(p_values jsonb)
returns text
language plpgsql security definer set search_path = public
as $$
declare
  v_clean jsonb := '{}';
  k text;
  v jsonb;
begin
  if not public.is_admin() then
    return 'forbidden';
  end if;
  for k, v in select * from jsonb_each(coalesce(p_values, '{}')) loop
    if not (public.features() ? k) or jsonb_typeof(v) <> jsonb_typeof(public.features()->k) then
      continue;
    end if;
    if k = 'location_interval' then v := to_jsonb(least(greatest(v::int, 5), 120)); end if;
    if k = 'random_checks_count' then v := to_jsonb(least(greatest(v::int, 1), 5)); end if;
    if k = 'random_check_window' then v := to_jsonb(least(greatest(v::int, 3), 60)); end if;
    if k = 'selfie_keep_days' then v := to_jsonb(least(greatest(v::int, 14), 365)); end if;
    if k = 'stationary_minutes' then v := to_jsonb(least(greatest(v::int, 10), 120)); end if;
    if k = 'detailed_seconds' then v := to_jsonb(least(greatest(v::int, 15), 300)); end if;
    if k = 'track_keep_days' then v := to_jsonb(least(greatest(v::int, 7), 90)); end if;
    if k = 'stop_radius' then v := to_jsonb(least(greatest(v::int, 3), 100)); end if;
    if k = 'late_minutes' then v := to_jsonb(least(greatest(v::int, 5), 240)); end if;
    if k = 'outage_percent' then v := to_jsonb(least(greatest(v::int, 10), 90)); end if;
    if k = 'face_match_min' then v := to_jsonb(least(greatest(v::int, 20), 95)); end if;
    if k = 'leave_monthly' then v := to_jsonb(least(greatest(v::int, 1), 10)); end if;
    if k = 'absence_fine_days' then v := to_jsonb(least(greatest(v::int, 1), 15)); end if;
    if k = 'absence_fine_amount' then v := to_jsonb(least(greatest(round(v::numeric / 250) * 250, 250), 100000)::int); end if;
    v_clean := v_clean || jsonb_build_object(k, v);
  end loop;
  insert into public.app_settings (key, value) values ('features', v_clean)
  on conflict (key) do update set value = public.app_settings.value || excluded.value, updated_at = now();
  return 'ok';
end;$$;


-- ── ١. مۆڵەت بە ڕێگەی چاودێر ─────────────────────────────────────────
-- waiting = چاوەڕێی چاودێری تیمەکە؛ pending = چاوەڕێی سەرپەرشتیار (وەک پێشتر)
alter table public.leaves drop constraint if exists leaves_status_check;
alter table public.leaves add constraint leaves_status_check
  check (status in ('waiting', 'pending', 'approved', 'rejected', 'cancelled'));
-- زیادە لە سنووری مانگ (٢ داواکاری): تەنها سەرپەرشتیار، بە هۆکارەوە
alter table public.leaves add column if not exists extra boolean not null default false;
-- قۆناغی چاودێر: کێ ناردی بۆ سەرپەرشتیار و تێبینییەکەی
alter table public.leaves add column if not exists checked_by text;
alter table public.leaves add column if not exists checked_at timestamptz;
alter table public.leaves add column if not exists check_note text check (check_note is null or length(check_note) <= 500);

-- چەند داواکاری مۆڵەتی ئەم مانگەی هەیە (ڕەتکراو و هەڵوەشاوە ناژمێردرێن)
create or replace function public.leaves_in_month(p_worker bigint, p_day date, p_skip bigint default null)
returns int
language sql stable security definer
set search_path = public
as $$
  select count(*)::int from public.leaves l
   where l.worker_id = p_worker and l.status in ('waiting', 'pending', 'approved')
     and date_trunc('month', l.from_date) = date_trunc('month', p_day)
     and l.id is distinct from p_skip;
$$;
revoke all on function public.leaves_in_month(bigint, date, bigint) from public, anon, authenticated;

-- تیمەکە چاودێرێکی هەیە (جگە لەم کەسە خۆی)؟
create or replace function public.team_has_checker(p_team text, p_worker bigint)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (select 1 from public.supervisor_teams st
                   join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
                  where st.team = p_team and p.worker_id is distinct from p_worker);
$$;
revoke all on function public.team_has_checker(text, bigint) from public, anon, authenticated;

-- → 'ok' | 'forbidden' | 'disabled' | 'invalid' | 'overlap' | 'need_reason' | 'need_note'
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
  v_self   boolean;
  v_note   text := nullif(btrim(coalesce(p_note, '')), '');
  v_extra  boolean;
  v_status text;
begin
  if v_worker is null then
    return 'forbidden';
  end if;
  select team into v_team from public.workers where id = v_worker;
  if not found then
    return 'invalid';
  end if;
  v_self := v_worker = public.my_staff_id();
  -- کرێکار: تەنها بۆ خۆی؛ چاودێر/ئەدمین: بۆ تیمەکەی
  if not (v_self or public.can_team(v_team)) then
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
              where l.worker_id = v_worker and l.status in ('waiting', 'pending', 'approved')
                and l.from_date <= p_to and l.to_date >= p_from
                and (l.shift is null or p_shift is null or l.shift = p_shift)) then
    return 'overlap';
  end if;
  -- مۆڵەت تەنها ئەگەر هۆکارەکەی قبوڵ بکرێت: کەسێک بۆ خۆی داوا بکات، دەبێت هۆکارەکە بنووسێت
  if v_self and not v_admin and v_note is null then
    return 'need_reason';
  end if;
  v_extra := public.leaves_in_month(v_worker, p_from) >= coalesce((public.features() ->> 'leave_monthly')::int, 2);
  -- مۆڵەتی زیادە: سەرپەرشتیار دەبێت هۆکارەکە بنووسێت
  if v_admin and v_extra and v_note is null then
    return 'need_note';
  end if;
  v_status := case
    when v_admin then 'approved'
    -- چاودێر بۆ کەسێکی تیمەکەی: خۆی پشکنیویەتی، ڕاستەوخۆ دەچێت بۆ سەرپەرشتیار
    when not v_self then 'pending'
    when public.feature_on('leave_via_supervisor') and public.team_has_checker(v_team, v_worker) then 'waiting'
    else 'pending' end;
  insert into public.leaves (worker_id, from_date, to_date, shift, kind, note, status, extra,
                             requested_by, requested_by_name, reviewed_by, reviewed_at, review_note, checked_by, checked_at)
  values (v_worker, p_from, p_to, p_shift, p_kind, v_note, v_status, v_extra,
          auth.uid(), public.my_name(),
          case when v_admin then public.my_name() end, case when v_admin then now() end,
          case when v_admin and v_extra then v_note end,
          case when v_status = 'pending' and not v_self then public.my_name() end,
          case when v_status = 'pending' and not v_self then now() end);
  return 'ok';
end;
$$;

-- چاودێر: waiting ← بۆ سەرپەرشتیار (pending) یان ڕەتکردنەوە.
-- سەرپەرشتیار: waiting/pending ← پەسەندکراو یان ڕەتکراو. مۆڵەتی زیادە بێ هۆکار پەسەند ناکرێت.
-- → 'ok' | 'forbidden' | 'not_found' | 'already' | 'need_note'
create or replace function public.review_leave(p_id bigint, p_approve boolean, p_note text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
declare
  l public.leaves;
  v_note text := nullif(btrim(coalesce(p_note, '')), '');
  v_extra boolean;
begin
  select * into l from public.leaves where id = p_id;
  if not found then
    return case when public.is_admin() then 'not_found' else 'forbidden' end;
  end if;
  if public.is_admin() then
    if l.status not in ('waiting', 'pending') then
      return 'already';
    end if;
    -- سنوورەکە لە کاتی بڕیاردا دووبارە دەپشکنرێت (لەوانەیە مۆڵەتێکی تر لەو ماوەیەدا پەسەند کرابێت)
    v_extra := l.extra or public.leaves_in_month(l.worker_id, l.from_date, l.id)
                          >= coalesce((public.features() ->> 'leave_monthly')::int, 2);
    if p_approve and v_extra and v_note is null then
      return 'need_note';
    end if;
    update public.leaves
       set status = case when p_approve then 'approved' else 'rejected' end,
           extra = v_extra,
           reviewed_by = public.my_name(), reviewed_at = now(), review_note = v_note
     where id = p_id and status in ('waiting', 'pending');
    return case when found then 'ok' else 'already' end;
  end if;
  -- چاودێری تیمەکە (نەک بۆ مۆڵەتی خۆی)
  if not public.can_worker(l.worker_id) or l.worker_id = public.my_staff_id() then
    return 'forbidden';
  end if;
  if l.status <> 'waiting' then
    return case when l.status in ('approved', 'rejected', 'cancelled') then 'already' else 'forbidden' end;
  end if;
  update public.leaves
     set status = case when p_approve then 'pending' else 'rejected' end,
         checked_by = public.my_name(), checked_at = now(), check_note = v_note,
         reviewed_by = case when p_approve then null else public.my_name() end,
         reviewed_at = case when p_approve then null else now() end,
         review_note = case when p_approve then null else v_note end
   where id = p_id and status = 'waiting';
  return case when found then 'ok' else 'already' end;
end;
$$;
revoke all on function public.review_leave(bigint, boolean, text) from public, anon;
grant execute on function public.review_leave(bigint, boolean, text) to authenticated;

-- هەڵوەشاندنەوە: داواکار (ئەگەر هێشتا چاوەڕوان بێت) یان ئەدمین → 'ok' | 'forbidden'
create or replace function public.cancel_leave(p_id bigint)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  update public.leaves set status = 'cancelled'
   where id = p_id
     and (public.is_admin()
          or (status in ('waiting', 'pending') and (requested_by = auth.uid() or worker_id = public.my_staff_id())));
  return case when found then 'ok' else 'forbidden' end;
end;
$$;
revoke all on function public.cancel_leave(bigint) from public, anon;
grant execute on function public.cancel_leave(bigint) to authenticated;

-- 🔔 داوای مۆڵەتی نوێ بۆ چاودێری تیمەکە
create or replace function public.notice_leave_check_trg()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_team text; v_name text; u uuid;
begin
  if new.status <> 'waiting' then return null; end if;
  select team, name into v_team, v_name from public.workers where id = new.worker_id;
  for u in select st.user_id from public.supervisor_teams st
             join public.profiles p on p.id = st.user_id and p.role = 'supervisor'
            where st.team = v_team and p.worker_id is distinct from new.worker_id loop
    perform public.notify_user(u, 'leave', 'leave-check-' || new.id,
      'داوای مۆڵەت لە ' || coalesce(v_name, '') || ': ' || public.notice_day(new.from_date)
        || case when new.to_date > new.from_date then ' تا ' || public.notice_day(new.to_date) else '' end
        || '. لە «مۆڵەتەکان» بڕیاری لەسەر بدە.', false, 48);
  end loop;
  return null;
exception when others then
  raise warning 'notice leave check: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.notice_leave_check_trg() from public, anon, authenticated;
drop trigger if exists zz_notice_leave_check on public.leaves;
create trigger zz_notice_leave_check after insert on public.leaves
  for each row execute function public.notice_leave_check_trg();

-- ── ٢. غەرامەی غیاب ──────────────────────────────────────────────────
alter table public.adjustments add column if not exists auto text check (auto is null or auto in ('absence'));
create unique index if not exists adjustments_auto_day on public.adjustments (worker_id, shift, work_date, auto)
  where auto is not null;

-- ڕۆژێک کە سەرپەرشتیار غەرامەکەی سڕییەوە: دووبارە نانووسرێتەوە
create table if not exists public.absence_fine_waivers (
  worker_id  bigint not null references public.workers(id) on delete cascade,
  shift      text not null,
  work_date  date not null,
  waived_by  text,
  waived_at  timestamptz not null default now(),
  primary key (worker_id, shift, work_date)
);
alter table public.absence_fine_waivers enable row level security;
revoke all on public.absence_fine_waivers from anon, authenticated;

-- لە کەیەوە (مانگی پێشوو ناگرێتەوە)
insert into public.app_settings (key, value) values ('absence_fine_since', '"2027-01-01"') on conflict (key) do nothing;

-- ناوی تۆمارکەر خۆکارانە؛ غەرامەی سیستەم تەنها لە _absence_fines ـەوە
create or replace function public.adjustments_fill_name()
returns trigger
language plpgsql security definer
set search_path = public
as $$
begin
  if new.auto is not null and coalesce(current_setting('app.auto_fine', true), '') <> 'on' then
    new.auto := null;
  end if;
  if new.auto is not null then
    new.created_by := null;
    new.created_by_name := 'سیستەم';
  else
    new.created_by_name := public.my_name();
  end if;
  return new;
end;
$$;
revoke execute on function public.adjustments_fill_name() from public, anon, authenticated;

-- 🔁 غەرامەی غیابی کەسێک لە شەفتێک و مانگێکدا دووبارە دەژمێردرێتەوە:
-- ڕۆژە ئاساییەکانی نەهاتن (نەک هەینی/پشوو، نەک مۆڵەت) بە ڕیزی بەروار؛ هەر ڕۆژێک دوای ٣ ـەم غەرامەیەک
create or replace function public._absence_fines(p_worker bigint, p_shift text, p_month date)
returns void
language plpgsql security definer
set search_path = public
as $$
declare
  m0 date := date_trunc('month', p_month)::date;
  m1 date := (date_trunc('month', p_month) + interval '1 month')::date;
  f jsonb := public.features();
  v_on boolean := coalesce((f ->> 'absence_fine')::boolean, false);
  v_after int := coalesce((f ->> 'absence_fine_days')::int, 3);
  v_amt numeric := coalesce((f ->> 'absence_fine_amount')::numeric, 5000);
  v_since date := coalesce((select (value #>> '{}')::date from public.app_settings where key = 'absence_fine_since'), date '2027-01-01');
  v_days date[];
  v_ns int[];
  v_note text;
begin
  if p_worker is null or p_shift is null or p_month is null or m1 <= v_since or public.month_closed(m0) then
    return;
  end if;
  -- ڕۆژەکانی غەرامە و ژمارەی ڕیزیان لە نەهاتنەکانی مانگدا
  select coalesce(array_agg(x.work_date order by x.work_date), '{}'), coalesce(array_agg(x.n order by x.work_date), '{}')
    into v_days, v_ns
    from (select a.work_date, row_number() over (order by a.work_date)::int as n
            from public.attendance a
           where a.worker_id = p_worker and a.shift = p_shift
             and a.work_date >= m0 and a.work_date < m1 and not a.present
             and public.rest_day(a.work_date) is null
             and not public.on_leave(a.worker_id, a.shift, a.work_date)) x
   where v_on and x.n > v_after and x.work_date >= v_since
     and not exists (select 1 from public.absence_fine_waivers w
                      where w.worker_id = p_worker and w.shift = p_shift and w.work_date = x.work_date);
  if cardinality(v_days) = 0 and not exists (
       select 1 from public.adjustments j
        where j.worker_id = p_worker and j.shift = p_shift and j.auto = 'absence' and j.work_date >= m0 and j.work_date < m1) then
    return;
  end if;
  perform set_config('app.auto_fine', 'on', true);
  delete from public.adjustments j
   where j.worker_id = p_worker and j.shift = p_shift and j.auto = 'absence'
     and j.work_date >= m0 and j.work_date < m1 and not (j.work_date = any (v_days));
  for i in 1 .. cardinality(v_days) loop
    v_note := 'غەرامەی غیاب: ڕۆژی ' || v_ns[i] || ' ـی نەهاتن لەم مانگەدا (دوای ' || v_after || ' ڕۆژ)';
    update public.adjustments j set amount = v_amt, note = v_note
     where j.worker_id = p_worker and j.shift = p_shift and j.auto = 'absence' and j.work_date = v_days[i]
       and (j.amount <> v_amt or j.note is distinct from v_note);
    if not exists (select 1 from public.adjustments j
                    where j.worker_id = p_worker and j.shift = p_shift and j.auto = 'absence' and j.work_date = v_days[i]) then
      insert into public.adjustments (worker_id, shift, work_date, kind, amount, note, auto)
      values (p_worker, p_shift, v_days[i], 'deduction', v_amt, v_note, 'absence');
    end if;
  end loop;
  perform set_config('app.auto_fine', 'off', true);
end;
$$;
revoke all on function public._absence_fines(bigint, text, date) from public, anon, authenticated;

-- ئامادەبوون گۆڕا ← ئەو مانگە دووبارە
create or replace function public.absence_fine_att_trg()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    perform public._absence_fines(old.worker_id, old.shift, old.work_date);
  end if;
  if tg_op <> 'DELETE' and (tg_op = 'INSERT' or (new.worker_id, new.shift, date_trunc('month', new.work_date))
                             is distinct from (old.worker_id, old.shift, date_trunc('month', old.work_date))) then
    perform public._absence_fines(new.worker_id, new.shift, new.work_date);
  end if;
  return null;
exception when others then
  raise warning 'absence fine: %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.absence_fine_att_trg() from public, anon, authenticated;
drop trigger if exists zz_absence_fine on public.attendance;
create trigger zz_absence_fine after insert or update of present, work_date, shift, worker_id or delete on public.attendance
  for each row execute function public.absence_fine_att_trg();

-- مۆڵەت پەسەند/هەڵوەشێنرا ← مانگەکانی ئەو مۆڵەتە دووبارە
create or replace function public._absence_fines_leave(p_worker bigint, p_shift text, p_from date, p_to date)
returns void language plpgsql security definer set search_path = public as $$
declare m date; s text;
begin
  for m in select generate_series(date_trunc('month', p_from), date_trunc('month', p_to), interval '1 month')::date loop
    for s in select distinct a.shift from public.attendance a
              where a.worker_id = p_worker and (p_shift is null or a.shift = p_shift)
                and a.work_date >= m and a.work_date < (m + interval '1 month')::date loop
      perform public._absence_fines(p_worker, s, m);
    end loop;
  end loop;
end;
$$;
revoke all on function public._absence_fines_leave(bigint, text, date, date) from public, anon, authenticated;

create or replace function public.absence_fine_leave_trg()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    perform public._absence_fines_leave(old.worker_id, old.shift, old.from_date, old.to_date);
  end if;
  if tg_op <> 'DELETE' and new.status = 'approved' then
    perform public._absence_fines_leave(new.worker_id, new.shift, new.from_date, new.to_date);
  end if;
  return null;
exception when others then
  raise warning 'absence fine (leave): %', sqlerrm;
  return null;
end;
$$;
revoke all on function public.absence_fine_leave_trg() from public, anon, authenticated;
drop trigger if exists zz_absence_fine on public.leaves;
create trigger zz_absence_fine after insert or update of status, from_date, to_date, shift or delete on public.leaves
  for each row execute function public.absence_fine_leave_trg();

-- سەرپەرشتیار غەرامەیەکی سیستەمی سڕییەوە ← ئەو ڕۆژە بەخشرا
create or replace function public.absence_fine_waive_trg()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if old.auto = 'absence' and coalesce(current_setting('app.auto_fine', true), '') <> 'on' and old.shift is not null then
    insert into public.absence_fine_waivers (worker_id, shift, work_date, waived_by)
    values (old.worker_id, old.shift, old.work_date, public.my_name())
    on conflict do nothing;
  end if;
  return null;
end;
$$;
revoke all on function public.absence_fine_waive_trg() from public, anon, authenticated;
drop trigger if exists zz_absence_fine_waive on public.adjustments;
create trigger zz_absence_fine_waive after delete on public.adjustments
  for each row execute function public.absence_fine_waive_trg();

-- سەرپەرشتیار سویچ یان بڕەکەی گۆڕی ← مانگی ئێستا دووبارە بۆ هەمووان
create or replace function public.absence_fines_refresh(p_month date default null)
returns int
language plpgsql security definer
set search_path = public
as $$
declare m date := date_trunc('month', coalesce(p_month, public.iraq_now()::date))::date; r record; n int := 0;
begin
  if not public.is_admin() then
    return -1;
  end if;
  for r in select distinct a.worker_id, a.shift from public.attendance a
            where a.work_date >= m and a.work_date < (m + interval '1 month')::date
           union
           select distinct j.worker_id, j.shift from public.adjustments j
            where j.auto = 'absence' and j.work_date >= m and j.work_date < (m + interval '1 month')::date loop
    perform public._absence_fines(r.worker_id, r.shift, m);
    n := n + 1;
  end loop;
  return n;
end;
$$;
revoke all on function public.absence_fines_refresh(date) from public, anon;
grant execute on function public.absence_fines_refresh(date) to authenticated;

-- ── ٣. سڕینەوەی مانگە کۆنەکان ────────────────────────────────────────
-- ئەو خشتانەی ڕۆژانە پڕ دەبن (ئامادەبوون، دەوام، شوێن، لێبڕین، مۆڵەت...). کرێکار، ئۆتۆمبێل، مەخزەن، وەرشە،
-- مووچەی داخراو و دانی مووچە دەمێننەوە.
create or replace function public._purge_tables()
returns text[]
language sql immutable
set search_path = public
as $$
  select array['attendance', 'attendance_corrections', 'submissions', 'assignments', 'adjustments', 'leaves',
               'absence_fine_waivers', 'shift_work', 'duty_reviews', 'auto_holds', 'face_flags', 'start_attempts',
               'together_events', 'coverage_daily', 'street_marks', 'duty_sessions', 'presence_checks',
               'remote_checks', 'gps_events', 'locations', 'track_points'];
$$;
revoke all on function public._purge_tables() from public, anon, authenticated;

-- مەرجی هەر خشتەیەک بۆ ڕۆژەکانی نێوان $1 و $2
create or replace function public._purge_where(p_table text)
returns text
language sql immutable
set search_path = public
as $$
  select case p_table
    when 'leaves' then 'to_date >= $1 and to_date < $2'
    when 'presence_checks' then '(requested_at at time zone ''Asia/Baghdad'')::date >= $1 and (requested_at at time zone ''Asia/Baghdad'')::date < $2'
    when 'remote_checks' then '(created_at at time zone ''Asia/Baghdad'')::date >= $1 and (created_at at time zone ''Asia/Baghdad'')::date < $2'
    when 'gps_events' then '(at at time zone ''Asia/Baghdad'')::date >= $1 and (at at time zone ''Asia/Baghdad'')::date < $2'
    when 'locations' then '(recorded_at at time zone ''Asia/Baghdad'')::date >= $1 and (recorded_at at time zone ''Asia/Baghdad'')::date < $2'
    when 'track_points' then '(at at time zone ''Asia/Baghdad'')::date >= $1 and (at at time zone ''Asia/Baghdad'')::date < $2'
    else 'work_date >= $1 and work_date < $2' end;
$$;
revoke all on function public._purge_where(text) from public, anon, authenticated;

-- مانگەکان: ژمارەی ڕیزەکان، داخراوە؟، دەتوانرێت بسڕدرێتەوە؟ و دوایین یەدەگ
-- (بە ئەنقەست stable نییە: نابێت لە کۆپییەکی کۆنی بێ ئینتەرنێتەوە بخوێندرێتەوە)
create or replace function public.purge_months()
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  v_last date := (date_trunc('month', public.iraq_now()) - interval '3 months')::date;
  r jsonb;
begin
  if not public.is_admin() then
    raise exception 'forbidden' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object(
           'month', x.m, 'rows', x.n, 'closed', public.month_closed(x.m),
           'allowed', public.month_closed(x.m) and x.m <= v_last) order by x.m), '[]'::jsonb)
    into r
    from (select date_trunc('month', work_date)::date as m, count(*) as n
            from public.attendance group by 1) x;
  return jsonb_build_object('months', r, 'last_allowed', v_last,
                            'backup', (select value from public.app_settings where key = 'backup'), 'now', now());
end;
$$;
revoke all on function public.purge_months() from public, anon;
grant execute on function public.purge_months() to authenticated;

-- 🗑 مانگێک دەسڕێتەوە → {"ok": true, "rows": {...}} یان {"error": "..."}
-- مەرج: سەرپەرشتیار، مانگەکە داخراوە، کۆنترە لە ٣ مانگ، و یەدەگێکی تەواو لە ٢٤ کاتژمێری ڕابردوودا کراوە
create or replace function public.purge_month(p_month date, p_confirm text)
returns jsonb
language plpgsql security definer
set search_path = public
as $$
declare
  m0 date := date_trunc('month', p_month)::date;
  m1 date := (date_trunc('month', p_month) + interval '1 month')::date;
  v_backup timestamptz;
  t text; n bigint; r jsonb := '{}'::jsonb; v_total bigint := 0;
begin
  if not public.is_admin() then
    return jsonb_build_object('error', 'forbidden');
  end if;
  if p_month is null or p_confirm is distinct from to_char(m0, 'YYYY-MM') then
    return jsonb_build_object('error', 'confirm');
  end if;
  if not public.month_closed(m0) then
    return jsonb_build_object('error', 'not_closed');
  end if;
  if m0 > (date_trunc('month', public.iraq_now()) - interval '3 months')::date then
    return jsonb_build_object('error', 'too_new');
  end if;
  select (value ->> 'at')::timestamptz into v_backup from public.app_settings where key = 'backup';
  if v_backup is null or v_backup < now() - interval '24 hours' then
    return jsonb_build_object('error', 'no_backup');
  end if;
  -- تریگەرەکان (پاراستنی مانگی داخراو، تۆماری گۆڕانکاری، ئاگادارکردنەوە، غەرامە) بۆ ئەم سڕینەوەیە ناکار دەکرێن
  foreach t in array public._purge_tables() loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I disable trigger user', t);
    end if;
  end loop;
  foreach t in array public._purge_tables() loop
    if to_regclass('public.' || t) is not null then
      execute format('delete from public.%I where ' || public._purge_where(t), t) using m0, m1;
      get diagnostics n = row_count;
      if n > 0 then
        r := r || jsonb_build_object(t, n);
        v_total := v_total + n;
      end if;
    end if;
  end loop;
  foreach t in array public._purge_tables() loop
    if to_regclass('public.' || t) is not null then
      execute format('alter table public.%I enable trigger user', t);
    end if;
  end loop;
  insert into public.audit_log (actor, actor_name, tbl, action, summary, new_row)
  values (auth.uid(), public.my_name(), 'purge', 'delete',
          'سڕینەوەی داتای مانگی ' || to_char(m0, 'YYYY-MM') || ': ' || v_total || ' ڕیز (دوای یەدەگی ' ||
          to_char(v_backup at time zone 'Asia/Baghdad', 'YYYY-MM-DD HH24:MI') || ')',
          jsonb_build_object('month', m0, 'rows', r, 'backup_at', v_backup));
  return jsonb_build_object('ok', true, 'month', m0, 'rows', r, 'total', v_total);
end;
$$;
revoke all on function public.purge_month(date, text) from public, anon;
grant execute on function public.purge_month(date, text) to authenticated;
