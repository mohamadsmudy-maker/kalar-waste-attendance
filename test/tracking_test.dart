// test/tracking_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

const _teams = [
  AttTeam(key: 'street', name: 'سەر جادە'),
  AttTeam(key: 'market', name: 'ناوبازاڕ'),
];

void main() {
  testWidgets('all teams at once, supervisors labelled', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final asked = <String>[];
    await tester.pumpWidget(MaterialApp(
      home: TrackingScreen(
        teams: _teams,
        overviewLoader: (team, date) async {
          asked.add(team);
          return team == 'street'
              ? [
                  DutyOverview(workerId: 1, name: 'ئەحمەد', team: team, startedAt: DateTime(2026, 11, 23, 5, 31), points: 4),
                  DutyOverview(workerId: 30, name: 'چاودێری جادە', team: team, job: 'supervisor', startedAt: DateTime(2026, 11, 23, 5, 20)),
                ]
              : [DutyOverview(workerId: 3, name: 'سەلام', team: team)];
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(asked, unorderedEquals(['street', 'market']), reason: 'all teams are loaded by default');
    expect(find.text('هەموو تیمەکان'), findsOneWidget);
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.text('سەلام'), findsOneWidget);
    expect(find.text('چاودێر'), findsOneWidget, reason: 'supervisor badge');
    expect(find.text('2 دەستیان بە کار کردووە • 1 دەستیان پێ نەکردووە'), findsOneWidget);

    await tester.tap(find.text('ناوبازاڕ').first);
    await tester.pumpAndSettle();
    expect(find.text('ئەحمەد'), findsNothing);
    expect(find.text('سەلام'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
