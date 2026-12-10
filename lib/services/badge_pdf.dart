// lib/services/badge_pdf.dart
//
// 🪪 باجی کرێکار بۆ چاپ: قەبارەی کارتی بانک (54×85.6 ملم، ستوونی)، ٩ باج لە هەر پەڕەیەکی A4 دا.
// ڕووی پێشەوە: لۆگۆ، وێنە، ناو، کار، تیم و ژمارە. ڕووی پشتەوە (یەکسانە بۆ هەمووان) لە پەڕەی دواتردا،
// بە ڕیزی پێچەوانە بۆ چاپی دوو ڕوو.
// ⚠️ QR ی چوونەژوورەوە لەسەر باج نییە: باج لە ملدایە و هەموو کەس دەیبینێت.
// QR ـی باج تەنها ژمارەی کارمەندە (KW:123) بۆ مەخزەن: نهێنی نییە و ناتوانرێت پێی بچیتە ژوورەوە.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'admin_tools.dart';

const _green = PdfColor.fromInt(0xFF14563C);
const _greenDark = PdfColor.fromInt(0xFF0B3326);
const _gold = PdfColor.fromInt(0xFFD9B45A);
const _muted = PdfColor.fromInt(0xFF5E7368);

class BadgeData {
  const BadgeData({required this.id, required this.name, required this.job, this.team = '', this.photo});

  final int id;
  final String name;
  final String job;
  final String team;
  final Uint8List? photo;

  /// ژمارەی کارمەند: KW-00123
  String get number => 'KW-${id.toString().padLeft(5, '0')}';

  /// QR ـی ناسینەوە بۆ مەخزەن
  String get qr => 'KW:$id';
}

class BadgePdf {
  BadgePdf._();

  static const _w = 54 * PdfPageFormat.mm, _h = 85.6 * PdfPageFormat.mm;
  static const _cols = 3, _rows = 3, _gap = 6 * PdfPageFormat.mm;

  static Future<Uint8List> build(List<BadgeData> badges, {int? year}) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo();
    final doc = pw.Document(theme: theme, title: 'باجی کرێکاران');
    final y = year ?? DateTime.now().year;

