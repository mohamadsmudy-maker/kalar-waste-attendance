// 🌅 ئەپەکە لە دوێنێوە کراوە ماوەتەوە: بەیانی لیستی ئەمڕۆ دەردەکەوێت، نەک هی دوێنێ.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/main.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/services/connectivity.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:kalar_waste_attendance/services/offline_http.dart';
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

void main() {
  var offset = Duration.zero;
  DateTime now() => DateTime.now().add(offset);

  /// ڕۆژ ← نەهاتووەکانی ئەو لیستەی نێردراوە
  final lists = <String, List<dynamic>>{};
  String today() => AttendanceService.ymd(now());

  setUp(() {
    offset = Duration.zero;
    lists.clear();
    ServerClock.deviceNow = now;
  });
  tearDown(ServerClock.reset);

  /// چاودێر چووەتە ژوورەوە؛ سێرڤەر لیستی هەر ڕۆژێک جیا دەناسێت
  Future<void> openApp(WidgetTester t) async {
    t.view.physicalSize = const Size(420, 1500);
    t.view.devicePixelRatio = 1;
    OfflineHttpClient.memoryStore = {};
    SharedPreferences.setMockInitialValues({'sb-x-auth-token': _session()});
    final server = MockClient((r) async {
      final path = r.url.path.replaceFirst('/rest/v1/', '');
      final p = r.body.startsWith('{') ? jsonDecode(r.body) as Map<String, dynamic> : const <String, dynamic>{};
      final day = today();
      if (path == 'rpc/submit_attendance') lists[day] = p['p_absent'] as List;
      final sent = lists[day];
      final Object? body = switch (path) {
        'rpc/me' => {'id': 'u1', 'name': 'چاودێر', 'role': 'supervisor', 'teams': ['street']},
        'rpc/features' => {'app_name': 'x', 'absence_deadline': true},
        'rpc/server_clock' => {'now': now().toUtc().toIso8601String()},
        'rpc/my_teams' => [
            {'key': 'street', 'name': 'سەر جادە'},
          ],
        'shifts' => [
            {'key': 'morning', 'name': 'بەیانیان'},
          ],
        'rpc/roster' => [
            for (final (i, n) in ['ئەحمەد', 'کەریم'].indexed)
              {'worker_id': i + 1, 'name': n, 'has_phone': false, if (sent != null) 'present': !sent.contains(i + 1)},
          ],
        'rpc/day_status' => {
            'date': day,
            'deadline': '23:59',
            'open': true,
            if (sent != null) ...{'submitted_at': now().toUtc().toIso8601String(), 'total_count': 2},
          },
        'rpc/submit_attendance' => 'ok',
        'rpc/my_send_places' => null,
        _ => <Object>[],
      };
      return http.Response(jsonEncode(body), 200,
          headers: {'content-type': 'application/json; charset=utf-8'}, request: r);
    });
    await t.runAsync(() => Supabase.initialize(
          url: _url,
          publishableKey: 'anon',
          httpClient: OfflineHttpClient(server),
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
  }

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

  Future<void> night(WidgetTester t) async {
    for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    offset += const Duration(days: 1);
    for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await settle(t, 14);
  }

  testWidgets('supervisor: three days without closing the app', (t) async {
    await openApp(t);
    await settle(t, 16);
    await t.tap(find.byKey(const Key('open-list')));
    await settle(t, 2);
    lists[today()] = [2];
    RefreshBus.fire();
    await settle(t);
    expect(find.textContaining('نێردراوە'), findsWidgets);

    await night(t);
    expect(find.textContaining('هێشتا نەنێردراوە'), findsWidgets, reason: 'today is a new list, not locked');
    expect(find.textContaining('ڕۆژێکی نوێیە'), findsOneWidget);

    // ڕۆژی دووەم: نیشانەیەک دادەنرێت بەڵام نانێردرێت؛ نابێت بۆ ڕۆژی سێیەم بنێردرێت
    final day2 = today();
    await t.tap(find.text('کەریم').first);
    await settle(t, 2);
    expect(find.textContaining('1 ئامادەنەبوون لە 2'), findsOneWidget);
    await night(t);
    await t.pump(const Duration(seconds: 6)); // پەیامەکەی خوارەوە دەڕوات
    await settle(t, 2);
    expect(find.textContaining('0 ئامادەنەبوون لە 2'), findsOneWidget);
    await t.tap(find.byIcon(Icons.send_rounded).last);
    await settle(t, 3);
    await t.tap(find.widgetWithText(FilledButton, 'ناردن').last);
    await settle(t);
    expect(lists.containsKey(day2), isFalse);
    expect(lists[today()], isEmpty, reason: 'the mark of the day before is gone');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
    while (t.takeException() != null) {}
  });

  testWidgets('admin: the open "today" moves to the new day, a chosen day stays', (t) async {
    final asked = <String>[];
    debugDailyLoader = (d) async {
      asked.add(AttendanceService.ymd(d));
      return (<AttSubmission>[], <String, List<AttRosterEntry>>{});
    };
    addTearDown(() => debugDailyLoader = null);
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    RefreshBus.checkDay(now()); // وەک کردنەوەی ئەپەکە
    await t.pumpWidget(const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: AdminAttendanceScreen(
          preview: ([AttTeam(key: 'street', name: 'سەر جادە')], [AttShift(key: 'morning', name: 'بەیانیان')]),
          initialTab: 4,
        ),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    final day1 = today();
    expect(asked, [day1]);
    RefreshBus.checkDay(now());
    await t.pump(const Duration(milliseconds: 300));
    expect(asked, [day1], reason: 'the same day: nothing is loaded again');

    offset = const Duration(days: 1);
    RefreshBus.checkDay(now());
    await t.pump(const Duration(milliseconds: 300));
    expect(asked, [day1, today()]);

    // سەرپەرشتیار ڕۆژێکی ڕابردووی هەڵبژاردووە: دەستی لێ نادرێت
    await t.tap(find.byTooltip('ڕۆژی پێشوو').first);
    await t.pump(const Duration(milliseconds: 300));
    offset = const Duration(days: 2);
    RefreshBus.checkDay(now());
    await t.pump(const Duration(milliseconds: 300));
    expect(asked, [day1, AttendanceService.ymd(now().subtract(const Duration(days: 1))), day1, day1]);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 5));
  });
}
