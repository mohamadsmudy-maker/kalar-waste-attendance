// test/start_ready_test.dart
//
// 🧭 پێش دەستپێکردنی کار: ڕوونکردنەوە پێش پەنجەرەی سیستەم، و شوێن پێش سێلفی.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/start_ready.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  var phone = const StartPhone(gpsOn: true, location: LocationPermission.denied, notificationsAsked: false);
  var askedLoc = 0, askedNotif = 0;
  var answer = LocationPermission.whileInUse;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    askedLoc = askedNotif = 0;
    answer = LocationPermission.whileInUse;
    phone = const StartPhone(gpsOn: true, location: LocationPermission.denied, notificationsAsked: false);
    StartReady.debugPhone = () async => phone;
    StartReady.debugRequestLocation = () async {
      askedLoc++;
      return answer;
    };
    StartReady.debugRequestNotifications = () async => askedNotif++;
  });
  tearDown(() {
    StartReady.debugPhone = null;
    StartReady.debugRequestLocation = null;
    StartReady.debugRequestNotifications = null;
  });

  Future<DutyStartResult?> run(WidgetTester t, {String tap = 'start-ready-go'}) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    })));
    final f = StartReady.ensure(ctx);
    await t.pumpAndSettle();
    if (find.byKey(Key(tap)).evaluate().isNotEmpty) {
      await t.tap(find.byKey(Key(tap)));
      await t.pumpAndSettle();
    }
    return f;
  }

  testWidgets('first time: one explanation, then the system asks for location and notifications', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const Scaffold();
    })));
    final f = StartReady.ensure(ctx);
    await t.pumpAndSettle();
    expect(find.text('پێش دەستپێکردنی کار'), findsOneWidget);
    expect(find.text('شوێنەکەت'), findsOneWidget);
    expect(find.text('ئاگادارکردنەوە'), findsOneWidget);
    expect((askedLoc, askedNotif), (0, 0), reason: 'nothing before the person understands why');
    await t.tap(find.byKey(const Key('start-ready-go')));
    await t.pumpAndSettle();
    expect(await f, isNull);
    expect((askedLoc, askedNotif), (1, 1));
  });

  testWidgets('«later» or «deny» stops before the selfie', (t) async {
    expect(await run(t, tap: 'start-ready-later'), DutyStartResult.denied);
    expect(askedLoc, 0);
    answer = LocationPermission.denied;
    expect(await run(t), DutyStartResult.denied);
    answer = LocationPermission.deniedForever;
    expect(await run(t), DutyStartResult.deniedForever);
  });

  testWidgets('already allowed: nothing is shown; notifications are not asked every day', (t) async {
    phone = const StartPhone(gpsOn: true, location: LocationPermission.whileInUse, notificationsAsked: null);
    expect(await run(t), isNull);
    expect(find.byType(AlertDialog), findsNothing);
    expect((askedLoc, askedNotif), (0, 0));

    phone = const StartPhone(gpsOn: true, location: LocationPermission.whileInUse, notificationsAsked: false);
    expect(await run(t), isNull);
    expect(askedNotif, 1);
    expect(await run(t), isNull);
    expect(askedNotif, 1, reason: 'notifications are optional: not again within 3 days');
  });

  testWidgets('location switched off: says so before anything else', (t) async {
    phone = const StartPhone(gpsOn: false, location: LocationPermission.denied, notificationsAsked: false);
    expect(await run(t), DutyStartResult.gpsOff);
    expect(find.text('پێش دەستپێکردنی کار'), findsNothing);
  });

  testWidgets('worker presses start and refuses location: no selfie is taken', (t) async {
    FeatureService.current.value = const Features({'self_attendance': true, 'checkin_selfie': true});
    addTearDown(() => FeatureService.current.value = const Features());
    final now = DateTime.now();
    String hm(DateTime d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
    final me = AppUser(
      id: 'u',
      role: 'worker',
      workerId: 1,
      workerName: 'ئەحمەد',
      workerShifts: [
        WorkerShift(key: 'morning', name: 'بەیانیان', start: hm(now.subtract(const Duration(minutes: 30))), end: hm(now.add(const Duration(hours: 2)))),
      ],
      workerFaceStatus: 'approved',
    );
    t.view.physicalSize = const Size(412, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    answer = LocationPermission.denied;
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: me)));
    await t.pump();
    await t.tap(find.text('دەستپێکردنی کار').first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('start-ready-go')));
    await t.pumpAndSettle();
    expect(find.text('بۆ دەستپێکردنی کار دەبێت ڕێگە بە شوێن بدەیت'), findsOneWidget);
    expect(find.text('بۆ دەستپێکردنی کار دەبێت ڕووخسارت نیشانی کامێرا بدەیت'), findsNothing,
        reason: 'the camera never opened (it would fail here without a camera)');
    await t.pump(const Duration(seconds: 5));
    await t.pumpWidget(const SizedBox());
    await t.runAsync(DutyService.instance.resetForTest);
  });
}
