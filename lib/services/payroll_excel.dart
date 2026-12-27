// lib/services/payroll_excel.dart
//
// 💰 لیستی مووچەی مانگانە بە Excel — هەمان شێوەی لیستی کۆمپانیا:
// پەڕەکان: ئیدارە، بەیانیان، ئێواران، شۆفێران، شۆفێر ئێواران، ژینگەی بیانی.
// ستوونەکان: ژ، ناو، ناونیشانی کار، مۆبایل، دەرماڵەی خواردن، مووچەی مانگانە، ڕۆژی کار،
// مووچەی ڕۆژانە، ڕۆژانی ئیشی زیادە، لێبڕین، تێبینی، مووچەی وەرگیراو، ئیمزا.
import 'dart:typed_data';


import 'file_export.dart';
import 'xlsx_writer.dart';

/// ناوی کۆمپانیا و پرۆژە لە سەرەوەی هەر پەڕەیەک
const payrollCompany = 'کۆمپانیای ئانزو کۆنستراکشن';
const payrollProject = 'پرۆژەی کۆکردنەوەی خۆڵ و خاشاکی کەلار';

/// ڕیزێکی لیستی مووچە (یەک کەس × یەک شەفت)
class PayrollRow {
  const PayrollRow({
    required this.workerId,
    required this.name,
    required this.job,
    required this.shift,
    this.title = '',
    this.foreignWorker = false,
    this.phone = '',
    this.team = '',
    this.monthlySalary = 0,
    this.daysAbsent = 0,
    this.daysLeave = 0,
    this.workDays = 30,
    this.daily = 0,
    this.overtimeDays = 0,
    this.overtime = 0,
    this.deductions = 0,
    this.net = 0,
    this.notes = '',
    this.food = 0,
    this.overtimeMoney = 0,
    this.payrollGroup,
  });

  /// دەرماڵەی خواردن (لە نێو net دایە)
  final num food;

  /// پاداشت: ئیزافی بە پارە (لە نێو overtime و net دایە)
  final num overtimeMoney;

  /// پەڕەی تایبەت (بۆ نموونە «شارەوانی»)
  final String? payrollGroup;

  final int workerId;
  final String name;
  final String job;
  final String title;
  final bool foreignWorker;
  final String phone;
  final String team;
  final String shift;
  final num monthlySalary;
  final int daysAbsent;
  final int daysLeave;
  final int workDays;
  final num daily;
  final num overtimeDays;
  final num overtime;
  final num deductions;
  final num net;
  final String notes;

  /// هەموو مانگەکە لێرە نەبووە (تازە دەستی پێکردووە، وازی هێناوە، شەفتەکەی لابراوە): ڕۆژەکانی دەرەوەی
  /// ماوەی کارکردنی بێ پارەن بەڵام غیاب نین، و ژمارە ڕاستەکەی غیاب لە تێبینییەکەدایە.
  static int _absent(int days, String notes) =>
      _partMonth.hasMatch(notes) ? int.parse(_absentNote.firstMatch(notes)?.group(1) ?? '0') : days;
  static final _partMonth = RegExp('دەستی پێکردووە|وازی هێناوە|ئەم شەفتەی نەماوە');
  static final _absentNote = RegExp(r'(\d+) ڕۆژ ئامادەنەبوون');

  /// هەموو ڕیزەکانی کەسێک لە مانگێکدا (دوو شەفت، ئیشی شەفت…) وەک یەک. ناو و ناونیشان
  /// لە ڕیزی سەرەکییەوە (زۆرترین پارە)؛ ڕۆژی کار = زۆرترین کۆی ڕۆژەکانی یەک شەفت.
  static PayrollRow? combine(List<PayrollRow> rows) {
    if (rows.length <= 1) return rows.firstOrNull;
    final byShift = <String, int>{};
    for (final r in rows) {
      byShift[r.shift] = (byShift[r.shift] ?? 0) + r.workDays;
    }
    num sum(num Function(PayrollRow) f) => rows.fold<num>(0, (a, r) => a + f(r));
    final first = rows.reduce((a, b) => b.net > a.net ? b : a);
    return PayrollRow(
      workerId: first.workerId,
      name: first.name,
      job: first.job,
      shift: first.shift,
      title: first.title,
      foreignWorker: first.foreignWorker,
      phone: first.phone,
      team: first.team,
      monthlySalary: first.monthlySalary,
      daysAbsent: sum((r) => r.daysAbsent).toInt(),
      daysLeave: sum((r) => r.daysLeave).toInt(),
      workDays: byShift.values.fold(0, (a, b) => a > b ? a : b),
      daily: first.daily,
      overtimeDays: sum((r) => r.overtimeDays),
      overtime: sum((r) => r.overtime),
      deductions: sum((r) => r.deductions),
      net: sum((r) => r.net),
      notes: [for (final r in rows) if (r.notes.isNotEmpty) r.notes].join('، '),
      food: sum((r) => r.food),
      overtimeMoney: sum((r) => r.overtimeMoney),
      payrollGroup: first.payrollGroup,
    );
  }

