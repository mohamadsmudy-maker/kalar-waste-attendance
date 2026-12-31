-- 🗺️ کارتی «شوێنەکانی کارم»: کارمەند شوێنی کارکردنی خۆی دەبینێت.
-- (شوێنی ناردن و کۆتایی کار پێشتر هەبوون: my_send_places و my_end_place)
--
--   • place: شوێنی کارکردنی خۆم؛ null = بۆم دانەنراوە
--   • moved: ئەو شەفتانەی ڕۆژی [day] لە تیمێکی ترم. ئەو ڕۆژە شوێنە ئاساییەکەم ڕاست نییە،
--     بۆیە ئەپ نایداتێ و دەڵێت لە چاودێرەکەت بپرسە.
create or replace function public.my_work_place()
returns jsonb
language sql stable security definer
set search_path = public
as $$
  select jsonb_build_object(
           'day', me.day,
           'place', (select jsonb_build_object('lat', p.lat, 'lng', p.lng, 'radius', p.radius, 'label', p.label,
                                               'shape', p.shape, 'path', p.path, 'buffer', p.buffer)
                       from public.attendance_points p
                      where p.worker_id = me.id),
           'moved', (select coalesce(jsonb_agg(ws.shift order by ws.shift), '[]'::jsonb)
                       from public.worker_shifts ws
                      where ws.worker_id = me.id
                        and public.effective_team(me.id, ws.shift, me.day)
                            is distinct from public.shift_team(me.id, ws.shift)))
    from (select public.my_staff_id() as id, public.iraq_now()::date as day) me
   where me.id is not null;
$$;
revoke all on function public.my_work_place() from public, anon;
grant execute on function public.my_work_place() to authenticated;
