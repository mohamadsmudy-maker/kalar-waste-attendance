-- 🔒 ئاسایش: فەنکشنە یاریدەدەرەکان (security definer) تەنها لە ناو فەنکشنەکانی تردا بەکاردێن.
-- ئەپەکە ڕاستەوخۆ بانگیان ناکات؛ بۆیە لە بەکارهێنەری چوونەژوورەوە دادەخرێن
-- (پێشتر هەر کەسێک دەیتوانی تیم/مۆڵەت/ناوی ئۆتۆمبێلی کەسانی تر بپرسێت).
revoke execute on function public.effective_team(bigint, text, date) from public, anon, authenticated;
revoke execute on function public.in_work_hours(text, text, timestamptz) from public, anon, authenticated;
revoke execute on function public.on_leave(bigint, text, date) from public, anon, authenticated;
revoke execute on function public.phase2(text) from public, anon, authenticated;
revoke execute on function public.phone_auto(bigint, text) from public, anon, authenticated;
revoke execute on function public.salary_iqd(numeric, text, date) from public, anon, authenticated;
revoke execute on function public.shift_team(bigint, text) from public, anon, authenticated;
revoke execute on function public.swap_vname(bigint) from public, anon, authenticated;
revoke execute on function public.usd_rate(date) from public, anon, authenticated;
revoke execute on function public.vehicle_down_days(bigint, date, date) from public, anon, authenticated;
revoke execute on function public.vehicle_odometer(bigint) from public, anon, authenticated;

-- search_path ی جێگیر (ئاگادارکردنەوەی Supabase: function_search_path_mutable)
alter function public.receipt_state(text, timestamptz) set search_path = public;
alter function public.workshop_no_receipt() set search_path = public;
