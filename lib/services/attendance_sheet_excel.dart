// lib/services/attendance_sheet_excel.dart
//
// 📋 لیستی ئامادەبوونی مانگانە بە Excel — هەمان شێوەی لیستی چاودێرەکان:
//   «کۆمپانیای ئانزۆ کۆنسترەکشن / زۆنی ٢ کەلار»
//   «چاودێری_ ...   لیستی ئامادەبوونی شۆفێر و کرێکار بۆ مانگی 11/2026»
//   ژ | ناوی سیانی | پیشە | ١ ... ٣٠ | کۆ گشتی | ئامادەنەبوون | مۆڵەت — ڕۆژانی هەینی پرتەقاڵین.
// هەر تیمێک پەڕەیەک. نیشانەکان: ✓ ئامادە (سەوز)، ✗ ئامادەنەبوون (سوور)، ● مۆڵەت (پرتەقاڵی)،
// ⇄ لە تیمێکی تر کاری کردووە (شین)، ز زوو ڕۆیشتەوە (سوور).
import 'dart:typed_data';


import 'attendance_service.dart';
import 'features.dart';
import 'file_export.dart';
import 'xlsx_writer.dart';

const attendanceSheetCompany = 'کۆمپانیای ئانزۆ کۆنسترەکشن / زۆنی 2 کەلار';

const sheetMarks = {'P': '✓', 'A': '✗', 'L': '●', 'T': '⇄', 'E': 'ز'};

/// ناوی کورتی شەفت لە ستوونی پیشەدا
String _shiftWord(String key, String Function(String)? shiftName) => switch (key) {
  'morning' => 'بەیانیان',
  'evening' => 'ئێواران',
  _ => (shiftName?.call(key) ?? key).replaceFirst('شەفتی ', ''),
};

/// ستوونی «پیشە»: چاودێر / شۆفێر / ژینگەپارێز_بەیانیان / شۆفێر_ئێواران ...
String sheetJob(MonthGridRow r, {String Function(String)? shiftName}) {
  if (r.job == 'supervisor') return r.title.isNotEmpty ? r.title : 'چاودێر';
  final own = r.title.isNotEmpty ? r.title : (r.job == 'driver' ? 'شۆفێر' : 'ژینگەپارێز');
  // لە تیمێکی ترەوە هاتووە: «ژینگەپارێز (سەر جادە)_بەیانیان»
  final base = r.borrowedFrom == null ? own : '$own (${r.borrowedFrom})';
  // وەک لیستەکانی چاودێر: شۆفێری بەیانیان تەنها «شۆفێر»
  if (r.job == 'driver' && r.shift == 'morning') return base;
  return '${base}_${_shiftWord(r.shift, shiftName)}';
}

/// ڕیزبەندی: چاودێر، شۆفێرانی بەیانیان، کرێکارانی بەیانیان، شۆفێرانی ئێواران، کرێکارانی ئێواران.
/// لە هەر شەفتێکدا ئەوانەی لە تیمێکی ترەوە هاتوون لە کۆتاییدان.
List<MonthGridRow> sheetOrder(List<MonthGridRow> rows, List<String> shiftOrder) {
  int shiftIdx(String s) {
    final i = shiftOrder.indexOf(s);
    return i < 0 ? 99 : i;
  }

  int jobIdx(String j) => switch (j) {
    'supervisor' => 0,
    'driver' => 1,
    _ => 2,
  };
  // چاودێر تەنها یەکجار (یەکەم شەفت)
  final seenSup = <int>{};
  final list = [
    for (final r in rows)
      if (r.job != 'supervisor' || seenSup.add(r.workerId)) r,
  ];
  list.sort((a, b) {
    final sa = a.job == 'supervisor' ? -1 : shiftIdx(a.shift), sb = b.job == 'supervisor' ? -1 : shiftIdx(b.shift);
    if (sa != sb) return sa.compareTo(sb);
    if ((a.borrowedFrom == null) != (b.borrowedFrom == null)) return a.borrowedFrom == null ? -1 : 1;
    final ja = jobIdx(a.job), jb = jobIdx(b.job);
    if (ja != jb) return ja.compareTo(jb);
    return a.name.compareTo(b.name);
  });
  return list;
}

