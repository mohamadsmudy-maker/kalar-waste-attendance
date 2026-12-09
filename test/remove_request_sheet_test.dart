import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/remove_request_sheet.dart';

Future<bool?> _open(WidgetTester t, RemoveSender send) async {
  bool? result;
  await t.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: TextButton(
            onPressed: () async => result = await showRemoveRequestSheet(c, workerName: 'ئازاد', send: send),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await t.tap(find.text('open'));
  await t.pumpAndSettle();
  return result;
}

FilledButton _btn(WidgetTester t) => t.widget<FilledButton>(find.byKey(const Key('remove-send')));

void main() {
  testWidgets('needs a reason; sends chip + note; closes with true', (t) async {
    String? sent;
    bool? result;
    await t.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (c) => Scaffold(
            body: TextButton(
              onPressed: () async => result = await showRemoveRequestSheet(
                c,
                workerName: 'ئازاد',
                send: (r) async {
                  sent = r;
                  return 'ok';
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(_btn(t).onPressed, isNull);
    await t.tap(find.text('وازی هێناوە'));
    await t.pump();
    expect(_btn(t).onPressed, isNotNull);
    await t.enterText(find.byType(TextField), 'لە ١ی مانگەوە');
    await t.tap(find.byKey(const Key('remove-send')));
    await t.pumpAndSettle();
    expect(sent, 'وازی هێناوە: لە ١ی مانگەوە');
    expect(result, true);
    expect(find.byKey(const Key('remove-send')), findsNothing);
  });

  testWidgets('"other" requires typed reason', (t) async {
    await _open(t, (_) async => 'ok');
    await t.tap(find.text('هی تر'));
    await t.pump();
    expect(_btn(t).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'کاری تری دۆزیوەتەوە');
    await t.pump();
    expect(_btn(t).onPressed, isNotNull);
  });

  testWidgets('server error stays open with inline message', (t) async {
    await _open(t, (_) async => 'forbidden');
    await t.tap(find.text('بەردەوام نایەت'));
    await t.pump();
    await t.tap(find.byKey(const Key('remove-send')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('remove-error')), findsOneWidget);
    expect(find.byKey(const Key('remove-send')), findsOneWidget);
  });

  testWidgets('cannot be dismissed while sending', (t) async {
    await _open(t, (_) => Future<String>.delayed(const Duration(seconds: 5), () => 'ok'));
    await t.tap(find.text('گواستراوەتەوە'));
    await t.pump();
    await t.tap(find.byKey(const Key('remove-send')));
    await t.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await t.tapAt(const Offset(10, 10)); // دەرەوەی پەنجەرەکە
    await t.pump();
    expect(find.byKey(const Key('remove-send')), findsOneWidget);
    await t.pumpAndSettle(const Duration(seconds: 6));
    expect(find.byKey(const Key('remove-send')), findsNothing);
  });
}
