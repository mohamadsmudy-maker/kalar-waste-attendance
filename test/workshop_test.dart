import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/qr_scan_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_form_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/vehicle_stats_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/workshop_screen.dart';
import 'package:kalar_waste_attendance/services/error_reporter.dart';
import 'package:kalar_waste_attendance/services/repair_request_service.dart';
import 'package:kalar_waste_attendance/services/workshop_service.dart';

const _v = WorkshopVehicle(
  id: 1,
  name: 'کۆمپاکتەری 225',
  plate: '12345 س',
  odometer: 120010,
  openCount: 1,
  countYear: 3,
  costMonth: 258000,
  costYear: 940000,
  oilNextKm: 120300,
);

final _repairs = [
  Repair(
    id: 9,
    vehicleId: 1,
    vehicle: 'کۆمپاکتەری 225',
    date: DateTime(2026, 12, 9),
    open: true,
    kind: 'repair',
    problem: 'برێک دەنگ دەدات',
    reportedBy: 'سەلام',
  ),
  Repair(
    id: 8,
    vehicleId: 1,
    vehicle: 'کۆمپاکتەری 225',
    date: DateTime(2026, 12, 2),
    open: false,
    kind: 'oil',
    work: 'گۆڕینی زەیت و فلتەر',
    shop: 'وەرشەی ئازاد',
    receiptNo: 'R-1001',
    labor: 25000,
    partsCost: 123000,
    cost: 148000,
    odometer: 110300,
    nextKm: 120300,
    parts: [RepairPart('زەیتی بزوێنەر', 12, 9000), RepairPart('فلتەری زەیت', 1, 15000)],
  ),
];

Future<void> _form(WidgetTester t, {Future<SaveResult> Function(RepairDraft)? onSave}) async {
  t.view.physicalSize = const Size(900, 2400);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      home: RepairFormScreen(
        vehicle: _v,
        partNames: const {'فلتەری زەیت': 15000},
        storeItems: const [
          WsStoreItem(1, 'گاز (گازۆیل)', 'لیتر', 400, avgPrice: 1000, fuel: true),
          WsStoreItem(2, 'فلتەری هەوا', 'دانە', 3, avgPrice: 22000),
        ],
        onSave: onSave ?? (_) async => const SaveResult('ok'),
      ),
    ),
  );
  await t.pumpAndSettle();
}

