// test/team_area_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/team_area_screen.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/team_areas.dart';
import 'package:latlong2/latlong.dart';

const _teams = [AttTeam(key: 'street', name: 'سەر جادە'), AttTeam(key: 'market', name: 'ناوبازاڕ')];

void main() {
  test('area and outside rows parse from the database', () {
    final a = TeamArea.fromMap({
      'team': 'street',
      'points': [
        [34.62, 45.31],
        [34.63, 45.32],
        [34.61, 45.33],
        ['bad'],
      ],
      'updated_by': 'سەرپەرشتیار',
    });
    expect(a.points, [const LatLng(34.62, 45.31), const LatLng(34.63, 45.32), const LatLng(34.61, 45.33)]);
    final o = OutsideItem.fromMap({
      'worker_id': 4,
      'name': 'ئەحمەد',
      'team': 'street',
      'out_points': 3,
      'total_points': 12,
      'first_out': '2026-12-08T06:10:00Z',
      'now_outside': true,
    });
    expect(o.percent, 25);
    expect(o.nowOutside, isTrue);
    expect(o.lastOut, isNull);
  });

  testWidgets('pick a team, see its saved area, delete it; other team starts empty', (tester) async {
    final saved = <(String, int)>[];
    await tester.pumpWidget(
      MaterialApp(
        home: TeamAreaScreen(
          teams: _teams,
          showMap: false,
          loader: () async => [
            TeamArea('street', const [
              LatLng(34.62, 45.31),
              LatLng(34.63, 45.32),
              LatLng(34.61, 45.33),
            ], updatedBy: 'سەرپەرشتیار'),
          ],
          saver: (team, points) async {
            saved.add((team, points.length));
            return 'ok';
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('ناوچەی کاری تیمەکان'), findsOneWidget);
    expect(find.textContaining('3 خاڵ'), findsOneWidget);
    expect(find.textContaining('دانرا لەلایەن سەرپەرشتیار'), findsOneWidget);

    // undo makes it unsaved; fewer than 3 points cannot be saved
    await tester.tap(find.byTooltip('لابردنی دوایین خاڵ'));
    await tester.pump();
    expect(find.textContaining('لانیکەم 3 خاڵ پێویستە'), findsOneWidget);
    final save = tester.widget<FilledButton>(find.byWidgetPredicate((w) => w is FilledButton));
    expect(save.onPressed, isNull);

    // switching team asks before discarding
    await tester.tap(find.text('ناوبازاڕ'));
    await tester.pumpAndSettle();
    expect(find.text('گۆڕانکارییەکان پاشەکەوت نەکراون'), findsOneWidget);
    await tester.tap(find.text('ڕۆیشتن بەبێ پاشەکەوت'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لەسەر نەخشەکە کلیک بکە'), findsOneWidget);
    expect(find.byTooltip('سڕینەوەی ناوچەکە'), findsNothing);

    // back to street: saved area again, delete it
    await tester.tap(find.text('سەر جادە'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('سڕینەوەی ناوچەکە'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('سڕینەوە'));
    await tester.pumpAndSettle();
    expect(saved, [('street', 0)]);
    expect(find.text('ناوچەکە سڕایەوە'), findsOneWidget);
    expect(find.byTooltip('سڕینەوەی ناوچەکە'), findsNothing);
  });

  testWidgets('tracking screen lists workers outside their area (admin only button)', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: TrackingScreen(
          teams: _teams,
          isAdmin: true,
          overviewLoader: (team, date) async => const [],
          areaLoader: (date) async => (
            <TeamArea>[],
            [
              OutsideItem(
                workerId: 1,
                name: 'ئەحمەد',
                team: 'street',
                outPoints: 2,
                totalPoints: 8,
                firstOut: DateTime(2026, 12, 8, 7, 0),
                nowOutside: true,
              ),
              OutsideItem(workerId: 2, name: 'سەلام', team: 'market', outPoints: 1, totalPoints: 10),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('ناوچەی کاری تیمەکان'), findsOneWidget);
    // لەسەر شاشەکە تەنها یەک کۆماند؛ ناوەکان لە پەیجەکەدان
    expect(find.text('ئەحمەد'), findsNothing);
    expect(find.descendant(of: find.byKey(const Key('open-alerts')), matching: find.text('2')), findsOneWidget);
    await tester.tap(find.byKey(const Key('open-alerts')));
    await tester.pumpAndSettle();
    expect(find.text('دەرەوەی ناوچەی کار'), findsOneWidget, reason: 'the kind is explained once');
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.textContaining('ئێستا لە دەرەوەیە'), findsOneWidget);
    expect(find.textContaining('25٪'), findsOneWidget);
    expect(find.text('سەلام'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.dragUntilVisible(
        find.byKey(const ValueKey('team-market')), find.byKey(const ValueKey('team-bar')), const Offset(150, 0));
    await tester.tap(find.byKey(const ValueKey('team-market')));
    await tester.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('open-alerts')), matching: find.text('1')), findsOneWidget,
        reason: 'filtered by team');
  });

  testWidgets('supervisors do not get the area editor', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: TrackingScreen(teams: _teams, overviewLoader: (team, date) async => const []),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byTooltip('ناوچەی کاری تیمەکان'), findsNothing);
  });
}
