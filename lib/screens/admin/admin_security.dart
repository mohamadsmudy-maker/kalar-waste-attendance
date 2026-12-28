// lib/screens/admin/admin_security.dart
//
// 🔐 ئاسایشی سەرپەرشتیار:
//   • MfaCodeScreen: دوای پاسۆرد، کۆدی ٦ ژمارەیی لە Google Authenticator
//   • MfaSettingsScreen: چالاککردن / کوژاندنەوەی 2FA
//   • IdleSignOut: ئەگەر ئەپی سەرپەرشتیار ماوەیەک بەکارنەهات، خۆی دەچێتە دەرەوە
import 'dart:async';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/auth_service.dart';
import '../../services/digits.dart';
import '../../services/mfa_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/identity_qr.dart' show QrImage;
import '../attendance_widgets.dart';
import '../../widgets/app_sheet.dart';

/// خانەی کۆدی ٦ ژمارەیی
class _CodeField extends StatelessWidget {
  const _CodeField({required this.controller, required this.onDone, this.fieldKey});
  final TextEditingController controller;
  final VoidCallback onDone;
  final Key? fieldKey;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.ltr,
        child: TextField(
          key: fieldKey,
          controller: controller,
          autofocus: true,
          keyboardType: TextInputType.number,
          textAlign: TextAlign.center,
          maxLength: 6,
          inputFormatters: wholeInput,
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 10),
          decoration: const InputDecoration(hintText: '000000'),
          onChanged: (v) {
            if (v.length == 6) onDone();
          },
          onSubmitted: (_) => onDone(),
        ),
      );
}

/// دوای چوونەژوورەوە: داوای کۆدی 2FA
class MfaCodeScreen extends StatefulWidget {
  const MfaCodeScreen({super.key, required this.onDone});
  final VoidCallback onDone;

  @override
  State<MfaCodeScreen> createState() => _MfaCodeScreenState();
}

class _MfaCodeScreenState extends State<MfaCodeScreen> {
  final _c = TextEditingController();
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (_busy || _c.text.trim().length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final f = await Mfa.factor();
      if (f == null) {
        widget.onDone();
        return;
      }
      final ok = await Mfa.verify(f, _c.text);
      if (!mounted) return;
      if (ok) {
        widget.onDone();
      } else {
        setState(() => _error = 'کۆدەکە هەڵەیە یان کاتی بەسەرچووە. کۆدی ئێستای ئەپەکە بنووسە.');
        _c.clear();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(28),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 76,
                      height: 76,
                      decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
                      child: const Icon(Icons.shield_rounded, color: Colors.white, size: 40),
                    ),
                    const SizedBox(height: 18),
                    const Text('کۆدی پاراستن', style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text(
                      'ئەپی Google Authenticator لە مۆبایلەکەت بکەرەوە و کۆدە 6 ژمارەییەکەی «Kalar Attendance» بنووسە.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.muted),
                    ),
                    const SizedBox(height: 20),
                    _CodeField(controller: _c, onDone: _check, fieldKey: const Key('mfa-code')),
                    if (_error != null) ...[
                      const SizedBox(height: 6),
                      Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: attRed)),
                    ],
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        key: const Key('mfa-check'),
                        onPressed: _busy ? null : _check,
                        child: _busy
                            ? const SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('پشتڕاستکردنەوە'),
                      ),
                    ),
                    const SizedBox(height: 8),
                    TextButton(onPressed: AuthService.signOut, child: const Text('چوونەدەرەوە')),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// ڕێکخستنی 2FA (لە پرۆفایلی سەرپەرشتیار)
class MfaSettingsScreen extends StatefulWidget {
  const MfaSettingsScreen({super.key});

  @override
  State<MfaSettingsScreen> createState() => _MfaSettingsScreenState();
}

