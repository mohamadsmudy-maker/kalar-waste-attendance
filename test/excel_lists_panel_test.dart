// test/excel_lists_panel_test.dart
//
// 📥 «لیستەکان بە Excel» لە ڕێکخستن: هەموو لیستەکان لە یەک شوێن، بە دوایین نوێکردنەوەوە؛ تەنها بۆ ئەدمین.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/excel_lists_panel.dart';
import 'package:kalar_waste_attendance/screens/settings_screen.dart';

void main() {
  testWidgets('every list has download and update, and shows its last update', (t) async {
    t.view.physicalSize = const Size(500, 2000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: ExcelListsPanel(lastLoader: () async => {'vehicles': (DateTime(2026, 12, 26, 14, 5), 'ئەدمین')}),
        ),
      ),
    ));
    await t.pumpAndSettle();
    for (final l in excelLists) {
      expect(find.byKey(ValueKey('excel-download-${l.key}')), findsOneWidget);
      expect(find.byKey(ValueKey('excel-update-${l.key}')), findsOneWidget);
    }
    expect(t.widget<Text>(find.byKey(const ValueKey('excel-last-vehicles'))).data, 'دوایین نوێکردنەوە: 26/12/2026 14:05 — ئەدمین');
    expect(t.widget<Text>(find.byKey(const ValueKey('excel-last-staff'))).data, 'هێشتا بە Excel نوێ نەکراوەتەوە');
  });

  testWidgets('a supervisor does not see the lists section', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SettingsScreen(role: SettingsRole.supervisor)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('settings-nav-data')), findsOneWidget);
    expect(find.byKey(const Key('settings-nav-lists')), findsNothing);
    expect(find.byKey(const Key('settings-nav-staffNotices')), findsNothing, reason: 'staff notices are for the admin');
  });

  testWidgets('the admin finds the staff notices in settings', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: SettingsScreen(role: SettingsRole.admin)));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('settings-nav-staffNotices')), findsOneWidget);
    await t.tap(find.byKey(const Key('settings-nav-staffNotices')));
    await t.pump(const Duration(milliseconds: 300));
    expect(find.text('ئاگاداری بۆ کارمەندان'), findsWidgets);
    expect(t.takeException(), isNull);
  });
}
