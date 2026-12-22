// 🪟 چوارچێوەی هاوبەشی پەنجەرەکان: ویندۆز، مۆبایل، داخستن، و بینەری وێنە
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/app_window.dart';
import 'package:kalar_waste_attendance/widgets/identity_qr.dart';

final _png = base64Decode(
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==');

Future<void> _open(WidgetTester t, Size size, void Function(BuildContext) go) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(body: Builder(builder: (c) => TextButton(onPressed: () => go(c), child: const Text('go')))),
  ));
  await t.tap(find.text('go'));
  await t.pumpAndSettle();
}

void main() {
  for (final (name, size) in [('desktop', const Size(1400, 800)), ('phone', const Size(380, 700))]) {
    testWidgets('$name: long content scrolls, footer stays visible, close returns null', (t) async {
      Object? result = 'none';
      await _open(t, size, (c) async {
        result = await showAppWindow<String>(
          c,
          (ctx) => AppWindow(
            title: 'ناونیشان',
            icon: Icons.info_rounded,
            footer: appWindowButton(label: 'باشە', onPressed: () => Navigator.pop(ctx, 'ok')),
            children: [
              for (var i = 0; i < 40; i++)
                AppWindowAction(icon: Icons.star_rounded, title: 'کردار $i', onTap: () => Navigator.pop(ctx, '$i')),
            ],
          ),
        );
      });
      expect(t.takeException(), isNull);
      expect(t.getRect(find.text('باشە')).bottom, lessThan(size.height));
      expect(t.getSize(find.byType(AppWindow)).width, lessThanOrEqualTo(600));
      await t.tap(find.byTooltip('داخستن'));
      await t.pumpAndSettle();
      expect(result, isNull);
      expect(find.byType(AppWindow), findsNothing);
    });

    testWidgets('$name: worker QR window fits', (t) async {
      await _open(t, size, (c) => showIdentityQr(c, workerId: 7, name: 'ئازاد', sub: 'تیمی یەک'));
      expect(t.takeException(), isNull);
      expect(find.byType(QrImage), findsOneWidget);
      expect(find.text('KW-00007'), findsOneWidget);
    });

    testWidgets('$name: photo viewer has a close button', (t) async {
      await _open(t, size, (c) => showPhotoViewer(c, MemoryImage(_png), title: 'وەسڵ'));
      expect(t.takeException(), isNull);
      expect(find.text('وەسڵ'), findsOneWidget);
      await t.tap(find.byTooltip('داخستن'));
      await t.pumpAndSettle();
      expect(find.text('وەسڵ'), findsNothing);
    });
  }

  testWidgets('a busy window cannot be closed', (t) async {
    await _open(t, const Size(1400, 800), (c) => showAppWindow<void>(c, (_) => const AppWindow(title: 'ناردن', busy: true)));
    await t.tap(find.byTooltip('داخستن'), warnIfMissed: false);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    expect(find.text('ناردن'), findsOneWidget);
  });

  testWidgets('supervisor contacts: phone number, and a note when there is none', (t) async {
    final old = TodayCard.supervisorsLoader;
    addTearDown(() => TodayCard.supervisorsLoader = old);
    TodayCard.supervisorsLoader = () async => [('کاروان', '0770 000 0000')];
    await _open(t, const Size(380, 700), showSupervisorContacts);
    expect(find.text('0770 000 0000'), findsOneWidget);
    expect(find.text('پەیوەندی بکە'), findsOneWidget);
    await t.tap(find.byTooltip('داخستن'));
    await t.pumpAndSettle();
    TodayCard.supervisorsLoader = () async => [];
    await t.tap(find.text('go'));
    await t.pumpAndSettle();
    expect(find.textContaining('تۆمار نەکراوە'), findsOneWidget);
  });
}
