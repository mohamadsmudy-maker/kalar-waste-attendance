// test/home_month_test.dart
//
// 💰 مووچە و ڕۆژەکانی ئەم مانگە: کرێکار و شۆفێر لە مێنیوی ☰، ئیدارە لە پەڕەی یەکەم.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker/month_card.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';

const _me = AppUser(
  id: 'u',
  role: 'worker',
  workerId: 1,
  workerName: 'ئەحمەد',
  workerFaceStatus: 'approved',
  workerShifts: [WorkerShift(key: 'morning', name: 'شەفتی بەیانیان', start: '05:00', end: '13:00')],
);

const _driver = AppUser(
  id: 'd',
  role: 'worker',
  workerId: 1,
  workerName: 'ئەحمەد',
  workerJob: 'driver',
  workerFaceStatus: 'approved',
  workerShifts: [WorkerShift(key: 'morning', name: 'شەفتی بەیانیان', start: '05:00', end: '13:00')],
);

const _office = AppUser(id: 'o', role: 'worker', workerId: 1, workerName: 'ئەحمەد', workerJob: 'staff');

MyMonth _month(DateTime m) => MyMonth(m, workerId: 1, rows: [
      AttReportRow.fromMap({
        'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'shift': 'morning', 'monthly_salary': 300000,
        'days_present': 5, 'days_absent': 0, 'days_leave': 1, 'absence_deduction': 0, 'deductions': 5000,
        'overtime': 0, 'net': 295000,
      }),
    ]);

