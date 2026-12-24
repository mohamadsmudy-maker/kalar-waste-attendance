// test/app_test.dart
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/main.dart';
import 'package:kalar_waste_attendance/screens/login_screen.dart';
import 'package:kalar_waste_attendance/services/auth_service.dart';
import 'package:kalar_waste_attendance/theme.dart';

void main() {
  testWidgets('without Supabase keys the app explains what is missing', (tester) async {
    await tester.pumpWidget(const WasteAttendanceApp(configured: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });

  test('login QR format', () {
    expect(AuthService.isLoginQr('KWA1:${'aB3_-' * 6}Zz'), isTrue);
    expect(AuthService.isLoginQr(' KWA1:${'aB3_-' * 6}Zz\n'), isTrue);
    expect(AuthService.isLoginQr('KWA1:${'aB3_-' * 6}Z'), isFalse);
    expect(AuthService.isLoginQr('https://example.com'), isFalse);
  });

  testWidgets('phones get a QR login button; sign-up and desktop do not', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('چوونەژوورەوە بە QR ی کارتەکەت'), findsOneWidget);
    await tester.tap(find.text('ئەکاونتم نییە — دروستکردنی ئەکاونت'));
    await tester.pumpAndSettle();
    expect(find.text('چوونەژوورەوە بە QR ی کارتەکەت'), findsNothing);

    debugDefaultTargetPlatformOverride = TargetPlatform.windows;
    await tester.pumpWidget(const MaterialApp(home: LoginScreen(key: ValueKey('w'))));
    expect(find.text('چوونەژوورەوە بە QR ی کارتەکەت'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('desktop login: a big logo with the name under it, also in a small window', (tester) async {
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    // پەنجەرەی بچووک: نووسینەکان هەرگیز لە ٪٦٢ی بەرزی زیاتر ناگرن، بۆیە لۆگۆکە لە ١٥٠ کەمتر نابێت
    for (final (size, text, least) in const [(Size(1536, 793), 1.0, 480.0), (Size(920, 520), 1.0, 150.0), (Size(920, 520), 1.8, 150.0)]) {
      tester.view.physicalSize = size;
      tester.platformDispatcher.textScaleFactorTestValue = text;
      await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: const LoginScreen()));
      await tester.pump();
      final logo = tester.getRect(find.byType(AppLogo));
      final name = tester.getRect(find.text('ژینگەپارێزی کەلار'));
      expect(logo.height, greaterThan(least));
      expect(name.top, greaterThanOrEqualTo(logo.bottom));
      expect((name.center.dx - logo.center.dx).abs(), lessThan(1));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('login screen switches to sign-up and validates the phone', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('چوونەژوورەوە'), findsWidgets);
    await tester.tap(find.text('ئەکاونتم نییە — دروستکردنی ئەکاونت'));
    await tester.pumpAndSettle();
    expect(find.text('ناوی تەواو'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'ژمارەی مۆبایل'), '123');
    await tester.tap(find.text('دروستکردنی ئەکاونت'));
    await tester.pump();
    expect(find.textContaining('ژمارەی مۆبایل دروست نییە'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
