// test/worker_month_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker_month_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

List<DayStatus> fakeMonth(DateTime month) {
  final last = DateTime(month.year, month.month + 1, 0).day;
  return [
    for (var d = 1; d <= last; d++)
      DayStatus(
        day: DateTime(month.year, month.month, d),
        shift: 'morning',
        status: d % 7 == 0 ? 'none' : (d == 3 || d == 17 ? 'absent' : (d >= 10 && d <= 12 ? 'leave' : 'present')),
        endedEarly: d == 20,
        endReason: d == 20 ? 'sick' : null,
      ),
  ];
}

void main() {
  test('week starts on Saturday', () {
    expect(weekDays[weekIndex(DateTime(2026, 11, 21))], 'شەممە'); // 21/11/2026 شەممەیە
    expect(weekDays[weekIndex(DateTime(2026, 11, 27))], 'هەینی');
  });

  testWidgets('monthly calendar with colours and month navigation', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final asked = <DateTime>[];
    await tester.pumpWidget(MaterialApp(
      home: WorkerMonthScreen(
        workerId: 1,
        name: 'یاسین مەجید کەریم',
        teamName: 'سەر جادە',
        shifts: const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
        initialMonth: DateTime(2026, 11),
        loader: (id, m) async {
          asked.add(m);
          return fakeMonth(m);
        },
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('مانگی 11'), findsOneWidget);
    expect(find.text('ئامادەنەبوون 2'), findsOneWidget);
    expect(find.text('مۆڵەت 3'), findsOneWidget);
    expect(find.text('زوو ڕۆیشت 1'), findsOneWidget);
    expect(find.text('30'), findsOneWidget, reason: 'all days of November');

    await tester.tap(find.byIcon(Icons.chevron_left_rounded));
    await tester.pumpAndSettle();
    expect(find.text('مانگی 10'), findsOneWidget);
    expect(asked.last, DateTime(2026, 10));
    expect(find.text('31'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a Friday lost to an absent Saturday says why', (tester) async {
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final fri = DayStatus.fromMap(const {
      'day': '2026-11-20', 'shift': 'morning', 'status': 'absent', 'ended_early': false, 'end_reason': 'saturday', //
    });
    expect(fri.bySaturday, isTrue);
    await tester.pumpWidget(MaterialApp(
      home: WorkerMonthScreen(
        workerId: 1,
        name: 'کرێکاری یەک',
        teamName: 'سەر جادە',
        shifts: const [AttShift(key: 'morning', name: 'شەفتی بەیانیان')],
        initialMonth: DateTime(2026, 11),
        loader: (id, m) async => [
          for (var d = 1; d <= 30; d++)
            if (d == 20) fri else DayStatus(day: DateTime(2026, 11, d), shift: 'morning', status: d == 21 ? 'absent' : 'present'),
        ],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('ئامادەنەبوون 2'), findsOneWidget);
    expect(find.text('ئامادەنەبوون، چونکە شەممەی دوای نەهات'), findsOneWidget, reason: 'only the Friday');
    expect(find.textContaining('زوو ڕۆیشت 1'), findsNothing);
  });

  test('a Friday follows the Saturday after it: came or not', () {
    DayStatus day(String status, String? why) =>
        DayStatus.fromMap({'day': '2026-11-20', 'shift': 'morning', 'status': status, 'end_reason': why});
    expect(day('present', 'saturday').bySaturday, isTrue);
    expect(day('present', 'saturday').saturdayNote, 'شەممەی دوای هات');
    expect(day('absent', 'saturday').saturdayNote, 'شەممەی دوای نەهات');
    expect(day('present', null).bySaturday, isFalse);
    expect(day('absent', 'sick').bySaturday, isFalse);
  });
}
