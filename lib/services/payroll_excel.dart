// lib/services/payroll_excel.dart
//
// 💰 لیستی مووچەی مانگانە بە Excel — هەمان شێوەی لیستی کۆمپانیا:
// هەمان پەڕە ([PayrollSheet])، هەمان ستوون بۆ هەر پەڕەیەک، هەمان ڕەنگ، و پووختە لە کۆتاییدا.
// کرێکاری بیانی بە دۆلار دەنووسرێت. ڕیزبەندی ناوەکان: payroll_order.dart
import 'dart:typed_data';

import 'digits.dart';
import 'file_export.dart';
import 'payroll_import.dart' show importKey;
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

  /// مووچەی دۆلاری: (مانگانە بە دۆلار، نرخی دۆلار) لە تێبینییەکەوە — «300$ × 1,682.5»
  (num, num)? get dollars {
    final m = _dollarNote.firstMatch(notes);
    final usd = num.tryParse(m?.group(1) ?? ''), rate = num.tryParse(m?.group(2)?.replaceAll(',', '') ?? '');
    return usd == null || rate == null || rate <= 0 ? null : (usd, rate);
  }

  static final _dollarNote = RegExp(r'([\d.]+)\$ × ([\d,]+(?:\.\d+)?)(?:\s*—)?');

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

  /// هەمان ڕیز بە ناونیشانێکی تر
  PayrollRow withTitle(String title) => PayrollRow(
    workerId: workerId,
    name: name,
    job: job,
    shift: shift,
    title: title,
    foreignWorker: foreignWorker,
    phone: phone,
    team: team,
    monthlySalary: monthlySalary,
    daysAbsent: daysAbsent,
    daysLeave: daysLeave,
    workDays: workDays,
    daily: daily,
    overtimeDays: overtimeDays,
    overtime: overtime,
    deductions: deductions,
    net: net,
    notes: notes,
    food: food,
    overtimeMoney: overtimeMoney,
    payrollGroup: payrollGroup,
  );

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

/// ستوونێکی لیستی مووچە
enum PayrollCol {
  no('ژ', 5),
  name('ناوی سیانی', 28),
  title('ناونیشانی کار', 22),
  phone('ژ.مۆبایل', 14),
  food('دەرماڵەی خواردن', 11),
  monthly('موچەی مانگانە', 13),
  days('ڕۆژی کار', 8),
  daily('موچەی ڕۆژانە', 11),
  extraDays('ڕۆژانی ئیشی زیادە', 10),
  fines('لێبڕین', 10),
  bonus('پاداشت', 11),
  notes('تێبینی', 26),
  net('موچەی وەرگیراو', 15),
  sign('ئیمزا', 22);

  const PayrollCol(this.label, this.width);
  final String label;
  final double width;
}

/// پەڕەکانی لیستی کۆمپانیا: ناوەکەی لە پووختەدا، و ستوونەکانی بەو ڕیزبەندییەی کۆمپانیا
enum PayrollSheet {
  office('ئیدارە', _full),
  custom('', [.no, .name, .title, .phone, .monthly, .days, .daily, .fines, .bonus, .net, .sign]),
  drivers('شۆفێرانی بەیانیان', _full),
  driversEvening('شۆفێرانی ئێواران',
      [.no, .name, .title, .monthly, .days, .daily, .extraDays, .fines, .bonus, .notes, .net, .sign]),
  workers('ژینگەپارێزانی بەیانیان', _full),
  workersEvening('ژینگەپارێزانی ئێواران',
      [.no, .name, .phone, .title, .monthly, .days, .daily, .extraDays, .fines, .bonus, .notes, .net, .sign]),
  foreign('ژینگەپارێزانی بیانی', [.no, .name, .title, .monthly, .days, .daily, .bonus, .fines, .notes, .net, .sign]),
  other('هی تر', _full);

  const PayrollSheet(this.place, this.columns);
  final String place;
  final List<PayrollCol> columns;

  static const _full = PayrollCol.values;
}

/// پەڕەیەکی لیستی مووچە
class PayrollGroup {
  const PayrollGroup(this.kind, this.sheet, this.heading, this.rows);

  final PayrollSheet kind;
  final String sheet;
  final String heading;
  final List<PayrollRow> rows;

  /// ناوی لە پووختەدا
  String get place => kind.place.isEmpty ? sheet : kind.place;

  /// بڕەکان بە دۆلار دەنووسرێن (کرێکاری بیانی)، وەک لیستی کۆمپانیا
  bool get inDollars => kind == PayrollSheet.foreign && rows.every((r) => r.dollars != null);

