// test/staff_complaint_test.dart
//
// 📣 سکاڵای کارمەندان: کرێکار پێش ناردن ئاگادار دەکرێتەوە، هەوڵدانەوە هەمان کلیلە،
// و سەرپەرشتیار دەیبینێت و «بینیم» / «چارەسەر کرا» دادەگرێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/staff_complaints_tab.dart';
import 'package:kalar_waste_attendance/screens/staff_complaint_screen.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/staff_complaint_service.dart';

void main() {
  tearDown(StaffComplaintService.resetLoaders);

  Future<void> show(WidgetTester t, Widget w) async {
    t.view.physicalSize = const Size(800, 1600);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    // پەڕەکە Scaffold ی خۆی هەیە (دوگمەی ناردن لە خوارەوەیە)
    await t.pumpWidget(MaterialApp(home: w is StaffComplaintScreen ? w : Scaffold(body: w)));
    await t.pumpAndSettle();
  }

  testWidgets('the sender is warned, confirms, and the same complaint keeps its key on retry', (t) async {
    final mine = <StaffComplaint>[];
    final sent = <(String?, String)>[];
    var fail = true;
    StaffComplaintService.mineLoader = () async => List.of(mine);
    StaffComplaintService.sender = ({String? body, photo, voice, required String key}) async {
      sent.add((body, key));
      if (fail) throw Exception('network');
      mine.insert(0, StaffComplaint(id: 7, at: DateTime(2026, 12, 29, 9, 30), body: body));
      return 'ok';
    };
    await show(t, const StaffComplaintScreen());

    expect(find.byKey(const Key('complaint-warning')), findsOneWidget);
    expect(find.textContaining('دەگاتە سەرپەرشتیار'), findsOneWidget);
    expect(find.text('هێشتا هیچ سکاڵایەکت نەناردووە'), findsOneWidget);
    final send = find.byKey(const Key('complaint-send'));
    expect(t.widget<FilledButton>(send).onPressed,
        isNull, reason: 'nothing to send yet');

    await t.enterText(find.byKey(const Key('complaint-text')), 'ئامێرەکان شکاون');
    await t.pump();
    await t.tap(send);
    await t.pumpAndSettle();
    // پرسیاری دڵنیابوونەوە هەمان ئاگادارکردنەوەی تێدایە
    expect(find.text('سکاڵاکە بنێرم بۆ سەرپەرشتیار؟'), findsOneWidget);
    expect(find.text(staffComplaintWarning), findsNWidgets(2));
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(sent, isEmpty, reason: 'cancelled: nothing is sent');

    // یەکەم جار ئینتەرنێت نییە
    await t.tap(send);
    await t.pumpAndSettle();
    await t.tap(find.text('ناردن'));
    await t.pumpAndSettle();
    expect(sent, hasLength(1));
    expect(find.text('ئامێرەکان شکاون'), findsOneWidget, reason: 'the text stays to try again');

    fail = false;
    await t.tap(send);
    await t.pumpAndSettle();
    await t.tap(find.text('ناردن'));
    await t.pumpAndSettle();
    expect(sent, hasLength(2));
    expect(sent[1].$2, sent[0].$2, reason: 'a retry of the same complaint uses the same key');
    expect(sent[1].$1, 'ئامێرەکان شکاون');
    expect(find.text('سکاڵاکەت نێردرا بۆ سەرپەرشتیار'), findsOneWidget);
    expect(find.byKey(const ValueKey('my-complaint-7')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('my-complaint-7')), matching: find.text('نێردرا')), findsOneWidget);

    // سکاڵایەکی نوێ کلیلێکی نوێی هەیە
    await t.enterText(find.byKey(const Key('complaint-text')), 'سکاڵای دووەم');
    await t.pump();
    await t.tap(send);
    await t.pumpAndSettle();
    await t.tap(find.text('ناردن'));
    await t.pumpAndSettle();
    expect(sent[2].$2, isNot(sent[1].$2));
    await t.pump(const Duration(seconds: 5));
    expect(t.takeException(), isNull);
  });

  testWidgets('the sender sees that the admin read it', (t) async {
    StaffComplaintService.mineLoader = () async => [
          StaffComplaint(id: 2, at: DateTime(2026, 12, 28), body: 'یەکەم', status: 'seen'),
          StaffComplaint(id: 1, at: DateTime(2026, 12, 27), hasVoice: true, voiceSeconds: 65),
        ];
    await show(t, const StaffComplaintScreen());
    expect(find.descendant(of: find.byKey(const ValueKey('my-complaint-2')), matching: find.text('سەرپەرشتیار بینی')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const ValueKey('my-complaint-1')), matching: find.text('دەنگ (1:05)')), findsOneWidget);
  });

  testWidgets('the admin reads, marks seen, and closes with a note', (t) async {
    final marks = <(int, String, String?)>[];
    var rows = [
      StaffComplaint(
          id: 5, at: DateTime(2026, 12, 29, 8), body: 'چاودێرەکەمان دوا دەکەوێت', senderName: 'دانا', senderRole: 'worker', team: 'سەر جادە'),
      StaffComplaint(id: 6, at: DateTime(2026, 12, 29, 9), body: 'کەرەستە کەمە', senderName: 'چیا', senderRole: 'supervisor', status: 'seen'),
    ];
    final asked = <String?>[];
    StaffComplaintService.listLoader = (s) async {
      asked.add(s);
      return [for (final r in rows) if (s == null || r.status == s) r];
    };
    StaffComplaintService.marker = (id, status, note) async {
      marks.add((id, status, note));
      rows = [
        for (final r in rows)
          r.id == id
              ? StaffComplaint(id: r.id, at: r.at, body: r.body, senderName: r.senderName, senderRole: r.senderRole, status: status, adminNote: note, seenBy: 'ئەدمین')
              : r,
      ];
      return 'ok';
    };
    var changed = 0;
    await show(t, StaffComplaintsTab(onChanged: () => changed++));

    expect(asked.first, 'new', reason: 'the new ones first');
    expect(find.text('دانا'), findsOneWidget);
    expect(find.textContaining('کرێکار • سەر جادە • 29/12/2026'), findsOneWidget);
    expect(find.text('چیا'), findsNothing);

    await t.tap(find.byKey(const ValueKey('staff-complaint-seen-5')));
    await t.pumpAndSettle();
    expect(marks.single, (5, 'seen', null));
    expect(changed, 1);
    expect(find.text('هیچ سکاڵایەکی نوێ نییە'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('staff-complaints-all')));
    await t.pumpAndSettle();
    expect(find.text('چیا'), findsOneWidget);
    expect(find.byKey(const ValueKey('staff-complaint-seen-6')), findsNothing, reason: 'already seen');
    await t.tap(find.byKey(const ValueKey('staff-complaint-done-6')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const Key('staff-complaint-note')), 'کەرەستە نێردرا');
    await t.tap(find.byKey(const Key('staff-complaint-done-ok')));
    await t.pumpAndSettle();
    expect(marks.last, (6, 'done', 'کەرەستە نێردرا'));
    expect(find.textContaining('تێبینی: کەرەستە نێردرا'), findsOneWidget);
    expect(find.byKey(const ValueKey('staff-complaint-done-6')), findsNothing);
    await t.pump(const Duration(seconds: 5));
    expect(t.takeException(), isNull);
  });

  test('a complaint row from the server', () {
    final c = StaffComplaint.fromMap({
      'id': 3,
      'created_at': '2026-12-29T06:00:00Z',
      'body': ' ',
      'photo': 'staff/u/k.jpg',
      'voice': 'staff/u/k.m4a',
      'voice_seconds': 12,
      'status': 'done',
      'sender_name': 'دانا',
      'sender_role': 'supervisor',
    });
    expect((c.body, c.hasPhoto, c.photo, c.voice, c.voiceSeconds, c.roleLabel, c.statusLabel),
        (null, true, 'staff/u/k.jpg', 'staff/u/k.m4a', 12, 'چاودێر', 'چارەسەر کرا'));
    final mine = StaffComplaint.fromMap({'id': 4, 'created_at': '2026-12-29T06:00:00Z', 'photo': false, 'voice': true});
    expect((mine.hasPhoto, mine.hasVoice, mine.voice), (false, true, null));
    expect(StaffComplaintService.message('limit'), contains('5'));
  });

  testWidgets('the admin switches decide what the complaint screen offers', (t) async {
    StaffComplaintService.mineLoader = () async => const [];
    addTearDown(() => FeatureService.current.value = const Features());

    FeatureService.current.value = const Features({'complaint_voice': false, 'complaint_photo': false});
    await show(t, const StaffComplaintScreen());
    expect(find.byKey(const Key('complaint-text')), findsOneWidget);
    expect(find.byKey(const Key('voice-record')), findsNothing, reason: 'voice switched off');
    expect(find.byKey(const Key('complaint-camera')), findsNothing, reason: 'photo switched off');

    FeatureService.current.value = const Features({'staff_complaints': false});
    await show(t, const StaffComplaintScreen());
    expect(find.byKey(const Key('complaint-off')), findsOneWidget);
    expect(find.byKey(const Key('complaint-send')), findsNothing);
    expect(find.byKey(const Key('complaint-text')), findsNothing);
  });

  test('the daily limit message follows the setting', () {
    addTearDown(() => FeatureService.current.value = const Features());
    FeatureService.current.value = const Features({'complaints_per_day': 3});
    expect(StaffComplaintService.message('limit'), contains('3'));
    expect(StaffComplaintService.message('off'), contains('ڕاگرتووە'));
  });
}
