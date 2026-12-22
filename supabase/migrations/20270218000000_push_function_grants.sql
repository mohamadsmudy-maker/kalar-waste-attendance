-- ════════════════════════════════════════════════════════════════════
--  🔔 فەنکشنی push-alerts (service_role) مۆڵەتی worker_item_pushes ـی
--     نەبوو، بۆیە «کەرەستەت پێدرا» هەرگیز نەدەگەیشتە مۆبایلی کارمەند.
-- ════════════════════════════════════════════════════════════════════
grant execute on function public.worker_item_pushes(timestamptz) to service_role;
