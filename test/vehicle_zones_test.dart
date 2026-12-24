import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicle_zones_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/vehicle_zones.dart';
import 'package:kalar_waste_attendance/theme.dart';

const vehicles = [
  Vehicle(id: 1, name: '255', driverName: 'ئاراز'),
  Vehicle(id: 2, name: '204', driverName: 'هێمن'),
];
const shifts = [AttShift(key: 'morning', name: 'شەفتی بەیانیان'), AttShift(key: 'evening', name: 'شەفتی ئێواران')];
const zones = [
  VehicleZone(1, 'morning', 'مامۆستایان'),
  VehicleZone(1, 'morning', 'خەبات'),
  VehicleZone(1, 'evening', 'شەهیدان'),
  VehicleZone(2, 'morning', 'گەرمیان'),
];

Future<void> open(WidgetTester t) async {
  t.view.physicalSize = const Size(412 * 2, 900 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: const VehicleZonesScreen(vehicles: vehicles, shifts: shifts, zones: zones),
  ));
  await t.pump();
  await t.pump(const Duration(seconds: 1));
}

void main() {
  testWidgets('vehicle zones: list shows each vehicle with its hoods per shift', (t) async {
    await open(t);
    expect(find.text('گەڕەکی ئۆتۆمبێلەکان'), findsOneWidget);
    expect(find.textContaining('مامۆستایان، خەبات'), findsOneWidget);
    expect(find.textContaining('شەهیدان'), findsWidgets);
  });

  testWidgets('vehicle zones: editor adds a hood for the chosen shift', (t) async {
    await open(t);
    await t.drag(find.byKey(const Key('zveh-1')), const Offset(0, -400));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    await t.ensureVisible(find.byKey(const Key('zedit-2')));
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(find.byKey(const Key('zedit-2')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.enterText(find.byKey(const Key('zed-search')), 'خەبات');
    await t.pump();
    await t.tap(find.byKey(const Key('zed-hood-خەبات')));
    await t.pump();
    await t.tap(find.byKey(const Key('zone-save')));
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    expect(find.textContaining('گەرمیان، خەبات'), findsOneWidget);
  });

  testWidgets('computer: a vehicle is edited in place and the page stays', (t) async {
    t.view.physicalSize = const Size(1536, 793);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: const VehicleZonesScreen(vehicles: vehicles, shifts: shifts, zones: zones),
    ));
    await t.pump();
    await t.pump(const Duration(seconds: 1));

    // دەستلێدان لە ڕیزێک: دیاریکردن لە هەمان پەڕەدا دەکرێتەوە
    await t.tap(find.byKey(const Key('zveh-2')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('zones-edit')), findsOneWidget);
    expect(find.byKey(const Key('zed-on-گەرمیان')), findsOneWidget);

    await t.enterText(find.byKey(const Key('zed-search')), 'خەبات');
    await t.pump();
    await t.tap(find.byKey(const Key('zed-hood-خەبات')));
    await t.pump();
    expect(find.byKey(const Key('zed-on-خەبات')), findsOneWidget);

    await t.tap(find.byKey(const Key('zones-done')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('zones-edit')), findsNothing);
    expect(find.textContaining('گەرمیان، خەبات'), findsOneWidget);

    // گەڕەکی بێ ئۆتۆمبێل ← پانێڵی گەڕەکەکە
    await t.tap(find.byKey(const Key('zones-tab-free')));
    await t.pump();
    await t.enterText(find.byKey(const Key('zones-search')), 'ڕزگاری');
    await t.pump();
    await t.tap(find.byKey(const Key('zhood-ڕزگاری')));
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('zones-hood')), findsOneWidget);
    await t.tap(find.byKey(const Key('zones-back')));
    await t.pump();
    expect(find.byKey(const Key('zones-hood')), findsNothing);
  });
}
