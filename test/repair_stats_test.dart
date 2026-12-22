import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_requests_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_stats_screen.dart';
import 'package:kalar_waste_attendance/services/repair_request_service.dart';
import 'package:kalar_waste_attendance/services/repair_stats.dart';
import 'package:kalar_waste_attendance/theme.dart';

RepairRequest _r(
  int id,
  int vehicle,
  String desc, {
  String status = 'open',
  String state = 'accepted',
  num? cost,
  String? reason,
  DateTime? seen,
  DateTime? done,
}) {
  final at = DateTime.now().subtract(const Duration(days: 1));
  return RepairRequest(
    id: id,
    vehicleId: vehicle,
    vehicle: 'ئۆتۆمبێل $vehicle',
    date: at,
    status: status,
    reqState: state,
    description: desc,
    createdAt: at,
    cost: cost,
    rejectReason: reason,
    seenAt: seen == null ? null : at.add(seen.difference(DateTime(2000))),
    doneAt: done == null ? null : at.add(done.difference(DateTime(2000))),
  );
}

List<RepairRequest> _data() => [
      _r(1, 1, 'تایە تەقیوە', status: 'done', cost: 50000, seen: DateTime(2000, 1, 1, 0, 30), done: DateTime(2000, 1, 1, 10)),
      _r(2, 1, 'تایەی دووەم', status: 'done', cost: 30000, seen: DateTime(2000, 1, 1, 0, 10), done: DateTime(2000, 1, 1, 6)),
      _r(3, 1, 'ماتۆڕ و کارەبا', state: 'new'),
      _r(4, 2, 'شتێکی تر', status: 'rejected', state: 'rejected', reason: 'outside'),
    ];

Future<void> _pump(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412 * 2, 1800 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Directionality(textDirection: TextDirection.rtl, child: home)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  final old = RepairRequestService.loader;
  tearDown(() => RepairRequestService.loader = old);

  test('repairIssueOf: چەند جۆر یان «تر»', () {
    expect(repairIssueOf('ماتۆڕ و کارەبا'), {'ماتۆڕ', 'کارەبا'});
    expect(repairIssueOf('دەرگا'), {'تر'});
  });

  test('RepairStats: ژماردن، تێچوو، کێشەی دووبارە', () {
    final s = RepairStats.compute(_data());
    expect(s.total, 4);
    expect(s.done, 2);
    expect(s.pending, 1);
    expect(s.rejected, 1);
    expect(s.cost, 80000);
    expect(s.byVehicle.first.vehicleId, 1);
    expect(s.byVehicle.first.count, 3);
    expect(s.byVehicleCost.first.cost, 80000);
    expect(s.byTag['تایە'], 2);
    expect(s.rejectReasons['پێویستە ببرێتە دەرەوە'], 1);
    expect(s.repeats.single.tag, 'تایە');
    expect(s.repeats.single.count, 2);
    expect(s.avgSeenMinutes, 20);
    expect(s.avgFixHours, 8);
  });

  test('RepairStats: ماوە', () {
    final s = RepairStats.compute(_data(), from: DateTime.now().add(const Duration(days: 1)));
    expect(s.total, 0);
  });

  testWidgets('شاشەی ئامار', (t) async {
    RepairRequestService.loader = ({int? vehicle}) async => _data();
    await _pump(t, const RepairStatsScreen());
    expect(find.text('زۆرترین کێشە بەپێی ئۆتۆمبێل'), findsOneWidget);
    expect(find.text('3 کێشە'), findsOneWidget);
    expect(find.text('کێشەی دووبارە'), findsOneWidget);
    expect(find.textContaining('80,000'), findsWidgets);
    await t.tap(find.byKey(const Key('rs-span-all')));
    await t.pump();
    expect(find.text('جۆری کێشە'), findsOneWidget);
  });

  testWidgets('سندوق: فلتەری جۆری کێشە', (t) async {
    RepairRequestService.loader = ({int? vehicle}) async => _data();
    await _pump(t, const RepairRequestsScreen());
    await t.ensureVisible(find.byKey(const Key('rq-f-all')));
    await t.tap(find.byKey(const Key('rq-f-all')));
    await t.pump();
    expect(find.text('تایە تەقیوە'), findsOneWidget);
    expect(find.text('ماتۆڕ و کارەبا'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('rq-t-تایە')));
    await t.tap(find.byKey(const Key('rq-t-تایە')));
    await t.pump();
    expect(find.text('تایە تەقیوە'), findsOneWidget);
    expect(find.text('ماتۆڕ و کارەبا'), findsNothing);
  });
}
