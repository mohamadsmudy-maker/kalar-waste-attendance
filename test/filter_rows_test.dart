// test/filter_rows_test.dart — فلتەرەکانی لیستی چاودێر: ئەگەر جێ نەبوو دەچنە دێڕی دووەم، بێ بۆشایی زیادە
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';

void main() {
  final roster = [for (var i = 1; i <= 30; i++) AttRosterEntry(workerId: i, name: 'کرێکار $i', present: i == 3 ? false : null)];

  Future<void> open(WidgetTester t, Size size, {double scale = 1}) async {
    t.view.physicalSize = size;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(
      builder: (c, w) => MediaQuery(data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)), child: w!),
      home: AttendanceScreen(
        testData: (const [AttTeam(key: 'street', name: 'سەر جادە')], const [AttShift(key: 'morning', name: 'بەیانیان')], roster),
        testStatus: AttStatus(date: DateTime(2026, 12, 23), now: '06:30', deadline: '07:00'),
      ),
    ));
    await t.pump();
  }

  for (final (size, scale) in [(const Size(320, 640), 1.0), (const Size(430, 932), 1.6), (const Size(360, 800), 2.0)]) {
    testWidgets('every filter is visible and touchable (${size.width.toInt()}, text ×$scale)', (t) async {
      FeatureService.current.value = const Features({'self_attendance': true});
      addTearDown(() => FeatureService.current.value = const Features());
      await open(t, size, scale: scale);
      // شریتەکە کاتی سکرۆڵ بۆ خوارەوە دەشاردرێتەوە، بە کەمێک سکرۆڵ بۆ سەرەوە دەگەڕێتەوە
      for (var i = 0; i < 4; i++) {
        await t.dragFrom(t.getRect(find.byType(CustomScrollView)).bottomCenter - const Offset(0, 40), const Offset(0, -500));
        await t.pumpAndSettle();
      }
      expect(find.byType(TextField).hitTestable(), findsNothing, reason: 'hidden while reading names');
      await t.drag(find.byType(CustomScrollView), const Offset(0, 60));
      await t.pumpAndSettle();
      // 📱 یەک دێڕ: هەموویان لە هەمان بەرزیدان، و هەر یەکێک بە لادانی شریتەکە دەگاتە بەردەست
      final tops = {for (final l in ['هەمووان', 'هاتوون', 'نەهاتوون']) t.getRect(find.textContaining(l).first).center.dy.round()};
      expect(tops.length, 1, reason: 'one row of filters');
      for (final label in ['هەمووان', 'هاتوون', 'نەهاتوون']) {
        final f = find.textContaining(label).first;
        await t.ensureVisible(f);
        await t.pumpAndSettle();
        final r = t.getRect(f);
        expect(r.left >= 0 && r.right <= size.width, isTrue, reason: '$label is cut at the edge');
        expect(f.hitTestable(), findsOneWidget);
      }
      // بەرزی شریتەکە بە ناوەڕۆکەکەیەتی: هیچ شتێک لە خوارەوە دەرناچێت
      final errors = <String>[];
      for (var e = t.takeException(); e != null; e = t.takeException()) {
        errors.add('$e');
      }
      expect(errors.where((e) => e.contains('on the bottom')), isEmpty);
    });
  }

  testWidgets('short phone: the status is one line, so names come sooner', (t) async {
    await open(t, const Size(320, 640));
    expect(find.byKey(const Key('status-line')), findsOneWidget);
    expect(find.textContaining('کۆتا کات'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, const Size(430, 932));
    expect(find.byKey(const Key('status-line')), findsNothing, reason: 'tall phones keep the full card');
  });
}
