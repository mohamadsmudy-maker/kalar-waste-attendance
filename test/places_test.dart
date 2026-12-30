import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/places/place_editor.dart';
import 'package:kalar_waste_attendance/screens/places/place_layers.dart';
import 'package:kalar_waste_attendance/screens/places/places_screen.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/best_fix.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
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
      expect(AttendancePointService.outsideMessage(line, 34.6308, 45.327), contains('30 مەتری هێڵەکەوە'));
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
    PlaceKind? kind;
    AttendancePointService.debugSave = (k, who, p) async {
      kind = k;
      ids = [for (final t in who) t.id];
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
                kind: PlaceKind.work,
                who: const [
                  PlaceTarget(id: 4, name: 'ئاراز', job: 'worker', team: 'street'),
                  PlaceTarget(id: 5, name: 'بەرزان', job: 'worker', team: 'street'),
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
    expect(kind, PlaceKind.work);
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
        kind: PlaceKind.work,
        who: const [PlaceTarget(id: 4, name: 'ئاراز', job: 'worker', team: 'street')],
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

  // ── پەڕەی «شوێنی ناردن و کار» ──
  // بازاڕ: چاودێرێک و دوو کەس لە بەیانیان، و یەکێکیان لە ئێوارانیش؛ سەر جادە: کرێکارێک، بێ چاودێر
  const people = [
    AttWorker(id: 1, team: 'market', name: 'کرێکاری یەک', shifts: [AttShiftSalary('morning', 0)]),
    AttWorker(id: 2, team: 'supervisors', name: 'ئاراز', job: 'supervisor', shifts: [AttShiftSalary('morning', 0)]),
    AttWorker(id: 3, team: 'supervisors', name: 'سەردار', job: 'supervisor'),
    AttWorker(
        id: 4,
        team: 'market',
        name: 'شۆفێری یەک',
        job: 'driver',
        shifts: [AttShiftSalary('morning', 0), AttShiftSalary('evening', 0)]),
    AttWorker(id: 5, team: 'street', name: 'کرێکاری جادە', shifts: [AttShiftSalary('morning', 0)]),
    AttWorker(id: 6, team: 'market', name: 'ستافی ئیدارە', job: 'staff', shifts: [AttShiftSalary('morning', 0)]),
  ];
  const market = AttendancePoint(team: 'market', shift: 'morning', name: 'ناوبازاڕ • بەیانیان', lat: 34.63, lng: 45.32, radius: 300, label: 'گەراج');
  PlacesData data(
          {List<AttendancePoint> send = const [market],
          List<AttendancePoint> work = const [],
          List<AttendancePoint> end = const []}) =>
      PlacesData(
        people: people,
        send: send,
        end: end,
        work: work,
        teams: const [
          AttTeam(key: 'supervisors', name: 'چاودێران'),
          AttTeam(key: 'market', name: 'ناوبازاڕ'),
          AttTeam(key: 'street', name: 'سەر جادە'),
        ],
        shifts: const [AttShift(key: 'morning', name: 'بەیانیان'), AttShift(key: 'evening', name: 'ئێواران')],
        supervises: const {2: ['market'], 3: []},
      );

  Finder row(Object key) => find.byKey(ValueKey('place-row-$key'));
  Finder inRow(Object key, String text) => find.descendant(of: row(key), matching: find.textContaining(text));

  Future<void> openPage(WidgetTester t, PlacesData Function() load, {Size size = const Size(430, 1800)}) async {
    FeatureService.current.value = const Features({});
    addTearDown(() => FeatureService.current.value = const Features());
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: PlacesScreen(loader: () async => load())));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }

  testWidgets('sending: one place per team and shift, for the supervisor and all his people', (t) async {
    await openPage(t, data);
    // تیمەکان؛ شەفتێک کە کەسی تێدا نییە (سەر جادە • ئێواران) و تیمی چاودێران نین
    expect(row('market/morning'), findsOneWidget);
    expect(row('market/evening'), findsOneWidget);
    expect(row('street/morning'), findsOneWidget);
    expect(row('street/evening'), findsNothing);
    expect(row('supervisors/morning'), findsNothing);
    // ستاف ئامادەبوون نانێرێت، بۆیە ناژمێردرێت
    expect(inRow('market/morning', 'گەراج • چاودێر: ئاراز • 2 کەس'), findsOneWidget);
    expect(inRow('market/morning', '300 مەتر'), findsOneWidget);
    expect(inRow('market/evening', 'چاودێری نییە • 1 کەس'), findsOneWidget);
    expect(find.text('دیاری بکە'), findsNWidgets(2));
    expect(find.text('1 لە 3 تیم شوێنیان بۆ دانراوە'), findsOneWidget);
    // کەسەکان یەک بە یەک لیست ناکرێن؛ تەنها ئەوانەی شوێنی تایبەتیان هەیە
    expect(row(1), findsNothing);
    expect(find.text('شوێنی تایبەت'), findsNothing);
    expect(find.byKey(const Key('places-enforce')), findsOneWidget);
    expect(find.textContaining('کوژاوەیە'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sending: a person who sends from elsewhere is found by name; staff never send', (t) async {
    const own = AttendancePoint(workerId: 4, name: 'شۆفێری یەک', job: 'driver', team: 'market', lat: 34.64, lng: 45.33, radius: 100);
    await openPage(t, () => data(send: const [market, own]));
    expect(find.text('شوێنی تایبەت'), findsOneWidget);
    expect(inRow(4, '100 مەتر'), findsOneWidget);
    await t.enterText(find.byKey(const Key('places-search')), 'یەک');
    await t.pump();
    expect(inRow(1, 'هی تیمەکەی'), findsOneWidget, reason: 'he uses the place of his team');
    expect(row(4), findsOneWidget);
    expect(row(5), findsNothing);
    await t.enterText(find.byKey(const Key('places-search')), 'ستافی');
    await t.pump();
    expect(find.text('هیچ تیم یان کەسێک نەدۆزرایەوە'), findsOneWidget);
    // بە ناوی چاودێرەکە تیمەکەشی دەدۆزرێتەوە
    await t.enterText(find.byKey(const Key('places-search')), 'ئاراز');
    await t.pump();
    expect(row('market/morning'), findsOneWidget);
    expect(row(2), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('sending: two teams that meet at the same place are placed together', (t) async {
    final saved = <(PlaceKind, List<String>, int)>[];
    AttendancePointService.debugSave = (k, who, p) async {
      saved.add((k, [for (final x in who) x.key], p.radius));
      return 'ok';
    };
    addTearDown(() => AttendancePointService.debugSave = null);
    await openPage(t, () => data(send: const []), size: const Size(430, 900));
    await t.longPress(row('market/morning'));
    await t.pump();
    await t.tap(row('market/evening'));
    await t.pump();
    expect(find.text('2 هەڵبژێردراو'), findsOneWidget);
    expect(find.text('دانانی شوێن بۆ 2 تیم'), findsOneWidget);
    await t.tap(find.byKey(const Key('places-assign')));
    await t.pumpAndSettle();
    expect(find.byType(PlaceEditorScreen), findsOneWidget);
    await t.tapAt(const Offset(200, 350));
    await t.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('چاودێر و هەموو کارمەندەکانی تیمەکان'), findsOneWidget);
    await t.tap(find.byKey(const Key('point-save')));
    await t.pumpAndSettle();
    expect(saved.single.$1, PlaceKind.send);
    expect(saved.single.$2, ['market/morning', 'market/evening']);
    expect(find.byType(PlaceEditorScreen), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('sending: removing a place says what happens next', (t) async {
    final cleared = <List<String>>[];
    AttendancePointService.debugClear = (k, who) async {
      expect(k, PlaceKind.send);
      cleared.add([for (final x in who) x.key]);
      return 'ok';
    };
    addTearDown(() => AttendancePointService.debugClear = null);
    await openPage(t, data);
    await t.tap(find.byKey(const Key('places-select')));
    await t.pump();
    await t.tap(find.byKey(const Key('places-all')));
    await t.pump();
    expect(find.text('3 هەڵبژێردراو'), findsOneWidget);
    await t.tap(find.byKey(const Key('places-remove')));
    await t.pumpAndSettle();
    expect(find.textContaining('شوێنی ناردنی ناوبازاڕ • بەیانیان لادەبرێت'), findsOneWidget);
    await t.tap(find.text('لابردن'));
    await t.pumpAndSettle();
    expect(cleared, [
      ['market/morning'],
    ]);
  });

  testWidgets('turning the limit on names the teams that still have no place', (t) async {
    await openPage(t, data);
    await t.tap(find.byKey(const Key('places-enforce')));
    await t.pumpAndSettle();
    expect(find.textContaining('ناوبازاڕ • ئێواران، سەر جادە • بەیانیان'), findsOneWidget);
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(FeatureService.current.value.attendancePoint, isFalse);
  });

  testWidgets('end of work: automatic unless a place is set for the person', (t) async {
    await openPage(
        t, () => data(end: const [AttendancePoint(workerId: 1, lat: 34.63, lng: 45.32, radius: 100, label: 'گەراج')]));
    await t.tap(find.text('کۆتایی کار'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('places-enforce')), findsNothing);
    expect(find.byKey(const Key('places-team-areas')), findsNothing, reason: 'team areas belong to the work tab');
    expect(find.textContaining('سیستەم خۆی'), findsWidgets);
    expect(inRow(1, '100 مەتر'), findsOneWidget);
    expect(inRow(5, 'خۆکار'), findsOneWidget, reason: 'no end place: the system ends the work');
    await t.tap(row(5));
    await t.pumpAndSettle();
    expect(find.textContaining('شوێنی کۆتایی کار'), findsWidgets, reason: 'the editor opens for an end place');
    expect(t.takeException(), isNull);
  });

  testWidgets('work: everyone is listed with his own place, filtered and multi-selected', (t) async {
    await openPage(
        t, () => data(work: const [AttendancePoint(workerId: 2, lat: 34.63, lng: 45.32, radius: 150, label: 'بازاڕی سەرەکی')]));
    await t.tap(find.text('شوێنی کار'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.byKey(const Key('places-enforce')), findsNothing, reason: 'the work place limits nothing');
    expect(find.byKey(const Key('places-team-areas')), findsOneWidget);
    expect(find.text('شوێنیان دانراوە'), findsOneWidget);
    // چاودێرەکان سەرەتا، بە تیمەکانیانەوە
    expect(inRow(2, 'تیمی ناوبازاڕ • بەیانیان • بازاڕی سەرەکی'), findsOneWidget);
    expect(inRow(3, 'هیچ تیمێکی بۆ دیاری نەکراوە'), findsOneWidget);
    expect(t.getTopLeft(row(3)).dy, lessThan(t.getTopLeft(row(1)).dy));
    // تەنها دانەنراوەکان
    await t.tap(find.text('دانەنراوە'));
    await t.pump();
    expect(row(1), findsOneWidget);
    expect(row(2), findsNothing);
    expect(find.text('5 کەس'), findsOneWidget);
    // + «چاودێر»: تەنها سەردار
    await t.ensureVisible(find.byKey(const Key('places-f-supervisor')));
    await t.pump();
    await t.tap(find.byKey(const Key('places-f-supervisor')));
    await t.pump();
    expect(row(3), findsOneWidget);
    expect(row(1), findsNothing);
    await t.tap(find.byKey(const Key('places-clear')));
    await t.pump();
    await t.longPress(row(1));
    await t.pump();
    expect(find.text('1 هەڵبژێردراو'), findsOneWidget);
    expect(find.text('دانانی شوێن بۆ 1 کەس'), findsOneWidget);
    // گۆڕینی تاب: هەڵبژاردنەکە نامێنێت
    await t.tap(find.text('ئامادەبوون'));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('هەڵبژێردراو'), findsNothing);
    expect(row('market/morning'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('places page on a computer: a team or a person is edited in the same page', (tester) async {
    await openPage(tester, data, size: const Size(1600, 1000));
    final route = ModalRoute.of(tester.element(find.byType(PlacesScreen)));
    await tester.tap(row('street/morning'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('edit-street/morning')), findsOneWidget);
    expect(row('market/morning'), findsOneWidget, reason: 'the list stays beside the editor');
    expect(route?.isCurrent, isTrue, reason: 'no new page was opened');
    // تابی تر: دەستکارییەکە دادەخرێت، نەک شوێنی کار وەک شوێنی ناردن پاشەکەوت بکرێت
    await tester.tap(find.text('شوێنی کار'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byType(PlaceEditorScreen), findsNothing);
    await tester.tap(row(1));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<PlaceEditorScreen>(find.byKey(const ValueKey('edit-1'))).kind, PlaceKind.work);
    // کەسێکی تر ← ڕاستەوخۆ دەستکاری ئەو
    await tester.tap(row(4));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('edit-4')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('worker map: at the sending place is not «outside the work place»', (t) async {
    NeighborhoodService.debugData = const [];
    addTearDown(() => NeighborhoodService.debugData = null);
    t.view.physicalSize = const Size(412, 4000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const garage = LatLng(34.63, 45.32), bazaar = LatLng(34.65, 45.35);
    DutyOverview at(int id, String name, LatLng p, {String team = 'market'}) => DutyOverview(
        workerId: id, name: name, team: team, startedAt: DateTime(2026), points: 1, lastAt: DateTime(2026),
        lastLat: p.latitude, lastLng: p.longitude, lastAcc: 5);
    AttendancePoint work(int id) => AttendancePoint(workerId: id, team: 'market', lat: bazaar.latitude, lng: bazaar.longitude, radius: 200);
    await t.pumpWidget(MaterialApp(
      home: TrackingScreen(
        teams: const [AttTeam(key: 'market', name: 'ناوبازاڕ'), AttTeam(key: 'street', name: 'سەر جادە')],
        overviewLoader: (_, _) async => [
          at(1, 'ئەحمەد', bazaar),
          at(2, 'کەریم', garage),
          at(3, 'حەمە', const LatLng(34.70, 45.32)),
          at(5, 'هێمن', garage, team: 'street'), // تیمەکەی شوێنی ناردنی نییە
        ],
        placeLoader: () async => (
          [work(1), work(2), work(3)],
          [
            AttendancePoint(team: 'market', shift: 'morning', name: 'ناوبازاڕ • بەیانیان', lat: garage.latitude, lng: garage.longitude, radius: 100),
          ],
        ),
      ),
    ));
    await t.pump();
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('لە شوێنی کارە'), findsOneWidget);
    expect(find.text('لە شوێنی ناردنی ئامادەبوونە'), findsOneWidget, reason: 'he has just sent and is not away from work');
    expect(find.textContaining('دەرەوەی شوێنی کار • '), findsOneWidget);
    expect(find.text('ناردن: ناوبازاڕ • بەیانیان'), findsOneWidget, reason: 'the sending place is on the map');
    expect(t.takeException(), isNull);
  });

  test('the same place of several people is drawn once', () {
    AttendancePoint p(int id, String name, {String label = '', double lat = 34.63}) =>
        AttendancePoint(workerId: id, name: name, label: label, lat: lat, lng: 45.32, radius: 100);
    final m = mergePlaces([p(1, 'ئاراز'), p(2, 'سەردار'), p(3, 'هێمن', lat: 34.64)]);
    expect([for (final x in m) placesTitle(x)], ['ئاراز +1', 'هێمن']);
    expect(placesTitle([p(1, 'ئاراز', label: 'بازاڕ'), p(2, 'سەردار', label: 'بازاڕ')]), 'بازاڕ (2)');
  });
}
