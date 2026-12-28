import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/store/store_screen.dart';
import 'package:kalar_waste_attendance/services/store_service.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/app_sheet.dart';

const _items = [
  StoreItem(id: 1, name: 'گاز (گازۆیل)', unit: 'لیتر', kind: 'fuel', onHand: 20000),
  StoreItem(id: 2, name: 'هێلەک', unit: 'دانە', kind: 'item', onHand: 197, avgPrice: 2000),
  StoreItem(id: 3, name: 'گسک', unit: 'دانە', kind: 'item', onHand: 199),
  StoreItem(id: 4, name: 'جزمە', unit: 'جووت', kind: 'item', onHand: 0, minQty: 5),
];

typedef _Sent = (int, num, num?, String, String, String);

/// قەبارەی ڕاستەقینەی شاشە (setSurfaceSize کاریگەری لەسەر MediaQuery نییە)
void _view(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<List<_Sent>> _open(WidgetTester t, Size size, {StoreItem? initial}) async {
  _view(t, size);
  final sent = <_Sent>[];
  await t.pumpWidget(MaterialApp(
    home: Scaffold(
      body: Builder(
        builder: (c) => Center(
          child: FilledButton(
            key: const Key('open'),
            onPressed: () => showModalBottomSheet<bool>(
              context: c,
              isScrollControlled: true,
              backgroundColor: Colors.transparent,
              constraints: const BoxConstraints(maxWidth: 1040),
              builder: (_) => StoreReceiveSheet(
                items: _items,
                initial: initial,
                send: (it, q, cost, receipt, supplier, note) async {
                  sent.add((it.id, q, cost, receipt, supplier, note));
                  return 'ok';
                },
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  ));
  await t.tap(find.byKey(const Key('open')));
  await t.pumpAndSettle();
  return sent;
}

void main() {
  testWidgets('phone: pick item, quick +50, preview, save — the save bar is always visible', (t) async {
    final sent = await _open(t, const Size(380, 760));
    expect(t.takeException(), isNull);
    // دوگمەی تۆمارکردن لە خوارەوەیە و بێ scroll دیارە، بەڵام تا بڕ نەنووسرێت ناچالاکە
    expect(find.byKey(const Key('receive-save')).hitTestable(), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('receive-save'))).onPressed, isNull);

    await t.tap(find.byKey(const Key('receive-item-2')));
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('receive-qty-q50')));
    await t.tap(find.byKey(const Key('receive-qty-q50')));
    await t.pump();
    expect(find.descendant(of: find.byKey(const Key('receive-preview')), matching: find.text('247')), findsOneWidget);
    // نرخی ناوەندی پێشوو پێشنیار دەکرێت
    await t.ensureVisible(find.byKey(const Key('receive-cost-fill')));
    await t.tap(find.byKey(const Key('receive-cost-fill')));
    await t.pump();
    expect(find.textContaining('≈ 2,000'), findsOneWidget);

    await t.tap(find.byKey(const Key('receive-save')));
    await t.pumpAndSettle();
    expect(sent, [(2, 50, 100000, '', '', '')]);
    expect(find.byType(StoreReceiveSheet), findsNothing);
  });

  testWidgets('one receipt, several items: Enter adds to the receipt, badges and total show', (t) async {
    final sent = await _open(t, const Size(380, 900), initial: _items[1]);
    await t.enterText(find.byKey(const Key('receive-no')), 'A-17');
    await t.enterText(find.byKey(const Key('receive-supplier')), 'کۆمپانیای نوور');
    await t.enterText(find.byKey(const Key('receive-qty')), '20');
    await t.enterText(find.byKey(const Key('receive-cost')), '40000');
    await t.testTextInput.receiveAction(TextInputAction.done); // لەسەر خانەی نرخ: هیچ ناکات
    await t.pump();
    await t.showKeyboard(find.byKey(const Key('receive-qty')));
    await t.testTextInput.receiveAction(TextInputAction.done); // Enter لە خانەی بڕ ← دەچێتە ناو وەسڵ
    await t.pump();
    expect(find.byKey(const Key('receive-lines')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('receive-item-2')), matching: find.text('+20')), findsOneWidget); // نیشانە لەسەر کارتی هێلەک

    await t.ensureVisible(find.byKey(const Key('receive-item-3')));
    await t.pump();
    await t.tap(find.byKey(const Key('receive-item-3')));
    await t.pump();
    await t.enterText(find.byKey(const Key('receive-qty')), '10');
    await t.pump();
    expect(find.text('تۆمارکردنی 2 کەرەستە'), findsOneWidget);
    await t.tap(find.byKey(const Key('receive-save')));
    await t.pumpAndSettle();
    expect(sent, [
      (2, 20, 40000, 'A-17', 'کۆمپانیای نوور', ''),
      (3, 10, null, 'A-17', 'کۆمپانیای نوور', ''),
    ]);
  });

  testWidgets('desktop: item, quantity and price on the right, the live receipt on the left', (t) async {
    await _open(t, const Size(1400, 900));
    expect(t.takeException(), isNull);
    final grid = t.getRect(find.byKey(const Key('receive-item-1')));
    final qty = t.getRect(find.byKey(const Key('receive-qty')));
    final cost = t.getRect(find.byKey(const Key('receive-cost')));
    final no = t.getRect(find.byKey(const Key('receive-no')));
    expect(qty.top > grid.bottom, isTrue); // ١ کەرەستە، لە ژێریدا ٢ بڕ
    expect(cost.right < qty.left && cost.top < qty.bottom && cost.top > grid.bottom, isTrue); // نرخ لەتەنیشت بڕ
    expect(no.right < cost.left, isTrue); // وەسڵ لە لای چەپ
    expect(find.byKey(const Key('receive-todo')), findsOneWidget); // بۆچی دوگمەکە ناچالاکە
    // کەرەستەی بەتاڵ بۆ هاتن هەڵدەبژێردرێت (نەماوە ≠ ناچالاک)
    await t.tap(find.byKey(const Key('receive-item-4')));
    await t.pump();
    expect(find.text('بڕی جزمە'), findsOneWidget);
  });

  testWidgets('desktop receipt: the draft and total show live, a line can be edited, closing asks first', (t) async {
    final sent = await _open(t, const Size(1400, 900), initial: _items[1]);
    await t.enterText(find.byKey(const Key('receive-qty')), '20');
    await t.enterText(find.byKey(const Key('receive-cost')), '40000');
    await t.pump();
    expect(find.byKey(const Key('receive-line-draft')), findsOneWidget);
    expect(t.widget<Text>(find.byKey(const Key('receive-total'))).data, '40,000 دینار');
    await t.tap(find.byKey(const Key('receive-add-line')));
    await t.pump();
    await t.tap(find.byKey(const Key('receive-item-3')));
    await t.pump();
    await t.enterText(find.byKey(const Key('receive-qty')), '7');
    await t.pump();
    // دەستکاریی هێڵی یەکەم: ئەوەی ئێستا نووسراوە (7 گسک) ون نابێت
    await t.tap(find.byKey(const Key('receive-line-0')));
    await t.pump();
    expect(find.text('بڕی هێلەک'), findsOneWidget);
    expect(t.widget<TextField>(find.byKey(const Key('receive-qty'))).controller!.text, '20');
    expect(t.widget<TextField>(find.byKey(const Key('receive-cost'))).controller!.text, '40000');
    await t.enterText(find.byKey(const Key('receive-qty')), '25');
    await t.pump();
    // داخستن: پرسیار دەکات، و «نا» هیچ لەناو نابات
    await t.tap(find.byTooltip('داخستن'));
    await t.pumpAndSettle();
    expect(find.text('وەسڵەکە تۆمار نەکراوە'), findsOneWidget);
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    expect(find.byType(StoreReceiveSheet), findsOneWidget);
    await t.tap(find.byKey(const Key('receive-save')));
    await t.pumpAndSettle();
    expect(sent, [(3, 7, null, '', '', ''), (2, 25, 40000, '', '', '')]);
    expect(find.byType(StoreReceiveSheet), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('phone: dragging the sheet down asks first when the receipt has items', (t) async {
    await _open(t, const Size(390, 900), initial: _items[1]);
    final header = find.byIcon(Icons.move_to_inbox_rounded);
    await t.enterText(find.byKey(const Key('receive-qty')), '5');
    await t.pump();
    await t.tap(find.byKey(const Key('receive-add-line')));
    await t.pump();
    await t.fling(header, const Offset(0, 600), 2500);
    await t.pumpAndSettle();
    expect(find.text('وەسڵەکە تۆمار نەکراوە'), findsOneWidget);
    await t.binding.handlePopRoute(); // «نا»
    await t.pumpAndSettle();
    expect(find.byKey(const Key('receive-lines')), findsOneWidget); // هیچ لەناو نەچوو
    // بە وەسڵی بەتاڵ وەک پێشوو ڕاستەوخۆ دادەخرێت
    await t.ensureVisible(find.byKey(const Key('receive-line-remove-0')));
    await t.tap(find.byKey(const Key('receive-line-remove-0')));
    await t.pump();
    await t.fling(header, const Offset(0, 600), 2500);
    await t.pumpAndSettle();
    expect(find.byType(StoreReceiveSheet), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('removing a line from the receipt', (t) async {
    await _open(t, const Size(380, 900), initial: _items[2]);
    await t.enterText(find.byKey(const Key('receive-qty')), '5');
    await t.pump();
    await t.tap(find.byKey(const Key('receive-add-line')));
    await t.pump();
    expect(find.byKey(const Key('receive-lines')), findsOneWidget);
    await t.ensureVisible(find.byKey(const Key('receive-line-remove-0')));
    await t.tap(find.byKey(const Key('receive-line-remove-0')));
    await t.pump();
    expect(find.byKey(const Key('receive-lines')), findsNothing);
  });

  testWidgets('wide windows keep their own width (the theme used to cap every dialog at 520)', (t) async {
    _view(t, const Size(1500, 850));
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => showAppSheet<void>(
              context: c,
              constraints: const BoxConstraints(maxWidth: 1080),
              builder: (_) => StoreReceiveSheet(items: _items.sublist(1)),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
    expect(t.getSize(find.byType(StoreReceiveSheet)).width, greaterThan(1000));
  });

  testWidgets('a single item (gas page): no picker, only quantity and receipt', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: StoreReceiveSheet(items: _items.sublist(0, 1)))));
    expect(find.byKey(const Key('receive-item-1')), findsNothing);
    expect(find.byKey(const Key('receive-add-line')), findsNothing);
    expect(find.text('هاتنی گاز (گازۆیل)'), findsOneWidget);
    expect(find.byKey(const Key('receive-qty')), findsOneWidget);
  });
}
