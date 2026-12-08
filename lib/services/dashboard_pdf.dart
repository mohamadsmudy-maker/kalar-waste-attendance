// lib/services/dashboard_pdf.dart
//
// 📄 ڕاپۆرتی ئامار بە PDF: ژمارەکانی مانگی هەڵبژێردراو، مووچە بەپێی پیشە،
// چارتی ژمارەی کرێکاران و مووچە بەپێی مانگ، و خشتەی هەموو مانگەکان.
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'admin_tools.dart';
import 'dashboard_data.dart';

const _green = PdfColor.fromInt(0xFF14563C); // سەوزی لۆگۆکە
const _deep = PdfColor.fromInt(0xFF0B3326);
const _mint = PdfColor.fromInt(0xFFE3F3E9);
const _muted = PdfColor.fromInt(0xFF5E7368);
const _line = PdfColor.fromInt(0xFFDCE5DF);

class DashboardPdf {
  DashboardPdf._();

  static String _num(num v, {int digits = 0}) {
    final s = v.toStringAsFixed(digits);
    final parts = s.split('.');
    final i = parts[0];
    final b = StringBuffer();
    for (var k = 0; k < i.length; k++) {
      if (k > 0 && (i.length - k) % 3 == 0) b.write(',');
      b.write(i[k]);
    }
    return parts.length > 1 && parts[1].replaceAll('0', '').isNotEmpty ? '$b.${parts[1]}' : b.toString();
  }

  static String _pct(double? r) => r == null ? '—' : '${(r * 100).round()}%';

  static PdfColor _c(int argb) => PdfColor.fromInt(argb);

  static Future<Uint8List> build(
    List<MonthSummary> months,
    MonthSummary sel, {
    required String Function(DateTime) monthName,
  }) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo();
    final doc = pw.Document(theme: theme);
    final w = sel.job('worker'), d = sel.job('driver');
    final title = '${monthName(sel.month)} ${sel.month.year}';
    final now = DateTime.now();