Uint8List buildAttendanceSheetXlsx({
  required DateTime month,
  required List<MonthGridRow> rows,
  required String Function(String team) teamName,
  String Function(String shift)? shiftName,
  List<String> shiftOrder = const ['morning', 'evening'],
  List<String> teamOrder = const [],
}) {
  final days = DateTime(month.year, month.month + 1, 0).day;
  final byTeam = <String, List<MonthGridRow>>{};
  for (final r in rows) {
    byTeam.putIfAbsent(r.team, () => []).add(r);
  }
  final teams = byTeam.keys.toList()
    ..sort((a, b) {
      final ia = teamOrder.indexOf(a), ib = teamOrder.indexOf(b);
      return (ia < 0 ? 99 : ia).compareTo(ib < 0 ? 99 : ib);
    });
  final fridays = {
    for (var d = 1; d <= days; d++)
      if (DateTime(month.year, month.month, d).weekday == DateTime.friday) d,
  };
  // ژ، ناو، پیشە، ڕۆژەکان، کۆ گشتی، ئامادەنەبوون، مۆڵەت، (لە تیمی تر)
  final moved = rows.any((r) => r.count('T') > 0);
  final lastCol = 5 + days + (moved ? 1 : 0);
  final sheets = <XSheet>[];
  for (final team in teams) {
    final list = sheetOrder(byTeam[team]!, shiftOrder);
    final sups = [
      for (final r in list)
        if (r.job == 'supervisor') r.name.trim(),
    ];
    final s = XSheet(teamName(team));
    s.widths[0] = 5;
    s.widths[1] = 26;
    s.widths[2] = 25;
    for (var d = 1; d <= days; d++) {
      s.widths[2 + d] = 4.3;
    }
    for (var c = 3 + days; c <= lastCol; c++) {
      s.widths[c] = c == 3 + days ? 9 : 12.5;
    }
    s.merge(s.add([const XCell(attendanceSheetCompany, XStyle.blueHeader)], height: 26), 0, lastCol);
    s.merge(
      s.add([
        XCell(
          '${sups.isEmpty ? '' : 'چاودێری_ ${sups.join(' و ')}        '}'
          'لیستی ئامادەبوونی شۆفێر و کرێکار بۆ مانگی ${month.month}/${month.year} — ${teamName(team)}',
          XStyle.blueHeader,
        ),
      ], height: 26),
      0,
      lastCol,
    );
    s.add([
      const XCell('ژ', XStyle.blueHeader),
      const XCell('ناویی سیانی', XStyle.blueHeader),
      const XCell('پیشە', XStyle.blueHeader),
      for (var d = 1; d <= days; d++) XCell(d, fridays.contains(d) ? XStyle.fridayHeader : XStyle.blueHeader),
      const XCell('کۆ گشتی', XStyle.blueHeader),
      const XCell('ئامادەنەبوون', XStyle.blueHeader),
      const XCell('مۆڵەت', XStyle.blueHeader),
      if (moved) const XCell('لە تیمی تر', XStyle.blueHeader),
    ], height: 30);
    var i = 0;
    for (final r in list) {
      i++;
      s.add([
        XCell(i),
        XCell(r.name.trim(), XStyle.name),
        XCell(sheetJob(r, shiftName: shiftName)),
        for (var d = 1; d <= days; d++) _mark(r.early.contains(d) ? 'E' : r.code(d), fridays.contains(d)),
        XCell(r.count('P'), XStyle.totalLabel),
        XCell(r.count('A'), XStyle.absent),
        XCell(r.count('L'), XStyle.leave),
        if (moved) XCell(r.count('T'), XStyle.moved),
      ], height: 22);
    }
    s.add([]);
    s.merge(
      s.add([
        const XCell(
          '✓ = ئامادە     ✗ = ئامادەنەبوون     ● = مۆڵەت     ⇄ = لە تیمێکی تر کاری کردووە     ز = زوو ڕۆیشتەوە     '
          'بەتاڵ = تۆمار نەکراوە     (ستوونی پرتەقاڵی = هەینی)     کۆ گشتی = ڕۆژانی ئامادەبوون لەم تیمە',
          XStyle.plain,
        ),
      ]),
      0,
      lastCol,
    );
    s.merge(
      s.add([
        XCell(
          FeatureService.current.value.saturdayTakesFriday
              ? 'هەینی: ئەوەی شەممەی دواتر هات ✓، ئەوەی نەهات ✗ (جگە لەو تیمانەی هەینی کار دەکەن)'
              : 'هەینی: ئەوەی شەممەی دواتر هات ✓، ئەوەی نەهات بەتاڵ (پشووی ئاسایی، بە پارە)',
          XStyle.plain,
        ),
      ]),
      0,
      lastCol,
    );
    if (list.any((r) => r.borrowedFrom != null)) {
      s.merge(
        s.add([
          const XCell(
            'ناوی تیمێک لە «پیشە»دا = لەو تیمەوە هاتووە (جێگرەوە): تەنها ئەو ڕۆژانە نووسراون کە لەم تیمە بووە',
            XStyle.plain,
          ),
        ]),
        0,
        lastCol,
      );
    }
    s.add([]);
    s.merge(
      s.add([
        const XCell(
          'ئیمزای چاودێر: ........................          ئیمزای بەڕێوەبەر: ........................',
          XStyle.subtitle,
        ),
      ], height: 30),
      0,
      lastCol,
    );
    sheets.add(s);
  }
  if (sheets.isEmpty) {
    sheets.add(XSheet('ئامادەبوون')..add([const XCell('هیچ کەسێک نییە', XStyle.subtitle)]));
  }
  return buildXlsx(sheets);
}

XCell _mark(String code, bool fri) {
  final v = sheetMarks[code];
  return switch (code) {
    'P' => XCell(v, fri ? XStyle.presentFri : XStyle.present),
    'A' || 'E' => XCell(v, fri ? XStyle.absentFri : XStyle.absent),
    'L' => XCell(v, fri ? XStyle.leaveFri : XStyle.leave),
    'T' => XCell(v, fri ? XStyle.movedFri : XStyle.moved),
    _ => XCell(null, fri ? XStyle.friday : XStyle.cell),
  };
}

class AttendanceSheetExcel {
  static Future<String?> share({
    required DateTime month,
    required List<MonthGridRow> rows,
    required String Function(String team) teamName,
    String Function(String shift)? shiftName,
    List<String> shiftOrder = const ['morning', 'evening'],
    List<String> teamOrder = const [],
    String fileSuffix = 'all',
  }) async {
    final bytes = buildAttendanceSheetXlsx(
      month: month,
      rows: rows,
      teamName: teamName,
      shiftName: shiftName,
      shiftOrder: shiftOrder,
      teamOrder: teamOrder,
    );
    final name = 'amadabun_${month.year}_${month.month.toString().padLeft(2, '0')}_$fileSuffix.xlsx';
    return exportFile(bytes, name, subject: 'لیستی ئامادەبوونی مانگی ${month.month}/${month.year}');
  }
}
