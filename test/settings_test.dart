import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/main.dart';
import 'package:kalar_waste_attendance/screens/settings_screen.dart';
import 'package:kalar_waste_attendance/services/app_settings.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'accessibility_test.dart' show loadFonts;

Widget _app(SettingsRole role) => ListenableBuilder(
      listenable: AppSettings.look,
      builder: (_, _) => MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(textDirection: TextDirection.rtl, child: SettingsScreen(role: role)),
      ),
    );

void main() {
  setUpAll(loadFonts);
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppSettings.load();
  });

  testWidgets('font and size change the whole theme and are saved', (t) async {
    t.view.physicalSize = const Size(1080, 2400);
    t.view.devicePixelRatio = 2.5;
    addTearDown(t.view.reset);
    await t.pumpWidget(_app(SettingsRole.worker));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('settings-preview')), findsOneWidget);

    await t.tap(find.byKey(const Key('font-rabar')));
    await t.pumpAndSettle();
    expect(AppSettings.font.value, AppFont.rabar);
    // پێشەوە تەنها فۆنتی ژمارە و لاتینە؛ پیتە کوردییەکان لە فۆنتی هەڵبژێردراوەوە دێن (یەک جار)
    final body = AppTheme.light().textTheme.bodyMedium!;
    expect(body.fontFamily, AppTheme.latin);
    expect(body.fontFamilyFallback!.first, 'Rabar');
    expect(AppTheme.fallback.where((f) => f == 'Rabar'), hasLength(1));

    await t.scrollUntilVisible(find.byKey(const Key('size-large')), 200);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('size-large')));
    await t.pumpAndSettle();
    expect(AppSettings.textSize.value, AppTextSize.large);

    final p = await SharedPreferences.getInstance();
    expect(p.getString('settings.font'), 'rabar');
    expect(p.getString('settings.text_size'), 'large');

    // بنەڕەت
    await t.scrollUntilVisible(find.byKey(const Key('settings-reset')), 300);
    await t.tap(find.byKey(const Key('settings-reset')));
    await t.pumpAndSettle();
    expect(AppSettings.font.value, AppFont.goran);
    expect(AppSettings.textSize.value, AppTextSize.normal);
    expect(t.takeException(), isNull);
  });

  testWidgets('worker / supervisor notification switches', (t) async {
    await t.pumpWidget(_app(SettingsRole.supervisor));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('notify-admin-all')), findsNothing);
    await t.scrollUntilVisible(find.byKey(const Key('notify-worker')), 200);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notify-worker')));
    await t.pumpAndSettle();
    expect(AppSettings.workerNotices.value, isFalse);
    await t.scrollUntilVisible(find.byKey(const Key('notify-supervisor')), -200);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notify-supervisor')));
    await t.pumpAndSettle();
    expect(AppSettings.supervisorReminders.value, isFalse);
  });

  testWidgets('admin: per-group alerts and all-off', (t) async {
    await t.pumpWidget(_app(SettingsRole.admin));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('notify-worker')), findsNothing);
    await t.scrollUntilVisible(find.byKey(const Key('notify-admin-all')), 200);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('notify-admin-all')));
    await t.pumpAndSettle();
    final p = await SharedPreferences.getInstance();
    expect(p.getStringList('admin.alerts.off'), isNotEmpty);
  });

  for (final w in [360.0, 1400.0]) {
    for (final s in AppTextSize.values) {
      testWidgets('no overflow at width $w, size ${s.name}', (t) async {
        t.view.physicalSize = Size(w, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.reset);
        await AppSettings.setTextSize(s);
        await t.pumpWidget(MediaQuery(
          data: MediaQueryData(size: Size(w, 900), textScaler: TextScaler.linear(s.factor)),
          child: _app(SettingsRole.admin),
        ));
        await t.pumpAndSettle();
      });
    }
  }

  testWidgets('dark mode: whole app switches live and back', (t) async {
    await t.pumpWidget(const WasteAttendanceApp(configured: false));
    await t.pumpAndSettle();
    expect(Theme.of(t.element(find.byType(Scaffold))).brightness, Brightness.light);
    await AppSettings.setThemeMode(AppThemeMode.dark);
    await t.pumpAndSettle();
    expect(AppColors.dark, isTrue);
    expect(Theme.of(t.element(find.byType(Scaffold))).brightness, Brightness.dark);
    expect(Theme.of(t.element(find.byType(Scaffold))).scaffoldBackgroundColor, AppColors.paper);
    // وەک مۆبایلەکە
    AppSettings.platformDark.value = false;
    await AppSettings.setThemeMode(AppThemeMode.system);
    await t.pumpAndSettle();
    expect(AppColors.dark, isFalse);
    AppSettings.platformDark.value = true;
    await t.pumpAndSettle();
    expect(AppColors.dark, isTrue);
    await AppSettings.setThemeMode(AppThemeMode.light);
    await t.pumpAndSettle();
    expect(AppColors.dark, isFalse);
    expect((await SharedPreferences.getInstance()).getString('settings.theme'), 'light');
  });

  testWidgets('settings screen in dark mode has no errors', (t) async {
    AppColors.dark = true;
    addTearDown(() => AppColors.dark = false);
    await t.pumpWidget(_app(SettingsRole.admin));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('theme-dark')));
    await t.pumpAndSettle();
    expect(AppSettings.themeMode.value, AppThemeMode.dark);
  });
}
