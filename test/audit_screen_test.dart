// test/audit_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/audit_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  testWidgets('change log lists who changed what, filterable', (tester) async {
    final asked = <List<String>?>[];
    await tester.pumpWidget(MaterialApp(
      home: AuditScreen(
        loader: ({int? workerId, List<String>? tables, DateTime? before}) async {
          asked.add(tables);
          return [
            AuditEntry(id: 2, at: DateTime(2026, 11, 24, 9, 5), tbl: 'attendance', action: 'update',
                summary: 'کەریم — ئامادەبوون 2026-11-24 (شەفتی بەیانیان): ئامادەنەبوون ← ئامادە', actorName: 'سەرپەرشتیار'),
            AuditEntry(id: 1, at: DateTime(2026, 11, 23, 8, 0), tbl: 'worker_shifts', action: 'update',
                summary: 'کەریم — شەفتی بەیانیان: مووچە: 300,000 ← 350,000', actorName: 'سەرپەرشتیار'),
          ];
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.textContaining('ئامادەنەبوون ← ئامادە'), findsOneWidget);
    expect(find.text('24/11/2026'), findsOneWidget);
    expect(find.text('23/11/2026'), findsOneWidget);
    await tester.tap(find.text('پارە'));
    await tester.pumpAndSettle();
    expect(asked.last, ['adjustments', 'worker_shifts']);
    await tester.enterText(find.byType(TextField), 'مووچە');
    await tester.pump();
    expect(find.textContaining('ئامادەنەبوون ← ئامادە'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
