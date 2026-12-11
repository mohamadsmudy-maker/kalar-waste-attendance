import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/store/store_issue_screen.dart';
import 'package:kalar_waste_attendance/screens/store/store_screen.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';

const _items = [
  StoreItem(id: 1, name: 'گاز (گازۆیل)', unit: 'لیتر', kind: 'fuel', onHand: 420, inQty: 500, monthOut: 80),
  StoreItem(id: 2, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 7, inQty: 10, monthOut: 3),
  StoreItem(id: 3, name: 'جزمە', unit: 'جووت', kind: 'item', onHand: 0, minQty: 5, inQty: 10),
  StoreItem(id: 4, name: 'بێڵ', unit: 'دانە', kind: 'item'),
];

void main() {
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
    await t.tap(find.text('گاز (گازۆیل)'));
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
    expect(find.textContaining('420', findRichText: true), findsOneWidget);
    expect(find.text('نەماوە'), findsOneWidget);
    expect(find.text('هێشتا نەهاتووە'), findsOneWidget);
    await t.tap(find.text('ئۆتۆمبێل'));
    await t.pumpAndSettle();
    expect(find.textContaining('120,010', findRichText: true), findsOneWidget);
    expect(find.text('20.0 لیتر'), findsOneWidget);
    await t.tap(find.text('مێژوو'));
    await t.pumpAndSettle();
    expect(find.textContaining('درا بە ئەحمەد'), findsOneWidget);
    expect(find.text('گەڕایەوە'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });
}
