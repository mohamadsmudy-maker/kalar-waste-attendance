-- supabase/migrations/20261209000000_hardening.sql
--
-- 🔒 پاراستنی زیاتر (لە پێداچوونەوەی Supabase Security Advisor):
--   ١) فەنکشنی تریگەر و یاریدەدەر بە ڕێگای API بانگ نەکرێن (پێش چوونەژوورەوەش).
--      (تریگەرەکان هەر کار دەکەن: مافی EXECUTE تەنها کاتی دروستکردنی تریگەر پشکنراوە)
--   ٢) search_path ـی جێگیر بۆ ئەو فەنکشنانەی نەیانبوو.
--   ٣) ئیندێکس بۆ presence_checks.session_id (admin_alerts_data هەر ٢ خولەک جارێک بەکاری دەهێنێت).
-- چەند جار جێبەجێ بکرێت هیچ کێشەیەک نییە.

revoke execute on function public.adjustments_days_amount() from public, anon, authenticated;
revoke execute on function public.adjustments_fill_name() from public, anon, authenticated;
revoke execute on function public.adjustments_status() from public, anon, authenticated;
revoke execute on function public.complaints_guard() from public, anon, authenticated;
revoke execute on function public.audit_shift(text) from public, anon, authenticated;
revoke execute on function public.audit_team(text) from public, anon, authenticated;
revoke execute on function public.phase2(text) from public, anon;
grant execute on function public.phase2(text) to authenticated;

alter function public.iraq_now() set search_path = public;
alter function public.feature_on(text) set search_path = public;
alter function public.battery_of(jsonb) set search_path = public;
alter function public.face_of(jsonb) set search_path = public;
alter function public.audit_money(text) set search_path = public;

create index if not exists presence_checks_session_idx on public.presence_checks (session_id);
