// test/supervisor_home_test.dart
//
// 👷‍♂️ پەڕەی سەرەکی چاودێر: لیستەکە لە پشتی دوگمەکەیەتی، و نیشانە نەنێردراوەکان لە نێوانیاندا ون نابن.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/supervisor_home.dart';
import 'package:kalar_waste_attendance/screens/vehicle_swap_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart' show MyToday;
import 'package:kalar_waste_attendance/widgets/home_kit.dart' show HomeTone;
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/server_clock.dart';
import 'package:kalar_waste_attendance/services/store_lot_service.dart';
import 'package:kalar_waste_attendance/services/vehicle_swap_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _me = AppUser(
  id: 'u',
  role: 'supervisor',
  workerId: 5,
  workerName: 'چاودێری تاقیکردنەوە',
  workerFaceStatus: 'approved',
  teams: ['street'],
  workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '00:00', end: '23:59')],
);

StoreLot _lot(int id, int left, {bool mine = true}) => StoreLot(
    id: id, itemId: 1, item: 'گسک', holder: 5, holderName: 'چ', qty: 40, remaining: left, mine: mine, at: ServerClock.now());

VehicleSwap _swap(int id, {String status = 'pending', bool canDecide = true}) => VehicleSwap(
    id: id, workDate: DateTime(2026, 12, 15), driverId: 1, driver: 'ش', toVehicle: 30, toName: '930', status: status, canDecide: canDecide);

