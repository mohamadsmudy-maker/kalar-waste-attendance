import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_security.dart';
import 'package:kalar_waste_attendance/services/mfa_service.dart';

void main() {
  testWidgets('2FA code: wrong then right', (t) async {
    var done = false;
    Mfa.factor = () async => 'f1';
    Mfa.verify = (f, code) async => code == '123456';
    await t.pumpWidget(MaterialApp(home: MfaCodeScreen(onDone: () => done = true)));
    await t.enterText(find.byKey(const Key('mfa-code')), '111111');
    await t.pumpAndSettle();
    expect(find.textContaining('کۆدەکە هەڵەیە'), findsOneWidget);
    expect(done, isFalse);
    await t.enterText(find.byKey(const Key('mfa-code')), '123456');
    await t.pumpAndSettle();
    expect(done, isTrue);
  });

  testWidgets('2FA setup shows QR and turns on', (t) async {
    Mfa.factor = () async => null;
    Mfa.enroll = () async => const MfaSetup('f2', 'otpauth://totp/Kalar:admin?secret=ABC&issuer=Kalar', 'ABCDEF');
    Mfa.verify = (f, code) async => f == 'f2' && code == '654321';
    await t.pumpWidget(const MaterialApp(home: MfaSettingsScreen()));
    await t.pumpAndSettle();
    expect(find.text('2FA چالاک نییە'), findsOneWidget);
    await t.tap(find.byKey(const Key('mfa-start')));
    await t.pumpAndSettle();
    expect(find.text('ABCDEF'), findsOneWidget);
    await t.enterText(find.byKey(const Key('mfa-setup-code')), '654321');
    await t.pumpAndSettle();
    expect(find.text('2FA چالاکە'), findsOneWidget);
  });

  testWidgets('idle admin is signed out after the timeout, activity resets it', (t) async {
    var out = 0;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: IdleSignOut(
          timeout: const Duration(minutes: 3),
          onTimeout: () => out++,
          child: const SizedBox.expand(child: Text('admin')),
        ),
      ),
    ));
    await t.pump(const Duration(minutes: 2, seconds: 30));
    expect(find.textContaining('دوای یەک خولەک'), findsOneWidget);
    await t.tap(find.text('admin'));
    await t.pump();
    await t.pump(const Duration(minutes: 2));
    expect(out, 0);
    await t.pump(const Duration(minutes: 2));
    expect(out, 1);
  });
}
