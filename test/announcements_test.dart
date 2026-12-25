// test/announcements_test.dart — 📢 شریتی ئاگاداری و پەڕەی نووسینی
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/announcements_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/auto_notices_view.dart';
import 'package:kalar_waste_attendance/services/announcement_service.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/worker_notices.dart';
import 'package:kalar_waste_attendance/theme.dart';
import 'package:kalar_waste_attendance/widgets/announcement_bar.dart';
import 'package:kalar_waste_attendance/widgets/push_off_hint.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _long = 'مووچەی مانگی کانوونی یەکەم ئامادەیە، تکایە سبەینێ کاتژمێر 9ی بەیانی بۆ وەرگرتنی وەرن بۆ بەڕێوەبەرایەتی';

Widget _app(Widget child, {bool still = false}) => MaterialApp(
      theme: AppTheme.light(),
      builder: (c, w) => MediaQuery(
          data: MediaQuery.of(c).copyWith(disableAnimations: still), child: Directionality(textDirection: TextDirection.rtl, child: w!)),
      home: Scaffold(body: Column(children: [child])),
    );

void _phone(WidgetTester t) {
  SharedPreferences.setMockInitialValues({});
  t.view.physicalSize = const Size(412, 1500);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  addTearDown(() {
    AnnouncementService.debugMine = null;
    AnnouncementService.debugList = null;
    AnnouncementService.debugSave = null;
    AnnouncementService.debugReach = null;
    AnnouncementService.debugStaff = null;
    AnnouncementService.debugAuto = null;
    AnnouncementService.debugSetAuto = null;
  });
}

