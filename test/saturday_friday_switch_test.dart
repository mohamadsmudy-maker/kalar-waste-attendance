// test/saturday_friday_switch_test.dart
//
// 📅 سویچی «شەممە هەینی دەبات»: لە «ژماردنی مووچە»دایە، و دەقەکانی لیست و پشووەکان بەپێی دەگۆڕێن.
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/control_tab.dart';
import 'package:kalar_waste_attendance/screens/admin/holidays_card.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/attendance_sheet_excel.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:shared_preferences/shared_preferences.dart';

const title = 'شەممە هەینی دەبات';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() => FeatureService.current.value = const Features());

  Future<void> openPay(WidgetTester t, Map<String, dynamic> features) async {
    t.view.physicalSize = const Size(1080, 20000);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    FeatureService.current.value = Features(features);
    await t.pumpWidget(MaterialApp(home: Scaffold(body: ControlTab(teams: () async => const <AttTeam>[], setTeamAuto: (_, _) async {}))));
    await t.pumpAndSettle();
    await t.ensureVisible(find.text('ژماردنی مووچە'));
    await t.tap(find.text('ژماردنی مووچە'));
    await t.pumpAndSettle();
  }

  Finder sw() => find.ancestor(of: find.text(title), matching: find.byType(SwitchListTile));

  test('on unless the admin turned it off', () {
    expect(const Features().saturdayTakesFriday, isTrue);
    expect(const Features({'pay_by_days': true}).saturdayTakesFriday, isTrue, reason: 'an older server does not send it');
    expect(const Features({'saturday_takes_friday': false}).saturdayTakesFriday, isFalse);
  });

  testWidgets('the switch sits with the pay rules and the formula follows it', (t) async {
    await openPay(t, const {});
    expect(t.widget<SwitchListTile>(sw()).value, isTrue);
    expect(find.textContaining('پارەی هەینی پێشووی نادرێت (جگە'), findsOneWidget);
    expect(find.textContaining('ئەگەر شەممە لەوێ بوو، هەینییەکەی پێشووشی'), findsOneWidget, reason: 'sent elsewhere on Saturday');
    expect(find.textContaining('28، 29، 30 یان 31 ڕۆژ بێت'), findsOneWidget, reason: 'a full month is a full salary');

    await t.tap(sw());
    await t.pumpAndSettle();
    expect(t.widget<SwitchListTile>(sw()).value, isFalse);
    expect(find.textContaining('پارەی هەینی پێشووی نادرێت (جگە'), findsNothing);
    expect(find.textContaining('تەنها شەممەکەی لێ دەبڕدرێت؛ هەینییەکەی بە پارەیە'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('turned off before: it opens turned off', (t) async {
    await openPay(t, const {'saturday_takes_friday': false});
    expect(t.widget<SwitchListTile>(sw()).value, isFalse);
  });

  test('the Excel note says what an absent Saturday does', () {
    String sheet() {
      final zip = ZipDecoder().decodeBytes(buildAttendanceSheetXlsx(
        month: DateTime(2026, 11),
        rows: const [MonthGridRow(workerId: 1, name: 'کرێکاری یەک', team: 'street', shift: 'morning', codes: 'PAP')],
        teamName: (_) => 'سەر جادە',
      ));
      return utf8.decode(zip.findFile('xl/worksheets/sheet1.xml')!.content as List<int>) +
          utf8.decode(zip.findFile('xl/sharedStrings.xml')?.content as List<int>? ?? []);
    }

    expect(sheet(), contains('ئەوەی نەهات ✗'));
    FeatureService.current.value = const Features({'saturday_takes_friday': false});
    expect(sheet(), allOf(contains('ئەوەی نەهات بەتاڵ'), isNot(contains('ئەوەی نەهات ✗'))));
  });

  testWidgets('the holidays page too', (t) async {
    Future<void> open() => t.pumpWidget(MaterialApp(
          home: Scaffold(body: SingleChildScrollView(child: HolidaysCard(key: UniqueKey(), loader: (_) async => const []))),
        ));
    await open();
    await t.pumpAndSettle();
    expect(find.textContaining('ئەوەی نەیەت، بە ئامادەنەبوون'), findsOneWidget);
    FeatureService.current.value = const Features({'saturday_takes_friday': false});
    await open();
    await t.pumpAndSettle();
    expect(find.textContaining('نەهاتنی شەممە دەست لە هەینی نادات'), findsOneWidget);
    expect(find.textContaining('ئەوەی نەیەت، بە ئامادەنەبوون'), findsNothing);
  });
}
