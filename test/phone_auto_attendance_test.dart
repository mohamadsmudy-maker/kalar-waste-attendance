// test/phone_auto_attendance_test.dart
//
// قۆناغی ٢ + «خاوەن مۆبایل خۆی ئامادە دەبێت»: چاودێر تەنها بێ مۆبایلەکان دەنێرێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';

final roster = [
  AttRosterEntry(workerId: 1, name: 'ئەحمەد', startedAt: DateTime(2026, 11, 23, 5, 31)),
  const AttRosterEntry(workerId: 2, name: 'کەریم'),
  const AttRosterEntry(workerId: 3, name: 'سەلام', onLeave: true),
  const AttRosterEntry(workerId: 4, name: 'مام ڕەسوڵ', hasPhone: false),
  const AttRosterEntry(workerId: 5, name: 'حەمە', hasPhone: false),
];

void main() {
  testWidgets('phone workers are automatic, supervisor sends only the no-phone ones', (tester) async {
    FeatureService.current.value =
        const Features({'self_attendance': true, 'phone_auto_attendance': true});
    addTearDown(() => FeatureService.current.value = const Features());
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: AttendanceScreen(
        testData: (
          const [AttTeam(key: 'street', name: 'سەر جادە')],
          const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
          roster,
        ),
      ),
    ));
    await tester.pump();
    expect(find.text('بێ مۆبایل (2)'), findsOneWidget);
    expect(find.text('خاوەن مۆبایل (3)'), findsOneWidget);
    expect(find.textContaining('کە گەیشتە لات و دوگمەکەی داگرت ئامادە دەبێت', findRichText: true), findsOneWidget);
    expect(find.textContaining('ئامادە — خۆکار لە ئەپەوە', findRichText: true), findsOneWidget);
    expect(find.textContaining('سوورەکە وەک ئامادەنەبوون'), findsNothing);
    expect(find.textContaining('کەس ناکۆکن'), findsNothing);
    expect(find.text('ناردن  •  0 ئامادەنەبوون لە 2 بێ مۆبایل'), findsOneWidget);
    // لیستی هەمووان: هاتوو/نەهاتوو بۆ هەردوو بەش
    expect(find.text('3 لە 4 هاتوون  •  1 نەهاتوون'), findsOneWidget);
    expect(find.text('هاتوون 3'), findsOneWidget);
    expect(find.text('نەهاتوون 1'), findsOneWidget);
    expect(find.textContaining('«لێبڕین» هەڵبژێرە'), findsOneWidget);

    await tester.tap(find.text('مام ڕەسوڵ'));
    await tester.pump();
    expect(find.text('ناردن  •  1 ئامادەنەبوون لە 2 بێ مۆبایل'), findsOneWidget);
    expect(find.text('2 لە 4 هاتوون  •  2 نەهاتوون'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
