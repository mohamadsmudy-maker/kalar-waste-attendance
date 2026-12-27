// test/payroll_excel_test.dart
//
// 💰 لیستی مووچەی Excel: پەڕەکان، ستوونەکان و کۆی گشتی.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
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
