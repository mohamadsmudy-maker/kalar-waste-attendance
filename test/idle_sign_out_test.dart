// 🔐 دەرچوونی خۆکاری سەرپەرشتیار، کاتێک پەڕەیەک لەسەر شاشەی سەرەکی کراوەیە (مۆبایل).
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/home_gate.dart';
import 'package:kalar_waste_attendance/screens/login_screen.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/services/offline_http.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _url = 'https://x.supabase.co';

String _session() {
  String b(Map m) => base64Url.encode(utf8.encode(jsonEncode(m))).replaceAll('=', '');
  final exp = DateTime.now().add(const Duration(hours: 10)).millisecondsSinceEpoch ~/ 1000;
  return jsonEncode({
    'access_token': '${b({'alg': 'HS256', 'typ': 'JWT'})}.${b({'sub': 'u1', 'role': 'authenticated', 'exp': exp})}.c2ln',
    'expires_in': 36000,
    'refresh_token': 'r1',
    'token_type': 'bearer',
    'user': {'id': 'u1', 'aud': 'authenticated', 'app_metadata': {}, 'user_metadata': {}, 'created_at': '2026-01-01T00:00:00Z'},
  });
}

void main() {
  testWidgets('phone: work in an opened page counts; after the time nothing of the admin stays', (t) async {
    final asked = <String>[];
    t.view.physicalSize = const Size(420, 900);
    t.view.devicePixelRatio = 1;
    OfflineHttpClient.memoryStore = {};
    // یەدەگی خۆکار فایل دەنووسێت؛ لێرە پێویست نییە
    SharedPreferences.setMockInitialValues({'sb-x-auth-token': _session(), 'backup.auto': false});
    final server = MockClient((r) async {
      final path = r.url.path.replaceFirst('/rest/v1/', '');
      asked.add(path);
      final Object body = switch (path) {
        'rpc/me' => {'id': 'u1', 'name': 'ئەدمین', 'role': 'admin'},
        'rpc/features' => {'app_name': 'x'},
        'rpc/server_clock' => {'now': DateTime.now().toUtc().toIso8601String()},
        'rpc/admin_alerts' => <String, dynamic>{},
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
    const files = MethodChannel('plugins.flutter.io/path_provider');
    final phone = t.binding.defaultBinaryMessenger..setMockMethodCallHandler(gps, (_) async => 0);
    phone.setMockMethodCallHandler(files, (_) async => '/tmp');
    addTearDown(() async {
      t.view.reset();
      phone.setMockMethodCallHandler(gps, null);
      phone.setMockMethodCallHandler(files, null);
      await Supabase.instance.dispose();
    });
    // پێوەکراوەکانی مۆبایل (ئاگادارکردنەوە، فایل) لە تێستدا نین
    void ignorePlugins() {
      while (t.takeException() != null) {}
    }

    await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const HomeGate()));
    await t.pump(const Duration(milliseconds: 4200)); // سپلاش
    await t.pump(const Duration(milliseconds: 600));
    await t.pump(const Duration(milliseconds: 600));
    ignorePlugins();
    Navigator.of(t.element(find.byType(AdminAttendanceScreen))).push(MaterialPageRoute<void>(
        builder: (_) => Scaffold(body: Center(child: TextButton(onPressed: () {}, child: const Text('لیستی مووچە'))))));
    await t.pump();
    await t.pump(const Duration(seconds: 1));

    // ٣٥ خولەک کار لەو پەڕەیەدا: هەر ٥ خولەک جارێک دەستی لێدەدات
    for (var i = 0; i < 7; i++) {
      await t.pump(const Duration(minutes: 5));
      ignorePlugins();
      await t.tap(find.text('لیستی مووچە'));
    }
    await t.pump(const Duration(seconds: 1));
    expect(AuthService.signedIn, isTrue, reason: 'the admin was working all the time');
    expect(find.text('لیستی مووچە'), findsOneWidget);

    // وازی لێهێنا: ٢٩ خولەک، ئاگاداری، و یەک خولەکی تر
    await t.pump(const Duration(minutes: 29));
    expect(find.textContaining('دوای یەک خولەک'), findsOneWidget, reason: 'the warning shows on the opened page');
    await t.pump(const Duration(minutes: 1));
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 30)));
      await t.pump(const Duration(milliseconds: 500));
      ignorePlugins();
    }
    expect(AuthService.signedIn, isFalse);
    expect(find.text('لیستی مووچە'), findsNothing);
    expect(find.byType(LoginScreen), findsOneWidget);
    expect(find.byType(AdminAttendanceScreen, skipOffstage: false), findsNothing);
    asked.clear();
    await t.pump(const Duration(minutes: 10));
    ignorePlugins();
    expect(asked, isEmpty, reason: 'nothing is asked from the server after sign-out');

    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 1));
    ignorePlugins();
  });
}
