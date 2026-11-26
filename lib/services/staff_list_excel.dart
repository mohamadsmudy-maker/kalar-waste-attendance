// lib/services/staff_list_excel.dart
//
// 👥 لیستی کارمەندان بە Excel: ژ | ناوی سیانی | پیشە | شوێنی کار | شەفت | ژمارەی مۆبایل | تێبینی
// بەپێی شوێنی کار کۆ دەکرێنەوە (ئیدارە، شارەوانی، چاودێران، تیمەکان)، هەر بەشێک ناونیشانێکی هەیە.
// پەڕەیەکی «پووختە»ش: ژمارەی کەسەکان بەپێی شوێنی کار و پیشە.
import 'dart:typed_data';

import 'attendance_service.dart';
import 'file_export.dart';
import 'xlsx_writer.dart';

/// تێبینییە خۆکارەکانی هاوردە بێسوودن
const _importNote = 'لە لیستی ئێکسڵەوە هاتووە';

String staffJob(AttWorker w) => w.title.trim().isNotEmpty ? w.title.trim() : w.jobName;

String staffPlace(AttWorker w, String Function(String) teamName) => switch (w.job) {
  'staff' => w.payrollGroup.isNotEmpty ? 'ئیدارە — ${w.payrollGroup}' : 'ئیدارە',
  'supervisor' => 'چاودێران',
  _ => teamName(w.team),
};

String staffNotes(AttWorker w) => [
  if (w.name.trim().split(RegExp(r'\s+')).length < 3) 'ناوی سیانی تەواو نییە',
  if (w.phone.trim().isEmpty) 'ژمارەی مۆبایل نییە',
  if (w.foreignWorker) 'کرێکاری بیانی',
  if (!w.hasPhone) 'مۆبایلی زیرەکی نییە',
  if (w.note.trim().isNotEmpty && w.note.trim() != _importNote) w.note.trim(),
].join('، ');

Uint8List buildStaffListXlsx({
  required List<AttWorker> workers,
  required String Function(String team) teamName,
  required String Function(String shift) shiftName,
  List<String> teamOrder = const [],
}) {
  final places = <String>['ئیدارە', for (final w in workers) if (w.job == 'staff') staffPlace(w, teamName), 'چاودێران',
      for (final t in teamOrder) teamName(t)];
  int placeIdx(String p) {
    final i = places.indexOf(p);
    return i < 0 ? 999 : i;
  }

  int jobIdx(String j) => switch (j) { 'supervisor' => 0, 'driver' => 1, 'staff' => 1, _ => 2 };
  final list = [...workers]..sort((a, b) {
      final pa = placeIdx(staffPlace(a, teamName)), pb = placeIdx(staffPlace(b, teamName));
      if (pa != pb) return pa.compareTo(pb);
      final ja = jobIdx(a.job), jb = jobIdx(b.job);
      if (ja != jb) return ja.compareTo(jb);
      return a.name.compareTo(b.name);
    });

  final s = XSheet('لیستی کارمەندان');
  for (final (i, w) in [6.0, 34.0, 26.0, 24.0, 18.0, 16.0, 32.0].indexed) {
    s.widths[i] = w;
  }
  s.merge(s.add([const XCell('لیستی کارمەندانی بەڕێوەبەرایەتی خۆڵ و خاشاکی کەلار', XStyle.title)], height: 30), 0, 6);
  final now = DateTime.now();
  s.merge(
      s.add([XCell('کۆی گشتی: ${list.length} کەس — ${now.day}/${now.month}/${now.year}', XStyle.subtitle)]), 0, 6);
  s.add([
    for (final h in ['ژ', 'ناوی سیانی', 'پیشە', 'شوێنی کار', 'شەفت', 'ژمارەی مۆبایل', 'تێبینی']) XCell(h, XStyle.header),
  ], height: 24);
  String? current;
  var n = 0;
  for (final w in list) {
    final place = staffPlace(w, teamName);
    if (place != current) {
      current = place;
      final count = list.where((x) => staffPlace(x, teamName) == place).length;
      s.merge(s.add([XCell('$place  ($count کەس)', XStyle.totalLabel)], height: 22), 0, 6);
    }
    n++;
    s.add([
      XCell(n),
      XCell(w.name.trim(), XStyle.name),
      XCell(staffJob(w), XStyle.name),
      XCell(w.job == 'supervisor' && w.title.contains('/') ? 'چاودێری ${w.title.split('/').last}' : place, XStyle.name),
      XCell([
        for (final sh in w.shifts)
          shiftName(sh.shift).replaceFirst('شەفتی ', '') +
              (sh.team != null && sh.team != w.team ? ' (${teamName(sh.team!)})' : ''),
      ].join('، ')),
      XCell(w.phone.trim()),
      XCell(staffNotes(w), XStyle.wrap),
    ], height: 20);
  }

  // پووختە
  final sum = XSheet('پووختە');
  sum.widths[0] = 26;
  sum.widths[1] = 30;
  sum.widths[2] = 10;
  sum.add([const XCell('شوێنی کار', XStyle.header), const XCell('پیشە', XStyle.header), const XCell('ژمارە', XStyle.header)]);
  final counts = <(String, String), int>{};
  for (final w in list) {
    final k = (staffPlace(w, teamName), staffJob(w));
    counts[k] = (counts[k] ?? 0) + 1;
  }
  final keys = counts.keys.toList()
    ..sort((a, b) {
      final p = placeIdx(a.$1).compareTo(placeIdx(b.$1));
      return p != 0 ? p : counts[b]!.compareTo(counts[a]!);
    });
  for (final k in keys) {
    sum.add([XCell(k.$1, XStyle.name), XCell(k.$2, XStyle.name), XCell(counts[k])]);
  }
  sum.add([const XCell('کۆی گشتی', XStyle.totalLabel), const XCell('', XStyle.totalLabel), XCell(list.length, XStyle.totalLabel)]);
  return buildXlsx([s, sum]);
}

class StaffListExcel {
  StaffListExcel._();

  /// → ڕێڕەوی فایل لە کۆمپیوتەر، یان null (مۆبایل: Share)
  static Future<String?> share({
    required List<AttTeam> teams,
    required List<AttShift> shifts,
  }) async {
    final workers = await AttendanceService.workers();
    String teamName(String k) => teams.firstWhere((t) => t.key == k, orElse: () => AttTeam(key: k, name: k)).name;
    String shiftName(String k) => shifts.firstWhere((s) => s.key == k, orElse: () => AttShift(key: k, name: k)).name;
    final bytes = buildStaffListXlsx(
      workers: workers,
      teamName: teamName,
      shiftName: shiftName,
      teamOrder: [for (final t in teams) t.key],
    );
    final now = DateTime.now();
    return exportFile(bytes, 'لیستی_کارمەندان_${now.year}-${now.month}-${now.day}.xlsx', subject: 'لیستی کارمەندان');
  }
}
