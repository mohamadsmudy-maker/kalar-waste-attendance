// test/full_map_side_test.dart
//
// 🖥️ نەخشەی تەواو لە شاشەی پان: لیستی ناوەکان لە لای ڕاستە؛ کرتە لە ناوێک هەڵیدەبژێرێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  Future<void> open(WidgetTester t, Size size) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      locale: const Locale('ar'),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: TrackingScreen(
          teams: const [AttTeam(key: 'street', name: 'سەر جادە')],
          overviewLoader: (team, date) async => [
            DutyOverview(workerId: 1, name: 'ئەحمەد', team: 'street', startedAt: DateTime(2026), points: 1,
                lastAt: DateTime(2026), lastLat: 34.63, lastLng: 45.32),
            const DutyOverview(workerId: 2, name: 'کاروان', team: 'street', points: 0),
          ],
        ),
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    await t.ensureVisible(find.byKey(const ValueKey('open-full-map')));
    await t.tap(find.byKey(const ValueKey('open-full-map')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
  }

  testWidgets('wide screen: names are listed on the right and a tap picks one', (t) async {
    await open(t, const Size(1600, 900));
    final side = find.byKey(const ValueKey('full-map-side'));
    expect(side, findsOneWidget);
    expect(t.getRect(side).center.dx, greaterThan(800), reason: 'on the right');
    expect(find.byType(DraggableScrollableSheet), findsNothing);
    await t.tap(find.byKey(const ValueKey('side-1')));
    await t.pump(const Duration(milliseconds: 300));
    final row = t.widget<Material>(
        find.ancestor(of: find.byKey(const ValueKey('side-1')), matching: find.byType(Material)).first);
    expect(row.color, isNot(Colors.transparent));
    expect(t.takeException(), isNull);
  });

  testWidgets('phone: the list stays at the bottom', (t) async {
    await open(t, const Size(412, 900));
    expect(find.byKey(const ValueKey('full-map-side')), findsNothing);
    expect(find.byType(DraggableScrollableSheet), findsOneWidget);
  });
}
