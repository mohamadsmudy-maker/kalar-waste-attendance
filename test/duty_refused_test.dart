// test/duty_refused_test.dart
//
// 🚫 کرێکار نابێت وا بزانێت لە کاردایە کاتێک سێرڤەر دەستپێکردنەکەی تۆمار نەکردووە؛
// دوو شەفت پێکەوە کراوەن ← دەپرسرێت؛ GPSی ساختە ← سەرپەرشتیار دەیبینێت؛ ئەپ داخرا ← ئاگادارکردنەوە.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show PostgrestException;

String _hm(DateTime d) => '${'${d.hour}'.padLeft(2, '0')}:${'${d.minute}'.padLeft(2, '0')}';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final duty = DutyService.instance;
  final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const gps = MethodChannel('flutter.baseflow.com/geolocator');
  const streams = [
    EventChannel('flutter.baseflow.com/geolocator_updates'),
    EventChannel('flutter.baseflow.com/geolocator_service_updates'),
  ];
  const all = WorkerShift(key: 'morning', name: 'بەیانیان', start: '00:00', end: '23:59');
  late List<List<Map<String, dynamic>>> sent;
  late DutyPosted Function(List<Map<String, dynamic>> events) server;
  late List<DateTime?> away;
  late int refusedNotices;
  var online = true;
  var mocked = false, place = true;

  final old = (DutyService.poster, DutyService.batteryReader, DutyService.awayNotifier, DutyService.refusedNotifier, DutyService.rpc);

  /// وەڵامی سێرڤەر: ئەو ڕووداوانەی [bad] دەیانگرێتەوە بە هۆکارەوە ڕەت دەکرێنەوە
  DutyPosted refuse(List<Map<String, dynamic>> events, String reason, {bool Function(Map<String, dynamic> e)? bad}) {
    final no = [for (final e in events) if (bad?.call(e) ?? true) e];
    return DutyPosted(events.length - no.length, [
      for (final e in no) {'id': e['id'], 'kind': e['kind'], 'session': e['session'], 'reason': reason},
    ]);
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await duty.resetForTest();
    ServerClock.reset();
    sent = [];
    away = [];
    refusedNotices = 0;
    online = true;
    mocked = false;
    place = true;
    server = (events) => DutyPosted(events.length);
    DutyService.poster = (events) async {
      if (!online) throw Exception('SocketException: no internet');
      sent.add([for (final e in events) Map.of(e)]);
      return server(events);
    };
    DutyService.batteryReader = () async => null;
    DutyService.awayNotifier = (at) async => away.add(at);
    DutyService.refusedNotifier = () async => refusedNotices++;
    FeatureService.current.value = const Features({
      'self_attendance': true,
      'block_mock_location': true,
      'checkin_selfie': false,
      'face_reference': false,
      'random_checks': false,
      'stationary_check': false,
    });
    phone.setMockMethodCallHandler(gps, (call) async {
      switch (call.method) {
        case 'isLocationServiceEnabled':
          return true;
        case 'checkPermission' || 'requestPermission':
          return LocationPermission.always.index;
        case 'getLocationAccuracy':
          return LocationAccuracyStatus.precise.index;
        case 'getCurrentPosition' when place:
          return Position(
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
            isMocked: mocked,
          ).toJson();
        case 'getCurrentPosition':
          throw PlatformException(code: 'LOCATION_UPDATE_FAILURE');
        default:
          return null;
      }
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
    phone.setMockMethodCallHandler(gps, null);
    for (final c in streams) {
      phone.setMockStreamHandler(c, null);
    }
    FeatureService.current.value = const Features({});
  });

  Future<void> settle() async {
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
  }

  test('fake GPS: work does not start, and the attempt itself reaches the admin with its place', () async {
    mocked = true;
    expect(await duty.start(all, workerId: 1), DutyStartResult.mockLocation);
    await settle();
    expect(duty.active, isFalse);
    final e = sent.single.single;
    expect((e['kind'], e['shift'], e['lat'], e['lng']), ('mock', 'morning', 34.63, 45.32));
    expect(e['session'], isNull, reason: 'an attempt is not a work session');
    expect(duty.pending, 0);
  });

  test('fake GPS without internet: the attempt waits on the phone, even after a restart', () async {
    online = false;
    mocked = true;
    await duty.start(all, workerId: 1);
    await settle();
    expect(duty.pending, 1);
    final saved = (await SharedPreferences.getInstance()).getString('duty.queue')!;
    await duty.resetForTest();
    SharedPreferences.setMockInitialValues({'duty.queue': saved});
    online = true;
    await duty.restore();
    await settle();
    expect(sent.single.single['kind'], 'mock');
  });

  test('an old server never gets the attempt: it would take it for work', () async {
    final calls = <(String, List<dynamic>)>[];
    DutyService.poster = old.$1;
    DutyService.rpc = (name, params) async {
      final kinds = [for (final e in params['p_events'] as List) (e as Map)['kind']];
      calls.add((name, kinds));
      if (name == 'post_events_detail') throw const PostgrestException(message: 'no function', code: 'PGRST202');
      return kinds.length;
    };
    mocked = true;
    await duty.start(all, workerId: 1);
    await settle();
    expect(calls.single.$1, 'post_events_detail', reason: 'nothing goes to the old function');
    expect(calls.single.$2, ['mock']);
    expect(duty.pending, 0);

    calls.clear();
    mocked = false;
    await duty.start(all, workerId: 1);
    await settle();
    expect(calls.map((c) => c.$1), containsAllInOrder(['post_events_detail', 'post_events']));
    expect(calls.last.$2, ['start']);
    expect(duty.active, isTrue, reason: 'an old server gives no reasons: as before');
  });

  test('the server''s reasons are read', () async {
    DutyService.poster = old.$1;
    DutyService.rpc = (name, params) async {
      final e = (params['p_events'] as List).single as Map;
      return {
        'n': 0,
        'skipped': [
          {'id': e['id'], 'kind': e['kind'], 'session': e['session'], 'reason': 'no_hours'},
        ],
      };
    };
    await duty.start(all, workerId: 1);
    await settle();
    expect(duty.active, isFalse);
    expect(duty.refusal?.reason, 'no_hours');
  });

  test('a start the server did not record: the phone is not "at work" any more, and remembers why', () async {
    server = (events) => refuse(events, 'hours');
    expect(await duty.start(all, workerId: 1), DutyStartResult.ok);
    await settle();
    expect(duty.active, isFalse);
    expect(duty.pending, 0);
    expect((duty.refusal?.reason, duty.refusal?.shift), ('hours', 'morning'));
    expect(refusedNotices, 1);

    // ئەپەکە داخرا و کرایەوە: پەیامەکە هێشتا لێرەیە تا دەخوێنرێتەوە
    await duty.resetForTest();
    await duty.restore();
    expect(duty.refusal?.reason, 'hours');
    await duty.dismissRefusal();
    await duty.resetForTest();
    await duty.restore();
    expect(duty.refusal, isNull);
  });

  test('starting again clears the old message', () async {
    server = (events) => refuse(events, 'hours');
    await duty.start(all, workerId: 1);
    await settle();
    server = (events) => DutyPosted(events.length);
    await duty.start(all, workerId: 1);
    await settle();
    expect((duty.active, duty.refusal), (true, null));
  });

  test('started too early without internet, but later places were accepted: the work exists on the server', () async {
    online = false;
    await duty.start(all, workerId: 1);
    await duty.recheckLocation();
    await duty.debugEvent('track');
    online = true;
    server = (events) => refuse(events, 'hours', bad: (e) => e['kind'] == 'start');
    await duty.flush();
    expect(duty.active, isTrue);
    expect(duty.refusal, isNull);
    expect(refusedNotices, 0);
  });

  test('no internet at the start, refused an hour later: the worker is told', () async {
    online = false;
    await duty.start(all, workerId: 1);
    await settle();
    expect((duty.active, duty.refusal), (true, null));
    online = true;
    server = (events) => refuse(events, 'hours');
    await duty.flush();
    expect(duty.active, isFalse);
    expect(duty.refusal, isNotNull);
    expect(refusedNotices, 1);
  });

  test('a supervisor''s silent route: a refused start ends silently', () async {
    server = (events) => refuse(events, 'hours');
    await duty.start(all, workerId: 1, quiet: true);
    await settle();
    expect(duty.active, isFalse);
    expect(duty.refusal, isNull);
    expect(refusedNotices, 0);
  });

  test('another phone or an unapproved photo: nothing is lost, and the reason is known', () async {
    server = (_) => const DutyPosted(-3);
    await duty.start(all, workerId: 1);
    await settle();
    expect((duty.active, duty.pending, duty.blocked), (true, 1, -3));
    server = (events) => DutyPosted(events.length);
    await duty.flush();
    expect((duty.active, duty.pending, duty.blocked), (true, 0, 0));
  });

  test('closed during work and opened after it: the end is the end of the shift, not now', () async {
    final server0 = DateTime.now().toUtc();
    final start = server0.toLocal().subtract(const Duration(hours: 5));
    final end = server0.toLocal().subtract(const Duration(hours: 2));
    SharedPreferences.setMockInitialValues({
      'duty.session': '43000000-0000-4000-8000-000000000001',
      'duty.shift': 'morning',
      'duty.started': start.toIso8601String(),
      'duty.end': end.toIso8601String(),
    });
    await duty.resetForTest();
    await duty.restore();
    await settle();
    final e = sent.expand((b) => b).single;
    expect(e['kind'], 'end');
    expect(DateTime.parse('${e['at']}').isAtSameMomentAs(end), isTrue);
    expect(e.containsKey('lat'), isFalse);
    expect(duty.active, isFalse);
  });

  group('which shift?', () {
    final day = DateTime(2026, 12, 28);
    const morning = WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:30', end: '19:30');
    const evening = WorkerShift(key: 'evening', name: 'ئێواران', start: '17:00', end: '20:40');
    List<String> open(int h, [int m = 0]) =>
        [for (final s in duty.openShifts(const [morning, evening], day.add(Duration(hours: h, minutes: m)))) s.key];

    test('only the ones whose time it is', () {
      expect(open(4, 29), isEmpty);
      expect(open(4, 30), ['morning'], reason: 'one hour before the start');
      expect(open(15, 59), ['morning']);
      expect(open(16), ['morning', 'evening'], reason: 'both: the worker must be asked');
      expect(open(19, 30), ['evening']);
      expect(open(20, 40), isEmpty);
    });

    test('the one finished today is not offered again, unless nothing else is left', () async {
      final now = ServerClock.now();
      final a = WorkerShift(key: 'morning', name: 'بەیانیان', start: '00:00', end: '23:59');
      final b = WorkerShift(key: 'evening', name: 'ئێواران', start: '00:00', end: '23:58');
      expect(duty.openShifts([a, b]).length, 2);
      await duty.start(a, workerId: 1);
      await duty.stop();
      expect(duty.doneToday('morning'), isTrue);
      expect([for (final s in duty.openShifts([a, b])) s.key], ['evening']);
      expect([for (final s in duty.openShifts([a])) s.key], ['morning'], reason: 'he may come back');
      // دوای داخستنی ئەپ لەبیر ناچێت، ڕۆژی دواتر لەبیر دەچێت
      await duty.resetForTest();
      await duty.restore();
      expect(duty.doneToday('morning'), isTrue);
      ServerClock.set(now.toUtc().add(const Duration(days: 1)));
      expect(duty.doneToday('morning'), isFalse);
    });
  });

  group('the app was closed during work', () {
    test('a notice is always 15 minutes ahead; it is removed at the end', () async {
      final before = DateTime.now();
      await duty.start(all, workerId: 1);
      expect(away.single!.difference(before).inMinutes, inInclusiveRange(14, 15));
      await duty.debugMinute();
      expect(away.length, 1, reason: 'not every minute');
      await duty.stop();
      expect(away.last, isNull);
    });

    test('near the end of the shift there is none', () async {
      final soon = ServerClock.now().add(const Duration(minutes: 10));
      await duty.start(WorkerShift(key: 'morning', name: 'بەیانیان', start: _hm(soon.subtract(const Duration(hours: 5))), end: _hm(soon)),
          workerId: 1);
      expect(away, [null]);
    });

    test('a supervisor''s silent route never shows anything', () async {
      await duty.start(all, workerId: 1, quiet: true);
      await duty.debugMinute();
      expect(away.whereType<DateTime>(), isEmpty);
    });
  });

  // ── لەسەر شاشە ───────────────────────────────────────────────────
  AppUser me(List<WorkerShift> shifts) => AppUser(
      id: 'u', role: 'worker', workerId: 1, workerName: 'تاقیکردنەوە', workerShifts: shifts, workerFaceStatus: 'approved');

  Future<void> run(WidgetTester t, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.runAsync(duty.resetForTest);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  testWidgets('two shifts at the same time: the worker chooses', (t) async {
    final now = ServerClock.now();
    final a = WorkerShift(key: 'morning', name: 'بەیانیان', start: '00:00', end: '23:59');
    final b = WorkerShift(key: 'evening', name: 'ئێواران', start: _hm(now.subtract(const Duration(minutes: 1))), end: _hm(now.subtract(const Duration(minutes: 2))));
    await t.pumpWidget(MaterialApp(home: Scaffold(body: DutyPanel(me: me([a, b])))));
    await t.pump();
    await t.tap(find.text('دەستپێکردنی کار'));
    await run(t, 6);
    expect(find.text('کام شەفت؟'), findsOneWidget);
    expect(duty.active, isFalse);
    await t.tap(find.text('ئێواران').last);
    await run(t);
    expect(sent.first.first['shift'], 'evening');
    await close(t);
  });

  testWidgets('one shift now: no question', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: DutyPanel(me: me(const [all])))));
    await t.pump();
    await t.tap(find.text('دەستپێکردنی کار'));
    await run(t);
    expect(find.text('کام شەفت؟'), findsNothing);
    expect(sent.first.first['shift'], 'morning');
    expect(find.textContaining('شوێنەکەت نێردرا'), findsOneWidget);
    await close(t);
  });

  testWidgets('not recorded: the button is back, the reason stays until it is read, the hours are fetched again', (t) async {
    var renewed = 0;
    server = (events) => refuse(events, 'hours');
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: me(const [all]), onRenew: () async => renewed++)));
    await t.pump();
    await t.tap(find.text('دەستپێکردنی کار'));
    await run(t);
    expect(find.textContaining('تۆمار نەکرا'), findsNWidgets(2), reason: 'the dialog and the note on the page');
    expect(renewed, 1);
    await t.tap(find.text('باشە').last);
    await run(t, 4);
    expect(find.byKey(const Key('duty-refused')), findsOneWidget);
    expect(find.text('دەستپێکردنی کار'), findsOneWidget);
    await t.tap(find.byKey(const Key('duty-refused-ok')));
    await run(t, 2);
    expect(find.byKey(const Key('duty-refused')), findsNothing);
    await close(t);
  });

  testWidgets('no GPS place yet: the worker is told to go outside', (t) async {
    place = false;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: DutyPanel(me: me(const [all])))));
    await t.pump();
    await t.tap(find.text('دەستپێکردنی کار'));
    await run(t, 30);
    expect(duty.active, isTrue);
    expect(find.textContaining('شوێنێکی کراوە'), findsOneWidget);
    expect(find.textContaining('شوێنەکەت نێردرا'), findsNothing);
    await close(t);
  });

  testWidgets('another phone: the page says that nothing is recorded', (t) async {
    server = (_) => const DutyPosted(-2);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: DutyPanel(me: me(const [all])))));
    await t.pump();
    await t.tap(find.text('دەستپێکردنی کار'));
    await run(t, 40);
    expect(find.byKey(const Key('duty-blocked')), findsOneWidget);
    expect(find.textContaining('ئینتەرنێت نییە'), findsNothing);
    await close(t);
  });
}
