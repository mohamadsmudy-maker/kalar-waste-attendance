// test/large_text_test.dart
//
// 🔠 نووسینی گەورە و دۆخی تاریک: دوگمەکان نابڕدرێن و ڕەنگەکان دەخوێنرێنەوە
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/min_box.dart';

double _ratio(Color a, Color b) {
  final x = a.computeLuminance() + .05, y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  tearDown(() => AppColors.dark = false);

  testWidgets('MinBox keeps the height and grows with large text', (t) async {
    Future<double> height(double scale) async {
      await t.pumpWidget(MaterialApp(
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: Center(
            child: MinBox(
              height: 54,
              width: 480,
              child: FilledButton(onPressed: () {}, child: const Text('ناردن بۆ سەرپەرشتیار ئێستا', style: TextStyle(fontSize: 18))),
            ),
          ),
        ),
      ));
      return t.getSize(find.byType(FilledButton)).height;
    }

    expect(await height(1), 54);
    expect(await height(2.5), greaterThan(54));
  });

  test('status colours are readable in light and dark mode', () {
    for (final dark in [false, true]) {
      AppColors.dark = dark;
      for (final c in [attGreen, attRed, attBlue, attOrange, AppColors.warn]) {
        expect(_ratio(c, AppColors.surface), greaterThanOrEqualTo(4.5), reason: 'dark=$dark $c');
        expect(_ratio(AppColors.fill(c), Colors.white), greaterThanOrEqualTo(4.5), reason: 'fill dark=$dark $c');
      }
    }
  });
}
