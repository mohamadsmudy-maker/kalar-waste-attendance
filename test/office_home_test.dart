// test/office_home_test.dart
//
// 👔 ستافی ئیدارە (وەک بەرپرسی مەخزەن) لە ئەپی خۆیدا بە پیشەی خۆی دەردەکەوێت، نەک بە کرێکار.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';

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

void main() {
  setUp(() {
    MyMonth.loader = (m) async => MyMonth(m, workerId: 1, rows: [
          AttReportRow.fromMap({
            'worker_id': 1, 'name': 'دانا', 'team': 'street', 'shift': 'morning', 'monthly_salary': 300000,
            'days_present': 0, 'days_absent': 0, 'days_leave': 0, 'absence_deduction': 0, 'deductions': 0,
            'overtime': 0, 'net': 300000,
          }),
        ]);
    WorkerHome.itemsLoader = () async => const <Equipment>[];
    TodayCard.loader = () async => const [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'pending')];
    WorkerHome.workshopCheck = () async => false;
    WorkerHome.payerCheck = () async => false;
  });
  tearDown(() {
    MyMonth.loader = null;
    WorkerHome.itemsLoader = null;
    WorkerHome.storeKeeperCheck = null;
    WorkerHome.workshopCheck = null;
    WorkerHome.payerCheck = null;
    TodayCard.loader = AttendanceService.myToday;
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
    expect(find.byKey(const Key('office-panel')), findsOneWidget);
    expect(find.text('نوێنەری تاقیکردنەوە'), findsOneWidget);
    expect(find.text('بەرپرسی مەخزەن'), findsOneWidget);
    expect(find.byKey(const Key('office-store')), findsOneWidget);
    expect(find.byKey(const Key('office-workshop')), findsNothing);
    expect(find.byType(TodayCard), findsNothing, reason: 'no supervisor sends a list for the office');
    expect(find.textContaining('چاودێر'), findsNothing);
    expect(find.byIcon(Icons.support_agent_rounded), findsNothing);
    expect(find.text('ڕۆژی ئامادە'), findsNothing, reason: '«present 0» looked as if they never came');
    expect(find.text('ڕۆژی بە پارە'), findsOneWidget);

    // «ئەکاونتەکەم»
    await t.tap(find.text('ئەکاونتەکەم'));
    await t.pumpAndSettle();
    expect(find.text('نوێنەری تاقیکردنەوە'), findsOneWidget);
    expect(find.text('بەرپرسی مەخزەن'), findsOneWidget);
    expect(find.byIcon(Icons.engineering_rounded), findsNothing);
    final paid = (ServerClock.now().day - 1).clamp(0, 31);
    expect(find.text('$paid'), findsWidgets);

    // لیستەکەی لا
    await t.tap(find.byKey(const Key('app-menu')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('کرێکار')), findsNothing);
    expect(find.descendant(of: find.byType(Drawer), matching: find.text('بەرپرسی مەخزەن')), findsOneWidget);
    expect(find.byKey(const Key('menu-boss')), findsNothing);
    expect(find.byKey(const Key('menu-myqr')), findsOneWidget);
    expect(find.byKey(const Key('menu-store')), findsOneWidget, reason: 'from every tab');
    expect(find.byKey(const Key('worker-store')), findsNothing, reason: 'the first page and the menu have it');
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('office without a duty, on a small phone with a long title', (t) async {
    await open(t, _user('staff', title: 'بەڕێوەبەری بەشی کارگێڕی و دارایی و خزمەتگوزارییەکان', team: 'ئیدارە — شارەوانی'),
        store: false, size: const Size(320, 640));
    expect(find.byKey(const Key('office-store')), findsNothing);
    expect(find.text('ئیدارە — شارەوانی'), findsOneWidget);
    await t.tap(find.text('ئەکاونتەکەم'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('a worker still has the worker page', (t) async {
    await open(t, _user('worker', team: 'سەر جادە'), store: false);
    expect(find.byKey(const Key('office-panel')), findsNothing);
    expect(find.byType(TodayCard), findsOneWidget);
    expect(find.text('ڕۆژی ئامادە'), findsOneWidget);
    expect(find.byIcon(Icons.support_agent_rounded), findsWidgets);
    await t.tap(find.text('ئەکاونتەکەم'));
    await t.pumpAndSettle();
    expect(find.text('سەر جادە'), findsOneWidget);
    await close(t);
  });
}
