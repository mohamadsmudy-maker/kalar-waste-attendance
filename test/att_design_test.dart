import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/att_alert.dart';

void main() {
  Widget host(Widget Function(BuildContext) body) => MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Builder(builder: (c) => Center(child: TextButton(onPressed: () {}, child: Builder(builder: body))))),
  );

  testWidgets('toast: text, kinds and the action button', (t) async {
    var undone = 0;
    await t.pumpWidget(host((c) => const Text('x')));
    final ctx = t.element(find.text('x'));
    attSnack(ctx, 'پاشەکەوت کرا');
    await t.pumpAndSettle();
    expect(find.text('پاشەکەوت کرا'), findsOneWidget);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);

    attSnack(ctx, 'هەڵە ڕوویدا', ok: false);
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

    attSnack(ctx, 'گۆڕدرا', kind: AttToast.info, actionLabel: 'گەڕانەوە', onAction: () => undone++);
    await t.pumpAndSettle();
    expect(find.byIcon(Icons.info_outline_rounded), findsOneWidget);
    await t.tap(find.text('گەڕانەوە'));
    await t.pumpAndSettle();
    expect(undone, 1);
  });

  testWidgets('alert: danger title gets the delete icon and both buttons work', (t) async {
    String? got;
    await t.pumpWidget(MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () async => got = await attConfirm(c, title: 'سڕینەوەی ئۆتۆمبێل؟', message: 'ناگەڕێتەوە') ? 'yes' : 'no',
            child: const Text('open'),
          ),
        ),
      ),
    ));
    await t.tap(find.text('open'));
    await t.pumpAndSettle();
    expect(find.byType(AttAlert), findsOneWidget);
    expect(find.byIcon(Icons.delete_outline_rounded), findsOneWidget);
    expect(find.text('ناگەڕێتەوە'), findsOneWidget);
    await t.tap(find.text('سڕینەوە'));
    await t.pumpAndSettle();
    expect(got, 'yes');
  });
}
