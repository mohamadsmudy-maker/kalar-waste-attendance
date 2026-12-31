-- 🔑 پاسۆردی هیچ کەسێک خۆکار ناگۆڕێت
--   پێشتر «کارتی نوێ» (بۆ یەک کەس یان هەموو تیمێک) بێدەنگ پاسۆردی هەموویانی دەگۆڕی، تەنانەت هی سەرپەرشتیاریش.
--   ئێستا کارتی نوێ تەنها QR نوێ دەکاتەوە و دەست لە پاسۆرد نادات. پاسۆرد تەنها بەم سێ ڕێگەیە دەگۆڕێت:
--     ١. خاوەنەکەی خۆی (بە پاسۆردی ئێستای)
--     ٢. سەرپەرشتیار بۆ یەک کەس: «پاسۆردی نوێ» (admin_new_password / admin_set_password)، و لە تۆماردا دەنووسرێت
--     ٣. دروستکردنی ئەکاونتی تازە (پاسۆردی یەکەم؛ ئەکاونتی پێشوو دەستی لێ نادرێت)
--   تاقیکردنەوەی 57 ڕێگە نادات فەنکشنێکی تر بچێتە ئەم لیستەوە.

-- ئەپی کۆن ئەمە بانگ دەکات: با هەڵە بدات، نەک پاسۆرد بگۆڕێت
drop function if exists public.admin_new_cards(bigint, text);

create or replace function public.admin_qr_cards(p_worker bigint default null, p_team text default null)
returns jsonb
language plpgsql security definer
set search_path = public, extensions
as $$
declare r record; v_out jsonb := '[]'; v_n int := 0;
begin
  if not public.is_admin() then return null; end if;
  if p_worker is null and p_team is null then return '[]'; end if;
  for r in select p.id, w.id as wid, w.name, w.team, split_part(u.email, '@', 1) as login
             from public.profiles p
             join public.workers w on w.id = p.worker_id
             join auth.users u on u.id = p.id
            where p.role = 'worker' and w.active
              and (case when p_worker is not null then w.id = p_worker else w.team = p_team end)
            order by w.name loop
    v_out := v_out || jsonb_build_object('worker_id', r.wid, 'name', r.name, 'phone', r.login, 'team', r.team,
                                         'qr', public._new_login_qr(r.id));
    v_n := v_n + 1;
  end loop;
  if v_n > 0 then
    insert into public.audit_log (actor, actor_name, tbl, action, summary)
    values (auth.uid(), coalesce(public.my_name(), 'سیستەم'), 'auth', 'update',
            case when p_worker is not null then 'کارتی QR ـی نوێ بۆ ' || (select name from public.workers where id = p_worker)
                 else 'کارتی QR ـی نوێ بۆ ' || v_n || ' کرێکاری تیمی ' || (select name from public.teams where key = p_team) end
            || ' (پاسۆرد نەگۆڕا)');
  end if;
  return v_out;
end;
$$;

revoke all on function public.admin_qr_cards(bigint, text) from public, anon;
grant execute on function public.admin_qr_cards(bigint, text) to authenticated;
