import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/duty_review_screen.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/receipts_screen.dart';
import 'package:kalar_waste_attendance/screens/settings_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/app_settings.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_review.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/identity_qr.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _team = AttTeam(key: 'street', name: 'سەر جادە');
const _shift = AttShift(key: 'morning', name: 'بەیانیان');

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
  }

  Future<void> show(WidgetTester t, Widget home, {double height = 860}) async {
    t.view.physicalSize = Size(400, height);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: home));
    await settle(t);
  }

  /// ☰ لە لای ڕاستە و مێنیوەکە لە لای ڕاستەوە دێت
  Future<void> open(WidgetTester t) async {
    expect(t.getCenter(find.byKey(const Key('app-menu'))).dx, greaterThan(340));
    await t.tap(find.byKey(const Key('app-menu')));
    await settle(t);
    final r = t.getRect(find.byKey(const Key('app-drawer')));
    expect((r.right, r.width), (400, 336));
  }

  Future<void> back(WidgetTester t) async {
    await t.binding.handlePopRoute();
    await settle(t);
  }

  final menu = find.byKey(const Key('app-drawer'));

  testWidgets('admin: the map and the face icon moved from the header into the menu', (t) async {
    await show(
      t,
      const AdminAttendanceScreen(me: AppUser(id: 'a', name: 'ئاکۆ', role: 'admin'), preview: ([_team], [_shift])),
    );
    expect(find.descendant(of: find.byType(AppBar), matching: find.byType(IconButton)), findsNWidgets(2),
        reason: 'only ☰ and search');
    await open(t);
    expect(find.descendant(of: menu, matching: find.text('ئاکۆ')), findsOneWidget);
    expect(find.descendant(of: menu, matching: find.text('سەرپەرشتیار')), findsOneWidget);
    for (final x in ['نەخشەی کرێکاران', 'هەژمارەکەم', 'ڕێکخستنی ئەپ', 'دۆخی تاریک', 'یارمەتی', 'چوونەدەرەوە لە هەژمار']) {
      expect(find.descendant(of: menu, matching: find.text(x)), findsOneWidget);
    }
    await t.tap(find.byKey(const Key('menu-faces')));
    await settle(t);
    expect(menu, findsNothing);
    expect(find.byKey(const Key('sub-وێنەی سەرەکی')), findsOneWidget);

    // لە بەشێکی تر: گەڕانەوە سەرەتا مێنیوەکە دادەخات، پاشان دەچێتەوە سەرەکی
    final tabs = DefaultTabController.of(t.element(find.byKey(const Key('admin-search'))));
    expect(tabs.index, 1);
    t.state<ScaffoldState>(find.byType(Scaffold).first).openDrawer();
    await settle(t);
    await back(t);
    expect((menu.evaluate().length, tabs.index), (0, 1));
    await back(t);
    expect(tabs.index, 0);
  });

  testWidgets('admin: the unusual check-ins open from the menu', (t) async {
    final load = DutyReviewApi.load;
    addTearDown(() => DutyReviewApi.load = load);
    DutyReviewApi.load = (_, _) async => const [];
    await show(
      t,
      const AdminAttendanceScreen(me: AppUser(id: 'a', name: 'ئاکۆ', role: 'admin'), preview: ([_team], [_shift])),
    );
    await open(t);
    await t.tap(find.byKey(const Key('menu-review')));
    await settle(t);
    expect(find.byType(DutyReviewScreen), findsOneWidget);
    expect(find.text('هیچ هاتنێک چاوەڕێی بڕیار نییە'), findsOneWidget);
    await back(t);
    expect(find.byType(DutyReviewScreen), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('supervisor: one menu instead of ⋮, and unsent marks are safe', (t) async {
    await show(
      t,
      const AttendanceScreen(
        staffId: 9,
        me: AppUser(id: 's', name: 'چیا', role: 'supervisor', staffId: 9),
        testData: ([_team], [_shift], [AttRosterEntry(workerId: 1, name: 'ئەحمەد', hasPhone: false)]),
      ),
    );
    expect(find.descendant(of: find.byType(AppBar), matching: find.byIcon(Icons.more_vert_rounded)), findsNothing);
    await t.tap(find.text('ئەحمەد'));
    await settle(t);
    await open(t);
    await back(t);
    expect(menu, findsNothing);
    expect(find.byType(AlertDialog), findsNothing, reason: 'back closed the menu, it did not ask to leave the list');

    await open(t);
    expect(find.byKey(const Key('menu-leaves')), findsOneWidget, reason: 'the team supervisor decides leave requests first');
    await t.scrollUntilVisible(find.byKey(const Key('menu-receipts')), 200,
        scrollable: find.descendant(of: menu, matching: find.byType(Scrollable)).first);
    await t.tap(find.byKey(const Key('menu-receipts')));
    await settle(t);
    expect(find.byType(ReceiptsScreen), findsOneWidget);
    await back(t);
    expect(menu, findsOneWidget, reason: 'back from a page: the menu is still where it was');
    await t.scrollUntilVisible(find.byKey(const Key('menu-complain')), 200,
        scrollable: find.descendant(of: menu, matching: find.byType(Scrollable)).first);
    expect(find.byKey(const Key('menu-complain')), findsOneWidget, reason: 'a supervisor can complain to the admin');
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('worker: calls the supervisor, opens settings, changes to dark, and is asked before leaving', (t) async {
    addTearDown(() => AppSettings.themeMode.value = AppThemeMode.light);
    await show(
      t,
      const WorkerHome(me: AppUser(id: 'w', role: 'worker', workerId: 1, workerName: 'دانا', workerTeamName: 'سەر جادە')),
    );
    await open(t);
    expect(find.descendant(of: menu, matching: find.text('کرێکار')), findsOneWidget);
    expect(find.byKey(const Key('menu-boss')), findsOneWidget);
    expect(find.byKey(const Key('menu-complain')), findsOneWidget, reason: 'a worker can complain to the admin');
    await t.tap(find.byKey(const Key('menu-dark')));
    await settle(t);
    expect((AppSettings.isDark, menu.evaluate().length), (true, 1));

    await t.tap(find.byKey(const Key('menu-settings')));
    await settle(t);
    expect(find.byType(SettingsScreen), findsOneWidget);
    await back(t);
    expect(menu, findsOneWidget, reason: 'back from a page returns to the menu, where it was');

    await t.scrollUntilVisible(find.byKey(const Key('menu-out')), 200,
        scrollable: find.descendant(of: menu, matching: find.byType(Scrollable)).first);
    await settle(t);
    await t.tap(find.byKey(const Key('menu-out')));
    await settle(t);
    expect(find.text('چوونەدەرەوە؟'), findsOneWidget);
    await t.tap(find.text('نەخێر'));
    await settle(t);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('opening the menu on a scrolled page does not make the bar transparent over the cards', (t) async {
    await show(
      t,
      const WorkerHome(me: AppUser(id: 'w', role: 'worker', workerId: 1, workerName: 'دانا', workerTeamName: 'سەر جادە')),
      height: 240,
    );
    Color bar() => t.widget<AppBar>(find.byType(AppBar)).backgroundColor!;
    expect(bar(), Colors.transparent);
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, -260));
    await settle(t);
    expect(bar(), AppColors.emblemDeep);
    expect(t.state<ScrollableState>(find.byType(Scrollable).first).position.pixels, greaterThan(190));
    await open(t);
    expect(bar(), AppColors.emblemDeep);
    expect(find.descendant(of: find.byType(AppBar), matching: find.text('دانا')), findsOneWidget);
    await back(t);
    expect(bar(), AppColors.emblemDeep);
    await t.drag(find.byType(SingleChildScrollView).first, const Offset(0, 400));
    await settle(t);
    expect(bar(), Colors.transparent, reason: 'back at the top');
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });

  testWidgets('worker: the identity QR from the menu and from the code under the name, salary, profile and leave', (t) async {
    addTearDown(() => FeatureService.current.value = const Features());
    FeatureService.current.value = const Features({'leave_requests': true});
    await show(
      t,
      const WorkerHome(me: AppUser(id: 'w', role: 'worker', workerId: 104, workerName: 'دانا', workerTeamName: 'سەر جادە')),
    );
    await open(t);
    for (final x in ['myqr', 'profile', 'myaccount', 'leave', 'boss', 'receipts']) {
      expect(find.byKey(Key('menu-$x')), findsOneWidget, reason: x);
    }
    for (final x in ['store', 'workshop', 'pay']) {
      expect(find.byKey(Key('menu-$x')), findsNothing, reason: '$x is only for the people in charge');
    }
    Finder qr() => find.byWidgetPredicate((w) => w is QrImage && w.data == 'KW:104');
    await t.tap(find.byKey(const Key('menu-myqr')));
    await settle(t);
    expect(menu, findsNothing);
    expect((qr().evaluate().length, find.text('KW-00104').evaluate().length), (1, 2), reason: 'the card, and the code under the name');
    await back(t);
    expect(qr(), findsNothing);

    await t.tap(find.byKey(const Key('worker-qr')));
    await settle(t);
    expect(qr(), findsOneWidget, reason: 'one tap at the store or the pay desk');
    await back(t);

    await open(t);
    await t.tap(find.byKey(const Key('menu-myaccount')));
    await settle(t);
    expect(find.byType(MyAccountScreen), findsOneWidget);
    await back(t);
    expect(menu, findsOneWidget, reason: 'back from a page: the menu is still where it was');
    await t.tap(find.byKey(const Key('menu-leave')));
    await settle(t);
    expect(find.text('داوای مۆڵەت'), findsWidgets);
    expect(menu, findsNothing);
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  });
}
