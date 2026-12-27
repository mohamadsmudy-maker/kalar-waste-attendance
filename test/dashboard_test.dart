// test/dashboard_test.dart — داشبۆردی ئامار: ژمارە بەپێی ڕۆژی هاتن = کۆی ڕۆژەکان ÷ 30
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/dashboard_screen.dart';
import 'package:kalar_waste_attendance/services/dashboard_data.dart';
import 'package:kalar_waste_attendance/services/month_lists.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';

void main() {
  test('workers by attendance days = total days / 30, drivers counted apart', () {
    final m = MonthSummary(DateTime(2026, 11), [
      for (var i = 0; i < 100; i++)
        PayrollRow(workerId: i, name: 'w', job: 'worker', shift: 'morning', workDays: 30, net: 1000),
      for (var i = 0; i < 100; i++)
        PayrollRow(workerId: 200 + i, name: 'w', job: 'worker', shift: 'morning', workDays: 0, net: 0),
      const PayrollRow(workerId: 900, name: 'd', job: 'driver', shift: 'morning', workDays: 15, net: 500),
    ]);
    expect(m.job('worker').count, 200);
    expect(m.job('worker').days, 3000);
    expect(m.job('worker').equivalent, 100);
    expect(m.job('worker').rate, 0.5);
    expect(m.job('driver').count, 1);
    expect(m.job('driver').equivalent, 0.5);
    expect(m.salary, 100500);
  });

  test('people: each person once, unlinked payroll rows counted', () {
    final m = MonthSummary(DateTime(2026, 11), [
      const PayrollRow(workerId: 1, name: 'a', job: 'worker', shift: 'morning', net: 100),
      const PayrollRow(workerId: 1, name: 'a', job: 'worker', shift: 'evening', net: 50),
      const PayrollRow(workerId: 2, name: 'b', job: 'driver', shift: 'morning', net: 200),
      const PayrollRow(workerId: 0, name: 'new', job: 'worker', shift: 'morning', net: 10),
    ]);
    expect(m.people, 3);
    expect(m.salary, 360);
  });

  testWidgets('payroll total of all staff is shown in full for each month', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 2400));
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1);
    await t.pumpWidget(
      MaterialApp(
        home: StatsDashboardScreen(
          loader: (m) async => m == last
              ? [
                  const PayrollRow(
                    workerId: 1,
                    name: 'a',
                    job: 'worker',
                    shift: 'morning',
                    workDays: 30,
                    net: 94000000,
                  ),
                  const PayrollRow(workerId: 2, name: 'b', job: 'staff', shift: 'morning', workDays: 30, net: 307400),
                ]
              : m.isBefore(last)
              ? [const PayrollRow(workerId: 1, name: 'a', job: 'worker', shift: 'morning', workDays: 30, net: 90000000)]
              : const <PayrollRow>[],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('کۆی مووچەی هەموو ستاف'), findsOneWidget);
    expect(find.text('94,307,400'), findsWidgets);
    expect(find.text('2 کەس لە لیستی مووچە'), findsOneWidget);
    expect(find.textContaining('4,307,400 زیاتر'), findsOneWidget);
    expect(find.text('90,000,000'), findsWidgets);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('months without attendance are hidden or marked, never compared', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 2600));
    final now = DateTime.now();
    final last = DateTime(now.year, now.month - 1), prev = DateTime(now.year, now.month - 2);
    await t.pumpWidget(
      MaterialApp(
        home: StatsDashboardScreen(
          loader: (m) async => [
            PayrollRow(
              workerId: 1,
              name: 'a',
              job: 'worker',
              shift: 'morning',
              workDays: 30,
              net: m == prev ? 9000000 : 2000000,
            ),
          ],
          // دوو مانگ پێش: تەواو؛ مانگی پێشوو: یەک ڕۆژ؛ پێشتر: هیچ
          coverage: (from, to) async => {prev: 26, last: 1, DateTime(now.year, now.month): 1},
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('بەراورد ناکرێت'), findsOneWidget);
    expect(find.textContaining('تەنها 1 ڕۆژ'), findsOneWidget);
    expect(find.byIcon(Icons.trending_down_rounded), findsNothing);
    expect(find.textContaining('مانگی پێش دەستپێکردنی تۆمارکردن'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  // مانگێکی داخراو بە ئامادەبوونی تەواو، مانگێکی داخراو کە لە Excelـەوە هاتووە (ئامادەبوونی 1 ڕۆژ)،
  // و مانگی ئێستا کە هەموو ڕۆژێک تەنها هەندێک تیم لیستی ناردووە
  group('closed months are final, open months are judged by their lists', () {
    final now = DateTime.now();
    final cur = DateTime(now.year, now.month), last = DateTime(now.year, now.month - 1), prev = DateTime(now.year, now.month - 2);
    Future<List<DateTime>> open(WidgetTester t, {required int missing, int small = 0}) async {
      final asked = <DateTime>[];
      await t.binding.setSurfaceSize(const Size(420, 2600));
      addTearDown(() => t.binding.setSurfaceSize(null));
      await t.pumpWidget(MaterialApp(
        home: StatsDashboardScreen(
          loader: (m) async => m.isBefore(prev)
              ? const []
              : [
                  PayrollRow(
                      workerId: 1,
                      name: 'a',
                      job: 'worker',
                      shift: 'morning',
                      workDays: 26,
                      net: m == prev ? 95000000 : m == last ? 94000000 : 40000000),
                ],
          coverage: (from, to) async => {prev: 26, last: 1, cur: 25},
          closed: () async => [
            for (final m in [prev, last]) ClosedMonth(month: m, closedAt: null, closedBy: 'ئیدارە'),
          ],
          lists: (m, {days}) async {
            asked.add(m);
            return MonthLists([
              ListGap(team: 'street', shift: 'morning', people: 100, expected: 25, missing: missing),
              ListGap(team: 'market', shift: 'evening', people: 3, expected: 25, missing: small),
            ], days: days!, workDays: 25);
          },
        ),
      ));
      await t.pumpAndSettle();
      return asked;
    }

    testWidgets('an imported month is complete; missing lists make the open month incomplete', (t) async {
      final asked = await open(t, missing: 20);
      expect(asked, [cur], reason: 'a closed month needs no question to the server');
      // مانگی پێشوو هەڵبژێردراوە: تەواوە و بەراورد دەکرێت
      expect(find.textContaining('1,000,000 کەمتر'), findsOneWidget);
      expect(find.text('بەراورد ناکرێت'), findsNothing);
      expect(find.textContaining('تەنها 1 ڕۆژ'), findsNothing);
      // مانگی ئێستا
      await t.tap(_month(cur));
      await t.pumpAndSettle();
      expect(find.textContaining('20 لیست لە 50 لیستی ئامادەبوون'), findsOneWidget);
      expect(find.text('بەراورد ناکرێت'), findsOneWidget);
    });

    testWidgets('a running month with all its lists is not compared with a whole month', (t) async {
      // تیمێکی 3 کەسی کە لیست نانێرێت مانگەکە ناکات بە ناتەواو
      await open(t, missing: 0, small: 25);
      await t.tap(_month(cur));
      await t.pumpAndSettle();
      expect(find.textContaining('نەنێردراون'), findsNothing);
      expect(find.text('مانگەکە بەردەوامە'), findsOneWidget);
      expect(find.byIcon(Icons.trending_down_rounded), findsNothing);
    });
  });
}

/// ستوونی مانگێک لە هێڵی سەرپەڕە
Finder _month(DateTime m) => find.byWidgetPredicate((w) =>
    w is Semantics &&
    w.properties.button == true &&
    w.properties.label ==
        const [
          'کانوونی 2', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران', //
          'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی 1', 'تشرینی 2', 'کانوونی 1',
        ][m.month - 1]);
