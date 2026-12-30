// test/duty_chip_test.dart — دوگمەی دەوامی چاودێر: بە نووسین، نەک ئایکۆنی ⏻
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  dutyFirstTests();
  for (final (w, scale) in [(320.0, 1.0), (360.0, 1.3)]) {
    testWidgets('the duty button says what it is and fits ($w, ×$scale)', (t) async {
      SharedPreferences.setMockInitialValues({});
      t.view.physicalSize = Size(w, 700);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MaterialApp(
        builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: x!),
        home: AttendanceScreen(
          me: const AppUser(id: 'u', role: 'supervisor', workerId: 5, workerName: 'چاودێر'),
          testData: (const [AttTeam(key: 'street', name: 'سەر جادە')], const [AttShift(key: 'morning', name: 'بەیانیان')],
              const [AttRosterEntry(workerId: 1, name: 'کرێکار')]),
        ),
      ));
      await t.pump();
      expect(find.byIcon(Icons.power_settings_new_rounded), findsNothing);
      final chip = find.byKey(const Key('duty-chip'));
      expect(find.descendant(of: chip, matching: find.text('دەوام')), findsOneWidget);
      final r = t.getRect(chip);
      expect(r.left >= 0 && r.right <= w, isTrue);
      expect(r.height, greaterThanOrEqualTo(36));
      expect(t.takeException(), isNull);
    });
  }
}

const sup = AppUser(
  id: 'u',
  role: 'supervisor',
  workerId: 5,
  workerName: 'چاودێر',
  workerFaceStatus: 'approved',
  workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '06:00', end: '13:00')],
);

Future<void> openSup(WidgetTester t) async {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(360, 733);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: AttendanceScreen(
      me: sup,
      testData: (const [AttTeam(key: 'street', name: 'سەر جادە')], const [AttShift(key: 'morning', name: 'بەیانیان')],
          const [AttRosterEntry(workerId: 1, name: 'کرێکاری یەکەم')]),
    ),
  ));
  for (var i = 0; i < 5; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void dutyFirstTests() {
  testWidgets('duty first: the list stays closed until the supervisor starts work', (t) async {
    await openSup(t);
    expect(find.byKey(const Key('duty-first')), findsOneWidget);
    expect(find.text('کرێکاری یەکەم'), findsNothing);
    expect(find.textContaining('ناردن'), findsNothing, reason: 'no send button while closed');
    expect(t.takeException(), isNull);
  });

  testWidgets('duty first can be switched off by the admin', (t) async {
    FeatureService.current.value = const Features({'supervisor_duty_first': false});
    addTearDown(() => FeatureService.current.value = const Features());
    await openSup(t);
    expect(find.byKey(const Key('duty-first')), findsNothing);
    expect(find.text('کرێکاری یەکەم'), findsOneWidget);
  });
}
