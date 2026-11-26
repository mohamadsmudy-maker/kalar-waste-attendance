import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/staff_list_excel.dart';

void main() {
  test('staff list: grouped by workplace, notes for missing data', () {
    const workers = [
      AttWorker(id: 1, team: 'street', name: 'کرێکاری یەکەم سێیەم', phone: '07500000001',
          shifts: [AttShiftSalary('morning', 330000)]),
      AttWorker(id: 2, team: 'street', name: 'دوو ناو', phone: '', job: 'driver',
          shifts: [AttShiftSalary('morning', 400000)]),
      AttWorker(id: 3, team: 'street', name: 'ستافی ئیدارە یەک', phone: '07500000003', job: 'staff', title: 'پاسەوان',
          shifts: [AttShiftSalary('morning', 500000)]),
    ];
    final bytes = buildStaffListXlsx(
      workers: workers,
      teamName: (k) => k == 'street' ? 'کرێکارانی سەر جادە' : k,
      shiftName: (k) => k == 'morning' ? 'شەفتی بەیانیان' : k,
      teamOrder: const ['street'],
    );
    final zip = ZipDecoder().decodeBytes(bytes);
    final shared = utf8.decode(zip.findFile('xl/worksheets/sheet1.xml')!.content as List<int>);
    expect(shared, contains('ئیدارە  (1 کەس)'));
    expect(shared, contains('کرێکارانی سەر جادە  (2 کەس)'));
    expect(shared, contains('پاسەوان'));
    expect(shared, contains('ناوی سیانی تەواو نییە، ژمارەی مۆبایل نییە'));
    expect(shared, contains('07500000001'), reason: 'phone stays text with its leading zero');
    expect(zip.findFile('xl/worksheets/sheet2.xml'), isNotNull, reason: 'summary sheet');
  });
}
