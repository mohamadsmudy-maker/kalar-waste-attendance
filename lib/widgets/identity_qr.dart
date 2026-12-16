import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_sheet.dart';

/// QR ـی ناسنامەی کارمەند: «KW:123». هەمان کۆدی سەر باجی چاپکراوە.
/// تەنها ناسنامەیە (بۆ مەخزەن و وەرشە)؛ بۆ چوونەژوورەوە بەکار نایەت.
String identityCode(int workerId) => 'KW:$workerId';

/// ژمارەی کارمەند بۆ خوێندنەوە: KW-00123
String identityNumber(int workerId) => 'KW-${workerId.toString().padLeft(5, '0')}';

/// وێنەی QR (بێ پاکێجی دەرەکی: هەمان کتێبخانەی PDF ـەکان)
class QrImage extends StatelessWidget {
  const QrImage(this.data, {super.key, this.size = 200, this.color = Colors.black});

  final String data;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _QrPainter(data, color)),
      );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data, this.color);

  final String data;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = color;
    final els = Barcode.qrCode(errorCorrectLevel: BarcodeQRCorrectionLevel.medium)
        .make(data, width: size.width, height: size.height, drawText: false);
    for (final e in els) {
      if (e is BarcodeBar && e.black) {
        // کەمێک گەورەتر بۆ ئەوەی هێڵی سپی لە نێوان چوارگۆشەکاندا دەرنەکەوێت
        canvas.drawRect(Rect.fromLTWH(e.left, e.top, e.width + .4, e.height + .4), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data || old.color != color;
}

/// کارتی بچووک: «QR ـی ناسنامەکەم» ← دەستلێدان: گەورە دەبێت
class IdentityQrTile extends StatelessWidget {
  const IdentityQrTile({super.key, required this.workerId, required this.name, this.sub = ''});

  final int workerId;
  final String name, sub;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl), side: BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const ValueKey('identity-qr-tile'),
          onTap: () => showIdentityQr(context, workerId: workerId, name: name, sub: sub),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.line),
                ),
                child: QrImage(identityCode(workerId), size: 54),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('QR ـی ناسنامەکەم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  const SizedBox(height: 2),
                  Text('بۆ وەرگرتنی گاز، جل و کەرەستە لە مەخزەن نیشانی بدە',
                      style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  const SizedBox(height: 2),
                  Text(identityNumber(workerId),
                      textDirection: TextDirection.ltr,
                      style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.brand)),
                ]),
              ),
              Icon(Icons.open_in_full_rounded, color: AppColors.brand, size: 20),
            ]),
          ),
        ),
      );
}

/// QR ـی ناسنامە بە گەورەیی (بۆ ئەوەی مەخزەندار بە ئاسانی سکانی بکات)
Future<void> showIdentityQr(BuildContext context, {required int workerId, required String name, String sub = ''}) =>
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(name,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w800)),
              if (sub.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(sub, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, b) {
                  final s = (b.maxWidth - 40).clamp(160.0, 300.0);
                  return Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: AppColors.gold, width: 2),
                    ),
                    child: QrImage(identityCode(workerId), size: s),
                  );
                },
              ),
              const SizedBox(height: 12),
              Text(identityNumber(workerId),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontSize: AppText.h2, fontWeight: FontWeight.w900, letterSpacing: 1.5, color: AppColors.brand)),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Row(children: [
                  Icon(Icons.info_outline_rounded, color: AppColors.brand, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ئەمە تەنها ناسنامەیە، بۆ ئەوەی مەخزەندار شتەکان لەسەر تۆ تۆمار بکات. '
                      'بۆ چوونەژوورەوە بەکار نایەت.',
                      style: TextStyle(fontSize: AppText.sm, height: 1.5),
                    ),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
