import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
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
  test('stop time in Kurdish', () {
    expect(attMinutes(45), '45 خولەک');
    expect(attMinutes(60), '1 کاتژمێر');
    expect(attMinutes(80), '1 کاتژمێر و 20 خولەک');
    const r = IdleRow(workerId: 1, name: 'x', team: 'street', workMinutes: 360, stoppedMinutes: 90, stops: 4, longest: 35, detailed: true);
    expect(r.ratio, 0.25);
  });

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

    await tester.dragUntilVisible(
        find.byKey(const ValueKey('team-market')), find.byKey(const ValueKey('team-bar')), const Offset(150, 0));
    await tester.tap(find.byKey(const ValueKey('team-market')));
    await tester.pumpAndSettle();
    expect(find.text('ئەحمەد'), findsNothing);
    expect(find.text('سەلام'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('full-screen map: search, status filter and list inside the map', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: TrackingScreen(
        teams: _teams,
        overviewLoader: (team, date) async => team == 'street'
            ? [
                DutyOverview(
                    workerId: 1, name: 'ئەحمەد', team: team, startedAt: DateTime(2026, 11, 23, 5, 31), lastLat: 34.63, lastLng: 45.32),
                DutyOverview(workerId: 2, name: 'کاروان', team: team),
              ]
            : [DutyOverview(workerId: 3, name: 'سەلام', team: team)],
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('open-full-map')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('open-full-map')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('full-map-search')), findsOneWidget);
    expect(find.text('3 کەس'), findsOneWidget);
    expect(find.text('1 لەسەر نەخشە'), findsWidgets);

    await tester.enterText(find.byKey(const ValueKey('full-map-search')), 'کار');
    await tester.pumpAndSettle();
    expect(find.text('1 کەس'), findsOneWidget);

    await tester.enterText(find.byKey(const ValueKey('full-map-search')), '');
    await tester.pumpAndSettle();
    expect(find.text('3 کەس'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('full-status-working')));
    await tester.pumpAndSettle();
    expect(find.text('1 کەس'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('battery note on location alerts', () {
    expect(batteryNote(null), '');
    expect(batteryNote(63), contains('63%'));
    expect(batteryNote(63), contains('شەحنی تەواو نەبووبوو'));
    expect(batteryNote(8), contains('🪫'));
    expect(batteryNote(40, last: true), contains('دوایین باتری 40%'));
  });

  test('times are shown on the 12-hour clock', () {
    expect(attTime(DateTime(2026, 11, 27, 14, 36)), '2:36 د.ن');
    expect(attTime(DateTime(2026, 11, 27, 5, 7)), '5:07 ب.ن');
    expect(attTime(DateTime(2026, 11, 27, 0, 15)), '12:15 ب.ن');
    expect(attTime(DateTime(2026, 11, 27, 12, 0)), '12:00 د.ن');
    expect(attPretty('13:00'), '1:00 د.ن');
  });
}
