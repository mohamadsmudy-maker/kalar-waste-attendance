// lib/services/attendance_pdf_service.dart
//
// 📄 ڕاپۆرتی مانگانەی ئامادەنەبوون و مووچەی کرێکاران بە PDF.
import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'attendance_service.dart';
import 'features.dart';
import 'file_export.dart';

class AttendancePdfService {
  AttendancePdfService._();

  static const _green = PdfColor.fromInt(0xFF14563C); // سەوزی لۆگۆکە

  /// هەمان فۆنتی کوردیی هەموو PDF ـەکانی تر (لەناو ئەپەکەدایە، بێ ئینتەرنێتیش).
  /// Noto Naskh ـی Google پیتەکانی وەک ڕ، ێ، ۆ و ە ی تێک دەدا و پێویستی بە ئینتەرنێت بوو.
  static Future<(pw.Font, pw.Font)> _fonts() async => (
        pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Regular.ttf')),
        pw.Font.ttf(await rootBundle.load('assets/fonts/Vazirmatn-Bold.ttf')),
      );

  static Future<void> share({
    required DateTime month,
    required List<AttReportRow> rows,
    required String Function(String) teamName,
    required String Function(String) shiftName,
    required String title,
  }) async {
    final (font, bold) = await _fonts();
    final ym = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    String m(num v) => AttendanceService.money(v);
    num sum(num Function(AttReportRow) f) => rows.fold<num>(0, (a, r) => a + f(r));

    final headers = ['#', 'ناو', 'تیم', 'شەفت', 'مووچە', 'ئامادە', 'ئامادەنەبوون', 'مۆڵەت', 'لێبڕینی ئامادەنەبوون', 'لێبڕین', 'ئیزافی', 'کۆتایی'];
    final data = [
      for (var i = 0; i < rows.length; i++)
        [
          '${i + 1}',
          rows[i].name,
          teamName(rows[i].team),
          // ڕیزی ئیشی شەفت: ناونیشانی کارەکەشی
          rows[i].isShiftWork ? '${shiftName(rows[i].shift)} • ${rows[i].workTitle}' : shiftName(rows[i].shift),
          m(rows[i].salary),
          '${rows[i].daysPresent}',
          '${rows[i].daysAbsent}',
          '${rows[i].daysLeave}',
          m(rows[i].absenceDeduction),
          m(rows[i].deductions),
          m(rows[i].overtime),
          m(rows[i].net),
        ],
      [
        '',
        'کۆ',
        '',
        '',
        m(sum((r) => r.salary)),
        '',
        '',
        '',
        m(sum((r) => r.absenceDeduction)),
        m(sum((r) => r.deductions)),
        m(sum((r) => r.overtime)),
        m(sum((r) => r.net)),
      ],
    ];

    final doc = pw.Document();
    doc.addPage(pw.MultiPage(
      pageFormat: PdfPageFormat.a4.landscape,
      textDirection: pw.TextDirection.rtl,
      theme: pw.ThemeData.withFont(base: font, bold: bold),
      margin: const pw.EdgeInsets.all(24),
      header: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
        pw.Text('ژینگەپارێزی کەلار',
            style: pw.TextStyle(font: bold, fontSize: 16, color: _green)),
        pw.Text('ڕاپۆرتی ئامادەنەبوون و مووچەی مانگی $ym — $title', style: pw.TextStyle(font: bold, fontSize: 13)),
        pw.Text('مووچەی ڕۆژێک = مووچەی مانگانە ÷ 30. کۆتایی بۆ نزیکترین 250 دینار خڕ دەکرێتەوە (مووچەی دۆلاری نا).',
            style: const pw.TextStyle(fontSize: 9)),
        pw.SizedBox(height: 8),
      ]),
      footer: (c) => pw.Align(
        alignment: pw.Alignment.centerLeft,
        child: pw.Text('${c.pageNumber} / ${c.pagesCount}', style: const pw.TextStyle(fontSize: 9)),
      ),
      build: (_) => [
        pw.TableHelper.fromTextArray(
          headers: headers.reversed.toList(),
          data: [for (final r in data) r.reversed.toList()],
          headerStyle: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white),
          headerDecoration: const pw.BoxDecoration(color: _green),
          cellStyle: const pw.TextStyle(fontSize: 9),
          cellAlignment: pw.Alignment.center,
          oddRowDecoration: const pw.BoxDecoration(color: PdfColors.grey100),
        ),
      ],
    ));

    await exportFile(await doc.save(), 'attendance_$ym.pdf', mime: 'application/pdf');
  }

  // ── ڕۆژژمێری کرێکارێک ───────────────────────────────────────────────

  static const _weekDays = ['شەممە', 'یەکشەممە', 'دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی'];
  static const _statusNames = {'present': 'ئامادە', 'absent': 'ئامادەنەبوون', 'leave': 'مۆڵەت', 'none': '—'};
  static const _endReasons = {'sick': 'نەخۆشی', 'personal': 'کاری تایبەت', 'other': 'هۆکاری تر'};

  static PdfColor _statusColor(String s) => switch (s) {
        'present' => const PdfColor.fromInt(0xFFD1FAE5),
        'absent' => const PdfColor.fromInt(0xFFFEE2E2),
        'leave' => const PdfColor.fromInt(0xFFDBEAFE),
        _ => PdfColors.white,
      };

  /// [months]: مانگ ← ڕۆژەکان (هەر مانگێک لاپەڕەیەک)
  static Future<void> shareWorkerCalendar({
    required String name,
    required String teamName,
    required Map<DateTime, List<DayStatus>> months,
    required String Function(String) shiftName,
    required String title,
  }) async {
    final (font, bold) = await _fonts();
    final doc = pw.Document();

    for (final entry in months.entries) {
      final month = entry.key;
      final days = entry.value;
      final shifts = <String>{for (final d in days) d.shift}.toList();
      final dates = <DateTime>{for (final d in days) d.day}.toList()..sort();
      DayStatus? at(DateTime day, String shift) =>
          days.where((d) => d.day == day && d.shift == shift).firstOrNull;

      final headers = [
        'بەروار',
        'ڕۆژ',
        for (final s in shifts) shiftName(s),
        'تێبینی',
      ];
      final rows = <pw.TableRow>[
        pw.TableRow(
          decoration: const pw.BoxDecoration(color: _green),
          children: [
            for (final h in headers.reversed)
              pw.Padding(
                padding: const pw.EdgeInsets.all(3),
                child: pw.Text(h,
                    textAlign: pw.TextAlign.center, style: pw.TextStyle(font: bold, fontSize: 9, color: PdfColors.white)),
              ),
          ],
        ),
      ];
      for (final day in dates) {
        final cells = <pw.Widget>[];
        final notes = <String>[];
        cells.add(pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text(AttendanceService.dmy(day), style: const pw.TextStyle(fontSize: 8.5))));
        cells.add(pw.Padding(
            padding: const pw.EdgeInsets.all(2),
            child: pw.Text(_weekDays[(day.weekday + 1) % 7], style: const pw.TextStyle(fontSize: 8.5))));
        for (final s in shifts) {
          final d = at(day, s);
          final st = d?.status ?? 'none';
          if (d != null && d.bySaturday) {
            notes.add('${shifts.length > 1 ? '${shiftName(s)}: ' : ''}${d.saturdayNote}');
          }
          if (d != null && d.endedEarly) {
            notes.add('${shifts.length > 1 ? '${shiftName(s)}: ' : ''}زوو ڕۆیشت'
                '${d.endReason == null ? '' : ' (${_endReasons[d.endReason] ?? ''})'}');
          }
          cells.add(pw.Container(
            color: _statusColor(st),
            padding: const pw.EdgeInsets.all(2),
            child: pw.Text(_statusNames[st] ?? st, textAlign: pw.TextAlign.center, style: pw.TextStyle(font: bold, fontSize: 8.5)),
          ));
        }
        cells.add(pw.Padding(padding: const pw.EdgeInsets.all(2), child: pw.Text(notes.join('، '), style: const pw.TextStyle(fontSize: 8))));
        rows.add(pw.TableRow(children: cells.reversed.toList()));
      }

      String summary(String shift) {
        final list = days.where((d) => d.shift == shift);
        int n(String st) => list.where((d) => d.status == st).length;
        final early = list.where((d) => d.endedEarly).length;
        return '${shifts.length > 1 ? '${shiftName(shift)}: ' : ''}ئامادە ${n('present')} • ئامادەنەبوون ${n('absent')} • مۆڵەت ${n('leave')}'
            '${early > 0 ? ' • زوو ڕۆیشت $early' : ''}';
      }

      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: font, bold: bold),
        margin: const pw.EdgeInsets.all(22),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          pw.Text('ژینگەپارێزی کەلار', style: pw.TextStyle(font: bold, fontSize: 13, color: _green)),
          pw.Text('ئامادەنەبوونی $name — مانگی ${month.month} / ${month.year}', style: pw.TextStyle(font: bold, fontSize: 14)),
          if (teamName.isNotEmpty) pw.Text(teamName, style: const pw.TextStyle(fontSize: 10)),
          pw.SizedBox(height: 4),
          for (final s in shifts) pw.Text(summary(s), style: pw.TextStyle(font: bold, fontSize: 10)),
          pw.SizedBox(height: 6),
          pw.Table(
            border: pw.TableBorder.all(color: PdfColors.grey400, width: 0.5),
            children: rows,
          ),
        ]),
      ));
    }

    final safe = name.replaceAll(RegExp(r'[^\w؀-ۿ]+'), '_');
    await exportFile(await doc.save(), 'ghiyabat_${safe}_$title.pdf'.replaceAll(' ', '_'), mime: 'application/pdf');
  }

  // ── خشتەی ئامادەنەبوونی هەموو کرێکاران ────────────────────────────────────

  static const _markPresent = PdfColor.fromInt(0xFF15803D);
  static const _markAbsent = PdfColor.fromInt(0xFFDC2626);
  static const _markLeave = PdfColor.fromInt(0xFFEA580C);
  static const _markMoved = PdfColor.fromInt(0xFF2563EB);

  static String _hex(PdfColor c) => c.toHex().substring(0, 7);

  /// نیشانەی ڕۆژ وەک لیستی Excel، بە SVG (فۆنتی PDF ـەکە ✓ ✗ ⇄ ی نییە)
  static pw.Widget? _mark(String code, double size) {
    final svg = switch (code) {
      'P' => '<path d="M3 10.5 L8 15.5 L17 5" fill="none" stroke="${_hex(_markPresent)}" stroke-width="2.6" stroke-linecap="round" stroke-linejoin="round"/>',
      'A' => '<path d="M4.5 4.5 L15.5 15.5 M15.5 4.5 L4.5 15.5" fill="none" stroke="${_hex(_markAbsent)}" stroke-width="2.6" stroke-linecap="round"/>',
      'L' => '<circle cx="10" cy="10" r="5" fill="${_hex(_markLeave)}"/>',
      'T' => '<path d="M3 7 H16 M12.5 3.5 L16 7 L12.5 10.5 M17 13 H4 M7.5 9.5 L4 13 L7.5 16.5" fill="none" stroke="${_hex(_markMoved)}" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"/>',
      _ => null,
    };
    if (svg == null) return null;
    return pw.SizedBox(
      width: size,
      height: size,
      child: pw.SvgImage(svg: '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20">$svg</svg>'),
    );
  }

  static const _shortDays = ['شە', 'یە', 'دو', 'سێ', 'چو', 'پێ', 'هە'];

  /// A4 ی ئاسۆیی: ناو لە ڕاست، ڕۆژەکان لە ١ەوە لە ڕاستەوە بۆ چەپ، هەر ڕۆژێک چوارگۆشەیەکی ڕەنگاوڕەنگ.
  static Future<void> shareMonthGrid({
    required DateTime month,
    required List<MonthGridRow> rows,
    required String Function(String) shiftName,
    required String title,
    bool showShift = false,
    String fileSuffix = '',
  }) async {
    final bytes = await buildMonthGrid(
      month: month,
      rows: rows,
      shiftName: shiftName,
      title: title,
      showShift: showShift,
      font: (await _fonts()).$1,
      bold: (await _fonts()).$2,
    );
    final ym = '${month.year}-${month.month.toString().padLeft(2, '0')}';
    await exportFile(bytes, 'ghiyabat_$ym${fileSuffix.isEmpty ? '' : '_$fileSuffix'}.pdf', mime: 'application/pdf');
  }

  /// PDF ـەکە دروست دەکات (بۆ تاقیکردنەوەش بەکاردێت)
  static Future<Uint8List> buildMonthGrid({
    required DateTime month,
    required List<MonthGridRow> rows,
    required String Function(String) shiftName,
    required String title,
    required pw.Font font,
    required pw.Font bold,
    bool showShift = false,
    int rowsPerPage = 35,
  }) async {
    final doc = pw.Document();
    final days = DateTime(month.year, month.month + 1, 0).day;
    final dayList = [for (var d = 1; d <= days; d++) d];
    int weekIdx(int d) => (DateTime(month.year, month.month, d).weekday + 1) % 7;
    bool friday(int d) => weekIdx(d) == 6;

    // پانی ستوونەکان (لە چەپەوە بۆ ڕاست): کۆکان، ڕۆژ N…1، ناو، #
    const totalW = 24.0, dayW = 17.0, nameW = 140.0, numW = 22.0;
    final widths = <int, pw.TableColumnWidth>{
      for (var i = 0; i < 3; i++) i: const pw.FixedColumnWidth(totalW),
      for (var i = 0; i < days; i++) 3 + i: const pw.FixedColumnWidth(dayW),
      3 + days: const pw.FixedColumnWidth(nameW),
      4 + days: const pw.FixedColumnWidth(numW),
    };

    pw.Widget txt(String t, {double size = 7.5, bool b = false, PdfColor? color, pw.TextAlign align = pw.TextAlign.center}) =>
        pw.Text(t, textAlign: align, style: pw.TextStyle(font: b ? bold : font, fontSize: size, color: color));

    // وەک لیستی Excel: ✓ ✗ ● ⇄ و «ز» (فۆنتەکە ✓ ✗ ی نییە، بۆیە دەکێشرێن)
    pw.Widget cell(String code, bool early, bool fri) => pw.Container(
          height: 13,
          color: fri ? PdfColors.grey200 : null,
          alignment: pw.Alignment.center,
          child: early
              ? txt('ز', b: true, size: 8, color: _markAbsent)
              : _mark(code, 9),
        );

    pw.TableRow header() => pw.TableRow(
          decoration: const pw.BoxDecoration(color: _green),
          children: [
            txt('مۆڵەت', b: true, color: PdfColors.white, size: 7),
            txt('نەهاتوو', b: true, color: PdfColors.white, size: 7),
            txt('ئامادە', b: true, color: PdfColors.white, size: 7),
            for (final d in dayList.reversed)
              pw.Column(children: [
                txt('$d', b: true, color: PdfColors.white, size: 7.5),
                txt(_shortDays[weekIdx(d)], color: PdfColors.white, size: 5.5),
              ]),
            txt('ناو', b: true, color: PdfColors.white, size: 8.5),
            txt('#', b: true, color: PdfColors.white, size: 8),
          ],
        );

    pw.Widget legend() {
      pw.Widget item(pw.Widget m, String t) => pw.Row(mainAxisSize: pw.MainAxisSize.min, children: [
            pw.SizedBox(width: 11, height: 11, child: pw.Center(child: m)),
            pw.SizedBox(width: 3),
            txt(t, size: 8.5),
            pw.SizedBox(width: 12),
          ]);
      return pw.Row(mainAxisAlignment: pw.MainAxisAlignment.start, children: [
        item(_mark('P', 10)!, 'ئامادە'),
        item(_mark('A', 10)!, 'ئامادەنەبوون'),
        item(_mark('L', 10)!, 'مۆڵەت'),
        item(_mark('T', 10)!, 'لە تیمی تر'),
        item(txt('ز', b: true, size: 9, color: _markAbsent), 'زوو ڕۆیشت'),
        item(pw.SizedBox(), 'بەتاڵ = تۆمار نییە'),
        txt(
            FeatureService.current.value.saturdayTakesFriday
                ? 'هەینی: بەپێی هاتن و نەهاتنی شەممەی دوای'
                : 'هەینی: ئامادە ئەگەر شەممەی دوای هاتبێت',
            size: 8.5),
      ]);
    }

    final pages = <List<MonthGridRow>>[
      for (var i = 0; i < rows.length; i += rowsPerPage) rows.sublist(i, (i + rowsPerPage).clamp(0, rows.length)),
    ];
    if (pages.isEmpty) pages.add(const []);
    var n = 0;
    for (var p = 0; p < pages.length; p++) {
      final chunk = pages[p];
      final tableRows = <pw.TableRow>[header()];
      for (final r in chunk) {
        n++;
        // جێگرەوە: ناوی تیمی خۆی لە تەنیشت ناوەکەیە
        final tags = [if (showShift) shiftName(r.shift), ?r.borrowedFrom];
        final label = tags.isEmpty ? r.name : '${r.name} (${tags.join('، ')})';
        tableRows.add(pw.TableRow(
          decoration: pw.BoxDecoration(color: n.isEven ? PdfColors.grey50 : PdfColors.white),
          children: [
            txt('${r.count('L')}', b: true, color: PdfColors.blue800),
            txt('${r.count('A')}', b: true, color: PdfColors.red800),
            txt('${r.count('P')}', b: true, color: PdfColors.green800),
            for (final d in dayList.reversed) cell(r.code(d), r.early.contains(d), friday(d)),
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(horizontal: 3),
              child: txt(label, size: 8, align: pw.TextAlign.right),
            ),
            txt('$n', size: 7.5),
          ],
        ));
      }
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4.landscape,
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: font, bold: bold),
        margin: const pw.EdgeInsets.fromLTRB(16, 16, 16, 14),
        build: (_) => pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
          // ڕاست بۆ چەپ: ناونیشان لە ڕاست، ژمارەی لاپەڕە لە چەپ
          pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
            pw.Column(crossAxisAlignment: pw.CrossAxisAlignment.start, children: [
              txt('ژینگەپارێزی کەلار', b: true, size: 11, color: _green),
              txt('ئامادەنەبوونی مانگی ${month.month} / ${month.year} — $title', b: true, size: 12.5),
            ]),
            txt('لاپەڕە ${p + 1} / ${pages.length}', size: 8),
          ]),
          pw.SizedBox(height: 4),
          legend(),
          pw.SizedBox(height: 4),
          pw.Table(
            columnWidths: widths,
            border: pw.TableBorder.all(color: PdfColors.grey500, width: 0.4),
            defaultVerticalAlignment: pw.TableCellVerticalAlignment.middle,
            children: tableRows,
          ),
        ]),
      ));
    }
    return doc.save();
  }
}
