import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/reports/fuel_report_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/workshop_screen.dart';
import 'package:kalar_waste_attendance/services/ops_reports.dart';
import 'package:kalar_waste_attendance/services/store_report.dart';
import 'package:kalar_waste_attendance/services/workshop_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

Map<String, dynamic> fuelData() => {
  'status': 'ok', 'months': 1,
  'totals': {'liters': 2310, 'cost': 2194500, 'fills': 41, 'vehicles': 9},
  'prev': {'liters': 2050, 'cost': 1947500, 'fills': 37},
  'km': 6120,
  'series': [for (var d = 1; d <= 18; d++) if (d % 3 != 0) {'d': '2026-12-${d.toString().padLeft(2, '0')}', 'liters': 60 + (d * 37) % 140, 'cost': 0}],
  'vehicles': [
    {'id': 15, 'name': '219', 'driver': 'هەرێم محمد', 'quota': 450, 'liters': 480, 'fills': 8, 'km': 1310, 'cost': 0},
    {'id': 16, 'name': '220', 'driver': 'ئاراس کەریم', 'quota': 450, 'liters': 400, 'fills': 7, 'km': 1205, 'cost': 0},
    {'id': 17, 'name': '221', 'driver': 'دلێر ئەحمەد', 'quota': 400, 'liters': 350, 'fills': 6, 'km': 0, 'cost': 0},
    {'id': 18, 'name': '205', 'driver': 'یوسف رائید', 'quota': null, 'liters': 300, 'fills': 5, 'km': 880, 'cost': 0},
    {'id': 19, 'name': '210', 'driver': null, 'quota': 300, 'liters': 0, 'fills': 0, 'km': 0, 'cost': 0},
    {'id': 20, 'name': '211', 'driver': 'سەلام', 'quota': null, 'liters': 0, 'fills': 0, 'km': 0, 'cost': 0},
  ],
  'drivers': [
    {'id': 42, 'name': 'هەرێم محمد', 'liters': 480, 'fills': 8, 'vehicles': ['219']},
    {'id': 43, 'name': 'ئاراس کەریم', 'liters': 400, 'fills': 7, 'vehicles': ['220']},
  ],
};

Map<String, dynamic> wsData() => {
  'status': 'ok', 'open': 3, 'open_old': 1,
  'totals': {'repairs': 9, 'cost': 1850000, 'parts': 1150000, 'labor': 520000, 'vehicles': 5},
  'prev': {'repairs': 6, 'cost': 1420000},
  'series': [for (final d in [2, 5, 9, 12, 16]) {'d': '2026-12-${d.toString().padLeft(2, '0')}', 'cost': 150000 + d * 40000, 'n': 2}],
  'kinds': [{'kind': 'repair', 'n': 4, 'cost': 980000}, {'kind': 'tires', 'n': 2, 'cost': 520000}, {'kind': 'oil', 'n': 3, 'cost': 350000}],
  'shops': [{'shop': 'وەرشەی شارەوانی', 'n': 5, 'cost': 900000}, {'shop': 'کاک ڕێبوار', 'n': 2, 'cost': 610000}],
};

final wsPreview = (
  const [
    VehicleCost(15, '219', 3, 600000, 180000, 780000, fuelLiters: 480, fuelCost: 456000, km: 1310, downDays: 4, repeats: 1),
    VehicleCost(16, '220', 2, 300000, 120000, 420000, fuelLiters: 400, fuelCost: 380000, km: 1205),
    VehicleCost(17, '221', 1, 250000, 0, 250000),
  ],
  [
    Repair(id: 1, vehicleId: 15, vehicle: '219', date: DateTime(2026, 12, 9), open: false, kind: 'tires', work: 'گۆڕینی دوو تایەی پێشەوە', cost: 520000, shop: 'کاک ڕێبوار'),
    Repair(id: 2, vehicleId: 16, vehicle: '220', date: DateTime(2026, 12, 5), open: false, kind: 'oil', work: 'زەیت و فلتەر', cost: 120000),
  ],
);


final month = ReportRange.of(ReportSpan.month, DateTime(2026, 12, 18));

Future<void> pump(WidgetTester t, Widget home, {Size size = const Size(412, 4000)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: home));
  await t.pumpAndSettle();
}

