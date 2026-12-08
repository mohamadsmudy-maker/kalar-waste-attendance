// lib/screens/login_screen.dart
//
// چوونەژوورەوە / دروستکردنی ئەکاونت بە ژمارەی مۆبایل و پاسۆرد.
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/features.dart';
import '../theme.dart';
import 'attendance_widgets.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _hide = true;

  @override
  void initState() {
    super.initState();
    FeatureService.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _phone.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final phone = AuthService.normalizePhone(_phone.text);
    if (phone == null) {
      attSnack(context, 'ژمارەی مۆبایل دروست نییە (وەک 07701234567)', ok: false);
      return;
    }
    if (_password.text.length < 6) {
      attSnack(context, 'پاسۆرد دەبێت لانیکەم ٦ پیت بێت', ok: false);
      return;
    }
    if (_register && _name.text.trim().length < 2) {
      attSnack(context, 'ناوت بنووسە', ok: false);
      return;
    }
    setState(() => _busy = true);
    try {
      if (_register) {
        await AuthService.signUp(phone, _password.text, _name.text);
      } else {
        await AuthService.signIn(phone, _password.text);
      }
    } catch (e) {
      debugPrint('⚠️ auth: $e');
      if (!mounted) return;
      if (_register && AuthService.alreadyExists(e)) {
        // ئەکاونتەکە لەلایەن ئیدارەوە دروست کراوە (کارتی ئەکاونت) ← چوونەژوورەوە، نەک تۆمارکردن
        setState(() {
          _register = false;
          _password.clear();
        });
        await showDialog<void>(
          context: context,
          builder: (c) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              icon: const Icon(Icons.badge_rounded, color: AppColors.brand, size: 40),
              title: const Text('ئەکاونتت ئامادەیە'),
              content: Text('ژمارەی $phone پێشتر ئەکاونتی بۆ دروست کراوە (زۆرجار لەلایەن ئیدارەوە، لەگەڵ کارتێک).\n\n'
                  'تۆمارکردنی نوێ پێویست نییە: بە ژمارەکەت و پاسۆردی سەر کارتەکەت بچۆ ژوورەوە.\n\n'
                  'ئەگەر کارتەکەت نییە یان پاسۆردەکەت لەبیر چووە، پەیوەندی بە چاودێرەکەت یان ئیدارە بکە بۆ پاسۆردی نوێ.'),
              actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('باشە، دەچمە ژوورەوە'))],
            ),
          ),
        );
        return;
      }
      attSnack(context, AuthService.message(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _form(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return AutofillGroup(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_register ? 'ئەکاونتی نوێ' : 'چوونەژوورەوە', style: t.headlineSmall),
          const SizedBox(height: 4),
          Text(
            _register ? 'ناو و ژمارەی مۆبایلەکەت بنووسە.' : 'بە ژمارەی مۆبایل و پاسۆردەکەت.',
            style: t.bodyMedium?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 22),
          if (_register) ...[
            TextField(
              controller: _name,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.name],
              decoration: const InputDecoration(labelText: 'ناوی تەواو', prefixIcon: Icon(Icons.person_rounded)),
            ),
            const SizedBox(height: 12),
          ],
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            textInputAction: TextInputAction.next,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: const InputDecoration(
              labelText: 'ژمارەی مۆبایل',
              hintText: '07701234567',
              prefixIcon: Icon(Icons.phone_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _password,
            obscureText: _hide,
            textDirection: TextDirection.ltr,
            autofillHints: const [AutofillHints.password],
            onSubmitted: (_) => _submit(),
            decoration: InputDecoration(
              labelText: 'پاسۆرد',
              prefixIcon: const Icon(Icons.lock_rounded),
              suffixIcon: IconButton(
                tooltip: _hide ? 'پیشاندانی پاسۆرد' : 'شاردنەوەی پاسۆرد',
                onPressed: () => setState(() => _hide = !_hide),
                icon: Icon(_hide ? Icons.visibility_rounded : Icons.visibility_off_rounded),
              ),
            ),
          ),
          const SizedBox(height: 20),
          SizedBox(
            height: 52,
            // ئاڵتوونی — هاوڕەنگی ئەڵقەی لۆگۆکە
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.gold,
                foregroundColor: AppColors.emblemDeep,
                disabledBackgroundColor: AppColors.gold.withValues(alpha: 0.6),
                disabledForegroundColor: AppColors.emblemDeep,
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.emblemDeep))
                  : Text(_register ? 'دروستکردنی ئەکاونت' : 'چوونەژوورەوە',
                      style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800)),
            ),
          ),
          const SizedBox(height: 8),
          if (FeatureService.current.value.signup || _register)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.emblemMid),
              onPressed: _busy ? null : () => setState(() => _register = !_register),
              child: Text(_register ? 'ئەکاونتم هەیە — چوونەژوورەوە' : 'ئەکاونتم نییە — دروستکردنی ئەکاونت'),
            ),
          if (_register)
            Text(
              'دوای دروستکردنی ئەکاونت، بەڕێوەبەر ڕۆڵەکەت دیاری دەکات.',
              textAlign: TextAlign.center,
              style: t.bodySmall,
            )
          else
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'پاسۆردت بیر چووە؟ بە چاودێرەکەت یان بەڕێوەبەر بڵێ، پاسۆردێکی نوێت بۆ دادەنێت.',
                textAlign: TextAlign.center,
                style: t.bodySmall?.copyWith(color: AppColors.muted),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth >= 900;
            if (!wide) {
              // مۆبایل: سەرپەڕەی سەوز (نیشانە + هێڵی جلی کرێکاران)، فۆڕم لە کارتێکی سپی
              return SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: c.maxHeight),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Container(
                      decoration: const BoxDecoration(gradient: AppColors.emblemGradient),
                      child: SafeArea(
                        bottom: false,
                        child: Column(children: [
                          const Padding(
                            padding: EdgeInsets.fromLTRB(24, 36, 24, 28),
                            child: _BrandMark(dark: true),
                          ),
                          const _GoldBand(),
                          const SizedBox(height: 18),
                        ]),
                      ),
                    ),
                    Transform.translate(
                      offset: const Offset(0, -12),
                      child: Center(
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: Card(
                            margin: const EdgeInsets.symmetric(horizontal: 16),
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(20, 24, 20, 14),
                              child: _form(context),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                ),
              );
            }
            final form = Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: _form(context),
                ),
              ),
            );
            return Row(children: [
              const Expanded(flex: 5, child: _BrandPanel()),
              Expanded(flex: 6, child: form),
            ]);
          },
        ),
      ),
    );
  }
}

