-- 📉 کەرەستە کەم بوو یان نەما: ئاگادارکردنەوە بۆ مەخزەندار و ئەدمین (ڕۆژی یەک جار بۆ هەر کەرەستەیەک)
create or replace function public.store_low_push()
returns trigger
language plpgsql security definer
set search_path = public
as $$
declare it store_items; have numeric; d date := (public.iraq_now())::date;
begin
  select * into it from store_items where id = new.item_id;
  if not found or not it.active then return null; end if;
  have := public.store_on_hand(new.item_id);
  if have > greatest(coalesce(it.min_qty, 0), 0) then return null; end if;
  insert into push_outbox (user_id, key, title, body)
  select p.id, 'low-' || it.id || '-' || d,
         case when have <= 0 then '⚠️ ' || it.name || ' نەما' else '📉 ' || it.name || ' کەم بووە' end,
         case when have <= 0 then it.name || ' لە مەخزەندا نەماوە. داوای هاتنی بکە.'
              else format('تەنها %s %s ماوە (کەمترین: %s).', trim(to_char(have, 'FM999999990.##')), it.unit, trim(to_char(it.min_qty, 'FM999999990.##'))) end
    from profiles p
   where p.role = 'admin' or (p.store_keeper and p.role in ('supervisor', 'worker'))
  on conflict do nothing;
  return null;
end;
$$;
revoke all on function public.store_low_push() from public, anon, authenticated;

drop trigger if exists store_low_push on public.store_moves;
create trigger store_low_push after insert on public.store_moves
  for each row when (new.kind = 'out') execute function public.store_low_push();
drop trigger if exists store_low_push on public.store_lots;
create trigger store_low_push after insert on public.store_lots
  for each row execute function public.store_low_push();
