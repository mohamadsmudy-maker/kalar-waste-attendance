import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/payout_screen.dart';
import 'package:kalar_waste_attendance/services/payout_service.dart';

void main() {
  test('QR filter accepts only worker badges', () {
    expect(payQrOk('KW-00012'), isTrue);
    expect(payQrOk(' kw:5 '), isTrue);
    expect(payQrOk('KV-00012'), isFalse, reason: 'vehicle sticker is not a badge');
    expect(payQrOk('hello'), isFalse);
  });

  testWidgets('manual number → confirm card → record as not scanned → list refreshes', (t) async {
    final paid = <Payout>[];
    final calls = <String>[];
    await t.pumpWidget(MaterialApp(
      home: PayoutScreen(
        month: DateTime(2026, 11),
        loader: (_) async => List.of(paid),
        counter: (_) async => 40,
        closedCheck: (_) async => true,
        lookup: (code, m) async {
          calls.add('lookup $code');
          return const PayTarget(id: 12, name: 'سەلام کەریم', title: 'ژینگەپارێز', closed: true, amount: 450000);
        },
        recorder: (w, m, scanned) async {
          calls.add('pay $w ${m.month} $scanned');
          paid.add(Payout(id: 1, workerId: w, name: 'سەلام کەریم', at: DateTime.now(), amount: 450000,
              scanned: scanned, mine: true, by: 'نەبەرد'));
          return 'ok';
        },
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('تشرینی دووەم 2026'), findsOneWidget);
    expect(find.textContaining('/ 40'), findsOneWidget);

    await t.tap(find.byKey(const Key('pay-manual')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('pay-manual-code')), '12');
    await t.tap(find.byKey(const Key('pay-manual-go')));
    await t.pumpAndSettle();
    expect(find.text('450,000 دینار'), findsOneWidget);
    expect(find.textContaining('سکان نەکرا'), findsOneWidget);

    await t.tap(find.byKey(const Key('pay-confirm')));
    await t.pumpAndSettle();
    expect(calls, ['lookup KW-12', 'pay 12 11 false']);
    expect(find.byKey(const Key('pay-row-12')), findsOneWidget);
    expect(find.text('بێ سکان (بە ژمارە)'), findsOneWidget);
    expect(find.byKey(const Key('pay-undo-12')), findsOneWidget, reason: 'own recent record can be undone');
  });

  testWidgets('already paid: no pay button, shows who and when', (t) async {
    await t.pumpWidget(MaterialApp(
      home: PayoutScreen(
        month: DateTime(2026, 11),
        loader: (_) async => const [],
        counter: (_) async => 0,
        closedCheck: (_) async => true,
        lookup: (code, m) async => PayTarget(
            id: 3, name: 'ئەحمەد', closed: false, paidAt: DateTime(2026, 12, 2, 9, 5), paidBy: 'ڕزگار'),
        recorder: (w, m, s) async => fail('must not record twice'),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.textContaining('هێشتا کەس'), findsOneWidget);
    await t.tap(find.byKey(const Key('pay-manual')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('pay-manual-code')), '3');
    await t.tap(find.byKey(const Key('pay-manual-go')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pay-already')), findsOneWidget);
    expect(find.textContaining('ڕزگار'), findsOneWidget);
    expect(find.byKey(const Key('pay-confirm')), findsNothing);
    expect(find.textContaining('دانەخراوە'), findsOneWidget);
  });

  testWidgets('month not closed yet: scanning is locked with an explanation', (t) async {
    await t.pumpWidget(MaterialApp(
      home: PayoutScreen(
        month: DateTime(2026, 11),
        loader: (_) async => const [],
        counter: (_) async => 0,
        closedCheck: (_) async => false,
        lookup: (c, m) async => fail('must not look up'),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('pay-locked')), findsOneWidget);
    expect(find.textContaining('دانەخراوە'), findsOneWidget);
    expect(find.byKey(const Key('pay-scan')), findsNothing);
    expect(find.byKey(const Key('pay-manual')), findsNothing);
  });

  testWidgets('month cannot go past the current month', (t) async {
    final now = DateTime.now();
    await t.pumpWidget(MaterialApp(
      home: PayoutScreen(
        month: DateTime(now.year, now.month),
        loader: (_) async => const [],
        counter: (_) async => 0,
        closedCheck: (_) async => false,
      ),
    ));
    await t.pumpAndSettle();
    final next = t.widget<IconButton>(find.byKey(const Key('pay-next')));
    expect(next.onPressed, isNull);
    await t.tap(find.byKey(const Key('pay-prev')));
    await t.pumpAndSettle();
    expect(find.text(payMonthName(DateTime(now.year, now.month - 1))), findsOneWidget);
  });
}
