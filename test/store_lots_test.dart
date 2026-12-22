import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/screens/store/store_lots_screen.dart';
import 'package:kalar_waste_attendance/services/store_lot_service.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

StoreLot lot({int id = 1, int qty = 40, int given = 12, bool open = true, bool mine = true}) => StoreLot(
      id: id,
      itemId: 7,
      item: 'هێلەک',
      holder: 1,
      holderName: 'احمد ابراهيم',
      qty: qty,
      given: given,
      remaining: open ? qty - given : 0,
      byName: 'رشید',
      at: DateTime.now(),
      closedAt: open ? null : DateTime.now(),
      returned: open ? null : qty - given,
      mine: mine,
    );

Future<void> pumpApp(WidgetTester t, Widget home) async {
  t.view.physicalSize = const Size(412 * 2, 900 * 2);
  t.view.devicePixelRatio = 2;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: Directionality(textDirection: TextDirection.rtl, child: home)));
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

Widget opener(Widget Function(BuildContext) sheet, void Function(Object?) onResult) => Scaffold(
      body: Builder(
        builder: (c) => Center(
          child: TextButton(
            key: const Key('open'),
            onPressed: () async => onResult(await showAttSheet<Object?>(c, sheet)),
            child: const Text('open'),
          ),
        ),
      ),
    );

