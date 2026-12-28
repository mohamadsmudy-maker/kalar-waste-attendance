import 'package:barcode/barcode.dart';
import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_window.dart';

/// QR ـی ناسنامەی کارمەند: «KW:123». هەمان کۆدی سەر باجی چاپکراوە.
/// تەنها بۆ کەرەستەی مەخزەن و وەرگرتنی مووچەیە. گاز و وەرشە QR ـی ئۆتۆمبێلیان دەوێت (KV)، کە لای شۆفێرەکەیە.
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
  Widget build(BuildContext context) => QrTile(
        inkKey: const ValueKey('identity-qr-tile'),
        data: identityCode(workerId),
        title: 'QR ـی ناسنامەکەم',
        text: 'بۆ وەرگرتنی جل و کەرەستە لە مەخزەن، و مووچە نیشانی بدە',
        code: identityNumber(workerId),
        onTap: () => showIdentityQr(context, workerId: workerId, name: name, sub: sub),
      );
}

/// کارتی QR (کرێکار و ئۆتۆمبێل): وێنەی بچووک، بۆ چییە و کۆدەکەی
class QrTile extends StatelessWidget {
  const QrTile({
    super.key,
    this.inkKey,
    required this.data,
    required this.title,
    required this.text,
    required this.code,
    required this.onTap,
    this.accent,
  });

  final Key? inkKey;
  final String data, title, text, code;
  final VoidCallback onTap;

  /// لێواری دیار بۆ ئەوەی ئێستا پێویستە
  final Color? accent;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            side: BorderSide(color: accent ?? AppColors.line, width: accent == null ? 1 : 1.6)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: inkKey,
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                padding: const EdgeInsets.all(6),
                // هەمیشە سپی: لە دۆخی تاریکیشدا QR ـەکە دیارە
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: AppColors.line),
                ),
                child: QrImage(data, size: 54),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  const SizedBox(height: 2),
                  Text(text, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  const SizedBox(height: 2),
                  Text(code,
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

/// QR ـی ناسنامە بە گەورەیی (بۆ ئەوەی مەخزەندار بە ئاسانی سکانی بکات).
/// [onVehicle]: شۆفێر لە هەمان شوێنەوە دەچێتە QR ـی ئۆتۆمبێلەکەی، چونکە گاز و وەرشە ئەوەیان دەوێت.
Future<void> showIdentityQr(
  BuildContext context, {
  required int workerId,
  required String name,
  String sub = '',
  VoidCallback? onVehicle,
}) =>
    showQrWindow(
      context,
      title: name,
      subtitle: sub,
      icon: Icons.badge_rounded,
      data: identityCode(workerId),
      code: identityNumber(workerId),
      note: 'لە مەخزەن بۆ وەرگرتنی کەرەستە، و لە کاتی وەرگرتنی مووچەدا نیشانی بدە. '
          'بۆ گاز، وەرشە و چوونەژوورەوە بەکار نایەت.',
      footer: onVehicle == null
          ? null
          : (c) => FilledButton.icon(
                key: const Key('qr-to-vehicle'),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                onPressed: () {
                  Navigator.pop(c);
                  onVehicle();
                },
                icon: const Icon(Icons.local_shipping_rounded),
                label: const Text('QR ـی ئۆتۆمبێل (گاز و وەرشە)', textAlign: TextAlign.center),
              ),
    );

/// پەنجەرەی هاوبەشی QR (کرێکار و ئۆتۆمبێل)
Future<void> showQrWindow(
  BuildContext context, {
  required String title,
  required String data,
  required String code,
  required String note,
  String? subtitle,
  IconData icon = Icons.qr_code_2_rounded,
  Key? contentKey,
  WidgetBuilder? footer,
}) =>
    showAppWindow<void>(
      context,
      maxWidth: 480,
      (c) => AppWindow(
        title: title,
        subtitle: subtitle,
        icon: icon,
        contentKey: contentKey,
        footer: footer?.call(c),
        children: [
          Center(
            child: LayoutBuilder(builder: (context, b) {
              final s = (b.maxWidth - 60).clamp(160.0, 280.0);
              return Container(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 14),
                // هەمیشە سپی: لە دۆخی تاریکیشدا سکانەر دەیخوێنێتەوە
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(26),
                  border: Border.all(color: AppColors.gold, width: 2),
                  boxShadow: AppColors.softShadow,
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  QrImage(data, size: s),
                  const SizedBox(height: 12),
                  Text(code,
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                          fontSize: AppText.h2,
                          fontWeight: FontWeight.w900,
                          letterSpacing: 1.5,
                          color: AppColors.brandDeep)),
                ]),
              );
            }),
          ),
          const SizedBox(height: 16),
          AppWindowNote(note),
        ],
      ),
    );
