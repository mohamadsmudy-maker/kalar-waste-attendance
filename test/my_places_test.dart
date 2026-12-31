// 🗺️ شوێنەکانی کارم: کارمەند ئەو شوێنانە دەبینێت کە سەرپەرشتیار بۆی داناون
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/places/place_layers.dart';
import 'package:kalar_waste_attendance/screens/worker/my_places.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/my_places.dart';
import 'package:kalar_waste_attendance/services/neighborhood_service.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

const morning = WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:00', end: '13:00');
const evening = WorkerShift(key: 'evening', name: 'ئێواران', start: '14:00', end: '22:00');
const garage = AttendancePoint(lat: 34.63, lng: 45.32, radius: 100, label: 'گەراج');
const yard = AttendancePoint(lat: 34.64, lng: 45.33, radius: 100, label: 'گۆڕەپان');

/// ناوی نەنووسراوە؛ لە گەڕەکی «شێروانە»دایە
const streets = AttendancePoint(lat: 34.62, lng: 45.31, radius: 500, shape: PlaceShape.line, buffer: 30, path: [
  [LatLng(34.62, 45.305), LatLng(34.62, 45.31), LatLng(34.62, 45.315)],
]);
const hood = Neighborhood('شێروانە', [LatLng(34.61, 45.30), LatLng(34.61, 45.318), LatLng(34.625, 45.318), LatLng(34.625, 45.30)]);

SendPlaces sendFrom(Map<String, List<AttendancePoint>> by, {bool on = true}) =>
    SendPlaces(on: on, rows: [for (final e in by.entries) (shift: e.key, team: null, places: e.value)]);

Position pos(double lat, double lng, {double acc = 8}) => Position(
    latitude: lat,
    longitude: lng,
    timestamp: DateTime.now(),
    accuracy: acc,
    altitude: 0,
    altitudeAccuracy: 0,
    heading: 0,
    headingAccuracy: 0,
    speed: 0,
    speedAccuracy: 0);

