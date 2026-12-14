// test/pro_map_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/team_areas.dart';
import 'package:kalar_waste_attendance/widgets/pro_map.dart';
import 'package:latlong2/latlong.dart';

const _teams = [AttTeam(key: 'street', name: 'سەر جادە'), AttTeam(key: 'market', name: 'ناوبازاڕ')];

// چوارگۆشەیەکی نزیکەی ١ کم × ١ کم لە کەلار
const _square = [LatLng(34.625, 45.315), LatLng(34.634, 45.315), LatLng(34.634, 45.326), LatLng(34.625, 45.326)];

void main() {
  test('point in area, area size, label point', () {
    expect(pointInArea(const LatLng(34.63, 45.32), _square), isTrue);
    expect(pointInArea(const LatLng(34.64, 45.32), _square), isFalse);
    expect(pointInArea(const LatLng(34.63, 45.32), _square.take(2).toList()), isFalse);
    final km2 = areaKm2(_square);
    expect(km2, closeTo(1.0 * 1.01, .05)); // ≈ 1.0 کم × 1.0 کم
    final c = areaLabelPoint(_square);
    expect(c.latitude, closeTo(34.6295, 1e-6));
    expect(c.longitude, closeTo(45.3205, 1e-6));
    expect(formatKm2(0.482), '٠٫٤٨٢ کم²');
    expect(formatKm2(12.34), '١٢٫٣ کم²');
  });

  testWidgets('full map: tap an area label to see its stats card, then show its workers', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.75;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: TrackingScreen(
        teams: _teams,
        isAdmin: true,
        overviewLoader: (team, date) async => team == 'street'
            ? [
                DutyOverview(
                    workerId: 1, name: 'ئەحمەد', team: team, startedAt: DateTime(2026, 11, 23, 5, 31), lastLat: 34.63, lastLng: 45.32),
                DutyOverview(workerId: 2, name: 'کاروان', team: team),
              ]
            : [DutyOverview(workerId: 3, name: 'سەلام', team: team)],
        areaLoader: (date) async => (
          [TeamArea('street', _square)],
          [const OutsideItem(workerId: 2, name: 'کاروان', team: 'street', outPoints: 1, totalPoints: 4, nowOutside: true)],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.byKey(const ValueKey('open-full-map')), 300,
        scrollable: find.byType(Scrollable).first);
    await tester.tap(find.byKey(const ValueKey('open-full-map')));
    await tester.pumpAndSettle();

    // ناوی ناوچەکە لەسەر نەخشە
    expect(find.byKey(const ValueKey('area-label-street')), findsOneWidget);
    expect(find.byKey(const ValueKey('map-zoom-in')), findsOneWidget);
    expect(find.text('3 کەس'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('area-label-street')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('area-sheet-street')), findsOneWidget);
    expect(find.text('ڕووبەر'), findsOneWidget);
    expect(find.text('لە کاردا'), findsOneWidget);
    expect(find.text('٢'), findsOneWidget, reason: '2 workers in the street team');
    expect(find.text('3 کەس'), findsNothing, reason: 'area card replaces the list');

    // مێنیو: «لابردنی هەڵبژاردن»
    await tester.tap(find.byKey(const ValueKey('map-menu')));
    await tester.pumpAndSettle();
    expect(find.text('لابردنی هەڵبژاردن'), findsOneWidget);
    expect(find.text('ناوچەی کاری تیمەکان'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('map-act-clear')));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('area-sheet-street')), findsNothing);
    expect(find.text('3 کەس'), findsOneWidget);

    // دووبارە هەڵبژاردن ← «کرێکارانی ئەم تیمە» تیمەکە دەپاڵێوێت
    await tester.tap(find.byKey(const ValueKey('area-label-street')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('area-sheet-team')));
    await tester.pumpAndSettle();
    expect(find.text('2 کەس'), findsOneWidget);

    // نەخشەی ڕووناک / تاریک
    expect(mapDarkMode.value, isTrue);
    await tester.tap(find.byKey(const ValueKey('map-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('map-act-dark')));
    await tester.pumpAndSettle();
    expect(mapDarkMode.value, isFalse);
    mapDarkMode.value = true;
    expect(tester.takeException(), isNull);
  });
}
