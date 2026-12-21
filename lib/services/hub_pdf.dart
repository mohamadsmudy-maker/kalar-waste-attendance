// lib/services/hub_pdf.dart
//
// 📄 ڕاپۆرتی مانگانەی بەڕێوەبەر: هەموو پەیجی «ڕاپۆرتەکان» لە یەک PDF دا —
// ژمارە سەرەکییەکان، «پێویستە ئاگادار بیت»، و خشتەکان (تیم، غیاب، گاز، سکاڵا …).
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'admin_tools.dart';
import 'pdf_palette.dart';

/// ژمارەیەکی سەرەکی
class HubPdfKpi {
  const HubPdfKpi(this.label, this.value, [this.note = '']);
  final String label, value, note;
}

/// خشتەیەک: ناونیشان، سەرەکان و ڕیزەکان
class HubPdfTable {
  const HubPdfTable(this.title, this.head, this.rows, {this.note = ''});
  final String title, note;
  final List<String> head;
  final List<List<String>> rows;
}

class HubPdf {
  HubPdf._();

  static Future<Uint8List> build({
    required String period,
    required List<HubPdfKpi> kpis,
    String heading = 'ڕاپۆرتی بەڕێوەبەر',
    List<String> attention = const [],
    List<HubPdfTable> tables = const [],
  }) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo();
    final doc = pw.Document(theme: theme, title: '$heading — $period');
    final now = DateTime.now();
    const deep = PdfPalette.deep,
        muted = PdfPalette.muted,
        line = PdfPalette.line;
    const mint = PdfColor.fromInt(0xFFE3F3E9);

    pw.Widget kpi(HubPdfKpi k) => pw.Container(
      width: 123,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        border: pw.Border.all(color: line),
        borderRadius: pw.BorderRadius.circular(8),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            k.label,
            style: const pw.TextStyle(fontSize: 8.5, color: muted),
          ),
          pw.SizedBox(height: 2),
          pw.Text(
            k.value,
            style: pw.TextStyle(
              fontSize: 14,
              fontWeight: pw.FontWeight.bold,
              color: deep,
            ),
          ),
          if (k.note.isNotEmpty)
            pw.Text(
              k.note,
              style: const pw.TextStyle(fontSize: 7.5, color: muted),
            ),
        ],
      ),
    );

    pw.Widget title(String t, [String note = '']) => pw.Padding(
      padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Text(
            t,
            style: pw.TextStyle(
              fontSize: 12.5,
              fontWeight: pw.FontWeight.bold,
              color: deep,
            ),
          ),
          if (note.isNotEmpty)
            pw.Text(note, style: const pw.TextStyle(fontSize: 8, color: muted)),
        ],
      ),
    );

    // خشتەی pdf هەمیشە چەپ بۆ ڕاستە: ستوونەکان پێچەوانە دەکرێنەوە تا یەکەم ستوون لە لای ڕاست بێت
    pw.Widget table(HubPdfTable t) => pw.TableHelper.fromTextArray(
      headers: t.head.reversed.toList(),
      data: [for (final r in t.rows) r.reversed.toList()],
      border: pw.TableBorder.all(color: line, width: .5),
      headerDecoration: const pw.BoxDecoration(color: mint),
      headerStyle: pw.TextStyle(
        fontWeight: pw.FontWeight.bold,
        fontSize: 9,
        color: deep,
      ),
      cellStyle: const pw.TextStyle(fontSize: 8.5),
      cellAlignment: pw.Alignment.centerRight,
      headerAlignment: pw.Alignment.centerRight,
      cellPadding: const pw.EdgeInsets.symmetric(horizontal: 5, vertical: 3),
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 24, 28, 28),
        textDirection: pw.TextDirection.rtl,
        header: (_) => pw.Container(
          padding: const pw.EdgeInsets.only(bottom: 8),
          margin: const pw.EdgeInsets.only(bottom: 6),
          decoration: const pw.BoxDecoration(
            border: pw.Border(bottom: pw.BorderSide(color: deep, width: 1.4)),
          ),
          child: pw.Row(
            children: [
              if (logo != null) pw.Image(logo, width: 36, height: 36),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(
                      '$heading — $period',
                      style: pw.TextStyle(
                        fontSize: 15,
                        fontWeight: pw.FontWeight.bold,
                        color: deep,
                      ),
                    ),
                    pw.Text(
                      'پرۆژەی کۆکردنەوەی خۆڵ و خاشاکی کەلار',
                      style: const pw.TextStyle(fontSize: 9, color: muted),
                    ),
                  ],
                ),
              ),
              pw.Text(
                '${now.year}/${now.month}/${now.day}',
                style: const pw.TextStyle(fontSize: 9, color: muted),
              ),
            ],
          ),
        ),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.center,
          child: pw.Text(
            'پەڕەی ${ctx.pageNumber} لە ${ctx.pagesCount}',
            style: const pw.TextStyle(fontSize: 8, color: muted),
          ),
        ),
        build: (_) => [
          pw.Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final k in kpis) kpi(k)],
          ),
          if (attention.isNotEmpty) ...[
            title('پێویستە ئاگادار بیت'),
            for (final a in attention)
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 2),
                child: pw.Row(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Container(
                      width: 5,
                      height: 5,
                      margin: const pw.EdgeInsets.only(top: 4, left: 6),
                      decoration: const pw.BoxDecoration(
                        color: PdfPalette.brand,
                        shape: pw.BoxShape.circle,
                      ),
                    ),
                    pw.Expanded(
                      child: pw.Text(
                        a,
                        style: const pw.TextStyle(fontSize: 9.5),
                      ),
                    ),
                  ],
                ),
              ),
          ],
          for (final t in tables)
            if (t.rows.isNotEmpty) ...[title(t.title, t.note), table(t)],
        ],
      ),
    );
    return doc.save();
  }
}
