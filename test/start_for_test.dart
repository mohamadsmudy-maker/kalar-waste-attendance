// test/start_for_test.dart
//
// 🤝 دەستپێکردنی کار بە مۆبایلی چاودێر یان شۆفێر، و لیستی چاودێر لەگەڵ کاتی دەستپێکردن:
// تا نیو کاتژمێر «چاوەڕێ»، دوای ئەوە لە پێشەوە ئامادەنەبوو نیشانە کراوە.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/start_flow.dart';
import 'package:kalar_waste_attendance/screens/worker/team_starts.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/outbox.dart';
import 'package:kalar_waste_attendance/services/outbox_reasons.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:kalar_waste_attendance/services/start_for.dart';
import 'package:kalar_waste_attendance/services/start_ready.dart';
import 'package:shared_preferences/shared_preferences.dart';

// یەکشەممە 6ی ئەیلوولی 2026
DateTime at(int h, int m) => DateTime(2026, 9, 6, h, m);

StartPerson person(int id, String name, {String state = 'no_account', DateTime? until}) =>
    StartPerson(workerId: id, name: name, shift: 'morning', phoneState: state, until: until ?? at(6, 0));

Position place({bool mock = false}) => Position(
      latitude: 34.63,
      longitude: 45.32,
      timestamp: DateTime.now(),
      accuracy: 8,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
      isMocked: mock,
    );

