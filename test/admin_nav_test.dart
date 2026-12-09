// test/admin_nav_test.dart
//
// 📱 پانێڵی ئەدمین لە مۆبایل: «ئەمڕۆ» لاپەڕەیەکە (نەک پەنجەرە)، و هەر بەشێک دوگمەی گەڕانەوەی هەیە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  const teams = [AttTeam(key: 'bazar', name: 'ناوبازاڕ')];
  const shifts = [AttShift(key: 'morning', name: 'بەیانیان'), AttShift(key: 'evening', name: 'ئێواران')];

  Future<void> pump(WidgetTester t, {int tab = 0}) async {
    await t.binding.setSurfaceSize(const Size(412, 900));
    await t.pumpWidget(
      MaterialApp(
        home: AdminAttendanceScreen(preview: (teams, shifts), initialTab: tab),
      ),
    );
    await t.pump(const Duration(milliseconds: 500));
  }

  testWidgets('today page replaces the old "more" sheet and holds sign-out', (t) async {
    await pump(t);
    expect(find.text('زیاتر'), findsNothing);
    await t.tap(find.text('ئەمڕۆ'));
    for (var i = 0; i < 10; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('پێویستی بە کارە'), findsOneWidget);
    expect(find.text('هیچ شتێک چاوەڕوانت نییە'), findsOneWidget);
    expect(find.text('کورتەڕێ'), findsOneWidget);
    await t.scrollUntilVisible(find.text('چوونەدەرەوە'), 200, scrollable: find.byType(Scrollable).last);
    expect(find.text('چوونەدەرەوە'), findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('a section opened from home has a back button to home', (t) async {
    await pump(t, tab: 1);
    expect(find.byTooltip('گەڕانەوە'), findsOneWidget);
    await t.tap(find.byTooltip('گەڕانەوە'));
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('گەڕانەوە'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });

  testWidgets('system back from a section returns home instead of closing', (t) async {
    await pump(t, tab: 6);
    expect(find.byTooltip('گەڕانەوە'), findsOneWidget);
    await t.binding.handlePopRoute();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.byTooltip('گەڕانەوە'), findsNothing);
    expect(find.byType(AdminAttendanceScreen), findsOneWidget);
    await t.binding.setSurfaceSize(null);
  });
}
