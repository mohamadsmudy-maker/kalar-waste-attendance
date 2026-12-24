import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/places/place_editor.dart';
import 'package:kalar_waste_attendance/screens/places/work_places_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/best_fix.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/place_geometry.dart';
import 'package:kalar_waste_attendance/services/street_coverage.dart';
import 'package:latlong2/latlong.dart';

// دوو کۆڵانی بەیەکگەیشتوو: یەکەم ڕۆژهەڵات، دووەم لە خاڵی هاوبەشەوە باکوور
const _corner = LatLng(34.6300, 45.3240);
const _east = Street('کۆڵانی یەکەم', [LatLng(34.6300, 45.3200), LatLng(34.6300, 45.3220), _corner], 1);
const _north = Street('کۆڵانی دووەم', [_corner, LatLng(34.6330, 45.3240)], 2);

Position _pos(double acc) => Position(
      latitude: 34.63,
      longitude: 45.32,
      timestamp: DateTime(2026, 12, 22),
      accuracy: acc,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

void main() {
  group('geometry', () {
    test('distance to a line, like the server', () {
      const path = [
        [LatLng(34.63, 45.32), LatLng(34.63, 45.33)],
      ];
      expect(distanceToPath(path, const LatLng(34.63045, 45.325)), closeTo(49.8, 1));
      expect(distanceToPath(path, const LatLng(34.63, 45.331)), closeTo(91.6, 1));
    });

    test('a line place: reach is the buffer, with GPS tolerance', () {
      const line = AttendancePoint(
          lat: 34.63, lng: 45.325, radius: 500, shape: PlaceShape.line, buffer: 30, path: [
        [LatLng(34.63, 45.32), LatLng(34.63, 45.33)],
      ]);
      expect(line.contains(34.6302, 45.327), isTrue); // ~22 م
      expect(line.contains(34.6308, 45.327, accuracy: 5), isFalse); // ~89 م
      expect(line.contains(34.6306, 45.327, accuracy: 40), isTrue);
      expect(AttendancePointService.outsideMessage(line, 34.6308, 45.327), contains('30 مەتری هێڵی'));
      expect(line.summary, startsWith('هێڵ '));
    });

    test('server rows parse back into lines', () {
      final p = AttendancePoint.fromMap({
        'worker_id': 7, 'lat': 34.63, 'lng': 45.32, 'radius': 200, 'label': 'x',
        'shape': 'line', 'buffer': 40,
        'path': [
          [
            [34.63, 45.32],
            [34.631, 45.321],
          ],
        ],
      });
      expect(p.isLine, isTrue);
      expect(p.buffer, 40);
      expect(AttendancePoint.encodePath(p.path), [
        [
          [34.63, 45.32],
          [34.631, 45.321],
        ],
      ]);
    });

    test('snapping follows the streets round the corner', () {
      final g = StreetGraph(const [_east, _north]);
      final a = g.snap(const LatLng(34.63005, 45.3205))!; // لە تەنیشت کۆڵانی یەکەم
      final b = g.snap(const LatLng(34.6320, 45.32405))!; // لە تەنیشت کۆڵانی دووەم
      expect(a.point.latitude, closeTo(34.63, 1e-5));
      final route = g.route(a, b)!;
      expect(route, contains(_corner));
      expect(pathLength([route]), closeTo(pathLength([[a.point, _corner]]) + pathLength([[_corner, b.point]]), 1));
      expect(g.snap(const LatLng(34.6310, 45.3200)), isNull, reason: '110 m from any street');
    });

    test('no route when the streets are not connected', () {
      const far = Street(null, [LatLng(34.6400, 45.3200), LatLng(34.6400, 45.3220)], 3);
      final g = StreetGraph(const [_east, far]);
      expect(g.route(g.snap(const LatLng(34.63, 45.321))!, g.snap(const LatLng(34.64, 45.321))!), isNull);
    });
  });

  group('best fix', () {
    test('keeps reading until the fix is good, and returns the best one', () async {
      final reads = [120.0, 60.0, 15.0, 5.0];
      var n = 0;
      final p = await bestFix((_) async => _pos(reads[n++]), timeout: const Duration(seconds: 1), pause: Duration.zero);
      expect(p.accuracy, 15);
      expect(n, 3);
    });

    test('a good first fix is used at once; later errors keep the best so far', () async {
      var n = 0;
      expect((await bestFix((_) async => _pos(8), timeout: const Duration(seconds: 1))).accuracy, 8);
      final p = await bestFix((_) async {
        if (n++ > 0) throw Exception('gps');
        return _pos(90);
      }, timeout: const Duration(seconds: 1), pause: Duration.zero);
      expect(p.accuracy, 90);
    });
  });

  testWidgets('editor: two taps draw a line along the street and save it', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    AttendancePoint? saved;
    List<int>? ids;
    AttendancePointService.debugSave = (w, p) async {
      ids = w;
      saved = p;
      return 'ok';
    };
    addTearDown(() => AttendancePointService.debugSave = null);

    await tester.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => PlaceEditorScreen(
                people: const [
                  PlacePerson(id: 4, name: 'ئاراز', job: 'worker', team: 'street'),
                  PlacePerson(id: 5, name: 'بەرزان', job: 'worker', team: 'street'),
                ],
                streetsLoader: () async => const [_east, _north],
              ),
            )),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // کرێکارانی سەر جادە: بنەڕەت هێڵ
    expect(find.byKey(const Key('place-buffer')), findsOneWidget);
    expect(find.text('2 کەس'), findsOneWidget);

    // نەخشەکە لەسەر ناوەندی کەلارە؛ دوو دەستلێدان
    await tester.tapAt(const Offset(150, 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tapAt(const Offset(300, 250));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('place-length')), findsOneWidget);
    expect(find.textContaining('1 بەش'), findsOneWidget);

    await tester.tap(find.byKey(const Key('point-save')));
    await tester.pumpAndSettle();
    expect(ids, [4, 5]);
    expect(saved!.isLine, isTrue);
    expect(saved!.path.single.length, greaterThanOrEqualTo(2));
    expect(saved!.buffer, 30);
    expect(tester.takeException(), isNull);
  });

  testWidgets('editor: undo removes the last step', (tester) async {
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: PlaceEditorScreen(
        people: const [PlacePerson(id: 4, name: 'ئاراز', job: 'worker', team: 'street')],
        streetsLoader: () async => const [],
      ),
    ));
    await tester.pump();
    await tester.tapAt(const Offset(150, 300));
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tapAt(const Offset(300, 250));
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.byKey(const Key('place-length')), findsOneWidget);
    await tester.tap(find.byKey(const Key('place-undo')));
    await tester.pump();
    expect(find.byKey(const Key('place-length')), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('places page: everyone is listed, filtered and multi-selected', (tester) async {
    FeatureService.current.value = const Features({});
    addTearDown(() => FeatureService.current.value = const Features());
    tester.view.physicalSize = const Size(412, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: WorkPlacesScreen(loader: () async => const WorkPlacesData(
          people: [
            AttWorker(id: 1, team: 'street', name: 'کرێکاری یەک'),
            AttWorker(id: 2, team: 'supervisors', name: 'چاودێری یەک', job: 'supervisor'),
          ],
          places: [AttendancePoint(workerId: 2, lat: 34.63, lng: 45.32, radius: 150)],
          teams: [AttTeam(key: 'supervisors', name: 'چاودێران'), AttTeam(key: 'street', name: 'سەر جادە')],
        ))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('شوێنیان دانراوە'), findsOneWidget);
    expect(find.textContaining('کوژاوەیە'), findsOneWidget);
    // تەنها دانەنراوەکان
    await tester.tap(find.text('دانەنراوە'));
    await tester.pump();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -600));
    await tester.pump();
    expect(find.byKey(const ValueKey('place-row-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('place-row-2')), findsNothing);
    await tester.longPress(find.byKey(const ValueKey('place-row-1')));
    await tester.pump();
    expect(find.text('1 هەڵبژێردراو'), findsOneWidget);
    expect(find.text('دانانی شوێن بۆ 1 کەس'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('places page on a computer: tapping a person edits in the same page', (tester) async {
    FeatureService.current.value = const Features({});
    addTearDown(() => FeatureService.current.value = const Features());
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: WorkPlacesScreen(loader: () async => const WorkPlacesData(
          people: [AttWorker(id: 1, team: '', name: 'کرێکاری یەک'), AttWorker(id: 2, team: '', name: 'کرێکاری دوو')],
          places: [],
        ))));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    final route = ModalRoute.of(tester.element(find.byType(WorkPlacesScreen)));
    await tester.tap(find.byKey(const ValueKey('place-row-1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlaceEditorScreen), findsOneWidget);
    expect(find.byKey(const ValueKey('place-row-2')), findsOneWidget, reason: 'the list stays beside the editor');
    expect(route?.isCurrent, isTrue, reason: 'no new page was opened');
    // کەسێکی تر ← ڕاستەوخۆ دەستکاری ئەو
    await tester.tap(find.byKey(const ValueKey('place-row-2')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('edit-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
