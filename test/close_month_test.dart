// 🔒 داخستنی مانگ: پێش داخستن دەردەکەوێت کام لیستی ئامادەبوون نەنێردراوە.
// ignore_for_file: invalid_use_of_visible_for_testing_member
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/month_lists.dart';
import 'package:kalar_waste_attendance/widgets/pro_ui.dart';

const _teams = [
  AttTeam(key: 'street', name: 'سەر جادە'),
  AttTeam(key: 'compactor', name: 'کابیسە'),
  AttTeam(key: 'market', name: 'ناوبازاڕ'),
];
const _shifts = [AttShift(key: 'morning', name: 'بەیانیان'), AttShift(key: 'evening', name: 'ئێواران')];

ListGap _gap(String team, int missing, {int people = 10, String shift = 'morning'}) =>
    ListGap(team: team, shift: shift, people: people, expected: 26, missing: missing);

DateTime _d(int day) => DateTime(2026, 12, day);

void main() {
  // تیمی جادە تەنها لە 26ـی مانگەوە لیستی ناردووە: 21 ڕۆژەکەی پێشووش پارەیان نییە
  test('every working day without a list counts, also before the first list of a team', () {
    AttWorker w(int id, String team, List<AttShiftSalary> s, {String pay = 'attendance', bool active = true}) =>
        AttWorker(id: id, team: team, name: 'w$id', shifts: s, payMode: pay, active: active);
    const m = AttShiftSalary('morning', 330000);
    final l = MonthLists.of(
      month: _d(1),
      today: DateTime(2026, 12, 28, 9),
      holidays: [_d(10)],
      workers: [
        w(1, 'street', [m]),
        w(2, 'street', [m, const AttShiftSalary('evening', 210000, team: 'market')]),
        w(3, 'street', [m], pay: 'fixed'),
        w(4, 'street', [m], active: false),
        w(5, 'supervisors', [m]),
      ],
      sent: {('street', 'morning', _d(26)), ('street', 'morning', _d(27)), ('market', 'evening', _d(27)), ('street', 'morning', _d(28))},
    );
    // 1–27ـی 12: 27 ڕۆژ − 4 هەینی − 1 پشوو = 22
    expect([for (final g in l.worst) (g.team, g.shift, g.people, g.missing, g.expected)], [
      ('street', 'morning', 2, 20, 22),
      ('market', 'evening', 1, 21, 22),
    ]);
    expect((l.missing, l.expected, l.workDays), (41, 44, 22));
    expect(l.covered, closeTo(5 / 66, 1e-9));
    // مانگێکی تەواوبوو: هەموو ڕۆژەکانی
    expect(
        MonthLists.of(month: _d(1), today: DateTime(2027, 1, 3), workers: [w(1, 'street', [m])], holidays: const [], sent: const {})
            .expected,
        27);
  });

  final now = DateTime.now();
  final last = DateTime(now.year, now.month - 1);
  late List<DateTime> closed;

  Future<void> open(WidgetTester t, Future<MonthLists> Function(DateTime) lists,
      {Size size = const Size(1280, 900), String answer = 'ok'}) async {
    closed = [];
    await t.binding.setSurfaceSize(size);
    debugReportLoader = (m) async =>
        [const AttReportRow(workerId: 1, name: 'ئارام', team: 'street', shift: 'morning', net: 100000)];
    debugMonthLists = lists;
    debugCloseMonth = (m) async {
      closed.add(m);
      return answer;
    };
    addTearDown(() {
      debugReportLoader = null;
      debugMonthLists = null;
      debugCloseMonth = null;
      FeatureService.current.value = const Features();
    });
    await t.pumpWidget(const MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: AdminAttendanceScreen(preview: (_teams, _shifts), initialTab: 5),
      ),
    ));
    await t.pump(const Duration(milliseconds: 300));
    // مانگی ئێستا داناخرێت
    expect(find.widgetWithText(FilledButton, 'داخستن'), findsNothing);
    await t.tap(find.descendant(of: find.byType(ProMonthBar), matching: find.byTooltip('مانگی پێشوو')).first);
    await t.pump(const Duration(milliseconds: 300));
    final button = find.widgetWithText(FilledButton, 'داخستن').first;
    // لە مۆبایل کارتەکە لە خوارەوەی پەڕەکەیە
    for (var i = 0; i < 20 && find.widgetWithText(FilledButton, 'داخستن').evaluate().isEmpty; i++) {
      await t.dragFrom(Offset(size.width / 2, size.height * .6), const Offset(0, -200));
      await t.pump(const Duration(milliseconds: 400));
    }
    await t.ensureVisible(button);
    await t.pump(const Duration(milliseconds: 300));
    await t.tap(button);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
  }

  Future<void> done(WidgetTester t) async {
    expect(t.takeException(), isNull);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 6));
    await t.binding.setSurfaceSize(null);
  }

  testWidgets('a month that ends on a Friday waits for its Saturday', (t) async {
    await open(t, (m) async => const MonthLists([]), answer: 'not_ended');
    await t.tap(find.byKey(const Key('month-lock-yes')));
    await t.pump(const Duration(milliseconds: 300));
    await t.pump(const Duration(milliseconds: 300));
    expect(closed, [last]);
    expect(find.textContaining('دوای تەواوبوونی ڕۆژی شەممە دایبخە'), findsOneWidget);
    await done(t);
  });

  testWidgets('missing lists are named before the month is closed', (t) async {
    await open(t, (m) async {
      expect(m, last);
      return MonthLists([_gap('market', 24, people: 19), _gap('compactor', 0, people: 60), _gap('street', 21, people: 103)]);
    });
    expect(find.text('45 لیستی ئامادەبوون نەنێردراون'), findsOneWidget);
    // زۆرترین کاریگەری لەسەر مووچە لە سەرەوە؛ ئەوەی هەموو لیستەکانی نێردراون باسی ناکرێت
    final box = find.byKey(const Key('month-missing-lists'));
    final names = [
      for (final e in find.descendant(of: box, matching: find.textContaining('— بەیانیان')).evaluate()) (e.widget as Text).data
    ];
    expect(names, ['سەر جادە — بەیانیان (103 کەس)', 'ناوبازاڕ — بەیانیان (19 کەس)']);
    expect(find.text('21 لە 26 ڕۆژ'), findsOneWidget);
    expect(find.textContaining('ڕۆژی بێ لیست پارەی نییە'), findsOneWidget);
    await t.tap(find.text('نەخێر'));
    await t.pump(const Duration(milliseconds: 600));
    expect(closed, isEmpty);

    await t.tap(find.widgetWithText(FilledButton, 'داخستن').first);
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 600));
    await t.tap(find.text('هەر دایبخە'));
    await t.pump(const Duration(milliseconds: 600));
    expect(closed, [last]);
    await done(t);
  });

  testWidgets('all lists sent, or the attendance came from Excel: no warning', (t) async {
    final sent = MonthLists([_gap('street', 0), _gap('market', 0)]);
    final excel = MonthLists([_gap('street', 26), _gap('market', 26)], days: 26, workDays: 26);
    expect((sent.imported, excel.imported), (false, true));
    expect(MonthLists([_gap('street', 26)], days: 3, workDays: 26).imported, isFalse, reason: 'an empty month is not an import');
    await open(t, (m) async => excel);
    expect(find.byKey(const Key('month-missing-lists')), findsNothing);
    await t.tap(find.text('دایبخە'));
    await t.pump(const Duration(milliseconds: 600));
    expect(closed, [last]);
    await done(t);
  });

  testWidgets('phone, many teams, pay without lists: the text fits and says what happens', (t) async {
    FeatureService.current.value = const Features({'pay_by_days': false});
    await open(t, (m) async => MonthLists([for (var i = 1; i <= 8; i++) _gap('تیمێکی ناو درێژ لە ژمارە $i', i)]),
        size: const Size(360, 640));
    expect(find.text('36 لیستی ئامادەبوون نەنێردراون'), findsOneWidget);
    expect(find.text('و 3 شوێنی تر'), findsOneWidget);
    expect(find.textContaining('کەم نەکراوەتەوە'), findsOneWidget);
    expect(find.textContaining('پارەی نییە'), findsNothing);
    await done(t);
  });

  testWidgets('no answer about the lists: said openly, closing is still possible', (t) async {
    await open(t, (m) async => throw Exception('offline'));
    expect(find.text('نەزانرا هەموو لیستەکان نێردراون یان نا'), findsOneWidget);
    await t.tap(find.text('هەر دایبخە'));
    await t.pump(const Duration(milliseconds: 600));
    expect(closed, [last]);
    await done(t);
  });
}
