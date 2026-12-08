-- زانیاری کەسی (worker_private) تەنها بۆ ئەدمینە: کرێکار و چاودێر تەنانەت هی خۆشیان نابینن.
drop policy if exists read_own on public.worker_private;