  /// ستوونەکانی لیستی کۆمپانیا. ستوونێک کە کۆمپانیا نییەتی تەنها کاتێک زیاد دەبێت کە کەسێک بڕی تێدا هەبێت،
  /// بۆ ئەوەی هەموو بەشەکانی مووچەکە دیار بن.
  List<PayrollCol> get columns {
    final cols = [...kind.columns];
    void need(PayrollCol c, int at, bool Function(PayrollRow) has) {
      if (!cols.contains(c) && rows.any(has)) cols.insert(at, c);
    }

    need(PayrollCol.food, cols.indexOf(PayrollCol.monthly), (r) => r.food != 0);
    need(PayrollCol.extraDays, cols.indexOf(PayrollCol.daily) + 1, (r) => r.overtimeDays != 0);
    need(PayrollCol.notes, cols.indexOf(PayrollCol.net), (r) => payrollNoteForSheet(r.notes).isNotEmpty);
    return cols;
  }

  /// ناوی ستوون بەو وشەیەی کۆمپانیا لەم پەڕەیەدا بەکاری دەهێنێت
  String label(PayrollCol c) => switch (c) {
    PayrollCol.fines when kind != PayrollSheet.drivers && kind != PayrollSheet.workers => 'سزا',
    PayrollCol.extraDays when kind == PayrollSheet.office => 'ئیشی زیادە',
    PayrollCol.phone when kind == PayrollSheet.workersEvening => 'ژمارە موبایل',
    PayrollCol.net when kind == PayrollSheet.foreign => 'پوختەی موچە',
    PayrollCol.sign when kind == PayrollSheet.custom => 'واژوو',
    _ => c.label,
  };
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
    PayrollGroup(PayrollSheet.office, 'ئیدارە', 'لیستی موچەی (کارمەند)ی ئیدارە$m', [
      for (final r in rows)
        if (office(r)) r,
    ]),
    for (final c in custom)
      PayrollGroup(PayrollSheet.custom, c, 'لیستی موچەی کارمەندانی $c$m', [
        for (final r in rows)
          if (r.payrollGroup == c) r,
      ]),
    PayrollGroup(PayrollSheet.drivers, 'شۆفێران', 'لیستی موچەی (شۆفێر)ی بەیانیان$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'driver' && r.shift == 'morning') r,
    ]),
    PayrollGroup(PayrollSheet.driversEvening, 'شۆفێر ئێواران', 'لیستی موچەی (شۆفێر)ی ئێواران$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'driver' && r.shift == 'evening') r,
    ]),
    PayrollGroup(PayrollSheet.workers, 'بەیانیان', 'لیستی موچەی (ژینگەپارێز)ی بەیانیان$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'worker' && !r.foreignWorker && r.shift == 'morning') r,
    ]),
    PayrollGroup(PayrollSheet.workersEvening, 'ئێواران', 'لیستی موچەی (ژینگەپارێز)ی ئێواران$m', [
      for (final r in rows)
        if (plain(r) && r.job == 'worker' && !r.foreignWorker && r.shift == 'evening') r,
    ]),
    PayrollGroup(PayrollSheet.foreign, 'ژینگەی بیانی', 'لیستی موچەی (ژینگەپارێزان)ی بیانی$m', [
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
    if (rest.isNotEmpty) PayrollGroup(PayrollSheet.other, 'هی تر', 'لیستی تر$m', rest),
  ];
}

/// شوێنی کار لە ناونیشانەکەوە («ژینگەپارێز سەر کابیسە» ← «کابیسە»)؛ ئەگەر نەناسرێتەوە، خودی ناونیشانەکە
String payrollPlace(String title) {
  final k = importKey(title);
  for (final p in const ['کابیسە', 'بازاڕ', 'گڵابە', 'تەنکەر']) {
    if (k.contains(importKey(p))) return p;
  }
  return k;
}

