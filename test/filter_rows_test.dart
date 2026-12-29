// test/filter_rows_test.dart — فلتەرەکانی لیستی چاودێر: ئەگەر جێ نەبوو دەچنە دێڕی دووەم، بێ بۆشایی زیادە
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
      // فلتەرەکان کاتی سکرۆڵ بۆ خوارەوە دەشاردرێنەوە، بە کەمێک سکرۆڵ بۆ سەرەوە دەگەڕێنەوە
      for (var i = 0; i < 4; i++) {
        await t.dragFrom(t.getRect(find.byType(CustomScrollView)).bottomCenter - const Offset(0, 40), const Offset(0, -500));
        await t.pumpAndSettle();
      }
      expect(find.textContaining('هەمووان').hitTestable(), findsNothing, reason: 'hidden while reading names');
      expect(find.byType(TextField).hitTestable(), findsOneWidget, reason: 'the search never leaves the top');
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

  /// سکرۆڵ بۆ ناوەڕاستی لیستەکە
  Future<void> toMiddle(WidgetTester t) async {
    for (var i = 0; i < 3; i++) {
      await t.dragFrom(t.getRect(find.byType(CustomScrollView)).bottomCenter - const Offset(0, 40), const Offset(0, -300));
      await t.pumpAndSettle();
    }
  }

  group('the search is fixed above the list', () {
    final search = find.byKey(const Key('roster-search'));

    testWidgets('it does not move while scrolling', (t) async {
      await open(t, const Size(360, 733));
      final before = t.getRect(search);
      await toMiddle(t);
      expect(find.text('کرێکار 1').hitTestable(), findsNothing);
      expect(t.getRect(search), before);
      expect(search.hitTestable(), findsOneWidget);
    });

    testWidgets('from the middle: results start at the first one, and clearing returns to the same name', (t) async {
      await open(t, const Size(360, 733));
      await toMiddle(t);
      final name = find.text('کرێکار 15');
      final place = t.getRect(name);
      await t.enterText(search, 'کرێکار');
      await t.pumpAndSettle();
      // کارتەکانی سەرەوە لە ڕێگەی ئەنجامەکاندا نین
      expect(t.getRect(find.text('کرێکار 1')).top - t.getRect(search).bottom, lessThan(100));
      expect(find.textContaining('کۆتا کات').hitTestable(), findsNothing);
      await t.tap(find.byTooltip('داخستن'));
      await t.pumpAndSettle();
      expect(t.getRect(name), place);
      expect(t.takeException(), isNull);
    });

    testWidgets('marking a result clears the search and keeps the place', (t) async {
      await open(t, const Size(360, 733));
      await toMiddle(t);
      final place = t.getRect(find.text('کرێکار 15'));
      await t.enterText(search, 'کرێکار 27');
      await t.pumpAndSettle();
      await t.tap(find.text('کرێکار 27').last);
      await t.pumpAndSettle();
      expect(find.textContaining('2 ئامادەنەبوون لە 30'), findsOneWidget, reason: 'number 3 was already absent');
      expect(t.widget<TextField>(search).controller!.text, isEmpty);
      expect(t.getRect(find.text('کرێکار 15')), place);
      expect(t.takeException(), isNull);
    });

    testWidgets('a failed refresh is shown even while searching', (t) async {
      SharedPreferences.setMockInitialValues({});
      await open(t, const Size(360, 733));
      await t.enterText(search, 'کرێکار 27');
      await t.pumpAndSettle();
      await t.tap(find.byTooltip('نوێکردنەوە')); // لە تاقیکردنەوەدا سێرڤەر نییە
      await t.pumpAndSettle();
      expect(find.text('نەتوانرا لیستەکە بار بکرێت'), findsOneWidget);
    });

    testWidgets('a name that is not in the list says so', (t) async {
      await open(t, const Size(360, 733));
      await t.enterText(search, 'هیچ کەس');
      await t.pumpAndSettle();
      expect(find.text('هیچ ناوێک بەم شێوەیە نییە').hitTestable(), findsOneWidget);
    });
  });

  testWidgets('names are large but the rows stay short, so many fit on one screen', (t) async {
    await open(t, const Size(360, 733));
    await toMiddle(t);
    final a = find.text('کرێکار 14'), b = find.text('کرێکار 15');
    expect(t.widget<Text>(a).style!.fontSize, greaterThanOrEqualTo(18));
    expect(t.getRect(b).top - t.getRect(a).top, lessThanOrEqualTo(46));
  });

  testWidgets('short phone: the status is one line, so names come sooner', (t) async {
    await open(t, const Size(320, 640));
    expect(find.byKey(const Key('status-line')), findsOneWidget);
    expect(find.textContaining('کۆتا کات'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, const Size(430, 932));
    expect(find.byKey(const Key('status-line')), findsNothing, reason: 'tall phones keep the full card');
  });
}
