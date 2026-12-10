import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_profile_screen.dart';

void main() {
  Future<List<(String, String)>> pump(WidgetTester t, String result) async {
    final calls = <(String, String)>[];
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.of(c).push(
                MaterialPageRoute(
                  builder: (_) => ChangePasswordScreen(
                    change: (a, b) async {
                      calls.add((a, b));
                      return result;
                    },
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    return calls;
  }

  Future<void> fill(WidgetTester t, String cur, String next, String again) async {
    await t.enterText(find.byKey(const Key('pw-current')), cur);
    await t.enterText(find.byKey(const Key('pw-new')), next);
    await t.enterText(find.byKey(const Key('pw-again')), again);
    await t.tap(find.byKey(const Key('pw-save')));
    await t.pumpAndSettle();
  }

  testWidgets('validates locally before calling the server', (t) async {
    final calls = await pump(t, 'ok');
    await fill(t, 'old-pass', 'short', 'short');
    expect(t.widget<Text>(find.byKey(const Key('pw-error'))).data, contains('لانیکەم 8'));
    await fill(t, 'old-pass', 'new-pass-1', 'new-pass-2');
    expect(find.text('پاسۆردی نوێ و دووبارەکەی وەک یەک نین'), findsOneWidget);
    await fill(t, 'old-pass', 'old-pass', 'old-pass');
    expect(find.text('پاسۆردی نوێ دەبێت جیاواز بێت لە پاسۆردی ئێستا'), findsOneWidget);
    expect(calls, isEmpty);
  });

  testWidgets('wrong current password is reported', (t) async {
    final calls = await pump(t, 'wrong');
    await fill(t, 'bad', 'new-pass-1', 'new-pass-1');
    expect(calls, [('bad', 'new-pass-1')]);
    expect(find.text('پاسۆردی ئێستا هەڵەیە'), findsOneWidget);
    expect(find.byType(ChangePasswordScreen), findsOneWidget);
  });

  testWidgets('success closes the screen', (t) async {
    await pump(t, 'ok');
    await fill(t, 'old-pass', 'new-pass-1', 'new-pass-1');
    expect(find.byType(ChangePasswordScreen), findsNothing);
    expect(find.textContaining('پاسۆردەکەت گۆڕدرا'), findsOneWidget);
  });
}
