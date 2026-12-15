// test/help_screen_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/help_screen.dart';

void main() {
  testWidgets('help shows role topics, switches role and searches', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    await t.pumpWidget(const MaterialApp(home: HelpScreen()));
    expect(find.text('دەستپێکردنی ڕۆژی کار'), findsOneWidget);
    await t.tap(find.byKey(const Key('help-role-supervisor')));
    await t.pumpAndSettle();
    expect(find.text('ناردنی لیستی ئامادەبوون'), findsOneWidget);
    await t.tap(find.text('ناردنی لیستی ئامادەبوون'));
    await t.pumpAndSettle();
    expect(find.textContaining('دوگمەی سەوزی «ناردن»'), findsOneWidget);
    await t.enterText(find.byKey(const Key('help-search')), 'QR');
    await t.pumpAndSettle();
    expect(find.text('ناردنی لیستی ئامادەبوون'), findsNothing);
    expect(find.text('کەرەستەی لای من (دابەشکردن)'), findsOneWidget);
    await t.enterText(find.byKey(const Key('help-search')), 'xyzxyz');
    await t.pumpAndSettle();
    expect(find.text('هیچ شتێک نەدۆزرایەوە'), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });

  test('every role has topics', () {
    for (final r in HelpRole.values) {
      expect(helpTopics[r], isNotEmpty, reason: r.name);
    }
  });
}
