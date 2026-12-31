// 📴 ئەپەکە بە تەواوی دەکرێتەوە (HomeGate) بە Supabase ـی ڕاستەقینە و سێرڤەرێکی ساختە:
// ڕۆژی یەکەم بە ئینتەرنێت؛ بەیانی بێ ئینتەرنێت و کلیلی چوونەژوورەوە بەسەرچووە.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/main.dart' show sendEverythingKept;
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/home_gate.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/services/connectivity.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:kalar_waste_attendance/services/offline_http.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = 'https://x.supabase.co';

String _jwt(DateTime exp) {
  String b(Map m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  return '${b({'alg': 'HS256', 'typ': 'JWT'})}.'
      '${b({'sub': 'u1', 'role': 'authenticated', 'exp': exp.millisecondsSinceEpoch ~/ 1000})}.c2ln';
}

String _session(DateTime exp, [String refresh = 'r1']) => jsonEncode({
      'access_token': _jwt(exp),
      'expires_in': 3600,
      'refresh_token': refresh,
      'token_type': 'bearer',
      'user': {'id': 'u1', 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-01-01T00:00:00Z'},
    });

final _expired = DateTime.now().subtract(const Duration(hours: 9));

/// بارودۆخی تۆڕ: هەیە، هیچ نییە، یان «وایفای هەیە بەڵام ئینتەرنێت نییە»
enum _Net { on, off, dead }

class _Server {
  _Server(this.me);

  /// وەڵامی rpc('me')
  final Map<String, dynamic> me;
  var net = _Net.on;
  final asked = <String>[];

  /// ئەو لیستانەی گەیشتن: (ناوەڕۆک، بە کلیلی بەسەرچوو؟)
  final lists = <(Map<String, dynamic>, bool)>[];

  static List<Map<String, dynamic>> roster(String shift) => [
        for (final (i, n) in (shift == 'morning' ? ['ئەحمەد', 'کەریم'] : ['شوان', 'هێرش']).indexed)
          {'worker_id': (shift == 'morning' ? 1 : 11) + i, 'name': n, 'has_phone': false},
      ];

  late final client = MockClient((r) async {
    if (net == _Net.off) throw const SocketException('Failed host lookup');
    if (net == _Net.dead) return Completer<http.Response>().future;
    final path = r.url.path.replaceFirst('/rest/v1/', '');
    asked.add(path);
    final p = r.body.startsWith('{') ? jsonDecode(r.body) as Map<String, dynamic> : const <String, dynamic>{};
    if (path == 'rpc/submit_attendance') {
      lists.add((p, r.headers['Authorization'] == 'Bearer ${_jwt(_expired)}'));
    }
    final Object? body = switch (path) {
      '/auth/v1/token' => jsonDecode(_session(DateTime.now().add(const Duration(hours: 1)), 'r2')),
      'rpc/me' => me,
      'rpc/features' => {'app_name': 'x'},
      'rpc/server_clock' => {'now': DateTime.now().toUtc().toIso8601String()},
      'rpc/my_today' => [
          {'shift': 'morning', 'shift_name': 'بەیانی', 'status': 'present'},
        ],
      'rpc/my_teams' => [
          {'key': 'street', 'name': 'سەر جادە'},
        ],
      'shifts' => [
          {'key': 'morning', 'name': 'بەیانیان'},
          {'key': 'evening', 'name': 'ئێواران'},
        ],
      'rpc/roster' => roster('${p['p_shift']}'),
      'rpc/day_status' => {
          'date': AttendanceService.ymd(DateTime.now()),
          'deadline': '23:59',
          'open': true,
          if (lists.isNotEmpty) 'submitted_at': DateTime.now().toUtc().toIso8601String(),
        },
      'rpc/submit_attendance' => 'ok',
      'rpc/my_send_places' => null,
      _ => <Object>[],
    };
    return http.Response(jsonEncode(body), 200, headers: {'content-type': 'application/json; charset=utf-8'}, request: r);
  });
}

void main() {
  late _Server server;

  Future<void> install(WidgetTester t, Map<String, dynamic> me) async {
    server = _Server(me);
    t.view.physicalSize = const Size(1080, 4200); // با ناوەکانیش لەسەر شاشە بن
    t.view.devicePixelRatio = 2.6;
    OfflineHttpClient.memoryStore = {};
    SharedPreferences.setMockInitialValues(
        {'sb-x-auth-token': _session(DateTime.now().add(const Duration(hours: 1)))});
    await t.runAsync(() => Supabase.initialize(
          url: _url,
          publishableKey: 'anon',
          httpClient: OfflineHttpClient(server.client),
          authOptions: FlutterAuthClientOptions(
              localStorage: SessionStorage(_url), autoRefreshToken: false, detectSessionInUri: false),
        ));
    // مۆبایلەکە مۆڵەتی شوێنی نەداوە
    const gps = MethodChannel('flutter.baseflow.com/geolocator');
    final phone = t.binding.defaultBinaryMessenger..setMockMethodCallHandler(gps, (_) async => 0);
    // وەک main
    void back() {
      if (!OfflineCache.offline.value) sendEverythingKept();
    }

    OfflineQueue.sender = AttendanceService.sendPending;
    OfflineCache.offline.addListener(back);
    addTearDown(() async {
      t.view.reset();
      phone.setMockMethodCallHandler(gps, null);
      AppConnectivity.stop();
      OfflineCache.offline.removeListener(back);
      OfflineCache.offline.value = false;
      OfflineQueue.sender = null;
      await Supabase.instance.dispose();
    });
  }

  /// ئەپەکە دەکرێتەوە و سپلاش (٤.١ چرکە) تەواو دەبێت
  Future<void> open(WidgetTester t) async {
    AppConnectivity.start(ask: () => OfflineHttpClient.ask(server.client, _url, 'anon'));
    unawaited(AppConnectivity.check());
    await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: HomeGate(key: UniqueKey())));
    await t.pump(const Duration(milliseconds: 4200));
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> close(WidgetTester t) async {
    AppConnectivity.stop();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  }

  /// شەوێک تێپەڕی: کلیلەکە بەسەرچووە و ئەپەکە هێشتا نازانێت ئینتەرنێت نییە
  Future<void> nextMorning(WidgetTester t, _Net net) async {
    server.net = net;
    OfflineCache.offline.value = false;
    await t.runAsync(() => Supabase.instance.client.auth.setInitialSession(_session(_expired)));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 4; i++) {
      await t.pump(const Duration(milliseconds: 400));
    }
  }

  testWidgets('worker: the app and every page open in the morning without internet', (t) async {
    await install(t, {
      'id': 'u1',
      'role': 'worker',
      'worker': {
        'id': 7,
        'name': 'کاروان ئەحمەد',
        'team': 'street',
        'team_name': 'سەر جادە',
        'face_status': 'approved',
        'shifts': [
          {'key': 'morning', 'name': 'بەیانی', 'start': '06:00', 'end': '13:00'},
        ],
      },
    });
    await open(t);
    expect(find.byType(WorkerHome), findsOneWidget);
    expect(find.text('ئەمڕۆ ئامادەیت'), findsOneWidget);
    // وردەکاریی مووچە نەکراوەتەوە، بەڵام پێشوەختە هێنراوە
    await t.pump(const Duration(seconds: 6));
    expect(server.asked, containsAll(['rpc/my_month', 'rpc/my_unpaid_days', 'rpc/my_send_places']));
    await close(t);

    for (final net in [_Net.off, _Net.dead]) {
      await nextMorning(t, net);
      await open(t);
      expect(find.byType(WorkerHome), findsOneWidget, reason: '$net: opens as soon as the splash ends');
      expect(OfflineCache.offline.value, isTrue);
      expect(find.text('ئەمڕۆ ئامادەیت'), findsOneWidget, reason: '$net: with its saved content');
      await t.ensureVisible(find.byKey(const Key('home-month')));
      await settle(t);
      await t.tap(find.byKey(const Key('home-month')));
      await settle(t);
      expect(find.byType(CircularProgressIndicator), findsNothing, reason: '$net: the account page opens too');
      expect(find.textContaining('نەتوانرا'), findsNothing);
      await close(t);
    }
  });

  testWidgets('the app stays in memory for days: new hours arrive when it comes back, without the splash', (t) async {
    final shift = {'key': 'morning', 'name': 'بەیانی', 'start': '06:00', 'end': '13:00'};
    await install(t, {
      'id': 'u3',
      'role': 'worker',
      'worker': {'id': 9, 'name': 'هێمن', 'team': 'street', 'team_name': 'سەر جادە', 'face_status': 'approved', 'shifts': [shift]},
    });
    await open(t);
    List<String> hours() => [for (final s in t.widget<WorkerHome>(find.byType(WorkerHome)).me.workerShifts) '${s.start}-${s.end}'];
    void toBack() {
      for (final s in const [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
    }

    void toFront() {
      for (final s in const [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        t.binding.handleAppLifecycleStateChanged(s);
      }
    }

    expect(hours(), ['06:00-13:00']);
    shift['start'] = '07:30';
    toBack();
    toFront();
    await settle(t);
    expect(hours(), ['06:00-13:00'], reason: 'a moment ago: not asked again');

    HomeGate.renewAfter = Duration.zero;
    addTearDown(() => HomeGate.renewAfter = const Duration(minutes: 10));
    toBack();
    toFront();
    await t.pump();
    expect(find.byType(SplashView), findsNothing);
    await settle(t);
    expect(hours(), ['07:30-13:00']);
    expect(find.byType(WorkerHome), findsOneWidget);

    // بێ ئینتەرنێت: ئەوەی هەیە دەمێنێتەوە
    server.net = _Net.off;
    toBack();
    toFront();
    await settle(t);
    expect(hours(), ['07:30-13:00']);
    await close(t);
  });

  testWidgets('supervisor: takes and sends the list without internet; it arrives by itself later', (t) async {
    await install(t, {
      'id': 'u2', // کەسێکی تر: پێشخستن بەپێی کەس دەژمێردرێت
      'name': 'چیا',
      'role': 'supervisor',
      'teams': ['street'],
    });
    await open(t);
    expect(find.text('ئەحمەد'), findsNothing, reason: 'the home page first; the list is behind its button');
    await t.tap(find.byKey(const Key('open-list')));
    await settle(t);
    expect(find.text('ئەحمەد'), findsOneWidget);
    await t.pump(const Duration(seconds: 6)); // شەفتی ئێواران پێشوەختە دێت، بێ ئەوەی کرابێتەوە
    await close(t);

    // لیستەکان هی دوێنێن
    final p = await SharedPreferences.getInstance();
    final today = AttendanceService.ymd(DateTime.now());
    final yesterday = AttendanceService.ymd(DateTime.now().subtract(const Duration(days: 1)));
    for (final k in p.getKeys().where((k) => k.startsWith('cache.')).toList()) {
      await p.setString(k, p.getString(k)!.replaceAll('"day":"$today"', '"day":"$yesterday"'));
    }

    await nextMorning(t, _Net.dead);
    await open(t);
    expect(find.byType(AttendanceScreen), findsOneWidget);
    await t.tap(find.text('ئێواران'));
    await settle(t);
    await t.tap(find.byKey(const Key('open-list')));
    await settle(t);
    expect(find.text('هێرش'), findsOneWidget, reason: 'a list that was never opened before');
    await t.tap(find.text('هێرش'));
    await settle(t);
    await t.tap(find.textContaining('ناردن').last);
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'ناردن'));
    await settle(t);
    await t.pump(const Duration(seconds: 3));
    expect(OfflineQueue.pending.value, 1, reason: 'kept on the phone');
    expect(server.lists, isEmpty);

    server.net = _Net.on;
    // هیچ دەستلێدانێک نییە
    var waited = 0;
    while (OfflineCache.offline.value && waited < 60) {
      await t.pump(const Duration(seconds: 1));
      waited++;
    }
    expect(waited, lessThanOrEqualTo(31));
    await settle(t);
    expect(OfflineQueue.pending.value, 0);
    final (list, oldKey) = server.lists.single;
    expect((list['p_shift'], '${list['p_absent']}', list['p_date'], oldKey), ('evening', '[12]', today, false));
    expect(list['p_at'], isNotNull, reason: 'the time it was really sent');
    expect(Supabase.instance.client.auth.currentSession!.refreshToken, 'r2');
    await close(t);
  });
}
