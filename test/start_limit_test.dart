// test/start_limit_test.dart
//
// ⏰ نیو کاتژمێر دوای سەرەتای کار دوگمەکە دادەخرێت و ئەو کەسە بە ئامادەنەبوو دەژمێردرێت؛
// پێش ئەوە کاتی ماوە دەبینێت، و بیرخستنەوەی بۆ دێت (بێ ئینتەرنێتیش).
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
import 'package:kalar_waste_attendance/services/start_reminders.dart';
import 'package:kalar_waste_attendance/services/supervisor_reminders.dart' show PlannedReminder;
import 'package:shared_preferences/shared_preferences.dart';

// یەکشەممە 6ی ئەیلوولی 2026
DateTime at(int h, int m, [int day = 6]) => DateTime(2026, 9, day, h, m);
String day(int d) => '2026-09-${'$d'.padLeft(2, '0')}';

const morning = WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:30', end: '11:30');
const evening = WorkerShift(key: 'evening', name: 'ئێواران', start: '13:00', end: '16:00');
const night = WorkerShift(key: 'night', name: 'شەو', start: '20:00', end: '04:00');

Map<String, dynamic> start(int d, WorkerShift s, DateTime from, DateTime to, {DateTime? until, bool started = false}) => {
      'day': day(d),
      'shift': s.key,
      'name': s.name,
      'at': from.toUtc().toIso8601String(),
      'end': to.toUtc().toIso8601String(),
      'until': until?.toUtc().toIso8601String(),
      'started': started,
    };

/// وەڵامی سێرڤەر بۆ ڕۆژانی 5 تا 13
Map<String, dynamic> week(List<Map<String, dynamic>> starts, {int late = 30}) =>
    {'from': day(5), 'to': day(13), 'late': late, 'starts': starts};

Map<String, dynamic> m6({DateTime? until, bool started = false}) =>
    start(6, morning, at(5, 30), at(11, 30), until: started ? null : (until ?? at(6, 0)), started: started);
