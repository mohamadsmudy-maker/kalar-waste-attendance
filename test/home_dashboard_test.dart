// test/home_dashboard_test.dart
//
// 📊 داشبۆردی شاشەی سەرەکی: ژمارەکانی مووچە، مەخزەن، گاز و وەرشە دروستن و هەر کارتێک دەکرێتەوە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/home_dashboard.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';
import 'package:kalar_waste_attendance/services/store_report.dart';
import 'package:kalar_waste_attendance/services/workshop_service.dart';

HomeDashLoaders demoLoaders() => HomeDashLoaders(
  pay: (m) async => [
    for (var i = 1; i <= 4; i++)
      AttReportRow(
        workerId: i,
        name: 'کرێکار $i',
        team: 'street',
        shift: 'morning',
        salary: 450000,
        absenceDeduction: i == 1 ? 30000 : 0,
        deductions: i == 2 ? 10000 : 0,
        overtime: i == 3 ? 25000 : 0,
        net:
            450000 -
            (i == 1 ? 30000 : 0) -
            (i == 2 ? 10000 : 0) +
            (i == 3 ? 25000 : 0),
      ),
  ],
  store: (r) async => StoreReport(
    from: r.from,
    to: r.to,
    value: 2400000,
    prevValue: 2000000,
    fuel: 3200,
    prevFuel: 3400,
    moves: 58,
    people: 41,
    vehicleCount: 12,
  ),
  workshop: (_, _) async => const [
    VehicleCost(1, 'کابیسە 255', 2, 300000, 100000, 400000, downDays: 3),
    VehicleCost(2, 'کابیسە 260', 1, 150000, 50000, 200000, downDays: 1),
  ],
  vehicles: () async => const [
    VehicleInfo(id: 1, name: 'کابیسە 255'),
    VehicleInfo(id: 2, name: 'کابیسە 260'),
    VehicleInfo(id: 3, name: 'کۆن', active: false),
  ],
  docs: () async => [
    ExpiringDoc(
      workerId: 1,
      name: 'ئارام',
      team: 'street',
      title: 'کارتی نیشتمانی',
      owner: '',
      expiresOn: DateTime(2026, 12, 1),
      daysLeft: -3,
    ),
    ExpiringDoc(
      workerId: 2,
      name: 'هێمن',
      team: 'street',
      title: 'کارتی نیشتمانی',
      owner: '',
      expiresOn: DateTime(2027, 1, 1),
      daysLeft: 12,
    ),
  ],
);

void main() {
  testWidgets('shows the month in numbers and opens each card', (t) async {
    t.view.physicalSize = const Size(1200, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final opened = <String>[];
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: HomeDashboard(
                month: DateTime(2026, 12),
                loaders: demoLoaders(),
                openRepairs: 1,
                onOpen: opened.add,
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();

    // کۆی پارەی دەدرێت: ٤ × ٤٥٠٬٠٠٠ − ٣٠٬٠٠٠ − ١٠٬٠٠٠ + ٢٥٬٠٠٠
    expect(
      find.text('${AttendanceService.money(1785000)}  دینار'),
      findsOneWidget,
    );
    expect(find.text('4 کەس لە لیستی مووچە'), findsOneWidget);
    expect(find.text('${AttendanceService.money(2400000)} د.'), findsOneWidget);
    expect(
      find.text('+20٪'),
      findsOneWidget,
      reason: 'store value up 20% is shown',
    );
    expect(find.text('${AttendanceService.money(3200)} لیتر'), findsOneWidget);
    expect(find.text('${AttendanceService.money(600000)} د.'), findsOneWidget);
    expect(find.text('3 چاککردنەوە • 4 ڕۆژ وەستان'), findsOneWidget);
    expect(find.text('2 چالاک'), findsOneWidget);
    expect(find.text('1 بەسەرچووە'), findsOneWidget);
    expect(find.text('1 کراوە'), findsOneWidget, reason: 'open repairs beside the workshop cost');
    expect(find.text('ڕۆژی بێ پارە'), findsOneWidget, reason: 'absent or never recorded, not only absent');

    for (final k in [
      'pay',
      'store',
      'fuel',
      'workshop',
      'vehicles',
      'docs',
    ]) {
      await t.tap(find.byKey(ValueKey('dash-$k')));
    }
    expect(opened, [
      'pay',
      'store',
      'fuel',
      'workshop',
      'vehicles',
      'docs',
    ]);
    expect(t.takeException(), isNull);
  });

  testWidgets('fits a phone without overflow', (t) async {
    t.view.physicalSize = const Size(360 * 3, 1400 * 3);
    t.view.devicePixelRatio = 3;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: SingleChildScrollView(
              child: HomeDashboard(
                month: DateTime(2026, 12),
                loaders: demoLoaders(),
                onOpen: (_) {},
              ),
            ),
          ),
        ),
      ),
    );
    await t.pump();
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
