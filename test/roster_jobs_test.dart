// test/roster_jobs_test.dart — 🚚 لیستی چاودێر: شۆفێران و کرێکاران بە جیا
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

Future<void> _open(WidgetTester t, List<AttRosterEntry> roster) async {
  t.view.physicalSize = const Size(412, 3000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: AttendanceScreen(
      testData: (const [AttTeam(key: 'street', name: 'سەر جادە')], const [AttShift(key: 'morning', name: 'بەیانیان')], roster),
      testStatus: AttStatus(date: DateTime(2026, 12, 23), now: '06:30', deadline: '07:00'),
    ),
  ));
  await t.pump();
}

void main() {
  final roster = [
    const AttRosterEntry(workerId: 1, name: 'ئەحمەد'),
    const AttRosterEntry(workerId: 2, name: 'بەختیار', job: 'driver'),
    const AttRosterEntry(workerId: 3, name: 'دانا'),
    const AttRosterEntry(workerId: 4, name: 'هێمن', job: 'driver'),
    const AttRosterEntry(workerId: 5, name: 'سامان'),
  ];

  test('the job comes from the server; an older server means worker', () {
    expect(AttRosterEntry.fromMap(const {'worker_id': 1, 'name': 'x', 'job': 'driver'}).isDriver, isTrue);
    expect(AttRosterEntry.fromMap(const {'worker_id': 1, 'name': 'x'}).isDriver, isFalse);
  });

  testWidgets('two buttons under the filters: workers or drivers only, again for everyone', (t) async {
    await _open(t, roster);
    expect(find.text('کرێکار  3'), findsOneWidget);
    expect(find.text('شۆفێر  2'), findsOneWidget);
    expect(find.text('بەختیار'), findsOneWidget);
    expect(find.text('ئەحمەد'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('job-driver')));
    await t.pump();
    expect(find.text('بەختیار'), findsOneWidget);
    expect(find.text('ئەحمەد'), findsNothing);
    expect(find.text('2.'), findsOneWidget, reason: 'numbered 1..2 among drivers');
    await t.tap(find.text('هێمن'));
    await t.pump();
    expect(find.textContaining('1 ئامادەنەبوون لە 5'), findsOneWidget, reason: 'sending still covers everyone');

    await t.tap(find.byKey(const ValueKey('job-worker')));
    await t.pump();
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.text('بەختیار'), findsNothing);

    await t.tap(find.byKey(const ValueKey('job-worker')));
    await t.pump();
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.text('بەختیار'), findsOneWidget, reason: 'tapping again shows everyone');
  });

  testWidgets('only workers: no buttons', (t) async {
    await _open(t, [for (final r in roster) if (!r.isDriver) r]);
    expect(find.byKey(const ValueKey('job-driver')), findsNothing);
  });
}
