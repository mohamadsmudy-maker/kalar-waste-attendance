// test/substitute_test.dart
//
// 🔁 جێگرەوە: کرێکاری سەر جادە کە ئەمڕۆ لە سەیارەی کابیسەیە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';

Widget app(List<AttRosterEntry> roster, {List<AvailableWorker> available = const [], AttStatus? status}) =>
    MaterialApp(
      home: AttendanceScreen(
        testStatus: status,
        testData: (
          const [AttTeam(key: 'compactor', name: 'سەیارەی کابیسە')],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          roster,
        ),
        availableLoader: (_, _) async => available,
      ),
    );

void setSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1080, 4000);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
}

void main() {
  test('roster entry parses substitute columns', () {
    final r = AttRosterEntry.fromMap({
      'worker_id': 62,
      'name': 'هێمن',
      'borrowed_from': 'کرێکارانی سەر جادە',
      'replaces_name': 'دانا',
      'assignment_id': 7,
    });
    expect(r.isBorrowed, isTrue);
    expect(r.isLent, isFalse);
    expect(r.replacesName, 'دانا');
    expect(r.assignmentId, 7);
    final l = AttRosterEntry.fromMap({'worker_id': 62, 'name': 'هێمن', 'lent_to': 'سەیارەی کابیسە'});
    expect(l.isLent, isTrue);
    final d = DutyOverview.fromMap({'worker_id': 62, 'name': 'هێمن', 'team': 'compactor', 'home_team': 'street'});
    expect(d.isSubstitute, isTrue);
    final a = AvailableWorker.fromMap({'worker_id': 62, 'name': 'هێمن', 'team': 'street', 'team_name': 'سەر جادە'});
    expect(a.teamName, 'سەر جادە');
  });

  testWidgets('borrowed worker gets a badge; lent worker is grey and not counted', (tester) async {
    setSize(tester);
    await tester.pumpWidget(app([
      AttRosterEntry(workerId: 1, name: 'ئەحمەد', startedAt: DateTime(2026, 11, 23, 5, 31)),
      const AttRosterEntry(workerId: 2, name: 'دانا', present: false),
      AttRosterEntry(
          workerId: 62,
          name: 'هێمن',
          startedAt: DateTime(2026, 11, 23, 5, 33),
          borrowedFrom: 'سەر جادە',
          replacesName: 'دانا',
          assignmentId: 7),
      const AttRosterEntry(workerId: 3, name: 'سامان', present: false, lentTo: 'ناوبازاڕ', assignmentId: 8),
    ]));
    await tester.pump();
    expect(find.text('جێگرەوە'), findsOneWidget);
    expect(find.textContaining('لە شوێنی دانا'), findsOneWidget);
    expect(find.text('چووەتە لای ناوبازاڕ'), findsOneWidget);
    expect(find.textContaining('ئەمڕۆ چووەتە لای «ناوبازاڕ»'), findsOneWidget);
    expect(find.text('ئەمڕۆ 1 کرێکارت چووەتە تیمێکی تر:'), findsOneWidget);
    expect(find.text('• سامان ← چووەتە لای ناوبازاڕ'), findsOneWidget);
    // سامان ئامادەنەبوون نییە و لە ژمارەکەدا نییە: ٣ کەس، ١ ئامادەنەبوون (دانا)
    expect(find.text('ناردن  •  1 ئامادەنەبوون لە 3'), findsOneWidget);
    await tester.tap(find.text('سامان'));
    await tester.pump();
    expect(find.text('ناردن  •  1 ئامادەنەبوون لە 3'), findsOneWidget, reason: 'lent worker cannot be toggled');
    expect(tester.takeException(), isNull);
  });

  testWidgets('substitutes have their own filter right after the absent one, only when there are any', (tester) async {
    setSize(tester);
    final before = FeatureService.current.value;
    FeatureService.current.value = const Features({'self_attendance': false});
    addTearDown(() => FeatureService.current.value = before);
    const own = [AttRosterEntry(workerId: 1, name: 'ئەحمەد'), AttRosterEntry(workerId: 2, name: 'دانا', present: false)];
    final pill = find.byKey(const ValueKey('stat-sub'));
    await tester.pumpWidget(app(own));
    await tester.pump();
    expect(pill, findsNothing);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app([
      ...own,
      const AttRosterEntry(workerId: 62, name: 'هێمن', borrowedFrom: 'سەر جادە', replacesName: 'دانا', assignmentId: 7),
    ]));
    await tester.pump();
    expect(find.descendant(of: pill, matching: find.textContaining('1')), findsOneWidget);
    expect(find.text('🔁 جێگرەوەکەی: هێمن'), findsOneWidget, reason: 'the absent man shows who replaces him');
    expect(tester.getCenter(pill).dx, lessThan(tester.getCenter(find.byKey(const ValueKey('stat-absent'))).dx));
    await tester.ensureVisible(pill);
    await tester.pumpAndSettle();
    await tester.tap(pill);
    await tester.pumpAndSettle();
    expect(find.text('هێمن'), findsOneWidget);
    expect(find.text('ئەحمەد'), findsNothing);
    expect(find.text('دانا'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a filter shows only who went to another team, and is there only when someone did', (tester) async {
    setSize(tester);
    await tester.pumpWidget(app([
      const AttRosterEntry(workerId: 1, name: 'ئەحمەد'),
      const AttRosterEntry(workerId: 3, name: 'سامان', present: false, lentTo: 'سەیارەی کابیسە', assignmentId: 8),
      const AttRosterEntry(workerId: 4, name: 'کاوە', present: false, lentTo: 'سەیارەی کابیسە', assignmentId: 9),
    ]));
    await tester.pump();
    final pill = find.textContaining('چوونە سەیارەی کابیسە');
    expect(pill, findsOneWidget);
    await tester.ensureVisible(pill); // مۆبایل: شریتی فلتەرەکان بە لادا دەڕوات
    await tester.pumpAndSettle();
    await tester.tap(pill);
    await tester.pump();
    expect(find.text('ئەحمەد'), findsNothing);
    expect(find.text('سامان'), findsOneWidget);
    expect(find.text('کاوە'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(app([const AttRosterEntry(workerId: 1, name: 'ئەحمەد')]));
    await tester.pump();
    expect(find.textContaining('چوونە '), findsNothing);
  });

  testWidgets('substitute sheet lists other teams and the missing worker', (tester) async {
    setSize(tester);
    await tester.pumpWidget(app(
      [const AttRosterEntry(workerId: 2, name: 'دانا', present: false)],
      available: [
        const AvailableWorker(workerId: 60, name: 'بەختیار', team: 'market', teamName: 'ناوبازاڕ'),
        AvailableWorker(
            workerId: 62, name: 'هێمن', team: 'street', teamName: 'سەر جادە', startedAt: DateTime(2026, 11, 23, 5, 30)),
      ],
    ));
    await tester.pump();
    await tester.tap(find.text('زیادکردنی جێگرەوە لە تیمێکی تر'));
    await tester.pumpAndSettle();
    expect(find.text('جێگرەوە بۆ سەیارەی کابیسە'), findsOneWidget);
    expect(find.text('لە شوێنی کێ؟'), findsOneWidget);
    expect(find.widgetWithText(ChoiceChip, 'دانا'), findsOneWidget);
    expect(find.text('بەختیار'), findsOneWidget);
    expect(find.textContaining('ئەمڕۆ هاتووە'), findsOneWidget);
    // ئەوەی هاتووە سەرەتا دێت
    expect(tester.getTopLeft(find.text('هێمن')).dy, lessThan(tester.getTopLeft(find.text('بەختیار')).dy));
    expect(tester.takeException(), isNull);
  });

  testWidgets('three dots on an absent worker: put a replacement in his place', (tester) async {
    setSize(tester);
    await tester.pumpWidget(app(
      [
        const AttRosterEntry(workerId: 2, name: 'دانا', present: false),
        const AttRosterEntry(workerId: 4, name: 'کاوە', present: false),
      ],
      available: [const AvailableWorker(workerId: 60, name: 'بەختیار', team: 'market', teamName: 'ناوبازاڕ')],
    ));
    await tester.pump();
    await tester.tap(find.byTooltip('کردارەکان').first);
    await tester.pumpAndSettle();
    expect(find.text('جێگرەوە دابنێ'), findsOneWidget);
    await tester.tap(find.text('جێگرەوە دابنێ'));
    await tester.pumpAndSettle();
    // ڕاستەوخۆ بۆ ئەو کەسە: پرسیاری «لە شوێنی کێ؟» نییە
    expect(find.text('جێگرەوە لە شوێنی دانا'), findsOneWidget);
    expect(find.text('لە شوێنی کێ؟'), findsNothing);
    expect(find.text('بەختیار'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a worker who already has a replacement shows who it is', (tester) async {
    setSize(tester);
    await tester.pumpWidget(app([
      const AttRosterEntry(workerId: 2, name: 'دانا', present: false),
      AttRosterEntry(
          workerId: 62,
          name: 'هێمن',
          startedAt: DateTime(2026, 11, 23, 5, 33),
          borrowedFrom: 'سەر جادە',
          replacesName: 'دانا',
          assignmentId: 7),
    ]));
    await tester.pump();
    // لە ڕیزەکەی خۆیدا، بێ کردنەوەی هیچ
    expect(find.text('🔁 جێگرەوەکەی: هێمن'), findsOneWidget);
    // نیشانەکە لادەبرێت: پرسیاری جێگرەوەکە دەکرێت
    await tester.tap(find.text('دانا'));
    await tester.pumpAndSettle();
    expect(find.text('دانا هاتووە؟'), findsOneWidget);
    await tester.tap(find.text('هاتووە: هەردووکیان کار دەکەن'));
    await tester.pumpAndSettle();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('🔁 جێگرەوەکەی: هێمن — بەڵام خۆی ئامادەنەبوو نییە'), findsOneWidget, reason: 'replaced but marked present');
    await tester.tap(find.text('دانا'));
    await tester.pumpAndSettle();
    expect(find.text('🔁 جێگرەوەکەی: هێمن'), findsOneWidget);
    await tester.tap(find.byTooltip('کردارەکان').first);
    await tester.pumpAndSettle();
    expect(find.text('جێگرەوەکەی: هێمن'), findsOneWidget);
    expect(find.text('جێگرەوە دابنێ'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('after the list is sent the option is still there, faded and locked', (tester) async {
    setSize(tester);
    await tester.pumpWidget(app(
      [const AttRosterEntry(workerId: 2, name: 'دانا', present: false)],
      status: AttStatus(date: DateTime(2026, 12, 27), now: '08:00', deadline: '07:00', submittedAt: DateTime(2026, 12, 27, 6, 40)),
    ));
    await tester.pump();
    await tester.tap(find.byTooltip('کردارەکان').first);
    await tester.pumpAndSettle();
    expect(find.text('جێگرەوە دابنێ'), findsOneWidget);
    expect(find.text('لیستەکە نێردراوە، تەنها سەرپەرشتیار دەتوانێت'), findsOneWidget);
    await tester.tap(find.text('جێگرەوە دابنێ'));
    await tester.pumpAndSettle();
    // هیچ ناکرێتەوە و پەڕەکە دەمێنێتەوە
    expect(find.text('جێگرەوە لە شوێنی دانا'), findsNothing);
    expect(find.text('جێگرەوە دابنێ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
