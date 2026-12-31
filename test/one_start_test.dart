// test/one_start_test.dart
//
// 🔁 ڕۆژی یەک جار: دوای دەستپێکردن دوگمەکە جارێکی تر نایەتەوە، و ئەپێک کە لە کاتی کاردا سڕابێتەوە
// بە سێرڤەر دەوترێت. چاودێر، دوو شەفت و ئەوەی چاودێر بۆی دەست پێ کردووە جیاوازن.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/my_starts.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

// یەکشەممە 6ی ئەیلوولی 2026
DateTime at(int h, int m) => DateTime(2026, 9, 6, h, m);

const morning = WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:30', end: '11:30');
const evening = WorkerShift(key: 'evening', name: 'ئێواران', start: '13:00', end: '16:00');

TodayStatus today({String status = 'pending', DateTime? started, String by = '', String? note}) =>
    TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: status, startedAt: started, startedBy: by, note: note);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final duty = DutyService.instance;
  final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const gps = MethodChannel('flutter.baseflow.com/geolocator');
  const streams = [
    EventChannel('flutter.baseflow.com/geolocator_updates'),
    EventChannel('flutter.baseflow.com/geolocator_service_updates'),
  ];
  final old = (DutyService.poster, DutyService.batteryReader, DutyService.awayNotifier, DutyService.refusedNotifier, DutyService.rpc,
      MyToday.loader, MyStarts.loader);
  late DutyPosted Function(List<Map<String, dynamic>> events) server;
  late List<Map<String, dynamic>> left; // داواکارییەکانی duty_left
  late String leftAnswer;

  void features([Map<String, dynamic> more = const {}]) => FeatureService.current.value = Features({
        'self_attendance': true,
        'checkin_selfie': false,
        'face_reference': false,
        'random_checks': false,
        'stationary_check': false,
        ...more,
      });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await duty.resetForTest();
    ServerClock.set(at(5, 50).toUtc());
    MyStarts.current.value = null;
    MyStarts.loader = () async => {'from': '2026-09-05', 'to': '2026-09-13', 'late': 30, 'starts': <Object>[]};
    MyToday.loader = () async => const [];
    server = (events) => DutyPosted(events.length);
    left = [];
    leftAnswer = 'none';
    DutyService.poster = (events) async => server(events);
    DutyService.batteryReader = () async => null;
    DutyService.awayNotifier = (_) async {};
    DutyService.refusedNotifier = () async {};
    DutyService.rpc = (name, params) async {
      if (name != 'duty_left') return null;
      left.add(params);
      return leftAnswer;
    };
    features();
    phone.setMockMethodCallHandler(gps, (call) async => switch (call.method) {
          'isLocationServiceEnabled' => true,
          'checkPermission' || 'requestPermission' => LocationPermission.always.index,
          'getLocationAccuracy' => LocationAccuracyStatus.precise.index,
          'getCurrentPosition' => Position(
              latitude: 34.63,
              longitude: 45.32,
              timestamp: DateTime.now(),
              accuracy: 6,
              altitude: 0,
              altitudeAccuracy: 0,
              heading: 0,
              headingAccuracy: 0,
              speed: 0,
              speedAccuracy: 0,
            ).toJson(),
          _ => null,
        });
    for (final c in streams) {
      phone.setMockStreamHandler(c, MockStreamHandler.inline(onListen: (_, _) {}));
    }
  });
  tearDown(() async => duty.resetForTest());
  tearDownAll(() {
    DutyService.poster = old.$1;
    DutyService.batteryReader = old.$2;
    DutyService.awayNotifier = old.$3;
    DutyService.refusedNotifier = old.$4;
    DutyService.rpc = old.$5;
    MyToday.loader = old.$6;
    MyStarts.loader = old.$7;
    MyStarts.current.value = null;
    ServerClock.reset();
    phone.setMockMethodCallHandler(gps, null);
    for (final c in streams) {
      phone.setMockStreamHandler(c, null);
    }
    FeatureService.current.value = const Features({});
  });

  Future<void> run(WidgetTester t, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester t, {List<WorkerShift> shifts = const [morning], bool supervisor = false}) async {
    t.view.physicalSize = const Size(400, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.runAsync(duty.restore);
    final me = AppUser(
        id: 'u',
        role: supervisor ? 'supervisor' : 'worker',
        workerId: 1,
        workerName: 'تاقیکردنەوە',
        workerJob: supervisor ? 'supervisor' : 'worker',
        workerShifts: shifts,
        workerFaceStatus: 'approved');
    await t.pumpWidget(MaterialApp(home: supervisor ? Scaffold(body: DutyPanel(me: me)) : WorkerHome(me: me)));
    await run(t, 5);
  }

  Future<void> close(WidgetTester t) async {
    await t.runAsync(duty.resetForTest);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  final button = find.byKey(const Key('duty-start'));
  final once = find.byKey(const Key('duty-once'));

  testWidgets('finished today: no second start; the switch brings the old way back', (t) async {
    await t.runAsync(() async {
      await duty.start(morning, workerId: 1);
      await duty.stop();
    });
    await open(t);
    expect(button, findsNothing);
    expect(once, findsOneWidget);
    expect(find.text('ئەمڕۆ تەواو بوو'), findsOneWidget);
    expect(left, isEmpty, reason: 'this phone knows it was finished');
    features({'one_start': false});
    await t.pumpWidget(const SizedBox());
    await open(t);
    expect(button, findsOneWidget);
    expect(once, findsNothing);
    await close(t);
  });

  testWidgets('someone else finished on this phone: that is not my start', (t) async {
    await t.runAsync(() async {
      await duty.start(morning, workerId: 2);
      await duty.stop();
    });
    await open(t);
    expect(button, findsOneWidget);
    await close(t);
  });

  testWidgets('the app was deleted while at work: the server is told, the day is an absence with its reason', (t) async {
    var asked = 0;
    MyToday.loader = () async => [
          asked++ == 0
              ? today(status: 'present', started: at(5, 32))
              : today(status: 'absent', started: at(5, 32), note: 'سڕینەوەی ئەپ یان دەرچوون لێی لە کاتی کاردا'),
        ];
    leftAnswer = 'left';
    await open(t);
    expect(left.single['p_shift'], 'morning');
    expect('${left.single['p_device']}'.length, greaterThanOrEqualTo(16));
    expect(asked, 2, reason: 'the new state is fetched at once');
    expect(button, findsNothing);
    expect(once, findsOneWidget);
    expect(find.text('ئەمڕۆ ئامادەنەبوویت'), findsOneWidget);
    expect(find.textContaining('هۆکار: سڕینەوەی ئەپ یان دەرچوون لێی لە کاتی کاردا'), findsOneWidget);
    await close(t);
  });

  testWidgets('still at work on this phone, or its saved state not read yet: nothing is reported', (t) async {
    MyToday.loader = () async => [today(started: at(5, 32))];
    await t.runAsync(() async {
      expect(await duty.reportLeft('morning'), isFalse);
      expect(left, isEmpty, reason: 'not read yet');
      await duty.start(morning, workerId: 1);
    });
    await open(t);
    expect(left, isEmpty, reason: 'at work');
    expect(find.byKey(const Key('duty-stop')), findsOneWidget);
    await close(t);
  });

  testWidgets('something still waits to be sent: the server does not know the end yet', (t) async {
    MyToday.loader = () async => [today(started: at(5, 32))];
    DutyService.poster = (events) async => throw Exception('no internet');
    await t.runAsync(() async {
      await duty.restore();
      expect(await duty.start(morning, workerId: 1), DutyStartResult.ok);
      await duty.stop();
      expect(await duty.reportLeft('evening'), isFalse);
    });
    expect(left, isEmpty);
    await close(t);
  });

  testWidgets('yesterday, or started by the supervisor: he starts as usual', (t) async {
    MyToday.loader = () async => [today(started: at(5, 32).subtract(const Duration(days: 1)))];
    await open(t);
    expect(button, findsOneWidget);
    await t.pumpWidget(const SizedBox());
    MyToday.loader = () async => [today(status: 'present', started: at(5, 32), by: 'چاودێری یەک')];
    await open(t);
    expect(button, findsOneWidget);
    expect(left, isEmpty);
    await close(t);
  });

  testWidgets('a supervisor may start again: the list needs an active duty', (t) async {
    MyToday.loader = () async => [today(started: at(5, 32))];
    await open(t, supervisor: true);
    expect(find.text('دەستپێکردنی کار'), findsOneWidget);
    expect(left, isEmpty);
    await close(t);
  });

  testWidgets('two shifts: the morning is used, the evening is still his', (t) async {
    ServerClock.set(at(12, 30).toUtc());
    MyToday.loader = () async => [
          today(status: 'present', started: at(5, 32)),
          const TodayStatus(shift: 'evening', shiftName: 'ئێواران', status: 'pending'),
        ];
    await open(t, shifts: const [morning, evening]);
    expect(button, findsOneWidget);
    expect(once, findsNothing);
    await close(t);
  });

  testWidgets('the server refuses a second start: he is told why and the button is gone', (t) async {
    await open(t);
    server = (events) => DutyPosted(0, [
          for (final e in events) {'id': e['id'], 'kind': e['kind'], 'session': e['session'], 'reason': 'again'},
        ]);
    MyToday.loader = () async => [today(status: 'absent', started: at(5, 32))];
    await t.tap(button);
    await run(t);
    expect(find.textContaining('لە ڕۆژێکدا تەنها یەک جار دەکرێت. ئەگەر لە کاتی کاردا ئەپەکەت'), findsWidgets);
    expect(duty.active, isFalse);
    await t.tap(find.text('باشە').last);
    await run(t, 4);
    expect(button, findsNothing);
    expect(once, findsOneWidget);
    await close(t);
  });

  testWidgets('ending the work says that today he cannot start again', (t) async {
    ServerClock.set(at(11, 29).toUtc());
    await t.runAsync(() => duty.start(morning, workerId: 1));
    await open(t);
    await t.tap(find.byKey(const Key('duty-stop')));
    await run(t, 4);
    expect(find.textContaining('ئەمڕۆ ناتوانیت دووبارە دەست پێ بکەیتەوە.'), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });
}
