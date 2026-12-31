// test/request_badges_test.dart
//
// 🔢 ژمارە سوورەکانی «داواکاری»: دوای بڕیار یەکسەر کەم دەبنەوە، بێ دوگمەی نوێکردنەوە.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/connectivity.dart';
import 'package:kalar_waste_attendance/services/offline_cache.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// سێرڤەرێک کە داواکارییە چاوەڕوانەکان لەبیری دەمێنن
class _Server {
  final accounts = {'a', 'b'};
  final devices = {'d'};
  final leaves = {1};
  final swaps = {5};
  final faces = {7};
  int asks = 0;

  /// وەڵامی ئەم پرسیارەی admin_alerts ڕادەگیرێت
  final hold = <int, Completer<void>>{};

  Map<String, dynamic> get alerts => {
        'accounts': accounts.length,
        'devices': devices.length,
        'leaves': leaves.length,
        'swaps': swaps.length,
        'faces': faces.length,
      };

  Future<http.Response> call(http.Request r) async {
    final path = r.url.path.replaceFirst('/rest/v1/', '');
    final p = r.body.startsWith('{') ? jsonDecode(r.body) as Map<String, dynamic> : const <String, dynamic>{};
    Object? body;
    switch (path) {
      case 'rpc/admin_alerts':
        body = alerts;
        await hold[++asks]?.future;
      case 'rpc/all_teams':
        body = [{'key': 'street', 'name': 'سەر جادە'}];
      case 'shifts':
        body = [{'key': 'morning', 'name': 'بەیانیان'}];
      case 'rpc/account_requests':
        body = [
          for (final id in accounts)
            {
              'id': id, 'name': 'کەسی $id', 'phone': '0770', 'created_at': '2026-12-30T09:00:00Z',
              'worker_id': 3, 'worker_name': 'کەسی $id', 'worker_team': 'سەر جادە', 'worker_job': 'worker',
            },
        ];
      case 'rpc/device_requests':
        body = [
          for (final id in devices) {'id': id, 'name': 'کاوە', 'phone': '0750', 'requested_at': '2026-12-30T09:00:00Z'},
        ];
      case 'rpc/set_user_role':
        accounts.remove(p['p_user']);
        body = 'ok';
      case 'rpc/reset_device':
        devices.remove(p['p_user']);
        body = 'ok';
      case 'leaves':
        body = [
          for (final id in leaves)
            {
              'id': id, 'worker_id': 1, 'from_date': '2026-12-31', 'to_date': '2026-12-31', 'kind': 'normal',
              'status': 'pending', 'workers': {'name': 'ئەحمەد', 'team': 'street'},
            },
        ];
      case 'rpc/review_leave':
        leaves.remove(p['p_id']);
        body = 'ok';
      case 'rpc/swaps_list':
        body = [
          {
            'id': 5, 'work_date': '2026-12-31', 'driver_id': 11, 'driver': 'ئازاد', 'to_vehicle': 1, 'to_name': 'کابیسە 1',
            'status': swaps.isEmpty ? 'approved' : 'pending', 'can_decide': true,
          },
        ];
      case 'rpc/swap_decide':
        swaps.remove(p['p_id']);
        body = 'ok';
      case 'rpc/all_faces':
        body = [
          for (final id in faces) {'worker_id': id, 'name': 'دانا', 'team': 'street', 'face_ref': 'x', 'status': 'pending'},
        ];
      case 'rpc/review_face_ref':
        faces.remove(p['p_worker']);
        body = 'ok';
      default:
        body = <Object>[];
    }
    return http.Response(jsonEncode(body), 200,
        headers: {'content-type': 'application/json; charset=utf-8', 'content-range': '0-0/0'}, request: r);
  }
}

