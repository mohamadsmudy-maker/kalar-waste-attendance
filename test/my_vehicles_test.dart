// test/my_vehicles_test.dart
//
// 🚛 گاز و وەرشە تەنها QR ـی ئۆتۆمبێل قبوڵ دەکەن: شۆفێر دەبێت QR ـی هەموو ئۆتۆمبێلەکانی لە ئەپەکەیدا هەبێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/vehicle_swap_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/driver_card.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';
import 'package:kalar_waste_attendance/services/vehicle_swap_service.dart';

final _today = DateTime(2026, 12, 15);

const _a = Vehicle(id: 11, name: '911', driverId: 1);
const _b = Vehicle(id: 12, name: '912', driverId: 1);

AppUser _user(String job) => AppUser.fromMap({
      'id': 'u', 'role': 'worker', 'name': 'دانا',
      'worker': {
        'id': 1, 'name': 'دانا', 'team': 'street', 'job': job, 'team_name': 'سەر جادە', 'face_status': 'approved',
        'shifts': [
          {'key': 'morning', 'name': 'شەفتی بەیانیان', 'start': '05:00', 'end': '13:00'},
        ],
      },
    });

VehicleSwap _swap({String status = 'approved', DateTime? day, bool mine = true}) => VehicleSwap(
    id: 5, workDate: day ?? _today, driverId: 1, driver: 'دانا', toVehicle: 30, toName: '930', status: status, mine: mine);

