-- 🏖 ماوەی مۆڵەتی ساڵانە لابرا (لە کەلار شتی وا نییە). داواکردن و پەسەندکردنی مۆڵەت وەک خۆی دەمێنێت.
drop function if exists public.leave_balance(bigint, int);
drop function if exists public.set_leave_policy(int);
drop function if exists public.leave_policy();
delete from public.app_settings where key = 'leave_policy';