void main() {
  late _Server server;

  Future<void> settle(WidgetTester t, [int n = 6]) async {
    for (var i = 0; i < n; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 15)));
      await t.pump(const Duration(milliseconds: 200));
    }
    for (Object? e = t.takeException(); e != null; e = t.takeException()) {
      expect('$e', anyOf(contains('MissingPluginException'), contains('Binding has not')));
    }
  }

  Future<void> open(WidgetTester t) async {
    server = _Server();
    t.view.physicalSize = const Size(1536, 1400);
    t.view.devicePixelRatio = 1;
    SharedPreferences.setMockInitialValues({});
    await t.runAsync(() => Supabase.initialize(
          url: 'https://x.supabase.co',
          publishableKey: 'anon',
          httpClient: MockClient(server.call),
          authOptions: const FlutterAuthClientOptions(autoRefreshToken: false, detectSessionInUri: false),
        ));
    addTearDown(() async {
      t.view.reset();
      AppConnectivity.stop();
      OfflineCache.offline.value = false;
      await Supabase.instance.dispose();
    });
    await t.pumpWidget(const MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: AdminAttendanceScreen(initialTab: 1)),
    ));
    await settle(t, 10);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(minutes: 2));
    while (t.takeException() != null) {}
  }

  Finder tab(String label) => find.byKey(Key('sub-$label'));

  /// ژمارەی سەر تابێک (0 = هیچ)
  int badge(String label) {
    for (final e in find.descendant(of: tab(label), matching: find.byType(Text)).evaluate()) {
      final n = int.tryParse((e.widget as Text).data ?? '');
      if (n != null) return n;
    }
    return 0;
  }

  Future<void> go(WidgetTester t, String label) async {
    await t.tap(tab(label));
    await settle(t);
  }

  testWidgets('accounts and phones: the number drops with every decision', (t) async {
    await open(t);
    await go(t, 'ئەکاونت');
    expect(badge('ئەکاونت'), 3);
    await t.tap(find.byKey(const ValueKey('approve-a')));
    await settle(t);
    expect(badge('ئەکاونت'), 2);
    await t.tap(find.byKey(const ValueKey('allow-d')));
    await settle(t);
    expect(badge('ئەکاونت'), 1);
    await t.tap(find.byKey(const ValueKey('approve-b')));
    await settle(t);
    expect(find.text('هیچ داواکارییەک نییە'), findsOneWidget);
    expect(badge('ئەکاونت'), 0);
    await close(t);
  });

  testWidgets('leave, photo and vehicle swap: the same', (t) async {
    await open(t);
    expect((badge('مۆڵەت'), badge('وێنەی سەرەکی'), badge('گۆڕینی ئۆتۆمبێل')), (1, 1, 1));
    var asks = server.asks;

    await go(t, 'مۆڵەت');
    await t.tap(find.text('پەسەندکردن').first);
    await settle(t, 3);
    await t.tap(find.widgetWithText(FilledButton, 'پەسەندکردن').last);
    await settle(t);
    expect(badge('مۆڵەت'), 0);
    expect(server.asks, greaterThan(asks), reason: 'the total on «ئامار» counts leaves too');

    await go(t, 'گۆڕینی ئۆتۆمبێل');
    await t.tap(find.byKey(const Key('swap-ok-5')));
    await settle(t);
    expect(badge('گۆڕینی ئۆتۆمبێل'), 0);

    await go(t, 'وێنەی سەرەکی');
    await t.tap(find.byKey(const Key('face-open-7')));
    await settle(t);
    await t.tap(find.byKey(const Key('face-approve')));
    await settle(t);
    expect(badge('وێنەی سەرەکی'), 0);
    await close(t);
  });

  testWidgets('a late old answer does not bring the number back', (t) async {
    await open(t);
    await go(t, 'ئەکاونت');
    final late = server.hold[server.asks + 1] = Completer<void>();
    await t.tap(find.byKey(const ValueKey('approve-a'))); // وەڵامی ژمارەکە (2) ڕادەگیرێت
    await settle(t);
    await t.tap(find.byKey(const ValueKey('approve-b')));
    await settle(t);
    expect(badge('ئەکاونت'), 1);
    late.complete();
    await settle(t);
    expect(badge('ئەکاونت'), 1);
    await close(t);
  });

  testWidgets('a decision on another page counts too; nothing is asked after the panel closes', (t) async {
    await open(t);
    server.faces.clear();
    AdminAlerts.recount();
    await settle(t);
    expect(badge('وێنەی سەرەکی'), 0);
    await t.pumpWidget(const SizedBox());
    final asks = server.asks;
    AdminAlerts.recount();
    await settle(t);
    expect(server.asks, asks);
    await close(t);
  });
}
