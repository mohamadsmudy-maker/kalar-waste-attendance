// test/settings_pages_test.dart
//
// پەڕەکانی «ڕێکخستنی کار» (کاتی کار، تیم و شەفت): ناوەڕۆک دەبینرێت و
// دوگمەی پاشەکەوت تەنها خوارەوە دەگرێت، نەک هەموو شاشەکە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

void main() {
  const teams = [AttTeam(key: 'bazar', name: 'ناوبازاڕ')];
  const shifts = [AttShift(key: 'morning', name: 'بەیانیان'), AttShift(key: 'evening', name: 'ئێواران')];

  for (final k in ['hours', 'teams']) {
    testWidgets('settings page "$k" shows its content above a short save bar', (t) async {
      await t.binding.setSurfaceSize(const Size(412, 900));
      await t.pumpWidget(MaterialApp(home: AdminAttendanceScreen(preview: (teams, shifts), initialTab: 9)));
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.byKey(Key('settings-tile-$k')));
      for (var i = 0; i < 10; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      final page = find.byKey(Key('settings-page-$k'));
      expect(page, findsOneWidget);
      final list = find.descendant(of: page, matching: find.byType(ListView));
      expect(t.getSize(list).height, greaterThan(500));
      expect(t.getSize(find.byKey(const Key('settings-save'))).height, lessThan(80));
      if (k == 'teams') expect(find.descendant(of: page, matching: find.byType(TextField)), findsWidgets);
      await t.binding.setSurfaceSize(null);
    });
  }
}
