// test/admin_alerts_page_test.dart — 🔔 ئاگادارییەکان: یەک دوگمە ← پەیج ← بەشەکە
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_alerts_page.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';

void main() {
  const alerts = AdminAlerts({'repairs': 2, 'gps_off': 1, 'silent': 1}, ['ناوبازاڕ — بەیانیان', 'کابیسە — ئێواران']);

  Future<List<String>> open(WidgetTester t, AdminAlerts a) async {
    t.view.physicalSize = const Size(412, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final opened = <String>[];
    await t.pumpWidget(MaterialApp(home: Scaffold(body: AdminAlertsTile(alerts: a, onOpen: opened.add))));
    return opened;
  }

  testWidgets('one tile: total and a short summary, field alerts first', (t) async {
    await open(t, alerts);
    expect(find.text('6'), findsOneWidget);
    expect(find.text('لۆکەیشن کوژاوە 1 • بێ شوێن 1 • لیستی نەنێردراو 2 • چاککردنەوەی ئۆتۆمبێل 2'), findsOneWidget);
    expect(find.text('ناوبازاڕ — بەیانیان'), findsNothing, reason: 'details only on the page');
  });

  testWidgets('the page groups alerts; a row opens its section', (t) async {
    final opened = await open(t, alerts);
    await t.tap(find.byKey(const ValueKey('admin-alerts')));
    await t.pumpAndSettle();
    expect(find.text('لە سەر کار'), findsOneWidget);
    expect(find.text('ئامادەبوون'), findsOneWidget);
    expect(find.text('ئۆتۆمبێل و مەخزەن'), findsOneWidget);
    expect(find.text('داواکاری و پەسەندکردن'), findsNothing, reason: 'empty groups are hidden');
    expect(find.text('ناوبازاڕ — بەیانیان'), findsOneWidget);
    expect(find.text('کابیسە — ئێواران'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('alert-repairs')));
    await t.pumpAndSettle();
    expect(opened, ['repairs']);
    expect(find.text('لە سەر کار'), findsNothing, reason: 'the page closes');
  });

  testWidgets('no alerts: nothing shown', (t) async {
    await open(t, const AdminAlerts({}, []));
    expect(find.byKey(const ValueKey('admin-alerts')), findsNothing);
  });
}
