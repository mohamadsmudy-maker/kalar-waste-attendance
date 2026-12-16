import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/widgets/app_sheet.dart';

Widget _app() => MaterialApp(
      home: Builder(
        builder: (c) => Scaffold(
          body: Center(
            child: FilledButton(
              key: const Key('go'),
              onPressed: () => showAppSheet<void>(
                context: c,
                builder: (ctx) => Text(AppSheetScope.isDialog(ctx) ? 'dialog' : 'sheet'),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('wide screen opens a centered window', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app());
    await t.tap(find.byKey(const Key('go')));
    await t.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.text('dialog'), findsOneWidget);
  });

  testWidgets('phone opens a bottom sheet', (t) async {
    await t.binding.setSurfaceSize(const Size(400, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(_app());
    await t.tap(find.byKey(const Key('go')));
    await t.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('sheet'), findsOneWidget);
  });

  testWidgets('WideBody centers content on wide screens only', (t) async {
    await t.binding.setSurfaceSize(const Size(1400, 900));
    addTearDown(() => t.binding.setSurfaceSize(null));
    await t.pumpWidget(const MaterialApp(home: WideBody(child: SizedBox.expand(key: Key('c')))));
    expect(t.getSize(find.byKey(const Key('c'))).width, 980);
    await t.binding.setSurfaceSize(const Size(400, 900));
    await t.pump();
    expect(t.getSize(find.byKey(const Key('c'))).width, 400);
  });
}
