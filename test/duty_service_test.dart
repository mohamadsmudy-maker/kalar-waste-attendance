// test/duty_service_test.dart
//
// شوێنەکان بێ ئینتەرنێت ون نابن و کاتێک ئینتەرنێت گەڕایەوە دەنێردرێن.
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/device_id.dart';
import 'package:kalar_waste_attendance/services/duty_review.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/worker_notices.dart';
import 'package:kalar_waste_attendance/screens/admin/control_tab.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('phone left in one place for 20 minutes → an immediate check; walking around → none', () {
    final d = StillDetector();
    final t0 = DateTime(2026, 11, 26, 9, 0);
    const limit = Duration(minutes: 20);
    // ٢٥ خولەک لە هەمان شوێن (جیاوازیی بچووکی GPS)
    expect(d.feed(34.6300, 45.3200, 15, t0, limit), isNull);
    expect(d.feed(34.63003, 45.32002, 15, t0.add(const Duration(minutes: 10)), limit), isNull);
    expect(d.feed(34.62998, 45.31999, 15, t0.add(const Duration(minutes: 21)), limit), 21);
    expect(d.feed(34.6300, 45.3200, 15, t0.add(const Duration(minutes: 26)), limit), isNull, reason: 'once, then re-armed');
    expect(d.feed(34.6300, 45.3200, 15, t0.add(const Duration(minutes: 42)), limit), 21, reason: 'still there 20 min later');

    final w = StillDetector();
    for (var i = 0; i <= 8; i++) {
      // ٥ خولەک جارێک ١٥٠ مەتر دەجووڵێت (کرێکاری سەر جادە)
      expect(w.feed(34.63 + i * 0.00135, 45.32, 15, t0.add(Duration(minutes: 5 * i)), limit), isNull);
    }
    expect(StillDetector.distanceMeters(34.63, 45.32, 34.63135, 45.32), closeTo(150, 2));
  });

  test('an old "last known" location is never sent as the current one', () {
    final now = DateTime(2026, 11, 26, 10, 0);
    expect(DutyService.isFresh(now.subtract(const Duration(seconds: 50)), now), isTrue);
    expect(DutyService.isFresh(now.subtract(const Duration(minutes: 45)), now), isFalse,
        reason: 'location switched off at work 45 minutes ago, worker went home');
  });

  final duty = DutyService.instance;
  late List<List<Map<String, dynamic>>> sent;
  late List<String> uploaded;
  late List<int> notified;
  var online = false;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await duty.resetForTest();
    sent = [];
    uploaded = [];
    notified = [];
    online = false;
    DutyService.notifier = (window) async => notified.add(window);
    DutyService.uploader = (name, path) async {
      if (!online) throw Exception('SocketException: no internet');
      uploaded.add(name);
    };
    DutyService.poster = (events) async {
      if (!online) throw Exception('SocketException: no internet');
      sent.add(events);
      return DutyPosted(events.length);
    };
  });

  test('offline events are kept on the phone and sent later', () async {
    await duty.debugStartWithoutGps('morning');
    expect(duty.active, isTrue);
    expect(duty.pending, 1, reason: 'no internet: the start event waits');
    expect(sent, isEmpty);

    // the queue survives an app restart
    final saved = (await SharedPreferences.getInstance()).getString('duty.queue');
    expect(saved, contains('"kind":"start"'));

    online = true;
    await duty.flush();
    expect(duty.pending, 0);
    expect(sent.single.single['kind'], 'start');
    expect(sent.single.single['shift'], 'morning');
    expect(duty.lastSentAt, isNotNull);
  });

  test('battery level goes with every event (so "my battery died" can be checked)', () async {
    final old = DutyService.batteryReader;
    DutyService.batteryReader = () async => 73;
    addTearDown(() => DutyService.batteryReader = old);
    await duty.debugStartWithoutGps('morning');
    online = true;
    await duty.flush();
    expect(sent.single.single['bat'], 73);
  });

  test('no battery reading: the event is still sent, without it', () async {
    final old = DutyService.batteryReader;
    DutyService.batteryReader = () async => null;
    addTearDown(() => DutyService.batteryReader = old);
    await duty.debugStartWithoutGps('morning');
    online = true;
    await duty.flush();
    expect(sent.single.single.containsKey('bat'), isFalse);
  });

  test('the selfie waits offline and is uploaded with the start event', () async {
    final tmp = File('${Directory.systemTemp.createTempSync('selfie').path}/x.jpg')..writeAsBytesSync([1, 2, 3]);
    await duty.debugStartWithoutGps('morning', photoPath: tmp.path, workerId: 7);
    expect(duty.pendingPhotos, 1);
    expect(uploaded, isEmpty);

    online = true;
    await duty.flush();
    expect(duty.pendingPhotos, 0);
    expect(uploaded.single, matches(RegExp(r'^7/[0-9a-f-]{36}\.jpg$')));
    final start = sent.single.single;
    expect(start['kind'], 'start');
    expect(start['photo'], uploaded.single, reason: 'the server links the selfie to the session');
  });

  test('restore resumes a saved session and its queue', () async {
    SharedPreferences.setMockInitialValues({
      'duty.queue': '[{"id":"a","session":"s","kind":"track","at":"2026-11-23T03:00:00Z","lat":34.6,"lng":45.3}]',
    });
    await duty.resetForTest();
    online = true;
    await duty.restore();
    await Future<void>.delayed(Duration.zero);
    expect(sent.single.single['id'], 'a');
    expect(duty.pending, 0);
  });

  test('shift end time', () {
    final start = DateTime(2026, 11, 23, 5, 10);
    expect(DutyService.shiftEnd(const WorkerShift(key: 'm', name: 'm', start: '05:00', end: '13:00'), start),
        DateTime(2026, 11, 23, 13));
    // night shift ends the next day
    expect(DutyService.shiftEnd(const WorkerShift(key: 'n', name: 'n', start: '20:00', end: '02:00'), DateTime(2026, 11, 23, 20, 5)),
        DateTime(2026, 11, 24, 2));
    expect(DutyService.shiftEnd(const WorkerShift(key: 'x', name: 'x'), start), isNull);
  });

  test('surprise checks are spread randomly inside the working hours', () {
    final start = DateTime(2026, 11, 23, 5, 30);
    final end = DateTime(2026, 11, 23, 11, 30);
    final plan = DutyService.planChecks(start, end, 3, Random(1));
    expect(plan, hasLength(3));
    final times = [for (final c in plan) DateTime.parse(c['at'] as String)];
    expect(times, orderedEquals([...times]..sort()));
    for (final t in times) {
      expect(t.isAfter(start.add(const Duration(minutes: 15))), isTrue);
      expect(t.isBefore(end.subtract(const Duration(minutes: 14))), isTrue);
    }
    expect(DutyService.planChecks(start, start, 2, Random(1)), isEmpty, reason: 'no time left in the shift');
  });

  test('a due check notifies the worker and the selfie answers it', () async {
    online = true;
    final past = DateTime.now().subtract(const Duration(minutes: 1)).toIso8601String();
    await duty.debugStartWithoutGps('morning', workerId: 7, checks: [
      {'id': 'c1', 'at': past},
    ]);
    expect(duty.activeCheck, isNull, reason: 'not requested yet');
    await duty.debugTick(DateTime.now());
    expect(notified, [10]);
    expect(duty.activeCheck?['id'], 'c1');
    expect(duty.activeCheckDeadline!.isAfter(DateTime.now()), isTrue);

    final tmp = File('${Directory.systemTemp.createTempSync('check').path}/c.jpg')..writeAsBytesSync([1]);
    expect(await duty.answerCheck(tmp.path), isTrue);
    expect(duty.activeCheck, isNull);
    for (var i = 0; i < 50 && (duty.pending > 0 || duty.pendingPhotos > 0); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await duty.flush();
    }
    final kinds = [for (final b in sent) for (final e in b) e['kind']];
    expect(kinds, containsAllInOrder(['start', 'check_request', 'check_reply']));
    final reply = [for (final b in sent) for (final e in b) if (e['kind'] == 'check_reply') e].single;
    expect(reply['check'], 'c1');
    expect(reply['photo'], '7/check_c1.jpg');
    expect(uploaded, contains('7/check_c1.jpg'));
  });

  test('this phone keeps the same id', () async {
    final a = await DeviceId.get();
    expect(a.length, greaterThanOrEqualTo(16));
    expect(await DeviceId.get(), a);
    expect((await SharedPreferences.getInstance()).getString('device.id'), a);
  });

  test('admin switches: defaults and overrides', () {
    const f = Features();
    expect(f.randomChecks, isTrue);
    expect(f.locationInterval, const Duration(minutes: 20));
    final off = f.copyWith('random_checks', false).copyWith('location_interval', 2);
    expect(off.randomChecks, isFalse);
    expect(off.locationInterval, const Duration(minutes: 5), reason: 'clamped');
  });

  test('12-hour times', () {
    expect(attPretty('05:30'), '5:30 ب.ن');
    expect(attPretty('13:30'), '1:30 د.ن');
    expect(attPretty('00:15'), '12:15 ب.ن');
    expect(attPretty('12:00'), '12:00 د.ن');
    expect(attPretty(''), '—');
    expect(attDuration(const Duration(minutes: 135)), '2 کاتژمێر و 15 خولەک');
    expect(attDuration(const Duration(minutes: 40)), '40 خولەک');
  });

  test('the button only works during working hours', () {
    const morning = WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:30', end: '11:30');
    DutyStartResult? at(int h, int m, [WorkerShift s = morning]) => DutyService.checkHours(s, DateTime(2026, 11, 23, h, m));
    expect(at(4, 29), DutyStartResult.outsideHours, reason: 'more than an hour early');
    expect(at(4, 30), isNull, reason: 'an hour early is fine');
    expect(at(9, 0), isNull);
    expect(at(11, 29), isNull);
    expect(at(11, 30), DutyStartResult.outsideHours, reason: 'work is over');
    expect(at(22, 0), DutyStartResult.outsideHours, reason: 'not at night from home');
    const night = WorkerShift(key: 'n', name: 'شەو', start: '22:00', end: '06:00');
    expect(at(21, 30, night), isNull);
    expect(at(2, 0, night), isNull);
    expect(at(7, 0, night), DutyStartResult.outsideHours);
    expect(at(9, 0, const WorkerShift(key: 'x', name: 'x')), DutyStartResult.noHours, reason: 'no hours set: no tracking');
  });

  test('ids are UUID v4', () {
    final id = DutyService.newId();
    expect(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$').hasMatch(id), isTrue);
    expect(DutyService.newId(), isNot(id));
  });

  testWidgets('worker sees the big red button', (tester) async {
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    addTearDown(() => FeatureService.current.value = const Features());
    const me = AppUser(
      id: 'u',
      role: 'worker',
      workerId: 1,
      workerName: 'ئەحمەد',
      workerShifts: [WorkerShift(key: 'morning', name: 'شەفتی بەیانیان', start: '05:00', end: '13:00')],
      workerFaceStatus: 'approved',
    );
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    expect(find.text('دەستپێکردنی کار'), findsOneWidget);
    expect(find.text('کاتی کارکردنت'), findsOneWidget);
    expect(find.text('5:00 ب.ن'), findsOneWidget);
    expect(find.text('1:00 د.ن'), findsOneWidget);
    expect(find.text('ئەکاونتەکەم'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin control tab lists every switch', (tester) async {
    tester.view.physicalSize = const Size(1080, 26000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ControlTab())));
    await tester.pumpAndSettle();
    // 🧩 بەشەکان کارتن؛ سویچەکان لە پەڕەی هەر بەشێکدان
    expect(find.text('پشکنینی لەناکاو'), findsNothing, reason: 'no long list on the main page');
    final tiles = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('control-group-'));
    final n = tiles.evaluate().length;
    expect(n, 13);
    var switches = 0, limit = 0;
    for (var i = 0; i < n; i++) {
      await tester.tap(find.byKey(ValueKey('control-group-$i')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('control-group-page')), findsOneWidget);
      switches += find.byType(SwitchListTile).evaluate().length;
      if (find.text('دوای کاتی خۆی = ئامادەنەبوو').evaluate().isNotEmpty) {
        limit++;
        expect(find.text('30 خولەک'), findsOneWidget, reason: 'the limit has its own place, next to the rule');
        expect(find.text('50 ٪'), findsOneWidget);
      }
      if (find.text('پشکنینی لەناکاو').evaluate().isNotEmpty) {
        expect(find.text('پاشەکەوتکردن'), findsNothing, reason: 'save appears only after a change');
        await tester.tap(find.text('پشکنینی لەناکاو'));
        await tester.pump();
        expect(find.text('پاشەکەوتکردن'), findsWidgets, reason: 'save shows on the section page');
      }
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
    expect(limit, 1);
    // ٢٤ سویچی سێرڤەر + ١٠ جۆری ئاگادارکردنەوەی ئەم مۆبایلە (+ سویچی قۆناغ لە سەرەوە نییە لە پەڕەکاندا)
    // + شوێنی ناردنی ئامادەبوون + ڕاپۆرتی مانگانە + ٧ی «دەستپێکردن و ئامادەنەبوون»
    // + مۆڵەت بە ڕێگەی چاودێر + غەرامەی غیاب + ئاگادارکردنەوەی سکاڵای کارمەندان
    // + ٤ی «سکاڵا و QR ـی کەرەستە» + «سەرەتا دەوامی چاودێر»
    expect(switches + find.byType(SwitchListTile).evaluate().length, 52);
    expect(find.text('پاشەکەوتکردن'), findsOneWidget, reason: 'unsaved change still shows save on the main page');
    expect(tester.takeException(), isNull);
  });

  testWidgets('a new worker must take a reference photo first', (tester) async {
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    addTearDown(() => FeatureService.current.value = const Features());
    const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'نوێ');
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    expect(find.text('وێنەی سەرەکی'), findsOneWidget);
    expect(find.text('وێنە بگرە'), findsOneWidget);
    expect(find.text('دەستپێکردنی کار'), findsNothing, reason: 'no work before the photo is approved');
  });

  testWidgets('a pending photo waits for approval', (tester) async {
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    addTearDown(() => FeatureService.current.value = const Features());
    const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerFaceStatus: 'pending');
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    expect(find.text('چاوەڕێی پەسەندکردن'), findsOneWidget);
    expect(find.text('وێنە بگرە'), findsNothing);
  });

  testWidgets('phase 1: the worker has no work button, the supervisor records attendance', (tester) async {
    const me = AppUser(
      id: 'u',
      role: 'worker',
      workerId: 1,
      workerName: 'ئەحمەد',
      workerShifts: [WorkerShift(key: 'morning', name: 'شەفتی بەیانیان', start: '05:00', end: '13:00')],
    );
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    expect(find.textContaining('ئامادەبوونت لەلایەن چاودێرەکەتەوە تۆمار دەکرێت'), findsOneWidget);
    // دوگمەکە خۆڵەمێشییە: «بەم زووانە»
    expect(find.text('بەم زووانە'), findsOneWidget);
    await tester.tap(find.text('بەم زووانە'));
    await tester.pumpAndSettle();
    expect(find.text('بەم زووانە بەکار دەکەوێت'), findsOneWidget);
    await tester.tap(find.text('باشە'));
    await tester.pumpAndSettle();
    expect(find.text('وێنە بگرە'), findsNothing, reason: 'no reference photo needed in phase 1');
    expect(find.text('ئەکاونتەکەم'), findsOneWidget);

    FeatureService.current.value = const Features({'self_attendance': true});
    addTearDown(() => FeatureService.current.value = const Features());
    await tester.pump();
    expect(find.text('وێنە بگرە'), findsOneWidget, reason: 'admin switched to phase 2: the app updates at once');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin control tab has the phase button', (tester) async {
    tester.view.physicalSize = const Size(1080, 20000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ControlTab())));
    await tester.pumpAndSettle();
    expect(find.text('قۆناغی کار'), findsOneWidget);
    expect(find.text('قۆناغی 1: چاودێر'), findsOneWidget);
    expect(find.text('قۆناغی 2: کرێکار خۆی'), findsOneWidget);
    expect(find.textContaining('ئێستا: تەنها چاودێر'), findsOneWidget);
    final old = DutyReviewApi.ready;
    addTearDown(() => DutyReviewApi.ready = old);
    DutyReviewApi.ready = ([_]) async => const PhoneReady(people: 100, ready: 4, noPhone: 10, noAccount: 6, noPhoto: 80);
    await tester.tap(find.text('قۆناغی 2: کرێکار خۆی'));
    await tester.pumpAndSettle();
    expect(find.text('چوونە قۆناغی دووەم؟'), findsOneWidget, reason: 'asks before switching');
    expect(find.text('ئێستا 4 لە 100 کەس ئامادەن'), findsOneWidget, reason: '…and says how many can really start');
    expect(find.text('ئەوانی تر هێشتا ئامادە نین: 10 بێ مۆبایل، 6 بێ ئەکاونت، 80 بێ وێنەی سەرەکی.'), findsOneWidget);
    await tester.tap(find.text('نا'));
    await tester.pumpAndSettle();
    expect(find.textContaining('ئێستا: تەنها چاودێر'), findsOneWidget);

    // ژمارەکان نەهاتن (سێرڤەری کۆن، ئینتەرنێت): پرسیارەکە هەر دەکرێت
    DutyReviewApi.ready = ([_]) async => throw Exception('PGRST202');
    await tester.tap(find.text('قۆناغی 2: کرێکار خۆی'));
    await tester.pumpAndSettle();
    expect(find.text('چوونە قۆناغی دووەم؟'), findsOneWidget);
    expect(find.byKey(const Key('phone-ready')), findsNothing);
    await tester.tap(find.text('نا'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('the automatic switch says who stays on the supervisor\'s list, and what an absence costs', (tester) async {
    tester.view.physicalSize = const Size(1080, 20000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    final old = DutyReviewApi.ready;
    addTearDown(() {
      DutyReviewApi.ready = old;
      FeatureService.current.value = const Features();
    });
    DutyReviewApi.ready = ([_]) async => const PhoneReady(people: 10, ready: 8, noPhoto: 2);
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: ControlTab())));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('phone-auto-switch')));
    await tester.pumpAndSettle();
    expect(find.text('ئامادەبوونی خۆکار بە دوگمەی کار؟'), findsOneWidget);
    expect(find.textContaining('مووچەی ئەو ڕۆژەی پێ نادرێت'), findsOneWidget);
    expect(find.text('ئێستا 8 لە 10 کەس ئامادەن'), findsOneWidget);
    expect(find.text('ئەوانی تر لە لیستی چاودێردا دەمێننەوە: 2 بێ وێنەی سەرەکی.'), findsOneWidget);
    await tester.tap(find.text('نا'));
    await tester.pumpAndSettle();
    expect(FeatureService.current.value.phoneAutoAttendance, isFalse);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pilot: a worker in a phase-2 team gets the work button while others are in phase 1', (tester) async {
    const me = AppUser(
      id: 'u',
      role: 'worker',
      workerId: 1,
      workerName: 'ئەحمەد',
      selfAttendance: true,
      workerShifts: [WorkerShift(key: 'morning', name: 'شەفتی بەیانیان', start: '05:00', end: '13:00')],
      workerFaceStatus: 'approved',
    );
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    expect(find.text('دەستپێکردنی کار'), findsOneWidget);
    expect(find.text('ئامادەبوونت لەلایەن چاودێرەکەتەوە تۆمار دەکرێت'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phase 1: the worker sees the days they were marked absent or fined, with the reason', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final old = WorkerNotices.loader;
    WorkerNotices.loader = () async => [
          WorkerNotice(kind: 'fine', date: DateTime(2026, 11, 26), title: 'هێلەک لەبەر نەکردن', amount: 5000,
              shiftName: 'بەیانیان', at: DateTime(2026, 11, 26, 8)),
          WorkerNotice(kind: 'absent', date: DateTime(2026, 11, 25), title: 'زوو ڕۆیشتەوە — نەخۆش بوو',
              shiftName: 'بەیانیان', at: DateTime(2026, 11, 25, 9)),
        ];
    addTearDown(() {
      WorkerNotices.loader = old;
      WorkerNotices.current.value = null;
    });
    const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد');
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    await tester.pump();
    expect(find.text('ئامادەنەبوون و لێبڕینەکانت (30 ڕۆژی ڕابردوو)'), findsOneWidget);
    expect(find.text('لێبڕین: هێلەک لەبەر نەکردن'), findsOneWidget);
    expect(find.text('ئامادەنەبوون: زوو ڕۆیشتەوە — نەخۆش بوو'), findsOneWidget);
    expect(find.text('25/11/2026 — بەیانیان'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });

  test('notice lines for the phone notification', () {
    final f = WorkerNotice(kind: 'fine', date: DateTime(2026, 11, 26), title: 'کەم و کوڕی کار', amount: 10000, at: DateTime(2026));
    final a = WorkerNotice(kind: 'absent', date: DateTime(2026, 11, 26), title: 'ئامادەنەبوون', shiftName: 'بەیانیان', at: DateTime(2026));
    expect(f.line, startsWith('لێبڕین 2026-11-26: کەم و کوڕی کار'));
    expect(a.line, 'ئامادەنەبوون 2026-11-26 — بەیانیان');
    expect(f.key, isNot(a.key));
  });

  testWidgets('phase 1: the worker sees today big — absent with the reason — and can call the supervisor', (tester) async {
    final oldT = TodayCard.loader, oldS = TodayCard.supervisorsLoader;
    TodayCard.loader = () async => const [
          TodayStatus(shift: 'morning', shiftName: 'شەفتی بەیانیان', status: 'absent', note: 'زوو ڕۆیشتەوە'),
        ];
    TodayCard.supervisorsLoader = () async => const [('کاوە ئەحمەد', '07709990000')];
    addTearDown(() {
      TodayCard.loader = oldT;
      TodayCard.supervisorsLoader = oldS;
    });
    const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد');
    await tester.pumpWidget(const MaterialApp(home: WorkerHome(me: me)));
    await tester.pump();
    await tester.pump();
    expect(find.text('ئەمڕۆ — شەفتی بەیانیان'), findsOneWidget);
    expect(find.text('ئامادەنەبوون'), findsOneWidget);
    expect(find.text('زوو ڕۆیشتەوە'), findsOneWidget);
    expect(find.text('ئەگەر هەڵەیە، پەیوەندی بە چاودێرەکەت بکە'), findsOneWidget);
    await tester.tap(find.byTooltip('پەیوەندی بە چاودێرەکەم'));
    await tester.pumpAndSettle();
    expect(find.text('کاوە ئەحمەد'), findsOneWidget);
    expect(find.text('07709990000'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    expect(tester.takeException(), isNull);
  });
}
