// test/attendance_colors_test.dart
//
// لیستی چاودێر: سەوز = هات (دوگمەی داگرت)، سوور = نەهات، شین = مۆڵەت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:shared_preferences/shared_preferences.dart';

final roster = [
  AttRosterEntry(workerId: 1, name: 'ئەحمەد', startedAt: DateTime(2026, 11, 23, 5, 31)),
  const AttRosterEntry(workerId: 2, name: 'کەریم'),
  const AttRosterEntry(workerId: 3, name: 'سەلام', onLeave: true),
  const AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false),
];

Widget app({String? restDay}) => MaterialApp(
      home: AttendanceScreen(
        testRestDay: restDay,
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە')],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          roster,
        ),
      ),
    );

void main() {
  test('colours', () {
    expect(appPresence(onLeave: false, hasPhone: true, started: true), AppPresence.came);
    expect(appPresence(onLeave: false, hasPhone: true, started: false), AppPresence.notCame);
    expect(appPresence(onLeave: true, hasPhone: true, started: true), AppPresence.leave);
    expect(appPresence(onLeave: false, hasPhone: false, started: false), AppPresence.noPhone);
    expect(presenceColor(AppPresence.came), attGreen);
    expect(presenceColor(AppPresence.notCame), attRed);
    expect(presenceColor(AppPresence.leave), attBlue);
  });

  testWidgets('people without a phone marked absent count as «نەهاتوون»', (tester) async {
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    addTearDown(() => FeatureService.current.value = const Features());
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AttendanceScreen(
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە')],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          const [
            AttRosterEntry(workerId: 1, name: 'ئەحمەد', hasPhone: false, present: false),
            AttRosterEntry(workerId: 2, name: 'کەریم', hasPhone: false, present: false),
            AttRosterEntry(workerId: 3, name: 'سەلام', hasPhone: false, present: true),
            AttRosterEntry(workerId: 4, name: 'هاوڕێ'),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('نەهاتوون 3'), findsOneWidget, reason: 'two marked without a phone + one who did not press');
    expect(find.text('بێ ئەپ 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supervisor list shows who came, who did not and who is on leave', (tester) async {
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    addTearDown(() => FeatureService.current.value = const Features());
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('هاتوون 1'), findsOneWidget);
    expect(find.text('نەهاتوون 1'), findsOneWidget);
    expect(find.text('مۆڵەت 1'), findsOneWidget);
    expect(find.text('بێ ئەپ 1'), findsOneWidget);
    expect(find.textContaining('کەس ناکۆکن'), findsOneWidget, reason: 'کەریم did not come but is still marked present');

    await tester.tap(find.text('1 سوورەکە وەک ئامادەنەبوون نیشانە بکە'));
    await tester.pump();
    expect(find.textContaining('هەمووی یەک دەگرنەوە'), findsOneWidget);
    expect(find.text('ناردن  •  1 ئامادەنەبوون لە 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('on a Friday (default) the list works as usual, absences are not deducted', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app(restDay: 'هەینی'));
    await tester.pump();
    expect(find.textContaining('نەهاتنی ئەمڕۆ لە مووچە کەم ناکرێتەوە'), findsOneWidget);
    expect(find.text('ناردن  •  0 ئامادەنەبوون لە 4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('with Friday overtime on, nobody is present until tapped', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    FeatureService.current.value = const Features({'rest_day_overtime': true});
    addTearDown(() => FeatureService.current.value = const Features());
    await tester.pumpWidget(app(restDay: 'هەینی'));
    await tester.pump();
    expect(find.textContaining('ئەمڕۆ پشووە (هەینی)'), findsOneWidget);
    // 4 کەس، 1 مۆڵەت: 3 «نەهاتوو» ن بە بنەڕەت
    expect(find.text('ناردن  •  0 هاتوون (پشوو)'), findsOneWidget);
    await tester.tap(find.text('ئەحمەد'));
    await tester.pump();
    expect(find.text('ناردن  •  1 هاتوون (پشوو)'), findsOneWidget);
    expect(find.textContaining('هات — ئیزافی'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supervisor filters the list: only who came / only who did not', (tester) async {
    FeatureService.current.value = const Features({'self_attendance': true}); // قۆناغی ٢
    addTearDown(() => FeatureService.current.value = const Features());
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('هەمووان 4'), findsOneWidget);
    await tester.ensureVisible(find.text('نەهاتوون 1'));
    await tester.pump();
    await tester.tap(find.text('نەهاتوون 1'));
    await tester.pump();
    expect(find.text('کەریم'), findsOneWidget);
    expect(find.text('ئەحمەد'), findsNothing);
    await tester.ensureVisible(find.text('هاتوون 1'));
    await tester.pump();
    await tester.tap(find.text('هاتوون 1'));
    await tester.pump();
    expect(find.text('ئەحمەد'), findsOneWidget);
    expect(find.text('کەریم'), findsNothing);
    await tester.ensureVisible(find.text('هەمووان 4'));
    await tester.pump();
    await tester.tap(find.text('هەمووان 4'));
    await tester.pump();
    expect(find.text('مام ڕەسوڵ'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phase 1: the supervisor only marks who did not come', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(app());
    await tester.pump();
    expect(find.text('هاتوون 1'), findsNothing, reason: 'no app-based colours in phase 1');
    expect(find.textContaining('دوگمەی کاری'), findsNothing);
    expect(find.textContaining('ناکۆکن'), findsNothing);
    expect(find.bySemanticsLabel('ئامادە 3'), findsOneWidget);
    expect(find.bySemanticsLabel('ئامادەنەبوون 0'), findsOneWidget);
    await tester.tap(find.text('کەریم'));
    await tester.pump();
    expect(find.bySemanticsLabel('ئامادەنەبوون 1'), findsOneWidget);
    expect(find.text('ناردن  •  1 ئامادەنەبوون لە 4'), findsOneWidget);
    // شریتی ئامادەنەبووەکان لابراوە (دووبارەکردنەوەی لیستەکە بوو)
    expect(find.textContaining('ئامادەنەبووەکان ('), findsNothing);
    await tester.ensureVisible(find.byKey(const ValueKey('stat-absent')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('stat-absent')));
    await tester.pump();
    expect(find.descendant(of: find.byType(ListTile), matching: find.text('کەریم')), findsOneWidget);
    expect(find.text('ئەحمەد'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('pilot: a team in phase 2 shows app colours even while everyone else is in phase 1', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AttendanceScreen(
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە', selfAttendance: true)],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          roster,
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('هاتوون 1'), findsOneWidget);
    expect(find.text('نەهاتوون 1'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('phase 1: left early — the menu offers it and the reason shows on the card', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AttendanceScreen(
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە')],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          [
            const AttRosterEntry(workerId: 1, name: 'ئەحمەد', present: true),
            const AttRosterEntry(workerId: 2, name: 'کەریم', present: false, absentNote: 'زوو ڕۆیشتەوە — نەخۆش بوو'),
          ],
        ),
      ),
    ));
    await tester.pump();
    expect(find.textContaining('🚪 زوو ڕۆیشتەوە — نەخۆش بوو'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.more_vert_rounded).first);
    await tester.pumpAndSettle();
    expect(find.text('زوو ڕۆیشتەوە'), findsNothing, reason: 'زوو ڕۆیشتنەوە لە لێبڕین هەیە');
    // ئیزافی و لێبڕین یەک ڕیزن؛ لە ناو پەڕەکەدا هەڵدەبژێردرێن
    expect(find.text('ئیزافی و لێبڕین'), findsOneWidget);
    expect(find.text('لێبڕین'), findsNothing);
    expect(find.text('ئیزافی کار'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('supervisor marks own attendance from the card', (tester) async {
    final oldL = MyAttendanceCard.loader, oldS = MyAttendanceCard.sender;
    var status = 'pending';
    final sent = <(String, bool)>[];
    MyAttendanceCard.loader = () async => [TodayStatus(shift: 'morning', shiftName: 'شەفتی بەیانیان', status: status)];
    MyAttendanceCard.skipLocation = true;
    MyAttendanceCard.sender = (s, p, {lat, lng, accuracy}) async {
      sent.add((s, p));
      status = p ? 'present' : 'absent';
      return 'ok';
    };
    addTearDown(() {
      MyAttendanceCard.loader = oldL;
      MyAttendanceCard.sender = oldS;
      MyAttendanceCard.skipLocation = false;
    });
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: MyAttendanceCard())));
    await tester.pumpAndSettle();
    expect(find.text('ئامادەبوونی خۆم — ئەمڕۆ'), findsOneWidget);
    expect(find.text('هێشتا نەتناردووە'), findsOneWidget);
    await tester.tap(find.text('ئامادەم'));
    await tester.pumpAndSettle();
    expect(sent, isEmpty, reason: 'sent once only, so it asks first');
    await tester.tap(find.text('ئامادەم').last);
    await tester.pumpAndSettle();
    expect(sent.single, ('morning', true));
    expect(find.text('✅ ئامادە تۆمار کراوە • قوفڵە'), findsOneWidget);
    expect(find.text('ئامادە نیم'), findsNothing, reason: 'locked after sending');
    await tester.pump(const Duration(seconds: 5));
  });

  testWidgets('a list nobody sent after the deadline is not shown as all present', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AttendanceScreen(
        testStatus: AttStatus(date: DateTime(2026, 12, 14), now: '12:00', deadline: '11:00', open: false),
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە')],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          const [AttRosterEntry(workerId: 1, name: 'ئەحمەد'), AttRosterEntry(workerId: 2, name: 'کەریم')],
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('نەنێردراوە • ئامادەبوون تۆمار نەکراوە'), findsOneWidget);
    expect(find.textContaining('٪ ئامادە'), findsNothing);
    expect(find.byIcon(Icons.help_outline_rounded), findsNWidgets(2));
    expect(find.text('نەنێردرا • کاتی ناردن تەواو بووە'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
