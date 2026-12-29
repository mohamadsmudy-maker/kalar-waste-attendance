// test/leave_checker_test.dart
//
// 🏖 مۆڵەت بە ڕێگەی چاودێر: چاودێر داواکاری تیمەکەی دەنێرێت بۆ سەرپەرشتیار؛
// سەرپەرشتیار مۆڵەتی زیادە لە سنووری مانگ دەبینێت.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/leaves_tab.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';

Leave _leave(int id, String status, {bool extra = false, String checkedBy = ''}) => Leave(
      id: id,
      workerId: id,
      from: DateTime(2027, 1, 5),
      to: DateTime(2027, 1, 6),
      kind: 'sick',
      status: status,
      note: 'نەخۆشم',
      workerName: 'کرێکار $id',
      team: 'street',
      requestedByName: 'کرێکار $id',
      extra: extra,
      checkedBy: checkedBy,
    );

Future<void> _show(WidgetTester tester, {required bool checker}) async {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: LeavesTab(
          teams: const [AttTeam(key: 'street', name: 'جادە')],
          shifts: const [AttShift(key: 'morning', name: 'بەیانیان')],
          checker: checker,
        ),
      ),
    ),
  ));
  await tester.pumpAndSettle();
}

void main() {
  tearDown(() => debugLeavesLoader = null);

  test('a leave reads its new fields', () {
    final l = Leave.fromMap({
      'id': 1, 'worker_id': 2, 'from_date': '2027-01-05', 'to_date': '2027-01-05', 'kind': 'sick', 'status': 'waiting',
      'extra': true, 'checked_by': 'چاودێر', 'check_note': 'ڕاستە',
    });
    expect(l.extra, isTrue);
    expect(l.checkedBy, 'چاودێر');
    expect(l.checkNote, 'ڕاستە');
    expect(l.open, isTrue);
  });

  testWidgets('the team supervisor passes requests on', (tester) async {
    debugLeavesLoader = (_) async => [_leave(1, 'waiting'), _leave(2, 'pending', checkedBy: 'چاودێری جادە')];
    await _show(tester, checker: true);
    expect(tester.takeException(), isNull);
    expect(find.text('ناردن بۆ سەرپەرشتیار'), findsOneWidget, reason: 'only the waiting one');
    expect(find.text('چاوەڕوانی چاودێر'), findsOneWidget);
    expect(find.text('چاوەڕوانی سەرپەرشتیار'), findsOneWidget);
    expect(find.textContaining('چاودێر: چاودێری جادە ناردی بۆ سەرپەرشتیار'), findsOneWidget);
    expect(find.text('هەڵوەشاندنەوە'), findsNothing);
  });

  testWidgets('the admin decides, and sees an extra leave', (tester) async {
    debugLeavesLoader = (_) async => [_leave(3, 'pending', extra: true, checkedBy: 'چاودێری جادە')];
    await _show(tester, checker: false);
    expect(tester.takeException(), isNull);
    expect(find.text('پەسەندکردن'), findsOneWidget);
    expect(find.textContaining('زیادە لە سنووری مۆڵەتی مانگ'), findsOneWidget);
    await tester.tap(find.text('پەسەندکردن'));
    await tester.pumpAndSettle();
    expect(find.textContaining('هۆکار (پێویستە'), findsOneWidget, reason: 'an extra leave needs a reason');
  });
}
