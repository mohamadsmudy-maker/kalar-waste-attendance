import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
// test/tracking_test.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

const _teams = [
  AttTeam(key: 'street', name: 'سەر جادە'),
  AttTeam(key: 'market', name: 'ناوبازاڕ'),
];

void main() {
  test('a supervisor in two teams appears only once', () {
    const a = DutyOverview(workerId: 7, name: 'دلێر', job: 'supervisor', team: 'supervisors', homeTeam: 'supervisors');
    const b = DutyOverview(workerId: 7, name: 'دلێر', job: 'supervisor', team: 'road', homeTeam: 'supervisors');
    const c = DutyOverview(workerId: 8, name: 'ئاراز', team: 'road', homeTeam: 'road');
    final (list, extra) = dedupeOverview([b, c, a]);
    expect(list.map((x) => x.workerId), [7, 8]);
    expect(list.first.team, 'supervisors');
    expect(extra, {7: ['road']});
  });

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
    await tester.ensureVisible(find.byKey(const ValueKey('full-status-working')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('full-status-working')));
    await tester.pumpAndSettle();
    expect(find.text('1 کەس'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('battery note on location alerts', () {
    expect(batteryNote(null), '');
    expect(batteryNote(63), contains('63%'));
    expect(batteryNote(63), contains('شەحنی تەواو نەبووبوو'));
    expect(batteryNote(8), contains('شەحنی خەریک بوو تەواو بێت'));
    expect(batteryNote(40, last: true), contains('دوایین باتری 40%'));
  });

  test('a gap that is over says from when to when, also for a silent phone', () {
    LocationGap g(String kind, {DateTime? to}) => LocationGap.fromMap({
          'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'kind': kind,
          'from_at': DateTime(2026, 12, 28, 7, 10).toUtc().toIso8601String(),
          'to_at': to?.toUtc().toIso8601String(), 'minutes': 40, 'battery': 63,
        });
    final back = DateTime(2026, 12, 28, 7, 50);
    expect(gapDetail(g('silent')), startsWith('40 خولەکە، دوایین '), reason: 'still silent');
    expect(gapDetail(g('silent', to: back)), startsWith('${attClock(DateTime(2026, 12, 28, 7, 10))} تا ${attClock(back)} (40 خولەک)'));
    expect(gapDetail(g('gps_off')), contains(' تا ئێستا (40 خولەک)'));
    expect(gapDetail(g('gps_off', to: back)), contains(' تا ${attClock(back)} (40 خولەک)'));
    expect([gapDetail(g('silent')), gapDetail(g('gps_off'))].map((t) => t.contains('دوایین باتری')), [true, false]);
  });

  test('times are shown on the 12-hour clock', () {
    expect(attTime(DateTime(2026, 11, 27, 14, 36)), '2:36 د.ن');
    expect(attTime(DateTime(2026, 11, 27, 5, 7)), '5:07 ب.ن');
    expect(attTime(DateTime(2026, 11, 27, 0, 15)), '12:15 ب.ن');
    expect(attTime(DateTime(2026, 11, 27, 12, 0)), '12:00 د.ن');
    expect(attPretty('13:00'), '1:00 د.ن');
  });

  testWidgets('route map renders for a few close points (no empty polyline crash)', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (c) async => '/tmp');
    final d = DateTime(2026, 12, 12);
    WorkerTrackScreen.debugLoader = (_, _) async => [
          // داتای ڕاستەقینەی ئەو ڕۆژەی نەخشەکەی بەتاڵ بوو (هەمووی لە ناو چەند مەترێکدا)
          TrackPoint(at: d.add(const Duration(hours: 12, minutes: 19, seconds: 10)), lat: 35.566499, lng: 45.393480, kind: 'start', accuracy: 20.9),
          TrackPoint(at: d.add(const Duration(hours: 14, minutes: 43, seconds: 34)), lat: 35.566542, lng: 45.393489, kind: 'start', accuracy: 12.8),
          TrackPoint(at: d.add(const Duration(hours: 15, minutes: 4, seconds: 38)), lat: 35.566539, lng: 45.393491, accuracy: 12.9),
          TrackPoint(at: d.add(const Duration(hours: 15, minutes: 4, seconds: 39)), lat: 35.566539, lng: 45.393491, accuracy: 12.9),
          TrackPoint(at: d.add(const Duration(hours: 15, minutes: 25, seconds: 8)), lat: 35.566538, lng: 45.393482, accuracy: 20),
          TrackPoint(at: d.add(const Duration(hours: 15, minutes: 43)), lat: 35.566537, lng: 45.393494, kind: 'check', accuracy: 13.8),
        ];
    addTearDown(() => WorkerTrackScreen.debugLoader = null);
    await t.pumpWidget(MaterialApp(home: WorkerTrackScreen(workerId: 1, name: 'تاقی', date: d)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 100));
    expect(t.takeException(), isNull);
    expect(find.byIcon(Icons.directions_walk_rounded), findsWidgets);
    // نەخشەکە دەبێت پانی هەبێت (پێشتر 0 بوو و بەتاڵ دەردەکەوت)؛ شاشەی پان: 1400 − پانێڵی 420
    expect(t.getSize(find.byType(FlutterMap)).width, 980);
  });

  testWidgets('phone: the big-map button fills the screen with the map, back returns to the list', (t) async {
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (c) async => '/tmp');
    final d = DateTime(2026, 12, 12);
    WorkerTrackScreen.debugLoader = (_, _) async => [
          TrackPoint(at: d.add(const Duration(hours: 12)), lat: 35.5665, lng: 45.3934, kind: 'start', accuracy: 10),
          TrackPoint(at: d.add(const Duration(hours: 12, minutes: 30)), lat: 35.5675, lng: 45.3944, accuracy: 10),
        ];
    addTearDown(() => WorkerTrackScreen.debugLoader = null);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.of(c).push(MaterialPageRoute<void>(
              builder: (_) => WorkerTrackScreen(workerId: 1, name: 'تاقی', date: d))),
          child: const Text('open'),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    final small = t.getSize(find.byType(FlutterMap)).height;
    expect(find.text('خێرایی:'), findsOneWidget);
    await t.tap(find.byKey(const Key('trail-full')));
    await t.pump();
    expect(t.getSize(find.byType(FlutterMap)).height, greaterThan(small + 200));
    expect(find.text('خێرایی:'), findsNothing, reason: 'list and summary are hidden');
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget, reason: 'playback stays');
    // گەڕانەوە: یەکەم جار تەنها نەخشە بچووک دەبێتەوە
    await t.binding.handlePopRoute();
    await t.pump();
    expect(find.byType(WorkerTrackScreen), findsOneWidget);
    expect(find.text('خێرایی:'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
