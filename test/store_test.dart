import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/qr_scan_screen.dart';
import 'package:kalar_waste_attendance/screens/store/store_issue_screen.dart';
import 'package:kalar_waste_attendance/screens/store/store_history.dart';
import 'package:kalar_waste_attendance/screens/store/store_screen.dart';
import 'package:kalar_waste_attendance/services/store_lot_service.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';

const _items = [
  StoreItem(id: 1, name: 'گاز (گازۆیل)', unit: 'لیتر', kind: 'fuel', onHand: 420, inQty: 500, monthOut: 80),
  StoreItem(id: 2, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 7, inQty: 10, monthOut: 3),
  StoreItem(id: 3, name: 'جزمە', unit: 'جووت', kind: 'item', onHand: 0, minQty: 5, inQty: 10),
  StoreItem(id: 4, name: 'بێڵ', unit: 'دانە', kind: 'item'),
  StoreItem(id: 5, name: 'دەستکێش', unit: 'جووت', kind: 'item', onHand: 30, inQty: 30),
];

/// کۆمپیوتەر: کۆدی QR ـەکە دەنووسرێت (وەک سکانەری USB)
Future<void> _type(WidgetTester t, String code) async {
  await t.enterText(find.byKey(const Key('qr-manual')), code);
  await t.testTextInput.receiveAction(TextInputAction.done);
  await t.pumpAndSettle();
}

