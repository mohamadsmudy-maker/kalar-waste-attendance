// test/office_home_test.dart
//
// 👔 ستافی ئیدارە (وەک بەرپرسی مەخزەن) لە ئەپی خۆیدا بە پیشەی خۆی دەردەکەوێت، نەک بە کرێکار.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/store/store_home.dart';
import 'package:kalar_waste_attendance/screens/store/store_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';

AppUser _user(String job, {String title = '', String team = 'ئیدارە'}) => AppUser.fromMap({
      'id': 'u', 'role': 'worker', 'name': 'دانا',
      'worker': {
        'id': 1, 'name': 'دانا', 'team': 'street', 'job': job, 'title': title, 'team_name': team,
        'face_status': 'approved', 'phone': '0750 000 0000',
        'shifts': [
          {'key': 'morning', 'name': 'شەفتی بەیانیان', 'start': '05:00', 'end': '13:00'},
        ],
      },
    });

/// 3 دان، 1 هاتن و 420 لیتر گاز لە ئەمڕۆدا؛ یەک دانی دوێنێ
StoreHomeData _store() {
  final now = ServerClock.now();
  StoreMove move(int id, String kind, num qty, {String unit = 'دانە', DateTime? at}) =>
      StoreMove(id: id, at: at ?? now, kind: kind, item: unit == 'لیتر' ? 'گاز' : 'گسک', unit: unit, qty: qty.toDouble());
  return (
    const [
      StoreItem(id: 1, name: 'گسک', unit: 'دانە', kind: 'item', minQty: 20, inQty: 100, onHand: 6),
      StoreItem(id: 2, name: 'جزمە', unit: 'جووت', kind: 'item', minQty: 20, inQty: 100, onHand: 90),
      StoreItem(id: 3, name: 'گاز', unit: 'لیتر', kind: 'fuel', inQty: 5000, onHand: 1850),
    ],
    const [],
    [
      for (var i = 0; i < 3; i++) move(i, 'out', 1),
      move(8, 'in', 10),
      move(9, 'out', 420, unit: 'لیتر'),
      move(10, 'out', 1, at: now.subtract(const Duration(days: 1))),
    ],
  );
}

