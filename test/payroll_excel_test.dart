// test/payroll_excel_test.dart
//
// 💰 لیستی مووچەی Excel: پەڕەکان، ستوونەکان و کۆی گشتی.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
import 'package:kalar_waste_attendance/services/payroll_import.dart';
import 'package:kalar_waste_attendance/services/xlsx_reader.dart';
import 'package:kalar_waste_attendance/services/xlsx_writer.dart';

final sample = [
  const PayrollRow(workerId: 1, name: 'کاوە سەعید عومەر', job: 'supervisor', title: 'چاودێر/ناوبازاڕ', shift: 'morning',
      phone: '07504526963', monthlySalary: 600000, daily: 20000, net: 600000),
  const PayrollRow(workerId: 2, name: 'دیاری جەمال حەسەن', job: 'staff', title: 'ڕێکخەری ژمێریاری', shift: 'morning',
      monthlySalary: 850000, daily: 28333, food: 100000, net: 950000),
  const PayrollRow(workerId: 3, name: 'سیروان کەمال ئەحمەد', job: 'worker', title: 'ژینگەپارێز', shift: 'morning',
      phone: '07500295918', monthlySalary: 300000, daily: 10000, daysAbsent: 2, workDays: 28, net: 280000,
      notes: '2 ڕۆژ ئامادەنەبوون'),
  const PayrollRow(workerId: 4, name: 'هاوڕێ فەرید سالح', job: 'worker', title: 'ژینگەپارێز', shift: 'evening',
      monthlySalary: 150000, daily: 5000, net: 150000),
  const PayrollRow(workerId: 5, name: 'بەرزان ناصح کەریم', job: 'driver', title: 'شۆفێر', shift: 'morning',
      phone: '07502895338', monthlySalary: 400000, daily: 13333, overtimeDays: 6, overtime: 80000, net: 480000,
      notes: 'ئیزافی 6 ڕۆژ (5 هەینی + 1 پشووی سەری ساڵ)'),
  const PayrollRow(workerId: 6, name: 'شێرکۆ هادی ئەمین', job: 'driver', title: 'شۆفێر', shift: 'morning',
      monthlySalary: 400000, daily: 13333, deductions: 5000, net: 395000, notes: 'لێبڕین 5,000'),
  const PayrollRow(workerId: 5, name: 'بەرزان ناصح کەریم', job: 'driver', title: 'شۆفێر', shift: 'evening',
      monthlySalary: 400000, daily: 13333, net: 400000),
  const PayrollRow(workerId: 8, name: 'ئارام حەمید ڕەشید', job: 'staff', title: 'شۆفێری سەرۆکی شارەوانی', shift: 'morning',
      monthlySalary: 400000, daily: 13333, net: 400000, payrollGroup: 'شارەوانی'),
  const PayrollRow(workerId: 7, name: 'JOHN SAMPLE', job: 'worker', title: 'ژینگەپارێز', foreignWorker: true,
      shift: 'morning', monthlySalary: 300000, daily: 10000, net: 300000),
  const PayrollRow(workerId: 7, name: 'JOHN SAMPLE', job: 'worker', title: 'ژینگەپارێز', foreignWorker: true,
      shift: 'evening', monthlySalary: 150000, daily: 5000, net: 150000),
];

String _part(Uint8List xlsx, String name) =>
    utf8.decode(ZipDecoder().decodeBytes(xlsx).findFile(name)!.content as List<int>);

/// ڕیزێکی پەڕەی پووختە بەپێی ناونیشانەکەی: خانەی «بڕی پارە»
Object? _summary(Uint8List xlsx, String label) =>
    readXlsx(xlsx).last.rows.firstWhere((r) => r.contains(label)).elementAtOrNull(2);

/// کرێکاری بیانی بە مووچەی دۆلاری
PayrollRow _usdRow(int id, {int days = 30, num overtime = 0, num rate = 1500, String notes = ''}) => PayrollRow(
    workerId: id, name: 'WORKER $id', job: 'worker', title: 'ژینگەپارێز', foreignWorker: true, shift: 'morning',
    monthlySalary: 300 * rate, daily: 10 * rate, workDays: days, overtime: overtime, overtimeMoney: overtime,
    net: 10 * rate * days + overtime, notes: '300\$ × ${rate == 1500 ? '1,500' : rate}$notes');

