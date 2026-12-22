import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicle_drivers_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicles_tab.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

const _v = Vehicle(id: 1, name: 'کابیسەی 215');

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412 * 2, 900 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Directionality(textDirection: TextDirection.rtl, child: home)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  final old = VehicleService.fuelLoader;
  tearDown(() => VehicleService.fuelLoader = old);

  testWidgets('سووتەمەنی: مێژوو و کیلۆمەتر لە نێوان دوو وەرگرتن', (t) async {
    final now = DateTime.now();
    VehicleService.fuelLoader = (_) async => [
          VehicleFuelFill(id: 2, date: now, liters: 80, odometer: 10500, worker: 'شاهاب'),
          VehicleFuelFill(id: 1, date: now.subtract(const Duration(days: 1)), liters: 60, odometer: 10000),
        ];
    await _pump(t, const VehicleFuelPage(vehicle: _v));
    expect(find.text('80 لیتر'), findsOneWidget);
    expect(find.text('+500 کم'), findsOneWidget);
    expect(find.text('10500 کم'), findsWidgets);
  });

  testWidgets('سووتەمەنی: بەتاڵ', (t) async {
    VehicleService.fuelLoader = (_) async => [];
    await _pump(t, const VehicleFuelPage(vehicle: _v));
    expect(find.text('هێشتا سووتەمەنی وەرنەگیراوە'), findsOneWidget);
  });

  testWidgets('QRی ئۆتۆمبێل: کۆدی ستیکەر و نامەی پشتڕاستکردنەوە', (t) async {
    expect(vehicleQrData(30), 'KV:30');
    await _pump(
      t,
      Builder(builder: (c) => TextButton(onPressed: () => showVehicleQr(c, const Vehicle(id: 30, name: 'کابیسە 215')), child: const Text('go'))),
    );
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('vehicle-qr-sheet')), findsOneWidget);
    expect(find.text('KV-0030'), findsOneWidget);
    expect(find.textContaining('بەڵێ وەرمگرت'), findsOneWidget);
  });

  testWidgets('شۆفێر و کۆد: لیست، بێ شۆفێر و گەڕان', (t) async {
    final old = VehicleDriversScreen.loader;
    addTearDown(() => VehicleDriversScreen.loader = old);
    VehicleDriversScreen.loader = () async => const [
          VehicleInfo(id: 30, name: 'کابیسە 215', plate: '111', driverName: 'شاهاب'),
          VehicleInfo(id: 18, name: 'کابیسە 202'),
        ];
    await _pump(t, const VehicleDriversScreen());
    expect(find.text('KV-0030'), findsOneWidget);
    expect(find.text('KV-0018'), findsOneWidget);
    expect(find.text('شۆفێر دیاری نەکراوە'), findsOneWidget);
    await t.tap(find.byKey(const Key('vd-with')));
    await t.pumpAndSettle();
    expect(find.text('KV-0018'), findsNothing);
    await t.tap(find.byKey(const Key('vd-with')));
    await t.enterText(find.byKey(const Key('vd-search')), '0018');
    await t.pumpAndSettle();
    expect(find.text('KV-0030'), findsNothing);
    expect(find.text('KV-0018'), findsOneWidget);
  });
}
