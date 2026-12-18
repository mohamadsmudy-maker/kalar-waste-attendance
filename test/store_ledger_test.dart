import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/store_ledger.dart';

Map<String, dynamic> sample({num onHand = 488}) => {
      'status': 'ok',
      'from': '2026-12-01',
      'to': '2026-12-31',
      'items': [
        {'name': 'حاوێ', 'unit': 'دانە', 'opening': 0, 'received': 500, 'given': 1, 'to_lots': 11,
         'closing': 488, 'ledger_now': 488, 'on_hand': onHand, 'held': 11},
        {'name': 'هێلەک', 'unit': 'دانە', 'opening': 0, 'received': 200, 'returned': 9, 'given': 3, 'to_lots': 10,
         'lot_given': 1, 'closing': 196, 'ledger_now': 196, 'on_hand': 196},
      ],
      'rows': [
        {'at': '2026-12-17T10:00:00Z', 'k': 'in', 'item': 'حاوێ', 'unit': 'دانە', 'qty': 500, 'eff': 500, 'who': '', 'by': 'محمد'},
        {'at': '2026-12-17T12:26:00Z', 'k': 'lot', 'item': 'حاوێ', 'unit': 'دانە', 'qty': 11, 'eff': -11, 'who': 'دلێر'},
        {'at': '2026-12-17T12:30:00Z', 'k': 'lot_out', 'item': 'هێلەک', 'unit': 'دانە', 'qty': 1, 'eff': 0, 'who': 'یوسف'},
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('ledger: in − out = closing, matches stock', () {
    final l = StoreLedger.fromMap(sample());
    expect(l.period, 'کانوونی یەکەم 2026');
    expect(l.items.first.expected, 488);
    expect(l.allOk, isTrue);
    expect(l.rows.where((r) => r.isIn).length, 1);
    expect(l.rows.where((r) => r.isOut).length, 1);
    expect(l.rows.last.label, 'چاودێر دای بە کرێکار');
  });

  test('ledger: mismatch with stock is flagged', () {
    final l = StoreLedger.fromMap(sample(onHand: 480));
    expect(l.allOk, isFalse);
    expect(l.items.first.stockOk, isFalse);
  });

  test('ledger: all history label', () {
    final l = StoreLedger.fromMap({...sample(), 'from': null});
    expect(l.period, startsWith('هەموو مێژوو'));
  });

  test('ledger pdf builds', () async {
    final bytes = await StoreLedgerPdf.build(StoreLedger.fromMap(sample(onHand: 480)));
    expect(String.fromCharCodes(bytes.take(5)), '%PDF-');
    expect(bytes.length, greaterThan(2000));
  }, skip: false);
}
