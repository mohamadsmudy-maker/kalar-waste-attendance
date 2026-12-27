// test/attendance_sheet_excel_test.dart
//
// 📋 لیستی ئامادەبوونی مانگانە (شێوەی لیستی چاودێرەکان).
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/attendance_sheet_excel.dart';
import 'package:kalar_waste_attendance/services/xlsx_writer.dart';

String codes(int seed) => String.fromCharCodes([
      for (var d = 1; d <= 30; d++)
        (d > 24 ? '-' : (d + seed) % 11 == 0 ? 'A' : (seed == 3 && d >= 10 && d <= 12) ? 'L' : 'P').codeUnitAt(0),
    ]);

final rows = [
  MonthGridRow(workerId: 9, name: 'زریان قادر ئەحمەد', team: 'compactor', shift: 'evening', codes: codes(1), job: 'driver'),
  MonthGridRow(workerId: 1, name: 'سەردار عەزیز فەتاح', team: 'compactor', shift: 'morning', codes: codes(0), job: 'supervisor'),
  MonthGridRow(workerId: 2, name: 'سۆران حسێن محەمەد', team: 'compactor', shift: 'morning', codes: codes(2), job: 'driver'),
  MonthGridRow(workerId: 3, name: 'نەوزاد عەلی کەریم', team: 'compactor', shift: 'morning', codes: codes(3), job: 'driver'),
  MonthGridRow(workerId: 4, name: 'ڕێبین فاروق سالح', team: 'compactor', shift: 'morning', codes: codes(4)),
  MonthGridRow(workerId: 5, name: 'دانا شێرزاد عومەر', team: 'compactor', shift: 'morning', codes: codes(5)),
  MonthGridRow(workerId: 5, name: 'دانا شێرزاد عومەر', team: 'compactor', shift: 'evening', codes: codes(6)),
  MonthGridRow(workerId: 9, name: 'زریان قادر ئەحمەد', team: 'compactor', shift: 'morning', codes: codes(7), job: 'driver'),
  MonthGridRow(workerId: 20, name: 'هەڤاڵ جەبار حەسەن', team: 'street', shift: 'morning', codes: codes(8), job: 'driver', title: 'شۆفێر گسک'),
];

void main() {
  test('job column and order follow the supervisors\' sheets', () {
    final list = sheetOrder(rows.where((r) => r.team == 'compactor').toList(), ['morning', 'evening']);
    expect(list.first.job, 'supervisor');
    expect([for (final r in list) sheetJob(r)], [
      'چاودێر',
      'شۆفێر',
      'شۆفێر',
      'شۆفێر',
      'ژینگەپارێز_بەیانیان',
      'ژینگەپارێز_بەیانیان',
      'شۆفێر_ئێواران',
      'ژینگەپارێز_ئێواران',
    ]);
    expect(sheetJob(rows.last), 'شۆفێر گسک');
  });

  test('people borrowed from another team come last in their shift, with their own team named', () {
    MonthGridRow row(String name, String shift, {String job = 'worker', String title = '', String? from, String codes = 'PP'}) =>
        MonthGridRow(workerId: name.hashCode, name: name, team: 'compactor', shift: shift, codes: codes, job: job, title: title,
            borrowedFrom: from);
    final list = [
      row('ئا', 'morning', from: 'سەر جادە', codes: '----PP'),
      row('ئب', 'evening'),
      row('ب', 'morning', title: 'ژینگەپارێز سەر کابیسە', codes: 'PPPPAA'),
      row('پ', 'morning', job: 'driver'),
      row('ت', 'morning', job: 'driver', title: 'شۆفێر گسک', from: 'سەر جادە', codes: '-----P'),
    ];
    expect([for (final r in sheetOrder(list, ['morning', 'evening'])) '${r.name} ${sheetJob(r)}'], [
      'پ شۆفێر',
      'ب ژینگەپارێز سەر کابیسە_بەیانیان',
      'ت شۆفێر گسک (سەر جادە)',
      'ئا ژینگەپارێز (سەر جادە)_بەیانیان',
      'ئب ژینگەپارێز_ئێواران',
    ]);
    String text(List<MonthGridRow> rows) {
      final zip = ZipDecoder().decodeBytes(
          buildAttendanceSheetXlsx(month: DateTime(2026, 11), rows: rows, teamName: (k) => 'سەیارەی کابیسە'));
      return utf8.decode(zip.findFile('xl/worksheets/sheet1.xml')!.content as List<int>) +
          utf8.decode(zip.findFile('xl/sharedStrings.xml')?.content as List<int>? ?? []);
    }

    expect(text(list), contains('تەنها ئەو ڕۆژانە نووسراون کە لەم تیمە بووە'));
    expect(text([list[1]]), isNot(contains('تەنها ئەو ڕۆژانە نووسراون')), reason: 'no note when nobody was borrowed');
  });

  test('builds one sheet per team, Fridays shaded', () {
    final bytes = buildAttendanceSheetXlsx(
      month: DateTime(2026, 11),
      rows: rows,
      teamName: (k) => k == 'compactor' ? 'سەیارەی کابیسە' : 'سەر جادە',
      teamOrder: const ['street', 'market', 'compactor'],
    );
    final zip = ZipDecoder().decodeBytes(bytes);
    final wb = utf8.decode(zip.findFile('xl/workbook.xml')!.content as List<int>);
    expect(wb.indexOf('سەر جادە'), lessThan(wb.indexOf('سەیارەی کابیسە')), reason: 'team order');
    final sheet = utf8.decode(zip.findFile('xl/worksheets/sheet2.xml')!.content as List<int>);
    expect(sheet, contains('چاودێری_ سەردار عەزیز فەتاح'));
    expect(sheet, contains('بۆ مانگی 11/2026'));
    expect(sheet, contains('کۆ گشتی'));
    expect('<c r="AH3"'.allMatches(sheet).length, 1, reason: '30 day columns + total in AH');
    expect(sheet, contains('ئامادەنەبوون'));
    expect(sheet, contains('<c r="AJ3"'), reason: 'absent and leave columns after the total');
    expect(sheet, isNot(contains('لە تیمی تر')), reason: 'no other-team column when nobody moved');
    final out = Platform.environment['SHEET_OUT'];
    if (out != null) File(out).writeAsBytesSync(bytes);
  });

  test('absent ✗ red, leave ● orange, other team ⇄ blue, with their own counts', () {
    const r = MonthGridRow(workerId: 9, name: 'ئارام', team: 'street', shift: 'morning', codes: 'PAL T-P');
    final bytes = buildAttendanceSheetXlsx(month: DateTime(2026, 11), rows: [r], teamName: (k) => 'سەر جادە');
    final zip = ZipDecoder().decodeBytes(bytes);
    final strings = utf8.decode(zip.findFile('xl/sharedStrings.xml')?.content as List<int>? ?? []);
    final sheet = utf8.decode(zip.findFile('xl/worksheets/sheet1.xml')!.content as List<int>);
    final all = strings + sheet;
    for (final m in ['✓', '✗', '●', '⇄', 'لە تیمی تر']) {
      expect(all, contains(m), reason: m);
    }
    final styles = utf8.decode(zip.findFile('xl/styles.xml')!.content as List<int>);
    expect(styles, contains('FFE8710A'), reason: 'orange');
    expect(RegExp(r'<xf ').allMatches(styles.substring(styles.indexOf('<cellXfs'))).length, XStyle.values.length + 1,
        reason: 'one style per XStyle');
  });
}
