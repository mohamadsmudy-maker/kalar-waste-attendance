// test/duty_review_test.dart
//
// «پێداچوونەوەی هاتن»: هۆکارەکان، بڕیار، گەڕاندنەوە، «هەمووی باشە»، و ئەوەی هیچ شتێک خۆکار نابڕدرێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/admin_alerts_page.dart';
import 'package:kalar_waste_attendance/screens/admin/duty_review_screen.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_review.dart';
import 'package:kalar_waste_attendance/services/team_areas.dart';
import 'package:kalar_waste_attendance/widgets/pro_ui.dart';
import 'package:latlong2/latlong.dart';

final now = DateTime.now();
final today = DateTime(now.year, now.month, now.day);

ReviewItem item(int id, String name, List<ReviewIssue> issues,
        {bool? present = true, bool started = true, String? verdict, String by = '', int ago = 0}) =>
    ReviewItem(
      workerId: id,
      name: name,
      team: 'street',
      shift: 'morning',
      date: DateTime(today.year, today.month, today.day - ago),
      startedAt: started ? DateTime(today.year, today.month, today.day - ago, 6, 45) : null,
      issues: issues,
      present: present,
      verdict: verdict,
      reviewedBy: by,
    );

const late45 = ReviewIssue('late', n: 45);

/// سێرڤەرێکی ساختە: بڕیارەکان هەڵدەگرێت
class FakeServer {
  FakeServer(this.items);
  List<ReviewItem> items;
  final log = <String>[];
  String answer = 'ok';
  (DateTime, DateTime)? range;

  void install() {
    final (load, set, holds) = (DutyReviewApi.load, DutyReviewApi.set, DutyReviewApi.holds);
    addTearDown(() {
      DutyReviewApi.load = load;
      DutyReviewApi.set = set;
      DutyReviewApi.holds = holds;
    });
    DutyReviewApi.holds = () async => const [];
    DutyReviewApi.load = (from, to) async {
      range = (from, to);
      return items;
    };
    DutyReviewApi.set = ({required workerId, required shift, required date, verdict}) async {
      log.add('$workerId ${verdict ?? 'undo'}');
      return answer;
    };
  }
}

Future<FakeServer> open(WidgetTester t, List<ReviewItem> items, {bool area = true, Size size = const Size(420, 2600)}) async {
  final server = FakeServer(items)..install();
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(
    home: DutyReviewScreen(
      teams: const [AttTeam(key: 'street', name: 'سەر جادە')],
      shifts: const [AttShift(key: 'morning', name: 'بەیانیان')],
      areas: () async => [
        if (area) const TeamArea('street', [LatLng(34.6, 45.3), LatLng(34.7, 45.3), LatLng(34.7, 45.4)]),
      ],
    ),
  ));
  await t.pumpAndSettle();
  return server;
}

Key ok(int id, {int ago = 0}) => key('ok', id, ago);
Key key(String what, int id, [int ago = 0]) =>
    ValueKey('review-$what-$id/morning/${AttendanceService.ymd(DateTime(today.year, today.month, today.day - ago))}');

