// test/phone_auto_attendance_test.dart
//
// قۆناغی ٢ + ئامادەبوونی خۆکار: ئەوەی ئەپەکەی ئامادەیە خۆی دەست پێ دەکات، هەموو کەسی تر لە لیستی چاودێردایە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_review.dart';
import 'package:kalar_waste_attendance/services/features.dart';

final roster = [
  AttRosterEntry(workerId: 1, name: 'ئەحمەد', startedAt: DateTime(2026, 11, 23, 5, 31), phoneState: 'ready'),
  const AttRosterEntry(workerId: 2, name: 'کەریم', phoneState: 'ready'),
  const AttRosterEntry(workerId: 3, name: 'سەلام', onLeave: true, phoneState: 'ready'),
  const AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false, phoneState: 'no_phone'),
  const AttRosterEntry(workerId: 5, name: 'حەمە', hasPhone: false, phoneState: 'no_photo'),
];

Future<void> open(WidgetTester tester, List<AttRosterEntry> people, {bool admin = false, bool auto = true}) async {
  FeatureService.current.value = Features({'self_attendance': true, 'phone_auto_attendance': auto});
  addTearDown(() => FeatureService.current.value = const Features());
  tester.view.physicalSize = const Size(1080, 5000);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: AttendanceScreen(
      adminMode: admin,
      testData: (
        const [AttTeam(key: 'street', name: 'سەر جادە')],
        const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
        people,
      ),
    ),
  ));
  await tester.pump();
}

void main() {
  testWidgets('people who start by phone are automatic, everybody else is on the supervisor\'s list', (tester) async {
    await open(tester, roster);
    expect(find.text('لیستی چاودێر (2)'), findsOneWidget);
    expect(find.text('خۆیان دەست پێ دەکەن (3)'), findsOneWidget);
    expect(find.textContaining('چاوەڕێی دوگمەی کار', findRichText: true), findsOneWidget);
    expect(find.textContaining('هات — ', findRichText: true), findsOneWidget);
    expect(find.textContaining('سوورەکە وەک ئامادەنەبوون'), findsNothing);
    expect(find.textContaining('کەس ناکۆکن'), findsNothing);
    expect(find.text('ناردن  •  0 ئامادەنەبوون لە 2'), findsOneWidget);
    // لیستی هەمووان: هاتوو/نەهاتوو بۆ هەردوو بەش
    expect(find.text('3 لە 4 هاتوون  •  1 نەهاتوون'), findsOneWidget);
    expect(find.text('هاتوون 3'), findsOneWidget);
    expect(find.text('نەهاتوون 1'), findsOneWidget);
    expect(find.text('تەنها نەهاتووەکانی «لیستی چاودێر» نیشانە بکە و بنێرە.'), findsOneWidget);

    await tester.tap(find.text('مام ڕەسوڵ'));
    await tester.pump();
    expect(find.text('ناردن  •  1 ئامادەنەبوون لە 2'), findsOneWidget);
    expect(find.text('2 لە 4 هاتوون  •  2 نەهاتوون'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('someone who did not press the button: absent, or here with a broken phone', (tester) async {
    await open(tester, roster);
    await tester.tap(find.text('کەریم'));
    await tester.pumpAndSettle();
    expect(find.text('هاتووە، مۆبایلەکەی کار ناکات'), findsOneWidget);
    await tester.tap(find.text('ئامادەنەبوو'));
    await tester.pumpAndSettle();
    expect(find.text('ناردن  •  0 ئامادەنەبوون لە 2، لەگەڵ 1 خاوەن ئەپ'), findsOneWidget, reason: 'he is not one of the list\'s two');

    // دووبارە: لادەبرێت
    await tester.tap(find.text('کەریم'));
    await tester.pumpAndSettle();
    expect(find.text('ناردن  •  0 ئامادەنەبوون لە 2'), findsOneWidget);

    // هاتووە: داواکە بۆ سەرپەرشتیار، بەبێ ئەوەی بڵێت کاتی ناردن تەواو بووە
    await tester.tap(find.text('کەریم'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('هاتووە، مۆبایلەکەی کار ناکات'));
    await tester.pumpAndSettle();
    expect(find.text('مۆبایلەکەی کار ناکات'), findsOneWidget, reason: 'a ready reason');
    expect(find.textContaining('دوگمەی دەستپێکردنی کاری دانەگرتووە'), findsOneWidget);
    expect(find.textContaining('کاتی ناردن تەواو بووە'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('someone who pressed the button but is not here', (tester) async {
    await open(tester, roster);
    await tester.tap(find.text('ئەحمەد'));
    await tester.pumpAndSettle();
    expect(find.text('ئەحمەد ئامادەنەبووە؟'), findsOneWidget);
    expect(find.text('هاتووە، مۆبایلەکەی کار ناکات'), findsNothing);
    await tester.tap(find.text('ئامادەنەبوو'));
    await tester.pumpAndSettle();
    expect(find.textContaining('لەگەڵ 1 خاوەن ئەپ'), findsOneWidget);
  });

  testWidgets('the admin changes an automatic absence at once', (tester) async {
    final old = DutyReviewApi.set;
    addTearDown(() => DutyReviewApi.set = old);
    final sent = <String>[];
    DutyReviewApi.set = ({required workerId, required shift, required date, verdict}) async {
      sent.add('$workerId/$shift/$verdict');
      return 'ok';
    };
    await open(tester, admin: true, const [
      AttRosterEntry(workerId: 2, name: 'کەریم', present: false, absentNote: 'دوگمەی دەستپێکردنی کاری دانەگرت', phoneState: 'ready'),
      AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false, phoneState: 'no_phone'),
    ]);
    expect(find.text('1 لە 2 هاتوون  •  1 نەهاتوون'), findsOneWidget);
    await tester.tap(find.text('کەریم'));
    await tester.pumpAndSettle();
    expect(find.text('کەریم ئامادە بووە؟'), findsOneWidget);
    await tester.tap(find.text('ئامادە بوو'));
    await tester.pumpAndSettle();
    expect(sent, ['2/morning/present']);
    expect(find.text('2 لە 2 هاتوون  •  0 نەهاتوون'), findsOneWidget);
    expect(find.textContaining('ئامادە — بەبێ دوگمە', findRichText: true), findsOneWidget, reason: 'not «waiting for the button»');
    expect(tester.takeException(), isNull);
  });

  testWidgets('without the automatic switch the list says why somebody cannot start', (tester) async {
    await open(tester, roster, auto: false);
    expect(find.textContaining('وێنەی سەرەکی نییە', findRichText: true), findsOneWidget);
    expect(find.textContaining('بێ مۆبایل', findRichText: true), findsOneWidget);
    expect(find.text('بێ ئەپ 2'), findsOneWidget);
  });

  test('labels', () {
    expect([for (final s in [null, 'no_phone', 'no_account', 'no_login', 'no_photo', 'ready']) noAppLabel(s).$1],
        ['بێ مۆبایل', 'بێ مۆبایل', 'ئەکاونتی نییە', 'نەچووەتە ژوورەوەی ئەپ', 'وێنەی سەرەکی نییە', 'ئەمجارە بە لیست']);
  });
}
