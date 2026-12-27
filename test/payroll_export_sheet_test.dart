// test/payroll_export_sheet_test.dart
//
// 💰 پەنجەرەی پێش Excel ـی مووچە: پێشینەی داواکراو و پارەی زیادە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/payroll_export_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  ({int? advance})? result;
  var closed = false;

  Future<void> open(WidgetTester t, {int month = 12, Size size = const Size(400, 860)}) async {
    await t.binding.setSurfaceSize(size);
    addTearDown(() => t.binding.setSurfaceSize(null));
    result = null;
    closed = false;
    await t.pumpWidget(MaterialApp(
      key: UniqueKey(),
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () async {
              result = await PayrollExportSheet.show(c, month: DateTime(2024, month), total: 90000000, count: 250);
              closed = true;
            },
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
  }

  Future<void> export(WidgetTester t) async {
    await t.tap(find.byKey(const Key('payroll-export')));
    await t.pumpAndSettle();
  }

  final field = find.byKey(const Key('payroll-advance')), last = find.byKey(const Key('payroll-advance-last'));
  String typed(WidgetTester t) => t.widget<TextField>(field).controller!.text;

  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('shows the total; what is left follows the typed advance', (t) async {
    await open(t);
    expect(find.text('90,000,000 دینار'), findsOneWidget);
    expect(find.textContaining('پارەی زیادە'), findsNothing);
    expect(last, findsNothing);
    await t.enterText(field, '١٠٠٬٠٠٠٬٠٠٠');
    await t.pump();
    expect(find.text('پارەی زیادە: 10,000,000 دینار'), findsOneWidget);
    await t.enterText(field, '80000000');
    await t.pump();
    expect(find.text('پێشینەکە 10,000,000 دینار لە کۆی مووچە کەمترە'), findsOneWidget);
    await export(t);
    expect(result, (advance: 80000000));
  });

  testWidgets('left empty: the list is still made, without an advance', (t) async {
    await open(t);
    await export(t);
    expect(closed, isTrue);
    expect(result, (advance: null));
  });

  testWidgets('closing the window makes nothing', (t) async {
    await open(t);
    await t.tapAt(const Offset(200, 10));
    await t.pumpAndSettle();
    expect(closed, isTrue);
    expect(result, isNull);
  });

  testWidgets('the advance is remembered for its month, and only offered for another', (t) async {
    await open(t);
    await t.enterText(field, '100000000');
    await export(t);

    await open(t);
    expect(typed(t), '100000000');
    await t.enterText(field, '');
    await export(t);
    await open(t);
    expect(typed(t), '', reason: 'cleared on purpose');

    await open(t, month: 1);
    expect(typed(t), '', reason: 'last month\'s amount is never filled in by itself');
    await t.tap(last);
    await t.pump();
    expect(typed(t), '100000000');
    expect(last, findsNothing);
    await export(t);
    expect(result, (advance: 100000000));
  });

  testWidgets('fits a computer and a small phone', (t) async {
    await open(t, size: const Size(1400, 900));
    expect(t.takeException(), isNull);
    await open(t, size: const Size(320, 520));
    await t.enterText(field, '999999999999');
    await t.pump();
    expect(t.takeException(), isNull);
  });
}