  factory PayrollRow.fromMap(Map<String, dynamic> m) => PayrollRow(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    job: '${m['job'] ?? 'worker'}',
    title: '${m['title'] ?? ''}',
    foreignWorker: m['foreign_worker'] == true,
    phone: '${m['phone'] ?? ''}',
    team: '${m['team'] ?? ''}',
    shift: '${m['shift'] ?? ''}',
    monthlySalary: (m['monthly_salary'] as num?) ?? 0,
    daysAbsent: _absent((m['days_absent'] as num?)?.toInt() ?? 0, '${m['notes'] ?? ''}'),
    daysLeave: (m['days_leave'] as num?)?.toInt() ?? 0,
    workDays: (m['work_days'] as num?)?.toInt() ?? 30,
    daily: (m['daily'] as num?) ?? 0,
    overtimeDays: (m['overtime_days'] as num?) ?? 0,
    overtime: (m['overtime'] as num?) ?? 0,
    deductions: (m['deductions'] as num?) ?? 0,
    net: (m['net'] as num?) ?? 0,
    notes: '${m['notes'] ?? ''}',
    food: (m['food'] as num?) ?? 0,
    overtimeMoney: (m['overtime_money'] as num?) ?? 0,
    payrollGroup: m['payroll_group'] as String?,
  );
}

/// پەڕەیەکی لیستی مووچە
class PayrollGroup {
  const PayrollGroup(this.sheet, this.heading, this.rows);

  final String sheet;
  final String heading;
  final List<PayrollRow> rows;
}

/// دابەشکردنی ڕیزەکان بەسەر پەڕەکاندا (پەڕەی بەتاڵ دروست ناکرێت)
List<PayrollGroup> payrollGroups(List<PayrollRow> rows, {DateTime? month}) {
  final m = month == null ? '' : ' بۆ مانگی ${month.month}-${month.year}';
  bool office(PayrollRow r) => r.payrollGroup == null && (r.job == 'staff' || r.job == 'supervisor');
  bool plain(PayrollRow r) => r.payrollGroup == null;
  // پەڕە تایبەتەکان (بۆ نموونە شارەوانی) لە دوای ئیدارە
  final custom = <String>{
    for (final r in rows)
      if (r.payrollGroup != null) r.payrollGroup!,
  }.toList();
  final groups = [
    PayrollGroup('ئیدارە', 'لیستی موچەی (کارمەند)ی ئیدارە$m', [
      for (final r in rows)
        if (office(r)) r,
    ]),
    for (final c in custom)
      PayrollGroup(c, 'لیستی موچەی کارمەندانی $c$m', [
        for (final r in rows)
          if (r.payrollGroup == c) r,
      ]),
    PayrollGroup('شۆفێران', 'لیستی موچەی (شۆفێر)ی بەیانیان$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'driver' && r.shift == 'morning') r,
    ]),
    PayrollGroup('شۆفێر ئێواران', 'لیستی موچەی (شۆفێر)ی ئێواران$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'driver' && r.shift == 'evening') r,
    ]),
    PayrollGroup('بەیانیان', 'لیستی موچەی (ژینگەپارێز)ی بەیانیان$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'worker' && !r.foreignWorker && r.shift == 'morning') r,
    ]),
    PayrollGroup('ئێواران', 'لیستی موچەی (ژینگەپارێز)ی ئێواران$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'worker' && !r.foreignWorker && r.shift == 'evening') r,
    ]),
    PayrollGroup('ژینگەی بیانی', 'لیستی موچەی (ژینگەپارێزان)ی بیانی$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'worker' && r.foreignWorker) r,
    ]),
  ];
  // هەر شەفتێکی تر (ئەگەر سەرپەرشتیار زیادی کردبێت)
  final known = {for (final g in groups) ...g.rows};
  final rest = [
    for (final r in rows)
      if (!known.contains(r)) r,
  ];
  return [
    for (final g in groups)
      if (g.rows.isNotEmpty) g,
    if (rest.isNotEmpty) PayrollGroup('هی تر', 'لیستی تر$m', rest),
  ];
}

