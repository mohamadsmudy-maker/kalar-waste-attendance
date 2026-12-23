// test/app_page_test.dart — 📄 لیستەکان وەک پەیج دەکرێنەوە، نەک پەنجەرەی بچووک
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/widgets/app_window.dart';

Future<BuildContext> _host(WidgetTester t) async {
  late BuildContext ctx;
  await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
    ctx = c;
    return const Scaffold();
  })));
  return ctx;
}

void main() {
  testWidgets('the same window content opens as a full page with a back button', (t) async {
    final ctx = await _host(t);
    final r = showAppPage<int>(
      ctx,
      (c) => AppWindow(
        title: 'زۆرترین ئامادەنەبوون',
        subtitle: '40 کەس',
        children: [for (var i = 0; i < 40; i++) ListTile(title: Text('کەسی $i'), onTap: () => Navigator.pop(c, i))],
      ),
    );
    await t.pumpAndSettle();
    expect(find.byType(AppBar), findsOneWidget);
    expect(find.text('40 کەس'), findsOneWidget);
    expect(find.byTooltip('داخستن'), findsNothing, reason: 'a page has a back button instead');
    expect(find.byType(BottomSheet), findsNothing);
    int? got;
    r.then((v) => got = v);
    await t.drag(find.byType(ListView), const Offset(0, -4000));
    await t.pumpAndSettle();
    await t.tap(find.text('کەسی 39'));
    await t.pumpAndSettle();
    expect(got, 39, reason: 'pages return a value like windows did');
  });

  testWidgets('a sheet frame keeps its real button but drops «close»', (t) async {
    final ctx = await _host(t);
    showAppPage<void>(
      ctx,
      (c) => AttSheetFrame(
        title: 'مێژوو',
        subtitle: 'x',
        accent: Colors.green,
        button: attSheetButton(label: 'داخستن', icon: Icons.close_rounded, color: Colors.grey, onPressed: () {}),
        children: const [Text('هەنگاوی یەکەم')],
      ),
    );
    await t.pumpAndSettle();
    expect(find.text('هەنگاوی یەکەم'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'داخستن'), findsNothing);
    await t.pageBack();
    await t.pumpAndSettle();

    showAppPage<void>(
      ctx,
      (c) => AttSheetFrame(
        title: 'شت',
        subtitle: 'x',
        accent: Colors.green,
        button: attSheetButton(label: 'پاشەکەوت', icon: Icons.save_rounded, color: Colors.green, onPressed: () {}),
        children: const [Text('ناوەڕۆک')],
      ),
    );
    await t.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'پاشەکەوت'), findsOneWidget, reason: 'real actions stay, at the bottom');
  });

  testWidgets('a normal window is still a window', (t) async {
    final ctx = await _host(t);
    showAppWindow<void>(ctx, (c) => const AppWindow(title: 'دڵنیای؟', children: [Text('ئەمە پرسیارە')]));
    await t.pumpAndSettle();
    expect(find.byTooltip('داخستن'), findsOneWidget);
    expect(find.byType(AppBar), findsNothing);
  });
}
