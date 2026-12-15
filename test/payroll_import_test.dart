// test/payroll_import_test.dart
//
// 📥 هاوردەکردنی لیستی مووچە لە Excel: خوێندنەوەی هەمان فایلی کۆمپانیا.
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/payroll_import_screen.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
import 'package:kalar_waste_attendance/services/payroll_import.dart';
import 'package:kalar_waste_attendance/services/xlsx_reader.dart';

import 'payroll_excel_test.dart' show sample;

void main() {
  final bytes = buildPayrollXlsx(sample, DateTime(2026, 11), shiftName: (k) => k == 'morning' ? 'بەیانیان' : 'ئێواران');

  test('sheet kinds from company sheet names', () {
    expect(sheetKind('ئیدارە', '')!.job, 'office');
    expect(sheetKind('شۆفێر ئێواران', '')!.shift, 'evening');
    expect(sheetKind('شۆفێران', '')!.job, 'driver');
    expect(sheetKind('ئێواران', '')!.job, 'worker');
    expect(sheetKind('ئێواران', '')!.shift, 'evening');
    expect(sheetKind('ژینگەی بیانی', '')!.foreign, isTrue);
    expect(sheetKind('شارەوانی', '')!.group, 'شارەوانی');
    expect(sheetKind('پووختەی مووچە', ''), isNull);
  });

  test('exported payroll reads back with the same people and totals', () {
    final p = parsePayrollXlsx(bytes);
    expect(p.month, DateTime(2026, 11));
    expect(p.rows.length, sample.length);
    expect(p.sheets.map((s) => s.name).toList(),
        ['ئیدارە', 'شارەوانی', 'شۆفێران', 'شۆفێر ئێواران', 'بەیانیان', 'ئێواران', 'ژینگەی بیانی']);
    final total = p.sheets.fold<num>(0, (a, s) => a + s.total(1));
    expect(total, sample.fold<num>(0, (a, r) => a + r.net));
    for (final s in p.sheets) {
      if (s.fileTotal != null) expect(s.rawTotal, s.fileTotal, reason: s.name);
    }
    final ev = p.sheets.firstWhere((s) => s.name == 'شۆفێر ئێواران').rows.single;
    expect(ev.kind.shift, 'evening');
    expect(ev.kind.job, 'driver');
    final ot = p.rows.firstWhere((r) => r.name == 'بەرزان ناصح کەریم' && r.kind.shift == 'morning');
    expect(ot.overtimeDays, 6);
    expect(ot.net, 480000);
    expect(p.rows.where((r) => r.kind.foreign).length, 2);
    final g = p.rows.firstWhere((r) => r.name == 'ئارام حەمید ڕەشید');
    expect(g.toJson(1)['payroll_group'], 'شارەوانی');
  });

  test('dollar rows become dinars with a note', () {
    final r = ImportRow(
        sheet: 'بیانی',
        kind: const ImportSheetKind(job: 'worker', shift: 'morning', foreign: true),
        name: 'X',
        monthly: 300,
        net: 300,
        usd: true);
    final j = r.toJson(1676);
    expect(j['net'], 502800);
    expect(j['monthly_salary'], 502800);
    expect('${j['notes']}', contains('300\$ × 1,676'));
  });

  test('match results are attached to rows', () {
    final p = parsePayrollXlsx(bytes);
    final res = PayrollImport.applyResult({
      'status': 'checked',
      'closed': true,
      'attendance_rows': 5,
      'matches': [
        for (var i = 0; i < p.rows.length; i++)
          {'i': i + 1, 'worker_id': i == 0 ? null : i, 'worker_name': i == 0 ? null : 'N$i', 'by': i == 0 ? null : 'name'},
      ],
    }, p.rows);
    expect(res.unmatched, 1);
    expect(res.matched, p.rows.length - 1);
    expect(res.closed, isTrue);
    expect(p.rows[1].matchedName, 'N1');
  });

  test('comparison with the system: parsed, grouped and exported', () {
    final p = parsePayrollXlsx(bytes);
    final res = PayrollImport.applyResult({
      'status': 'checked',
      'matches': const [],
      'compare': {
        'system_total': 1000,
        'system_rows': 3,
        'same': 1,
        'rows': [
          {'i': 1, 'worker_id': 5, 'name': 'A', 'shift': 'morning', 'file_net': 900, 'system_net': 600, 'file_days': 30, 'system_days': 20},
          {'i': 2, 'worker_id': 6, 'name': 'B', 'shift': 'evening', 'file_net': 100, 'system_net': null},
          {'worker_id': 7, 'name': 'C', 'shift': 'morning', 'file_net': null, 'system_net': 50, 'system_days': 2},
        ],
      },
    }, p.rows);
    final c = res.compare!;
    expect(c.systemTotal, 1000);
    expect(c.same, 1);
    expect(c.differ.single.diff, 300);
    expect(c.onlyFile.single.name, 'B');
    expect(c.onlySystem.single.diff, -50);
    final x = readXlsx(buildCompareXlsx(c, DateTime(2026, 11), 1300, shiftName: (k) => k == 'morning' ? 'بەیانیان' : 'ئێواران'));
    final rows = x.single.rows;
    expect(rows.any((r) => r.contains('A') && r.contains(300)), isTrue);
    expect(rows.any((r) => r.contains('C') && r.contains('تەنها لە سیستەم')), isTrue);
    expect(rows.any((r) => r.contains(1300) && r.contains(1000)), isTrue);
  });

  test('comparison error is reported', () {
    expect(PayrollCompare.fromJson({'error': 'x'})!.error, 'x');
    expect(PayrollCompare.fromJson(null), isNull);
  });

  test('not an Excel file', () {
    expect(() => readXlsx(Uint8List.fromList([1, 2, 3])), throwsA(isA<XlsxFormatException>()));
  });

  testWidgets('import screen shows sheets and the total', (t) async {
    await t.binding.setSurfaceSize(const Size(500, 1400));
    await t.pumpWidget(MaterialApp(
        home: Directionality(textDirection: TextDirection.rtl, child: PayrollImportScreen(debugBytes: bytes))));
    await t.pumpAndSettle();
    expect(find.text('مانگی 11 / 2026'), findsOneWidget);
    expect(find.text('شۆفێر ئێواران'), findsOneWidget);
    expect(find.textContaining('کۆی گشتی • ${sample.length} ناو'), findsOneWidget);
    expect(find.text('پشکنینی ناوەکان'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('compare-only screen explains itself and never offers to close the month', (t) async {
    await t.binding.setSurfaceSize(const Size(500, 1400));
    await t.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl, child: PayrollImportScreen(debugBytes: bytes, compareOnly: true))));
    await t.pumpAndSettle();
    expect(find.text('بەراوردی مووچە لەگەڵ سیستەم'), findsOneWidget);
    expect(find.textContaining('هیچ شتێک ناگۆڕێت'), findsOneWidget);
    expect(find.text('بەراورد لەگەڵ سیستەم'), findsOneWidget);
    expect(find.textContaining('داخستنی مانگی'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });
}
