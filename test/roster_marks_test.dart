// test/roster_marks_test.dart
//
// ✋ لیستی چاودێر: نیشانە نەنێردراوەکان ون نابن، ناوێکی هەڵە نیشانە ناکرێت، و ئەوەی بینرا ڕێک ئەوە دەنێردرێت.
// 🔁 جێگرەوە: هەمیشە دەزانرێت لە شوێنی کێیە، و ئەگەر خۆی «ئامادە» مابێتەوە ئاگادار دەکرێیتەوە.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/main.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/quick_search.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/services/connectivity.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:kalar_waste_attendance/services/offline_http.dart';
import 'package:kalar_waste_attendance/services/outbox.dart';
import 'package:kalar_waste_attendance/services/push_service.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:kalar_waste_attendance/widgets/refresh_bus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = 'https://x.supabase.co';

String _session() {
  String b(Map m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(days: 10)).millisecondsSinceEpoch ~/ 1000;
  return jsonEncode({
    'access_token': '${b({'alg': 'HS256', 'typ': 'JWT'})}.${b({'sub': 'u1', 'role': 'authenticated', 'exp': exp})}.c2ln',
    'expires_in': 864000,
    'refresh_token': 'r1',
    'token_type': 'bearer',
    'user': {'id': 'u1', 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-01-01T00:00:00Z'},
  });
}

/// سێرڤەرێکی بچووک کە لیست، جێگرەوە و داواکانی چاککردن لەبیری دەمێنن
class _Server {
  static const people = {
    'street': {1: 'ئەحمەد', 2: 'کەریم', 3: 'دانا', 4: 'سامان', 5: 'نەبەز'},
    'bazar': {11: 'هێمن', 12: 'بەختیار'},
  };
  static const teamNames = {'street': 'سەر جادە', 'bazar': 'ناوبازاڕ'};

  DateTime Function() now = DateTime.now;
  bool down = false;
  List<String> mine = ['street'];

  /// وەڵامی ئەم کارە ڕادەگیرێت تا [Completer] ـەکە تەواو دەبێت
  final hold = <String, Completer<void>>{};
  final sent = <String, (List<dynamic>, String)>{};
  final moves = <int, ({int worker, String to, int? replaces, String? shift})>{};
  final asked = <Map<String, dynamic>>[];
  final submits = <List<dynamic>>[];
  int _ids = 100;

  String get day => AttendanceService.ymd(now());
  static String nameOf(int id) => people.values.expand((p) => p.entries).firstWhere((e) => e.key == id).value;
  static String teamOf(int id) => people.entries.firstWhere((t) => t.value.containsKey(id)).key;

  List<Map<String, dynamic>> roster(String team, String shift) {
    Map<String, dynamic> row(int id, {String? from, String? to}) {
      // جێگرەوە: تا ئەم لیستە دەنێردرێت، ئەوەی لیستی تیمی خۆی وتوویەتی لەگەڵیدا دێت
      final absent = (sent['$day/$team/$shift'] ?? (from == null ? null : sent['$day/${teamOf(id)}/$shift']))?.$1;
      final m = moves.entries.where((e) => e.value.worker == id && (e.value.shift ?? shift) == shift).firstOrNull;
      return {
        'worker_id': id,
        'name': nameOf(id),
        'has_phone': false,
        'present': to != null || absent == null ? null : !absent.contains(id),
        'borrowed_from': from,
        'lent_to': to,
        if (m != null) ...{
          'assignment_id': m.key,
          'replaces_id': m.value.replaces,
          'replaces_name': m.value.replaces == null ? null : nameOf(m.value.replaces!),
        },
      };
    }

    String? movedTo(int id) =>
        moves.values.where((m) => m.worker == id && (m.shift ?? shift) == shift && m.to != teamOf(id)).firstOrNull?.to;
    return [
      for (final id in people[team]!.keys) row(id, to: movedTo(id) == null ? null : teamNames[movedTo(id)]),
      for (final m in moves.values)
        if (m.to == team && teamOf(m.worker) != team && (m.shift ?? shift) == shift)
          row(m.worker, from: teamNames[teamOf(m.worker)]),
    ];
  }

  Future<http.Response> call(http.Request r) async {
    final path = r.url.path.replaceFirst('/rest/v1/', '');
    await hold[path]?.future;
    if (down) throw http.ClientException('Failed host lookup', r.url);
    final p = r.body.startsWith('{') ? jsonDecode(r.body) as Map<String, dynamic> : const <String, dynamic>{};
    final team = '${p['p_team']}', shift = '${p['p_shift']}', list = sent['$day/$team/$shift'];
    if (path == 'rpc/submit_attendance') {
      submits.add(p['p_absent'] as List);
      if (list == null) sent['$day/$team/$shift'] = (p['p_absent'] as List, 'چاودێر');
    }
    if (path == 'rpc/assign_worker') {
      moves[++_ids] = (
        worker: p['p_worker'] as int,
        to: '${p['p_to_team']}',
        replaces: p['p_replaces'] as int?,
        shift: p['p_shift'] as String?,
      );
    }
    if (path == 'rpc/cancel_assignment') moves.remove(p['p_id']);
    if (path == 'rpc/request_correction') asked.add(p);
    final Object? body = switch (path) {
      'rpc/me' => {'id': 'u1', 'name': 'چاودێر', 'role': 'supervisor', 'teams': mine},
      'rpc/features' => {'app_name': 'x', 'absence_deadline': true},
      'rpc/server_clock' => {'now': now().toUtc().toIso8601String()},
      'rpc/my_teams' => [for (final k in mine) {'key': k, 'name': teamNames[k]}],
      'rpc/all_teams' => [for (final e in teamNames.entries) {'key': e.key, 'name': e.value}],
      'shifts' => [
          {'key': 'morning', 'name': 'بەیانیان'},
          {'key': 'evening', 'name': 'ئێواران'},
        ],
      'rpc/roster' => roster(team, shift),
      'rpc/available_workers' => [
          for (final t in people.keys)
            if (t != p['p_to_team'])
              for (final e in people[t]!.entries)
                {
                  'worker_id': e.key,
                  'name': e.value,
                  'team': t,
                  'team_name': teamNames[t],
                  'has_phone': false,
                  'marked': switch (sent['$day/$t/$shift']?.$1) { null => null, final a => !a.contains(e.key) },
                },
        ],
      'rpc/day_status' => {
          'date': day,
          'deadline': '23:59',
          'open': true,
          if (list != null) ...{
            'submitted_at': now().toUtc().toIso8601String(),
            'submitted_by': list.$2,
            'absent_count': list.$1.length,
            'total_count': 5,
          },
        },
      'rpc/submit_attendance' => list == null ? 'ok' : 'sent',
      'rpc/assign_worker' || 'rpc/cancel_assignment' || 'rpc/request_correction' => 'ok',
      'rpc/corrections_list' => [
          for (final (i, c) in asked.indexed)
            {
              'id': i + 1,
              'worker_id': c['p_worker'],
              'shift': c['p_shift'],
              'work_date': c['p_date'],
              'present': c['p_present'],
              'created_at': now().toUtc().toIso8601String(),
            },
        ],
      'rpc/my_send_places' => null,
      _ => <Object>[],
    };
    return http.Response(jsonEncode(body), 200,
        headers: {'content-type': 'application/json; charset=utf-8'}, request: r);
  }
}

void main() {
  var offset = Duration.zero;
  late _Server server;
  DateTime now() => DateTime.now().add(offset);

  setUp(() {
    offset = Duration.zero;
    server = _Server()..now = now;
    ServerClock.deviceNow = now;
  });
  tearDown(ServerClock.reset);

  Future<void> settle(WidgetTester t, [int n = 8]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 20)));
      await t.pump(const Duration(milliseconds: 300));
    }
    // پێوەکراوەکانی مۆبایل (ئاگادارکردنەوە، Firebase) لە تێستدا نین
    for (Object? e = t.takeException(); e != null; e = t.takeException()) {
      expect('$e', contains('MissingPluginException'));
    }
  }

  /// لە پەڕەی سەرەکییەوە بۆ لیستەکە
  Future<void> openList(WidgetTester t) async {
    await t.tap(find.byKey(const Key('open-list')));
    await settle(t, 2);
  }

  /// چاودێر چووەتە ژوورەوە و لیستی تیمەکەی لەبەردەمدایە
  Future<void> openApp(WidgetTester t) async {
    t.view.physicalSize = const Size(420, 1500);
    t.view.devicePixelRatio = 1;
    Outbox.debugRestart();
    OfflineQueue.debugRestart();
    OfflineHttpClient.memoryStore = {};
    SharedPreferences.setMockInitialValues({'sb-x-auth-token': _session()});
    await t.runAsync(() => Supabase.initialize(
          url: _url,
          publishableKey: 'anon',
          httpClient: OfflineHttpClient(MockClient(server.call)),
          authOptions: FlutterAuthClientOptions(
              localStorage: SessionStorage(_url), autoRefreshToken: false, detectSessionInUri: false),
        ));
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final phone = t.binding.defaultBinaryMessenger..setMockMethodCallHandler(gps, (_) async => 0);
    addTearDown(() async {
      t.view.reset();
      phone.setMockMethodCallHandler(gps, null);
      AppConnectivity.stop();
      OfflineCache.offline.value = false;
      await Supabase.instance.dispose();
    });
    await t.pumpWidget(const WasteAttendanceApp());
    await t.pump(const Duration(milliseconds: 4200)); // پەڕەی کردنەوە
    await settle(t, 16);
    await openList(t);
    expect(find.text('ئەحمەد'), findsOneWidget);
  }

  /// ئەپەکە دادەخرێت و دووبارە دەکرێتەوە (مۆبایلەکە هەمان مۆبایلە)
  Future<void> reopen(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await settle(t, 2);
    await t.pumpWidget(const WasteAttendanceApp());
    await t.pump(const Duration(milliseconds: 4200));
    await settle(t, 16);
    await openList(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
    while (t.takeException() != null) {}
  }

  Finder bar(int absent, [int of = 5]) => find.text('ناردن  •  $absent ئامادەنەبوون لە $of');
  Future<void> tapName(WidgetTester t, String name) async {
    await t.tap(find.text(name).first);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400)); // لێدانێکی هێمن، نەک دووانی بەدوای یەکدا
  }

  Future<void> refresh(WidgetTester t) async {
    await t.tap(find.byTooltip('نوێکردنەوە'));
    await settle(t);
  }

  /// زیادکردنی [who] لە شوێنی [whom] لە پەنجەرەی جێگرەوەوە
  Future<void> addSubstitute(WidgetTester t, String who, {String? whom}) async {
    await t.tap(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'));
    await settle(t, 4);
    if (whom != null) {
      await t.tap(find.byKey(const Key('sub-for-other')));
      await settle(t, 3);
      await t.tap(find.descendant(of: find.byType(ListTile), matching: find.text(whom)).last);
      await settle(t, 3);
    }
    await t.tap(find.text(who).last);
    await settle(t);
  }

  group('marks that are not sent yet', () {
    testWidgets('a refresh, a substitute and a transfer do not erase them', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      expect(bar(1), findsOneWidget);
      await refresh(t);
      expect(bar(1), findsOneWidget, reason: 'refresh keeps the mark');

      await addSubstitute(t, 'هێمن', whom: 'دانا');
      expect(server.moves.values.single.replaces, 3);
      expect(bar(2, 6), findsOneWidget, reason: 'کەریم stays, دانا is marked by himself');
      expect(find.text('🔁 جێگرەوەکەی: هێمن'), findsOneWidget);

      await t.tap(find.byTooltip('کردارەکان').at(3)); // سامان
      await settle(t, 3);
      await t.tap(find.text('ناردن بۆ تیمێکی تر'));
      await settle(t, 3);
      await t.tap(find.byKey(const Key('transfer-save')));
      await settle(t);
      expect(find.text('چووەتە لای ناوبازاڕ'), findsOneWidget);
      expect(bar(2), findsOneWidget);
      await close(t);
    });

    testWidgets('a name tapped while the list is loading stays marked', (t) async {
      await openApp(t);
      server.hold['rpc/roster'] = Completer();
      await t.tap(find.byTooltip('نوێکردنەوە'));
      await settle(t, 2);
      await tapName(t, 'کەریم');
      expect(bar(1), findsOneWidget);
      server.hold.remove('rpc/roster')!.complete();
      await settle(t);
      expect(bar(1), findsOneWidget);
      await close(t);
    });

    testWidgets('they come back after the app was closed, and can be wiped', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      await tapName(t, 'نەبەز');
      await reopen(t);
      expect(bar(2), findsOneWidget);
      expect(find.textContaining('نیشانە نەنێردراوەکانت ماون'), findsOneWidget);
      expect(server.submits, isEmpty, reason: 'nothing is sent by itself');

      await t.tap(find.byKey(const Key('clear-marks')));
      await settle(t, 3);
      await t.tap(find.text('سڕینەوە').last);
      await settle(t);
      expect(bar(0), findsOneWidget);
      expect(find.byKey(const Key('clear-marks')), findsNothing);
      await reopen(t);
      expect(bar(0), findsOneWidget);
      await close(t);
    });

    testWidgets('they never move to the next day', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      await t.pumpWidget(const SizedBox());
      offset = const Duration(days: 1);
      await reopen(t);
      expect(bar(0), findsOneWidget);
      await close(t);
    });

    testWidgets('each shift keeps its own', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      await t.tap(find.text('ئێواران'));
      await settle(t);
      expect(bar(0), findsOneWidget);
      await tapName(t, 'دانا');
      await tapName(t, 'سامان');
      await t.tap(find.text('بەیانیان'));
      await settle(t);
      expect(bar(1), findsOneWidget);
      await t.tap(find.text('ئێواران'));
      await settle(t);
      expect(bar(2), findsOneWidget);
      await close(t);
    });

    testWidgets('sent meanwhile from another phone: the sent list is shown and he is told', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      server.sent['${server.day}/street/morning'] = (<dynamic>[3], 'کاروان');
      await refresh(t);
      expect(find.byKey(const Key('list-locked')), findsOneWidget);
      expect(find.textContaining('لیستەکە نێردراوە (کاروان)'), findsOneWidget);
      await reopen(t);
      expect(find.byKey(const Key('list-locked')), findsOneWidget);
      expect(find.textContaining('نیشانە نەنێردراوەکانت'), findsNothing);
      await close(t);
    });
  });

  group('sending', () {
    testWidgets('exactly what the window showed is sent; nothing changes meanwhile', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      await t.tap(bar(1));
      await settle(t, 3);
      server.hold['rpc/submit_attendance'] = Completer();
      await t.tap(find.widgetWithText(FilledButton, 'ناردن'));
      await settle(t, 12);
      await tapName(t, 'سامان');
      expect(find.textContaining('لیستەکە دەنێردرێت'), findsOneWidget);
      expect(bar(1), findsOneWidget);
      server.hold.remove('rpc/submit_attendance')!.complete();
      await settle(t);
      expect(server.submits, [
        [2],
      ]);
      expect(find.byKey(const Key('list-locked')), findsOneWidget);
      await reopen(t);
      expect(find.byKey(const Key('list-locked')), findsOneWidget);
      expect(find.textContaining('نیشانە نەنێردراوەکانت'), findsNothing, reason: 'the kept marks are gone after sending');
      await close(t);
    });

    testWidgets('the internet drops right after sending: the list still says it was sent', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      await t.tap(bar(1));
      await settle(t, 3);
      server.hold['rpc/roster'] = Completer();
      await t.tap(find.widgetWithText(FilledButton, 'ناردن'));
      await settle(t, 12);
      expect(server.submits, hasLength(1));
      server.down = true;
      server.hold.remove('rpc/roster')!.complete();
      await settle(t);
      expect(find.byKey(const Key('list-locked')), findsOneWidget);
      expect(find.text('نێردراوە و قوفڵە • بۆ هەڵەیەک دەست لە ناوەکە بدە'), findsOneWidget);
      await close(t);
    });

    testWidgets('someone with a substitute is still «present»: a warning, fixed with one tap', (t) async {
      server.moves[7] = (worker: 11, to: 'street', replaces: 3, shift: 'morning');
      await openApp(t);
      expect(find.byKey(const Key('paid-twice')), findsOneWidget);
      expect(find.text('🔁 جێگرەوەکەی: هێمن — بەڵام خۆی ئامادەنەبوو نییە'), findsOneWidget);
      await t.tap(bar(0, 6));
      await settle(t, 3);
      expect(find.byKey(const Key('send-twice')), findsOneWidget);
      await t.tap(find.byKey(const Key('fix-twice')));
      await settle(t, 2);
      expect(find.byKey(const Key('send-twice')), findsNothing);
      expect(find.textContaining('ئامادەنەبوون: 1'), findsOneWidget);
      await t.tap(find.widgetWithText(FilledButton, 'ناردن'));
      await settle(t, 14);
      expect(server.submits, [
        [3],
      ]);
      await close(t);
    });

    testWidgets('after sending, a correction that was asked is written on the row', (t) async {
      server.sent['${server.day}/street/morning'] = (<dynamic>[3], 'چاودێر');
      await openApp(t);
      await tapName(t, 'کەریم');
      await settle(t, 3);
      await t.tap(find.text('بە هەڵە نیشانم کرد'));
      await settle(t, 2);
      await t.tap(find.text('ناردن بۆ سەرپەرشتیار'));
      await settle(t);
      expect(server.asked.single['p_worker'], 2);
      const line = '✏️ داوای چاککردن نێردراوە، چاوەڕێی سەرپەرشتیارە';
      expect(find.text(line), findsOneWidget);
      await reopen(t);
      expect(find.text(line), findsOneWidget, reason: 'the server remembers it');
      await tapName(t, 'کەریم');
      await settle(t, 2);
      expect(find.text('ناردن بۆ سەرپەرشتیار'), findsNothing);
      expect(server.asked, hasLength(1));
      await close(t);
    });
  });

  group('substitutes', () {
    testWidgets('someone who came after all: the substitute is asked about', (t) async {
      server.moves[7] = (worker: 11, to: 'street', replaces: 3, shift: 'morning');
      await openApp(t);
      await tapName(t, 'دانا');
      expect(bar(1, 6), findsOneWidget);

      await tapName(t, 'دانا');
      await settle(t, 2);
      await t.tap(find.text('نەهاتووە: وەک خۆی بمێنێتەوە'));
      await settle(t, 2);
      expect(bar(1, 6), findsOneWidget);

      await tapName(t, 'دانا');
      await settle(t, 2);
      await t.tap(find.text('هاتووە: جێگرەوەکەی لاببە'));
      await settle(t);
      expect(server.moves, isEmpty);
      expect(bar(0), findsOneWidget);
      expect(find.text('هێمن'), findsNothing);
      await close(t);
    });

    testWidgets('his own supervisor already sent the list: he can still be taken, and works here', (t) async {
      server.sent['${server.day}/bazar/morning'] = (<dynamic>[11], 'چاودێری بازاڕ');
      await openApp(t);
      await t.tap(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'));
      await settle(t, 4);
      expect(find.textContaining('لە لیستی چاودێرەکەیدا ئامادەیە'), findsOneWidget);
      expect(find.textContaining('چاودێرەکەی وەک نەهاتوو ناردوویەتی'), findsOneWidget);
      expect(find.textContaining('چاودێرەکەی خۆکار ئاگادار دەکرێتەوە'), findsOneWidget);
      expect(t.getTopLeft(find.text('بەختیار')).dy, lessThan(t.getTopLeft(find.text('هێمن')).dy), reason: 'those who came first');
      await t.tap(find.byKey(const Key('sub-for-nobody')));
      await settle(t, 2);
      await t.tap(find.text('هێمن')); // لەوێ نەهاتوو بوو، بەڵام ئێستا لێرەیە
      await settle(t);
      expect(server.moves.values.single.worker, 11);
      expect(bar(0, 6), findsOneWidget, reason: 'not absent here');
      await close(t);
    });

    testWidgets('a worker is taken by another team: a push refreshes the list and keeps the marks', (t) async {
      await openApp(t);
      await tapName(t, 'کەریم');
      server.moves[7] = (worker: 3, to: 'bazar', replaces: null, shift: 'morning');
      PushService.received.value++;
      await settle(t);
      expect(find.text('چووەتە لای ناوبازاڕ'), findsOneWidget);
      expect(bar(1, 4), findsOneWidget);
      await close(t);
    });

    testWidgets('nobody is added before «in whose place?» is answered', (t) async {
      await openApp(t);
      await t.tap(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'));
      await settle(t, 4);
      await t.tap(find.text('هێمن'));
      await settle(t, 3);
      expect(find.text('هێمن لە شوێنی کێ کار دەکات؟'), findsOneWidget);
      expect(server.moves, isEmpty);
      await t.enterText(find.byKey(const Key('for-search')), 'كەريم'); // ك و ي ـی عەرەبی
      await settle(t, 2);
      expect(find.descendant(of: find.byType(ListTile), matching: find.text('ئەحمەد')).hitTestable(), findsNothing);
      await t.tap(find.descendant(of: find.byType(ListTile), matching: find.text('کەریم')).last);
      await settle(t);
      expect(server.moves.values.single.replaces, 2);
      expect(bar(1, 6), findsOneWidget, reason: 'the replaced man is marked too');

      // زیادەیە: لە شوێنی کەس نییە
      await t.tap(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'));
      await settle(t, 4);
      expect(find.text('کەریم').hitTestable(), findsNothing, reason: 'he already has a substitute');
      await t.tap(find.byKey(const Key('sub-for-nobody')));
      await settle(t, 2);
      await t.tap(find.text('بەختیار'));
      await settle(t);
      expect(server.moves.values.last.replaces, isNull);
      expect(bar(1, 7), findsOneWidget);
      await close(t);
    });

    testWidgets('without internet he is in the list at once, and can be taken back', (t) async {
      await openApp(t);
      // جارێک بە ئینتەرنێت: لیستی کرێکارە بەردەستەکان لە مۆبایلەکەدا دەمێنێتەوە
      await t.tap(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'));
      await settle(t, 4);
      await t.tapAt(const Offset(200, 20));
      await settle(t, 3);
      server.down = true;
      OfflineCache.offline.value = true;

      await addSubstitute(t, 'هێمن', whom: 'دانا');
      expect(server.moves, isEmpty);
      expect(Outbox.pending.value, 1);
      expect(find.text('🔁 جێگرەوەکەی: هێمن'), findsOneWidget);
      expect(find.text('📴 کە ئینتەرنێت هات دەنێردرێت'), findsOneWidget);
      expect(bar(1, 6), findsOneWidget);

      await t.tap(find.byTooltip('کردارەکان').last);
      await settle(t, 3);
      await t.tap(find.text('هەڵوەشاندنەوەی جێگرەوە'));
      await settle(t, 3);
      await t.tap(find.text('لابردنی جێگرەوە'));
      await settle(t);
      expect(Outbox.pending.value, 0, reason: 'never reaches the server');
      expect(find.text('هێمن'), findsNothing);
      expect(bar(1), findsOneWidget);
      await close(t);
    });
  });

  group('the right name', () {
    const roster = [
      AttRosterEntry(workerId: 1, name: 'ئەحمەد'),
      AttRosterEntry(workerId: 2, name: 'کەریم'),
      AttRosterEntry(workerId: 3, name: 'دانا'),
      AttRosterEntry(workerId: 4, name: 'سامان'),
      AttRosterEntry(workerId: 5, name: 'أحمد كاكي'),
    ];
    Future<void> open(WidgetTester t, {List<AttRosterEntry> list = roster, bool admin = false}) async {
      t.view.physicalSize = const Size(400, 1100);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        home: AttendanceScreen(
          adminMode: admin,
          testData: (const [AttTeam(key: 'street', name: 'سەر جادە')], const [AttShift(key: 'morning', name: 'بەیانیان')], list),
          testStatus: AttStatus(date: DateTime(2026, 12, 23), now: '06:30', deadline: '07:00'),
        ),
      ));
      await t.pump();
    }

    testWidgets('three taps on one spot in a filter touch one person only', (t) async {
      await open(t);
      await t.tap(find.byKey(const ValueKey('stat-present')));
      await t.pumpAndSettle();
      final spot = t.getCenter(find.text('کەریم'));
      for (var i = 0; i < 3; i++) {
        await t.tapAt(spot);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      }
      expect(bar(1), findsOneWidget, reason: 'on, off, on');
      expect(find.text('دانا'), findsOneWidget);
      // کە فلتەرەکە دەگۆڕدرێت، ئینجا دەچێتە شوێنی خۆی
      final absent = find.byKey(const ValueKey('stat-absent'));
      await t.ensureVisible(absent);
      await t.pumpAndSettle();
      await t.tap(absent);
      await t.pumpAndSettle();
      expect(find.text('کەریم'), findsOneWidget);
      expect(find.text('دانا'), findsNothing);
    });

    testWidgets('a double tap marks once', (t) async {
      await open(t);
      await t.tap(find.text('کەریم'));
      await t.pump(const Duration(milliseconds: 90));
      await t.tap(find.text('کەریم'));
      await t.pump(const Duration(milliseconds: 400));
      expect(bar(1), findsOneWidget);
      // دوو کەسی جیا بە خێرایی: هەردووکیان نیشانە دەبن
      await t.tap(find.text('دانا'));
      await t.pump(const Duration(milliseconds: 60));
      await t.tap(find.text('سامان'));
      await t.pump(const Duration(milliseconds: 400));
      expect(bar(3), findsOneWidget);
    });

    testWidgets('when a warning above disappears, the second tap does not mark the next man', (t) async {
      await open(t, list: const [
        ...roster,
        AttRosterEntry(workerId: 11, name: 'هێمن', borrowedFrom: 'ناوبازاڕ', replacesId: 2, replacesName: 'کەریم', assignmentId: 7),
      ]);
      expect(find.byKey(const Key('paid-twice')), findsOneWidget);
      final spot = t.getCenter(find.text('کەریم'));
      await t.tapAt(spot);
      await t.pump(const Duration(milliseconds: 60));
      expect(find.byKey(const Key('paid-twice')), findsNothing);
      expect(t.getCenter(find.text('کەریم')).dy, lessThan(spot.dy - 20), reason: 'the names moved up');
      await t.tapAt(spot);
      await t.pump(const Duration(milliseconds: 400));
      expect(bar(1, 6), findsOneWidget);
    });

    testWidgets('search: Arabic or Kurdish letters; the mark is named and can be undone', (t) async {
      await open(t);
      final search = find.byKey(const Key('roster-search'));
      await t.enterText(search, 'ئاحمەد کاکی');
      await t.pumpAndSettle();
      expect(find.text('أحمد كاكي'), findsNothing);
      await t.enterText(search, 'احمد کاکی');
      await t.pumpAndSettle();
      await t.tap(find.text('أحمد كاكي'));
      await t.pump(const Duration(milliseconds: 400));
      expect(bar(1), findsOneWidget);
      expect(find.text('أحمد كاكي: ئامادەنەبوو'), findsOneWidget);
      await t.pump(const Duration(seconds: 1));
      await t.tap(find.text('گەڕاندنەوە'));
      await t.pumpAndSettle();
      expect(bar(0), findsOneWidget);
    });

    testWidgets('two men with one name: only the replaced one shows the substitute', (t) async {
      await open(t, list: const [
        AttRosterEntry(workerId: 1, name: 'ئاسۆ', present: false),
        AttRosterEntry(workerId: 2, name: 'ئاسۆ'),
        AttRosterEntry(workerId: 11, name: 'هێمن', borrowedFrom: 'ناوبازاڕ', replacesId: 1, replacesName: 'ئاسۆ', assignmentId: 7),
      ]);
      expect(find.text('🔁 جێگرەوەکەی: هێمن'), findsOneWidget);
      expect(find.byKey(const Key('paid-twice')), findsNothing);
    });
  });

  test('a substitute is matched by id; an older server by name', () {
    const w = AttRosterEntry(workerId: 3, name: 'دانا', present: true);
    const sub = AttRosterEntry(workerId: 11, name: 'هێمن', present: true, borrowedFrom: 'ناوبازاڕ', replacesName: 'دانا');
    expect(replacedButPresent([w, sub]).single.workerId, 3);
    expect(replacedButPresent(const [AttRosterEntry(workerId: 3, name: 'دانا', present: false), sub]), isEmpty);
    expect(replacedButPresent(const [AttRosterEntry(workerId: 3, name: 'دانا'), sub]), isEmpty, reason: 'nothing is recorded yet');
    expect(
        replacedButPresent(const [
          w,
          AttRosterEntry(workerId: 11, name: 'هێمن', present: false, borrowedFrom: 'ناوبازاڕ', replacesName: 'دانا'),
        ]),
        isEmpty,
        reason: 'the substitute did not come either');
    expect(AttRosterEntry.fromMap({'worker_id': 11, 'name': 'هێمن', 'borrowed_from': 'x', 'replaces_id': 3}).replaces(w), isTrue);
    expect(quickMatches('ئارام', 'آرام حەسەن'), isTrue);
    expect(quickMatches('مؤمن', 'مۆمن'), isTrue);
  });

  group('the office page of the day', () {
    Future<void> open(WidgetTester t, {bool phase2 = false}) async {
      final before = FeatureService.current.value;
      FeatureService.current.value = Features({'self_attendance': phase2});
      final day = DateTime(2026, 12, 23);
      debugDailyDate = day;
      debugDailyLoader = (_) async => (
            [
              AttSubmission(
                team: 'street',
                shift: 'morning',
                date: day,
                totalCount: 3,
                submittedAt: DateTime(2026, 12, 23, 6, 30),
              ),
            ],
            {
              'street/morning': const [
                AttRosterEntry(workerId: 1, name: 'ئەحمەد', present: true),
                AttRosterEntry(workerId: 3, name: 'دانا', present: true),
                AttRosterEntry(workerId: 11, name: 'هێمن', present: true, borrowedFrom: 'ناوبازاڕ', replacesId: 3, replacesName: 'دانا'),
              ],
            },
          );
      addTearDown(() {
        FeatureService.current.value = before;
        debugDailyLoader = null;
        debugDailyDate = null;
      });
      t.view.physicalSize = const Size(420, 1200);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      RefreshBus.checkDay(now());
      await t.pumpWidget(const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: AdminAttendanceScreen(
            preview: ([AttTeam(key: 'street', name: 'سەر جادە')], [AttShift(key: 'morning', name: 'بەیانیان')]),
            initialTab: 4,
          ),
        ),
      ));
      await t.pump(const Duration(milliseconds: 600));
    }

    testWidgets('names who has a substitute but was sent as present', (t) async {
      await open(t);
      expect(find.text('جێگرەوەی هەیە، بەڵام ئامادە تۆمار کراوە: دانا'), findsOneWidget);
      expect(find.textContaining('جیاوازی'), findsNothing, reason: 'workers do not press a start button in phase 1');
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('phase 2 still counts who did not press start', (t) async {
      await open(t, phase2: true);
      expect(find.textContaining('جیاوازی'), findsWidgets);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 5));
    });
  });
}
