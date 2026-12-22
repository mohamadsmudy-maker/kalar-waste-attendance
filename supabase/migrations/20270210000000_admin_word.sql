-- ناوی «ئەدمین» ← «سەرپەرشتیار» لەو دوو فەنکشنەدا کە ئەپەکە دەقەکەیان نیشان دەدات.
-- پێناسەی ئێستای فەنکشنەکە بەکاردێت و تەنها وشەکە دەگۆڕێت (دەسەڵاتەکان وەک خۆیان).
do $$
declare f regprocedure;
begin
  foreach f in array array[
    'public.guard_closed_month()'::regprocedure,
    'public.swaps_list(date,integer)'::regprocedure
  ] loop
    execute replace(pg_get_functiondef(f), 'ئەدمین', 'سەرپەرشتیار');
  end loop;
end $$;