const payrollColumns = [
  'ژ',
  'ناوی سیانی',
  'ناونیشانی کار',
  'ژ.مۆبایل',
  'دەرماڵەی خواردن',
  'موچەی مانگانە',
  'ڕۆژی کار',
  'موچەی ڕۆژانە',
  'ڕۆژانی ئیشی زیادە',
  'لێبڕین',
  'پاداشت',
  'تێبینی',
  'موچەی وەرگیراو',
  'ئیمزا',
];
const _widths = [5.0, 28.0, 17.0, 14.0, 11.0, 13.0, 8.0, 11.0, 10.0, 10.0, 10.0, 34.0, 14.0, 14.0];

/// تێبینی بۆ خانەی Excel: ڕوونکردنەوە ئۆتۆماتیکییەکانی هاوردەکردن (کە لەگەڵ «لیستی مووچەی مانگی …» و
/// «ڕاستکردنەوەی خڕکردنەوە» تۆمار کراون) لێرە نانووسرێن، وەک لیستی کۆمپانیا. تێبینی دەستی و دۆلار دەمێنن.
String payrollNoteForSheet(String notes) {
  if (notes.isEmpty) return notes;
  final parts = <String>[];
  var depth = 0;
  var cur = StringBuffer();
  for (var i = 0; i < notes.length; i++) {
    final ch = notes[i];
    if (ch == '(') depth++;
    if (ch == ')' && depth > 0) depth--;
    if (depth == 0 && ch == '،') {
      parts.add(cur.toString());
      cur = StringBuffer();
      continue;
    }
    cur.write(ch);
  }
  parts.add(cur.toString());
  bool auto(String x) => x.contains('لیستی مووچەی مانگی') || x.contains('ڕاستکردنەوەی خڕکردنەوە');
  return [
    for (final x in parts)
      if (x.trim().isNotEmpty && !auto(x)) x.trim(),
  ].join('، ');
}

String monthLabel(DateTime m) => '${m.month} / ${m.year}';

