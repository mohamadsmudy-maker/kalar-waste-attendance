import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/receipts_screen.dart';
import 'package:kalar_waste_attendance/services/receipt_service.dart';

void main() {
  final now = DateTime.now();
  final items = [
    Receipt(src: 'store', id: 1, at: now, title: '2 دانە گسک', by: 'مەخزەندار', forId: 5, forName: 'ئەحمەد'),
    Receipt(src: 'repair', id: 7, at: now, title: 'گۆڕینی پاتی برێک', detail: '201 • 110,000 دینار', by: 'وەرشە', forId: 9),
    Receipt(src: 'store', id: 2, at: now, title: '1 دانە حاوێ', mine: false, forId: 12, forName: 'سەلام'),
    Receipt(src: 'store', id: 3, at: now.subtract(const Duration(days: 3)), title: '1 دانە بێڵ', status: 'auto'),
  ];

  setUp(() {
    ReceiptService.loader = () async => items;
    ReceiptService.pending.value = 0;
  });
  tearDown(() {
    ReceiptService.loader = null;
    ReceiptService.sender = null;
  });

  testWidgets('banner shows only when something waits, opens the list', (t) async {
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: Column(children: [ReceiptsBanner()]))));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('receipts-banner')), findsOneWidget);
    expect(find.textContaining('3 شت چاوەڕێی'), findsOneWidget);

    ReceiptService.loader = () async => const [];
    ReceiptService.pending.value = 0;
    await t.pump();
    expect(find.byKey(const Key('receipts-banner')), findsNothing);
  });

  testWidgets('yes and no: no asks why, both send, pending count drops', (t) async {
    final sent = <String>[];
    ReceiptService.sender = (r, ok, note) async {
      sent.add('${r.src}${r.id}:$ok:$note');
      return 'ok';
    };
    await t.pumpWidget(const MaterialApp(home: ReceiptsScreen()));
    await t.pumpAndSettle();

    expect(find.text('بۆ: سەلام (مۆبایلی نییە)'), findsOneWidget);
    expect(find.text('بەڵێ، کرا'), findsOneWidget); // وەرشە
    expect(find.text('خۆکار وەرگیرا'), findsOneWidget); // دوای ٤٨ کاتژمێر

    await t.tap(find.byKey(const Key('receipt-yes-store-1')));
    await t.pumpAndSettle();
    expect(sent, ['store1:true:']);
    expect(ReceiptService.pending.value, 2);

    await t.ensureVisible(find.byKey(const Key('receipt-no-repair-7')));
    await t.tap(find.byKey(const Key('receipt-no-repair-7')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('receipt-why')), 'هیچ نەکراوە');
    await t.tap(find.byKey(const Key('receipt-why-send')));
    await t.pumpAndSettle();
    expect(sent.last, 'repair7:false:هیچ نەکراوە');
    expect(ReceiptService.pending.value, 1);
    expect(find.text('ڕەتکرایەوە'), findsOneWidget);
  });

  testWidgets('admin denials banner opens the list', (t) async {
    final list = [
      ReceiptDenial(src: 'store', id: 1, at: now, title: '20 لیتر گاز', detail: '201', forName: 'عماد', by: 'هێمن', note: 'نەمگرت'),
      ReceiptDenial(src: 'repair', id: 2, at: now, title: 'گۆڕینی تایە', forName: 'عماد'),
    ];
    await t.pumpWidget(MaterialApp(
      home: Scaffold(body: Column(children: [DenialsBanner(src: 'store', loader: () async => list)])),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('1 تۆمار ڕەتکراوەتەوە'), findsOneWidget);
    await t.tap(find.byKey(const Key('denials-banner')));
    await t.pumpAndSettle();
    expect(find.text('20 لیتر گاز'), findsOneWidget);
    expect(find.text('«نەمگرت»'), findsOneWidget);
  });
}