Map<String, dynamic> e6() => start(6, evening, at(13, 0), at(16, 0), until: at(13, 30));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final duty = DutyService.instance;
  final phone = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const gps = MethodChannel('flutter.baseflow.com/geolocator');
  const streams = [
    EventChannel('flutter.baseflow.com/geolocator_updates'),
    EventChannel('flutter.baseflow.com/geolocator_service_updates'),
  ];
  late List<Map<String, dynamic>> sent;
  late List<List<PlannedReminder>> reminders;
  late DutyPosted Function(List<Map<String, dynamic>> events) server;
  final old = (DutyService.poster, DutyService.batteryReader, DutyService.awayNotifier, DutyService.refusedNotifier, TodayCard.loader, MyStarts.loader);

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
    ServerClock.set(at(5, 0).toUtc());
    MyStarts.current.value = null;
    MyStarts.loader = () async => week([m6()]);
    TodayCard.loader = () async => const [];
    sent = [];
    reminders = [];
    StartReminders.resetForTest();
    StartReminders.setter = (list) async => reminders.add(list);
    server = (events) => DutyPosted(events.length);
    DutyService.poster = (events) async {
      sent.addAll([for (final e in events) Map.of(e)]);
      return server(events);
    };
    DutyService.batteryReader = () async => null;
    DutyService.awayNotifier = (_) async {};
    DutyService.refusedNotifier = () async {};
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
    TodayCard.loader = old.$5;
    MyStarts.loader = old.$6;
    StartReminders.resetForTest();
    MyStarts.current.value = null;
    ServerClock.reset();
    phone.setMockMethodCallHandler(gps, null);
    for (final c in streams) {
      phone.setMockStreamHandler(c, null);
    }
    FeatureService.current.value = const Features({});
  });

  void answer(List<Map<String, dynamic>> starts, {int late = 30}) =>
      MyStarts.current.value = MyStarts.fromMap(week(starts, late: late));
  StartWindow? win(WorkerShift s, DateTime now, {String job = 'worker'}) => MyStarts.window(s, job: job, at: now);

  group('the limit', () {
    test('until half an hour after the start, from an hour before it to the end of the shift', () {
      answer([m6(), e6()]);
      expect(win(morning, at(4, 29)), isNull, reason: 'too early: not the working time yet');
      expect(win(morning, at(4, 30))!.until, at(6, 0));
      expect(win(morning, at(5, 59))!.closed(at(5, 59)), isFalse);
      expect(win(morning, at(6, 0))!.closed(at(6, 0)), isFalse);
      expect(win(morning, at(6, 1))!.closed(at(6, 1)), isTrue);
      expect(win(morning, at(11, 29))!.closed(at(11, 29)), isTrue);
      expect(win(morning, at(11, 30)), isNull, reason: 'the shift is over');
      expect(win(evening, at(13, 10))!.closed(at(13, 10)), isFalse);
      expect(win(morning, at(6, 1), job: 'driver')!.closed(at(6, 1)), isTrue);
    });

    test('the server decides: another vehicle later, a decision of the admin, already started', () {
      answer([m6(until: at(7, 30))]);
      expect(win(morning, at(7, 20))!.closed(at(7, 20)), isFalse);
      answer([start(6, morning, at(5, 30), at(11, 30))]);
      expect(win(morning, at(9, 0)), isNull);
      answer([m6(started: true)]);
      expect(win(morning, at(9, 0)), isNull);
    });

    test('a day off or a day of leave is not in the answer: no limit', () {
      answer([start(7, morning, at(5, 30, 7), at(11, 30, 7), until: at(6, 0, 7))]);
      expect(win(morning, at(9, 0)), isNull);
      expect(win(morning, at(9, 0, 7))!.closed(at(9, 0, 7)), isTrue);
    });

    test('nobody else has a limit: the switch is off, supervisors, a shift of a team in phase 1', () {
      answer([m6()]);
      expect(win(morning, at(9, 0), job: 'supervisor'), isNull);
      expect(win(morning, at(9, 0), job: ''), isNull);
      expect(MyStarts.window(const WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:30', end: '11:30', self: false), job: 'worker', at: at(9, 0)), isNull);
      features({'late_is_absent': false});
      expect(win(morning, at(9, 0)), isNull);
    });

    test('no answer yet: the hours of the shift itself; on a Friday the phone cannot know', () {
      expect(win(morning, at(5, 50))!.until, at(6, 0));
      expect(win(morning, at(9, 0))!.closed(at(9, 0)), isTrue);
      expect(win(morning, at(9, 0, 4)), isNull, reason: '4 September 2026 is a Friday');
      features({'late_minutes': 45});
      expect(win(morning, at(6, 10))!.until, at(6, 15));
      answer([m6()]);
      expect(win(morning, at(9, 0, 20))!.closed(at(9, 0, 20)), isTrue, reason: 'an old answer does not cover this day');
    });

    test('a night shift keeps its limit after midnight', () {
      expect(win(night, at(1, 0, 7))!.until, at(20, 30));
      expect(DutyService.shiftStart(night, at(1, 0, 7)), at(20, 0));
      expect(DutyService.shiftStart(night, at(19, 0)), at(20, 0));
      expect(DutyService.shiftStart(night, at(18, 59)), isNull);
      expect(DutyService.shiftStart(night, at(4, 0, 7)), isNull);
      expect(DutyService.shiftStart(morning, at(4, 45)), at(5, 30));
      expect(DutyService.shiftStart(const WorkerShift(key: 'x', name: 'x'), at(9, 0)), isNull);
    });

    test('the shift was finished on this phone: he may start again', () async {
      answer([m6()]);
      await duty.start(morning, workerId: 1);
      await duty.stop();
      expect(win(morning, at(9, 0)), isNull);
      expect(win(evening, at(13, 40))?.closed(at(13, 40)) ?? false, isFalse, reason: 'not in the answer');
    });

    test('pressed in time, the selfie took a few minutes; after that nothing is recorded', () async {
      ServerClock.set(at(6, 4).toUtc());
      expect(await duty.start(morning, workerId: 1, until: at(6, 0)), DutyStartResult.ok);
      await duty.resetForTest();
      ServerClock.set(at(6, 6).toUtc());
      sent.clear();
      expect(await duty.start(morning, workerId: 1, until: at(6, 0)), DutyStartResult.tooLate);
      expect(duty.active, isFalse);
      expect(sent, isEmpty);
      expect(await duty.start(morning, workerId: 1), DutyStartResult.ok, reason: 'no limit');
    });

    test('what the server sent is kept for the time without internet; a broken answer changes nothing', () async {
      await MyStarts.load();
      expect(MyStarts.current.value!.list.single.until, at(6, 0));
      expect(MyStarts.current.value!.list.single.name, 'بەیانیان');
      MyStarts.loader = () async => throw Exception('no internet');
      await MyStarts.load();
      expect(MyStarts.current.value!.list, hasLength(1));
      MyStarts.loader = () async => null;
      await MyStarts.load();
      expect(MyStarts.current.value!.list, hasLength(1));
    });
  });

  group('reminders', () {
    String iraq(PlannedReminder r) {
      final l = r.atUtc.toLocal();
      return '${l.day} ${'${l.hour}'.padLeft(2, '0')}:${'${l.minute}'.padLeft(2, '0')}';
    }

    List<PlannedReminder> plan(List<Map<String, dynamic>> starts, DateTime now, {int late = 30}) =>
        StartReminders.plan(MyStarts.fromMap(week(starts, late: late)), now: now);

    test('15 minutes before the start, and once more before the button closes', () {
      final r = plan([m6(), e6(), start(7, morning, at(5, 30, 7), at(11, 30, 7), until: at(6, 0, 7))], at(5, 0));
      expect([for (final x in r) iraq(x)], ['6 05:15', '6 05:45', '6 12:45', '6 13:15', '7 05:15', '7 05:45']);
      expect({for (final x in r) x.id}.length, 6);
      expect(r[0].title, contains('15 خولەک'));
      expect(r[0].body, 'بەیانیان: 5:30 ب.ن. کە گەیشتیتە شوێنی ئامادەبوون، ئەپەکە بکەرەوە و «دەستپێکردنی کار» دابگرە. دوا کات: 6:00 ب.ن.');
      expect(r[1].title, contains('دەستت بە کار نەکردووە'));
      expect(r[1].body, 'تا 6:00 ب.ن کاتت هەیە. دوای ئەوە بە ئامادەنەبوو دەژمێردرێیت.');
      expect(r[2].body, contains('1:00 د.ن'));
    });

    test('nothing for what has passed or has started; the switch without the rule says nothing about absence', () {
      expect([for (final x in plan([m6(), e6()], at(5, 20))) iraq(x)], ['6 05:45', '6 12:45', '6 13:15']);
      expect([for (final x in plan([m6(started: true), e6()], at(5, 0))) iraq(x)], ['6 12:45', '6 13:15']);
      final free = plan([start(6, morning, at(5, 30), at(11, 30))], at(5, 0));
      expect([for (final x in free) iraq(x)], ['6 05:15', '6 05:45']);
      expect(free.any((x) => x.body.contains('ئامادەنەبوو') || x.body.contains('دوا کات')), isFalse);
    });

    test('another vehicle with its own time, a short limit, a long one', () {
      expect([for (final x in plan([m6(until: at(7, 30))], at(5, 0))) iraq(x)], ['6 06:45', '6 07:15']);
      expect([for (final x in plan([m6(until: at(5, 40))], at(5, 0), late: 10)) iraq(x)], ['6 05:15', '6 05:35']);
      expect([for (final x in plan([m6(until: at(9, 30))], at(5, 0), late: 240)) iraq(x)], ['6 05:15', '6 05:45']);
    });

    test('never more than the phone may hold', () {
      final many = [for (var i = 0; i < 40; i++) start(6 + i % 7, morning, at(5, 30, 6 + i % 7), at(11, 30, 6 + i % 7), until: at(6, 0, 6 + i % 7))];
      expect(plan(many, at(4, 0)), hasLength(StartReminders.maxCount));
    });

    test('set once, taken away when he starts, when the switch is off and when he signs out', () async {
      answer([m6(), start(7, morning, at(5, 30, 7), at(11, 30, 7), until: at(6, 0, 7))]);
      await StartReminders.refresh();
      expect(reminders.single, hasLength(4));
      await StartReminders.refresh();
      expect(reminders, hasLength(1), reason: 'nothing changed: the phone is not bothered');
      await duty.start(morning, workerId: 1);
      await StartReminders.refresh();
      expect([for (final r in reminders.last) iraq(r)], ['7 05:15', '7 05:45'], reason: 'tomorrow stays');
      await duty.stop();
      await StartReminders.refresh();
      expect(reminders.last, hasLength(2), reason: 'finished today');
      features({'start_reminders': false});
      await StartReminders.refresh();
      expect(reminders.last, isEmpty);
      features();
      await StartReminders.refresh();
      expect(reminders.last, hasLength(2));
      await StartReminders.refresh(ready: false);
      expect(reminders.last, isEmpty, reason: 'his photo is not approved yet: he cannot start');
      await StartReminders.refresh();
      await StartReminders.clear();
      expect(reminders.last, isEmpty);
    });
  });

  // ── لەسەر شاشە ───────────────────────────────────────────────────
  AppUser me(List<WorkerShift> shifts, {String job = 'worker'}) => AppUser(
      id: 'u', role: 'worker', workerId: 1, workerName: 'تاقیکردنەوە', workerJob: job, workerShifts: shifts, workerFaceStatus: 'approved');

  Future<void> run(WidgetTester t, [int n = 20]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester t, List<WorkerShift> shifts, DateTime now, {List<Map<String, dynamic>>? starts, String job = 'worker'}) async {
    t.view.physicalSize = const Size(400, 1500);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    ServerClock.set(now.toUtc());
    if (starts != null) {
      MyStarts.loader = () async => week(starts);
      answer(starts);
    }
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: DutyPanel(me: me(shifts, job: job))))));
    await run(t, 3);
  }

  Future<void> close(WidgetTester t) async {
    await t.runAsync(duty.resetForTest);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
  }

  final button = find.text('دەستپێکردنی کار');
  final closedButton = find.text('کاتەکە تەواو بوو');
  final closedCard = find.byKey(const Key('duty-closed'));
  final limit = find.byKey(const Key('duty-limit'));

  testWidgets('before the start: until when; after the start: how long is left', (t) async {
    await open(t, const [morning], at(5, 0), starts: [m6()]);
    expect(button, findsOneWidget);
    expect(closedCard, findsNothing);
    expect(find.descendant(of: limit, matching: find.textContaining('تا 6:00 ب.ن دەتوانیت دەست پێ بکەیت')), findsOneWidget);
    ServerClock.set(at(5, 42).toUtc());
    await t.pump(const Duration(seconds: 31));
    expect(find.descendant(of: limit, matching: find.textContaining('18 خولەک ماوە')), findsOneWidget);
    await close(t);
  });

  testWidgets('half an hour after the start: the button is closed, he is told why and whom to call', (t) async {
    await open(t, const [morning], at(6, 1), starts: [m6()]);
    expect(closedButton, findsOneWidget);
    expect(button, findsNothing);
    expect(limit, findsNothing);
    expect(find.text('ئەمڕۆ بە ئامادەنەبوو دەژمێردرێیت'), findsOneWidget);
    expect(find.textContaining('کار 5:30 ب.ن دەستی پێکرد، و تا 6:00 ب.ن'), findsOneWidget);
    expect(find.text('پەیوەندی بە چاودێرەکەم'), findsOneWidget);
    expect(find.textContaining('درەنگ'), findsNothing);
    await t.tap(closedButton);
    await run(t);
    expect(duty.active, isFalse);
    expect(sent, isEmpty);
    expect(find.textContaining('تا 6:00 ب.ن بوو'), findsOneWidget);
    await close(t);
  });

  testWidgets('the page was open when the time passed: pressing does not start', (t) async {
    await open(t, const [morning], at(5, 59), starts: [m6()]);
    expect(button, findsOneWidget);
    ServerClock.set(at(6, 1).toUtc());
    await t.tap(button);
    await run(t);
    expect(duty.active, isFalse);
    expect(sent, isEmpty);
    expect(closedCard, findsOneWidget);
    await close(t);
  });

  testWidgets('in time it starts, and the limit is gone', (t) async {
    await open(t, const [morning], at(5, 58), starts: [m6()]);
    await t.tap(button);
    await run(t);
    expect(duty.active, isTrue);
    expect(sent.first['kind'], 'start');
    expect(limit, findsNothing);
    expect(closedCard, findsNothing);
    await close(t);
  });

  testWidgets('the admin gave him another time or wrote him present: «check again» opens the button', (t) async {
    await open(t, const [morning], at(7, 5), starts: [m6()]);
    expect(closedCard, findsOneWidget);
    MyStarts.loader = () async => week([m6(until: at(7, 30))]);
    await t.tap(find.byKey(const Key('duty-recheck')));
    await run(t, 4);
    expect(closedCard, findsNothing);
    expect(button, findsOneWidget);
    expect(find.textContaining('25 خولەک ماوە'), findsOneWidget);
    await close(t);
  });

  testWidgets('one shift is closed, the other one is open: only the open one is offered', (t) async {
    const long = WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:30', end: '19:30');
    await open(t, const [long, evening], at(12, 30), starts: [start(6, long, at(5, 30), at(19, 30), until: at(6, 0)), e6()]);
    expect(closedCard, findsNothing);
    await t.tap(button);
    await run(t);
    expect(find.text('کام شەفت؟'), findsNothing);
    expect(sent.first['shift'], 'evening');
    await close(t);
  });

  testWidgets('a shift of a team in phase 1 is recorded by the supervisor', (t) async {
    const other = WorkerShift(key: 'evening', name: 'ئێواران', start: '05:00', end: '16:00', self: false);
    await open(t, const [morning, other], at(5, 40), starts: [m6()]);
    expect(find.text('چاودێرەکەت تۆماری دەکات'), findsOneWidget);
    await t.tap(button);
    await run(t);
    expect(find.text('کام شەفت؟'), findsNothing);
    expect(sent.first['shift'], 'morning');
    await close(t);
  });

  testWidgets('what the supervisor recorded today is shown', (t) async {
    TodayCard.loader = () async => [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'present')];
    await open(t, const [morning], at(8, 0), starts: [m6()]);
    expect(find.text('کاتی دەستپێکردن تەواو بوو'), findsWidgets);
    expect(find.textContaining('وەک ئامادە تۆماری کردوویت'), findsOneWidget);
    expect(find.text('ئەمڕۆ بە ئامادەنەبوو دەژمێردرێیت'), findsNothing);
    await close(t);

    TodayCard.loader = () async => [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'present', startedAt: at(5, 40), startedBy: 'چاودێری یەک')];
    await open(t, const [morning], at(8, 0), starts: [m6(started: true)]);
    expect(find.text('بەیانیان: چاودێری یەک کاتژمێر 5:40 ب.ن دەستپێکردنی کاری بۆ تۆ تۆمار کرد.'), findsOneWidget);
    expect(button, findsOneWidget, reason: 'his own phone may still record');
    await close(t);

    TodayCard.loader = () async => [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'leave')];
    await open(t, const [morning], at(8, 0), starts: []);
    expect(find.text('بەیانیان: ئەمڕۆ مۆڵەتت هەیە.'), findsOneWidget);
    expect(closedCard, findsNothing);
    await close(t);

    TodayCard.loader = () async => [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'absent')];
    await open(t, const [morning], at(5, 40), starts: [m6()]);
    expect(find.textContaining('ئەمڕۆ بە ئامادەنەبوو تۆمار کراویت'), findsOneWidget);
    await close(t);
  });

  testWidgets('a supervisor has no limit on his own button', (t) async {
    await open(t, const [morning], at(8, 0), starts: [], job: 'supervisor');
    expect(button, findsOneWidget);
    expect(limit, findsNothing);
    MyStarts.current.value = null;
    await t.pump();
    expect(closedCard, findsNothing);
    await close(t);
  });

  testWidgets('the server says it was too late (the phone''s clock or an old answer): he learns the reason', (t) async {
    server = (events) => DutyPosted(0, [
          for (final e in events) {'id': e['id'], 'kind': e['kind'], 'session': e['session'], 'reason': 'late'},
        ]);
    ServerClock.set(at(5, 50).toUtc());
    answer([m6()]);
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: me(const [morning]))));
    await run(t, 3);
    MyStarts.loader = () async => week([m6(until: at(5, 45))]);
    await t.tap(button);
    await run(t);
    expect(find.textContaining('زیاتر لە 30 خولەک دوای سەرەتای کار بوو'), findsWidgets);
    expect(duty.active, isFalse);
    await t.tap(find.text('باشە').last);
    await run(t, 4);
    expect(closedButton, findsOneWidget, reason: 'the times were fetched again');
    await close(t);
  });

  testWidgets('the home page fetches the times and sets the reminders; starting removes them', (t) async {
    MyStarts.loader = () async => week([m6()]);
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: me(const [morning]))));
    await run(t, 4);
    expect(reminders.last, hasLength(2));
    await t.tap(button);
    await run(t);
    expect(duty.active, isTrue);
    expect(reminders.last, isEmpty);
    await close(t);
  });
}
