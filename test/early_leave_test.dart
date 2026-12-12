// test/early_leave_test.dart
//
// 🚪 جێهێشتنی کار پێش کات: کاتی ماوە، هۆکار بە کارت، و ناردنی هۆکار
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';

void main() {
  testWidgets('early leave sheet: time left, reason cards, returns the reason', (t) async {
    t.view.physicalSize = const Size(360, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    (String, String)? result;
    final now = DateTime.now();
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<(String, String)>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => EarlyLeaveSheet(
                    endsAt: now.add(const Duration(hours: 4, minutes: 46)),
                    startedAt: now.subtract(const Duration(hours: 3)),
                    askPassword: false,
                  ),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('early-leave-sheet')), findsOneWidget);
    expect(find.text('کار بەجێدێڵیت؟'), findsOneWidget);
    expect(find.text('کاتژمێر'), findsOneWidget);
    expect(find.textContaining('٪ تەواو بووە'), findsOneWidget);
    // بێ هۆکار ناڕوات
    await t.tap(find.byKey(const Key('early-leave')));
    await t.pump();
    expect(find.text('هۆکارەکە هەڵبژێرە'), findsOneWidget);
    await t.tap(find.byKey(const Key('early-reason-sick')));
    await t.pump();
    expect(find.text('هۆکارەکە هەڵبژێرە'), findsNothing);
    expect(find.text('بەڵێ، دەڕۆم • نەخۆشی'), findsOneWidget);
    await t.enterText(find.byType(TextField).first, 'سەرم دێشێت');
    await t.tap(find.byKey(const Key('early-leave')));
    await t.pumpAndSettle();
    expect(result, ('sick', 'سەرم دێشێت'));
    expect(t.takeException(), isNull);
  });
}