void main() {
  final (swaps, lots, leaves) = (SwapApi.list, LotApi.list, SupervisorTiles.leavesLoader);
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    FeatureService.current.value = const Features({'supervisor_duty_first': false, 'supervisor_requests': true});
    MyMonth.loader = (m) async => MyMonth(m, workerId: 5, rows: const []);
    SwapApi.list = ({DateTime? date, int days = 1}) async => const [];
    LotApi.list = ({int days = 60}) async => const [];
    SupervisorTiles.leavesLoader = () async => 0;
  });
  tearDown(() {
    FeatureService.current.value = const Features();
    MyMonth.loader = null;
    SwapApi.list = swaps;
    LotApi.list = lots;
    SupervisorTiles.leavesLoader = leaves;
  });

  final openList = find.byKey(const Key('open-list')), back = find.byKey(const Key('list-back'));

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 6; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<void> open(WidgetTester t,
      {AttStatus? status,
      List<AttShift> shifts = const [AttShift(key: 'morning', name: 'بەیانیان')],
      List<AttRosterEntry>? roster,
      Size size = const Size(400, 1400),
      double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (c, x) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: x!),
      home: AttendanceScreen(
        home: true,
        staffId: 5,
        me: _me,
        testStatus: status ?? AttStatus(date: ServerClock.now(), deadline: '23:59'),
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە')],
          shifts,
          roster ??
              const [
                AttRosterEntry(workerId: 1, name: 'کارمەندی یەکەم'),
                AttRosterEntry(workerId: 2, name: 'کارمەندی دووەم'),
                AttRosterEntry(workerId: 3, name: 'کارمەندی سێیەم', onLeave: true),
              ],
        ),
      ),
    ));
    await settle(t);
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  }

  /// ژمارەکەی سەر ئەم ناوە لە کارتی لیستەکەدا
  Finder count(String n, String label) =>
      find.ancestor(of: find.text(label), matching: find.byWidgetPredicate((w) => w is Column)).evaluate().isEmpty
          ? find.text('—')
          : find.descendant(of: find.ancestor(of: find.text(label), matching: find.byType(Column)).first, matching: find.text(n));

  testWidgets('home first; the marks stay when he goes back and forth', (t) async {
    await open(t);
    expect(find.text('KW-00005'), findsOneWidget);
    expect(find.text('هێشتا نەنێردراوە'), findsOneWidget);
    expect(find.text('کارمەندی یەکەم'), findsNothing);
    expect(count('3', 'کارمەند'), findsOneWidget);
    expect(count('2', 'ئامادە'), findsOneWidget);
    expect(count('0', 'ئامادەنەبوون'), findsOneWidget);
    expect(count('1', 'مۆڵەت'), findsOneWidget);

    await t.tap(openList);
    await settle(t);
    await t.tap(find.text('کارمەندی یەکەم'));
    await settle(t);
    await t.tap(back);
    await settle(t);
    expect(openList, findsOneWidget);
    expect(count('1', 'ئامادەنەبوون'), findsOneWidget);
    expect(find.textContaining('نەنێردراون'), findsOneWidget, reason: 'he is told that the marks were not sent');

    await t.tap(openList);
    await settle(t);
    expect(find.textContaining('1 ئامادەنەبوون لە 3'), findsOneWidget, reason: 'the send button still has the mark');
    expect(t.takeException(), isNull);
    await close(t);
  });

  testWidgets('the back button of the phone: from the list to the home page', (t) async {
    await open(t);
    await t.tap(openList);
    await settle(t);
    expect(find.text('کارمەندی یەکەم'), findsOneWidget);
    await t.binding.handlePopRoute();
    await settle(t);
    expect(openList, findsOneWidget);
    expect(find.text('کارمەندی یەکەم'), findsNothing);
    await close(t);
  });

  testWidgets('what waits for him is counted, and what does not is not', (t) async {
    SupervisorTiles.leavesLoader = () async => 2;
    SwapApi.list = ({DateTime? date, int days = 1}) async =>
        [_swap(1), _swap(2, status: 'approved'), _swap(3, canDecide: false)];
    LotApi.list = ({int days = 60}) async => [_lot(1, 12), _lot(2, 6), _lot(3, 0), _lot(4, 9, mine: false)];
    await open(t);
    Finder tile(String part, String text) => find.descendant(of: find.byKey(Key('home-$part')), matching: find.text(text));
    expect(tile('leaves', '2'), findsOneWidget);
    expect(tile('swaps', '1'), findsOneWidget);
    expect(tile('lots', '18 دانە ماوە'), findsOneWidget);
    expect(find.byKey(const Key('home-requests')), findsOneWidget);
    expect(find.byKey(const Key('home-store')), findsNothing);
    await close(t);

    FeatureService.current.value = const Features({'supervisor_duty_first': false, 'supervisor_requests': false});
    await open(t);
    expect(find.byKey(const Key('home-requests')), findsNothing, reason: 'the admin switched requests off');
    await close(t);
  });

  testWidgets('sent, and missed: the card says which', (t) async {
    final now = ServerClock.now();
    await open(t, status: AttStatus(date: now, deadline: '23:59', submittedAt: now, open: false));
    expect(find.text('نێردراوە'), findsOneWidget);
    await close(t);

    await open(t, status: AttStatus(date: now, deadline: '00:00', open: false));
    expect(find.text('نەنێردرا'), findsOneWidget);
    expect(find.text('ئامادە'), findsNothing, reason: 'nothing was recorded, so nobody is shown as present');
    await close(t);
  });

  testWidgets('own work first: the start button is on the home page and the list stays closed', (t) async {
    FeatureService.current.value = const Features({'supervisor_duty_first': true});
    await open(t);
    expect(find.byKey(const Key('duty-start')), findsOneWidget);
    await t.tap(openList);
    await settle(t);
    expect(find.byKey(const Key('duty-first')), findsOneWidget);
    expect(find.text('کارمەندی یەکەم'), findsNothing);
    await t.tap(back);
    await settle(t);

    // دەستی پێ کرد
    final (oldPoster, oldBattery) = (DutyService.poster, DutyService.batteryReader);
    DutyService.poster = (events) async => DutyPosted(events.length);
    DutyService.batteryReader = () async => null;
    addTearDown(() {
      DutyService.poster = oldPoster;
      DutyService.batteryReader = oldBattery;
    });
    await t.runAsync(() => DutyService.instance.debugStartWithoutGps('morning', workerId: 5));
    await settle(t);
    expect(find.byKey(const Key('duty-start')), findsNothing);
    expect(find.text('لە دەوامدام'), findsOneWidget);
    expect(find.byKey(const Key('home-done')), findsOneWidget);
    await t.tap(openList);
    await settle(t);
    expect(find.text('کارمەندی یەکەم'), findsOneWidget);
    await close(t);
    await t.runAsync(DutyService.instance.resetForTest);
  });

  testWidgets('recorded as present but not started: the logo is orange like the button, not a green tick', (t) async {
    final today = MyToday.loader;
    addTearDown(() => MyToday.loader = today);
    FeatureService.current.value = const Features({'supervisor_duty_first': true});
    Color ring() =>
        ((t.widget<AnimatedContainer>(find.byKey(const Key('home-medal'))).decoration! as BoxDecoration).border! as Border).top.color;

    MyToday.loader = () async => const [TodayStatus(shift: 'morning', shiftName: 'بەیانیان', status: 'present')];
    await open(t);
    expect(find.text('ئامادەبوونت تۆمار کراوە'), findsOneWidget);
    expect(find.byKey(const Key('duty-start')), findsOneWidget);
    expect((ring(), find.byKey(const Key('home-done')).evaluate().length), (HomeTone.go, 0));
    await close(t);

    // کەسێکی تر بە مۆبایلی خۆی دەستی بۆ پێ کردووە: هیچی لێ ناوێت
    MyToday.loader = () async => [
          TodayStatus(
              shift: 'morning', shiftName: 'بەیانیان', status: 'present', startedBy: 'کەسێک', startedAt: ServerClock.now()),
        ];
    await open(t);
    expect((ring(), find.byKey(const Key('home-done')).evaluate().length), (HomeTone.ok, 1));
    await close(t);
  });

  testWidgets('a small phone with 200% text and two shifts', (t) async {
    SupervisorTiles.leavesLoader = () async => 12;
    await open(t,
        shifts: const [AttShift(key: 'morning', name: 'شەفتی بەیانیان'), AttShift(key: 'evening', name: 'شەفتی ئێواران')],
        size: const Size(320, 640),
        scale: 2);
    expect(t.takeException(), isNull);
    await t.drag(find.byType(Scrollable).first, const Offset(0, -900));
    await settle(t);
    expect(t.takeException(), isNull);
    await close(t);
  });
}
