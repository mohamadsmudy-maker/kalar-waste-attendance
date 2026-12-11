-- 🔒 search_path ی جێگیر بۆ سێ فەنکشنی یارمەتیدەر (پشکنینی ئاسایشی Supabase)
alter function public.auto_absent_note() set search_path = public;
alter function public.feature_on(text) set search_path = public;
alter function public.geo_km(double precision, double precision, double precision, double precision) set search_path = public;
