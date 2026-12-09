import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/staff_reports.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';

void main() {
  test('expiring documents: family owner, card sides merged, labels', () {
    final rows = [
      for (final side in ['پێشەوە', 'پشتەوە'])
        {
          'id': side,
          'worker_id': 7,
          'name': 'ئاسۆ',
          'team': 'street',
          'title': 'کارتی نیشتمانی - $side',
          'relation': 'child',
          'person': 'سارا',
          'expires_on': '2026-12-20',
          'days_left': 11,
        },
    ];
    final l = ExpiringDoc.dedupe([for (final r in rows) ExpiringDoc.fromMap(r)]);
    expect(l, hasLength(1));
    expect(l.single.title, 'کارتی نیشتمانی');
    expect(l.single.owner, 'منداڵ: سارا');
    expect(l.single.expired, isFalse);
    expect(ExpiringDoc.label(11), '11 ڕۆژی ماوە');
    expect(ExpiringDoc.label(0), 'ئەمڕۆ بەسەردەچێت');
    expect(ExpiringDoc.label(-3), '3 ڕۆژە بەسەرچووە');
  });

  test('leave balance and supervisor rows parse', () {
    final b = LeaveBalance.fromJson({'year': 2026, 'allowance': 20, 'annual': 23, 'sick': 1})!;
    expect(b.remaining, -3);
    expect(LeaveBalance.fromJson(null), isNull);
    final r = SupervisorRow.fromMap({
      'team': 'street',
      'team_name': 'سەر جادە',
      'shift': 'morning',
      'shift_name': 'بەیانی',
      'expected': 20,
      'on_time': 15,
      'late': 3,
      'missing': 2,
      'avg_late_minutes': 42,
      'deduction_amount': 25000,
    });
    expect(r.onTimeRate, .75);
    expect(r.avgLateMinutes, 42);
    expect(const SupervisorRow(team: 'a', teamName: 'a', shift: 'b', shiftName: 'b').onTimeRate, isNull);
  });

  testWidgets('supervisor report lists the worst team first', (tester) async {
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: SupervisorReportScreen(
          initialMonth: DateTime(2026, 11),
          loader: (_) async => const [
            SupervisorRow(
              team: 'a',
              teamName: 'تیمی باش',
              shift: 'm',
              shiftName: 'بەیانی',
              supervisors: 'هێمن',
              expected: 20,
              onTime: 20,
            ),
            SupervisorRow(
              team: 'b',
              teamName: 'تیمی خراپ',
              shift: 'm',
              shiftName: 'بەیانی',
              expected: 20,
              onTime: 10,
              late: 4,
              missing: 6,
              avgLateMinutes: 35,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    final good = tester.getTopLeft(find.text('تیمی باش • بەیانی')).dy;
    final bad = tester.getTopLeft(find.text('تیمی خراپ • بەیانی')).dy;
    expect(bad, lessThan(good));
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('چاودێری بۆ دانەنراوە'), findsOneWidget);
    expect(find.text('35 خولەک'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('expiring documents screen shows expired and soon', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: ExpiringDocsScreen(
          loader: (_) async => [
            ExpiringDoc(
              workerId: 1,
              name: 'ئاسۆ',
              team: 't',
              title: 'مۆڵەتی شۆفێری',
              owner: 'خۆی',
              expiresOn: DateTime(2026, 12, 1),
              daysLeft: -8,
            ),
          ],
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ئاسۆ'), findsOneWidget);
    expect(find.text('8 ڕۆژە بەسەرچووە'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