void main() {
  late List<ReportRange> asked;
  setUp(() {
    asked = [];
    FuelReport.loader = (r) async {
      asked.add(r);
      return FuelReport.fromMap(r, fuelData());
    };
    WorkshopReport.loader = (r) async {
      asked.add(r);
      return WorkshopReport.fromMap(r, wsData());
    };
  });

  group('FuelReport', () {
    test('quota need, over and idle', () {
      final f = FuelReport.fromMap(month, fuelData());
      expect(f.withQuota, 4);
      expect(f.need, 1600);
      expect(f.over.map((v) => v.name), ['219']);
      expect(f.idle.map((v) => v.name), ['210', '211']);
      expect(f.vehicles.firstWhere((v) => v.name == '219').per100, closeTo(36.6, .1));
      expect(f.vehicles.firstWhere((v) => v.name == '221').per100, isNull);
    });
  });

  group('FuelReportScreen', () {
    testWidgets('shows totals, quota and lists', (t) async {
      await pump(t, FuelReportScreen(initial: month));
      expect(find.byKey(const Key('fuel-hero')), findsOneWidget);
      expect(find.byKey(const Key('fuel-quota-card')), findsOneWidget);
      expect(find.byKey(const Key('fuel-chart')), findsOneWidget);
      expect(find.byKey(const Key('fuel-vehicle-15')), findsOneWidget);
      expect(find.byKey(const Key('fuel-vehicle-19')), findsNothing);
      await t.ensureVisible(find.byKey(const Key('tab-_Tab.idle')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('tab-_Tab.idle')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('fuel-vehicle-19')), findsOneWidget);
      expect(find.byKey(const Key('fuel-vehicle-15')), findsNothing);
    });

    testWidgets('over tab keeps only vehicles over quota', (t) async {
      await pump(t, FuelReportScreen(initial: month));
      await t.ensureVisible(find.byKey(const Key('tab-_Tab.over')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('tab-_Tab.over')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('fuel-vehicle-15')), findsOneWidget);
      expect(find.byKey(const Key('fuel-vehicle-16')), findsNothing);
    });

    testWidgets('drivers tab and search', (t) async {
      await pump(t, FuelReportScreen(initial: month));
      await t.ensureVisible(find.byKey(const Key('tab-_Tab.drivers')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('tab-_Tab.drivers')));
      await t.pumpAndSettle();
      expect(find.byKey(const Key('fuel-driver-42')), findsOneWidget);
      await t.enterText(find.byKey(const Key('fuel-search')), 'ئاراس');
      await t.pumpAndSettle();
      expect(find.byKey(const Key('fuel-driver-42')), findsNothing);
      expect(find.byKey(const Key('fuel-driver-43')), findsOneWidget);
    });

    testWidgets('period arrows load the previous month', (t) async {
      await pump(t, FuelReportScreen(initial: month));
      await t.tap(find.byKey(const Key('period-prev')));
      await t.pumpAndSettle();
      expect(asked.last.from, DateTime(2026, 11));
    });

    testWidgets('wide layout without overflow', (t) async {
      await pump(t, FuelReportScreen(initial: month), size: const Size(1400, 900));
      expect(t.takeException(), isNull);
      expect(find.byKey(const Key('fuel-hero')), findsOneWidget);
    });
  });

  group('WorkshopReportScreen', () {
    testWidgets('shows hero, split, open repairs and vehicles', (t) async {
      await pump(t, WorkshopReportScreen(initial: month, preview: wsPreview), size: const Size(412, 4000));
      expect(find.byKey(const Key('ws-hero')), findsOneWidget);
      expect(find.byKey(const Key('ws-split')), findsOneWidget);
      expect(find.byKey(const Key('ws-open')), findsOneWidget);
      expect(find.byKey(const Key('ws-chart')), findsOneWidget);
      expect(find.byKey(const Key('ws-vehicle-15')), findsOneWidget);
    });

    testWidgets('shops tab lists the shops', (t) async {
      await pump(t, WorkshopReportScreen(initial: month, preview: wsPreview), size: const Size(412, 4000));
      await t.ensureVisible(find.byKey(const Key('tab-_WsTab.shops')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const Key('tab-_WsTab.shops')));
      await t.pumpAndSettle();
      expect(find.textContaining('کاک ڕێبوار'), findsWidgets);
    });

    testWidgets('wide layout without overflow', (t) async {
      await pump(t, WorkshopReportScreen(initial: month, preview: wsPreview), size: const Size(1400, 900));
      expect(t.takeException(), isNull);
    });
  });
}