void main() {
  test('server answer → item', () {
    final i = ReviewItem.fromMap({
      'worker_id': 7,
      'name': 'ئەحمەد',
      'job': 'driver',
      'team': 'street',
      'shift': 'morning',
      'work_date': '2026-12-28',
      'started_at': '2026-12-28T03:45:00+00:00',
      'ended_at': null,
      'photo': null,
      'face_ref': 'a.jpg',
      'face_score': 31,
      'liveness': false,
      'issues': [
        {'k': 'face', 'n': 31},
        {'k': 'short', 'n': 90, 'of': 360, 'r': 'sick'},
        {'k': 'sent_late', 'n': 5, 'dev': true},
        {'k': 'something_new'},
      ],
      'present': null,
      'verdict': null,
      'reviewed_by': null,
      'reviewed_at': null,
    });
    expect((i.workerId, i.job, i.date, i.startedAt, i.endedAt, i.faceScore, i.liveness),
        (7, 'driver', DateTime(2026, 12, 28), DateTime.utc(2026, 12, 28, 3, 45).toLocal(), null, 31.0, false));
    expect((i.waiting, i.counted, i.reviewedBy), (true, true, ''), reason: 'started and not on any list yet: he counts as here');
    expect([for (final x in i.issues) reviewIssueText(x)], [
      'لێکچوونی ڕووخسار 31%',
      'تەنها 1 کاتژمێر و 30 خولەک لە 6 کاتژمێر (نەخۆشی)',
      '5 کاتژمێر دواتر گەیشت، بە کاتژمێری مۆبایل',
      'پێویستی بە سەیرکردنە',
    ]);
    // 📱 بە مۆبایلی کەسێکی تر، و داوای ڕێگەپێدانی مۆبایلی نوێ
    final by = ReviewIssue.fromMap(const {'k': 'other_phone', 'by': 'چاودێری یەک'});
    expect(reviewIssueText(by), 'بە مۆبایلی چاودێری یەک دەستی پێکرد');
    expect(reviewIssueText(const ReviewIssue('other_phone')), 'بە مۆبایلی کەسێکی تر دەستی پێکرد');
    expect(reviewIssueText(ReviewIssue('refused', reason: 'new_phone', n: 1, at: DateTime(2026, 12, 28, 6, 5))),
        contains('مۆبایلی نوێ'));
    expect(i.decided('absent').present, isFalse);
    expect((i.decided('ok').present, i.decided('ok').waiting), (null, false), reason: '«fine» changes nothing');
    expect(PhoneReady.fromJson(null), isNull);
    expect(PhoneReady.fromJson({'people': 10, 'ready': 4, 'no_photo': 6})!.noPhoto, 6);
    expect(PhoneReady.fromJson({'people': 10, 'ready': 4, 'new_phone': 2})!.newPhone, 2);
  });

  test('every reason of the server has a text, an icon and its place', () {
    final at = DateTime(2026, 12, 28, 6, 5);
    final text = {
      for (final k in ReviewReason.values) k: reviewIssueText(ReviewIssue(k.key, n: 2, of: 300, at: at, reason: 'hours')),
    };
    expect(text.values.where((t) => t == 'پێویستی بە سەیرکردنە'), isEmpty);
    expect(text.values.toSet().length, ReviewReason.values.length, reason: 'no two reasons read the same');
    expect(reviewIssueText(const ReviewIssue('far', n: 2340)), '2.3 کم دوور لە شوێنی کار');
    expect([for (final r in ReviewReason.values) if (r.serious) r.key], ['mock', 'face', 'far', 'mock_try']);
  });

  testWidgets('shows the reasons, and nothing is decided by itself', (t) async {
    final s = await open(t, [
      item(1, 'ئەحمەد', const [late45]),
      item(2, 'کەریم', const [ReviewIssue('mock'), late45]),
      item(3, 'سەلام', const [ReviewIssue('refused', reason: 'no_hours', n: 1)], started: false, present: null, ago: 1),
      item(4, 'حەمە', const [late45], verdict: 'ok', by: 'بەڕێوەبەر'),
    ]);
    expect(s.range!.$1, DateTime(today.year, today.month, today.day - 2), reason: 'today and the two days before');
    expect(find.text('45 خولەک درەنگ'), findsNWidgets(2));
    expect(find.text('کاتی کاری ئەم شەفتە دانەنراوە'), findsOneWidget);
    expect(find.text('سەر جادە • بەیانیان'), findsNWidgets(3));
    expect(find.textContaining('هێشتا لە کاردایە'), findsNWidgets(2), reason: 'today, not ended yet');
    expect(find.text('حەمە'), findsNothing, reason: 'already decided');
    expect(t.getTopLeft(find.text('کەریم')).dy, lessThan(t.getTopLeft(find.text('ئەحمەد')).dy), reason: 'the serious one first');
    expect(s.log, isEmpty);
    // تۆمار نەکراو: بنەڕەت نەهاتووە، بۆیە دوگمەکان پێچەوانەن
    expect(find.byKey(key('present', 3, 1)), findsOneWidget);
    expect(find.byKey(key('absent', 3, 1)), findsNothing);
    expect(find.text('وەک خۆی بمێنێت'), findsOneWidget);

    await t.tap(find.byKey(const Key('review-done')));
    await t.pumpAndSettle();
    expect(find.text('حەمە'), findsOneWidget);
    expect(find.text('بڕیار: باشە'), findsOneWidget);
    expect(find.text('بەڕێوەبەر'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('«absent» asks first, then can be taken back', (t) async {
    final s = await open(t, [item(1, 'ئەحمەد', const [late45])]);
    await t.tap(find.byKey(key('absent', 1)));
    await t.pumpAndSettle();
    expect(find.textContaining('مووچەی ئەو ڕۆژەی پێ نادرێت'), findsOneWidget);
    await t.tap(find.text('پاشگەزبوونەوە'));
    await t.pumpAndSettle();
    expect(s.log, isEmpty);

    await t.tap(find.byKey(key('absent', 1)));
    await t.pumpAndSettle();
    await t.tap(find.widgetWithText(FilledButton, 'ئامادەنەبوو').last);
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(s.log, ['1 absent']);
    expect(find.text('هیچ هاتنێک چاوەڕێی بڕیار نییە'), findsOneWidget);
    // گەڕاندنەوە لە پەیامەکەوە
    await t.tap(find.text('گەڕاندنەوە').last);
    await t.pumpAndSettle();
    expect(s.log, ['1 absent', '1 undo']);
    expect(find.text('ئەحمەد'), findsOneWidget, reason: 'waiting again');
    expect(t.takeException(), isNull);
  });

  testWidgets('a closed month says why and changes nothing', (t) async {
    final s = await open(t, [item(1, 'ئەحمەد', const [late45])]);
    s.answer = 'closed';
    await t.tap(find.byKey(ok(1)));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(find.textContaining('ئەو مانگە داخراوە'), findsOneWidget);
    expect(find.byKey(ok(1)), findsOneWidget);
    await t.pumpAndSettle();
  });

  testWidgets('«all fine» leaves out anyone with another reason, and is not offered for serious ones', (t) async {
    final s = await open(t, [
      for (var i = 1; i <= 7; i++) item(i, 'کرێکار $i', const [late45]),
      item(8, 'گومانلێکراو', const [ReviewIssue('mock'), late45]),
      item(9, 'گومانلێکراوی دووەم', const [ReviewIssue('mock')]),
    ]);
    expect(find.byKey(const Key('review-all-ok')), findsNothing, reason: 'only after one reason is chosen');
    await t.tap(find.byKey(const Key('review-mock')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('review-all-ok')), findsNothing);
    await t.ensureVisible(find.byKey(const Key('review-late')));
    await t.tap(find.byKey(const Key('review-late')));
    await t.pumpAndSettle();
    await t.tap(find.text('هەمووی باشە (7)'));
    await t.pumpAndSettle();
    await t.tap(find.text('هەمووی باشە'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 600));
    expect(s.log, [for (var i = 1; i <= 7; i++) '$i ok']);
    expect(find.text('گومانلێکراو'), findsOneWidget, reason: 'he still needs a look');
    await t.pumpAndSettle();
    expect(t.takeException(), isNull);
  });

  testWidgets('says when no work area is drawn', (t) async {
    await open(t, const [], area: false);
    expect(find.text('ناوچەی کاری تیمەکان نەکێشراوە'), findsOneWidget);
    expect(find.byKey(const Key('review-areas')), findsOneWidget);
    expect(find.text('هیچ هاتنێک چاوەڕێی بڕیار نییە'), findsOneWidget);
  });

  testWidgets('an older server and no internet are explained', (t) async {
    final load = DutyReviewApi.load;
    addTearDown(() => DutyReviewApi.load = load);
    DutyReviewApi.load = (_, _) async => throw Exception('PostgrestException(code: PGRST202)');
    await t.pumpWidget(MaterialApp(home: DutyReviewScreen(teams: const [], shifts: const [], areas: () async => const [])));
    await t.pumpAndSettle();
    expect(find.text('سێرڤەر هێشتا بۆ ئەم بەشە نوێ نەکراوەتەوە.'), findsOneWidget);
  });

  testWidgets('fits a small phone with large text, and a wide screen', (t) async {
    final people = [
      item(1, 'ناوێکی زۆر درێژی کرێکارێک بۆ تاقیکردنەوە', const [
        ReviewIssue('short', n: 95, of: 480, reason: 'personal'),
        ReviewIssue('gap', n: 185),
        ReviewIssue('sent_late', n: 12, byPhoneClock: true),
      ]),
      item(2, 'کەریم', const [late45]),
      item(3, 'حەمە', const [ReviewIssue('refused', reason: 'hours', n: 1)], started: false, present: false),
    ];
    for (final (size, scale) in const [(Size(320, 5000), 1.6), (Size(1400, 1600), 1.0)]) {
      FakeServer(people).install();
      t.view.physicalSize = size;
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(scale)),
        child: MaterialApp(
          home: DutyReviewScreen(key: ValueKey(size), teams: const [], shifts: const [], areas: () async => const []),
        ),
      ));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: '$size');
      expect(find.text('کەریم'), findsOneWidget);
      // هۆکارەکان نابڕدرێن: بڕیارەکە لەسەر ئەوانە (فۆنتی تاقیکردنەوە زۆر پانترە، بۆیە تەنها ژمارەی دێڕ)
      expect(t.widgetList<ProTag>(find.descendant(of: find.byType(ProGrid), matching: find.byType(ProTag))).map((x) => x.maxLines).toSet(), {3});
    }
  });

  test('the count is on the alerts page but never rings a phone', () {
    final a = AdminAlerts.fromJson({'review': 4, 'leaves': 1})!;
    expect(a.counts['review'], 4);
    final asks = adminAlertBoard(a)[2];
    expect((asks.title, asks.n), ('داواکاری و پەسەندکردن', 5));
    expect(asks.keys, ['review', 'leaves']);
    expect(AdminAlerts.diff(({'review': 0, 'leaves': 0}, <String>{}), a).map((x) => x.$1), ['leaves']);
  });
}
