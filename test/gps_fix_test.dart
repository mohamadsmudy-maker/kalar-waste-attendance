// test/gps_fix_test.dart
//
// 🛰 شوێنی تاوەری مۆبایل (±١٠٠ مەتر) وەک شوێنی کەسەکە نانێردرێت، ئەگەر GPS بتوانێت شوێنی ڕاستەقینە بدات.
// ژمارەکان هی ڕووداوێکی ڕاستەقینەن: مۆبایلەکە هەر هەمان خاڵی تاوەری دەدا، ٥٠ مەتر دوور لە کەسەکە.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/services/attendance_point_service.dart';
import 'package:kalar_waste_attendance/services/best_fix.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

Position _pos(double lat, double lng, double accuracy, {bool mocked = false}) => Position(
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
      isMocked: mocked,
    );

final _tower = _pos(34.661282, 45.267279, 100);

/// وەڵامی GpsFix.kt
Map<String, Object> _sat(double accuracy, {double lat = 34.661612}) =>
    {'latitude': lat, 'longitude': 45.267579, 'timestamp': 1798620000000, 'accuracy': accuracy, 'is_mocked': false};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const gps = MethodChannel('kalar/gps');
  const plugin = MethodChannel('flutter.baseflow.com/geolocator');
  const updates = EventChannel('flutter.baseflow.com/geolocator_updates');
  const service = EventChannel('flutter.baseflow.com/geolocator_service_updates');

  late List<Map<Object?, Object?>> asked; // پرسیارەکان لە GPS
  late int reads; // پرسیارەکان لە geolocator
  Map<String, Object>? Function() sky = () => null;
  var first = _tower;

  setUp(() {
    asked = [];
    reads = 0;
    sky = () => null;
    first = _tower;
    phone.setMockMethodCallHandler(gps, (call) async {
      asked.add(call.arguments as Map<Object?, Object?>);
      return sky();
    });
    phone.setMockMethodCallHandler(plugin, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission' || 'requestPermission':
          return LocationPermission.always.index;
        case 'getLocationAccuracy':
          return LocationAccuracyStatus.precise.index;
        case 'getCurrentPosition':
          reads++;
          return first.toJson();
        default:
          return null;
      }
    });
  });
  tearDown(() {
    phone.setMockMethodCallHandler(gps, null);
    phone.setMockMethodCallHandler(plugin, null);
  });

  group('one question', () {
    Future<Position> ask({int seconds = 25}) => currentFix(timeout: Duration(seconds: seconds));

    test('cell tower first: GPS stays on until it has the real place', () async {
      sky = () => _sat(7);
      final p = await ask();
      expect((p.latitude, p.accuracy, p.isMocked), (34.661612, 7.0, false));
      expect((asked.single['ms'], asked.single['enough']), (15000, 20.0));
      expect(reads, 1, reason: 'asking the plugin again only repeats the same tower');
    });

    test('an exact answer is used at once, GPS is not switched on', () async {
      first = _pos(34.66, 45.26, 12);
      expect((await ask()).accuracy, 12);
      expect(asked, isEmpty);
    });

    test('near Wi-Fi (±35 m) nobody waits long; GPS never gets more than the time that is left', () async {
      first = _pos(34.66, 45.26, 35);
      sky = () => _sat(6);
      await ask();
      expect(asked.single['ms'], 6000);
      first = _tower;
      await ask(seconds: 10);
      expect(asked.last['ms'], inInclusiveRange(9000, 10000));
    });

    test('indoors: the tower is still an answer, after one last look', () async {
      expect((await ask()).accuracy, 100);
      expect((asked.length, reads), (1, 2));
    });

    test('GPS that is worse than the first answer is not used', () async {
      sky = () => _sat(140, lat: 34.7);
      expect((await ask()).latitude, _tower.latitude);
    });

    test('a fake place is passed on as it is, so it can be recognised', () async {
      first = _pos(34.66, 45.26, 100, mocked: true);
      expect((await ask()).isMocked, isTrue);
      expect(asked, isEmpty);
    });

    test('attendance at the work place uses it too', () async {
      sky = () => _sat(5);
      expect((await AttendancePointService.here())?.accuracy, 5);
    });
  });

  group('at work', () {
    final duty = DutyService.instance;
    const all = WorkerShift(key: 'morning', name: 'بەیانیان', start: '00:00', end: '23:59');
    final old = (DutyService.poster, DutyService.batteryReader, DutyService.trailPoster);
    MockStreamHandlerEventSink? stream;
    late List<Map<String, dynamic>> sent;

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await duty.resetForTest();
      ServerClock.reset();
      sent = [];
      DutyService.poster = (events) async {
        sent.addAll(events);
        return DutyPosted(events.length);
      };
      DutyService.trailPoster = (session, points) async => points.length;
      DutyService.batteryReader = () async => null;
      FeatureService.current.value = const Features({
        'self_attendance': true,
        'location_tracking': true,
        'detailed_tracking': true,
        'checkin_selfie': false,
        'face_reference': false,
        'random_checks': false,
        'stationary_check': false,
      });
      stream = null;
      phone.setMockStreamHandler(updates, MockStreamHandler.inline(onListen: (_, sink) => stream = sink));
      phone.setMockStreamHandler(service, MockStreamHandler.inline(onListen: (_, _) {}));
    });
    tearDown(() async {
      duty.detailed = false;
      await duty.resetForTest();
      DutyService.poster = old.$1;
      DutyService.batteryReader = old.$2;
      DutyService.trailPoster = old.$3;
      phone.setMockStreamHandler(updates, null);
      phone.setMockStreamHandler(service, null);
      FeatureService.current.value = const Features({});
    });

    Future<void> until(bool Function() done) async {
      for (var i = 0; i < 300 && !done(); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    List<(Object?, Object?, Object?)> places() => [for (final e in sent) (e['kind'], e['lat'], e['acc'])];

    test('starting on a tower place: the first GPS place follows at once, not at the next interval', () async {
      expect(await duty.start(all, workerId: 1), DutyStartResult.ok);
      expect(duty.searching, isTrue, reason: 'the worker is told that GPS has not found him yet');
      await until(() => stream != null);
      stream!.success(_pos(34.661612, 45.267579, 8).toJson());
      await until(() => sent.length == 2);
      expect(places(), [('start', 34.661282, 100.0), ('track', 34.661612, 8.0)]);
      expect(duty.searching, isFalse);
    });

    test('an exact start does not send a second place', () async {
      first = _pos(34.661612, 45.267579, 14);
      await duty.start(all, workerId: 1);
      expect(duty.searching, isFalse);
      await until(() => stream != null);
      stream!.success(_pos(34.661612, 45.267579, 8).toJson());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(places(), [('start', 34.661612, 14.0)]);
    });

    test('the tower in the middle of work: GPS gets half a minute, and its place is sent and drawn on the route', () async {
      duty.detailed = true;
      await duty.start(all, workerId: 1);
      await until(() => stream != null);
      asked.clear();
      sky = () => _sat(9.6);
      stream!.success(_tower.toJson());
      await until(() => sent.length == 2);
      expect(places().last, ('track', 34.661612, 9.6));
      expect(asked.single['ms'], inInclusiveRange(29000, 30000));
      expect(duty.debugTrailPoints, 1);
    });

    test('Wi-Fi in the middle of work: GPS gets the same half a minute, and the route has no Wi-Fi corner', () async {
      duty.detailed = true;
      await duty.start(all, workerId: 1);
      await until(() => stream != null);
      asked.clear();
      first = _pos(34.656822, 45.249046, 37);
      sky = () => _sat(6);
      stream!.success(first.toJson());
      await until(() => sent.length == 2);
      expect(places().last, ('track', 34.661612, 6.0));
      expect(asked.single['ms'], inInclusiveRange(29000, 30000));
      expect(duty.debugTrailPoints, 1);
    });

    test('GPS finds nothing: the tower place is sent, so the admin sees the phone is alive', () async {
      await duty.start(all, workerId: 1);
      await until(() => stream != null);
      stream!.success(_tower.toJson());
      await until(() => sent.length == 2);
      expect(places().last, ('track', 34.661282, 100.0));
    });

    test('no news from the phone for a while: it is asked once, not twice', () async {
      FeatureService.current.value = const Features({
        'location_tracking': true,
        'location_interval': 10,
        'random_checks': false,
        'stationary_check': true,
      });
      final now = DateTime.now();
      String ago(int minutes) => now.subtract(Duration(minutes: minutes)).toIso8601String();
      SharedPreferences.setMockInitialValues({
        'duty.session': 's1',
        'duty.shift': 'morning',
        'duty.started': ago(60),
        'duty.last': ago(30),
        'duty.end': now.add(const Duration(hours: 3)).toIso8601String(),
      });
      await duty.restore();
      await duty.debugMinute();
      await until(() => sent.isNotEmpty);
      expect(places(), [('track', 34.661282, 100.0)]);
      expect(asked, hasLength(1));
    });
  });
}