/// نیشانە: لۆگۆ + ناو
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : AppColors.ink;
    return Row(children: [
      const AppEmblem(size: 78),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ژینگەپارێزی کەلار',
              style: TextStyle(
                  fontFamily: AppTheme.display, fontSize: 22, fontWeight: FontWeight.w800, color: fg, height: 1.3)),
          Text('سیستەمی ئامادەبوونی کرێکاران',
              style: TextStyle(fontSize: 13.5, color: dark ? AppColors.goldSoft : AppColors.muted)),
        ]),
      ),
    ]);
  }
}

/// لای کۆمپیوتەر: پانێڵی سەوزی تۆخ (ڕەنگی لۆگۆکە) بە هێڵی ئاڵتوونی لە خوارەوە
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.emblemGradient),
      child: Stack(children: [
        const Positioned(left: 0, right: 0, bottom: 64, child: _GoldBand(thick: true)),
        Padding(
          padding: const EdgeInsets.fromLTRB(48, 56, 48, 160),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _BrandMark(dark: true),
            const Spacer(),
            const Text(
              'ئامادەبوون، شوێن و\nمووچەی هەموو تیمەکان\nلە یەک شوێن.',
              style: TextStyle(
                  fontFamily: AppTheme.display, fontSize: 32, fontWeight: FontWeight.w800, color: Colors.white, height: 1.45),
            ),
            const SizedBox(height: 14),
            Text('سەر جادە · ناوبازاڕ · سەیارەی کابیسە',
                style: TextStyle(fontSize: 15, color: AppColors.goldSoft.withValues(alpha: 0.85))),
          ]),
        ),
      ]),
    );
  }
}

/// هێڵی ئاڵتوونی — هاوڕەنگی ئەڵقەی لۆگۆکە
class _GoldBand extends StatelessWidget {
  const _GoldBand({this.thick = false});

  final bool thick;

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Container(height: thick ? 4 : 3, color: AppColors.gold),
      SizedBox(height: thick ? 5 : 4),
      Container(height: 1.2, color: AppColors.gold.withValues(alpha: 0.55)),
    ]);
  }
}