void main() {
  final day = DateTime(2026, 12, 31, 9);
  final today = AttendanceService.ymd(day);

  group('which places are shown', () {
    List<(PlaceKind, String, int, bool)> rows(MyPlaces p, List<WorkerShift> shifts) =>
        [for (final r in p.rows(shifts, day)) (r.kind, r.shift, r.places.length, r.moved)];

    test('nothing is set: no rows', () => expect(const MyPlaces().rows(const [morning], day), isEmpty));

    test('in the order of the day, and also when the «only from there» switch is off', () {
      final p = MyPlaces(
          send: sendFrom({'morning': [garage]}, on: false), end: garage, work: const MyWorkPlace(place: streets));
      expect(rows(p, const [morning]), [
        (PlaceKind.send, '', 1, false),
        (PlaceKind.work, '', 1, false),
        (PlaceKind.end, '', 1, false),
      ]);
    });

    test('a list of another team is not my place', () {
      final p = MyPlaces(send: SendPlaces(rows: [(shift: 'morning', team: 'market', places: const [garage])]));
      expect(rows(p, const [morning]), isEmpty);
    });

    test('two shifts: one row if the place is the same, else one row each with the shift name', () {
      expect(rows(MyPlaces(send: sendFrom({'morning': [garage], 'evening': [garage]})), const [morning, evening]),
          [(PlaceKind.send, '', 1, false)]);
      expect(rows(MyPlaces(send: sendFrom({'morning': [garage], 'evening': [yard]})), const [morning, evening]),
          [(PlaceKind.send, 'بەیانیان', 1, false), (PlaceKind.send, 'ئێواران', 1, false)]);
    });

    test('moved to another team today: the usual work place is not shown for that shift', () {
      final both = MyPlaces(work: MyWorkPlace(place: streets, day: today, moved: const {'morning', 'evening'}));
      expect(rows(both, const [morning, evening]), [(PlaceKind.work, '', 0, true)]);
      final one = MyPlaces(work: MyWorkPlace(place: streets, day: today, moved: const {'morning'}));
      expect(rows(one, const [morning, evening]),
          [(PlaceKind.work, 'ئێواران', 1, false), (PlaceKind.work, 'بەیانیان', 0, true)]);
      // وەڵامی هەڵگیراوی دوێنێ
      final old = MyPlaces(work: const MyWorkPlace(place: streets, day: '2026-12-30', moved: {'morning'}));
      expect(rows(old, const [morning]), [(PlaceKind.work, '', 1, false)]);
    });

    test('server answer', () {
      final w = MyWorkPlace.fromMap({
        'day': '2026-12-31',
        'moved': ['morning'],
        'place': {'lat': 34.63, 'lng': 45.32, 'radius': 100, 'label': 'x', 'shape': 'circle', 'path': null, 'buffer': null},
      });
      expect((w.day, w.moved.single, w.place!.radius), ('2026-12-31', 'morning', 100));
      expect(MyWorkPlace.fromMap({'day': '2026-12-31', 'moved': [], 'place': null}).place, isNull);
    });

    test('one answer failed: the others are shown, and the last known one stays', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      addTearDown(() {
        AttendancePointService.debugMine = null;
        AttendancePointService.debugMyEnd = null;
        AttendancePointService.debugMyWork = null;
      });
      AttendancePointService.debugMine = () async => sendFrom({'morning': [garage]});
      AttendancePointService.debugMyEnd = () async => throw 'offline';
      AttendancePointService.debugMyWork = () async => throw 'offline';
      final p = await MyPlaces.load(const MyPlaces(end: yard));
      expect(rows(p, const [morning]), [(PlaceKind.send, '', 1, false), (PlaceKind.end, '', 1, false)]);
    });
  });

  group('on the screen', () {
    final card = find.byKey(const Key('my-places'));

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DutyService.instance.resetForTest();
      ServerClock.set(day.toUtc());
      NeighborhoodService.debugData = const [hood];
      AttendancePointService.debugMine = () async => sendFrom({'morning': [garage]});
      AttendancePointService.debugMyEnd = () async => garage;
      AttendancePointService.debugMyWork = () async => MyWorkPlace(place: streets, day: today);
      AttendancePointService.debugQuiet = () async => pos(34.6301, 45.3201);
      addTearDown(() {
        NeighborhoodService.debugData = null;
        AttendancePointService.debugMine = null;
        AttendancePointService.debugMyEnd = null;
        AttendancePointService.debugMyWork = null;
        AttendancePointService.debugQuiet = null;
      });
    });

    Future<void> show(WidgetTester t, Widget child, {Size size = const Size(400, 1500)}) async {
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: child)));
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    testWidgets('the card: names, the hood where no name was written, and how far', (t) async {
      await show(t, const Scaffold(body: SingleChildScrollView(child: MyPlacesCard(shifts: [morning]))));
      expect(find.text('شوێنەکانی کارم'), findsOneWidget);
      expect(find.text('گەراج'), findsNWidgets(2));
      expect(find.text('شێروانە'), findsOneWidget);
      expect(find.text('لێرەیت'), findsNWidgets(2), reason: 'inside the garage circle');
      expect(find.textContaining('کم'), findsOneWidget, reason: 'the streets are 1.1 km away');
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('no permission for the location: names without distance; nothing set: no card', (t) async {
      AttendancePointService.debugQuiet = () async => null;
      await show(t, const Scaffold(body: SingleChildScrollView(child: MyPlacesCard(shifts: [morning]))));
      expect(find.text('گەراج'), findsNWidgets(2));
      expect(find.text('لێرەیت'), findsNothing);
      await t.pumpWidget(const SizedBox());

      AttendancePointService.debugMine = () async => null;
      AttendancePointService.debugMyEnd = () async => null;
      AttendancePointService.debugMyWork = () async => const MyWorkPlace();
      await show(t, const Scaffold(body: SingleChildScrollView(child: MyPlacesCard(shifts: [morning]))));
      expect(card, findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('moved today: he is told to ask, and there is no map to a wrong place', (t) async {
      AttendancePointService.debugMine = () async => null;
      AttendancePointService.debugMyEnd = () async => null;
      AttendancePointService.debugMyWork = () async => MyWorkPlace(place: streets, day: today, moved: const {'morning'});
      await show(t, const Scaffold(body: SingleChildScrollView(child: MyPlacesCard(shifts: [morning]))));
      expect(find.textContaining('لە چاودێرەکەت بپرسە'), findsOneWidget);
      expect(find.text('نەخشە'), findsNothing);
      await t.tap(card);
      await t.pump(const Duration(milliseconds: 400));
      expect(find.byType(MyPlacesScreen), findsNothing);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('it is on the work page, before and during the shift, and in phase 1', (t) async {
      const me = AppUser(
          id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد', workerFaceStatus: 'approved', workerShifts: [morning, evening]);
      await show(t, const Scaffold(body: DutyPanel(me: me)));
      expect(card, findsOneWidget);
      await t.pumpWidget(const SizedBox());

      final (oldPoster, oldBattery) = (DutyService.poster, DutyService.batteryReader);
      DutyService.poster = (events) async => DutyPosted(events.length);
      DutyService.batteryReader = () async => null;
      addTearDown(() {
        DutyService.poster = oldPoster;
        DutyService.batteryReader = oldBattery;
      });
      await t.runAsync(() => DutyService.instance.debugStartWithoutGps('morning', workerId: 1));
      await show(t, const Scaffold(body: DutyPanel(me: me)));
      expect(card, findsOneWidget);
      expect(t.getTopLeft(card).dy, lessThan(t.getTopLeft(find.byKey(const Key('duty-stay-warning'))).dy));
      await t.pumpWidget(const SizedBox());
      await t.runAsync(DutyService.instance.resetForTest);

      SharedPreferences.setMockInitialValues({}); // کارەکەی پێشوو ناگەڕێتەوە
      await show(t, const WorkerHome(me: me), size: const Size(400, 2000));
      expect(card, findsOneWidget);
      await t.pumpWidget(const SizedBox());
    });

    testWidgets('the map: three kinds, one pin where start and end are the same, directions', (t) async {
      final opened = <String>[];
      const launcher = MethodChannel('plugins.flutter.io/url_launcher');
      t.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, (call) async {
        if (call.method == 'launch') opened.add('${(call.arguments as Map)['url']}');
        return true;
      });
      addTearDown(() => t.binding.defaultBinaryMessenger.setMockMethodCallHandler(launcher, null));
      final p = MyPlaces(send: sendFrom({'morning': [garage]}), end: garage, work: const MyWorkPlace(place: streets));
      await show(t, MyPlacesScreen(rows: p.rows(const [morning], day), locate: () async => pos(34.621, 45.3052)),
          size: const Size(360, 733));
      final tags = [for (final w in t.widgetList<PlaceTag>(find.byType(PlaceTag))) w.text];
      expect(tags, unorderedEquals(['دەستپێکردن و کۆتایی کار', 'شوێنی کارکردن']));
      expect(find.byType(CircleLayer), findsWidgets);
      expect(find.byKey(const Key('my-places-me')), findsOneWidget);
      expect(find.text('ڕێگا'), findsNWidgets(3));

      await t.tap(find.byKey(const Key('my-place-go-1')));
      await t.pump(const Duration(milliseconds: 50));
      expect(opened.single, startsWith('https://www.google.com/maps/dir/?api=1&destination=34.62,45.305'),
          reason: 'streets: the nearest point of the line, not its middle');
      await t.tap(find.byKey(const Key('my-place-1')));
      await t.tap(find.byKey(const Key('my-places-locate')));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('large text on a small phone does not overflow', (t) async {
      final p = MyPlaces(send: sendFrom({'morning': [garage], 'evening': [yard]}), end: garage, work: const MyWorkPlace(place: streets));
      Widget big(Widget child) =>
          Builder(builder: (c) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: const TextScaler.linear(1.6)), child: child));
      await show(t, big(const Scaffold(body: SingleChildScrollView(child: MyPlacesCard(shifts: [morning, evening])))), size: const Size(320, 640));
      expect(t.takeException(), isNull);
      await show(t, big(MyPlacesScreen(rows: p.rows(const [morning, evening], day), locate: () async => null)), size: const Size(320, 640));
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
    });
  });
}
