// test/admin_nav_test.dart
//
// 📱 پانێڵی سەرپەرشتیار لە مۆبایل: «ئەمڕۆ» لاپەڕەیەکە (نەک پەنجەرە)، و هەر بەشێک دوگمەی گەڕانەوەی هەیە.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/tracking_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/duty_review_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/announcements_screen.dart';
import 'package:kalar_waste_attendance/screens/places/work_places_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/quick_search.dart';
import 'package:kalar_waste_attendance/screens/admin/weekly_screen.dart';
import 'package:kalar_waste_attendance/screens/worker_profile_screen.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/app_settings.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/widgets/pro_bottom_nav.dart';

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

  testWidgets('one home page: no second summary, and reports are in the bottom bar', (t) async {
    await pump(t);
    expect(find.text('کورتەی ئەمڕۆ'), findsNothing);
    final bar = find.byType(ProBottomNav);
    for (final l in ['ئامار', 'ڕۆژانە', 'داواکاری', 'کارمەندان', 'ڕاپۆرت']) {
      expect(find.descendant(of: bar, matching: find.text(l)), findsOneWidget, reason: l);
    }
    await t.tap(find.descendant(of: bar, matching: find.text('ڕاپۆرت')));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byKey(const Key('sub-مووچەی مانگ')), findsOneWidget);
    expect(find.byKey(const Key('sub-ڕاپۆرتەکان')), findsOneWidget);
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

  testWidgets('the last week has its own page', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 1400));
    await t.pumpWidget(MaterialApp(
      home: WeeklyScreen(
        shifts: shifts,
        loader: () async => WeeklyReport.fromJson({
          'from': '2026-12-03', 'to': '2026-12-09', 'present': 900, 'absent': 100,
          'top_absent': [{'worker_id': 5, 'name': 'ئارام', 'days': 4}],
          'deductions': 25000, 'deduction_count': 2, 'overtime_count': 0, 'leaves': 0, 'complaints': 1,
        }),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('3/12 – 9/12'), findsOneWidget);
    expect(find.text('90٪'), findsOneWidget);
    expect(find.text('25,000 د.'), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('week-absent-5')), matching: find.text('ئارام')), findsOneWidget);
    expect(find.text('4 ڕۆژ'), findsOneWidget);

    // هەفتەیەکی بەتاڵ و بێ ئینتەرنێت
    await t.pumpWidget(MaterialApp(home: WeeklyScreen(key: UniqueKey(), loader: () async => null)));
    await t.pumpAndSettle();
    expect(find.text('لەم هەفتەیەدا هیچ ئامادەبوونێک تۆمار نەکراوە'), findsOneWidget);
    await t.pumpWidget(MaterialApp(home: WeeklyScreen(key: UniqueKey(), loader: () async => throw Exception('offline'))));
    await t.pumpAndSettle();
    expect(find.text('نەتوانرا بار بکرێت'), findsOneWidget);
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
    // «سیستەم»: ڕێکخستن + سێ کورتەڕێ
    for (final l in ['ئەکاونتەکان', 'وێنەی سەرەکی', 'لیستەکان بە Excel']) {
      expect(find.text(l), findsOneWidget, reason: l);
    }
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

  testWidgets('computer: the side list stays beside every section, and back returns to where you were', (t) async {
    await t.binding.setSurfaceSize(const Size(1536, 793));
    await t.pumpWidget(const MaterialApp(home: AdminAttendanceScreen(preview: (teams, shifts))));
    await t.pump(const Duration(milliseconds: 500));
    final side = find.byKey(const Key('admin-side'));
    Finder item(String l) => find.descendant(of: side, matching: find.text(l));
    bool active(String l) => t.widget<Text>(item(l)).style!.fontWeight == FontWeight.w800;
    Future<void> go(Finder f) async {
      await t.tap(f);
      for (var i = 0; i < 12; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
    }

    // ڕێکخستن و چوونەدەرەوە لە شاشەی ئاساییدا دیارن، بێ خشاندن
    expect(find.byKey(const Key('side-out')).hitTestable(), findsOneWidget);
    expect(find.byKey(const Key('side-settings')).hitTestable(), findsOneWidget);
    // هەموو بەشەکان پێکەوە دیارن لە پەنجەرەیەکی 793 بەرزدا
    for (final l in ['ئامار', 'وەرشە', 'ڕێکخستن', 'وێنەی سەرەکی']) {
      expect(item(l).hitTestable(), findsOneWidget, reason: l);
    }
    expect(active('ئامار'), isTrue);

    await go(item('شوێنی کارکردن'));
    expect(find.byType(WorkPlacesScreen), findsOneWidget);
    expect(side.hitTestable(), findsOneWidget, reason: 'the list is still there');
    expect((active('شوێنی کارکردن'), active('ئامار')), (true, false));
    expect(t.getSize(find.byType(WorkPlacesScreen)).width, 1536 - 252);

    // 👁 هاتنی نائاسایی: لە لیستی لادا، لەگەڵ ئەوانی تر
    await go(item('پێداچوونەوەی هاتن'));
    expect(find.byType(DutyReviewScreen), findsOneWidget);
    expect(find.byType(WorkPlacesScreen, skipOffstage: false), findsNothing);
    await go(item('شوێنی کارکردن'));

    // لە بەشێکەوە بۆ بەشێکی تر: یەکەم دادەخرێت، نەک لەسەر یەک کەڵەکە بن
    await go(item('ئاگاداری'));
    expect(find.byType(AnnouncementsScreen), findsOneWidget);
    expect(find.byType(WorkPlacesScreen, skipOffstage: false), findsNothing);
    await go(item('ئاگاداری'));
    expect(find.byType(AnnouncementsScreen, skipOffstage: false), findsOneWidget, reason: 'not opened twice');

    await go(item('ڕۆژانە'));
    expect(find.byType(AnnouncementsScreen, skipOffstage: false), findsNothing);
    expect(active('ڕۆژانە'), isTrue);

    // گەڕانەوە لە بەشێکەوە دەچێتەوە ئەو شوێنەی لێی هاتبووین
    await go(item('ئاگاداری'));
    await go(find.byType(BackButton));
    expect(find.byType(AnnouncementsScreen, skipOffstage: false), findsNothing);
    expect(active('ڕۆژانە'), isTrue);
    expect(t.takeException(), isNull);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('computer: a person found by search opens beside the side list', (t) async {
    QuickSearch.workersLoader = () async => const [AttWorker(id: 5, team: 'bazar', name: 'هێمن عومەر')];
    QuickSearch.vehiclesLoader = () async => const [];
    addTearDown(() {
      QuickSearch.workersLoader = null;
      QuickSearch.vehiclesLoader = null;
    });
    await t.binding.setSurfaceSize(const Size(1536, 793));
    await t.pumpWidget(const MaterialApp(home: AdminAttendanceScreen(preview: (teams, shifts))));
    await t.pump(const Duration(milliseconds: 500));
    await t.tap(find.byKey(const Key('admin-search')));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'هێمن');
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.text('هێمن عومەر').last);
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(WorkerProfileScreen), findsOneWidget);
    expect(find.byKey(const Key('admin-side')).hitTestable(), findsOneWidget);
    expect(t.getSize(find.byType(WorkerProfileScreen)).width, 1536 - 252);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('computer: the side list folds to icons (button or Ctrl+B) and the page gets the room', (t) async {
    AppSettings.sideCollapsed.value = false;
    addTearDown(() => AppSettings.sideCollapsed.value = false);
    await t.binding.setSurfaceSize(const Size(1536, 793));
    await t.pumpWidget(const MaterialApp(home: AdminAttendanceScreen(preview: (teams, shifts))));
    await t.pump(const Duration(milliseconds: 500));
    final side = find.byKey(const Key('admin-side'));
    expect(t.getSize(side).width, 252);
    await t.tap(find.byKey(const Key('side-toggle')));
    for (var i = 0; i < 5; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getSize(side).width, 76);
    expect(find.descendant(of: side, matching: find.text('شوێنی کارکردن')), findsNothing, reason: 'icons only');
    // ناوەکە لە Tooltip دا دەمێنێتەوە و دوگمەکە هێشتا کار دەکات
    await t.tap(find.byTooltip('شوێنی کارکردن'));
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(t.getSize(find.byType(WorkPlacesScreen)).width, 1536 - 76);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyB);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(milliseconds: 400));
    expect(AppSettings.sideCollapsed.value, isFalse);
    await t.binding.setSurfaceSize(null);
  });
}
