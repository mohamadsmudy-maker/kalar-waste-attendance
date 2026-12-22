// test/quick_search_test.dart
//
// 🔎 گەڕانی خێرا لە پانێڵی سەرپەرشتیار: کارمەند، ئۆتۆمبێل و بەشەکان.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/quick_search.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';

void main() {
  const teams = [AttTeam(key: 'bazar', name: 'ناوبازاڕ')];
  const shifts = [AttShift(key: 'morning', name: 'بەیانیان')];

  setUp(() {
    QuickSearch.workersLoader = () async => const [
          AttWorker(id: 1, team: 'bazar', name: 'ڕێباز عومەر', phone: '07501234567', job: 'driver', shifts: [AttShiftSalary('morning', 300000)]),
        ];
    QuickSearch.vehiclesLoader = () async => const [VehicleInfo(id: 7, name: 'کابیسەی ٣١٠', plate: '22222', driverName: 'ڕێباز عومەر')];
  });
  tearDown(() {
    QuickSearch.workersLoader = null;
    QuickSearch.vehiclesLoader = null;
  });

  test('search ignores Kurdish letter variants and Arabic digits', () {
    expect(quickMatches('ريباز', 'ڕێباز عومەر'), isTrue);
    expect(quickMatches('عومەر ڕێباز', 'ڕێباز عومەر'), isTrue);
    expect(quickMatches('٠٧٥٠', '07501234567'), isTrue);
    expect(quickMatches('310', 'کابیسەی ٣١٠'), isTrue);
    expect(quickMatches('سەرۆک', 'ڕێباز عومەر'), isFalse);
  });

  Future<void> pumpAdmin(WidgetTester t, Size size) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: AdminAttendanceScreen(preview: (teams, shifts))));
    await t.pump(const Duration(milliseconds: 500));
  }

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('phone: finds a worker and a vehicle, and opens a section', (t) async {
    await pumpAdmin(t, const Size(412, 900));
    await t.tap(find.byKey(const Key('admin-search')));
    await settle(t);
    await t.enterText(find.byKey(const Key('qs-field')), 'ريباز');
    await settle(t);
    expect(find.byKey(const Key('qs-کارمەندان-ڕێباز عومەر')), findsOneWidget);
    expect(find.byKey(const Key('qs-ئۆتۆمبێلەکان-کابیسەی ٣١٠')), findsOneWidget, reason: 'matched by driver');
    await t.enterText(find.byKey(const Key('qs-field')), 'داواکاری');
    await settle(t);
    await t.tap(find.byKey(const Key('qs-بەشەکان-داواکاری')));
    await settle(t);
    expect(find.byKey(const Key('qs-field')), findsNothing);
    expect(find.byTooltip('گەڕانەوە'), findsOneWidget, reason: 'left the home tab');
    expect(t.takeException(), isNull);
  });

  testWidgets('desktop: Ctrl+K opens the search window', (t) async {
    await pumpAdmin(t, const Size(1400, 900));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyK);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await settle(t);
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byKey(const Key('qs-field')), findsOneWidget);
    await t.enterText(find.byKey(const Key('qs-field')), '22222');
    await settle(t);
    expect(find.byKey(const Key('qs-ئۆتۆمبێلەکان-کابیسەی ٣١٠')), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
