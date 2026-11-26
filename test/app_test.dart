// test/app_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/main.dart';
import 'package:kalar_waste_attendance/screens/login_screen.dart';

void main() {
  testWidgets('without Supabase keys the app explains what is missing', (tester) async {
    await tester.pumpWidget(const WasteAttendanceApp(configured: false));
    await tester.pumpAndSettle();
    expect(find.textContaining('SUPABASE_URL'), findsOneWidget);
  });

  testWidgets('login screen switches to sign-up and validates the phone', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: LoginScreen()));
    expect(find.text('چوونەژوورەوە'), findsOneWidget);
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
