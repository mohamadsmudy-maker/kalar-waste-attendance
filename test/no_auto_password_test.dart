// 🔑 پاسۆردی هیچ کەسێک خۆکار ناگۆڕێت: کارتی QR دەستی لێ نادات، و «پاسۆردی نوێ» تەنها دوای دووپاتکردنەوە
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker_profile_screen.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final calls = <String>[];

  setUp(() {
    calls.clear();
    AccountService.debugRpc = (fn, params) async {
      calls.add(fn);
      return switch (fn) {
        'admin_qr_cards' => [
            {'worker_id': params['p_worker'], 'name': 'کرێکاری یەک', 'phone': '07500000001', 'team': 'street', 'qr': 'KWA1:abc'},
          ],
        'admin_new_password' => '482913',
        'admin_worker_account' => {'login': '07500000001', 'role': 'worker', 'device_bound': true, 'qr_at': '2027-01-01T08:00:00Z'},
        _ => throw StateError(fn),
      };
    };
  });
  tearDown(() => AccountService.debugRpc = null);

  Future<void> open(WidgetTester tester, {String role = 'worker', bool active = true}) async {
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 1,
        mode: ProfileMode.admin,
        initialTab: 3,
        teams: const [AttTeam(key: 'street', name: 'سەر جادە')],
        loader: () async =>
            (AttWorker(id: 1, team: 'street', name: 'کرێکاری یەک', phone: '07500000001', active: active), null, const <WorkerDocument>[]),
        accountLoader: () async => {'login': '07500000001', 'role': role, 'device_bound': true, 'qr_at': null},
        payLoader: () async => const [],
      ),
    ));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  testWidgets('a new QR card leaves the password alone', (tester) async {
    await open(tester);
    await tester.tap(find.text('کارتی QR ـی نوێ'));
    await tester.pumpAndSettle();
    expect(find.textContaining('پاسۆردەکەی وەک خۆی دەمێنێت'), findsOneWidget);
    expect(calls, isEmpty, reason: 'nothing before the admin confirms');
    await tester.tap(find.text('دروستکردنی کارت'));
    await tester.pumpAndSettle();
    expect(calls, contains('admin_qr_cards'));
    expect(calls, isNot(contains('admin_new_password')));
    expect(find.textContaining('پاسۆردەکەی نەگۆڕاوە'), findsOneWidget);
    expect(find.text('کۆپی'), findsNothing, reason: 'there is no password to copy');
  });

  testWidgets('a password changes only after the admin confirms', (tester) async {
    await open(tester);
    await tester.tap(find.text('پاسۆردی نوێ'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نەخێر'));
    await tester.pumpAndSettle();
    expect(calls, isEmpty);
    await tester.tap(find.text('پاسۆردی نوێ'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'گۆڕینی پاسۆرد'));
    await tester.pumpAndSettle();
    expect(calls, ['admin_new_password']);
    expect(find.text('482913'), findsOneWidget);
    expect(find.text('07500000001'), findsWidgets);
  });

  testWidgets('an admin account has no password button here, an inactive worker no card', (tester) async {
    await open(tester, role: 'admin');
    expect(find.text('پاسۆردی نوێ'), findsNothing);
    expect(find.text('کارتی QR ـی نوێ'), findsNothing);
    await tester.pumpWidget(const SizedBox());
    await open(tester, active: false);
    expect(find.text('پاسۆردی نوێ'), findsOneWidget);
    expect(find.text('کارتی QR ـی نوێ'), findsNothing);
  });

  test('a card without a password can be printed', () async {
    final a = CreatedAccount.fromMap({'worker_id': 1, 'name': 'کرێکاری یەک', 'phone': '07500000001', 'team': 'street', 'qr': 'KWA1:abc'});
    expect(a.password, isNull);
    expect(String.fromCharCodes((await AccountService.slipsPdf([a], (_) => 'سەر جادە')).take(5)), '%PDF-');
  });

  test('no screen but the two password dialogs can change a password', () {
    final uses = <String>[
      for (final f in Directory('lib').listSync(recursive: true).whereType<File>().where((f) => f.path.endsWith('.dart')))
        for (final line in f.readAsLinesSync())
          if (RegExp(r'AccountService\.newPassword\(|AttendanceService\.setPassword\(|admin_new_cards').hasMatch(line)) f.uri.pathSegments.last,
    ];
    expect(uses..sort(), ['admin_users_tab.dart', 'worker_profile_screen.dart']);
  });
}
