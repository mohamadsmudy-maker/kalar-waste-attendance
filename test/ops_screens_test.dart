import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/screens/admin/complaints_tab.dart';
import 'package:kalar_waste_attendance/screens/admin/stats_tab.dart';
import 'package:kalar_waste_attendance/screens/admin/vehicles_tab.dart';

const teams = [AttTeam(key: 'street', name: 'سەر جادە'), AttTeam(key: 'market', name: 'ناوبازاڕ')];

final stats = MonthStats.fromMap({
  'teams': [
    {'team': 'street', 'name': 'سەر جادە', 'supervisors': 'دلێر', 'workers': 90, 'present': 2400, 'absent': 120,
     'prev_present': 2300, 'prev_absent': 180, 'missed_checks': 4, 'mock_days': 1},
    {'team': 'market', 'name': 'ناوبازاڕ', 'supervisors': 'ئاراز', 'workers': 40, 'present': 1100, 'absent': 0,
     'prev_present': 1000, 'prev_absent': 20, 'missed_checks': 0, 'mock_days': 0},
  ],
  'top_absent': [
    {'worker_id': 1, 'name': 'کرێکاری یەکەم', 'team': 'street', 'absent': 6},
  ],
  'days': [
    for (var d = 1; d <= 25; d++) {'day': '2026-11-${d.toString().padLeft(2, '0')}', 'absent': (d * 7) % 11, 'total': 140},
  ],
  'pending': {'requests': 2, 'leaves': 1, 'overtime': 0, 'faces': 0},
  'closed': false,
});

Widget _wrap(Widget w) => MaterialApp(
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: w)),
    );

void main() {
  testWidgets('stats: rate per team, suspicious team, top absentees', (tester) async {
    tester.view.physicalSize = const Size(1200, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(StatsTab(teams: teams, shifts: const [], preview: stats)));
    await tester.pump();
    expect(find.text('3.3٪'), findsOneWidget, reason: '120 / 3640');
    // لیستی درێژ لە پەڕەکەدا نییە: کارتەکان پەڕەی جیا دەکەنەوە
    expect(find.text('کرێکاری یەکەم'), findsNothing);
    expect(find.byKey(const ValueKey('stat-teams')), findsOneWidget);
    expect(find.byKey(const ValueKey('stat-dashboard')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stat-teams')));
    await tester.pumpAndSettle();
    expect(find.textContaining('هیچ ئامادەنەبوونێک نییە'), findsOneWidget, reason: 'market has no absences');
    expect(find.textContaining('4 پشکنینی لەناکاو'), findsOneWidget);
    expect(find.textContaining('GPSی ساختە'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stat-top')));
    await tester.pumpAndSettle();
    expect(find.text('کرێکاری یەکەم'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('stat-days')));
    await tester.pumpAndSettle();
    expect(find.text('ئامادەنەبوونی ڕۆژانە'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('complaints: open and resolved cards', (tester) async {
    final now = DateTime.now();
    await tester.pumpWidget(_wrap(ComplaintsTab(teams: teams, preview: [
      Complaint(id: 1, createdAt: now.subtract(const Duration(hours: 3)), area: 'گەڕەکی شەهیدان', team: 'street',
          description: 'زبڵ لە تەنیشت قوتابخانە', citizenPhone: '0750'),
      Complaint(id: 2, createdAt: now.subtract(const Duration(days: 1)), area: 'بازاڕی سەوزە', team: 'market',
          status: 'done', resolvedAt: now.subtract(const Duration(hours: 20)), resolvedBy: 'ئاراز'),
    ])));
    await tester.pump();
    expect(find.text('گەڕەکی شەهیدان'), findsOneWidget);
    expect(find.text('چارەسەر کرا'), findsNWidgets(2), reason: 'button on the open one, label on the done one');
    expect(find.textContaining('لە 4 کاتژمێردا'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('vehicles: monthly totals', (tester) async {
    await tester.pumpWidget(_wrap(const VehiclesTab(preview: [
      VehicleMonth(vehicleId: 1, name: 'کابیسە ١', plate: '12345', kind: 'compactor', driver: 'شۆفێر', days: 20,
          trips: 80, fuelLiters: 1200, fuelCost: 1500000, repairs: 1, repairCost: 250000, openRepairs: 1),
    ])));
    await tester.pump();
    expect(find.text('80'), findsOneWidget);
    expect(find.text('1,500,000\u00A0د.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