void main() {
  test('column names', () {
    expect(col(0), 'A');
    expect(col(12), 'M');
    expect(col(26), 'AA');
  });

  test('rows are split into the company sheets', () {
    final g = payrollGroups(sample);
    expect(g.map((x) => x.sheet).toList(), ['ئیدارە', 'شارەوانی', 'شۆفێران', 'شۆفێر ئێواران', 'بەیانیان', 'ئێواران', 'ژینگەی بیانی']);
    expect(g[0].rows.length, 2);
    expect(g[1].rows.single.name, 'ئارام حەمید ڕەشید');
    expect(g[2].rows.length, 2);
    expect(g[6].rows.length, 2, reason: 'foreign workers: both shifts in one sheet');
    expect(g.expand((x) => x.rows).length, sample.length, reason: 'nobody is lost or duplicated');
  });

  test('builds a valid xlsx', () {
    final bytes = buildPayrollXlsx(sample, DateTime(2024, 12), shiftName: (k) => k == 'morning' ? 'بەیانیان' : 'ئێواران');
    final zip = ZipDecoder().decodeBytes(bytes);
    final names = zip.files.map((f) => f.name).toSet();
    expect(names, containsAll(['[Content_Types].xml', 'xl/workbook.xml', 'xl/styles.xml', 'xl/worksheets/sheet8.xml']));
    final wb = utf8.decode(zip.findFile('xl/workbook.xml')!.content as List<int>);
    expect(wb, contains('name="شۆفێر ئێواران"'));
    expect(wb, contains('name="پووختەی مووچە"'));
    final summary = utf8.decode(zip.findFile('xl/worksheets/sheet8.xml')!.content as List<int>);
    expect(summary, contains('ژینگەپارێزانی بیانی'));
    expect(summary, contains('کۆی گشتی موچە'));
    final drivers = utf8.decode(zip.findFile('xl/worksheets/sheet3.xml')!.content as List<int>);
    expect(drivers, contains('rightToLeft="1"'));
    expect(drivers, contains('بۆ مانگی 12 / 2024'));
    expect(drivers, contains('<v>480000</v>'));
    expect(drivers, contains('<v>875000</v>'), reason: 'total received');
    final out = Platform.environment['PAYROLL_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  test('every style is written, with matching counts', () {
    final xml = _part(buildPayrollXlsx(sample, DateTime(2024, 12)), 'xl/styles.xml');
    int items(String list, String item) {
      final m = RegExp('<$list count="(\\d+)">([\\s\\S]*?)</$list>').firstMatch(xml)!;
      final n = RegExp('<$item[ >]').allMatches(m[2]!).length;
      expect(n, int.parse(m[1]!), reason: list);
      return n;
    }

    expect(items('cellXfs', 'xf'), XStyle.values.length + 1);
    for (final (list, item, id) in [('fonts', 'font', 'fontId'), ('fills', 'fill', 'fillId'), ('borders', 'border', 'borderId')]) {
      final n = items(list, item);
      expect(RegExp('$id="(\\d+)"').allMatches(xml).every((m) => int.parse(m[1]!) < n), isTrue, reason: id);
    }
  });

  test('each sheet has the columns of the company list', () {
    final g = {for (final x in payrollGroups(sample)) x.sheet: x.columns.map(x.label).toList()};
    const all = [
      'ژ', 'ناوی سیانی', 'ناونیشانی کار', 'ژ.مۆبایل', 'دەرماڵەی خواردن', 'موچەی مانگانە', 'ڕۆژی کار', 'موچەی ڕۆژانە',
      'ڕۆژانی ئیشی زیادە', 'لێبڕین', 'پاداشت', 'تێبینی', 'موچەی وەرگیراو', 'ئیمزا', //
    ];
    expect(g['بەیانیان'], all);
    expect(g['شۆفێران'], all);
    expect(g['ئیدارە'], [for (final c in all) switch (c) { 'ڕۆژانی ئیشی زیادە' => 'ئیشی زیادە', 'لێبڕین' => 'سزا', _ => c }]);
    expect(g['شارەوانی'], [
      'ژ', 'ناوی سیانی', 'ناونیشانی کار', 'ژ.مۆبایل', 'موچەی مانگانە', 'ڕۆژی کار', 'موچەی ڕۆژانە', 'سزا', 'پاداشت',
      'موچەی وەرگیراو', 'واژوو', //
    ]);
    expect(g['شۆفێر ئێواران'], [
      'ژ', 'ناوی سیانی', 'ناونیشانی کار', 'موچەی مانگانە', 'ڕۆژی کار', 'موچەی ڕۆژانە', 'ڕۆژانی ئیشی زیادە', 'سزا',
      'پاداشت', 'تێبینی', 'موچەی وەرگیراو', 'ئیمزا', //
    ]);
    expect(g['ئێواران'], [
      'ژ', 'ناوی سیانی', 'ژمارە موبایل', 'ناونیشانی کار', 'موچەی مانگانە', 'ڕۆژی کار', 'موچەی ڕۆژانە', 'ڕۆژانی ئیشی زیادە',
      'سزا', 'پاداشت', 'تێبینی', 'موچەی وەرگیراو', 'ئیمزا', //
    ]);
    expect(g['ژینگەی بیانی'], [
      'ژ', 'ناوی سیانی', 'ناونیشانی کار', 'موچەی مانگانە', 'ڕۆژی کار', 'موچەی ڕۆژانە', 'پاداشت', 'سزا', 'تێبینی',
      'پوختەی موچە', 'ئیمزا', //
    ]);
  });

  test('a column the company does not have is added only when somebody has a value in it', () {
    List<PayrollCol> cols(PayrollRow r) => payrollGroups([r]).single.columns;
    PayrollRow row({num food = 0, num days = 0, String notes = ''}) => PayrollRow(
        workerId: 1, name: 'ئارام حەمید ڕەشید', job: 'staff', shift: 'morning', payrollGroup: 'شارەوانی',
        food: food, overtimeDays: days, notes: notes);
    final plain = cols(row());
    expect(plain, PayrollSheet.custom.columns);
    final full = cols(row(food: 50000, days: 2, notes: 'جومعان'));
    expect(full.toSet().difference(plain.toSet()), {PayrollCol.food, PayrollCol.extraDays, PayrollCol.notes});
    expect(full.indexOf(PayrollCol.food), full.indexOf(PayrollCol.monthly) - 1);
    expect(full.indexOf(PayrollCol.extraDays), full.indexOf(PayrollCol.daily) + 1);
    expect(full.indexOf(PayrollCol.notes), full.indexOf(PayrollCol.net) - 1);
    // ڕوونکردنەوەی خۆکاری هاوردەکردن نانووسرێت، بۆیە ستوونەکەشی ناوێت
    expect(cols(row(notes: 'لێبڕین 83 (ڕاستکردنەوەی خڕکردنەوە — لیستی مووچەی مانگی ١٠)')), plain);
  });

  test('extra work: the days, and all of its money in the bonus column', () {
    const r = PayrollRow(workerId: 5, name: 'بەرزان ناصح کەریم', job: 'driver', shift: 'morning', monthlySalary: 400000,
        daily: 13333, overtimeDays: 5, overtime: 76667, overtimeMoney: 10000, net: 476750);
    final back = parsePayrollXlsx(buildPayrollXlsx([r], DateTime(2024, 12))).rows.single;
    expect((back.overtimeDays, back.bonus, back.net), (5, 76667, 476750));
  });

  test('totals and the summary are formulas over the right rows', () {
    final bytes = buildPayrollXlsx(sample, DateTime(2024, 12), advance: 5000000);
    final sheets = readXlsx(bytes);
    final wb = _part(bytes, 'xl/workbook.xml');
    var checked = 0;
    for (final (i, s) in sheets.take(sheets.length - 1).indexed) {
      final xml = _part(bytes, 'xl/worksheets/sheet${i + 1}.xml');
      final m = RegExp(r'<c r="([A-Z]+)(\d+)"[^>]*><f>SUM\(([A-Z]+)(\d+):([A-Z]+)(\d+)\)</f><v>(\d+)</v>').firstMatch(xml)!;
      final rows = payrollGroups(sample)[i].rows;
      expect({m[1], m[3], m[5]}, hasLength(1), reason: s.name);
      final c = m[1]!.codeUnitAt(0) - 65, from = int.parse(m[4]!) - 1, to = int.parse(m[6]!) - 1;
      expect(to - from + 1, rows.length, reason: s.name);
      expect([for (var r = from; r <= to; r++) s.cell(r, c)], [for (final r in rows) r.net], reason: s.name);
      expect(num.parse(m[7]!), rows.fold<num>(0, (a, r) => a + r.net));
      // لە پووختەدا بەستراوە بەم خانەیەوە
      expect(_part(bytes, 'xl/worksheets/sheet${sheets.length}.xml'), contains("<f>'${s.name}'!${m[1]}${m[2]}</f>"));
      // ناونیشان و سەردێڕ لە هەموو لاپەڕەیەکی چاپدا
      expect(wb, contains("localSheetId=\"$i\">'${s.name}'!\$4:\$5</definedName>"));
      checked++;
    }
    expect(checked, 7);
  });

  test('summary: rows per place, the advance and what is left', () {
    final total = sample.fold<num>(0, (a, r) => a + r.net);
    final bytes = buildPayrollXlsx(sample, DateTime(2024, 12), advance: 5000000);
    expect(readXlsx(bytes).last.rows.firstWhere((r) => r.contains('ژینگەپارێزانی بیانی')).take(4), [7, 'ژینگەپارێزانی بیانی', 450000, 2]);
    expect(_summary(bytes, 'کۆی گشتی موچە'), total);
    expect(_summary(bytes, 'کۆی گشتی پێشینەی داواکراوی موچە'), 5000000);
    expect(_summary(bytes, 'کۆی پارەی زیادەی موچە'), 5000000 - total);

    final blank = buildPayrollXlsx(sample, DateTime(2024, 12));
    expect(_summary(blank, 'کۆی گشتی پێشینەی داواکراوی موچە'), isNull);
    expect(_summary(blank, 'کۆی پارەی زیادەی موچە') ?? '', '', reason: 'filled in by Excel once the advance is typed');
  });

  test('foreign workers are listed in dollars, and read back with the rate', () {
    final rows = [
      _usdRow(1),
      _usdRow(2, days: 28, notes: '، 2 ڕۆژ ئامادەنەبوون'),
      _usdRow(3, overtime: 30000, notes: ' — جومعان'),
    ];
    final bytes = buildPayrollXlsx([...sample.take(1), ...rows], DateTime(2024, 12));
    final sheet = readXlsx(bytes)[1];
    expect(sheet.name, 'ژینگەی بیانی');
    expect(sheet.rows[5], [1, 'WORKER 1', 'ژینگەپارێز', r'$300', 30, r'$10', null, null, null, r'$300']);
    expect(sheet.rows[6][8], '2 ڕۆژ ئامادەنەبوون', reason: 'the rate is in the summary, not on every row');
    expect(sheet.rows[6][9], r'$280');
    expect(sheet.rows[7].sublist(6, 10), [r'$20', null, 'جومعان', r'$320']);
    expect(sheet.rows[8].whereType<String>(), ['کۆی گشتی بە دۆلار', r'$900']);
    expect(_summary(bytes, 'ژینگەپارێزانی بیانی'), 900 * 1500, reason: 'the summary stays in dinars');
    expect(readXlsx(bytes).last.rows.expand((r) => r), contains(r'مووچەی دۆلاری: 300$ × 1,500'));

    final back = parsePayrollXlsx(bytes);
    expect(back.suggestedRate, 1500);
    expect(back.sheets.last.usd, isTrue);
    expect(back.sheets.last.total(1500), rows.fold<num>(0, (a, r) => a + r.net));
  });

  test('dollars: rounded dinars become whole dollars again, odd amounts keep the cents', () {
    // 280$ × 1,682.5 = 471,100، بەڵام لیستەکە 471,000ی خڕکراوی هەیە
    const rounded = PayrollRow(workerId: 1, name: 'WORKER 1', job: 'worker', foreignWorker: true, shift: 'morning',
        monthlySalary: 504750, daily: 16825, workDays: 28, net: 471000, notes: '300\$ × 1,682.5، 2 ڕۆژ ئامادەنەبوون');
    const odd = PayrollRow(workerId: 2, name: 'WORKER 2', job: 'worker', foreignWorker: true, shift: 'morning',
        monthlySalary: 504750, daily: 16825, workDays: 30, deductions: 10000, net: 494750, notes: '300\$ × 1,682.5، لێبڕین 10,000');
    final s = readXlsx(buildPayrollXlsx(const [rounded, odd], DateTime(2024, 12))).first;
    expect(s.rows[5][9], r'$280');
    expect((s.rows[6][7], s.rows[6][9]), (r'$5.94', r'$294.06'));
  });

  test('one foreign worker without a rate: the whole sheet stays in dinars', () {
    final bytes = buildPayrollXlsx([_usdRow(1), sample.last], DateTime(2024, 12));
    final sheet = readXlsx(bytes).first;
    expect(sheet.rows[5][9], 450000);
    expect(sheet.rows[7].whereType<num>(), [600000]);
    expect(sheet.rows[5][8], r'300$ × 1,500');
  });

  test('names are coloured by work place, like the company list', () {
    PayrollRow worker(int id, String title) =>
        PayrollRow(workerId: id, name: 'کەسی $id', job: 'worker', title: title, shift: 'morning', net: 1000);
    final xml = _part(
        buildPayrollXlsx([
          worker(1, 'ژینگەپارێز سەر کابیسە'),
          worker(2, 'ژینگە پارێز ناو بازار'),
          worker(3, 'ژینگەپارێز سەر گڵابە'),
          worker(4, 'ژینگەپارێز'),
        ], DateTime(2024, 12)),
        'xl/worksheets/sheet1.xml');
    int style(int row) => int.parse(RegExp('<c r="B$row" s="(\\d+)"').firstMatch(xml)![1]!) - 1;
    expect([for (var r = 6; r < 10; r++) XStyle.values[style(r)]], [XStyle.payGrey, XStyle.payBlue, XStyle.payOrange, XStyle.pay]);
  });

  test('paid workers get a green ✓ in the signature cell, others stay blank', () {
    final first = sample.first.workerId;
    final with_ = buildPayrollXlsx(sample, DateTime(2024, 12), paid: {first});
    final without = buildPayrollXlsx(sample, DateTime(2024, 12));
    String all(List<int> b) => ZipDecoder()
        .decodeBytes(b)
        .files
        .where((f) => f.name.startsWith('xl/worksheets/'))
        .map((f) => utf8.decode(f.content as List<int>))
        .join();
    expect(all(with_), contains('✓'));
    expect(all(without), isNot(contains('✓')));
  });

  test('optional: build from a payroll JSON dump', () {
    final src = Platform.environment['PAYROLL_JSON'];
    final out = Platform.environment['PAYROLL_JSON_OUT'];
    if (src == null || out == null) return;
    final rows = [
      for (final m in jsonDecode(File(src).readAsStringSync().trim()) as List)
        PayrollRow.fromMap(Map<String, dynamic>.from(m as Map)),
    ];
    File(out).writeAsBytesSync(
        buildPayrollXlsx(rows, DateTime(2026, 10), shiftName: (k) => k == 'morning' ? 'بەیانیان' : 'ئێواران'));
  });

  test('تێبینی لیست: ڕوونکردنەوەی هاوردەکردن لادەچێت، تێبینی دەستی و دۆلار دەمێنن', () {
    expect(
      payrollNoteForSheet('ئیزافی 133,333 (پاداشت/ئیشی زیادە — لیستی مووچەی مانگی ١٠)، '
          'لێبڕین 83 (ڕاستکردنەوەی خڕکردنەوە — لیستی مووچەی مانگی ١٠)'),
      '',
    );
    expect(
      payrollNoteForSheet('300\$ × 1,682.5، 2 ڕۆژ ئامادەنەبوون، ئیزافی 83 (ڕاستکردنەوەی خڕکردنەوە — لیستی مووچەی مانگی ١٠)'),
      '300\$ × 1,682.5، 2 ڕۆژ ئامادەنەبوون',
    );
    expect(payrollNoteForSheet('300\$ × 1,682.5، 2 ڕۆژ ئامادەنەبوون', inDollars: true), '2 ڕۆژ ئامادەنەبوون');
    expect(payrollNoteForSheet('300\$ × 1,676 — جومعان', inDollars: true), 'جومعان');
    expect(payrollNoteForSheet('300\$ × 1,676', inDollars: true), '');
    expect(payrollNoteForSheet('جومعان'), 'جومعان');
    expect(payrollNoteForSheet('لە ڕۆژی 20 دەستی پێکردووە، 2 ڕۆژ ئامادەنەبوون'), 'لە ڕۆژی 20 دەستی پێکردووە، 2 ڕۆژ ئامادەنەبوون');
    expect(payrollNoteForSheet('ئیزافی 6 ڕۆژ (5 هەینی + 1 پشووی سەری ساڵ)'), 'ئیزافی 6 ڕۆژ (5 هەینی + 1 پشووی سەری ساڵ)');
  });

  test('days before the start or after leaving are unpaid but not absences', () {
    int absent(int days, String notes) =>
        PayrollRow.fromMap({'worker_id': 1, 'name': 'x', 'shift': 'morning', 'days_absent': days, 'notes': notes}).daysAbsent;
    expect(absent(27, 'وازی هێناوە'), 0);
    expect(absent(29, 'وازی هێناوە، 2 ڕۆژ ئامادەنەبوون'), 2);
    expect(absent(19, 'لە ڕۆژی 20 دەستی پێکردووە'), 0);
    expect(absent(23, 'ئەم شەفتەی نەماوە، لێبڕین 5,000'), 0);
    expect(absent(3, '3 ڕۆژ ئامادەنەبوون، لێبڕین 5,000 (وازی هێناوە)'), 3, reason: 'a typed note changes nothing');
    expect(absent(4, ''), 4, reason: 'months imported from the company list have no such note');
  });
}