void main() {
  test('store keeper list: staff without an account cannot be switched on', () {
    final a = StoreKeeper.fromJson({'id': null, 'worker_id': 20, 'name': 'شکار', 'title': 'چاودێر', 'store_keeper': false, 'staff': true});
    final b = StoreKeeper.fromJson({'id': 'u1', 'worker_id': 24, 'name': 'یوسف', 'store_keeper': true, 'staff': true});
    expect(a.hasAccount, isFalse);
    expect(b.hasAccount && b.on && b.staff, isTrue);
  });

  test('only badge / sticker QR codes are accepted (never the login card)', () {
    expect(storeQrOk('KW:12'), isTrue);
    expect(storeQrOk('kw-00012'), isTrue);
    expect(storeQrOk('KV:3'), isTrue);
    expect(storeQrOk('KWL:abcdef'), isFalse);
    expect(storeQrOk('https://x'), isFalse);
  });

  test('quantities print nicely', () {
    expect(storeQty(1200), '1,200');
    expect(storeQty(12.0), '12');
    expect(storeQty(12.5), '12.5');
    expect(const StoreVehicle(id: 1, name: 'a', kmMonth: 400, fuelMonth: 80).per100, 20);
    expect(const StoreVehicle(id: 1, name: 'a', kmMonth: 5, fuelMonth: 80).per100, isNull);
  });

  testWidgets('give brooms to a worker: item, quantity, send, then same person again', (t) async {
    (int, num, StoreTarget)? sent;
    await t.pumpWidget(
      MaterialApp(
        home: StoreIssueScreen(
          items: _items,
          target: const StoreTarget.worker(5, 'ئەحمەد'),
          send: (i, q, to, n, rep, why) async {
            sent = (i, q, to);
            return const IssueResult('ok', onHand: 5);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('issue-send')), findsNothing);
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '2');
    await t.pump();
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect(sent?.$1, 2);
    expect(sent?.$2, 2);
    expect(sent?.$3.id, 5);
    expect(find.textContaining('درا بە ئەحمەد'), findsOneWidget);
    await t.tap(find.text('شتێکی تر بۆ ئەحمەد'));
    await t.pumpAndSettle();
    expect(find.text('ماوە: 5 دانە'), findsOneWidget);
  });

  testWidgets('basket: several items for one worker, sent together without leaving the screen', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final sent = <(int, num)>[];
    await t.pumpWidget(
      MaterialApp(
        home: StoreIssueScreen(
          items: _items,
          target: const StoreTarget.worker(5, 'ئەحمەد'),
          lastLoader: (i, to) async => const [],
          send: (i, q, to, n, rep, why) async {
            sent.add((i, q));
            return const IssueResult('ok', onHand: 3);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '2');
    await t.pump();
    await t.tap(find.byKey(const Key('issue-add')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('issue-cart')), findsOneWidget);
    expect(sent, isEmpty, reason: 'nothing is sent until the final button');
    await t.tap(find.text('دەستکێش'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '3');
    await t.pump();
    expect(find.text('دانی هەمووی (2 شت)'), findsOneWidget);
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect(sent, [(2, 2), (5, 3)]);
  });

  testWidgets('gas is not offered to a person, nor to a vehicle picked by name', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    for (final to in const [
      StoreTarget.worker(5, 'ئەحمەد', job: 'driver'),
      StoreTarget.vehicle(201, '201'),
    ]) {
      await t.pumpWidget(MaterialApp(
        home: StoreIssueScreen(key: ValueKey(to.name), items: _items, target: to, lastLoader: (i, to) async => const []),
      ));
      await t.pumpAndSettle();
      expect(find.text('گسک'), findsOneWidget);
      expect(find.text('گاز (گازۆیل)'), findsNothing, reason: to.name);
      expect(find.byKey(const Key('issue-gas-hint')), findsOneWidget, reason: 'says why, and what to scan');
    }
  });

  testWidgets("gas page: a worker's QR is refused with the reason, the vehicle's QR gives the gas", (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await t.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    final looked = <String>[];
    (int, num, StoreTarget)? sent;
    await t.pumpWidget(MaterialApp(
      home: StoreIssueScreen(
        items: _items,
        item: _items.first,
        lookup: (code) async {
          looked.add(code);
          return const StoreTarget.vehicle(201, '201', sub: 'عماد');
        },
        send: (i, q, to, n, rep, why) async {
          sent = (i, q, to);
          return const IssueResult('ok', onHand: 380);
        },
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('سکانی QR ـی ئۆتۆمبێل'), findsOneWidget);
    expect(find.byKey(const Key('issue-manual')), findsNothing, reason: 'gas is never given by name');
    expect(find.byKey(const Key('issue-lots')), findsNothing);
    await t.tap(find.byKey(const Key('issue-scan')));
    await t.pumpAndSettle();
    await _type(t, 'KW-00005');
    expect(find.byType(QrScanScreen), findsOneWidget);
    expect(find.textContaining('ئەمە QR ـی کرێکارە'), findsOneWidget);
    await _type(t, 'xyz');
    expect(find.text('ئەمە QR ـی ئۆتۆمبێل نییە.'), findsOneWidget);
    expect(looked, isEmpty);
    await _type(t, 'KV-0201');
    expect(find.byType(QrScanScreen), findsNothing);
    expect(looked, ['KV-0201']);
    expect(find.text('عماد'), findsOneWidget, reason: 'the driver who will confirm it');
    await t.enterText(find.byKey(const Key('issue-qty')), '40');
    await t.pump();
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect((sent?.$1, sent?.$2, sent?.$3.id, sent?.$3.vehicle), (1, 40, 201, true));
    expect(find.text('ئۆتۆمبێلێکی تر (QR)'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets("give screen: the vehicle's QR brings the gas, the next worker's QR takes it away", (t) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await t.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var calls = 0;
    await t.pumpWidget(MaterialApp(
      home: StoreIssueScreen(
        items: _items,
        vehicles: const [StoreVehicle(id: 201, name: '201')],
        lastLoader: (i, to) async => const [],
        lookup: (code) async => code.startsWith('KV')
            ? const StoreTarget.vehicle(201, '201')
            : const StoreTarget.worker(5, 'ئەحمەد', job: 'driver'),
        send: (i, q, to, n, rep, why) async {
          calls++;
          return const IssueResult('ok');
        },
      ),
    ));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('issue-manual')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-search')), '201');
    await t.pump();
    await t.tap(find.byKey(const Key('target-v201')));
    await t.pumpAndSettle();
    expect(find.text('گاز (گازۆیل)'), findsNothing);
    await t.tap(find.byKey(const Key('issue-rescan')));
    await t.pumpAndSettle();
    await _type(t, 'KV:201');
    expect(find.byKey(const Key('issue-gas-hint')), findsNothing);
    await t.tap(find.text('گاز (گازۆیل)'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '40');
    await t.pump();
    expect(find.byKey(const Key('issue-send')), findsOneWidget);
    // «گۆڕین» ← باجی کرێکار: گازە هەڵبژێردراوەکە لەگەڵیدا ناچێت
    await t.tap(find.text('گۆڕین'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('issue-scan')));
    await t.pumpAndSettle();
    await _type(t, 'KW:5');
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.text('گاز (گازۆیل)'), findsNothing);
    expect(find.byKey(const Key('issue-send')), findsNothing);
    expect(calls, 0);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('leaving the give screen with a filled basket asks first', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => TextButton(
            onPressed: () => Navigator.of(c).push(MaterialPageRoute(
              builder: (_) => StoreIssueScreen(items: _items, target: const StoreTarget.worker(5, 'ئەحمەد'), lastLoader: (i, to) async => const []),
            )),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '2');
    await t.pump();
    await t.tap(find.byKey(const Key('issue-add')));
    await t.pumpAndSettle();
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    expect(find.text('لیستەکە نەدراوە'), findsOneWidget);
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(find.byType(StoreIssueScreen), findsOneWidget, reason: 'stays on the screen');
    await t.binding.handlePopRoute();
    await t.pumpAndSettle();
    await t.tap(find.text('دەرچوون'));
    await t.pumpAndSettle();
    expect(find.byType(StoreIssueScreen), findsNothing);
  });

  testWidgets('shows when the item was last given and swaps a broken one', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    (int?, String?)? sent;
    await t.pumpWidget(
      MaterialApp(
        home: StoreIssueScreen(
          items: _items,
          target: const StoreTarget.worker(5, 'ئەحمەد'),
          lastLoader: (i, to) async => i == 2
              ? [
                  LastGiven(id: 77, at: DateTime(2026, 12, 4), qty: 1, state: 'open', days: 7, by: 'کاروان'),
                  LastGiven(id: 50, at: DateTime(2026, 11, 2), qty: 1, state: 'broken', days: 39),
                ]
              : const [],
          send: (i, q, to, n, rep, why) async {
            sent = (rep, why);
            return const IssueResult('replaced', onHand: 4, replaced: true);
          },
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('دەستکێش'));
    await t.pumpAndSettle();
    expect(find.textContaining('یەکەم جارە'), findsOneWidget);
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    expect(find.textContaining('7 ڕۆژ لەمەوبەر'), findsOneWidget);
    expect(find.textContaining('هێشتا لای خۆیەتی'), findsOneWidget);
    await t.tap(find.byKey(const Key('reason-broken')));
    await t.pumpAndSettle();
    expect(find.textContaining('گۆڕینەوە:'), findsOneWidget);
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect(sent, (77, 'broken'));
    expect(find.textContaining('گۆڕدرایەوە'), findsWidgets);
  });

  testWidgets('cannot give more than on hand; empty items are disabled', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1200));
    addTearDown(() => t.binding.setSurfaceSize(null));
    var calls = 0;
    await t.pumpWidget(
      MaterialApp(
        home: StoreIssueScreen(
          items: _items,
          target: const StoreTarget.worker(5, 'ئەحمەد'),
          send: (i, q, to, n, rep, why) async {
            calls++;
            return const IssueResult('ok');
          },
        ),
      ),
    );
    await t.tap(find.text('جزمە'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('issue-qty')), findsNothing);
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '9');
    await t.pump();
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect(calls, 0);
    expect(find.textContaining('تەنها 7'), findsOneWidget);
  });

  testWidgets('store screen shows stock, vehicles and history', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1400));
    await t.pumpWidget(
      MaterialApp(
        home: StoreScreen(
          preview: (
            _items,
            const [
              StoreVehicle(
                id: 1,
                name: 'کابیسە ١',
                plate: '12345',
                driver: 'سەلام',
                odometer: 120010,
                baseSet: true,
                kmMonth: 400,
                fuelMonth: 80,
              ),
            ],
            [
              StoreMove(
                id: 1,
                at: DateTime(2026, 12, 10, 9),
                kind: 'out',
                item: 'گسک',
                unit: 'دانە',
                qty: 3,
                workerId: 1,
                worker: 'ئەحمەد',
              ),
            ],
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    // گاز لە تابی کەرەستە نییە، تەنها لە تابی گازی ئۆتۆمبێل
    expect(find.textContaining('420', findRichText: true), findsNothing);
    expect(find.text('نەماوە'), findsOneWidget);
    expect(find.text('هێشتا نەهاتووە'), findsOneWidget);
    expect(find.text('گازی ئۆتۆمبێل'), findsNothing); // تابی گاز لە مەخزەن نەماوە
    expect(find.byKey(const Key('store-open-gas')), findsOneWidget);
    await t.tap(find.byKey(const Key('store-open-gas')));
    await t.pumpAndSettle();
    expect(find.textContaining('420', findRichText: true), findsWidgets);
    expect(find.textContaining('120,010', findRichText: true), findsOneWidget);
    expect(find.text('20.0 لیتر'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.text('مێژوو'));
    await t.pumpAndSettle();
    expect(find.textContaining('درا بە ئەحمەد'), findsOneWidget);
    expect(find.text('گەڕاندنەوە'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('phone: bottom bar has give, receive and bulk-to-supervisor, no overflow at 360', (t) async {
    await t.binding.setSurfaceSize(const Size(360, 780));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: StoreScreen(preview: (_items, const [], const []))));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('store-give')), findsOneWidget);
    expect(find.text('هاتن'), findsOneWidget);
    expect(find.byKey(const Key('store-lots-mobile')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('buying suggestion from monthly use', () {
    const low = StoreItem(id: 9, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 2, minQty: 5, inQty: 40, avgMonth: 12);
    expect(low.buySuggestion, 15); // 12 + 5 - 2
    const ok = StoreItem(id: 9, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 30, minQty: 5, inQty: 40, avgMonth: 12);
    expect(ok.buySuggestion, isNull);
    const used = StoreItem(id: 9, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 5, inQty: 40, avgMonth: 12);
    expect(used.buySuggestion, 7); // less than half a month left
  });

  testWidgets('warns when an item is asked for again before its normal life', (t) async {
    await t.binding.setSurfaceSize(const Size(420, 1600));
    addTearDown(() => t.binding.setSurfaceSize(null));
    const boots = StoreItem(id: 7, name: 'جزمە', unit: 'جووت', kind: 'item', onHand: 9, inQty: 10, lifeDays: 180);
    await t.pumpWidget(
      MaterialApp(
        home: StoreIssueScreen(
          items: const [boots],
          item: boots,
          target: const StoreTarget.worker(5, 'ئەحمەد'),
          lastLoader: (i, to) async => [
            LastGiven(id: 3, at: DateTime(2026, 11, 21), qty: 1, state: 'open', days: 20),
            LastGiven(id: 2, at: DateTime(2026, 10, 30), qty: 1, state: 'lost', days: 42),
          ],
          send: (i, q, to, n, rep, why) async => const IssueResult('ok'),
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.textContaining('پێش تەواوبوونی ماوەی ئاسایی'), findsOneWidget);
    expect(find.textContaining('3ـەمین جارە لە 2 مانگدا'), findsOneWidget);
  });

  testWidgets('count history shows what went missing', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: StoreCountsPage(
          title: 'ژماردنەکان',
          loader: () async => [
            StoreCount(id: 1, at: DateTime(2026, 12, 10), item: 'گاز (گازۆیل)', unit: 'لیتر',
                counted: 380, expected: 420, diff: -40, value: -40000, by: 'کاروان'),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('\u200e-40 لیتر'), findsOneWidget);
    expect(find.textContaining('40,000 دینار'), findsWidgets);
    await t.pumpWidget(
      MaterialApp(
        home: FuelAlertsPage(
          alerts: [
            FuelAlert(moveId: 1, vehicleId: 1, vehicle: '225', at: DateTime(2026, 12, 10, 9), liters: 30, kind: 'twice'),
          ],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('دوو جار گاز لە یەک ڕۆژدا'), findsOneWidget);
  });

  testWidgets('give screen: QR first, no vehicle list, name search only behind "no QR"', (t) async {
    await t.pumpWidget(
      MaterialApp(
        home: StoreIssueScreen(
          items: _items,
          vehicles: const [StoreVehicle(id: 201, name: '201', plate: '12345', driver: 'عماد')],
        ),
      ),
    );
    await t.pumpAndSettle();
    expect(find.byKey(const Key('issue-scan')), findsOneWidget);
    expect(find.byKey(const Key('target-v201')), findsNothing);
    expect(find.byKey(const Key('issue-search')), findsNothing);
    await t.tap(find.byKey(const Key('issue-manual')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('issue-search')), findsOneWidget);
    await t.enterText(find.byKey(const Key('issue-search')), 'عما');
    await t.pump();
    expect(find.byKey(const Key('target-v201')), findsOneWidget);
    await t.tap(find.byKey(const Key('target-v201')));
    await t.pumpAndSettle();
    expect(find.text('بێ سکان'), findsOneWidget);
    expect(find.byKey(const Key('issue-rescan')), findsOneWidget);
  });

  testWidgets('tools are visible on desktop and in the labelled «ئامرازەکان» button', (t) async {
    await t.binding.setSurfaceSize(const Size(1600, 1000));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(MaterialApp(home: StoreScreen(preview: (_items, const [], const []))));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('store-tool-counts')), findsOneWidget);
    expect(find.byKey(const Key('store-tool-stickers')), findsNothing);
    expect(find.text('ئامرازەکان'), findsWidgets);
    await t.tap(find.byKey(const Key('store-more')));
    await t.pumpAndSettle();
    expect(find.text('مێژووی ژماردنەکان'), findsNWidgets(2));
  });

  testWidgets('giving to a supervisor asks: for himself or to hand out (lot on his account)', (t) async {
    final lots = <(int, int, int)>[];
    var issued = 0;
    final old = LotApi.create;
    LotApi.create = (item, holder, qty, note) async {
      lots.add((item, holder, qty));
      return {'status': 'ok', 'id': 1};
    };
    addTearDown(() => LotApi.create = old);
    await t.pumpWidget(
      MaterialApp(
        home: Navigator(
          onGenerateRoute: (_) => MaterialPageRoute(
            builder: (_) => StoreIssueScreen(
              items: _items,
              target: const StoreTarget.worker(2, 'دلێر', job: 'supervisor'),
              send: (i, q, to, n, rep, why) async {
                issued++;
                return const IssueResult('ok', onHand: 5);
              },
            ),
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
    await t.tap(find.text('گسک'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('issue-qty')), '3');
    await t.pump();
    await t.tap(find.byKey(const Key('issue-send')));
    await t.pumpAndSettle();
    expect(find.text('بۆ دابەشکردن بەسەر کرێکاران'), findsOneWidget);
    await t.tap(find.byKey(const Key('use-lot')));
    await t.pumpAndSettle();
    expect(lots, [(2, 2, 3)]);
    expect(issued, 0);
  });

  testWidgets('history shows a hand-out lot given to a supervisor', (t) async {
    final m = StoreMove.fromMap({
      'id': -2, 'at': '2026-12-17T12:26:18Z', 'kind': 'lot', 'item': 'حاوێ', 'unit': 'دانە', 'qty': 11,
      'worker_id': 2, 'worker': 'دلێر', 'note': 'بۆ دابەشکردن بەسەر کرێکاران', 'by_name': 'ڕزگار',
    });
    expect(m.returnable, isFalse);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MoveTile(m: m))));
    expect(find.text('حاوێ'), findsOneWidget);
    expect(find.text('درا بە دلێر بۆ دابەشکردن'), findsOneWidget);
    expect(find.textContaining('−11 دانە'), findsOneWidget);
  });
}