void main() {
  setUp(() {
    MyMonth.loader = (m) async => _month(m);
    WorkerHome.itemsLoader = () async => const <Equipment>[];
    MyToday.loader = () async => const [];
  });
  tearDown(() {
    MyMonth.loader = null;
    WorkerHome.itemsLoader = null;
    MyToday.loader = AttendanceService.myToday;
    FeatureService.current.value = const Features();
  });

  Future<void> open(WidgetTester t, [AppUser me = _office]) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: me)));
    await t.pump();
    await t.pump();
  }

  final card = find.byKey(const Key('home-month'));

  testWidgets('worker and driver: no pay on the first page, all of it from the menu', (t) async {
    for (final (me, features) in const [
      (_me, Features()),
      (_driver, Features()),
      (_driver, Features({'self_attendance': true})),
    ]) {
      FeatureService.current.value = features;
      await open(t, me);
      expect(find.byType(TabBar), findsNothing);
      expect(card, findsNothing);
      expect(find.textContaining('دینار'), findsNothing);
      await t.tap(find.byKey(const Key('app-menu')));
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.tap(find.byKey(const Key('menu-myaccount')));
      for (var i = 0; i < 8; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      expect(find.byKey(const Key('hub-calendar')), findsOneWidget);
      expect(find.descendant(of: find.byType(MonthCard), matching: find.text('5')), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      await t.pump(const Duration(seconds: 30));
    }
  });

  testWidgets('office: this month is on the first page and opens the account', (t) async {
    await open(t);
    expect(card, findsOneWidget);
    expect(find.descendant(of: card, matching: find.textContaining('دینار')), findsOneWidget);
    await t.tap(card);
    await t.pumpAndSettle();
    expect(find.byKey(const Key('hub-calendar')), findsOneWidget, reason: 'the card opens all the details');
    expect(t.takeException(), isNull);
  });

  testWidgets('no money on the first page when the admin hides pay', (t) async {
    FeatureService.current.value = const Features({'worker_sees_money': false});
    await open(t);
    expect(card, findsOneWidget);
    expect(find.byKey(const Key('account-earned')), findsNothing);
    expect(find.text('مانگەکەم'), findsOneWidget, reason: 'the days stay');
  });

  testWidgets('nothing saved and no internet: the page stays without the card', (t) async {
    MyMonth.loader = (_) async => throw Exception('offline');
    await open(t);
    expect(find.byKey(const Key('month-loading')), findsNothing);
    expect(find.byKey(const Key('account-earned')), findsNothing);
    expect(card, findsNothing);
    expect(find.text('ئەحمەد'), findsWidgets);
    expect(t.takeException(), isNull);
  });

  test('a shift removed this month keeps its days, and the days after it are not absences', () {
    AttReportRow row(Map<String, dynamic> m) => AttReportRow.fromMap({
          'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'days_leave': 0, 'deductions': 0, 'overtime': 0, ...m,
        });
    final now = ServerClock.now();
    final evening = row({
      'shift': 'evening', 'active': false, 'monthly_salary': 210000, 'rate': 210000, 'days_present': 6, 'days_absent': 23,
      'paid_days': 7, 'absence_deduction': 161000, 'net': 49000,
    });
    for (final month in [DateTime(now.year, now.month), DateTime(2026, 9)]) {
      final m = MyMonth(month, rows: [evening]);
      expect((m.paidDays(evening), m.basePay(evening), m.absentDays(evening), m.total), (7, 49000, 0, 49000));
    }
    final morning = row({
      'shift': 'morning', 'monthly_salary': 300000, 'rate': 300000, 'days_present': 1, 'days_absent': 1, 'paid_days': 29,
      'absence_deduction': 10000, 'net': 290000,
    });
    final m = MyMonth(DateTime(now.year, now.month), rows: [morning, evening]);
    expect(m.sum(m.absentDays), 1);
    expect(m.total, 10000 * (m.span - 1).clamp(0, 30) + 49000);
  });

  test('days and pay of a finished month', () {
    final m = MyMonth(
      DateTime(2026, 10),
      rows: _month(DateTime(2026, 10)).rows,
      unpaid: [UnpaidDay(DateTime(2026, 10, 5), 'morning'), UnpaidDay(DateTime(2026, 10, 6), 'morning', absent: false)],
      leaves: [
        Leave(id: 1, workerId: 1, workerName: '', from: DateTime(2026, 10, 12), to: DateTime(2026, 10, 13), kind: 'sick',
            status: 'approved'),
      ],
    );
    expect(m.span, 30);
    expect(m.total, 295000, reason: 'a closed month shows the final pay');
    expect(m.days.length, 31);
    expect((m.days[5], m.days[6], m.days[12], m.days[13], m.days[14]),
        (MonthDay.absent, MonthDay.missing, MonthDay.leave, MonthDay.leave, MonthDay.paid));
    expect(m.days[2], MonthDay.friday);
    expect((m.absentCount, m.missingCount), (1, 1));
    expect(_month(DateTime(2026, 10)).missingCount, 0);
  });

  testWidgets('a day without a list is not shown as an absence', (t) async {
    final month = DateTime(2026, 10);
    AttReportRow row() => AttReportRow.fromMap({
          'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'shift': 'morning', 'monthly_salary': 300000,
          'days_present': 5, 'days_absent': 19, 'net': 110000,
        });
    Future<void> show(MyMonth m) => t.pumpWidget(MaterialApp(
        home: Directionality(
            textDirection: TextDirection.rtl,
            child: Center(child: SizedBox(width: 292, child: MonthCard(data: m, money: true))))));
    await show(MyMonth(month, rows: [row()], unpaid: [
      for (var d = 1; d <= 19; d++) UnpaidDay(DateTime(2026, 10, d), 'morning', absent: d <= 2),
    ]));
    expect(find.text('19'), findsNothing);
    for (final (label, n) in [('ئامادەنەبوون', '2'), ('تۆمار نەکراو', '17'), ('ڕۆژی ئامادە', '5')]) {
      expect(find.text(label), findsOneWidget);
      expect(find.text(n), findsOneWidget, reason: label);
    }
    // سێرڤەری کۆن کە هۆکاری ڕۆژەکان نانێرێت
    await show(MyMonth(month, rows: [row()]));
    expect(find.text('19'), findsOneWidget);
    expect(find.text('تۆمار نەکراو'), findsNothing);
    expect(t.takeException(), isNull);
  });
}