void main() {
  // LotApi فەنکشنی static ـە؛ دوای هەر تاقیکردنەوەیەک دەگەڕێنرێتەوە بۆ ئەوەی تاقیکردنەوەکان کار لە یەکتر نەکەن
  final list = LotApi.list, holders = LotApi.holders, create = LotApi.create, given = LotApi.given;
  final check = LotApi.check, give = LotApi.give, queueGive = LotApi.queueGive, undo = LotApi.undo;
  final giveBack = LotApi.giveBack, returns = LotApi.returns, close = LotApi.close;
  tearDown(() {
    LotApi.list = list;
    LotApi.holders = holders;
    LotApi.create = create;
    LotApi.given = given;
    LotApi.check = check;
    LotApi.give = give;
    LotApi.queueGive = queueGive;
    LotApi.undo = undo;
    LotApi.giveBack = giveBack;
    LotApi.returns = returns;
    LotApi.close = close;
  });

  testWidgets('new lot: a failure after the first item still tells the caller to reload', (t) async {
    LotApi.holders = () async => const [LotHolder(id: 1, name: 'احمد ابراهيم')];
    var calls = 0;
    LotApi.create = (item, holder, qty, note) async => {'status': ++calls == 1 ? 'ok' : 'not_enough'};
    Object? result = 'none';
    final items = [
      const StoreItem(id: 7, name: 'هێلەک', unit: 'دانە', kind: 'item', onHand: 100),
      const StoreItem(id: 8, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 100),
    ];
    await pumpApp(t, opener((_) => NewLotSheet(items: items), (r) => result = r));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    await _tapK(t, 'lot-holder-1');
    await t.pump();
    for (final id in [7, 8]) {
      await t.tap(find.byKey(Key('lot-item-$id')));
      await t.pump();
      await t.enterText(find.byKey(Key('lot-qty-$id')), '5');
      await t.pump();
    }
    await t.tap(find.byKey(const Key('lot-send')));
    await t.pumpAndSettle();
    expect(calls, 2);
    expect(find.textContaining('تۆمار کران'), findsOneWidget);
    // داخستنی پەنجەرەکە ← true (تا لیست و ماوەی مەخزەن نوێ ببنەوە)
    Navigator.of(t.element(find.byKey(const Key('lot-send')))).maybePop();
    await t.pumpAndSettle();
    expect(result, isTrue);
  });

  testWidgets('supervisor sees what he holds and a scan button', (t) async {
    LotApi.list = ({int days = 60}) async => [lot(), lot(id: 2, given: 40), lot(id: 3, open: false)];
    await pumpApp(t, const StoreLotsScreen());
    expect(find.text('28 دانە لای تۆیە بۆ دابەشکردن'), findsOneWidget);
    expect(find.byKey(const Key('lot-scan-1')), findsOneWidget);
    expect(find.byKey(const Key('lot-scan-2')), findsNothing); // هەمووی دراوە
    expect(find.byKey(const Key('lot-scan-3')), findsNothing); // داخراوە
    expect(find.byKey(const Key('lot-new')), findsNothing);
  });

  testWidgets('keeper filters by supervisor name, held now and given back', (t) async {
    var asked = 0;
    LotApi.list = ({int days = 60}) async {
      asked = days;
      return [
        lot(), // احمد: ٤٠ دراوە، ١٢ دابەش، ٢٨ لایەتی
        StoreLot(
            id: 2, itemId: 8, item: 'گسک', holder: 2, holderName: 'دلێر', qty: 10, given: 1, returned: 9,
            closedAt: DateTime.now(), at: DateTime.now(), back: 4),
      ];
    };
    await pumpApp(t, const StoreLotsScreen(keeper: true));
    expect(asked, 365);
    Finder inTile(String k, String v) => find.descendant(of: find.byKey(Key(k)), matching: find.text(v));
    expect(inTile('lot-f-held', '28'), findsOneWidget);
    expect(inTile('lot-f-given', '13'), findsOneWidget);
    expect(inTile('lot-f-back', '9'), findsOneWidget); // بڕی داخستن + بەشبەش، دووجار ناژمێردرێت

    await _tapK(t, 'lot-f-held');
    expect(find.byKey(const Key('lot-1')), findsOneWidget);
    expect(find.byKey(const Key('lot-2')), findsNothing);
    await _tapK(t, 'lot-f-back');
    expect(find.byKey(const Key('lot-1')), findsNothing);
    expect(find.byKey(const Key('lot-2')), findsOneWidget);

    await _tapK(t, 'lot-h-1'); // احمد هیچی نەداوەتەوە
    expect(find.byKey(const Key('lot-clear')), findsOneWidget);
    await _tapK(t, 'lot-f-back');
    expect(find.byKey(const Key('lot-holder-card')), findsOneWidget);
    expect(find.byKey(const Key('lot-1')), findsOneWidget);
    await _tapK(t, 'lot-h-1');
    await _typeK(t, 'lot-search', 'دلێر');
    expect(find.byKey(const Key('lot-1')), findsNothing);
    expect(find.byKey(const Key('lot-2')), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('give: a worker who already has one needs a reason', (t) async {
    (int, int, String?)? sent;
    Object? result;
    LotApi.give = (lot, worker, reason) async {
      sent = (lot, worker, reason);
      return {'status': 'ok', 'remaining': 27};
    };
    const c = LotCheck(status: 'ok', id: 55, name: 'کاروان', hasOpen: true, lastDays: 20);
    await pumpApp(t, opener((_) => LotGiveSheet(lot: lot(), check: c, remaining: 28), (r) => result = r));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    expect(find.textContaining('20 ڕۆژ لەمەوبەر'), findsOneWidget);
    await t.tap(find.byKey(const Key('lot-give')));
    await t.pump();
    expect(sent, isNull); // بێ هۆکار ناکرێت
    await t.tap(find.byKey(const Key('lot-reason-broken')));
    await t.pump();
    await t.tap(find.byKey(const Key('lot-give')));
    await t.pumpAndSettle();
    expect(sent, (1, 55, 'broken'));
    expect(result, 27);
  });

  testWidgets('give: a new worker gets it straight away', (t) async {
    (int, int, String?)? sent;
    LotApi.give = (lot, worker, reason) async {
      sent = (lot, worker, reason);
      return {'status': 'ok', 'remaining': 27};
    };
    const c = LotCheck(status: 'ok', id: 56, name: 'سەلام');
    await pumpApp(t, opener((_) => LotGiveSheet(lot: lot(), check: c, remaining: 28), (_) {}));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('lot-give')));
    await t.pumpAndSettle();
    expect(sent, (1, 56, null));
  });

  testWidgets('keeper gives 40 to a supervisor', (t) async {
    (int, int, int, String)? sent;
    LotApi.holders = () async => const [
          LotHolder(id: 1, name: 'احمد ابراهيم', title: 'چاودێر/کابیسە'),
          LotHolder(id: 4, name: 'هێمن', hasAccount: false),
        ];
    LotApi.create = (item, holder, qty, note) async {
      sent = (item, holder, qty, note);
      return {'status': 'ok', 'id': 9};
    };
    const items = [StoreItem(id: 7, name: 'هێلەک', unit: 'دانە', kind: 'item', onHand: 50)];
    await pumpApp(t, opener((_) => const NewLotSheet(items: items), (_) {}));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    await _tapK(t, 'lot-item-7');
    await t.pump();
    await _typeK(t, 'lot-qty-7', '60');
    await t.pump();
    expect(find.text('ئەوەندە لە مەخزەن نییە'), findsOneWidget);
    await _typeK(t, 'lot-qty-7', '40');
    await _tapK(t, 'lot-holder-4'); // ئەکاونتی نییە ← هەڵنابژێردرێت
    await t.pump();
    await _tapK(t, 'lot-holder-1');
    await t.pump();
    await t.tap(find.byKey(const Key('lot-send')));
    await t.pumpAndSettle();
    expect(sent, (7, 1, 40, ''));
  });

  testWidgets('keeper gives several items to a supervisor at once', (t) async {
    final sent = <(int, int, int)>[];
    LotApi.holders = () async => const [LotHolder(id: 1, name: 'احمد ابراهيم')];
    LotApi.create = (item, holder, qty, note) async {
      sent.add((item, holder, qty));
      return {'status': 'ok', 'id': 9};
    };
    const items = [
      StoreItem(id: 7, name: 'هێلەک', unit: 'دانە', kind: 'item', onHand: 50),
      StoreItem(id: 8, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 30),
      StoreItem(id: 9, name: 'مەتەری', unit: 'دانە', kind: 'item', onHand: 20),
    ];
    await pumpApp(t, opener((_) => const NewLotSheet(items: items), (_) {}));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    await _tapK(t, 'lot-item-7');
    await _tapK(t, 'lot-item-8');
    await t.pump();
    await _typeK(t, 'lot-qty-7', '40');
    await _typeK(t, 'lot-qty-8', '25');
    await _tapK(t, 'lot-holder-1');
    await t.pump();
    expect(find.textContaining('دانی 2 کەرەستە'), findsOneWidget);
    await t.tap(find.byKey(const Key('lot-send')));
    await t.pumpAndSettle();
    expect(sent, [(7, 1, 40), (8, 1, 25)]);
  });

  testWidgets('the button says what is missing, then a summary shows before saving', (t) async {
    LotApi.holders = () async => const [LotHolder(id: 1, name: 'ئاراز حسن کریم رضا', title: 'چاودێر/بازار', openLots: 2)];
    const items = [StoreItem(id: 7, name: 'هێلەک', unit: 'دانە', kind: 'item', onHand: 50)];
    await pumpApp(t, opener((_) => const NewLotSheet(items: items), (_) {}));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    expect(find.text('سەرەتا چاودێرێک هەڵبژێرە'), findsOneWidget);
    await _tapK(t, 'lot-holder-1');
    expect(find.text('کەرەستەیەک هەڵبژێرە'), findsOneWidget);
    await _tapK(t, 'lot-item-7');
    expect(find.text('بڕی هێلەک بنووسە'), findsOneWidget);
    expect(find.byKey(const Key('lot-summary')), findsNothing);
    await _typeK(t, 'lot-qty-7', '40');
    expect(find.text('دان بە ئاراز حسن'), findsOneWidget);
    expect(find.byKey(const Key('lot-summary')), findsOneWidget);
    expect(find.text('لەسەر ئاراز حسن کریم رضا تۆمار دەکرێت'), findsOneWidget);
  });

  testWidgets('detail: undo today and keeper closes the lot', (t) async {
    final undone = <int>[];
    var closed = false;
    LotApi.given = (lot) async => [LotGiven(moveId: 5, workerId: 55, worker: 'کاروان', at: DateTime.now())];
    LotApi.undo = (move) async {
      undone.add(move);
      return 'ok';
    };
    LotApi.close = (lot) async {
      closed = true;
      return {'status': 'ok', 'returned': 28};
    };
    await pumpApp(t, opener((_) => LotDetailSheet(lot: lot(), keeper: true), (_) {}));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    expect(find.text('کاروان'), findsOneWidget);
    await t.tap(find.byKey(const Key('lot-undo-5')));
    await t.pumpAndSettle();
    await t.tap(find.text('هەڵوەشاندنەوە').last);
    await t.pumpAndSettle();
    expect(undone, [5]);
    await t.tap(find.byKey(const Key('lot-close')));
    await t.pumpAndSettle();
    await t.tap(find.text('داخستن').last);
    await t.pumpAndSettle();
    expect(closed, isTrue);
  });

  testWidgets('detail: keeper takes back part of the lot (40 given, 20 back)', (t) async {
    final sent = <(int, int, String)>[];
    LotApi.given = (lot) async => const [];
    LotApi.returns = (lot) async => const [];
    LotApi.giveBack = (lot, qty, note) async {
      sent.add((lot, qty, note));
      LotApi.returns = (lot) async => [LotReturn(id: 9, qty: qty, note: note, by: 'رشید', at: DateTime.now())];
      return {'status': 'ok', 'returned': qty, 'remaining': 40 - qty, 'closed': false};
    };
    await pumpApp(t, opener((_) => LotDetailSheet(lot: lot(given: 0), keeper: true), (_) {}));
    await t.tap(find.byKey(const Key('open')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('lot-return')), findsOneWidget);
    await t.tap(find.byKey(const Key('lot-return')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('lot-ret-qty')), '50');
    await t.pump();
    expect(t.widget<FilledButton>(find.byKey(const Key('lot-ret-go'))).onPressed, isNull);
    await t.enterText(find.byKey(const Key('lot-ret-qty')), '20');
    await t.enterText(find.byKey(const Key('lot-ret-note')), 'زیادە بوو');
    await t.pump();
    await t.tap(find.byKey(const Key('lot-ret-go')));
    await t.pumpAndSettle();
    expect(sent, [(1, 20, 'زیادە بوو')]);
    expect(find.byKey(const Key('lot-ret-9'), skipOffstage: false), findsOneWidget);
    // ماوە لای چاودێر: ٢٠
    expect(find.text('20'), findsWidgets);
    await t.pump(const Duration(seconds: 6));
  });

  testWidgets('supervisor banner counts what he holds', (t) async {
    LotApi.list = ({int days = 60}) async => [lot(), lot(id: 2, qty: 10, given: 0), lot(id: 3, mine: false)];
    await pumpApp(t, const Scaffold(body: MyLotsBanner()));
    expect(find.text('38 دانە کەرەستە لای تۆیە بۆ دابەشکردن'), findsOneWidget);
  });
}

Future<void> _tapK(WidgetTester t, String k) async {
  await t.ensureVisible(find.byKey(Key(k)));
  await t.pump();
  await t.tap(find.byKey(Key(k)));
  await t.pump();
}

Future<void> _typeK(WidgetTester t, String k, String v) async {
  await t.ensureVisible(find.byKey(Key(k)));
  await t.pump();
  await t.enterText(find.byKey(Key(k)), v);
  await t.pump();
}