    pw.Widget frame(pw.Widget child) => pw.Container(
          width: _w,
          height: _h,
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: pw.BorderRadius.circular(3 * PdfPageFormat.mm),
            // هێڵی بڕین
            border: pw.Border.all(color: PdfColors.grey400, width: .4, style: pw.BorderStyle.dashed),
          ),
          child: pw.ClipRRect(
            horizontalRadius: 3 * PdfPageFormat.mm,
            verticalRadius: 3 * PdfPageFormat.mm,
            child: child,
          ),
        );

    pw.Widget front(BadgeData b) => frame(pw.Column(children: [
          // سەرپەڕەی سەوز
          pw.Container(
            height: 24 * PdfPageFormat.mm,
            width: double.infinity,
            decoration: const pw.BoxDecoration(
              gradient: pw.LinearGradient(colors: [_green, _greenDark], begin: pw.Alignment.topCenter, end: pw.Alignment.bottomCenter),
            ),
            padding: const pw.EdgeInsets.only(top: 6),
            child: pw.Column(children: [
              if (logo != null)
                pw.Container(
                  width: 30,
                  height: 30,
                  padding: const pw.EdgeInsets.all(2),
                  decoration: const pw.BoxDecoration(color: PdfColors.white, shape: pw.BoxShape.circle),
                  child: pw.Image(logo),
                ),
              pw.SizedBox(height: 3),
              pw.Text('ژینگەپارێزی کەلار',
                  style: pw.TextStyle(color: PdfColors.white, fontSize: 9, fontWeight: pw.FontWeight.bold)),
            ]),
          ),
          pw.Container(height: 1.6 * PdfPageFormat.mm, color: _gold),
          pw.SizedBox(height: 3 * PdfPageFormat.mm),
          // وێنە
          pw.Container(
            width: 24 * PdfPageFormat.mm,
            height: 29 * PdfPageFormat.mm,
            decoration: pw.BoxDecoration(
              borderRadius: pw.BorderRadius.circular(2 * PdfPageFormat.mm),
              border: pw.Border.all(color: _green, width: 1.2),
              color: const PdfColor.fromInt(0xFFF2F7F4),
            ),
            child: b.photo == null
                ? pw.Center(child: pw.Text('وێنە', style: const pw.TextStyle(color: _muted, fontSize: 8)))
                : pw.ClipRRect(
                    horizontalRadius: 1.8 * PdfPageFormat.mm,
                    verticalRadius: 1.8 * PdfPageFormat.mm,
                    child: pw.Image(pw.MemoryImage(b.photo!), fit: pw.BoxFit.cover),
                  ),
          ),
          pw.SizedBox(height: 2.5 * PdfPageFormat.mm),
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(horizontal: 6),
            child: pw.Text(b.name,
                textAlign: pw.TextAlign.center,
                maxLines: 2,
                style: pw.TextStyle(fontSize: b.name.length > 22 ? 9.5 : 11, fontWeight: pw.FontWeight.bold)),
          ),
          pw.SizedBox(height: 2),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
            decoration: pw.BoxDecoration(color: _green, borderRadius: pw.BorderRadius.circular(8)),
            child: pw.Text(b.job, style: pw.TextStyle(color: PdfColors.white, fontSize: 8, fontWeight: pw.FontWeight.bold)),
          ),
          if (b.team.isNotEmpty) ...[
            pw.SizedBox(height: 2),
            pw.Text(b.team, style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
          ],
          pw.Spacer(),
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.medium),
            data: b.qr,
            width: 14 * PdfPageFormat.mm,
            height: 14 * PdfPageFormat.mm,
            drawText: false,
          ),
          pw.SizedBox(height: 1.5),
          pw.Text(b.number, style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _green)),
          pw.SizedBox(height: 2),
          pw.Container(height: 1.6 * PdfPageFormat.mm, color: _gold),
        ]));

    pw.Widget back() => frame(pw.Padding(
          padding: const pw.EdgeInsets.all(8),
          child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
            if (logo != null) pw.Opacity(opacity: .9, child: pw.Image(logo, width: 46, height: 46)),
            pw.SizedBox(height: 6),
            pw.Text('ژینگەپارێزی کەلار', style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold, color: _green)),
            pw.SizedBox(height: 8),
            pw.Text(
              'ئەم کارتە تایبەتە بە کارمەندانی ژینگەپارێزی کەلار و لە کاتی کاردا هەڵدەگیرێت.',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 7.5),
            ),
            pw.SizedBox(height: 5),
            pw.Text(
              'ئەگەر دۆزرایەوە، تکایە بیگەڕێنەوە بۆ ژینگەپارێزی کەلار.',
              textAlign: pw.TextAlign.center,
              style: const pw.TextStyle(fontSize: 7.5, color: _muted),
            ),
            pw.SizedBox(height: 10),
            pw.Container(
              padding: const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: pw.BoxDecoration(border: pw.Border.all(color: _gold), borderRadius: pw.BorderRadius.circular(6)),
              child: pw.Text('ساڵی $y', style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: _green)),
            ),
          ]),
        ));

    const perPage = _cols * _rows;
    pw.Widget grid(List<pw.Widget> cells) => pw.Column(
          mainAxisAlignment: pw.MainAxisAlignment.center,
          children: [
            for (var r = 0; r < _rows; r++) ...[
              if (r > 0) pw.SizedBox(height: _gap),
              pw.Row(mainAxisAlignment: pw.MainAxisAlignment.center, children: [
                for (var c = 0; c < _cols; c++) ...[
                  if (c > 0) pw.SizedBox(width: _gap),
                  r * _cols + c < cells.length ? cells[r * _cols + c] : pw.SizedBox(width: _w, height: _h),
                ],
              ]),
            ],
          ],
        );

    for (var p = 0; p < badges.length; p += perPage) {
      final page = badges.sublist(p, (p + perPage).clamp(0, badges.length));
      final page0 = pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
        textDirection: pw.TextDirection.rtl,
        build: (_) => grid([for (final b in page) front(b)]),
      );
      doc.addPage(page0);
      // پشتەوە: هەر ڕیزێک پێچەوانە، تا لە چاپی دوو ڕوودا ڕێک لە پشتی هەمان باج بێت
      final backs = <pw.Widget>[];
      for (var r = 0; r < _rows; r++) {
        for (var c = _cols - 1; c >= 0; c--) {
          backs.add(r * _cols + c < page.length ? back() : pw.SizedBox(width: _w, height: _h));
        }
      }
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
        textDirection: pw.TextDirection.rtl,
        build: (_) => grid(backs),
      ));
    }
    return doc.save();
  }
}
