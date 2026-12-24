// test/home_page_test.dart
//
// 🏠 شاشەی سەرەتا: ئەمڕۆ (هەر تیمێک لیستەکەی ناردووە؟)، «پێویستی بە کارە»، و دوگمەی نوێکردنەوە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/home_dashboard.dart';
import 'package:kalar_waste_attendance/screens/admin/stats_tab.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/refresh_bus.dart';

const _teams = [
  AttTeam(key: 'compactor', name: 'سەیارەی کابیسە'),
  AttTeam(key: 'market', name: 'ناوبازاڕ'),
  AttTeam(key: 'street', name: 'کرێکارانی سەر جادە'),
];
const _empty = MonthStats(teams: [], topAbsent: [], days: [], pending: {}, closed: false);
const _menu = [(Icons.today_rounded, 'ڕۆژانە', 0, 4)];

Future<void> _pump(WidgetTester t, Widget w, {Size size = const Size(1300, 1600)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: w)),
  ));
  await t.pumpAndSettle();
}

StatsTab _home({AdminAlerts? alerts, void Function(String)? onAlert, Future<List<AttSubmission>> Function()? today, MonthStats stats = _empty}) =>
    StatsTab(
      teams: _teams,
      shifts: const [],
      preview: stats,
      menu: _menu,
      menuGrid: false,
      adminAlerts: alerts,
      onAlert: onAlert ?? (_) {},
      notSubmitted: alerts?.notSubmitted.length,
      todayLoader: today ?? () async => const [],
    );

void main() {
  testWidgets('today: each team shows sent with its time, late, or still waiting', (t) async {
    await _pump(
      t,
      _home(
        alerts: const AdminAlerts({}, ['کرێکارانی سەر جادە — شەفتی بەیانیان']),
        today: () async => [
          AttSubmission(
              team: 'compactor',
              shift: 'morning',
              date: DateTime(2026, 12, 24),
              submittedAt: DateTime(2026, 12, 24, 6, 11),
              absentCount: 1,
              totalCount: 66),
        ],
      ),
    );
    final hero = find.byKey(const ValueKey('home-hero'));
    Finder inHero(String s) => find.descendant(of: hero, matching: find.text(s));
    expect(inHero('65 لە 66 ئامادەن'), findsOneWidget);
    expect(inHero('6:11 ب.ن'), findsOneWidget);
    expect(inHero('درەنگە'), findsOneWidget);
    expect(inHero('کاتی ناردن تێپەڕی: شەفتی بەیانیان'), findsOneWidget);
    expect(inHero('چاوەڕێ'), findsOneWidget, reason: 'market still has time');
    expect(t.takeException(), isNull);
  });

  testWidgets('needs attention: four fixed lines; one kind opens its section, several open a page', (t) async {
    final opened = <String>[];
    await _pump(
      t,
      _home(
        alerts: const AdminAlerts({'repairs': 2, 'requests': 1, 'leaves': 3}, []),
        onAlert: opened.add,
      ),
    );
    final card = find.byKey(const ValueKey('home-todo'));
    for (final title in ['کرێکارانی سەر کار', 'لیستی ئامادەبوون', 'داواکاری و پەسەندکردن', 'ئۆتۆمبێل و مەخزەن']) {
      expect(find.descendant(of: card, matching: find.text(title)), findsOneWidget);
    }
    // ئارامەکان هیچ ناکەنەوە
    await t.tap(find.byKey(const ValueKey('todo-کرێکارانی سەر کار')));
    await t.pumpAndSettle();
    expect(opened, isEmpty);

    await t.tap(find.byKey(const ValueKey('todo-ئۆتۆمبێل و مەخزەن')));
    await t.pumpAndSettle();
    expect(opened, ['repairs']);

    await t.tap(find.byKey(const ValueKey('todo-داواکاری و پەسەندکردن')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('alert-requests')), findsOneWidget);
    expect(find.byKey(const ValueKey('alert-leaves')), findsOneWidget);
    expect(find.byKey(const ValueKey('alert-repairs')), findsNothing, reason: 'only the chosen group');
    await t.tap(find.byKey(const ValueKey('alert-leaves')));
    await t.pumpAndSettle();
    expect(opened, ['repairs', 'leaves']);
    expect(t.takeException(), isNull);
  });

  testWidgets('the header refresh asks the server again', (t) async {
    var asked = 0;
    await _pump(
      t,
      _home(
        alerts: const AdminAlerts({}, []),
        today: () async {
          asked++;
          return asked == 1
              ? const []
              : [AttSubmission(team: 'street', shift: 'morning', date: DateTime(2026, 12, 24), absentCount: 0, totalCount: 103)];
        },
      ),
    );
    expect(find.text('هێشتا هیچ لیستێک نەنێردراوە'), findsOneWidget);
    RefreshBus.fire();
    await t.pumpAndSettle();
    expect(asked, 2);
    expect(find.text('103 لە 103 ئامادەن'), findsOneWidget);
  });

  testWidgets('the month cards load again on refresh and keep the old numbers meanwhile', (t) async {
    var asked = 0;
    HomeDashboard dash(int tick) => HomeDashboard(
          month: DateTime(2026, 12),
          refresh: tick,
          onOpen: (_) {},
          loaders: HomeDashLoaders(
            pay: (_) async {
              asked++;
              return [
                AttReportRow(
                    workerId: 1,
                    name: 'x',
                    team: 'street',
                    shift: 'morning',
                    salary: 1000000,
                    absenceDeduction: 0,
                    deductions: 0,
                    overtime: 0,
                    net: asked == 1 ? 500000 : 700000),
              ];
            },
            store: HomeDashLoaders.empty().store,
            workshop: HomeDashLoaders.empty().workshop,
            vehicles: HomeDashLoaders.empty().vehicles,
            docs: HomeDashLoaders.empty().docs,
          ),
        );
    await _pump(t, SingleChildScrollView(child: dash(0)));
    expect(find.text('500,000  دینار'), findsOneWidget);
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Directionality(textDirection: TextDirection.rtl, child: Scaffold(body: SingleChildScrollView(child: dash(1)))),
    ));
    expect(find.text('500,000  دینار'), findsOneWidget, reason: 'no empty flash while loading');
    await t.pumpAndSettle();
    expect(asked, 2);
    expect(find.text('700,000  دینار'), findsOneWidget);
  });

  testWidgets('daily absence: the chart page also lists the numbers', (t) async {
    final stats = MonthStats(
      teams: const [
        TeamStat(team: 'street', name: 'سەر جادە', supervisors: '', workers: 9, present: 95, absent: 5, prevPresent: 0, prevAbsent: 0, missedChecks: 0, mockDays: 0),
      ],
      topAbsent: const [],
      days: [
        (DateTime(DateTime.now().year, DateTime.now().month, 2), 0, 50),
        (DateTime(DateTime.now().year, DateTime.now().month, 3), 5, 50),
      ],
      pending: const {},
      closed: false,
    );
    await _pump(t, _home(alerts: const AdminAlerts({}, []), stats: stats));
    await t.tap(find.byKey(const ValueKey('stat-days')));
    await t.pumpAndSettle();
    expect(find.textContaining('3/${DateTime.now().month}'), findsWidgets);
    expect(find.text('  لە 50'), findsNWidgets(2));
    expect(t.takeException(), isNull);
  });
}