void main() {
  final list = SwapApi.list;
  final day = SwapApi.today;
  final streets = DriverCard.loader;
  setUp(() {
    DriverCard.loader = (_, _) async => null;
    MyMonth.loader = (m) async => MyMonth(m, workerId: 1, rows: const []);
    WorkerHome.itemsLoader = () async => const <Equipment>[];
    MyToday.loader = () async => const <TodayStatus>[];
    WorkerHome.storeKeeperCheck = () async => false;
    WorkerHome.workshopCheck = () async => false;
    WorkerHome.payerCheck = () async => false;
    WorkerHome.vehicleLoader = () async => const [_a];
    SwapApi.today = () => _today;
    SwapApi.list = ({DateTime? date, int days = 1}) async => const [];
  });
  tearDown(() {
    MyMonth.loader = null;
    WorkerHome.itemsLoader = null;
    WorkerHome.storeKeeperCheck = null;
    WorkerHome.workshopCheck = null;
    WorkerHome.payerCheck = null;
    WorkerHome.vehicleLoader = null;
    MyToday.loader = AttendanceService.myToday;
    SwapApi.list = list;
    SwapApi.today = day;
    DriverCard.loader = streets;
  });

  Future<void> open(WidgetTester t, {String job = 'driver', Size size = const Size(400, 1400)}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: WorkerHome(me: _user(job))));
    for (var i = 0; i < 5; i++) {
      await t.pump();
    }
  }

  Future<void> close(WidgetTester t) async {
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  }

  /// «وردەکاری ›»ی کارتەکە: پەڕەی ئۆتۆمبێلەکان
  Future<void> openPage(WidgetTester t) async {
    await t.tap(find.byKey(const Key('driver-more')));
    await t.pumpAndSettle();
  }

  /// پەنجەرەی QR ـی ئۆتۆمبێل: کۆدەکەی، پاشان دادەخرێت
  Future<void> expectQr(WidgetTester t, String code) async {
    await t.pumpAndSettle();
    final sheet = find.byKey(const Key('vehicle-qr-sheet'));
    expect(find.descendant(of: sheet, matching: find.text(code)), findsOneWidget);
    Navigator.of(t.element(sheet)).pop();
    await t.pumpAndSettle();
  }

  testWidgets('two vehicles: both are on the page, each with its own QR', (t) async {
    WorkerHome.vehicleLoader = () async => const [_a, _b];
    await open(t);
    expect(find.text('ئۆتۆمبێلەکانم'), findsOneWidget);
    await openPage(t);
    await t.tap(find.byKey(const Key('vcmd-qr')));
    await expectQr(t, 'KV-0011');
    await t.tap(find.byKey(const Key('my-vehicle-pick-12')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('vcmd-qr')));
    await expectQr(t, 'KV-0012');
    await close(t);
  });

  testWidgets('one vehicle: no picker; the QR button of the worker leads to the vehicle QR', (t) async {
    await open(t);
    expect(find.text('ئۆتۆمبێلەکەم'), findsOneWidget);
    await t.tap(find.byKey(const Key('driver-qr')));
    await expectQr(t, 'KV-0011');
    await openPage(t);
    expect(find.byKey(const Key('my-vehicle-pick-11')), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('worker-qr')));
    await t.pumpAndSettle();
    expect(find.text('KW-00001'), findsNWidgets(2), reason: 'under the name and on the card');
    expect(find.textContaining('بۆ گاز، وەرشە و چوونەژوورەوە بەکار نایەت'), findsOneWidget);
    await t.tap(find.byKey(const Key('qr-to-vehicle')));
    await expectQr(t, 'KV-0011');
    await close(t);
  });

  testWidgets("a vehicle for today: its QR is on top, and the button asks which vehicle", (t) async {
    SwapApi.list = ({DateTime? date, int days = 1}) async => [_swap()];
    await open(t);
    expect(find.text('930'), findsOneWidget, reason: 'the card shows what he drives today');
    await openPage(t);
    expect(find.text('ئەمڕۆ ئۆتۆمبێلی 930 بەکاردێنیت'), findsOneWidget);
    await t.tap(find.byKey(const Key('my-vehicle-today')));
    await expectQr(t, 'KV-0030');
    expect(find.byKey(const Key('vcmd-qr')), findsOneWidget, reason: 'his own vehicle is still there for the workshop');
    await t.pageBack();
    await t.pumpAndSettle();

    await t.tap(find.byKey(const Key('worker-qr')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('qr-to-vehicle')));
    await t.pumpAndSettle();
    expect(find.text('QR ـی کام ئۆتۆمبێل؟'), findsOneWidget);
    await t.tap(find.text('930').last);
    await expectQr(t, 'KV-0030');
    await close(t);
  });

  testWidgets('a driver without a vehicle of his own gets the QR of the one given for today', (t) async {
    WorkerHome.vehicleLoader = () async => const [];
    SwapApi.list = ({DateTime? date, int days = 1}) async => [_swap()];
    await open(t, size: const Size(320, 900));
    expect(t.takeException(), isNull);
    await openPage(t);
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const Key('my-vehicle-today')));
    await expectQr(t, 'KV-0030');
    await close(t);
  });

  testWidgets('not approved, from yesterday or of another driver: not shown', (t) async {
    WorkerHome.vehicleLoader = () async => const [];
    SwapApi.list = ({DateTime? date, int days = 1}) async => [
          _swap(status: 'pending'),
          _swap(day: DateTime(2026, 12, 14)),
          _swap(mine: false),
        ];
    await open(t);
    expect(find.text('ئۆتۆمبێلەکەم'), findsNothing);
    await close(t);
  });

  testWidgets('approved while the app was in the background: there when he comes back', (t) async {
    await open(t);
    await openPage(t);
    expect(find.byKey(const Key('my-vehicle-today')), findsNothing);
    SwapApi.list = ({DateTime? date, int days = 1}) async => [_swap()];
    for (final s in const [
      AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused, //
      AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed,
    ]) {
      t.binding.handleAppLifecycleStateChanged(s);
    }
    await t.pumpAndSettle();
    expect(find.byKey(const Key('my-vehicle-today')), findsOneWidget);
    await close(t);
  });

  testWidgets('a worker has only his own QR, and nothing about vehicles', (t) async {
    WorkerHome.vehicleLoader = () async => const [];
    var asked = 0;
    SwapApi.list = ({DateTime? date, int days = 1}) async {
      asked++;
      return const [];
    };
    await open(t, job: 'worker');
    expect(asked, 0, reason: 'one question less for every worker');
    await t.tap(find.byKey(const Key('worker-qr')));
    await t.pumpAndSettle();
    expect(find.text('KW-00001'), findsNWidgets(2), reason: 'under the name and on the card');
    expect(find.byKey(const Key('qr-to-vehicle')), findsNothing);
    await close(t);
  });

  testWidgets('streets: shown only when neighbourhoods are set for the vehicle', (t) async {
    await open(t);
    expect(find.byKey(const Key('driver-streets')), findsNothing);
    expect(find.byKey(const Key('driver-left')), findsNothing);
    await close(t);

    DriverCard.loader = (v, _) async => const DriverStreets(shift: 'morning', hoods: ['شێروانە'], total: 52, left: 18);
    await open(t);
    expect(find.text('34 لە 52'), findsOneWidget);
    expect(find.textContaining('شێروانە'), findsOneWidget);
    expect(find.byKey(const Key('driver-left')), findsOneWidget);
    expect(t.takeException(), isNull);
    await close(t);
  });
}