class _MfaSettingsScreenState extends State<MfaSettingsScreen> {
  final _c = TextEditingController();
  String? _factor;
  MfaSetup? _setup;
  bool _loading = true, _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final f = await Mfa.factor();
      if (mounted) setState(() => _factor = f);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _start() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final s = await Mfa.enroll();
      if (mounted) setState(() => _setup = s);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirm() async {
    final s = _setup;
    if (s == null || _busy || _c.text.trim().length != 6) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final ok = await Mfa.verify(s.factorId, _c.text);
      if (!mounted) return;
      if (ok) {
        setState(() {
          _factor = s.factorId;
          _setup = null;
        });
        attSnack(context, '2FA چالاک کرا ✅');
      } else {
        setState(() => _error = 'کۆدەکە هەڵەیە. کۆدی ئێستای ئەپەکە بنووسە.');
        _c.clear();
      }
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disable() async {
    final f = _factor;
    if (f == null) return;
    final ok = await attConfirm(context,
        title: 'کوژاندنەوەی 2FA؟',
        message: 'دوای ئەوە تەنها پاسۆرد بەسە بۆ چوونەژوورەوەی ئەم ئەکاونتە.',
        action: 'کوژاندنەوە');
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await Mfa.disable(f);
      if (mounted) setState(() => _factor = null);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final on = _factor != null;
    final s = _setup;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: ProBar(title: const ProBarTitle('پاراستنی دوو هەنگاو (2FA)')),
        body: WideBody(maxWidth: 980, child: _loading
            ? const Center(child: CircularProgressIndicator())
            : ListView(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 30),
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: (on ? attGreen : attOrange).withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Row(children: [
                      Icon(on ? Icons.verified_user_rounded : Icons.gpp_maybe_rounded,
                          color: on ? attGreen : attOrange, size: 34),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(on ? '2FA چالاکە' : '2FA چالاک نییە',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                          const SizedBox(height: 2),
                          Text(
                            on
                                ? 'بۆ چوونەژوورەوە پاسۆرد و کۆدی ئەپی Authenticator پێویستە.'
                                : 'ئەگەر کەسێک پاسۆردەکەت بزانێت، دەتوانێت هەموو داتاکان ببینێت و بگۆڕێت.',
                            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                          ),
                        ]),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 18),
                  if (on)
                    OutlinedButton.icon(
                      key: const Key('mfa-disable'),
                      style: OutlinedButton.styleFrom(foregroundColor: attRed),
                      onPressed: _busy ? null : _disable,
                      icon: const Icon(Icons.no_encryption_gmailerrorred_rounded),
                      label: const Text('کوژاندنەوەی 2FA'),
                    )
                  else if (s == null) ...[
                    const Text('هەنگاوەکان', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                    const SizedBox(height: 8),
                    const Text(
                      '1. ئەپی Google Authenticator لە Play Store یان App Store دابەزێنە.\n'
                      '2. «دەستپێکردن» دابگرە و QR ـەکە بە ئەپەکە سکان بکە.\n'
                      '3. کۆدە 6 ژمارەییەکە لێرە بنووسە.',
                      style: TextStyle(height: 1.7),
                    ),
                    const SizedBox(height: 16),
                    FilledButton.icon(
                      key: const Key('mfa-start'),
                      onPressed: _busy ? null : _start,
                      icon: const Icon(Icons.shield_rounded),
                      label: const Text('دەستپێکردن'),
                    ),
                  ] else ...[
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
                        child: QrImage(s.uri, size: 210),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text('ئەگەر سکان نەکرا، ئەم کلیلە بە دەست بنووسە لە ئەپەکە:',
                        textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                    const SizedBox(height: 4),
                    Directionality(
                      textDirection: TextDirection.ltr,
                      child: SelectableText(s.secret,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w800, letterSpacing: 1.5)),
                    ),
                    const SizedBox(height: 16),
                    const Text('کۆدی ئەپەکە بنووسە', style: TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    _CodeField(controller: _c, onDone: _confirm, fieldKey: const Key('mfa-setup-code')),
                    const SizedBox(height: 8),
                    FilledButton(
                      key: const Key('mfa-confirm'),
                      onPressed: _busy ? null : _confirm,
                      child: const Text('چالاککردن'),
                    ),
                  ],
                  if (_error != null) ...[
                    const SizedBox(height: 10),
                    Text(_error!, textAlign: TextAlign.center, style: TextStyle(color: attRed)),
                  ],
                  const SizedBox(height: 22),
                  Text(
                    'ئەگەر مۆبایلەکەت ون بوو: سەرپەرشتیارێکی تر یان بەڕێوەبەری Supabase دەتوانێت لە Authentication ← Users فاکتەرەکە لاببات.',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                  ),
                ],
              )),
      ),
    );
  }
}

/// ئەگەر [timeout] هیچ دەستلێدان یان دوگمەیەک نەبوو، دەچێتە دەرەوە.
/// یەک خولەک پێش ئەوە ئاگادارکردنەوە دەردەکەوێت.
class IdleSignOut extends StatefulWidget {
  const IdleSignOut({
    super.key,
    required this.child,
    this.timeout = const Duration(minutes: 30),
    this.onTimeout,
  });

  final Widget child;
  final Duration timeout;

  /// بۆ تاقیکردنەوە
  final VoidCallback? onTimeout;

  @override
  State<IdleSignOut> createState() => _IdleSignOutState();
}

class _IdleSignOutState extends State<IdleSignOut> {
  Timer? _timer;
  bool _warned = false;

  Duration get _warnAt => widget.timeout - const Duration(minutes: 1);

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    // هەموو دەستلێدانێکی ئەپەکە: لە مۆبایل پەڕەکان لەسەر ئەم ویجێتە دەکرێنەوە، نەک لە ناویدا
    GestureBinding.instance.pointerRouter.addGlobalRoute(_onPointer);
    _reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    HardwareKeyboard.instance.removeHandler(_onKey);
    GestureBinding.instance.pointerRouter.removeGlobalRoute(_onPointer);
    super.dispose();
  }

  void _onPointer(PointerEvent e) {
    if (e is PointerDownEvent || e is PointerSignalEvent || e is PointerPanZoomStartEvent) _reset();
  }

  bool _onKey(KeyEvent _) {
    _reset();
    return false;
  }

  void _reset() {
    _timer?.cancel();
    if (_warned) {
      _warned = false;
      if (mounted) ScaffoldMessenger.maybeOf(context)?.hideCurrentMaterialBanner();
    }
    _timer = Timer(_warnAt > Duration.zero ? _warnAt : widget.timeout, _warn);
  }

  void _warn() {
    if (!mounted) return;
    if (_warnAt <= Duration.zero) return _out();
    _warned = true;
    ScaffoldMessenger.maybeOf(context)?.showMaterialBanner(MaterialBanner(
      content: const Text('بۆ پاراستن، دوای یەک خولەک لە ئەکاونتەکە دەچیتە دەرەوە. دەستێک بدە بە شاشەکە بۆ مانەوە.'),
      leading: Icon(Icons.timer_rounded, color: attOrange),
      actions: [TextButton(onPressed: _reset, child: const Text('دەمێنمەوە'))],
    ));
    _timer = Timer(const Duration(minutes: 1), _out);
  }

  void _out() {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.hideCurrentMaterialBanner();
    (widget.onTimeout ?? AuthService.signOut)();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
