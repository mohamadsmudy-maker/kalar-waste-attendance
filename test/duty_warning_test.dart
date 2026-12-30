// ⚠️ لە کاتی دەوامدا: ئاگاداری بۆ داخستنی ئەپ، کوژاندنەوەی GPS و دەرچوون
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';

const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد', workerFaceStatus: 'approved');

void main() {
  final warning = find.byKey(const Key('duty-stay-warning'));

  testWidgets('before starting there is no warning', (t) async {
    SharedPreferences.setMockInitialValues({});
    await DutyService.instance.resetForTest();
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: DutyPanel(me: me))));
    expect(warning, findsNothing);
    expect(find.byKey(const Key('duty-badge')), findsNothing, reason: 'not before starting');
  });

  testWidgets('on duty: closing the app, GPS off or signing out = absent for the day', (t) async {
    SharedPreferences.setMockInitialValues({});
    final (oldPoster, oldBattery) = (DutyService.poster, DutyService.batteryReader);
    DutyService.poster = (events) async => DutyPosted(events.length);
    DutyService.batteryReader = () async => null;
    addTearDown(() {
      DutyService.poster = oldPoster;
      DutyService.batteryReader = oldBattery;
    });
    final duty = DutyService.instance;
    await duty.resetForTest();
    await t.runAsync(() => duty.debugStartWithoutGps('morning', workerId: 1));
    t.view.physicalSize = const Size(360, 733);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: DutyPanel(me: me))));
    await t.pump();
    expect(warning, findsOneWidget);
    expect(find.byKey(const Key('duty-badge')), findsOneWidget, reason: 'on duty the circle shows the emblem');
    expect(find.text('لە کاردام'), findsOneWidget);
    for (final s in ['ئەپەکە دامەخە.', 'GPS مەکوژێنەوە.', 'لە ئەپەکە دەرمەچۆ.']) {
      expect(find.descendant(of: warning, matching: find.text(s)), findsOneWidget);
    }
    expect(find.descendant(of: warning, matching: find.textContaining('بە نەهاتوو هەژمار دەکرێیت')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.runAsync(duty.resetForTest);
  });
}
