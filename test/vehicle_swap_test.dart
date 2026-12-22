import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/vehicle_swap_screen.dart';
import 'package:kalar_waste_attendance/services/vehicle_swap_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

final today = DateTime(2026, 12, 15);

const opts = [
  SwapVehicleOption(id: 1, name: 'کابیسەی 255', plate: '12345', driverId: 10, driver: 'کاروان'),
  SwapVehicleOption(id: 2, name: 'کابیسەی 310', plate: '22222', driverId: 11, driver: 'ئازاد'),
  SwapVehicleOption(id: 3, name: 'لۆدەری 7', driverId: null),
];

VehicleSwap swap({int id = 1, String status = 'pending', bool mine = false, bool canDecide = true, String? startAt = '14:00'}) =>
    VehicleSwap(
      id: id,
      workDate: today,
      driverId: 10,
      driver: 'کاروان',
      fromVehicle: 1,
      fromName: 'کابیسەی 255 (12345)',
      toVehicle: 2,
      toName: 'کابیسەی 310 (22222)',
      toDriver: 'ئازاد',
      startAt: startAt,
      status: status,
      mine: mine,
      canDecide: canDecide,
      decidedBy: status == 'pending' ? null : 'هێمن',
    );

Future<void> pumpApp(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412 * 2, 900 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Directionality(textDirection: TextDirection.rtl, child: home)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

void main() {
  setUp(() {
    SwapApi.today = () => today;
    SwapApi.options = () async => opts;
  });

  testWidgets('driver: vehicle broke, picks another one and sends it', (t) async {
    var mine = <VehicleSwap>[];
    (int, String?, String)? sent;
    SwapApi.list = ({DateTime? date, int days = 1}) async => mine;
    SwapApi.request = ({required int toVehicle, String? startAt, String reason = 'broken', String? note}) async {
      sent = (toVehicle, startAt, reason);
      mine = [swap(mine: true, canDecide: false, startAt: startAt)];
    };
    await pumpApp(t, const Scaffold(body: SingleChildScrollView(child: MySwapCard(vehicleId: 1))));

    expect(find.text('ئۆتۆمبێلەکەم لەکار کەوتووە'), findsOneWidget);
    await t.tap(find.byKey(const Key('swap-mine-open')));
    await t.pumpAndSettle();

    // ئۆتۆمبێلی خۆی لە لیستەکەدا نییە
    expect(find.byKey(const Key('swap-v-1')), findsNothing);
    await t.enterText(find.byKey(const Key('swap-search')), '310');
    await t.pump();
    expect(find.byKey(const Key('swap-v-3')), findsNothing);
    await t.tap(find.byKey(const Key('swap-v-2')));
    await t.pump();
    await t.tap(find.byKey(const Key('swap-reason-workshop')));
    await t.pump();
    await t.tap(find.byKey(const Key('swap-send')));
    await t.pumpAndSettle();

    expect(sent, (2, null, 'workshop'));
    expect(find.byKey(const Key('swap-mine-status')), findsOneWidget);
    expect(find.text('چاوەڕێی پەسەندکردنی چاودێرەکەتە'), findsOneWidget);
    expect(find.byKey(const Key('swap-mine-cancel')), findsOneWidget);
  });

  testWidgets('driver: approved swap shows the vehicle and the time', (t) async {
    SwapApi.list = ({DateTime? date, int days = 1}) async => [swap(status: 'approved', mine: true, canDecide: false)];
    await pumpApp(t, const Scaffold(body: SingleChildScrollView(child: MySwapCard(vehicleId: 1))));
    expect(find.textContaining('پەسەند کرا: ئەمڕۆ کابیسەی 310'), findsOneWidget);
    expect(find.text('دەرچوون: 14:00'), findsOneWidget);
    expect(find.byKey(const Key('swap-mine-cancel')), findsNothing);
  });

  testWidgets('driver: cancelling a request asks first', (t) async {
    final cancelled = <int>[];
    SwapApi.list = ({DateTime? date, int days = 1}) async => [swap(mine: true, canDecide: false)];
    SwapApi.cancel = (id) async {
      cancelled.add(id);
      return 'ok';
    };
    await pumpApp(t, const Scaffold(body: SingleChildScrollView(child: MySwapCard(vehicleId: 1))));
    await t.tap(find.byKey(const Key('swap-mine-cancel')));
    await t.pumpAndSettle();
    expect(find.text('داوای گۆڕینی ئۆتۆمبێل هەڵبوەشێنرێتەوە؟'), findsOneWidget);
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(cancelled, isEmpty);
    await t.tap(find.byKey(const Key('swap-mine-cancel')));
    await t.pumpAndSettle();
    await t.tap(find.text('هەڵوەشاندنەوە').last);
    await t.pumpAndSettle();
    expect(cancelled, [1]);
  });

  testWidgets('supervisor approves and rejects with a reason', (t) async {
    final decided = <(int, bool, String?)>[];
    var data = [swap(id: 1), swap(id: 2, startAt: null)];
    SwapApi.list = ({DateTime? date, int days = 1}) async => data;
    SwapApi.decide = (int id, bool ok, {String? note}) async {
      decided.add((id, ok, note));
      data = [for (final s in data) s.id == id ? swap(id: id, status: ok ? 'approved' : 'rejected') : s];
      return 'ok';
    };
    await pumpApp(t, const VehicleSwapsScreen());

    expect(find.text('چاوەڕوان (2)'), findsOneWidget);
    expect(find.byKey(const Key('swap-card-1')), findsOneWidget);
    await t.tap(find.byKey(const Key('swap-ok-1')));
    await t.pumpAndSettle();
    expect(decided.single, (1, true, null));

    await t.tap(find.byKey(const Key('swap-no-2')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('swap-reject-note')), 'ئۆتۆمبێلی 310 پێویستە');
    await t.tap(find.byKey(const Key('swap-reject-go')));
    await t.pumpAndSettle();
    expect(decided.last, (2, false, 'ئۆتۆمبێلی 310 پێویستە'));

    // هیچ چاوەڕوانێک نەما ← «ئەمڕۆ» هەردووکیان پیشان دەدات
    await t.tap(find.byKey(const Key('swap-f-today')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('swap-card-1')), findsOneWidget);
    expect(find.byKey(const Key('swap-card-2')), findsOneWidget);
  });

  testWidgets('supervisor records a swap for a driver', (t) async {
    (int, int)? rec;
    SwapApi.list = ({DateTime? date, int days = 1}) async => const [];
    SwapApi.record = ({required int driverId, required int toVehicle, String? startAt, String reason = 'broken', String? note}) async {
      rec = (driverId, toVehicle);
    };
    await pumpApp(t, const VehicleSwapsScreen());
    expect(find.text('هیچ گۆڕینێکی ئۆتۆمبێل نییە'), findsOneWidget);
    await t.tap(find.byKey(const Key('swap-record')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('swap-driver-11')));
    await t.pumpAndSettle();
    expect(find.text('گۆڕینی ئۆتۆمبێل بۆ ئازاد'), findsOneWidget);
    expect(find.byKey(const Key('swap-v-2')), findsNothing); // ئۆتۆمبێلی خۆی
    await t.tap(find.byKey(const Key('swap-v-1')));
    await t.pump();
    await t.tap(find.byKey(const Key('swap-send')));
    await t.pumpAndSettle();
    expect(rec, (11, 1));
  });

  testWidgets('supervisor banner counts pending requests', (t) async {
    SwapApi.list = ({DateTime? date, int days = 1}) async => [swap(id: 1), swap(id: 2), swap(id: 3, status: 'approved')];
    await pumpApp(t, const Scaffold(body: SwapPendingBanner()));
    expect(find.text('2 داوای گۆڕینی ئۆتۆمبێل چاوەڕێی تۆن'), findsOneWidget);
  });
}
