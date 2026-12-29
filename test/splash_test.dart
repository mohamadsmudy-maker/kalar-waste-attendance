// test/splash_test.dart — سپلاشی سەرەتا
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/home_gate.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/splash_emblem.dart';
import 'package:kalar_waste_attendance/widgets/splash_pieces.g.dart';

const _about = 'سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار';

/// وێنەی پارچەکان بە ڕاستی دەخوێنرێتەوە، ئینجا جوڵەکە دەست پێدەکات
Future<void> _open(WidgetTester t, {bool intro = true, String status = 'پەیوەندی بە سێرڤەر...', bool still = false}) async {
  await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: MediaQuery(
          data: MediaQueryData.fromView(t.view).copyWith(disableAnimations: still, textScaler: t.platformDispatcher.textScaleFactor == 1 ? null : TextScaler.linear(t.platformDispatcher.textScaleFactor)),
          child: SplashView(status: status, intro: intro))));
  for (var i = 0; i < 40 && find.byType(SplashEmblem).evaluate().isEmpty; i++) {
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
    await t.pump();
  }
  expect(find.byType(SplashEmblem), findsOneWidget);
}

double _seen(WidgetTester t, String text) =>
    t.widget<FadeTransition>(find.ancestor(of: find.text(text), matching: find.byType(FadeTransition)).first).opacity.value;

void main() {
  test('every leaf and olive opens on its own, the same on both sides', () {
    for (final side in const ['L', 'R']) {
      final own = splashLeaves.keys.where((k) => k.startsWith('leaf$side')).toList();
      expect(own, hasLength(12), reason: '9 leaves and 3 olives on $side');
      expect(own.every(splashPieces.containsKey), isTrue);
    }
  });

  testWidgets('splash builds the emblem piece by piece, with the loading status from the start', (tester) async {
    await _open(tester);
    await tester.pump(const Duration(milliseconds: 600));
    expect(_seen(tester, _about), 0); // ناوی سیستەمەکە لە کۆتاییدا
    expect(find.text('پەیوەندی بە سێرڤەر...'), findsOneWidget);
    // هەموو قۆناغەکان بێ هەڵە دەکێشرێن
    for (var ms = 600; ms <= 3800; ms += 80) {
      await tester.pump(const Duration(milliseconds: 80));
      expect(tester.takeException(), isNull, reason: '$ms ms');
    }
    expect(_seen(tester, _about), 1);
    expect(find.bySemanticsLabel('ژینگەپارێزی کەلار'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('no building when the app is already open or animations are off', (tester) async {
    for (final (intro, still) in const [(false, false), (true, true)]) {
      await _open(tester, intro: intro, still: still);
      await tester.pump(const Duration(milliseconds: 20));
      expect(_seen(tester, _about), 1);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('fits a small window with large text', (tester) async {
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    tester.view.devicePixelRatio = 1;
    for (final (size, text) in const [(Size(360, 640), 1.8), (Size(920, 520), 1.8), (Size(1536, 793), 1.2)]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await _open(tester, intro: false);
      await tester.pump(const Duration(milliseconds: 20));
      expect(tester.takeException(), isNull);
      final status = tester.getRect(find.text('پەیوەندی بە سێرڤەر...'));
      expect(status.bottom, lessThanOrEqualTo(size.height));
      await tester.pumpWidget(const SizedBox());
    }
  });
}
