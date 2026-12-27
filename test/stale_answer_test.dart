// گۆڕینی خێرای مانگ یان ڕۆژ: وەڵامی کۆن کە درەنگ دێت نابێت لە ژێر ناونیشانی نوێدا دەربکەوێت.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/staff_reports.dart';
import 'package:kalar_waste_attendance/screens/worker_month_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';
import 'package:kalar_waste_attendance/widgets/pro_ui.dart';

const teams = [AttTeam(key: 'street', name: 'سەر جادە')];
const shifts = [AttShift(key: 'morning', name: 'بەیانیان')];

/// وەڵامی یەکەم هێواشە (0.9 چرکە)، ئەوانی دواتر خێران
Future<void> slowFirst(int nth) => Future<void>.delayed(Duration(milliseconds: nth == 0 ? 900 : 150));

Iterable<String> texts() => [
      for (final e in find.byType(RichText).evaluate()) (e.widget as RichText).text.toPlainText(),
    ];

Widget admin(int tab) => MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: AdminAttendanceScreen(preview: (teams, shifts), initialTab: tab),
      ),
    );

Future<void> done(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
  await t.pump(const Duration(seconds: 5));
  await t.binding.setSurfaceSize(null);
}

void main() {
  testWidgets('salary tab: the rows always belong to the month in the title', (t) async {
    await t.binding.setSurfaceSize(const Size(1536, 793));
    final now = DateTime.now();
    var n = 0;
    debugReportLoader = (m) async {
      await slowFirst(n++);
      final live = m == DateTime(now.year, now.month);
      return [
        AttReportRow(
            workerId: 1, name: live ? 'ئەم مانگە' : 'مانگی پێشوو', team: 'street', shift: 'morning', net: live ? 111111 : 222222),
      ];
    };
    addTearDown(() => debugReportLoader = null);
    await t.pumpWidget(admin(5));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.descendant(of: find.byType(ProMonthBar), matching: find.byTooltip('مانگی پێشوو')).first);
    await t.pump(const Duration(milliseconds: 300));
    expect(texts().any((s) => s.contains('222,222')), isTrue);
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump(const Duration(milliseconds: 100));
    expect(texts().any((s) => s.contains('222,222')), isTrue);
    expect(texts().any((s) => s.contains('111,111')), isFalse, reason: 'the late answer of the other month');
    await done(t);
  });

  testWidgets('daily tab: the list always belongs to the day in the title', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    var n = 0;
    debugDailyLoader = (d) async {
      final first = n == 0;
      await slowFirst(n++);
      return (
        <AttSubmission>[],
        {
          'street/morning': [
            for (var i = 0; i < (first ? 7 : 3); i++) AttRosterEntry(workerId: i, name: 'w$i', hasPhone: false),
          ],
        },
      );
    };
    addTearDown(() => debugDailyLoader = null);
    await t.pumpWidget(admin(4));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.byTooltip('ڕۆژی پێشوو').first);
    await t.pump(const Duration(milliseconds: 300));
    expect(texts().any((s) => s.contains('3 کەس')), isTrue, reason: '${texts().toList()}');
    await t.pump(const Duration(milliseconds: 1500));
    await t.pump(const Duration(milliseconds: 100));
    expect(texts().any((s) => s.contains('3 کەس')), isTrue);
    expect(texts().any((s) => s.contains('7 کەس')), isFalse, reason: 'the late answer of the other day');
    await done(t);
  });

  testWidgets('one person: the calendar always belongs to the month in the title', (t) async {
    await t.binding.setSurfaceSize(const Size(416, 1539));
    var n = 0;
    await t.pumpWidget(MaterialApp(
      home: WorkerMonthScreen(
        workerId: 1,
        name: 'x',
        teamName: 't',
        shifts: shifts,
        initialMonth: DateTime(2026, 6),
        loader: (id, m) async {
          final first = n == 0;
          await slowFirst(n++);
          return [
            for (var d = 1; d <= 10; d++)
              DayStatus(day: DateTime(m.year, m.month, d), shift: 'morning', status: first ? 'absent' : 'present'),
          ];
        },
      ),
    ));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.byTooltip('پێشوو'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('مانگی 5'), findsOneWidget);
    expect(find.text('ئامادە 10'), findsOneWidget, reason: '${texts().toList()}');
    final before = texts().toList();
    await t.pump(const Duration(milliseconds: 1500));
    expect(texts().toList(), before, reason: 'the late answer of June changes nothing');
    await done(t);
  });

  testWidgets('supervisors report and expiring documents: the last choice wins', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 900));
    var n = 0;
    await t.pumpWidget(MaterialApp(
      home: ExpiringDocsScreen(
        teams: teams,
        loader: (days) async {
          await slowFirst(n++);
          return [
            ExpiringDoc(
                workerId: 1, name: 'بۆ $days ڕۆژ', team: 'street', title: 'ناسنامە', owner: 'خۆی',
                expiresOn: DateTime(2027), daysLeft: 20),
          ];
        },
      ),
    ));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(find.text('90 ڕۆژی داهاتوو'));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('بۆ 90 ڕۆژ'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 1500));
    expect(find.text('بۆ 90 ڕۆژ'), findsOneWidget, reason: 'not the late answer for 60 days');
    await done(t);
  });
}
