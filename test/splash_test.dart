// test/splash_test.dart — سپلاشی سەرەتا
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/home_gate.dart';
import 'package:kalar_waste_attendance/theme.dart';

void main() {
  testWidgets('splash shows the emblem (with the name) and the loading status', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: SplashView(status: 'پەیوەندی بە سێرڤەر...')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 2600));
    expect(find.byType(AppEmblem), findsOneWidget); // ناوەکە لە ناو نیشانە زێڕینەکەدایە
    expect(find.text('سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار'), findsOneWidget);
    expect(find.text('پەیوەندی بە سێرڤەر...'), findsOneWidget);
    await tester.pumpWidget(const MaterialApp(home: SplashView(status: 'ئامادەیە')));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ئامادەیە'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
