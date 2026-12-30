// test/map_accuracy_test.dart
//
// 🎯 وردی نەخشە: نووکی نیشانە لەسەر خودی شوێنەکەیە، شوێنی ناڕوون وەک ورد دەرناکەوێت،
// و مۆبایلێک کە تەنها «شوێنی نزیکەیی» دەدات داوای «ورد»ی لێ دەکرێت.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/attendance_points_screen.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
import 'package:kalar_waste_attendance/services/precise_location.dart';
import 'package:kalar_waste_attendance/widgets/map_pin.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _at = LatLng(34.63, 45.32);

/// نووکی نیشانەکە چەند پیکسڵ لە شوێنە ڕاستەقینەکەوە دوورە
Offset _tipError(WidgetTester t, Finder icon, LatLng at) {
  final camera = MapCamera.of(t.element(find.byType(MarkerLayer).first));
  final point = t.getTopLeft(find.byType(FlutterMap).first) + camera.latLngToScreenOffset(at);
  final r = t.getRect(icon);
  return Offset(r.center.dx, r.top + r.height * pinTip) - point;
}

Position _pos(double lat, double lng, {double accuracy = 5}) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: DateTime.now(),
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

void main() {
  setUp(() {
    NeighborhoodService.debugData = const [];
    PreciseLocation.resetForTest();
  });
  tearDown(() {
    NeighborhoodService.debugData = null;
    PreciseLocation.resetForTest();
    mapStyle.value = MapStyle.dark;
  });

  group('live map', () {
    Future<void> open(WidgetTester t, List<DutyOverview> people, {double textScale = 1}) async {
      await t.pumpWidget(MaterialApp(
        builder: (c, child) =>
            MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(textScale)), child: child!),
        home: TrackingScreen(
          teams: const [AttTeam(key: 'street', name: 'سەر جادە')],
          overviewLoader: (team, date) async => people,
        ),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
    }

    DutyOverview person(int id, {double? acc, LatLng at = _at}) => DutyOverview(
        workerId: id, name: 'ئەحمەد', team: 'street', startedAt: DateTime(2026), points: 1, lastAt: DateTime(2026),
        lastLat: at.latitude, lastLng: at.longitude, lastAcc: acc);

    for (final scale in [1.0, 2.0]) {
      testWidgets('the tip of the pin is on the person (text ×$scale)', (t) async {
        t.view.physicalSize = const Size(800, 2400); // با نەخشەکە لەسەر شاشە بێت، تەنانەت بە دەقی گەورە
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await open(t, [person(1)], textScale: scale);
        final icon = find.descendant(of: find.byType(MarkerLayer), matching: find.byIcon(Icons.location_on_rounded));
        final e = _tipError(t, icon, _at);
        expect(e.distance, lessThan(.6), reason: 'it used to point 18 px (70 m) too far south');
        expect(t.takeException(), isNull);
      });
    }

    testWidgets('a vague position looks vague: circle in metres, ± on the pin', (t) async {
      await open(t, [person(1, acc: 100)]);
      final circles = t.widgetList<CircleLayer>(find.byType(CircleLayer)).expand((l) => l.circles).toList();
      expect(circles.single.radius, 100);
      expect(circles.single.useRadiusInMeter, isTrue);
      expect(circles.single.point, _at);
      expect(find.descendant(of: find.byType(MarkerLayer), matching: find.text(' ±100 م')), findsOneWidget);
    });

    testWidgets('an exact position has a small circle and no number; unknown has none', (t) async {
      await open(t, [person(1, acc: 9), person(2, at: const LatLng(34.64, 45.33))]);
      final circles = t.widgetList<CircleLayer>(find.byType(CircleLayer)).expand((l) => l.circles).toList();
      expect(circles.map((c) => c.radius), [9]);
      expect(find.descendant(of: find.byType(MarkerLayer), matching: find.textContaining('±')), findsNothing);
    });

    testWidgets('the person card says how exact it is', (t) async {
      t.view.physicalSize = const Size(412, 3000);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await open(t, [person(1, acc: 1900)]);
      expect(find.text('وردی ±1.9 کم'), findsOneWidget);
    });

    test('the server sends the accuracy; an older server does not', () {
      expect(DutyOverview.fromMap(const {'worker_id': 1, 'last_acc': 12.5}).lastAcc, 12.5);
      expect(DutyOverview.fromMap(const {'worker_id': 1}).lastAcc, isNull);
    });
  });

  group('map pictures that do not load', () {
    testWidgets('one lost picture is not «no internet»; the warning goes when the line is back', (t) async {
      final tiles = MapTileHealth();
      final now = DateTime.now();
      tiles.tileFailed(now);
      tiles.tileFailed(now);
      expect(tiles.failing.value, isFalse);
      tiles.tileFailed(now);
      expect(tiles.failing.value, isTrue);

      tiles.tileLoaded(now.subtract(const Duration(seconds: 1))); // پێش هەڵەکە بار بووە: بەڵگە نییە
      await t.pump();
      expect(tiles.failing.value, isTrue);
      tiles.tileLoaded(now.add(const Duration(seconds: 1)));
      await t.pump();
      expect(tiles.failing.value, isFalse);

      tiles.tileFailed(now.add(const Duration(seconds: 2)));
      expect(tiles.failing.value, isFalse, reason: 'counts from the start again');
    });

    testWidgets('the live map: map kind button and warning are not hidden under «full map»', (t) async {
      t.view.physicalSize = const Size(412, 1500);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      addTearDown(() => mapTiles.failing.value = false);
      await t.pumpWidget(MaterialApp(
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: TrackingScreen(
            teams: const [AttTeam(key: 'street', name: 'سەر جادە')],
            overviewLoader: (team, date) async => [
              DutyOverview(workerId: 1, name: 'ئەحمەد', team: 'street', startedAt: DateTime(2026), points: 1,
                  lastAt: DateTime(2026), lastLat: _at.latitude, lastLng: _at.longitude),
            ],
          ),
        ),
      ));
      await t.pump();
      await t.pump(const Duration(milliseconds: 300));
      final full = t.getRect(find.byKey(const ValueKey('open-full-map')));
      for (final failing in [false, true]) {
        mapTiles.failing.value = failing;
        await t.pump();
        final style = find.byKey(const ValueKey('map-style'));
        expect(t.getRect(style).overlaps(full), isFalse, reason: 'failing: $failing');
        expect(style.hitTestable(), findsOneWidget);
      }
      expect(t.getRect(find.textContaining('وێنەی نەخشەکە بار نابێت')).overlaps(full), isFalse);

      await t.ensureVisible(find.byKey(const ValueKey('open-full-map')));
      await t.tap(find.byKey(const ValueKey('open-full-map')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 600));
      mapTiles.failing.value = true;
      await t.pump();
      expect(find.textContaining('وێنەی نەخشەکە بار نابێت').hitTestable(), findsOneWidget,
          reason: 'it used to be behind the search box');
    });
  });

  testWidgets('every pin size points exactly at its place', (t) async {
    for (final (size, label) in [(22.0, true), (34.0, false), (40.0, true), (42.0, false), (44.0, false), (48.0, false)]) {
      await t.pumpWidget(MaterialApp(
        home: FlutterMap(
          key: ValueKey(size),
          options: const MapOptions(initialCenter: _at, initialZoom: 17),
          children: [
            MarkerLayer(markers: [pinMarker(_at, color: Colors.red, size: size, label: label ? const Text('ناو') : null)]),
          ],
        ),
      ));
      await t.pump();
      expect(_tipError(t, find.byIcon(Icons.location_on_rounded), _at).distance, lessThan(.6), reason: 'size $size');
    }
  });

  testWidgets('satellite photos are fetched sharp on a phone; street maps never cost OSM more', (t) async {
    addTearDown(t.view.reset);
    Future<RetinaMode> mode(MapStyle s, double dpr) async {
      t.view.devicePixelRatio = dpr;
      mapStyle.value = s;
      await t.pumpWidget(MaterialApp(
        home: FlutterMap(
          key: ValueKey('$s$dpr'),
          options: const MapOptions(initialCenter: _at),
          children: [osmTiles()],
        ),
      ));
      await t.pump();
      return t.widget<TileLayer>(find.byType(TileLayer)).resolvedRetinaMode;
    }

    expect(await mode(MapStyle.satellite, 3), RetinaMode.simulation);
    expect(t.widget<TileLayer>(find.byType(TileLayer)).maxNativeZoom + 1, 18, reason: 'still never asks for zoom 19');
    expect(await mode(MapStyle.satellite, 1), RetinaMode.disabled);
    expect(await mode(MapStyle.dark, 3), RetinaMode.disabled);
    expect(await mode(MapStyle.normal, 3), RetinaMode.disabled);
  });

  group('approximate location', () {
    late int asked;
    var status = LocationAccuracyStatus.reduced;

    setUp(() {
      asked = 0;
      status = LocationAccuracyStatus.reduced;
      PreciseLocation.debugStatus = () async => status;
      PreciseLocation.debugRequest = () async => asked++;
    });

    test('asks once, not twice in a row', () async {
      expect(await PreciseLocation.ensure(), isFalse);
      expect(await PreciseLocation.ensure(), isFalse);
      expect(asked, 1);
    });

    test('a phone that gives the exact place is never asked', () async {
      status = LocationAccuracyStatus.precise;
      expect(await PreciseLocation.ensure(), isTrue);
      expect(asked, 0);
    });

    test('the button opens the settings only when the phone no longer shows its own question', () async {
      var settings = 0;
      PreciseLocation.debugOpenSettings = () async => settings++;
      expect(await PreciseLocation.fix(), isFalse);
      expect((asked, settings), (1, 1), reason: 'answered at once: no question was shown');

      PreciseLocation.debugRequest = () async {
        asked++;
        status = LocationAccuracyStatus.precise; // «Change to precise»
      };
      expect(await PreciseLocation.fix(), isTrue);
      expect((asked, settings), (2, 1));
    });

    test('unknown status never accuses the phone', () async {
      PreciseLocation.debugStatus = () async => throw UnsupportedError('old phone');
      expect(await PreciseLocation.isApproximate(), isFalse);
    });

    testWidgets('outside the sending place: asks for the exact place instead of a wrong distance', (t) async {
      addTearDown(() => AttendancePointService.debugMine = null);
      AttendancePointService.debugMine = () async => const SendPlaces(rows: [
            (shift: 'morning', team: null, places: [AttendancePoint(lat: 34.63, lng: 45.32, radius: 100)]),
          ]);
      late BuildContext ctx;
      await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
        ctx = c;
        return const Scaffold();
      })));
      final f = ensureInsideAttendancePoint(ctx, _pos(34.645, 45.32, accuracy: 2000), shift: 'morning');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('precise-needed')), findsOneWidget);
      expect(find.byKey(const Key('point-blocked')), findsNothing);
      await t.tap(find.byKey(const Key('precise-fix')));
      await t.pumpAndSettle();
      expect(await f, isFalse);
      expect(asked, 1);
    });

    testWidgets('at work: a card stays until the phone gives the exact place, which is sent at once', (t) async {
      // مۆبایلێکی ساختە: لۆکەیشن هەڵکراوە و شوێنێکی ورد دەدات
      final phone = t.binding.defaultBinaryMessenger;
      const gps = MethodChannel('flutter.baseflow.com/geolocator');
      const streams = [
        EventChannel('flutter.baseflow.com/geolocator_updates'),
        EventChannel('flutter.baseflow.com/geolocator_service_updates'),
      ];
      phone.setMockMethodCallHandler(gps, (call) async => switch (call.method) {
            'isLocationServiceEnabled' => true,
            'checkPermission' => LocationPermission.whileInUse.index,
            'getCurrentPosition' => _pos(34.631, 45.321, accuracy: 6).toJson(),
            _ => null,
          });
      for (final c in streams) {
        phone.setMockStreamHandler(c, MockStreamHandler.inline(onListen: (_, _) {}));
      }
      final posted = <Map<String, dynamic>>[];
      final (oldPoster, oldBattery) = (DutyService.poster, DutyService.batteryReader);
      DutyService.poster = (events) async {
        posted.addAll(events);
        return DutyPosted(events.length);
      };
      DutyService.batteryReader = () async => null;
      SharedPreferences.setMockInitialValues({});
      final duty = DutyService.instance;
      addTearDown(() {
        DutyService.poster = oldPoster;
        DutyService.batteryReader = oldBattery;
        phone.setMockMethodCallHandler(gps, null);
        for (final c in streams) {
          phone.setMockStreamHandler(c, null);
        }
      });
      final card = find.byKey(const Key('approximate-card'));
      const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد', workerFaceStatus: 'approved');

      await duty.resetForTest();
      await t.runAsync(() => duty.debugStartWithoutGps('morning', workerId: 1));
      await t.pumpWidget(const MaterialApp(home: Scaffold(body: DutyPanel(me: me))));
      expect(card, findsNothing);

      await t.runAsync(duty.recheckLocation);
      await t.pump();
      expect(card, findsOneWidget);
      posted.clear();

      status = LocationAccuracyStatus.precise;
      await t.runAsync(() async {
        await duty.recheckLocation();
        for (var i = 0; i < 50 && posted.isEmpty; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20)); // ناردن لە پشتەوە دەکرێت
        }
      });
      await t.pump();
      expect(card, findsNothing);
      expect([for (final e in posted) (e['kind'], e['lat'], e['acc'])], [('track', 34.631, 6.0)]);

      await t.pumpWidget(const SizedBox());
      await t.runAsync(duty.resetForTest);
    });
  });
}
