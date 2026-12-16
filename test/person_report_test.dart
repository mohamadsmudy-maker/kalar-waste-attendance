import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/person_report_screen.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';

void main() {
  for (final size in const [Size(400, 900), Size(1400, 900)]) {
    testWidgets('person report: 12 months, chart and store moves ($size)', (t) async {
      await t.binding.setSurfaceSize(size);
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
        home: PersonReportScreen(
          workerId: 7,
          name: 'ئاراز',
          month: DateTime(2026, 11),
          payroll: (m) async => [
            PayrollRow(
                workerId: 7,
                name: 'ئاراز',
                job: 'worker',
                shift: 'morning',
                workDays: 26,
                daysAbsent: m.month == 11 ? 3 : 1,
                deductions: 30000,
                net: 450000),
            const PayrollRow(workerId: 8, name: 'x', job: 'worker', shift: 'morning'),
          ],
          history: () async => [
            StoreMove(id: 1, at: DateTime(2026, 11, 4), kind: 'out', item: 'هێلەک', unit: 'دانە', qty: 1, workerId: 7),
          ],
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('person-report')), findsOneWidget);
      expect(find.byKey(const Key('person-chart')), findsOneWidget);
      await t.scrollUntilVisible(find.textContaining('هێلەک'), 300,
          scrollable: find.descendant(of: find.byKey(const Key('person-report')), matching: find.byType(Scrollable)).first);
      expect(find.textContaining('هێلەک'), findsWidgets);
    });
  }
}