/// ئەحمەد هاتووە، کەریم مۆبایلی هەیە و هێشتا نا، ڕەسوڵ ئەپەکەی ئامادە نییە، سەلام لە مۆڵەتدایە
List<AttRosterEntry> roster() => [
      AttRosterEntry(workerId: 1, name: 'ئەحمەد', startedAt: at(5, 31), phoneState: 'ready'),
      AttRosterEntry(workerId: 2, name: 'کەریم', phoneState: 'ready', startUntil: at(6, 0)),
      AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false, phoneState: 'no_account', startUntil: at(6, 0)),
      const AttRosterEntry(workerId: 3, name: 'سەلام', onLeave: true, phoneState: 'ready'),
    ];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late List<Map<String, dynamic>> sent;
  late List<(String, Uint8List)> photos;
  late Future<String> Function(Map<String, dynamic> params) server;

  void features([Map<String, dynamic> more = const {}]) =>
      FeatureService.current.value = Features({'self_attendance': true, ...more});

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ServerClock.set(at(5, 40).toUtc());
    Outbox.memoryStore = {};
    Outbox.pending.value = 0;
    Outbox.debugSender = null;
    sent = [];
    photos = [];
    server = (_) async => 'ok';
    StartFor.poster = (p) async {
      sent.add(Map.of(p));
      return server(p);
    };
    StartFor.uploader = (path, photo) async => photos.add((path, photo));
    StartFor.loader = () async => const [];
    debugStartPhoto = () async => Uint8List.fromList([7, 7, 7]);
    debugStartPlace = () async => place();
    StartReady.debugPhone =
        () async => const StartPhone(gpsOn: true, location: LocationPermission.whileInUse, notificationsAsked: null);
    features();
  });
  tearDownAll(() {
    StartFor.poster = null;
    StartFor.uploader = null;
    StartFor.loader = null;
    StartFor.debugMobile = null;
    debugStartPhoto = null;
    debugStartPlace = null;
    StartReady.debugPhone = null;
    Outbox.memoryStore = null;
    Outbox.debugSender = null;
    Outbox.pending.value = 0;
    ServerClock.reset();
    FeatureService.current.value = const Features();
  });

  Finder says(String text) => find.textContaining(text, findRichText: true);

  group('sending', () {
    test('the photo goes into the person\'s own folder, with the time of the press', () async {
      final r = await StartFor.send(
          person: person(4, 'ڕەسوڵ'), at: at(5, 41), trusted: true, photo: Uint8List(3), lat: 34.6, lng: 45.3, accuracy: 9);
      expect(r, 'ok');
      final p = sent.single;
      expect(photos.single.$1, '4/${p['p_id']}.jpg');
      expect(p['p_photo'], photos.single.$1);
      expect(p['p_worker'], 4);
      expect(p['p_shift'], 'morning');
      expect(DateTime.parse('${p['p_at']}').toLocal(), at(5, 41));
      expect(p['p_trusted'], isTrue);
      expect((p['p_lat'], p['p_lng'], p['p_acc'], p['p_mock']), (34.6, 45.3, 9.0, false));
      expect('${p['p_device']}'.length, greaterThan(16));
    });

    test('without internet it is kept, hidden from the list of people, and sent again with the same number', () async {
      StartFor.loader = () async => [person(4, 'ڕەسوڵ'), person(5, 'حەمە')];
      server = (_) async => throw const SocketException('Failed host lookup');
      final r = await StartFor.send(person: person(4, 'ڕەسوڵ'), at: at(5, 41), trusted: true, photo: Uint8List(3));
      expect(r, 'queued');
      expect(await StartFor.waiting(), {(4, 'morning'): at(5, 41)});
      expect([for (final p in await StartFor.people()) p.workerId], [5], reason: 'nobody starts him twice');

      final op = (await Outbox.list()).single;
      expect(op.call['rpc'], 'start_for');
      expect((op.call['params'] as Map)['p_id'], sent.single['p_id']);
      expect(op.photoPath, '4/${sent.single['p_id']}.jpg');
      expect(op.photoBucket, 'selfies');

      // دوێنێ مایەوە: لیستی ئەمڕۆ ناگۆڕێت
      ServerClock.set(DateTime(2026, 9, 7, 5, 40).toUtc());
      expect(await StartFor.waiting(), isEmpty);
    });

    test('every answer of the server has its own words', () {
      final sql = File('supabase/migrations/20270314000000_phase_two.sql').readAsStringSync();
      final from = sql.indexOf('create or replace function public.start_for(');
      final body = sql.substring(from, sql.indexOf(r'end;$$;', from));
      final codes = {
        for (final line in RegExp(r'\breturn\b[^;]*;').allMatches(body))
          for (final m in RegExp(r"(?:return|then|else)\s+'([a-z_0-9]+)'").allMatches(line.group(0)!)) m.group(1)!,
      };
      expect(codes, containsAll(['late', 'hours', 'forbidden', 'other_device', 'no_photo']));
      for (final c in codes) {
        expect(StartFor.message(c), isNotNull, reason: c);
      }
    });

    test('a kept job that is refused later says why, in the words of its own part', () {
      expect(outboxReason('late', 'start_for'), contains('ئامادەنەبوو'));
      expect(outboxReason('closed', 'start_for'), contains('مانگ'));
      expect(outboxReason('closed', 'store_issue'), isNot(contains('مانگ')));
      expect(outboxReason('short', 'store_receive'), contains('مەخزەن'));
    });
  });

  group('the steps on the phone', () {
    Future<({String code, DateTime at})?> go(WidgetTester tester, StartPerson p, {bool confirm = true}) async {
      ({String code, DateTime at})? result;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await startForPerson(context, p),
              child: const Text('go'),
            ),
          ),
        ),
      ));
      await tester.tap(find.text('go'));
      await tester.pumpAndSettle();
      if (confirm) {
        await tester.tap(find.text('وێنەگرتن'));
        await tester.pumpAndSettle();
      }
      return result;
    }

    testWidgets('question, photo, place, sent', (tester) async {
      final r = await go(tester, person(4, 'ڕەسوڵ'));
      expect(r!.code, 'ok');
      expect(sent.single['p_lat'], 34.63);
      expect(photos.single.$2, [7, 7, 7]);
      expect(says('ڕەسوڵ: دەستپێکردنی کار تۆمار کرا'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: 'the waiting window is closed');
      expect(tester.takeException(), isNull);
    });

    testWidgets('after the half hour nothing is asked and nothing is sent', (tester) async {
      ServerClock.set(at(6, 1).toUtc());
      expect(await go(tester, person(4, 'ڕەسوڵ'), confirm: false), isNull);
      expect(find.text('وێنەگرتن'), findsNothing);
      expect(says('ئامادەنەبوو'), findsOneWidget);
      expect(sent, isEmpty);
    });

    testWidgets('the camera cannot be opened early and used late', (tester) async {
      debugStartPhoto = () async {
        ServerClock.set(at(6, 5).toUtc());
        return Uint8List(3);
      };
      ServerClock.set(at(5, 59).toUtc());
      expect(await go(tester, person(4, 'ڕەسوڵ')), isNull, reason: 'the photo was taken six minutes later');
      expect(sent, isEmpty);

      // وێنەیەکی ئاسایی کە چەند چرکەیەک خایاند: کاتی دەستلێدان دەمێنێت
      debugStartPhoto = () async {
        ServerClock.set(at(6, 1).toUtc());
        return Uint8List(3);
      };
      ServerClock.set(at(5, 59).toUtc());
      expect((await go(tester, person(4, 'ڕەسوڵ')))!.code, 'ok');
      expect(DateTime.parse('${sent.single['p_at']}').toLocal().difference(at(5, 59)).inSeconds, lessThan(5));
    });

    testWidgets('no photo, or a fake place: nothing is sent', (tester) async {
      debugStartPhoto = () async => null;
      expect(await go(tester, person(4, 'ڕەسوڵ')), isNull);
      expect(says('وێنەکە نەگیرا'), findsOneWidget);

      debugStartPhoto = () async => Uint8List(3);
      debugStartPlace = () async => place(mock: true);
      expect(await go(tester, person(4, 'ڕەسوڵ')), isNull);
      expect(find.text('GPSی ساختە دۆزرایەوە'), findsOneWidget);
      expect(says('بۆ سەرپەرشتیار دەردەکەوێت'), findsNothing, reason: 'it is the supervisor\'s own phone');
      expect(sent, isEmpty);
      expect(tester.takeException(), isNull);
    });

    testWidgets('without the selfie switch there is no camera', (tester) async {
      features({'checkin_selfie': false});
      debugStartPhoto = () async => fail('camera');
      await go(tester, person(4, 'ڕەسوڵ'), confirm: false);
      await tester.tap(find.text('دەستپێکردن'));
      await tester.pumpAndSettle();
      expect(sent.single['p_photo'], isNull);
      expect(photos, isEmpty);
    });

    testWidgets('the phone\'s location is off: said before any photo', (tester) async {
      StartReady.debugPhone =
          () async => const StartPhone(gpsOn: true, location: LocationPermission.denied, notificationsAsked: null);
      StartReady.debugRequestLocation = () async => LocationPermission.denied;
      addTearDown(() => StartReady.debugRequestLocation = null);
      debugStartPhoto = () async => fail('camera');
      await go(tester, person(4, 'ڕەسوڵ'));
      await tester.tap(find.byKey(const Key('start-ready-go')));
      await tester.pumpAndSettle();
      expect(says('ڕێگە بە شوێن'), findsOneWidget);
      expect(sent, isEmpty);
    });
  });

  group('the supervisor\'s list', () {
    Future<void> open(WidgetTester tester,
        {List<AttRosterEntry>? people, bool auto = false, bool admin = false, String deadline = '11:30'}) async {
      tester.view.physicalSize = const Size(1080, 5000);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: AttendanceScreen(
          adminMode: admin,
          me: const AppUser(id: 'u', phone: '', role: 'supervisor', name: 'چاودێر ئازاد'),
          testStatus: AttStatus(date: at(0, 0), now: '05:40', deadline: deadline),
          testData: (
            [AttTeam(key: 'street', name: 'سەر جادە', phoneAuto: auto)],
            const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
            people ?? roster(),
          ),
        ),
      ));
      await tester.pump();
    }

    Future<void> menu(WidgetTester tester, String name) async {
      final row = find.ancestor(of: find.text(name), matching: find.byType(ListTile));
      await tester.tap(find.descendant(of: row, matching: find.byIcon(Icons.more_vert_rounded)));
      await tester.pumpAndSettle();
    }

    testWidgets('before six: waiting, not absent; sending now is warned about', (tester) async {
      await open(tester);
      expect(says('چاوەڕێ • تا 6:00'), findsOneWidget, reason: 'only the one who has the app');
      expect(find.text('چاوەڕێ 1'), findsOneWidget);
      expect(find.text('نەهاتوون 0'), findsOneWidget);
      expect(says('ناکۆکن'), findsNothing);
      expect(says('سوورەکە'), findsNothing);
      expect(says('تا 6:00 ب.ن کاتی دەستپێکردنە'), findsOneWidget);
      expect(find.text('ناردن  •  0 ئامادەنەبوون لە 4'), findsOneWidget);

      await tester.tap(find.textContaining('ناردن  •'));
      await tester.pumpAndSettle();
      final warning = find.byKey(const Key('send-early'));
      expect(warning, findsOneWidget);
      expect(find.descendant(of: warning, matching: says('کەریم')), findsOneWidget);
      expect(find.descendant(of: warning, matching: says('ڕەسوڵ')), findsNothing, reason: 'he has no phone: the supervisor sees him');
      expect(find.descendant(of: warning, matching: says('باشترە دوای 6:00')), findsOneWidget);
      expect(find.byKey(const Key('send-late')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the list closes before six: the advice is to mark, not to wait', (tester) async {
      await open(tester, deadline: '05:45');
      await tester.tap(find.textContaining('ناردن  •'));
      await tester.pumpAndSettle();
      expect(says('باشترە دوای'), findsNothing);
      expect(says('پێش ناردن نیشانەی بکە'), findsOneWidget);
    });

    testWidgets('after six: already marked absent, taken off only when he came in time', (tester) async {
      ServerClock.set(at(6, 1).toUtc());
      await open(tester);
      expect(says('تا 6:00 ب.ن دەستی پێ نەکرد'), findsOneWidget);
      expect(find.text('نەهاتوون 1'), findsOneWidget);
      expect(find.text('ناردن  •  1 ئامادەنەبوون لە 4'), findsOneWidget);
      expect(says('ناکۆکن'), findsNothing);

      // ناردن: دەوترێت بۆچی
      await tester.tap(find.textContaining('ناردن  •'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('send-late')), findsOneWidget);
      expect(find.byKey(const Key('send-early')), findsNothing);
      await tester.tap(find.text('پاشگەزبوونەوە'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('کەریم'));
      await tester.pumpAndSettle();
      expect(find.text('کەریم لە کاتی خۆیدا هاتووە؟'), findsOneWidget);
      await tester.tap(find.text('پاشگەزبوونەوە'));
      await tester.pumpAndSettle();
      expect(find.text('ناردن  •  1 ئامادەنەبوون لە 4'), findsOneWidget);
      await tester.tap(find.text('کەریم'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('لە کاتی خۆیدا هات'));
      await tester.pumpAndSettle();
      expect(find.text('ناردن  •  0 ئامادەنەبوون لە 4'), findsOneWidget);
      expect(says('1 کەس ناکۆکن'), findsOneWidget, reason: 'the app and the supervisor say different things');
      expect(tester.takeException(), isNull);
    });

    testWidgets('start on my phone, from the person\'s sheet', (tester) async {
      await open(tester);
      await menu(tester, 'مام ڕەسوڵ');
      expect(says('تا 6:00 ب.ن'), findsWidgets);
      await tester.tap(find.text('دەستپێکردن بە مۆبایلی من'));
      await tester.pumpAndSettle();
      expect(find.text('دەستپێکردنی کار بۆ مام ڕەسوڵ؟'), findsOneWidget);
      await tester.tap(find.text('وێنەگرتن'));
      await tester.pumpAndSettle();
      expect(sent.single['p_worker'], 4);
      expect(says('هات — 5:40'), findsOneWidget);
      expect(says('بە مۆبایلی چاودێر ئازاد'), findsOneWidget);
      expect(find.text('هاتوون 2'), findsOneWidget);

      // هاتووەکە چیتر ئەم دوگمەیەی نییە
      await menu(tester, 'مام ڕەسوڵ');
      expect(find.text('دەستپێکردن بە مۆبایلی من'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a person with no phone at all is never photographed: only marked on the list', (tester) async {
      await open(tester, people: [
        AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false, phoneState: 'no_phone', startUntil: at(6, 0)),
      ]);
      await menu(tester, 'مام ڕەسوڵ');
      expect(find.text('دەستپێکردن بە مۆبایلی من'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the button is closed after six, and is not there for the admin, a computer or a switched-off feature', (tester) async {
      ServerClock.set(at(6, 1).toUtc());
      await open(tester);
      await menu(tester, 'مام ڕەسوڵ');
      expect(says('کاتی دەستپێکردن لە 6:00 ب.ن تەواو بوو'), findsWidgets);
      await tester.tap(find.text('دەستپێکردن بە مۆبایلی من'), warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(find.text('وێنەگرتن'), findsNothing);

      ServerClock.set(at(5, 40).toUtc());
      for (final (admin, computer, on) in const [(true, false, true), (false, true, true), (false, false, false)]) {
        StartFor.debugMobile = !computer;
        features({'start_by_supervisor': on});
        await open(tester, admin: admin);
        await menu(tester, 'مام ڕەسوڵ');
        expect(find.text('دەستپێکردن بە مۆبایلی من'), findsNothing, reason: '$admin $computer $on');
      }
      StartFor.debugMobile = null;
    });

    testWidgets('an automatic team: his own limit, and three answers before it, two after it', (tester) async {
      await open(tester, auto: true);
      expect(says('چاوەڕێی دوگمەی کار • تا 6:00'), findsOneWidget);
      expect(find.text('2 لە 3 هاتوون  •  1 چاوەڕێ  •  0 نەهاتوون'), findsOneWidget);
      expect(find.text('ناردن  •  0 ئامادەنەبوون لە 1'), findsOneWidget);
      await tester.tap(find.text('کەریم'));
      await tester.pumpAndSettle();
      expect(says('ئەگەر تا 6:00 ب.ن دوگمەکە دانەگرێت'), findsOneWidget);
      await tester.tap(find.text('هاتووە: بە مۆبایلی من دەستی پێ بکە'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('وێنەگرتن'));
      await tester.pumpAndSettle();
      expect(sent.single['p_worker'], 2);
      expect(find.text('3 لە 3 هاتوون  •  0 نەهاتوون'), findsOneWidget);

      ServerClock.set(at(6, 1).toUtc());
      await open(tester, auto: true);
      expect(says('تا 6:00 ب.ن دەستی پێ نەکرد'), findsOneWidget);
      expect(find.text('ناردن  •  0 ئامادەنەبوون لە 1'), findsOneWidget, reason: 'the server writes him absent, not the list');
      await tester.tap(find.text('کەریم'));
      await tester.pumpAndSettle();
      expect(find.text('هاتووە: بە مۆبایلی من دەستی پێ بکە'), findsNothing);
      expect(find.text('لە کاتی خۆیدا هات، مۆبایلەکەی کار ناکات'), findsOneWidget);
      expect(find.text('ئامادەنەبوو'), findsWidgets);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a started person without internet is kept as here', (tester) async {
      server = (_) async => 'queued';
      await open(tester);
      await menu(tester, 'مام ڕەسوڵ');
      await tester.tap(find.text('دەستپێکردن بە مۆبایلی من'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('وێنەگرتن'));
      await tester.pumpAndSettle();
      expect(says('هەڵگیرا و خۆکار دەنێردرێت'), findsOneWidget);
      expect(says('هات — 5:40'), findsOneWidget);
      expect(find.text('ناردن  •  0 ئامادەنەبوون لە 4'), findsOneWidget);
    });
  });

  group('the driver\'s card', () {
    Future<void> open(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        key: UniqueKey(),
        home: const Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: TeamStartsCard())),
      ));
      await tester.pumpAndSettle();
    }

    testWidgets('nobody left: no card', (tester) async {
      await open(tester);
      expect(find.byKey(const Key('team-starts')), findsNothing);
      // تەنها ئەوانەی کاتیان تەواو بووە
      ServerClock.set(at(6, 1).toUtc());
      StartFor.loader = () async => [person(4, 'ڕەسوڵ')];
      await open(tester);
      expect(find.byKey(const Key('team-starts')), findsNothing);
    });

    testWidgets('choose somebody, take the photo, and he leaves the list', (tester) async {
      var left = [person(4, 'ڕەسوڵ'), person(5, 'حەمە', state: 'no_photo'), person(6, 'کەریم', state: 'ready')];
      StartFor.loader = () async => left;
      await open(tester);
      expect(says('2 کەس ئەپیان ئامادە نییە'), findsOneWidget);
      await tester.tap(find.byKey(const Key('team-starts')));
      await tester.pumpAndSettle();
      expect(says('مۆبایلی هەیە'), findsOneWidget);
      expect(says('وێنەی سەرەکی نییە'), findsOneWidget);
      left = [left[1], left[2]];
      await tester.tap(find.text('ڕەسوڵ'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('وێنەگرتن'));
      await tester.pumpAndSettle();
      expect(sent.single['p_worker'], 4);
      expect(says('1 کەس ئەپیان ئامادە نییە'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    });
  });
}
