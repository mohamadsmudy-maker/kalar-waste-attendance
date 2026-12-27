// lib/screens/login_screen.dart
//
// چوونەژوورەوە / دروستکردنی ئەکاونت بە ژمارەی مۆبایل و پاسۆرد.
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/auth_service.dart';
import '../services/digits.dart';
import '../services/features.dart';
import '../theme.dart';
import 'attendance_widgets.dart';
import 'qr_scan_screen.dart';
import '../widgets/att_alert.dart';
import '../widgets/min_box.dart';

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
      attSnack(context, 'پاسۆرد دەبێت لانیکەم 6 پیت بێت', ok: false);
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
            child: AttAlert(
              icon: Icon(Icons.badge_rounded, color: AppColors.brand, size: 40),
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

  /// 🔳 کامێرا تەنها لە مۆبایل
  static bool get _canScan =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  Future<void> _scanQr() async {
    final qr = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const QrScanScreen()));
    if (qr == null || !mounted) return;
    setState(() => _busy = true);
    final r = await AuthService.signInWithQr(qr);
    if (!mounted) return;
    setState(() => _busy = false);
    if (r == 'invalid') {
      attSnack(context, 'ئەم کارتە کار ناکات (کۆنە یان هەڵوەشاوەتەوە). بە ژمارە و پاسۆرد بچۆ ژوورەوە، یان کارتی نوێ وەربگرە.',
          ok: false);
    } else if (r != null) {
      attSnack(context, 'ئینتەرنێت نییە — دووبارە هەوڵ بدەوە', ok: false);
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
            _register ? 'ناو و ژمارەی مۆبایلەکەت بنووسە.' : _canScan ? 'بە ژمارەی مۆبایل و پاسۆرد، یان بە QR ی سەر کارتەکەت.' : 'بە ژمارەی مۆبایل و پاسۆردەکەت.',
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
            inputFormatters: const [LatinDigitsFormatter()],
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
          MinBox(
            height: 52,
            // سەوزی لۆگۆکە (هاوڕەنگی سەرپەڕەکە)
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.emblemMid,
                foregroundColor: Colors.white,
                disabledBackgroundColor: AppColors.emblemMid.withValues(alpha: 0.6),
                disabledForegroundColor: Colors.white,
              ),
              onPressed: _busy ? null : _submit,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : Text(_register ? 'دروستکردنی ئەکاونت' : 'چوونەژوورەوە',
                      style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
            ),
          ),
          if (!_register && _canScan) ...[
            const SizedBox(height: 10),
            MinBox(
              height: 52,
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.deepText,
                  side: const BorderSide(color: AppColors.emblemMid, width: 1.5),
                ),
                onPressed: _busy ? null : _scanQr,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('چوونەژوورەوە بە QR ی کارتەکەت',
                    style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
              ),
            ),
          ],
          const SizedBox(height: 8),
          if (FeatureService.current.value.signup || _register)
            TextButton(
              style: TextButton.styleFrom(foregroundColor: AppColors.deepText),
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

const _appName = 'ژینگەپارێزی کەلار';
const _appAbout = 'سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار';

/// مۆبایل: لۆگۆ و ناو لە تەنیشت یەک
class _BrandMark extends StatelessWidget {
  const _BrandMark({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : AppColors.ink;
    return Row(children: [
      const AppLogo(size: 84),
      const SizedBox(width: 14),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(_appName,
              style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w800, color: fg, height: 1.3)),
          Text(_appAbout,
              style: TextStyle(fontSize: AppText.md, color: dark ? AppColors.goldSoft : AppColors.muted)),
        ]),
      ),
    ]);
  }
}

/// لای کۆمپیوتەر: پانێڵی سەوزی تۆخ (ڕەنگی لۆگۆکە). لۆگۆکە هەموو شوێنی سەرەوە دەگرێتەوە،
/// ناوەکە لە ژێریدایە، و هێڵی ئاڵتوونی لە خوارەوە
class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(gradient: AppColors.emblemGradient),
      child: Stack(children: [
        const Positioned(left: 0, right: 0, bottom: 64, child: _GoldBand(thick: true)),
        Padding(
          padding: const EdgeInsets.fromLTRB(40, 16, 40, 98),
          child: LayoutBuilder(
            builder: (_, panel) => Column(children: [
              Expanded(
                child: LayoutBuilder(
                  builder: (_, c) => Center(child: AppLogo(size: math.min(640, math.min(c.maxWidth, c.maxHeight)))),
                ),
              ),
              // پەنجەرەی بچووک + نووسینی گەورە: نووسینەکان بچووک دەبنەوە و دەرناچن
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: panel.maxHeight * .62),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SizedBox(width: panel.maxWidth, child: _words()),
                ),
              ),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _words() => Column(mainAxisSize: MainAxisSize.min, children: [
        Text(_appName,
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: AppTheme.display, fontSize: 34, fontWeight: FontWeight.w800, color: Colors.white, height: 1.35)),
        const SizedBox(height: 4),
        const Text(_appAbout,
            textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.lg, height: 1.5, color: AppColors.goldSoft)),
        const SizedBox(height: 18),
        Text('ئامادەبوون، شوێن و مووچەی هەموو تیمەکان لە یەک شوێن',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AppText.md, height: 1.5, color: Colors.white.withValues(alpha: .8))),
        Text('سەر جادە · ناوبازاڕ · سەیارەی کابیسە',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AppText.sm, height: 1.6, color: AppColors.goldSoft.withValues(alpha: .75))),
      ]);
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
