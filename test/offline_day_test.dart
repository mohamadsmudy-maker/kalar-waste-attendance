// test/offline_day_test.dart
//
// 📴 ڕۆژێکی تەواو بێ ئینتەرنێت، و 🔒 قوفڵی لیستی چاودێر دوای ناردن.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('worker: a whole day without internet', () {
    final duty = DutyService.instance;
    late bool online;
    late List<String> arrived;
    late List<Map<String, dynamic>> events;
    late Map<String, int> trail;
    final (oldPost, oldUp, oldTrail, oldBattery) =
        (DutyService.poster, DutyService.uploader, DutyService.trailPoster, DutyService.batteryReader);

    void needNet() {
      if (!online) throw const SocketException('Failed host lookup');
    }

    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await duty.resetForTest();
      online = false;
      arrived = [];
      events = [];
      trail = {};
      DutyService.batteryReader = () async => null;
      DutyService.poster = (list) async {
        needNet();
        for (final e in list) {
          arrived.add('${e['kind']}');
          events.add(Map.of(e));
        }
        return DutyPosted(list.length);
      };
      DutyService.uploader = (name, path) async {
        needNet();
        arrived.add('photo');
      };
      DutyService.trailPoster = (session, points) async {
        needNet();
        // وەک سێرڤەر: دەوامی نەناسراو ← خاڵەکان فڕێ دەدات و ٠ دەگەڕێنێتەوە
        if (!events.any((e) => e['session'] == session)) return 0;
        trail[session] = (trail[session] ?? 0) + points.length;
        return points.length;
      };
    });
    tearDown(() async {
      await duty.resetForTest();
      DutyService.lateFaceScore = null;
      DutyService.poster = oldPost;
      DutyService.uploader = oldUp;
      DutyService.trailPoster = oldTrail;
      DutyService.batteryReader = oldBattery;
    });

    test('start, selfie, face score and the whole route arrive when the internet is back', () async {
      final selfie = File('${Directory.systemTemp.createTempSync().path}/s.jpg')..writeAsBytesSync([1, 2, 3]);
      var compared = 0;
      DutyService.lateFaceScore = (path) async {
        compared++;
        return 87.5;
      };
      await duty.debugStartWithoutGps('morning', workerId: 1, photoPath: selfie.path);
      for (var i = 0; i < 700; i++) {
        duty.debugTrail(1000 + i, 34.63, 45.32);
      }
      await duty.stop();
      expect(arrived, isEmpty);
      expect(compared, 0, reason: 'no attempts while offline');
      expect(duty.pending, 2);
      expect(duty.debugTrailPoints, 700);

      online = true;
      await duty.flush();
      expect(arrived, ['photo', 'start', 'end']);
      expect(events.first['face'], 87.5, reason: 'compared late: the reference photo was not on the phone');
      expect(trail.values, [700], reason: 'every point, in several parts, after the server knows the session');
      expect((duty.pending, duty.pendingPhotos, duty.debugTrailPoints), (0, 0, 0));
    });

    test('the morning route is not lost when the evening shift starts, still offline', () async {
      await duty.debugStartWithoutGps('morning', workerId: 1);
      duty.debugTrail(1, 34.63, 45.32);
      duty.debugTrail(2, 34.64, 45.32);
      await duty.stop();
      await duty.debugStartWithoutGps('evening', workerId: 1);
      duty.debugTrail(3, 34.65, 45.32);
      await duty.stop();
      online = true;
      await duty.flush();
      expect(trail.values, [2, 1]);
      expect(duty.debugTrailPoints, 0);
    });

    test('a face score made on the phone is kept as it is', () async {
      DutyService.lateFaceScore = (path) async => 10;
      final selfie = File('${Directory.systemTemp.createTempSync().path}/s.jpg')..writeAsBytesSync([1]);
      await duty.debugStartWithoutGps('morning', workerId: 1, checks: [
        {'id': 'c1', 'at': '2026-01-01T00:00:00', 'requested': ServerClock.now().toIso8601String(), 'window': 60},
      ]);
      await duty.answerCheck(selfie.path, faceScore: 91);
      online = true;
      await duty.flush();
      expect(events.firstWhere((e) => e['kind'] == 'check_reply')['face'], 91);
    });
  });

  group('clock without internet after the app was closed', () {
    tearDown(ServerClock.reset);

    test('a phone clock turned back cannot make someone earlier', () async {
      final server = DateTime.utc(2026, 12, 23, 6);
      SharedPreferences.setMockInitialValues({'clock.server': server.toIso8601String(), 'clock.skew': 0});
      ServerClock.reset();
      await ServerClock.restore();
      ServerClock.deviceNow = () => DateTime.utc(2026, 12, 23, 4);
      expect(ServerClock.now().toUtc(), server);
      expect(ServerClock.trusted, isFalse, reason: 'the office still sees it is phone time');
      ServerClock.deviceNow = () => DateTime.utc(2026, 12, 23, 9);
      expect(ServerClock.now().toUtc(), DateTime.utc(2026, 12, 23, 9));
    });

    test('a phone that is always an hour wrong is corrected', () async {
      SharedPreferences.setMockInitialValues(
          {'clock.server': DateTime.utc(2026, 12, 23, 6).toIso8601String(), 'clock.skew': -3600});
      ServerClock.reset();
      await ServerClock.restore();
      ServerClock.deviceNow = () => DateTime.utc(2026, 12, 23, 7);
      expect(ServerClock.now().toUtc(), DateTime.utc(2026, 12, 23, 8));
    });
  });

  group('supervisor list', () {
    tearDown(() {
      OfflineQueue.before = null;
      OfflineQueue.sender = null;
    });

    test('kept with its real time; replacements go first', () async {
      SharedPreferences.setMockInitialValues({});
      final order = <String>[];
      var online = false;
      OfflineQueue.before = () async {
        if (online) order.add('replacements');
        return online;
      };
      PendingSubmission? got;
      OfflineQueue.sender = (s) async {
        order.add('list');
        got = s;
        return 'ok';
      };
      final at = DateTime(2026, 12, 23, 6, 40);
      await OfflineQueue.add(PendingSubmission(
          team: 'street', shift: 'morning', absent: const [3], date: '2026-12-23', savedAt: at, trusted: true));
      expect((await OfflineQueue.find('street', 'morning', '2026-12-23'))?.absent, [3]);
      expect(await OfflineQueue.find('street', 'evening', '2026-12-23'), isNull);
      await OfflineQueue.flush();
      expect(order, isEmpty, reason: 'still offline');
      online = true;
      await OfflineQueue.flush();
      expect(order, ['replacements', 'list']);
      expect((got!.savedAt, got!.trusted), (at, true));
      expect(OfflineQueue.pending.value, 0);
    });

    test('offline the deadline still counts, and yesterday\'s «sent» does not', () {
      final s = AttStatus(
          date: DateTime(2026, 12, 22), deadline: '07:00', submittedAt: DateTime(2026, 12, 22, 6), absentCount: 4);
      final early = s.offlineAt(DateTime(2026, 12, 23, 6, 30), sameDay: false);
      expect((early.open, early.submitted, early.absentCount), (true, false, 0));
      expect(s.offlineAt(DateTime(2026, 12, 23, 7, 1), sameDay: false).open, isFalse);
      expect(s.offlineAt(DateTime(2026, 12, 22, 6, 30), sameDay: true).submitted, isTrue);
    });

    Future<void> open(WidgetTester t, {required bool sent, bool admin = false}) async {
      t.view.physicalSize = const Size(1080, 4000);
      t.view.devicePixelRatio = 2.6;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: AttendanceScreen(
          adminMode: admin,
          testData: (
            const [AttTeam(key: 'street', name: 'سەر جادە')],
            const [AttShift(key: 'morning', name: 'بەیانیان')],
            const [
              AttRosterEntry(workerId: 1, name: 'ئەحمەد', present: true),
              AttRosterEntry(workerId: 2, name: 'دانا', present: false),
            ],
          ),
          testStatus: AttStatus(
            date: DateTime(2026, 12, 23),
            now: '06:30',
            deadline: '07:00',
            submittedAt: sent ? DateTime(2026, 12, 23, 6, 20) : null,
            submittedBy: 'کاروان',
            absentCount: 1,
            totalCount: 2,
          ),
        ),
      ));
      await t.pump();
    }

    testWidgets('🔒 locked after sending, even before the deadline', (t) async {
      await open(t, sent: true);
      expect(find.text('نێردراوە و قوفڵە • بۆ هەڵەیەک دەست لە ناوەکە بدە'), findsOneWidget);
      expect(find.textContaining('ناردنەوە'), findsNothing);
      expect(find.byKey(const Key('list-locked')), findsOneWidget, reason: 'an info strip, not a faded button');
      expect(find.widgetWithText(FilledButton, 'نێردراوە و قوفڵە • بۆ هەڵەیەک دەست لە ناوەکە بدە'), findsNothing);
      expect(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'), findsNothing);
      expect(find.text('کاروان'), findsOneWidget, reason: 'who sent it');
      // دەستلێدان نیشانەکە ناگۆڕێت؛ داوای چاککردن دەکاتەوە
      await t.tap(find.text('ئەحمەد'));
      await t.pumpAndSettle();
      expect(find.textContaining('چاککردن'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('🔒 after sending: replacement is shown but locked, no transfer', (t) async {
      await open(t, sent: true);
      await t.tap(find.byTooltip('کردارەکان').last);
      await t.pumpAndSettle();
      expect(find.text('داوای چاککردن'), findsOneWidget);
      expect(find.text('لیستەکە نێردراوە، تەنها سەرپەرشتیار دەتوانێت'), findsOneWidget);
      expect(find.text('ناردن بۆ تیمێکی تر'), findsNothing);
    });

    testWidgets('before sending everything works; the admin is never locked', (t) async {
      await open(t, sent: false);
      expect(find.text('ناردن  •  1 ئامادەنەبوون لە 2'), findsOneWidget);
      await t.tap(find.text('ئەحمەد'));
      await t.pump();
      expect(find.text('ناردن  •  2 ئامادەنەبوون لە 2'), findsOneWidget);
      await t.pumpWidget(const SizedBox());
      await open(t, sent: true, admin: true);
      expect(find.textContaining('ناردنەوە'), findsOneWidget);
    });
  });
}
