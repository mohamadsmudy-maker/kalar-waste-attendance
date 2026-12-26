// test/admin_nav_test.dart
//
// 📱 پانێڵی سەرپەرشتیار لە مۆبایل: «ئەمڕۆ» لاپەڕەیەکە (نەک پەنجەرە)، و هەر بەشێک دوگمەی گەڕانەوەی هەیە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/summary_tab.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  const teams = [AttTeam(key: 'bazar', name: 'ناوبازاڕ')];
  const shifts = [AttShift(key: 'morning', name: 'بەیانیان'), AttShift(key: 'evening', name: 'ئێواران')];

  Future<void> pump(WidgetTester t, {int tab = 0}) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    await t.pumpWidget(
      MaterialApp(
        home: AdminAttendanceScreen(preview: (teams, shifts), initialTab: tab),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('today page replaces the old "more" sheet and holds sign-out', (t) async {
    await pump(t);
    expect(find.text('زیاتر'), findsNothing);
    await t.tap(find.text('کورتەی ئەمڕۆ').last);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('پێویستی بە کارە'), findsOneWidget);
    expect(find.text('هیچ شتێک چاوەڕوانت نییە'), findsOneWidget);
    expect(find.text('کورتەڕێ'), findsOneWidget);
    await t.scrollUntilVisible(find.text('چوونەدەرەوە'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('چوونەدەرەوە'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('home leads with today, lists what needs action, and keeps all sections in one card', (t) async {
    await pump(t);
    expect(find.byKey(const ValueKey('home-hero')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('home-hero')), matching: find.text('ژینگەپارێزی کەلار')), findsNothing, reason: 'the hero shows today, not the app name');
    expect(find.text('هێشتا هیچ لیستێک نەنێردراوە'), findsOneWidget);
    expect(find.byKey(const ValueKey('home-todo')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-grid')), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('the map sits in the last place of the daily work rows, level with the others, one tap away', (t) async {
    await pump(t);
    final grid = find.byKey(const ValueKey('home-grid'));
    Rect icon(IconData i) => t.getRect(find.descendant(of: grid, matching: find.byIcon(i)));
    final map = icon(Icons.map_rounded), report = icon(Icons.payments_rounded), place = icon(Icons.share_location_rounded);
    expect((map.top, map.top), (report.top, place.top), reason: 'one line, whether the name takes one row or two');
    expect(map.left, lessThan(report.left), reason: 'the empty place on the left');
    expect(find.descendant(of: grid, matching: find.text('نەخشەی کرێکاران')), findsOneWidget);

    await t.ensureVisible(find.descendant(of: grid, matching: find.byIcon(Icons.map_rounded)));
    await t.pump();
    await t.tap(find.descendant(of: grid, matching: find.byIcon(Icons.map_rounded)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(TrackingScreen), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));

    // هیچ تیمێک نییە: نەخشەکەش نییە
    await t.pumpWidget(const MaterialApp(home: AdminAttendanceScreen(preview: ([], shifts))));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byIcon(Icons.map_rounded), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('a section opened from home has a back button to home', (t) async {
    await pump(t, tab: 1);
    expect(find.byTooltip('گەڕانەوە'), findsOneWidget);
    await t.tap(find.byTooltip('گەڕانەوە'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('گەڕانەوە'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('system back from a section returns home instead of closing', (t) async {
    await pump(t, tab: 6);
    expect(find.byTooltip('گەڕانەوە'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('گەڕانەوە'), findsNothing);
    expect(find.byType(AdminAttendanceScreen), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('today page shows the last week', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 2000));
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SummaryTab(
          shifts: shifts,
          alerts: const AdminAlerts({'leaves': 2}, ['ناوبازاڕ — بەیانیان']),
          loader: () async => ('هاوڕێ', [
                AttSubmission(team: 'bazar', shift: 'morning', date: _d, absentCount: 3, totalCount: 40),
              ]),
          weeklyLoader: () async => WeeklyReport.fromJson({
            'from': '2026-12-03', 'to': '2026-12-09', 'present': 900, 'absent': 100,
            'top_absent': [{'worker_id': 5, 'name': 'ئارام', 'days': 4}],
            'deductions': 25000, 'deduction_count': 2, 'overtime_count': 0, 'leaves': 0, 'complaints': 1,
          }),
          onOpen: (_) {},
          onFaces: () {},
          onSignOut: () {},
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('، هاوڕێ'), findsOneWidget);
    expect(find.text('37'), findsOneWidget, reason: 'present today');
    expect(find.text('داوای مۆڵەت'), findsOneWidget);
    expect(find.text('لیستی نەنێردراو'), findsOneWidget, reason: 'not-submitted teams are one compact tile');
    await t.tap(find.byKey(const Key('todo-not_submitted')));
    await t.pumpAndSettle();
    expect(find.text('ناوبازاڕ — بەیانیان'), findsOneWidget);
    Navigator.of(t.element(find.text('ناوبازاڕ — بەیانیان'))).pop();
    await t.pumpAndSettle();
    expect(find.text('هەفتەی ڕابردوو'), findsOneWidget);
    expect(find.text('3/12 – 9/12'), findsOneWidget);
    expect(find.text('90٪'), findsOneWidget);
    expect(find.text('2 لێبڕین • 25,000'), findsOneWidget);
    expect(find.text('ئارام'), findsOneWidget);
    expect(find.text('4 ڕۆژ'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('home menu is grouped and has store + workshop', (t) async {
    await pump(t);
    for (final g in ['کاری ڕۆژانە', 'ئۆتۆمبێل و مەخزەن', 'سیستەم']) {
      await t.scrollUntilVisible(find.text(g).first, 150, scrollable: find.byType(Scrollable).first);
      expect(find.text(g), findsWidgets);
    }
    expect(find.text('مەخزەن'), findsOneWidget);
    expect(find.text('وەرشە'), findsOneWidget);
    // ئەکاونت، ڕاپۆرتەکان و کۆنترۆڵ لە ناو کارمەندان، ڕاپۆرت و ڕێکخستنن
    for (final l in ['ڕاپۆرت', 'کارمەندان', 'ڕێکخستن']) {
      expect(find.text(l), findsWidgets);
    }
    expect(find.text('ئەکاونتەکان'), findsNothing);
    expect(find.text('کۆنترۆڵ'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('staff page has clear add + accounts buttons', (t) async {
    debugWorkersLoader = () async => const [
          AttWorker(id: 1, team: 'bazar', name: 'هێمن عومەر', shifts: [AttShiftSalary('morning', 300000)]),
        ];
    addTearDown(() => debugWorkersLoader = null);
    await pump(t, tab: 3);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const ValueKey('workers-add')), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('workers-accounts')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('acc-bulk-create')), findsOneWidget);
    // هەڵوەشاندنەوەی هەموو QR: پێش هەر شتێک پرسیار دەکات
    final revoke = find.byKey(const Key('acc-revoke-all-qr'));
    expect(revoke, findsOneWidget);
    await t.ensureVisible(revoke);
    await t.tap(revoke);
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('هەموو کارتەکانی QR هەڵبوەشێنرێتەوە؟'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('staff search stays at the top while the list scrolls', (t) async {
    debugWorkersLoader = () async => [
          for (var i = 1; i <= 40; i++)
            AttWorker(id: i, team: 'bazar', name: 'کرێکار $i', shifts: const [AttShiftSalary('morning', 300000)]),
        ];
    addTearDown(() => debugWorkersLoader = null);
    await pump(t, tab: 3);
    await t.pump(const Duration(milliseconds: 300));
    final search = find.widgetWithText(TextField, 'گەڕان بە ناو یان ژمارە…');
    expect(search, findsOneWidget);
    await t.drag(find.byType(CustomScrollView).first, const Offset(0, -2500));
    await t.pump(const Duration(milliseconds: 300));
    // گەڕان هێشتا دیارە و لە ناو شاشەکەدایە
    expect(search.hitTestable(), findsOneWidget);
    final y = t.getTopLeft(search).dy;
    expect(y >= 0 && y < 400, isTrue, reason: 'search at $y');
    // کرێکاری کۆتایی گەیشتە بەرچاو
    expect(find.text('کرێکار 40'), findsWidgets);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('requests, leaves and complaints live in one «داواکاری» section', (t) async {
    await pump(t);
    final grid = find.byKey(const ValueKey('home-grid'));
    expect(find.descendant(of: grid, matching: find.text('داواکاری')), findsOneWidget);
    expect(find.descendant(of: grid, matching: find.text('مۆڵەت')), findsNothing);
    expect(find.descendant(of: grid, matching: find.text('سکاڵاکان')), findsNothing);

    await t.ensureVisible(find.descendant(of: grid, matching: find.text('داواکاری')));
    await t.pump();
    await t.tap(find.descendant(of: grid, matching: find.text('داواکاری')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    // هەموو داواکارییەکان لێرەن: کرێکار، مۆڵەت، ئەکاونت، وێنە و گۆڕینی ئۆتۆمبێل (سکاڵا لابراوە)
    for (final l in ['داواکاری', 'مۆڵەت', 'ئەکاونت', 'وێنەی سەرەکی', 'گۆڕینی ئۆتۆمبێل']) {
      expect(find.byKey(Key('sub-$l')), findsOneWidget);
    }
    expect(find.byKey(const Key('sub-سکاڵا')), findsNothing);
    expect(t.takeException(), isNull);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('computer: a section opened from home has a back button, and back returns step by step', (t) async {
    await t.binding.setSurfaceSize(const Size(1600, 1000));
    await t.pumpWidget(const MaterialApp(home: AdminAttendanceScreen(preview: (teams, shifts))));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const Key('admin-back')), findsNothing, reason: 'nothing to go back to from home');
    final tabs = DefaultTabController.of(t.element(find.byKey(const Key('admin-search'))));
    tabs.animateTo(5);
    await t.pump(const Duration(milliseconds: 500));
    tabs.animateTo(7);
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.byKey(const Key('admin-back')));
    await t.pump(const Duration(milliseconds: 500));
    expect(tabs.index, 5);
    await t.tap(find.byKey(const Key('admin-back')));
    await t.pump(const Duration(milliseconds: 500));
    expect(tabs.index, 0);
    expect(find.byKey(const Key('admin-back')), findsNothing);
    await t.binding.setSurfaceSize(null);
  });
}

final _d = DateTime(2026, 12, 9);
