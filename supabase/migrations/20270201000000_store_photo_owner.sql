-- 🔒 وێنەی وەسڵ: هەر مەخزەندارێک تەنها لە فۆڵدەری خۆی (receipts/<uid>/...) بار دەکات،
-- و هیچ کەس ناتوانێت وێنەیەکی پێشوو بگۆڕێت (بەڵگەی وەسڵ دەپارێزرێت).
drop policy if exists store_update on storage.objects;
drop policy if exists store_upload on storage.objects;
create policy store_upload on storage.objects for insert to authenticated
  with check (bucket_id = 'store' and public.is_store_keeper()
              and name like 'receipts/' || auth.uid()::text || '/%');

create or replace function public.store_receive(p_item bigint, p_qty numeric, p_cost numeric default null,
                                                p_note text default '', p_receipt text default null,
                                                p_supplier text default null, p_photo text default null)
returns text
language plpgsql security definer
set search_path = public
as $$
begin
  if not public.is_store_keeper() then return 'forbidden'; end if;
  if p_qty is null or p_qty <= 0 or p_qty > 1000000 then return 'invalid'; end if;
  if not exists (select 1 from store_items where id = p_item and active) then return 'not_found'; end if;
  -- وێنە تەنها لە فۆڵدەری خودی بەکارهێنەرەکە وەردەگیرێت
  if p_photo is not null and (p_photo !~ '^receipts/[A-Za-z0-9_\-/.]{1,180}$'
                              or p_photo not like 'receipts/' || auth.uid()::text || '/%') then
    return 'invalid';
  end if;
  insert into store_moves (item_id, kind, qty, cost, note, by_name, receipt_no, supplier, photo)
  values (p_item, 'in', round(p_qty, 1), nullif(p_cost, 0), left(btrim(coalesce(p_note, '')), 200), public.my_name(),
          nullif(left(btrim(coalesce(p_receipt, '')), 60), ''), nullif(left(btrim(coalesce(p_supplier, '')), 120), ''),
          p_photo);
  return 'ok';
end;
$$;
revoke all on function public.store_receive(bigint, numeric, numeric, text, text, text, text) from public, anon;
grant execute on function public.store_receive(bigint, numeric, numeric, text, text, text, text) to authenticated;
