// test/month_grid_pdf_test.dart
//
// خشتەی ئامادەنەبوونی هەموو کرێکاران: ٢٠٠ کرێکار ← ٦ لاپەڕەی A4 ی ئاسۆیی (٣٥ لە هەر لاپەڕەیەک).
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/attendance_pdf_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:pdf/widgets.dart' as pw;

void main() {
  test('month codes', () {
    const r = MonthGridRow(workerId: 1, name: 'x', team: 't', shift: 's', codes: 'PPAL-P', early: {3});
    expect(r.code(1), 'P');
    expect(r.code(3), 'A');
    expect(r.code(4), 'L');
    expect(r.code(40), '-');
    expect(r.count('P'), 3);
    expect(r.count('A'), 1);
  });

  test('a borrowed person carries his own team\'s name', () async {
    final rows = [
      for (final from in ['Street', null])
        MonthGridRow.fromMap({
          'worker_id': 1, 'name': 'Aram', 'team': 'compactor', 'shift': 'morning', 'codes': '----PP', 'early': [5],
          'borrowed_from': from,
        }),
    ];
    expect([for (final r in rows) r.borrowedFrom], ['Street', null]);
    for (final showShift in [true, false]) {
      final bytes = await AttendancePdfService.buildMonthGrid(
        month: DateTime(2026, 4),
        rows: rows,
        shiftName: (s) => s,
        title: 'compactor',
        showShift: showShift,
        font: pw.Font.helvetica(),
        bold: pw.Font.helveticaBold(),
      );
      expect(bytes, isNotEmpty);
    }
  });

  test('200 workers fit on 6 landscape pages', () async {
    final rows = [
      for (var i = 0; i < 200; i++)
        MonthGridRow(workerId: i, name: 'Worker $i', team: 'street', shift: 'morning', codes: 'P' * 30, early: {if (i == 5) 14}),
    ];
    final bytes = await AttendancePdfService.buildMonthGrid(
      month: DateTime(2026, 4),
      rows: rows,
      shiftName: (s) => s,
      title: 'all',
      font: pw.Font.helvetica(),
      bold: pw.Font.helveticaBold(),
    );
    final text = latin1.decode(bytes, allowInvalid: true);
    expect(RegExp(r'/Type\s*/Page[^s]').allMatches(text).length, 6);
  });
}
