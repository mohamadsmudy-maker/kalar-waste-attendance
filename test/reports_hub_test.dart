import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/person_report_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/reports_hub_screen.dart';
import 'package:kalar_waste_attendance/services/missing_streets.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';
import 'package:kalar_waste_attendance/services/store_report.dart';
import 'package:kalar_waste_attendance/services/workshop_service.dart';

final _month = DateTime(2026, 11);

List<PayrollRow> _rows(DateTime m) => [
      for (var i = 0; i < 10; i++)
        PayrollRow(
            workerId: i,
            name: 'w$i',
            job: 'worker',
            shift: 'morning',
            team: i < 5 ? 'a' : 'b',
            workDays: m.month == 11 ? 27 : 24,
            daysAbsent: i == 3 ? 4 : 0,
            deductions: i == 3 ? 60000 : 0,
            net: 500000),
      const PayrollRow(workerId: 50, name: 'd', job: 'driver', shift: 'morning', workDays: 30, net: 700000),
    ];

StoreReport _store(ReportRange r) => StoreReport(
      from: r.from,
      to: r.to,
      bucket: 'day',
      value: 2400000,
      prevValue: 2000000,
      moves: 31,
      people: 12,
      fuel: 8200,
      prevFuel: 9000,
      itemsQty: 140,
      vehicleCount: 6,
      items: const [
        RItem(id: 1, name: 'هێلەک', unit: 'دانە', kind: 'item', given: 60),
        RItem(id: 2, name: 'گسک', unit: 'دانە', kind: 'item', given: 40),
      ],
      series: [RPoint(r.from, 1, 10, 300000), RPoint(r.from.add(const Duration(days: 3)), 2, 5, 120000)],
      vehicles: const [
        RVehicle(id: 1, name: 'کابیسە ١', fuel: 2100, km: 3000),
        RVehicle(id: 2, name: 'کابیسە ٢', fuel: 1500, km: 1000),
      ],
    );

Widget _hub({void Function(int)? onTab}) => MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: FilledButton(
              key: const Key('go'),
              onPressed: () => Navigator.of(c).push(MaterialPageRoute(
                builder: (_) => ReportsHubScreen(
                  month: _month,
                  onTab: onTab,
                  payroll: (m) async => _rows(m),
                  store: (r) async => _store(r),
                  expiring: () async => [
                    ExpiringDoc(
                        workerId: 1, name: 'ئاراز', team: 't', title: 'ناسنامە', owner: 'خۆی',
                        expiresOn: DateTime(2026, 11, 1), daysLeft: -3),
                    ExpiringDoc(
                        workerId: 2, name: 'هێمن', team: 't', title: 'پاسپۆرت', owner: 'خۆی',
                        expiresOn: DateTime(2026, 12, 20), daysLeft: 10),
                  ],
                  complaints: () async => [
                    Complaint(id: 1, createdAt: DateTime(2026, 11, 3), area: 'شەهیدان', status: 'done', resolvedAt: DateTime(2026, 11, 3, 6)),
                    Complaint(id: 2, createdAt: DateTime(2026, 11, 9), area: 'شەهیدان'),
                    Complaint(id: 3, createdAt: DateTime(2026, 11, 12), area: 'ڕزگاری'),
                    Complaint(id: 4, createdAt: DateTime(2026, 8, 12), area: 'کۆن'),
                  ],
                  coverage: (r) async => CoverageHistory([
                    CoverageDay(DateTime(2026, 11, 2), 'morning', 'شەهیدان', const [1], 1000, 800, const [7]),
                    CoverageDay(DateTime(2026, 11, 3), 'morning', 'ڕزگاری', const [2], 1000, 1000, const []),
                  ]),
                  paid: (m) async => {0, 1, 2},
                  workshop: (r) async => const [
                    VehicleCost(1, 'کابیسە ١', 2, 100000, 50000, 150000, km: 3000),
                    VehicleCost(2, 'کابیسە ٢', 6, 900000, 300000, 1200000, km: 1000, downDays: 4, repeats: 2),
                  ],
                  repeats: () async => [
                    RepeatRepair(
                        repairId: 9, vehicleId: 2, vehicle: 'کابیسە ٢', kind: 'repair', title: 'برێک',
                        date: DateTime(2026, 11, 20), prevTitle: 'برێک', prevDate: DateTime(2026, 11, 2), gap: 18),
                  ],
                  vehicles: () async => const [
                    VehicleInfo(id: 1, name: 'کابیسە ١', plate: '12345'),
                    VehicleInfo(id: 2, name: 'کابیسە ٢', driverId: 5, licenseDocs: 1, stopped: true),
                  ],
                ),
              )),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );

Future<void> _open(WidgetTester t, Size size, {void Function(int)? onTab}) async {
  await t.binding.setSurfaceSize(size);
  addTearDown(() => t.binding.setSurfaceSize(null));
  await t.pumpWidget(_hub(onTab: onTab));
  await t.tap(find.byKey(const Key('go')));
  await t.pumpAndSettle();
}

