// test/my_account_test.dart
//
// 🧾 کارمەند هۆکاری هەر ڕۆژێکی بێ پارە و هەر لێبڕینێک دەبینێت (هۆکار، تۆمارکەر، شوێن).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';

void main() {
  testWidgets('worker sees why each day and each fine was deducted', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    WorkerHome.accountLoader = (_) async => (
          [
            AttReportRow.fromMap({
              'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'shift': 'morning',
              'monthly_salary': 300000, 'days_present': 5, 'days_absent': 2, 'days_leave': 0,
              'absence_deduction': 20000, 'deductions': 5000, 'overtime': 0, 'net': 275000,
            }),
          ],
          [
            AttAdjustment.fromMap({
              'id': 1, 'worker_id': 1, 'kind': 'deduction', 'amount': 5000, 'work_date': '2026-12-07',
              'note': 'لە شەقامی سەرەکی', 'created_by_name': 'دلێر', 'fine_reasons': {'title': 'هێلەک لەبەر نەکردن'},
              'lat': 34.63, 'lng': 45.32,
            }),
          ],
          [
            UnpaidDay(DateTime(2026, 12, 8), 'morning', note: 'زوو ڕۆیشتەوە'),
            UnpaidDay(DateTime(2026, 12, 6), 'morning', absent: false),
          ],
          const <Leave>[],
        );
    addTearDown(() => WorkerHome.accountLoader = null);
    WorkerHome.itemsLoader = () async => [
          Equipment(id: 1, item: 'حاوێ', givenOn: DateTime.now(), createdBy: 'کاروان'),
          Equipment(id: 2, item: 'هێلەک', qty: 3, givenOn: DateTime(2026, 12, 1)),
          Equipment(id: 3, item: 'گسک', givenOn: DateTime(2026, 11, 1), returnedOn: DateTime(2026, 11, 20)),
        ];
    addTearDown(() => WorkerHome.itemsLoader = null);
    const me = AppUser(
      id: 'u',
      role: 'supervisor',
      workerId: 1,
      workerName: 'ئەحمەد',
      workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:00', end: '13:00')],
    );
    await t.pumpWidget(const MaterialApp(home: MyAccountScreen(me: me)));
    await t.pump();
    await t.pump();
    expect(find.text('مووچە و لێبڕینەکانم'), findsOneWidget);
    // مانگی ئێستا: مووچەی ڕۆژە تێپەڕیوە بە پارەکان + ئیزافی − لێبڕین
    final span = (DateTime.now().day - 1).clamp(0, 30);
    final paid = (span - 2).clamp(0, span);
    final earned = (10000 * paid) - 5000;
    expect(find.text('مووچەکەت تا ئەمڕۆ'), findsOneWidget);
    expect(find.text('${AttendanceService.money(earned)} دینار'), findsOneWidget);
    expect(find.text('ڕۆژانی بێ پارە (2)'), findsOneWidget);
    expect(find.text('هۆکار: زوو ڕۆیشتەوە'), findsOneWidget);
    expect(find.textContaining('ئامادەبوون تۆمار نەکراوە'), findsOneWidget);
    expect(find.text('هۆکار: هێلەک لەبەر نەکردن — لە شەقامی سەرەکی'), findsOneWidget);
    expect(find.textContaining('تۆمارکەر: دلێر'), findsOneWidget);
    expect(find.byKey(const ValueKey('fine-map')), findsOneWidget, reason: 'the place of the fine is shown');
    // 📦 کەرەستەکانی مەخزەن لە ئەکاونتەکەی خۆیدا
    expect(find.text('کەرەستەکانم'), findsOneWidget);
    expect(find.text('لای خۆتە: 4'), findsOneWidget);
    expect(find.text('حاوێ'), findsOneWidget);
    expect(find.text('نوێ'), findsOneWidget, reason: 'item given today is marked new');
    expect(find.textContaining('دەری کرد: کاروان'), findsOneWidget);
    expect(find.text('گسک'), findsNothing, reason: 'returned items are folded');
    await t.tap(find.text('گەڕێنراونەتەوە بۆ مەخزەن (1)'));
    await t.pump();
    expect(find.text('گسک'), findsOneWidget);
    // 🗓 ڕۆژژمێری مانگ
    expect(find.text('ڕۆژەکانی مانگ'), findsOneWidget);
  });
}
