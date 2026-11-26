// lib/services/attendance_sheet_excel.dart
//
// 📋 لیستی ئامادەبوونی مانگانە بە Excel — هەمان شێوەی لیستی چاودێرەکان:
//   «کۆمپانیای ئانزۆ کۆنسترەکشن / زۆنی ٢ کەلار»
//   «چاودێری_ ...   لیستی ئامادەبوونی شۆفێر و کرێکار بۆ مانگی 11/2026»
//   ژ | ناوی سیانی | پیشە | ١ ... ٣٠ | کۆ گشتی — ڕۆژانی هەینی پرتەقاڵین.
// هەر تیمێک پەڕەیەک. نیشانەکان: ✓ ئامادە، غ غیاب، م مۆڵەت.
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import 'attendance_service.dart';
import 'xlsx_writer.dart';

const attendanceSheetCompany = 'کۆمپانیای ئانزۆ کۆنسترەکشن / زۆنی ٢ کەلار';

const sheetMarks = {'P': '✓', 'A': 'غ', 'L': 'م'};

/// ناوی کورتی شەفت لە ستوونی پیشەدا
String _shiftWord(String key, String Function(String)? shiftName) => switch (key) {
  'morning' => 'بەیانیان',
  'evening' => 'ئێواران',
  _ => (shiftName?.call(key) ?? key).replaceFirst('شەفتی ', ''),
};

/// ستوونی «پیشە»: سەرپەرشتیار / شۆفێر / ژینگەپارێز_بەیانیان / شۆفێر_ئێواران ...
String sheetJob(MonthGridRow r, {String Function(String)? shiftName}) {
  if (r.job == 'supervisor') return r.title.isNotEmpty ? r.title : 'سەرپەرشتیار';
  final base = r.title.isNotEmpty ? r.title : (r.job == 'driver' ? 'شۆفێر' : 'ژینگەپارێز');
  // وەک لیستەکانی چاودێر: شۆفێری بەیانیان تەنها «شۆفێر»
  if (r.job == 'driver' && r.shift == 'morning') return base;
  return '${base}_${_shiftWord(r.shift, shiftName)}';
}

/// ڕیزبەندی: چاودێر، شۆفێرانی بەیانیان، کرێکارانی بەیانیان، شۆفێرانی ئێواران، کرێکارانی ئێواران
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
  final lastCol = 3 + days; // ژ، ناو، پیشە، ڕۆژەکان، کۆ گشتی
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
    s.widths[2] = 19;
    for (var d = 1; d <= days; d++) {
      s.widths[2 + d] = 4.3;
    }
    s.widths[lastCol] = 8;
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
    ], height: 30);
    var i = 0;
    for (final r in list) {
      i++;
      s.add([
        XCell(i),
        XCell(r.name.trim(), XStyle.name),
        XCell(sheetJob(r, shiftName: shiftName)),
        for (var d = 1; d <= days; d++) _mark(r.code(d), fridays.contains(d)),
        XCell(r.count('P'), XStyle.totalLabel),
      ], height: 22);
    }
    s.add([]);
    s.merge(
      s.add([
        const XCell(
          '✓ = ئامادە     غ = غیاب     م = مۆڵەت     (ستوونی پرتەقاڵی = هەینی)     کۆ گشتی = ڕۆژانی ئامادەبوون',
          XStyle.plain,
        ),
      ]),
      0,
      lastCol,
    );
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
    'A' => XCell(v, fri ? XStyle.absentFri : XStyle.absent),
    'L' => XCell(v, fri ? XStyle.leaveFri : XStyle.leave),
    _ => XCell(null, fri ? XStyle.friday : XStyle.cell),
  };
}

class AttendanceSheetExcel {
  static Future<void> share({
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
    final dir = await getTemporaryDirectory();
    final name = 'amadabun_${month.year}_${month.month.toString().padLeft(2, '0')}_$fileSuffix.xlsx';
    final file = File('${dir.path}/$name');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        subject: 'لیستی ئامادەبوونی مانگی ${month.month}/${month.year}',
      ),
    );
  }
}