    pw.Widget kpi(String label, String value, String note, PdfColor color) => pw.Expanded(
          child: pw.Container(
            padding: const pw.EdgeInsets.all(10),
            decoration: pw.BoxDecoration(
              color: PdfColors.white,
              border: pw.Border.all(color: _line),
              borderRadius: pw.BorderRadius.circular(10),
            ),
            child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              pw.Text(label, style: const pw.TextStyle(fontSize: 9, color: _muted)),
              pw.SizedBox(height: 2),
              pw.Text(value, style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold, color: color)),
              pw.Text(note, style: const pw.TextStyle(fontSize: 8, color: _muted)),
            ]),
          ),
        );

    pw.Widget section(String t, String sub) => pw.Padding(
          padding: const pw.EdgeInsets.only(top: 14, bottom: 6),
          child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
            pw.Text(t, style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: _deep)),
            if (sub.isNotEmpty) pw.Text(sub, style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
          ]),
        );

    // مووچە بەپێی پیشە (لەگەڵ شریتی ڕێژە)
    final total = sel.salary;
    final salaryTable = pw.Column(children: [
      for (final (j, name, c) in dashJobs)
        if (sel.job(j).count > 0)
          pw.Padding(
            padding: const pw.EdgeInsets.symmetric(vertical: 3),
            child: pw.Row(children: [
              pw.SizedBox(width: 90, child: pw.Text(name, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10))),
              pw.SizedBox(
                  width: 55, child: pw.Text('${sel.job(j).count} کەس', style: const pw.TextStyle(fontSize: 9, color: _muted))),
              pw.Expanded(
                child: pw.Stack(children: [
                  pw.Container(height: 10, decoration: pw.BoxDecoration(color: _mint, borderRadius: pw.BorderRadius.circular(3))),
                  pw.Row(children: [
                    if (total > 0 && sel.job(j).salary > 0)
                      pw.Expanded(
                        flex: (sel.job(j).salary / total * 1000).round().clamp(1, 1000),
                        child: pw.Container(
                            height: 10,
                            decoration: pw.BoxDecoration(color: _c(c.toARGB32()), borderRadius: pw.BorderRadius.circular(3))),
                      ),
                    if (total > 0 && sel.job(j).salary < total)
                      pw.Expanded(flex: ((1 - sel.job(j).salary / total) * 1000).round().clamp(1, 1000), child: pw.SizedBox()),
                  ]),
                ]),
              ),
              pw.SizedBox(width: 8),
              pw.SizedBox(
                width: 95,
                child: pw.Text('${_num(sel.job(j).salary)} د.',
                    textAlign: pw.TextAlign.left, style: pw.TextStyle(fontWeight: pw.FontWeight.bold, fontSize: 10)),
              ),
              pw.SizedBox(
                width: 34,
                child: pw.Text(total == 0 ? '' : '${(sel.job(j).salary / total * 100).round()}%',
                    textAlign: pw.TextAlign.left, style: const pw.TextStyle(fontSize: 9, color: _muted)),
              ),
            ]),
          ),
      pw.Divider(color: _line),
      pw.Row(children: [
        pw.Expanded(child: pw.Text('کۆی گشتیی مووچەی هەموو ستاف', style: pw.TextStyle(fontWeight: pw.FontWeight.bold))),
        pw.Text('${_num(total)} دینار', style: pw.TextStyle(fontWeight: pw.FontWeight.bold, color: _green, fontSize: 12)),
      ]),
    ]);

    // چارتی ستوونی (بە Container)
    pw.Widget bars(List<(String, List<(double, PdfColor, String)>)> groups, {double height = 120}) {
      final max = groups.fold<double>(1, (a, g) => g.$2.fold<double>(a, (b, v) => v.$1 > b ? v.$1 : b));
      return pw.SizedBox(
        height: height + 34,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          for (final (label, vals) in groups)
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 4),
                child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
                  pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
                    for (final (v, c, t) in vals)
                      pw.Expanded(
                        child: pw.Padding(
                          padding: const pw.EdgeInsets.symmetric(horizontal: 1),
                          child: pw.Column(mainAxisSize: pw.MainAxisSize.min, children: [
                            pw.Text(t, style: const pw.TextStyle(fontSize: 6.5, color: _muted)),
                            pw.Container(height: (height * v / max).clamp(1, height), color: c),
                          ]),
                        ),
                      ),
                  ]),
                  pw.SizedBox(height: 3),
                  pw.Text(label, style: const pw.TextStyle(fontSize: 7.5)),
                ]),
              ),
            ),
        ]),
      );
    }

    // مووچە بەپێی مانگ (چینکراو)
    pw.Widget stacked() {
      final max = months.fold<double>(1, (a, m) => m.salary > a ? m.salary.toDouble() : a);
      const h = 120.0;
      return pw.SizedBox(
        height: h + 34,
        child: pw.Row(crossAxisAlignment: pw.CrossAxisAlignment.end, children: [
          for (final m in months)
            pw.Expanded(
              child: pw.Padding(
                padding: const pw.EdgeInsets.symmetric(horizontal: 6),
                child: pw.Column(mainAxisAlignment: pw.MainAxisAlignment.end, children: [
                  pw.Text('${_num(m.salary / 1e6, digits: 1)}م', style: const pw.TextStyle(fontSize: 6.5, color: _muted)),
                  for (final (j, _, c) in dashJobs.reversed)
                    if (m.job(j).salary > 0) pw.Container(height: h * m.job(j).salary / max, color: _c(c.toARGB32())),
                  pw.SizedBox(height: 3),
                  pw.Text(monthName(m.month), style: const pw.TextStyle(fontSize: 7.5)),
                ]),
              ),
            ),
        ]),
      );
    }

    pw.Widget legend(List<(String, PdfColor)> items) => pw.Row(children: [
          for (final (l, c) in items) ...[
            pw.Container(width: 8, height: 8, color: c),
            pw.SizedBox(width: 3),
            pw.Text(l, style: const pw.TextStyle(fontSize: 8)),
            pw.SizedBox(width: 10),
          ],
        ]);

    const head = pw.TextStyle(fontSize: 8, color: _muted);
    final table = pw.TableHelper.fromTextArray(
      headerStyle: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: PdfColors.white),
      headerDecoration: const pw.BoxDecoration(color: _green),
      cellStyle: const pw.TextStyle(fontSize: 8),
      cellAlignment: pw.Alignment.center,
      headerAlignment: pw.Alignment.center,
      oddRowDecoration: const pw.BoxDecoration(color: PdfColor.fromInt(0xFFF4F7F5)),
      headers: const [
        'مانگ', 'کرێکار', 'بەپێی ڕۆژ', 'ئامادەبوون', 'شۆفێر', 'بەپێی ڕۆژ',
        'مووچەی کرێکار', 'مووچەی شۆفێر', 'مووچەی چاودێر', 'مووچەی ستاف', 'کۆی مووچە',
      ],
      data: [
        for (final m in months.reversed)
          [
            '${monthName(m.month)} ${m.month.year}',
            '${m.job('worker').count}',
            _num(m.job('worker').equivalent, digits: 1),
            _pct(m.job('worker').rate),
            '${m.job('driver').count}',
            _num(m.job('driver').equivalent, digits: 1),
            for (final (j, _, _) in dashJobs) _num(m.job(j).salary),
            _num(m.salary),
          ],
      ],
    );

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.all(26),
        textDirection: pw.TextDirection.rtl,
        header: (_) => pw.Container(
          margin: const pw.EdgeInsets.only(bottom: 10),
          padding: const pw.EdgeInsets.only(bottom: 8),
          decoration: const pw.BoxDecoration(border: pw.Border(bottom: pw.BorderSide(color: _green, width: 1.5))),
          child: pw.Row(children: [
            if (logo != null) pw.Image(logo, width: 38, height: 38),
            pw.SizedBox(width: 8),
            pw.Expanded(
              child: pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
                pw.Text('ڕاپۆرتی ئامار — $title',
                    style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold, color: _deep)),
                pw.Text('ژینگەپارێزی کەلار • بەڕێوەبەرایەتی خۆڵ و خاشاکی کەلار',
                    style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
              ]),
            ),
            pw.Text('${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}',
                style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
          ]),
        ),
        footer: (ctx) => pw.Align(
          alignment: pw.Alignment.center,
          child: pw.Text('${ctx.pageNumber} / ${ctx.pagesCount}', style: head),
        ),
        build: (_) => [
          pw.Row(children: [
            kpi('کرێکار', '${w.count}', '${_num(w.equivalent, digits: 1)} بەپێی ڕۆژی هاتن', _green),
            pw.SizedBox(width: 6),
            kpi('شۆفێر', '${d.count}', '${_num(d.equivalent, digits: 1)} بەپێی ڕۆژی هاتن', PdfColor.fromInt(0xFF2D6BCF)),
            pw.SizedBox(width: 6),
            kpi('ئامادەبوونی کرێکاران', _pct(w.rate), '${_num(w.days)} ڕۆژ ÷ 30', PdfColor.fromInt(0xFFE0651C)),
            pw.SizedBox(width: 6),
            kpi('کۆی مووچە', '${_num(total / 1e6, digits: 1)} ملیۆن', 'دینار', PdfColor.fromInt(0xFF7B3FB5)),
          ]),
          section('مووچە بەپێی هەموو ستاف', 'کرێکار، شۆفێر، چاودێر و ستافی ئیدارە — $title'),
          salaryTable,
          section('ژمارەی کرێکاران بەپێی مانگ', 'ژمارەی کەس لە لیست، و ژمارەیان بەپێی ڕۆژی هاتن (ڕۆژ ÷ 30)'),
          legend([('لە لیست', const PdfColor.fromInt(0xFFB9D9C6)), ('بەپێی ڕۆژی هاتن', _green)]),
          pw.SizedBox(height: 4),
          bars([
            for (final m in months)
              (
                monthName(m.month),
                [
                  (m.job('worker').count.toDouble(), const PdfColor.fromInt(0xFFB9D9C6), '${m.job('worker').count}'),
                  (m.job('worker').equivalent, _green, _num(m.job('worker').equivalent)),
                ]
              ),
          ]),
          section('مووچە بەپێی مانگ و پیشە', 'م = ملیۆن دینار'),
          legend([for (final (_, n, c) in dashJobs) (n, _c(c.toARGB32()))]),
          pw.SizedBox(height: 4),
          stacked(),
          section('خشتەی مانگەکان', ''),
          table,
          pw.SizedBox(height: 10),
          pw.Text(
            'تێبینی: «بەپێی ڕۆژی هاتن» = کۆی ڕۆژانی کاری هەمووان ÷ 30. ژمارەکان لە لیستی مووچەوەن.',
            style: head,
          ),
        ],
      ),
    );
    return doc.save();
  }
}
