// lib/screens/qr_scan_screen.dart
//
// 🔳 خوێندنەوەی QR: بە بنەڕەت QR ی کارتی چوونەژوورەوە؛ یان هەر QR ـێک کە `accept` قبووڵی بکات
// (بۆ نموونە باجی کرێکار و ستیکەری ئۆتۆمبێل لە مەخزەن). دەقی QR ـەکە دەگەڕێنێتەوە.
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/auth_service.dart';

class QrScanScreen extends StatefulWidget {
  const QrScanScreen({super.key, this.accept, this.title, this.hint, this.wrongHint});

  final bool Function(String)? accept;
  final String? title, hint, wrongHint;

  @override
  State<QrScanScreen> createState() => _QrScanScreenState();
}

class _QrScanScreenState extends State<QrScanScreen> {
  final _ctrl = MobileScannerController(formats: const [BarcodeFormat.qrCode]);
  bool _done = false;
  bool _wrong = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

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
    if (!_wrong && c.barcodes.isNotEmpty) setState(() => _wrong = true);
  }

  @override
  Widget build(BuildContext context) {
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
                          : widget.accept == null
                              ? 'کامێرا کار ناکات. بە ژمارە و پاسۆرد بچۆ ژوورەوە.'
                              : 'کامێرا کار ناکات. بە ناو بگەڕێ.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white, fontSize: 16),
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
                  border: Border.all(color: _wrong ? Colors.orangeAccent : Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(22),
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
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _wrong
                      ? widget.wrongHint ?? 'ئەمە QR ی کارتی چوونەژوورەوە نییە. QR ـەکەی سەر کارتەکەت بخەرە ناو چوارچێوەکە.'
                      : widget.hint ?? 'QR ـەکەی سەر کارتەکەت بخەرە ناو چوارچێوەکە.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(color: Colors.white, fontSize: 15.5, fontWeight: FontWeight.w700),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
