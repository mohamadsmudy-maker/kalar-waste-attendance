// test/supervisor_announcements_test.dart
//
// 📢 چاودێر بۆ تیمەکانی خۆی دەنووسێت؛ سەرپەرشتیار لیستەکە بەپێی نووسەر و بەپێی هەر چاودێرێک پاڵاوتن دەکات.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/announcements_screen.dart';
import 'package:kalar_waste_attendance/services/announcement_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

Announcement _a(int id, String body, {String by = 'هاوڕێ', bool sup = false}) =>
    Announcement(id: id, body: body, by: by, bySupervisor: sup, at: DateTime(2026, 12, 26));

/// شریتی ئاگاداری هەمیشە دەجووڵێت، بۆیە pumpAndSettle هەرگیز تەواو نابێت
Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 8; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));
  tearDown(() {
    AnnouncementService.debugList = null;
    AnnouncementService.debugSave = null;
    AnnouncementService.debugReach = null;
  });

  Future<void> open(WidgetTester t, Widget page) async {
    t.view.physicalSize = const Size(420, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(MaterialApp(home: Directionality(textDirection: TextDirection.rtl, child: page)));
    await _settle(t);
  }

  test('who wrote it comes from the server', () {
    final a = Announcement.fromMap({'id': 1, 'body': 'x', 'by_role': 'supervisor', 'mine': true, 'created_by_name': 'ئارام'});
    expect((a.bySupervisor, a.mine, a.by), (true, true, 'ئارام'));
    expect(Announcement.fromMap({'id': 2, 'body': 'y'}).bySupervisor, isFalse);
  });

  testWidgets('admin: filter by admin / supervisor, and by each supervisor', (t) async {
    AnnouncementService.debugList = () async => [
          _a(1, 'مووچە ئامادەیە'),
          _a(2, 'سبەینێ زووتر', by: 'ئارام', sup: true),
          _a(3, 'دەمامک بهێنن', by: 'ئارام', sup: true),
          _a(4, 'کۆبوونەوەی تیم', by: 'دلێر', sup: true),
        ];
    await open(t, const AnnouncementsScreen(teams: [AttTeam(key: 'bazar', name: 'بازاڕ')]));
    Finder card(int id) => find.byKey(ValueKey('ann-card-$id'));
    for (final id in [1, 2, 3, 4]) {
      expect(card(id), findsOneWidget);
    }
    expect(find.text('چاودێر: ئارام'), findsNWidgets(2), reason: 'every card says who wrote it');

    await t.tap(find.byKey(const ValueKey('ann-by-admin')));
    await _settle(t);
    expect(card(1), findsOneWidget);
    expect(card(2), findsNothing);

    // پیتەکانی تاقیکردنەوە پانترن لە فۆنتی ڕاستەقینە: ڕیزەکە ڕابکێشە
    await t.ensureVisible(find.byKey(const ValueKey('ann-by-supervisor')));
    await t.tap(find.byKey(const ValueKey('ann-by-supervisor')));
    await _settle(t);
    expect(card(1), findsNothing);
    expect(find.byKey(const ValueKey('ann-writer-ئارام')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('ann-writer-ئارام')), matching: find.text('2')), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('ann-writer-دلێر')));
    await t.tap(find.byKey(const ValueKey('ann-writer-دلێر')));
    await _settle(t);
    expect(card(4), findsOneWidget);
    expect(card(2), findsNothing, reason: 'only that supervisor');
    await t.ensureVisible(find.byKey(const Key('ann-writer-all')));
    await t.tap(find.byKey(const Key('ann-writer-all')));
    await _settle(t);
    expect(card(2), findsOneWidget);
  });

  testWidgets('supervisor: only his teams, no "everyone", no people, no writer filter', (t) async {
    Announcement? sent;
    AnnouncementService.debugList = () async => [_a(9, 'هی خۆم', by: 'ئارام', sup: true)];
    AnnouncementService.debugReach = (teams, people) async => (12, 8);
    AnnouncementService.debugSave = (a, hours, push) async {
      sent = a;
      return ('ok', 8);
    };
    await open(t, const AnnouncementsScreen(teams: [AttTeam(key: 'bazar', name: 'بازاڕ')], supervisor: true));
    expect(find.text('ئاگاداری بۆ تیمەکەم'), findsOneWidget);
    expect(find.byKey(const ValueKey('ann-by-supervisor')), findsNothing);
    expect(find.byKey(const Key('ann-mode')), findsNothing, reason: 'automatic notices are the admin\'s');
    expect(find.text('چاودێر: ئارام'), findsNothing);

    await t.tap(find.byKey(const Key('ann-new')));
    await _settle(t);
    expect(find.byKey(const Key('ann-all')), findsNothing);
    expect(find.byKey(const Key('ann-people')), findsNothing);
    expect(find.byKey(const ValueKey('ann-list-absent')), findsNothing);
    expect(find.textContaining('سەرپەرشتیار ئاگادار دەکرێتەوە'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('ann-team-bazar')));
    await _settle(t);
    expect(find.textContaining('12 کەس'), findsOneWidget, reason: 'his only team stays chosen');
    await t.enterText(find.byKey(const Key('ann-text')), 'سبەینێ کاتژمێر 5 دەست پێ دەکەین');
    await t.pump();
    await t.ensureVisible(find.byKey(const Key('ann-save')));
    await t.tap(find.byKey(const Key('ann-save')));
    await _settle(t);
    expect(sent?.teams, ['bazar']);
    expect(sent?.people, isEmpty);
  });
}