/// [paid]: ئەو کرێکارانەی مووچەیان بە سکانی QR وەرگرتووە ← ✓ی سەوز لە خانەی ئیمزا
Uint8List buildPayrollXlsx(List<PayrollRow> rows, DateTime month,
    {String Function(String shift)? shiftName, Set<int> paid = const {}}) {
  final sheets = <XSheet>[];
  final title =
      'لیستی موچەی کرێکار و شۆفێر و ستافی $payrollCompany لە سنوری شارەوانی (کەلار) بۆ مانگی ${monthLabel(month)}';
  final summary = <(String, num, int, String)>[];
  final last = payrollColumns.length - 1;
  for (final g in payrollGroups(rows, month: month)) {
    final s = XSheet(g.sheet);
    for (var i = 0; i < _widths.length; i++) {
      s.widths[i] = _widths[i];
    }
    s.merge(s.add([XCell(title, XStyle.title)], height: 40), 0, last);
    s.merge(s.add([const XCell(payrollCompany, XStyle.subtitle)]), 0, last);
    s.merge(s.add([const XCell(payrollProject, XStyle.subtitle)]), 0, last);
    s.merge(s.add([XCell(g.heading, XStyle.subtitle)]), 0, last);
    s.add([for (final h in payrollColumns) XCell(h, XStyle.header)], height: 34);
    final mixedShifts = g.rows.map((r) => r.shift).toSet().length > 1;
    var i = 0;
    num total = 0, totalSalary = 0, totalFood = 0;
    for (final r in g.rows) {
      i++;
      total += r.net;
      totalSalary += r.monthlySalary;
      totalFood += r.food;
      s.add([
        XCell(i),
        XCell(r.name, XStyle.wrap),
        XCell(mixedShifts && shiftName != null ? '${r.title} / ${shiftName(r.shift)}' : r.title),
        XCell(r.phone),
        XCell(r.food == 0 ? null : r.food, XStyle.money),
        XCell(r.monthlySalary, XStyle.money),
        XCell(r.workDays),
        XCell(r.daily, XStyle.money),
        XCell(r.overtimeDays == 0 ? null : r.overtimeDays),
        XCell(r.deductions == 0 ? null : r.deductions, XStyle.money),
        XCell(r.overtimeMoney == 0 ? null : r.overtimeMoney, XStyle.money),
        XCell(payrollNoteForSheet(r.notes), XStyle.wrap),
        XCell(r.net, XStyle.money),
        paid.contains(r.workerId) ? const XCell('✓', XStyle.present) : const XCell(null),
      ]);
    }
    s.add([
      const XCell('کۆی گشتی', XStyle.totalLabel),
      for (var c = 1; c < 4; c++) const XCell(null, XStyle.totalLabel),
      XCell(totalFood == 0 ? null : totalFood, XStyle.totalMoney),
      XCell(totalSalary, XStyle.totalMoney),
      for (var c = 6; c < 12; c++) const XCell(null, XStyle.totalLabel),
      XCell(total, XStyle.totalMoney),
      const XCell(null, XStyle.totalLabel),
    ]);
    s.merge(s.rows.length, 0, 3);
    sheets.add(s);
    final usd = g.rows.where((r) => r.notes.contains(r'$ ×')).toList();
    summary.add((
      g.sheet == 'شۆفێران'
          ? 'شۆفێرانی بەیانیان'
          : g.sheet == 'شۆفێر ئێواران'
          ? 'شۆفێرانی ئێواران'
          : g.sheet == 'بەیانیان'
          ? 'ژینگەپارێزانی بەیانیان'
          : g.sheet == 'ئێواران'
          ? 'ژینگەپارێزانی ئێواران'
          : g.sheet == 'ژینگەی بیانی'
          ? 'ژینگەپارێزانی بیانی'
          : g.sheet,
      total,
      g.rows.map((r) => r.workerId).toSet().length,
      usd.isEmpty ? '' : 'مووچەی دۆلاری: ${RegExp(r'[\d.]+\$ × [\d,.]+').firstMatch(usd.first.notes)?.group(0) ?? ''}',
    ));
  }
  if (sheets.isEmpty) {
    sheets.add(XSheet('مووچە')..add([const XCell('هیچ کەسێک نییە', XStyle.subtitle)]));
  } else {
    // 📊 پووختەی مووچە — وەک پەڕەی کۆتایی لیستی کۆمپانیا
    final p = XSheet('پووختەی مووچە');
    for (final (i, w) in [6.0, 30.0, 18.0, 10.0, 30.0].indexed) {
      p.widths[i] = w;
    }
    p.merge(p.add([const XCell(payrollCompany, XStyle.title)], height: 30), 0, 4);
    p.merge(
      p.add([XCell('پوختەی لیستی مووچەی مانگی ${month.month}_${month.year} زۆنی(2)ی کەلار', XStyle.subtitle)]),
      0,
      4,
    );
    p.add([
      for (final h in const ['ژ', 'شوێن', 'بڕی پارە', 'ژمارە', 'تێبینی']) XCell(h, XStyle.header),
    ], height: 28);
    num all = 0;
    var people = 0;
    for (final (i, (name, total, count, note)) in summary.indexed) {
      all += total;
      people += count;
      p.add([
        XCell(i + 1),
        XCell(name, XStyle.name),
        XCell(total, XStyle.money),
        XCell(count),
        XCell(note, XStyle.wrap),
      ]);
    }
    p.add([
      const XCell('کۆی گشتی موچە', XStyle.totalLabel),
      const XCell(null, XStyle.totalLabel),
      XCell(all, XStyle.totalMoney),
      XCell(people, XStyle.totalLabel),
      const XCell(null, XStyle.totalLabel),
    ]);
    p.merge(p.rows.length, 0, 1);
    sheets.add(p);
  }
  return buildXlsx(sheets);
}

class PayrollExcel {
  /// دروستکردن و ناردنی (Share) فایلەکە
  static Future<String?> share(List<PayrollRow> rows, DateTime month,
      {String Function(String shift)? shiftName, Set<int> paid = const {}}) async {
    final bytes = buildPayrollXlsx(rows, month, shiftName: shiftName, paid: paid);
    final name = 'lista_mucha_${month.year}_${month.month.toString().padLeft(2, '0')}.xlsx';
    return exportFile(bytes, name, subject: 'لیستی مووچەی مانگی ${monthLabel(month)}');
  }
}