void main() {
  test('server row, time left and end', () {
    final now = DateTime.now();
    final a = Announcement.fromMap({
      'id': 4, 'body': 'x', 'kind': 'urgent', 'teams': ['market'], 'active': true,
      'ends_at': now.add(const Duration(hours: 71, minutes: 30)).toUtc().toIso8601String(),
    });
    expect(a.kind, AnnounceKind.urgent);
    expect(a.teams, ['market']);
    expect(a.live, isTrue);
    expect(a.remaining, '3 ڕۆژ ماوە');
    expect(Announcement(id: 1, body: 'x', endsAt: now.subtract(const Duration(minutes: 1))).live, isFalse);
    expect(const Announcement(id: 1, body: 'x').remaining, 'بێ کۆتایی');
    expect(const Announcement(id: 1, body: 'x', active: false).live, isFalse);
  });

  test('the salary template names the right month', () {
    String pay(DateTime d) => announcementTemplates(d).first.$3;
    expect(pay(DateTime(2026, 12, 25)), contains('کانوونی یەکەم'));
    expect(pay(DateTime(2027, 1, 3)), contains('کانوونی یەکەم'));
    expect(pay(DateTime(2027, 2, 10)), contains('کانوونی دووەم'));
    expect(pay(DateTime(2027, 3, 26)), contains('ئازار'));
  });

  testWidgets('nothing to say: no space is used', (tester) async {
    _phone(tester);
    AnnouncementService.debugMine = () async => [const Announcement(id: 1, body: 'کوژاوە', active: false)];
    await tester.pumpWidget(_app(const AnnouncementBar()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(tester.getSize(find.byType(AnnouncementBar)).height, 0);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('a long text travels to its end, then the next one comes; tapping shows all in full', (tester) async {
    _phone(tester);
    AnnouncementService.debugMine = () async => const [
          Announcement(id: 1, body: _long),
          Announcement(id: 2, body: 'سبەینێ پشووە', kind: AnnounceKind.urgent),
        ];
    await tester.pumpWidget(_app(const AnnouncementBar()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('ئاگاداری'), findsOneWidget);
    expect(tester.widget<Material>(find.ancestor(of: find.byKey(const Key('announcement-bar')), matching: find.byType(Material)).first).color,
        AnnounceKind.info.color);
    expect(find.text('1/2'), findsOneWidget);
    final bar = tester.getRect(find.byKey(const Key('announcement-bar')));
    // سەرەتا: سەری دەقەکە (لای ڕاست) دیارە؛ کۆتایی: کۆتاییەکەی (لای چەپ) دەردەکەوێت
    expect(tester.getRect(find.text(_long)).right, lessThan(bar.right));
    expect(tester.getRect(find.text(_long)).left, lessThan(bar.left));
    var end = -9999.0;
    for (var i = 0; i < 600 && find.text(_long).evaluate().isNotEmpty; i++) {
      end = tester.getRect(find.text(_long)).left;
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(end, closeTo(bar.left + 14, 2));
    expect(tester.widget<Material>(find.ancestor(of: find.byKey(const Key('announcement-bar')), matching: find.byType(Material)).first).color,
        AnnounceKind.urgent.color, reason: 'red and white');
    expect(find.text('2/2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('announcement-bar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.byKey(const ValueKey('ann-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('ann-2')), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('an automatic notice leaves the bar once it was read; written ones stay', (tester) async {
    _phone(tester);
    AnnouncementService.debugMine = () async => const [
          Announcement(id: -5, body: 'وەک ئامادەنەبوو تۆمار کرایت', kind: AnnounceKind.urgent, auto: 'absent', personal: true),
          Announcement(id: 2, body: 'سبەینێ پشووە'),
        ];
    Future<void> open(Key k) async {
      await tester.pumpWidget(_app(AnnouncementBar(key: k)));
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 300));
    }

    await open(const Key('a'));
    expect(find.text('1/2'), findsOneWidget);
    await tester.tap(find.byKey(const Key('announcement-bar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('تەنها بۆ تۆ'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('سبەینێ پشووە'), findsOneWidget);
    expect(find.textContaining('وەک ئامادەنەبوو'), findsNothing);
    await open(const Key('b'));
    expect(find.textContaining('وەک ئامادەنەبوو'), findsNothing, reason: 'remembered');
    await tester.pumpWidget(const SizedBox());
  });

  test('the phone shows a notice itself only when the server cannot, and only if it is switched on', () {
    WorkerNotice n(String kind) => WorkerNotice(kind: kind, date: DateTime(2026, 12, 25), title: 'x', at: DateTime(2026, 12, 25));
    expect(WorkerNotices.showsLocally(n('absent'), push: true), isFalse);
    expect(WorkerNotices.showsLocally(n('absent'), push: false), isTrue);
    expect(WorkerNotices.showsLocally(n('absent'), push: false, on: {'fine'}), isFalse);
    expect(WorkerNotices.showsLocally(n('fine'), push: false, on: {'fine'}), isTrue);
    expect(WorkerNotices.showsLocally(n('item_return'), push: false, on: {'items'}), isTrue);
  });

  testWidgets('automatic notices: each has a switch, a limit where it makes sense, and a failed save goes back', (tester) async {
    _phone(tester);
    tester.view.physicalSize = const Size(412, 2600);
    final sent = <(String, bool, int?)>[];
    var answer = 'ok';
    AnnouncementService.debugAuto = () async => [
          for (final (_, _, items) in autoNoticeGroups)
            for (final i in items) AutoNotice(type: i.$1, n: i.$1 == 'many_absent' ? 3 : i.$1 == 'idle' ? 2 : null),
        ];
    AnnouncementService.debugSetAuto = (t, on, n) async {
      sent.add((t, on, n));
      return answer;
    };
    await tester.pumpWidget(_app(const Expanded(child: AutoNoticesView())));
    await tester.pump();
    bool on(String t) =>
        tester.widget<SwitchListTile>(find.descendant(of: find.byKey(ValueKey('auto-$t')), matching: find.byType(SwitchListTile))).value;
    expect(find.byType(SwitchListTile), findsNWidgets(15));
    expect(on('absent'), isTrue);
    await tester.tap(find.byKey(const ValueKey('auto-absent')));
    await tester.pump();
    expect(on('absent'), isFalse);
    expect(sent.last, ('absent', false, null));
    expect(find.text('3 ڕۆژ'), findsOneWidget);
    await tester.tap(find.byTooltip('زیاتر').first);
    await tester.pump();
    expect(find.text('4 ڕۆژ'), findsOneWidget);
    expect(sent.last, ('many_absent', true, 4));
    answer = 'forbidden';
    await tester.tap(find.byKey(const ValueKey('auto-fine')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(on('fine'), isTrue, reason: 'not saved: back to how it was');
    answer = 'ok';
    await tester.tap(find.byKey(const Key('auto-all')));
    await tester.pump(const Duration(milliseconds: 100));
    expect(on('absent'), isTrue);
    await tester.pump(const Duration(seconds: 6));
    expect(tester.takeException(), isNull);
  });

  testWidgets('animations off: the text stands still', (tester) async {
    _phone(tester);
    AnnouncementService.debugMine = () async => const [Announcement(id: 1, body: _long)];
    await tester.pumpWidget(_app(const AnnouncementBar(), still: true));
    await tester.pumpAndSettle();
    final a = tester.getRect(find.text(_long));
    await tester.pump(const Duration(seconds: 4));
    expect(tester.getRect(find.text(_long)), a);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('the list of people who are absent a lot: picked at once, only they get it', (tester) async {
    _phone(tester);
    (Announcement, int?, bool)? saved;
    AnnouncementService.debugList = () async => const [];
    AnnouncementService.debugReach = (t, p) async => p.isEmpty ? (178, 9) : (p.length, 1);
    AnnouncementService.debugStaff = () async => const [
          AnnounceStaff(id: 1, name: 'ئەحمەد', absent: 8, phone: true),
          AnnounceStaff(id: 2, name: 'کەریم', absent: 4),
          AnnounceStaff(id: 3, name: 'سەلام', absent: 1, still: 4, stillMinutes: 160),
          AnnounceStaff(id: 4, name: 'بێ ئەکاونت', absent: 9, account: false),
        ];
    AnnouncementService.debugSave = (a, h, p) async {
      saved = (a, h, p);
      return ('ok', 1);
    };
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Directionality(textDirection: TextDirection.rtl, child: AnnouncementsScreen(teams: [AttTeam(key: 'market', name: 'ناوبازاڕ')]))));
    await tester.pump();
    Future<void> settle() async {
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
    }

    await tester.tap(find.byKey(const Key('ann-new')));
    await settle();
    await tester.tap(find.byKey(const ValueKey('ann-list-absent')));
    await settle();
    // ٣ ڕۆژ و زیاتر: دوو کەس هەڵبژێردراون؛ بێ ئەکاونت دیارە بەڵام هەڵنابژێردرێت؛ زۆرترین سەرەتا
    expect(find.text('تەواو • 2 کەس'), findsOneWidget);
    expect(find.byKey(const ValueKey('pick-3')), findsNothing);
    expect(find.textContaining('ئەکاونتی ئەپی نییە'), findsOneWidget);
    expect(tester.getTopLeft(find.byKey(const ValueKey('pick-1'))).dy < tester.getTopLeft(find.byKey(const ValueKey('pick-2'))).dy, isTrue);
    await tester.tap(find.byKey(const ValueKey('pick-least-5')));
    await settle();
    expect(find.text('تەواو • 1 کەس'), findsOneWidget);
    await tester.tap(find.text('زۆر وەستان'));
    await settle();
    expect(find.text('4 جار • 160 خولەک'), findsOneWidget);
    await tester.tap(find.text('زۆر غیاب'));
    await settle();
    await tester.tap(find.byKey(const Key('pick-done')));
    await settle();
    expect(find.text('کەسانی دیاریکراو (1)'), findsOneWidget);
    expect(find.text('تەنها ئەمانە دەیبینن: ئەحمەد'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ann-save')));
    await settle();
    expect(saved!.$1.people, [1]);
    expect(saved!.$1.teams, isEmpty);
    expect(saved!.$1.kind, AnnounceKind.info);
    expect(saved!.$1.body, absentTemplate);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('one person without an app account: it says so and cannot be sent', (tester) async {
    _phone(tester);
    AnnouncementService.debugReach = (t, p) async => (0, 0);
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
            body: Builder(
                builder: (c) => TextButton(
                    onPressed: () => showAnnouncementEditor(c, const [], people: const [AnnounceStaff(id: 9, name: 'کەریم')]),
                    child: const Text('کردنەوە'))))));
    await tester.tap(find.text('کردنەوە'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.enterText(find.byKey(const Key('ann-text')), 'وەرە بۆ ئیدارە');
    await tester.pump();
    expect(find.textContaining('هێشتا ئەکاونتی ئەپی نییە'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.byKey(const Key('ann-save'))).onPressed, isNull);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('phone messages switched off: a small card says so, turns them on, or waits a week', (tester) async {
    _phone(tester);
    SharedPreferences.setMockInitialValues({});
    addTearDown(() {
      PushOffHint.debugStatus = null;
      PushOffHint.debugRequest = null;
    });
    var status = PermissionStatus.denied;
    PushOffHint.debugStatus = () async => status;
    PushOffHint.debugRequest = () async => status = PermissionStatus.granted;
    Future<void> open(Key k) async {
      await tester.pumpWidget(_app(PushOffHint(key: k)));
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
    }

    await open(const Key('a'));
    expect(find.byKey(const Key('push-off')), findsOneWidget);
    await tester.tap(find.byKey(const Key('push-on')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('push-off')), findsNothing);
    status = PermissionStatus.denied;
    await open(const Key('b'));
    await tester.tap(find.byTooltip('دواتر'));
    await tester.pumpAndSettle();
    await open(const Key('c'));
    expect(find.byKey(const Key('push-off')), findsNothing, reason: 'hidden for a week');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin writes one: template, team, time and phone message', (tester) async {
    _phone(tester);
    (Announcement, int?, bool)? saved;
    AnnouncementService.debugList = () async => [
          const Announcement(id: 7, body: 'کۆنەکە', active: false),
          Announcement(id: 8, body: 'چالاکەکە', endsAt: DateTime.now().add(const Duration(days: 2))),
        ];
    AnnouncementService.debugReach = (t, _) async => t.isEmpty ? (178, 9) : (37, 3);
    AnnouncementService.debugSave = (a, h, p) async {
      saved = (a, h, p);
      return ('ok', 3);
    };
    await tester.pumpWidget(MaterialApp(
        theme: AppTheme.light(),
        home: const Directionality(
            textDirection: TextDirection.rtl,
            child: AnnouncementsScreen(teams: [AttTeam(key: 'market', name: 'ناوبازاڕ'), AttTeam(key: 'street', name: 'سەر جادە')]))));
    await tester.pump();
    expect(find.text('کوژاوە و تەواوبوو'), findsOneWidget);
    expect(find.byKey(const ValueKey('ann-card-8')), findsOneWidget);
    await tester.tap(find.byKey(const Key('ann-new')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.widget<FilledButton>(find.byKey(const Key('ann-save'))).onPressed, isNull, reason: 'no text yet');
    expect(find.textContaining('178 کەس'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('ann-tpl-مووچە')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('ann-team-market')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('37 کەس'), findsOneWidget);
    await tester.ensureVisible(find.byKey(const ValueKey('ann-for-24')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('ann-for-24')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('ann-save')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(saved!.$1.kind, AnnounceKind.info);
    expect(saved!.$1.body, startsWith('مووچەی مانگی'));
    expect(saved!.$1.teams, ['market']);
    expect(saved!.$2, 24);
    expect(saved!.$3, isTrue);
    expect(find.textContaining('بۆ 3 کەس دەچێت'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpWidget(const SizedBox());
  });
}