/// تێبینی بۆ خانەی Excel: ڕوونکردنەوە ئۆتۆماتیکییەکانی هاوردەکردن (کە لەگەڵ «لیستی مووچەی مانگی …» و
/// «ڕاستکردنەوەی خڕکردنەوە» تۆمار کراون) لێرە نانووسرێن، وەک لیستی کۆمپانیا. تێبینی دەستی دەمێنێت.
/// [inDollars]: بڕەکان خۆیان بە دۆلارن، بۆیە «300$ × 1,682.5» پێویست نییە (نرخەکە لە پووختەدایە).
String payrollNoteForSheet(String notes, {bool inDollars = false}) {
  if (inDollars) notes = notes.replaceFirst(PayrollRow._dollarNote, '');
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

/// بڕەکانی ڕیزێک بە دۆلار
class _Dollars {
  _Dollars(PayrollRow r) : _rate = r.dollars!.$2, monthly = r.dollars!.$1 {
    final exact = daily * r.workDays + of(r.food + r.overtime - r.deductions);
    // دینارەکە خڕ کراوەتەوە؛ 279.94$ واتە 280$
    net = (exact * _rate - r.net).abs() <= 250 ? exact : of(r.net);
  }

  final num _rate, monthly;
  late final num net;

  num get daily => monthly / 30;
  num of(num dinars) => dinars / _rate;
}

/// «1,682.5»، «5,400»
String _commas(num v) {
  final p = numText(v).split('.');
  return [p[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ','), ...p.skip(1)].join('.');
}

/// «$300»، «$286.67» — وەک دەق، چونکە خوێنەری Excel ـەکە بەم نیشانەیە دەزانێت بڕەکە دۆلارە
String _usd(num v) => '${v < 0 ? '-' : ''}\$${_commas(v.abs())}';

/// ڕەنگی خانەی ناو، وەک لیستی کۆمپانیا: شۆفێری بەیانیان خۆڵەمێشی، و ژینگەپارێز بەپێی شوێنی کارەکەی
XStyle _nameStyle(PayrollSheet kind, String title) => switch (kind) {
  PayrollSheet.drivers => XStyle.payGrey,
  PayrollSheet.workers || PayrollSheet.workersEvening => switch (payrollPlace(title)) {
    'کابیسە' => XStyle.payGrey,
    'بازاڕ' => XStyle.payBlue,
    'گڵابە' || 'تەنکەر' => XStyle.payOrange,
    _ => XStyle.pay,
  },
  _ => XStyle.pay,
};

/// [paid]: ئەو کرێکارانەی مووچەیان بە سکانی QR وەرگرتووە ← ✓ی سەوز لە خانەی ئیمزا
/// [advance]: پێشینەی داواکراوی مووچە بۆ پووختە. null = خانەکە بەتاڵە؛ کە لە Excel پڕ بکرێتەوە، پارەی زیادە خۆی دەژمێردرێت.
Uint8List buildPayrollXlsx(List<PayrollRow> rows, DateTime month,
    {String Function(String shift)? shiftName, Set<int> paid = const {}, num? advance}) {
  final sheets = <XSheet>[];
  final title =
      'لیستی موچەی کرێکار و شۆفێر و ستافی $payrollCompany لە سنوری شارەوانی (کەلار) بۆ مانگی ${monthLabel(month)}';
  // ڕیزەکانی پووختە: شوێن، کۆ بە دینار، خانەی کۆیەکە لە پەڕەکەیدا (بۆ فۆرمولا)، ژمارەی ڕیز، تێبینی
  final summary = <(String, num, String?, int, String)>[];
  final names = <String>{};
  for (final g in payrollGroups(rows, month: month)) {
    final cols = g.columns;
    final last = cols.length - 1, netAt = cols.indexOf(PayrollCol.net);
    final s = XSheet(g.sheet)..centered = true;
    for (final (i, c) in cols.indexed) {
      s.widths[i] = c.width;
    }
    s.merge(s.add([XCell(title, XStyle.title)], height: 40), 0, last);
    s.merge(s.add([const XCell(payrollCompany, XStyle.subtitle)]), 0, last);
    s.merge(s.add([const XCell(payrollProject, XStyle.subtitle)]), 0, last);
    final band = s.add([for (var i = 0; i <= last; i++) XCell(i == 0 ? g.heading : null, XStyle.payBand)], height: 34);
    s.merge(band, 0, last);
    s.add([for (final c in cols) XCell(g.label(c), XStyle.payHeader)], height: 36);
    s.repeat = (band, band + 1);
    final mixedShifts = g.rows.map((r) => r.shift).toSet().length > 1;
    num total = 0, dollars = 0;
    for (final (i, r) in g.rows.indexed) {
      final d = g.inDollars ? _Dollars(r) : null;
      total += r.net;
      dollars += d?.net ?? 0;
      XCell cell([Object? v]) => XCell(v, XStyle.pay);
      XCell money(num v, [num? usd]) => d == null ? XCell(v, XStyle.payMoney) : cell(_usd(usd ?? d.of(v)));
      XCell extra(num v) => v == 0 ? cell() : money(v);
      s.add([
        for (final c in cols)
          switch (c) {
            PayrollCol.no => cell(i + 1),
            PayrollCol.name => XCell(r.name, _nameStyle(g.kind, r.title)),
            PayrollCol.title => cell(mixedShifts && shiftName != null ? '${r.title} / ${shiftName(r.shift)}' : r.title),
            PayrollCol.phone => cell(r.phone),
            PayrollCol.food => extra(r.food),
            PayrollCol.monthly => money(r.monthlySalary, d?.monthly),
            PayrollCol.days => cell(r.workDays),
            PayrollCol.daily => money(r.daily, d?.daily),
            PayrollCol.extraDays => cell(r.overtimeDays == 0 ? null : r.overtimeDays),
            PayrollCol.fines => extra(r.deductions),
            // هەموو پارەی ئیشی زیادە: ڕۆژەکان × ڕۆژانە، و ئەوەی بە پارە تۆمار کراوە
            PayrollCol.bonus => extra(r.overtime),
            PayrollCol.notes => cell(payrollNoteForSheet(r.notes, inDollars: d != null)),
            PayrollCol.net => money(r.net, d?.net),
            PayrollCol.sign => paid.contains(r.workerId) ? const XCell('✓', XStyle.payDone) : cell(),
          },
      ], height: 38);
    }
    final end = s.rows.length, net = col(netAt);
    s.add([
      for (var i = 0; i <= last; i++)
        i == 0
            ? XCell(g.inDollars ? 'کۆی گشتی بە دۆلار' : 'کۆی گشتی', XStyle.payTotal)
            : i != netAt
            ? const XCell(null, XStyle.payTotal)
            : XCell(g.inDollars ? _usd(dollars) : XFormula('SUM($net${band + 2}:$net$end)', total), XStyle.payTotalMoney),
    ], height: 32);
    s.merge(end + 1, 0, netAt - 1);
    sheets.add(s);
    final rate = g.rows.map((r) => r.dollars).nonNulls.firstOrNull;
    summary.add((
      g.place,
      total,
      names.add(sheetRef(g.sheet)) && !g.inDollars ? '${sheetRef(g.sheet)}!$net${end + 1}' : null,
      g.rows.length,
      rate == null ? '' : 'مووچەی دۆلاری: ${_commas(rate.$1)}\$ × ${_commas(rate.$2)}',
    ));
  }
  if (sheets.isEmpty) {
    sheets.add(XSheet('مووچە')..add([const XCell('هیچ کەسێک نییە', XStyle.subtitle)]));
  } else {
    sheets.add(_summarySheet(summary, month, advance));
  }
  return buildXlsx(sheets);
}

/// 📊 پووختەی مووچە — پەڕەی کۆتایی لیستی کۆمپانیا
XSheet _summarySheet(List<(String, num, String?, int, String)> summary, DateTime month, num? advance) {
  final p = XSheet('پووختەی مووچە')..centered = true;
  for (final (i, w) in [6.0, 38.0, 22.0, 10.0, 34.0].indexed) {
    p.widths[i] = w;
  }
  List<XCell> wide(String? label, XStyle style, [Object? amount, XStyle? money]) => [
    XCell(label, style),
    XCell(null, style),
    XCell(amount, money ?? style),
    XCell(null, style),
    XCell(null, style),
  ];
  p.merge(p.add(wide(payrollCompany, XStyle.payBand), height: 36), 0, 4);
  final heading = 'پوختەی لیستی مووچەی مانگی ${month.month}_${month.year} زۆنی(2)ی کەلار';
  p.merge(p.add(wide(heading, XStyle.payBand), height: 34), 0, 4);
  p.add([
    for (final h in const ['ژ', 'شوێن', 'بڕی پارە', 'ڕێژە', 'تێبینی']) XCell(h, XStyle.payHeader),
  ], height: 30);
  final first = p.rows.length + 1;
  for (final (i, (place, total, ref, count, note)) in summary.indexed) {
    p.add([
      XCell(i + 1, XStyle.pay),
      XCell(place, XStyle.pay),
      XCell(ref == null ? total : XFormula(ref, total), XStyle.payMoney),
      XCell(count, XStyle.pay),
      XCell(note, XStyle.pay),
    ], height: 28);
  }
  final all = summary.fold<num>(0, (a, x) => a + x.$2), end = p.rows.length;
  void red(String label, Object? amount) =>
      p.merge(p.add(wide(label, XStyle.payTotal, amount, XStyle.payTotalMoney), height: 28), 0, 1);
  red('کۆی گشتی موچە', XFormula('SUM(C$first:C$end)', all));
  red('کۆی گشتی پێشینەی داواکراوی موچە', advance);
  red('کۆی پارەی زیادەی موچە',
      XFormula('IF(C${end + 2}="","",C${end + 2}-C${end + 1})', advance == null ? null : advance - all));
  return p;
}

class PayrollExcel {
  /// دروستکردن و ناردنی (Share) فایلەکە
  static Future<String?> share(List<PayrollRow> rows, DateTime month,
      {String Function(String shift)? shiftName, Set<int> paid = const {}, num? advance}) async {
    final bytes = buildPayrollXlsx(rows, month, shiftName: shiftName, paid: paid, advance: advance);
    final name = 'lista_mucha_${month.year}_${month.month.toString().padLeft(2, '0')}.xlsx';
    return exportFile(bytes, name, subject: 'لیستی مووچەی مانگی ${monthLabel(month)}');
  }
}
