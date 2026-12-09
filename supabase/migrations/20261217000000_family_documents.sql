-- 👪 بەڵگەنامەی خێزانی کرێکار: هەر بەڵگەنامەیەک خاوەنێکی هەیە
--   relation: '' = خۆی | spouse = هاوسەر | child = منداڵ | father = باوک | mother = دایک | other = تر
--   person:   ناوی ئەو کەسە (بۆ خۆی بەتاڵە)
alter table public.worker_documents add column if not exists relation text not null default '';
alter table public.worker_documents add column if not exists person text not null default '';
do $$ begin
  alter table public.worker_documents add constraint worker_documents_relation_chk
    check (relation in ('', 'spouse', 'child', 'father', 'mother', 'other'));
exception when duplicate_object then null; end $$;
do $$ begin
  alter table public.worker_documents add constraint worker_documents_person_chk
    check (length(person) <= 80 and (relation = '' or length(btrim(person)) > 0));
exception when duplicate_object then null; end $$;
