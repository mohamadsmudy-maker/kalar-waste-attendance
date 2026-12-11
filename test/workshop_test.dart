import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/workshop/repair_form_screen.dart';
import 'package:kalar_waste_attendance/screens/workshop/workshop_screen.dart';
import 'package:kalar_waste_attendance/services/error_reporter.dart';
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
    await t.enterText(find.byKey(const Key('repair-work')), 'چاکردنی دەرگا');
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
    expect(find.text('1 کێشەی ڕاپۆرتکراو'), findsOneWidget);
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
}
