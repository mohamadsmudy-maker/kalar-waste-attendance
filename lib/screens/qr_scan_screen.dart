// lib/screens/qr_scan_screen.dart
//
// 🔳 خوێندنەوەی QR: بە بنەڕەت QR ی کارتی چوونەژوورەوە؛ یان هەر QR ـێک کە `accept` قبووڵی بکات
// (بۆ نموونە باجی کرێکار لە مەخزەن). دەقی QR ـەکە دەگەڕێنێتەوە.
// 🚛 گاز، وەرشە و گۆڕینی ئۆتۆمبێل: `scanVehicleQr` (تەنها QR ـی ئۆتۆمبێل).
import '../theme.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/auth_service.dart';
import '../services/digits.dart';
import '../services/workshop_service.dart' show vehicleIdFromQr;
import '../widgets/pro_frame.dart';

/// باجی کرێکار: KW:12 یان KW-00012 (کەرەستەی مەخزەن و مووچە)
bool workerQrOk(String v) => RegExp(r'^\s*KW[:\-]0*\d{1,12}\s*$', caseSensitive: false).hasMatch(v);

/// 🚛 تەنها QR ـی ئۆتۆمبێل (KV) قبوڵ دەکرێت، کە لای شۆفێرەکەیە. باجی کرێکار (KW) ڕەت دەکرێتەوە و هۆکارەکەی دەنووسرێت.
/// [byName]: ئایا دەتوانرێت ئۆتۆمبێلەکە لە لیستەکەشدا بە ناو هەڵبژێردرێت (بۆ گاز: نا)
Future<String?> scanVehicleQr(BuildContext context, {bool byName = true}) => Navigator.of(context).push<String>(
      MaterialPageRoute(
        builder: (_) => QrScanScreen(
          accept: (s) => vehicleIdFromQr(s) != null,
          title: 'سکانی ئۆتۆمبێل',
          hint: 'QR ـی ئۆتۆمبێلەکە بخەرە ناو چوارچێوەکە. لای شۆفێرەکەیەتی.',
          wrongHint: 'ئەمە QR ـی ئۆتۆمبێل نییە.',
          wrongFor: (s) => workerQrOk(s)
              ? 'ئەمە QR ـی کرێکارە و لێرە قبوڵ ناکرێت. QR ـی ئۆتۆمبێلەکە سکان بکە، کە لای شۆفێرەکەیەتی.'
              : null,
          example: 'KV-0005',
          noCamera: byName ? null : 'کامێرا کار ناکات. بە مۆبایلێکی تر یان لە کۆمپیوتەر سکانی بکە.',
        ),
      ),
    );

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({
    super.key,
    this.accept,
    this.title,
    this.hint,
    this.wrongHint,
    this.wrongFor,
    this.example,
    this.noCamera,
  });

  final bool Function(String)? accept;
  final String? title, hint, wrongHint;

  /// هۆکارێکی وردتر بۆ کۆدێکی دیاریکراو؛ null = `wrongHint`
  final String? Function(String code)? wrongFor;

  /// نموونەی کۆدەکە بۆ نووسین لە کۆمپیوتەر
  final String? example;

  /// چی بکات ئەگەر کامێرا کار نەکات
  final String? noCamera;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  /// Windows/Linux: کامێرای QR پشتگیری ناکرێت ← سکانەری USB (وەک کیبۆرد) یان نووسینی کۆد
  static bool get _desktop =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.windows || defaultTargetPlatform == TargetPlatform.linux);

  late final MobileScannerController? _ctrl =
      _desktop ? null : MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  final _code = TextEditingController();
  bool _done = false;

  /// هۆکاری ڕەتکردنەوەی دوایین کۆد؛ null = هێشتا هیچ کۆدێکی هەڵە نەخوێندراوەتەوە
  String? _wrong;

  @override
  void dispose() {
    _ctrl?.dispose();
    _code.dispose();
    super.dispose();
  }

  void _submitCode(String raw) {
    final v = latinDigits(raw).trim();
    if (v.isEmpty || _done) return;
    if ((widget.accept ?? AuthService.isLoginQr)(v)) {
      _done = true;
      Navigator.of(context).pop(v);
      return;
    }
    setState(() => _wrong = _why(v, 'ئەم کۆدە هی کارتی چوونەژوورەوە نییە.'));
    _code.clear();
  }

  String _why(String code, String login) => widget.wrongFor?.call(code) ?? widget.wrongHint ?? login;

  Widget _desktopBody() => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: ProBar(title: ProBarTitle(widget.title ?? 'QR ی کارتەکەت بخوێنەوە')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(24),
                children: [
                  Icon(Icons.qr_code_scanner_rounded, size: 64, color: AppColors.fg(Color(0xFF0F3B2A))),
                  const SizedBox(height: 14),
                  const Text(
                    'لەسەر کۆمپیوتەر کامێرا بۆ QR بەکار نایەت.\n'
                    'سکانەری QR ـی USB بەکاربهێنە (دەستی پێوە بنێ و QR ـەکە بخوێنەوە)، '
                    'یان کۆدی ژێر QR ـەکە بنووسە و Enter لێبدە.',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: AppText.md, height: 1.6),
                  ),
                  const SizedBox(height: 18),
                  TextField(
                    key: const Key('qr-manual'),
                    controller: _code,
                    autofocus: true,
                    textDirection: TextDirection.ltr,
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w800, letterSpacing: 1),
                    decoration: InputDecoration(
                      hintText: widget.example ?? (widget.accept == null ? null : 'KW-00123  /  KV-0005'),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      prefixIcon: const Icon(Icons.keyboard_rounded),
                    ),
                    onSubmitted: _submitCode,
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: () => _submitCode(_code.text),
                    icon: const Icon(Icons.check_rounded),
                    label: const Text('بەردەوام بە'),
                  ),
                  if (_wrong != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      _wrong!,
                      key: const Key('qr-wrong'),
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      );

  void _onDetect(BarcodeCapture c) {
    if (_done) return;
    for (final b in c.barcodes) {
      final v = b.rawValue ?? '';
      if ((widget.accept ?? AuthService.isLoginQr)(v)) {
        _done = true;
        Navigator.of(context).pop(v.trim());
        return;
      }
    }
    if (c.barcodes.isEmpty) return;
    final why = _why(c.barcodes.first.rawValue ?? '',
        'ئەمە QR ی کارتی چوونەژوورەوە نییە. QR ـەکەی سەر کارتەکەت بخەرە ناو چوارچێوەکە.');
    if (why != _wrong) setState(() => _wrong = why);
  }

  @override
  Widget build(BuildContext context) {
    if (_ctrl == null) return _desktopBody();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(widget.title ?? 'QR ی کارتەکەت بخوێنەوە'),
          actions: [
            IconButton(
              tooltip: 'چرای مۆبایل',
              onPressed: () => _ctrl.toggleTorch(),
              icon: const Icon(Icons.flashlight_on_rounded),
            ),
          ],
        ),
        body: Stack(
          children: [
            Positioned.fill(
              child: MobileScanner(
                controller: _ctrl,
                onDetect: _onDetect,
                errorBuilder: (context, error) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      error.errorCode == MobileScannerErrorCode.permissionDenied
                          ? 'ڕێگە بە کامێرا بدە (Settings ← Apps ← ئەپەکە ← Permissions ← Camera)'
                          : widget.noCamera ??
                              (widget.accept == null
                                  ? 'کامێرا کار ناکات. بە ژمارە و پاسۆرد بچۆ ژوورەوە.'
                                  : 'کامێرا کار ناکات. بە ناو بگەڕێ.'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: AppText.lg),
                    ),
                  ),
                ),
              ),
            ),
            // چوارچێوە
            Center(
              child: Container(
                width: 250,
                height: 250,
                decoration: BoxDecoration(
                  border: Border.all(color: _wrong != null ? Colors.orangeAccent : Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                ),
              ),
            ),
            Positioned(
              left: 24,
              right: 24,
              bottom: 48,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Text(
                  _wrong ?? widget.hint ?? 'QR ـەکەی سەر کارتەکەت بخەرە ناو چوارچێوەکە.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