void main() {
  test('only vehicle stickers open the workshop', () {
    expect(vehicleIdFromQr('KV:5'), 5);
    expect(vehicleIdFromQr('kv-0012'), 12);
    expect(vehicleIdFromQr('KW:5'), isNull);
    expect(vehicleIdFromQr('KWL:abc'), isNull);
    expect(_v.oilLeft, 290);
  });

  testWidgets('leaving a half-written repair form asks first; an empty one just closes', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () => Navigator.of(c).push(MaterialPageRoute(
            builder: (_) => RepairFormScreen(vehicle: _v, partNames: const {}, storeItems: const []),
          )),
          child: const Text('open'),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.byType(RepairFormScreen), findsNothing, reason: 'nothing typed yet');

    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('repair-work')), 'گۆڕینی تایە');
    await t.pump();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('تۆمار نەکراوە'), findsOneWidget);
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(find.byType(RepairFormScreen), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('دەرچوون'));
    await t.pumpAndSettle();
    expect(find.byType(RepairFormScreen), findsNothing);
  });

  testWidgets('parts × price + labour add up and are sent', (t) async {
    RepairDraft? sent;
    await _form(
      t,
      onSave: (d) async {
        sent = d;
        return const SaveResult('ok', cost: 80000);
      },
    );
    await t.enterText(find.byKey(const Key('repair-work')), 'گۆڕینی پاتی برێک');
    await t.enterText(find.byKey(const Key('part-name-0')), 'پاتی برێک');
    await t.enterText(find.byKey(const Key('part-qty-0')), '4');
    await t.enterText(find.byKey(const Key('part-price-0')), '12500');
    await t.tap(find.byKey(const Key('part-add')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('part-name-1')), 'فلتەر');
    await t.pumpAndSettle();
    await t.tap(find.text('فلتەری زەیت')); // پێشنیار ← نرخی پێشوو
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('repair-labor')), '15000');
    await t.enterText(find.byKey(const Key('repair-receipt')), 'R-77');
    await t.pumpAndSettle();
    expect(find.text('80,000 دینار'), findsOneWidget); // 4×12500 + 15000 + 15000
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(sent!.parts.length, 2);
    expect(sent!.parts[1].name, 'فلتەری زەیت');
    expect(sent!.parts[1].price, 15000);
    expect(sent!.labor, 15000);
    expect(sent!.receipt, 'R-77');
    expect(sent!.kind, 'repair');
  });

  testWidgets('oil change: title is filled in and next change suggested from the km', (t) async {
    RepairDraft? sent;
    await _form(
      t,
      onSave: (d) async {
        sent = d;
        return const SaveResult('ok');
      },
    );
    await t.tap(find.byKey(const Key('kind-oil')));
    await t.pumpAndSettle();
    await t.tap(find.text('+10,000'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(sent!.work, 'گۆڕینی زەیت');
    expect(sent!.nextKm, 130010);
  });

  testWidgets('a repair needs a description and parts need a quantity', (t) async {
    var calls = 0;
    await _form(
      t,
      onSave: (_) async {
        calls++;
        return const SaveResult('ok');
      },
    );
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('بنووسە چی کرا'), findsOneWidget);
    await t.enterText(find.byKey(const Key('repair-work')), 'چاککردنی دەرگا');
    await t.enterText(find.byKey(const Key('part-name-0')), 'قفڵ');
    await t.enterText(find.byKey(const Key('part-qty-0')), '0');
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('ژمارەی «قفڵ» دروست نییە'), findsOneWidget);
    expect(calls, 0);
  });

  testWidgets('workshop list → vehicle → reported problem and repair history', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: WorkshopScreen(preview: ([_v], _repairs))));
    await t.pumpAndSettle();
    expect(find.textContaining('258,000', findRichText: true), findsWidgets);
    expect(find.descendant(of: find.byKey(const Key('ws-kpi-open')), matching: find.text('1')), findsOneWidget);
    expect(find.text('گۆڕینی زەیت: 290 کم ماوە'), findsOneWidget);
    await t.tap(find.text('کۆمپاکتەری 225 (12345 س)'));
    await t.pumpAndSettle();
    expect(find.text('برێک دەنگ دەدات'), findsOneWidget);
    expect(find.text('چاکی بکە'), findsOneWidget);
    expect(find.text('148,000'), findsOneWidget);
    await t.tap(find.text('گۆڕینی زەیت و فلتەر'));
    await t.pumpAndSettle();
    expect(find.text('زەیتی بزوێنەر'), findsOneWidget);
    expect(find.text('ژمارەی وەسڵ: R-1001'), findsOneWidget);
  });

  testWidgets("workshop scan: a worker's QR is refused with the reason, the vehicle's QR opens the vehicle", (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: WorkshopScreen(preview: ([_v], _repairs))));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('ws-scan')).first);
    await t.pumpAndSettle();
    Future<void> type(String code) async {
      await t.enterText(find.byKey(const Key('qr-manual')), code);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }

    await type('KW-00001');
    expect(find.byType(QrScanScreen), findsOneWidget);
    expect(find.textContaining('ئەمە QR ـی کرێکارە'), findsOneWidget);
    expect(find.byType(VehicleRepairsScreen), findsNothing);
    await type('KV-0001');
    expect(find.byType(QrScanScreen), findsNothing);
    expect(find.byType(VehicleRepairsScreen), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('a part from the store: price filled in, cannot take more than is left', (t) async {
    RepairDraft? sent;
    await _form(
      t,
      onSave: (d) async {
        sent = d;
        return const SaveResult('ok');
      },
    );
    await t.enterText(find.byKey(const Key('repair-work')), 'گۆڕینی فلتەری هەوا');
    await t.tap(find.byKey(const Key('part-store')));
    await t.pumpAndSettle();
    expect(find.text('گاز (گازۆیل)'), findsNothing); // گاز لە مەخزەنەوە دەدرێت، نەک لێرە
    await t.tap(find.byKey(const Key('store-item-2')));
    await t.pumpAndSettle();
    expect(find.text('22,000'), findsOneWidget);
    await t.enterText(find.byKey(const Key('part-qty-0')), '5');
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(find.textContaining('تەنها 3 دانە فلتەری هەوا ماوە'), findsOneWidget);
    expect(sent, isNull);
    await t.enterText(find.byKey(const Key('part-qty-0')), '2');
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(sent!.parts.single.itemId, 2);
    expect(sent!.parts.single.toJson()['item'], 2);
    expect(sent!.total, 44000);
  });

  test('vehicle cost per km and network errors are not reported', () {
    const v = WorkshopVehicle(id: 1, name: 'a', costMonth: 100000, fuelCostMonth: 400000, kmMonth: 500);
    expect(v.totalMonth, 500000);
    expect(v.perKm, 1000);
    expect(const WorkshopVehicle(id: 1, name: 'a', kmMonth: 5).perKm, isNull);
    expect(ErrorReporter.isNoise(Exception('SocketException: Failed host lookup')), isTrue);
    expect(ErrorReporter.isNoise(StateError('Bad state: No element')), isFalse);
  });

  testWidgets('a vehicle in the workshop shows how many days it has been down', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final v = WorkshopVehicle(
      id: 2,
      name: 'لۆدەر',
      shopSince: DateTime.now().subtract(const Duration(days: 2)),
      shopNote: 'بزوێنەر',
      downMonth: 3,
    );
    expect(v.inShop, isTrue);
    expect(v.shopDays, 3);
    await t.pumpWidget(MaterialApp(home: WorkshopScreen(preview: ([v], const []))));
    await t.pumpAndSettle();
    expect(find.text('وەستاوە • 3 ڕۆژ'), findsOneWidget);
    await t.tap(find.text('لۆدەر'));
    await t.pumpAndSettle();
    expect(find.text('لە وەرشەدایە • 3 ڕۆژ'), findsOneWidget);
    expect(find.byKey(const Key('ws-shop-out')), findsOneWidget);
  });

  test('vehicle month: totals, litres per 100 km and the year sum', () {
    const a = VehicleMonth(1, total: 100000, kinds: {'tires': 60000, 'battery': 40000}, fuelLiters: 50, fuelCost: 50000, km: 250);
    const b = VehicleMonth(2, total: 20000, kinds: {'oil': 20000}, fuelLiters: 10, fuelCost: 10000, km: 10, downDays: 2);
    expect(a.all, 150000);
    expect(a.per100, 20);
    expect(a.perKm, 600);
    expect(b.per100, isNull, reason: 'too few km to trust');
    final y = VehicleMonth.sum([a, b]);
    expect(y.total, 120000);
    expect(y.kinds, {'tires': 60000, 'battery': 40000, 'oil': 20000});
    expect(y.fuelLiters, 60);
    expect(y.km, 260);
    expect(y.downDays, 2);
    expect(repairKinds['battery'], 'پاتری');
  });

  testWidgets('vehicle stats: month, year, compare with last year and other vehicles', (t) async {
    t.view.physicalSize = const Size(900, 3200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<VehicleMonth> year(num f) => [
          for (var m = 1; m <= 12; m++)
            VehicleMonth(m,
                repairs: 1,
                total: 50000 * f,
                kinds: {'tires': 30000 * f, 'battery': 20000 * f},
                fuelLiters: 100 * f,
                fuelCost: 100000 * f,
                km: 500),
        ];
    await t.pumpWidget(MaterialApp(
      home: VehicleStatsScreen(
        vehicle: const WorkshopVehicle(id: 5, name: 'کابیسە ١', plate: '23 ک 4512'),
        today: DateTime(2026, 12, 11),
        preview: {2026: year(2), 2025: year(1)},
        previewFleet: const [
          VehicleCost(5, 'کابیسە ١', 1, 0, 0, 100000, fuelLiters: 200, fuelCost: 200000, km: 500),
          VehicleCost(6, 'کابیسە ٢', 1, 0, 0, 20000, fuelLiters: 50, fuelCost: 50000, km: 500),
        ],
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('KV-0005'), findsOneWidget);
    expect(find.text('کانوونی یەکەم 2026'), findsWidgets);
    expect(find.descendant(of: find.byKey(const Key('vs-summary')), matching: find.text('300,000')), findsOneWidget,
        reason: 'repairs + fuel this month');
    expect(find.text('تایە'), findsOneWidget);
    expect(find.text('پاتری'), findsOneWidget);
    expect(find.textContaining('100٪ زیاتر'), findsNothing, reason: 'same as last month');
    expect(find.textContaining('پلەی 1 لە 2'), findsOneWidget);
    await t.tap(find.byKey(const Key('vs-year')));
    await t.pumpAndSettle();
    expect(find.text('ساڵی 2026'), findsWidgets);
    expect(find.textContaining('100٪ زیاتر لە ساڵی 2025'), findsOneWidget);
    await t.tap(find.byKey(const Key('vs-bar-3')));
    await t.pumpAndSettle();
    expect(find.text('ئازار 2026'), findsWidgets, reason: 'a bar opens that month');
  });

  testWidgets('workshop: filter chips and search narrow the vehicle list', (t) async {
    t.view.physicalSize = const Size(900, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const a = WorkshopVehicle(id: 1, name: 'کۆمپاکتەری 225', openCount: 1);
    const b = WorkshopVehicle(id: 2, name: 'لۆدەری 7');
    await t.pumpWidget(MaterialApp(home: WorkshopScreen(preview: ([a, b], const []))));
    await t.pumpAndSettle();
    expect(find.text('کۆمپاکتەری 225'), findsOneWidget);
    expect(find.text('لۆدەری 7'), findsOneWidget);
    await t.tap(find.byKey(const Key('ws-kpi-open')));
    await t.pumpAndSettle();
    expect(find.text('کۆمپاکتەری 225'), findsOneWidget);
    expect(find.text('لۆدەری 7'), findsNothing);
    await t.tap(find.byKey(const Key('ws-clear-filter')));
    await t.enterText(find.byKey(const Key('ws-search')), 'لۆدەر');
    await t.pumpAndSettle();
    expect(find.text('کۆمپاکتەری 225'), findsNothing);
    expect(find.text('لۆدەری 7'), findsOneWidget);
    await t.enterText(find.byKey(const Key('ws-search')), 'zzz');
    await t.pumpAndSettle();
    expect(find.textContaining('ناگونجێت'), findsOneWidget);
  });

  testWidgets('workshop vehicle page: driver request can be accepted, rejected, and rejected ones are listed apart', (t) async {
    t.view.physicalSize = const Size(900, 2600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final old = RepairRequestService.loader;
    addTearDown(() => RepairRequestService.loader = old);
    RepairRequestService.loader = ({int? vehicle}) async => [
          RepairRequest(
            id: 9,
            vehicleId: 1,
            vehicle: 'کۆمپاکتەری 225',
            date: DateTime(2026, 12, 9),
            status: 'open',
            reqState: 'seen',
            description: 'برێک دەنگ دەدات',
            createdAt: DateTime(2026, 12, 9, 8),
            seenAt: DateTime(2026, 12, 9, 9),
            seenBy: 'وەرشە',
          ),
          RepairRequest(
            id: 20,
            vehicleId: 1,
            vehicle: 'کۆمپاکتەری 225',
            date: DateTime(2026, 12, 8),
            status: 'rejected',
            reqState: 'rejected',
            description: 'ماتۆڕ',
            createdAt: DateTime(2026, 12, 8, 8),
            rejectReason: 'outside',
          ),
        ];
    await t.pumpWidget(MaterialApp(home: VehicleRepairsScreen(vehicle: _v, preview: _repairs)));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('ws-req-accept-9')), findsOneWidget);
    expect(find.byKey(const Key('ws-req-reject-9')), findsOneWidget);
    expect(find.byKey(const Key('ws-req-fix-9')), findsOneWidget);
    expect(find.textContaining('وەرشە بینی'), findsWidgets);
    expect(find.byKey(const Key('ws-rej-20')), findsOneWidget);
    expect(find.textContaining('پێویستە ببرێتە دەرەوە'), findsOneWidget);
  });

  test('بەرپرسی وەرشە: ستافی ئیدارە، بێ ئەکاونت و دەرەوەی ئیدارە', () {
    final a = WorkshopStaff.fromMap({'id': 'u1', 'worker_id': 5, 'name': 'ئاراز', 'title': 'ژمێریار', 'workshop': true, 'staff': true});
    expect(a.hasAccount, isTrue);
    expect(a.on, isTrue);
    expect(a.title, 'ژمێریار');
    final b = WorkshopStaff.fromMap({'id': null, 'worker_id': 6, 'name': 'دلێر', 'workshop': false, 'staff': true});
    expect(b.hasAccount, isFalse);
    expect(b.on, isFalse);
    final c = WorkshopStaff.fromMap({'id': 'u3', 'name': 'چاودێر', 'workshop': true, 'staff': false});
    expect(c.staff, isFalse);
  });

  testWidgets('desktop: vehicles in three columns, vehicle page and form in two columns', (t) async {
    t.view.physicalSize = const Size(1536, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    const list = [
      WorkshopVehicle(id: 1, name: '201'),
      WorkshopVehicle(id: 2, name: '202'),
      WorkshopVehicle(id: 3, name: '203'),
      WorkshopVehicle(id: 4, name: '204'),
    ];
    await t.pumpWidget(const MaterialApp(home: WorkshopScreen(preview: (list, []))));
    await t.pumpAndSettle();
    double y(String s) => t.getCenter(find.text(s)).dy;
    expect(y('201'), y('203'));
    expect(y('204'), greaterThan(y('201')));

    await t.pumpWidget(MaterialApp(home: VehicleRepairsScreen(key: UniqueKey(), vehicle: _v, preview: _repairs)));
    await t.pumpAndSettle();
    // دوگمەی نوێ لە ستوونی لای ڕاست، کێشەکان لە لای چەپ
    expect(t.getCenter(find.byKey(const Key('ws-new'))).dx, greaterThan(t.getCenter(find.text('برێک دەنگ دەدات')).dx));

    await t.pumpWidget(
      MaterialApp(home: RepairFormScreen(vehicle: _v, partNames: const {}, storeItems: const [], openRepair: _repairs.first)),
    );
    await t.pumpAndSettle();
    expect(
      t.getCenter(find.byKey(const Key('repair-work'))).dx,
      greaterThan(t.getCenter(find.byKey(const Key('repair-receipt'))).dx),
    );
    expect(t.takeException(), isNull);
  });

  testWidgets('parts of the reported problem can be tapped into the work field', (t) async {
    t.view.physicalSize = const Size(400, 1900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    RepairDraft? sent;
    await t.pumpWidget(MaterialApp(
      home: RepairFormScreen(
        vehicle: _v,
        partNames: const {},
        storeItems: const [],
        openRepair: Repair(
            id: 9, vehicleId: 1, vehicle: 'x', date: DateTime(2026, 12, 9), open: true, kind: 'repair', problem: 'کارەبا، پاتری'),
        onSave: (d) async {
          sent = d;
          return const SaveResult('ok');
        },
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('work-hint-کارەبا')));
    await t.tap(find.byKey(const Key('work-hint-پاتری')));
    await t.tap(find.byKey(const Key('work-hint-پاتری')));
    await t.tap(find.byKey(const Key('repair-save')));
    await t.pumpAndSettle();
    expect(sent!.work, 'کارەبا، پاتری');
    expect(sent!.repair, 9);
  });
}