/// چیپی بەشەکان لە مۆبایل لە لیستێکی ئاسۆییدان
Future<void> _section(WidgetTester t, HubSection s) async {
  final f = find.byKey(Key('hub-sec-${s.name}'));
  final chips = find.byKey(const Key('hub-chips'));
  if (chips.evaluate().isNotEmpty) {
    await t.dragUntilVisible(f, chips, const Offset(80, 0));
    await t.pumpAndSettle();
  }
  await t.tap(f);
}

void main() {
  testWidgets('overview: KPIs, attention list and salary trend on a phone', (t) async {
    await _open(t, const Size(400, 900));
    expect(t.takeException(), isNull);
    expect(find.text('تشرینی دووەم 2026'), findsOneWidget);
    // ١٠ کرێکار × ٢٧ ڕۆژ ÷ ٣٠ ÷ ١٠ = ٩٠٪، مانگی پێشوو ٨٠٪
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-rate')), matching: find.text('90٪')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-rate')), matching: find.textContaining('زیاتر لە مانگی پێشوو')),
        findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-fuel')), matching: find.text('8,200 لیتر')),
        findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('hub-att-docs')), matching: find.text('1 بەسەرچووە • 1 نزیکە')),
        findsOneWidget);
    await t.scrollUntilVisible(find.byKey(const Key('hub-salary-trend')), 300,
        scrollable: find.descendant(of: find.byKey(const Key('hub-page-overview')), matching: find.byType(Scrollable)).first);
    expect(find.byKey(const Key('hub-salary-trend')), findsOneWidget);
  });

  testWidgets('every section opens without overflow (phone and desktop)', (t) async {
    for (final size in const [Size(400, 900), Size(1400, 900)]) {
      await _open(t, size);
      for (final s in HubSection.values) {
        await _section(t, s);
        await t.pumpAndSettle();
        expect(find.byKey(Key('hub-page-${s.name}')), findsOneWidget, reason: '$s $size');
        expect(t.takeException(), isNull, reason: '$s $size');
      }
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('vehicles section: fuel chart, per-100 km, document and driver problems', (t) async {
    await _open(t, const Size(1400, 1200));
    await _section(t, HubSection.vehicles);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hub-fuel-chart')), findsOneWidget);
    expect(find.text('150.0 ل'), findsOneWidget); // ١٥٠٠ لیتر ÷ ١٠٠٠ کم
    expect(find.text('70.0 ل'), findsOneWidget);
    expect(find.textContaining('شۆفێری نییە'), findsOneWidget);
    expect(find.byKey(const Key('hub-stickers')), findsOneWidget);
  });

  testWidgets('month arrows: previous month reloads', (t) async {
    await _open(t, const Size(400, 900));
    await t.tap(find.byKey(const Key('hub-prev')));
    await t.pumpAndSettle();
    expect(find.text('تشرینی یەکەم 2026'), findsOneWidget);
  });

  testWidgets('badges tile opens the accounts tab of the admin panel', (t) async {
    int? tab;
    await _open(t, const Size(400, 900), onTab: (i) => tab = i);
    await _section(t, HubSection.cards);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hub-badges')));
    await t.pumpAndSettle();
    expect(tab, ReportsHubScreen.tabAccounts);
    expect(find.byType(ReportsHubScreen), findsNothing);
  });

  testWidgets('people: paid count, unpaid list and person report', (t) async {
    await _open(t, const Size(1400, 1200));
    await _section(t, HubSection.people);
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-paid')), matching: find.text('3 / 11')), findsOneWidget);
    expect(find.byKey(const Key('hub-unpaid')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('hub-absent')), matching: find.text('w3')), findsOneWidget);
    // دوگمەی ئێکسڵ لە کارتەکاندا هەیە
    expect(find.descendant(of: find.byKey(const Key('hub-absent')), matching: find.byIcon(Icons.table_view_rounded)),
        findsOneWidget);
    final p = find.descendant(of: find.byKey(const Key('hub-absent')), matching: find.byKey(const Key('hub-person-3')));
    await t.ensureVisible(p);
    await t.tap(p);
    await t.pumpAndSettle();
    expect(find.byType(PersonReportScreen), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('teams table, complaints and coverage', (t) async {
    await _open(t, const Size(1400, 1200));
    await _section(t, HubSection.teams);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hub-teams-table')), findsOneWidget);
    await _section(t, HubSection.complaints);
    await t.pumpAndSettle();
    // سکاڵای ئاب لە ماوەکەدا نییە
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-open')), matching: find.text('2')), findsOneWidget);
    await _section(t, HubSection.coverage);
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-cov')), matching: find.text('90٪')), findsOneWidget);
    await _section(t, HubSection.vehicles);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hub-workshop')), findsOneWidget);
    expect(find.textContaining('برێک'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  testWidgets('compare with the same month last year', (t) async {
    await _open(t, const Size(400, 900));
    await t.ensureVisible(find.byKey(const Key('hub-yoy')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hub-yoy')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('hub-kpi-rate')), matching: find.textContaining('لە هەمان مانگی پار')),
        findsOneWidget);
  });
}