void main() {
  final storeLoader = StoreHomeCards.loader;
  setUp(() {
    StoreHomeCards.loader = () async => _store();
    MyMonth.loader = (m) async => MyMonth(m, workerId: 1, rows: [
          AttReportRow.fromMap({
            'worker_id': 1, 'name': 'دانا', 'team': 'street', 'shift': 'morning', 'monthly_salary': 300000,
            'days_present': 0, 'days_absent': 0, 'days_leave': 0, 'absence_deduction': 0, 'deductions': 0,
            'overtime': 0, 'net': 300000,
          }),
        ]);
    WorkerHome.itemsLoader = () async => const <Equipment>[];
    MyToday.loader = () async => const [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'pending')];
    WorkerHome.workshopCheck = () async => false;
    WorkerHome.payerCheck = () async => false;
  });
  tearDown(() {
    MyMonth.loader = null;
    WorkerHome.itemsLoader = null;
    WorkerHome.storeKeeperCheck = null;
    WorkerHome.workshopCheck = null;
    WorkerHome.payerCheck = null;
    StoreHomeCards.loader = storeLoader;
    MyToday.loader = AttendanceService.myToday;
  });

  Future<void> open(WidgetTester t, AppUser me, {required bool store, Size size = const Size(400, 1400)}) async {
    WorkerHome.storeKeeperCheck = () async => store;
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: me)));
    for (var i = 0; i < 4; i++) {
      await t.pump();
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  }

  test('the job title of the profile, not the team', () {
    expect(_user('staff', title: ' نوێنەری تاقیکردنەوە ').workerRole, 'نوێنەری تاقیکردنەوە');
    expect(_user('staff').workerRole, 'ئیدارە');
    expect((_user('worker').workerRole, _user('worker').isOffice), ('کرێکار', false));
    expect(_user('driver').workerRole, 'شۆفێر');
    expect(const AppUser(id: 'x', role: 'worker', workerId: 1).workerRole, 'کرێکار', reason: 'an older saved profile');
  });

  testWidgets('store keeper: own title, the store on the first page, nothing of a worker', (t) async {
    await open(t, _user('staff', title: 'نوێنەری تاقیکردنەوە'), store: true);
    expect(find.text('نوێنەری تاقیکردنەوە'), findsOneWidget);
    expect(find.text('بەرپرسی مەخزەن'), findsOneWidget);
    for (final x in ['store-issue', 'store-receive', 'store-fuel']) {
      expect(find.byKey(Key(x)), findsOneWidget, reason: x);
    }
    expect(find.byKey(const Key('office-store')), findsNothing, reason: 'the store itself is here, not a link to it');
    expect(find.byKey(const Key('office-workshop')), findsNothing);
    expect(find.text('هێشتا تۆمار نەکراویت'), findsNothing, reason: 'no supervisor sends a list for the office');
    expect(find.textContaining('چاودێر'), findsNothing);
    expect(find.byIcon(Icons.support_agent_rounded), findsNothing);
    expect(find.text('ڕۆژی ئامادە'), findsNothing, reason: '«present 0» looked as if they never came');
    expect(find.byKey(const Key('account-earned')), findsOneWidget);

    // هەموو وردەکارییەکانی مووچە
    await t.tap(find.byKey(const Key('home-month')));
    await t.pumpAndSettle();
    expect(find.text('نوێنەری تاقیکردنەوە'), findsOneWidget);
    expect(find.text('بەرپرسی مەخزەن'), findsOneWidget);
    expect(find.byIcon(Icons.engineering_rounded), findsNothing);
    expect(find.text('ڕۆژی بە پارە'), findsWidgets);
    final paid = (ServerClock.now().day - 1).clamp(0, 31);
    expect(find.text('$paid'), findsWidgets);

    // لیستەکەی لا
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('app-menu')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('کرێکار')), findsNothing);
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('بەرپرسی مەخزەن')), findsOneWidget);
    expect(find.byKey(const Key('menu-boss')), findsNothing);
    expect(find.byKey(const Key('menu-myqr')), findsOneWidget);
    expect(find.byKey(const Key('menu-store')), findsOneWidget, reason: 'the whole store');
    expect(find.byKey(const Key('worker-store')), findsNothing, reason: 'the first page and the menu have it');
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets("the store on the first page: today's numbers and what is running out", (t) async {
    await open(t, _user('staff', title: 'بەرپرسی مەخزەن'), store: true);
    final today = find.byKey(const Key('store-today')), low = find.byKey(const Key('store-low'));
    Finder inside(Finder card, String text) => find.descendant(of: card, matching: find.text(text));
    expect(inside(today, '3'), findsOneWidget, reason: 'the one of yesterday and the fuel are not counted');
    expect(inside(today, '1'), findsOneWidget);
    expect(inside(today, '420'), findsOneWidget);
    expect(inside(low, 'گسک'), findsOneWidget);
    expect(inside(low, 'جزمە'), findsNothing, reason: 'there is enough of it');
    await t.tap(low);
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.byType(StoreScreen), findsOneWidget);
    await close(t);
  });

  testWidgets('no internet: the buttons of the store are still there', (t) async {
    StoreHomeCards.loader = () async => throw Exception('offline');
    await open(t, _user('staff'), store: true);
    expect(find.byKey(const Key('store-issue')), findsOneWidget);
    expect(find.byKey(const Key('store-low')), findsNothing);
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('office without a duty, on a small phone with a long title', (t) async {
    await open(t, _user('staff', title: 'بەڕێوەبەری بەشی کارگێڕی و دارایی و خزمەتگوزارییەکان', team: 'ئیدارە — شارەوانی'),
        store: false, size: const Size(320, 640));
    expect(find.byKey(const Key('store-issue')), findsNothing);
    expect(find.text('ئیدارە — شارەوانی'), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('home-month')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('home-month')));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('a worker still has the worker page', (t) async {
    await open(t, _user('worker', team: 'سەر جادە'), store: false);
    expect(find.text('هێشتا تۆمار نەکراویت'), findsOneWidget);
    expect(find.byKey(const Key('home-month')), findsNothing, reason: 'the pay is in the menu');
    expect(find.byIcon(Icons.support_agent_rounded), findsNothing, reason: 'the call is in the menu');
    await t.tap(find.byKey(const Key('app-menu')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('menu-myaccount')));
    await t.pumpAndSettle();
    expect(find.text('سەر جادە'), findsOneWidget);
    await close(t);
  });
}
