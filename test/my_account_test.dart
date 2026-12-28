// test/my_account_test.dart
//
// 🧾 کارمەند هۆکاری هەر ڕۆژێکی بێ پارە و هەر لێبڕینێک دەبینێت (هۆکار، تۆمارکەر، شوێن).
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker/my_fines_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/my_items_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';

void main() {
  testWidgets('worker sees why each day and each fine was deducted', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    MyMonth.loader = (m) async => MyMonth(
          m,
          workerId: 1,
          rows: [
            AttReportRow.fromMap({
              'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'shift': 'morning',
              'monthly_salary': 300000, 'days_present': 5, 'days_absent': 2, 'days_leave': 0,
              'absence_deduction': 20000, 'deductions': 5000, 'overtime': 0, 'net': 275000,
            }),
          ],
          adjustments: [
            AttAdjustment.fromMap({
              'id': 1, 'worker_id': 1, 'kind': 'deduction', 'amount': 5000, 'work_date': '2026-12-07',
              'note': 'لە شەقامی سەرەکی', 'created_by_name': 'دلێر', 'fine_reasons': {'title': 'هێلەک لەبەر نەکردن'},
              'lat': 34.63, 'lng': 45.32,
            }),
          ],
          unpaid: [
            UnpaidDay(DateTime(2026, 12, 8), 'morning', note: 'زوو ڕۆیشتەوە'),
            UnpaidDay(DateTime(2026, 12, 6), 'morning', absent: false),
          ],
        );
    addTearDown(() => MyMonth.loader = null);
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
    // 🧩 بەشەکان کارتی بچووکن؛ وردەکارییەکان لە ئەکاونتدا نین
    expect(find.text('هۆکار: زوو ڕۆیشتەوە'), findsNothing, reason: 'details live on their own page');
    expect(find.text('وردەکاری مووچە'), findsOneWidget);
    expect(find.text('1 ئامادەنەبوو • 1 تۆمار نەکراو'), findsOneWidget);
    await t.tap(find.byKey(const Key('hub-unpaid')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('page-unpaid')), findsOneWidget);
    expect(find.text('ڕۆژانی بێ پارە (2)'), findsOneWidget);
    expect(find.text('هۆکار: زوو ڕۆیشتەوە'), findsOneWidget);
    expect(find.textContaining('ئامادەبوون تۆمار نەکراوە'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hub-salary')));
    await t.pumpAndSettle();
    expect(find.text('مووچەی مانگانە'), findsOneWidget);
    expect(find.text('300,000 د.'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('hub-leaves')));
    await t.pumpAndSettle();
    expect(find.text('هیچ مۆڵەتێک نییە'), findsOneWidget);
    await t.pageBack();
    await t.pumpAndSettle();
    // ➖ لێبڕینەکان: کارتێکی کورت، بە دەستلێدان پەڕەکەی دەکرێتەوە
    expect(find.text('1 لێبڕین • −5,000'), findsOneWidget);
    expect(find.text('هێلەک لەبەر نەکردن'), findsNothing, reason: 'not the whole list in the account');
    // 📦 کەرەستەکانی مەخزەن لە ئەکاونتەکەی خۆیدا
    expect(find.text('کەرەستەکانم'), findsOneWidget);
    expect(find.text('4 دانە لای خۆتە • 2 جۆر'), findsOneWidget, reason: 'a short summary, not the whole list');
    expect(find.text('1 نوێ'), findsOneWidget, reason: 'item given today is marked new');
    expect(find.text('حاوێ'), findsNothing);
    // 🗓 ڕۆژژمێری مانگ لە پەڕەی خۆیدا
    expect(find.text('ڕۆژەکانی مانگ'), findsOneWidget);
    await t.tap(find.byKey(const Key('hub-calendar')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('page-calendar')), findsOneWidget);
    expect(find.text('ش'), findsOneWidget, reason: 'the month grid is on the calendar page');
    await t.pageBack();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('my-fines-tile')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('fine-1')), matching: find.text('هێلەک لەبەر نەکردن')),
        findsOneWidget);
    await t.tap(find.byKey(const Key('fine-1')));
    await t.pumpAndSettle();
    expect(find.descendant(of: find.byKey(const Key('fine-sheet')), matching: find.text('دلێر')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('fine-sheet')), matching: find.text('لە شەقامی سەرەکی')),
        findsOneWidget);
    expect(find.byKey(const ValueKey('fine-map')), findsOneWidget, reason: 'the place of the fine is shown');
  });

  testWidgets('my items page: list by month, filters and the details window', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final items = [
      Equipment(id: 1, item: 'حاوێ', givenOn: DateTime(2026, 12, 11), createdBy: 'کاروان'),
      Equipment(id: 2, item: 'هێلەک', qty: 3, givenOn: DateTime(2026, 12, 1)),
      Equipment(id: 3, item: 'گسک', givenOn: DateTime(2026, 11, 1), returnedOn: DateTime(2026, 11, 20)),
      Equipment(id: 4, item: 'گسک', givenOn: DateTime(2026, 11, 20), returnedOn: DateTime(2026, 12, 5),
          note: 'شکاوە، گۆڕدرایەوە'),
      Equipment(id: 5, item: 'گسک', givenOn: DateTime(2026, 12, 5), createdBy: 'دلێر'),
    ];
    await t.pumpWidget(MaterialApp(home: MyItemsScreen(items: items, today: DateTime(2026, 12, 12))));
    await t.pumpAndSettle();
    expect(find.text('کانوونی یەکەم 2026'), findsOneWidget);
    expect(find.text('تشرینی دووەم 2026'), findsOneWidget);
    expect(find.text('5 تۆمار • 7 دانە'), findsOneWidget);
    await t.tap(find.byKey(const Key('st-have')));
    await t.pumpAndSettle();
    expect(find.text('3 تۆمار • 5 دانە'), findsOneWidget, reason: 'only what is still with me');
    expect(find.text('تشرینی دووەم 2026'), findsNothing);
    await t.tap(find.byKey(const Key('st-back')));
    await t.pumpAndSettle();
    expect(find.text('2 تۆمار • 2 دانە'), findsOneWidget);
    expect(find.text('گۆڕدرایەوە'), findsOneWidget, reason: 'a swapped item is told apart from a returned one');
    await t.tap(find.byKey(const Key('items-clear')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('it-گسک')));
    await t.pumpAndSettle();
    expect(find.text('3 تۆمار • 3 دانە'), findsOneWidget, reason: 'filter by item');
    await t.enterText(find.byKey(const Key('items-search')), 'دلێر');
    await t.pumpAndSettle();
    expect(find.text('1 تۆمار • 1 دانە'), findsOneWidget, reason: 'search by who gave it');
    await t.tap(find.byKey(const Key('item-5')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('item-sheet')), findsOneWidget);
    expect(find.descendant(of: find.byKey(const Key('item-sheet')), matching: find.textContaining('7 ڕۆژ لەمەوبەر')),
        findsOneWidget);
    expect(find.text('3 جار وەرتگرتووە • کۆی 3 دانە\nپێش ئەمە: 20/11/2026 (15 ڕۆژ پێشتر)'), findsOneWidget);
  });

  testWidgets('my fines page: totals, filters, months and reasons', (t) async {
    t.view.physicalSize = const Size(800, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    AttAdjustment adj(int id, String kind, num amount, int day, String reason, {String status = 'approved'}) =>
        AttAdjustment(id: id, workerId: 1, kind: kind, amount: amount, date: DateTime(2026, 12, day),
            reason: reason, status: status, createdBy: 'محەمەد');
    final items = [
      adj(1, 'deduction', 5000, 12, 'کەم و کوڕی کار'),
      adj(2, 'deduction', 5000, 12, 'هێلەک لەبەر نەکردن'),
      adj(3, 'deduction', 5000, 3, 'هێلەک لەبەر نەکردن'),
      adj(4, 'overtime', 10000, 5, ''),
      adj(5, 'deduction', 5000, 6, 'دواکەوتن', status: 'pending'),
    ];
    DateTime? asked;
    await t.pumpWidget(MaterialApp(
      home: MyFinesScreen(
        month: DateTime(2026, 12),
        items: items,
        today: DateTime(2026, 12, 12),
        loader: (m) async {
          asked = m;
          return const [];
        },
      ),
    ));
    await t.pumpAndSettle();
    expect(find.text('−5,000 دینار'), findsOneWidget, reason: '10,000 overtime − 15,000 fines; pending not counted');
    expect(find.text('5 تۆمار'), findsOneWidget);
    await t.tap(find.byKey(const Key('k-ded')));
    await t.pumpAndSettle();
    expect(find.text('4 تۆمار'), findsOneWidget);
    await t.tap(find.byKey(const Key('r-هێلەک لەبەر نەکردن')));
    await t.pumpAndSettle();
    expect(find.text('2 تۆمار'), findsOneWidget, reason: 'filter by reason');
    await t.tap(find.byKey(const Key('fine-2')));
    await t.pumpAndSettle();
    expect(find.textContaining('لەم مانگەدا 2 جار'), findsOneWidget);
    Navigator.of(t.element(find.byKey(const Key('fine-sheet')))).pop();
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('k-ot')));
    await t.pumpAndSettle();
    expect(find.text('1 تۆمار'), findsOneWidget);
    await t.tap(find.byTooltip('مانگی پێشوو'));
    await t.pumpAndSettle();
    expect(asked, DateTime(2026, 11));
    expect(find.text('لەم مانگەدا هیچ لێبڕین و ئیزافییەک نییە'), findsOneWidget);
  });

  // پوختە بۆ نزیکترین 250 دینار خڕ دەکرێتەوە: 16 ڕۆژ لە 400,000 = 213,333 ← 213,250
  testWidgets('the rounded net: every line adds up, and rounding is never called absence', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    addTearDown(() => MyMonth.loader = null);
    WorkerHome.itemsLoader = () async => const [];
    addTearDown(() => WorkerHome.itemsLoader = null);
    const me = AppUser(
      id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد',
      workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:00', end: '13:00')],
    );
    Future<void> open(Map<String, dynamic> row) async {
      MyMonth.loader = (_) async => MyMonth(DateTime(2026, 9), workerId: 1, rows: [
            AttReportRow.fromMap({
              'worker_id': 1, 'name': 'ئەحمەد', 'team': 'street', 'shift': 'morning', 'monthly_salary': 400000,
              'days_present': 26, 'days_absent': 0, 'days_leave': 0, 'absence_deduction': 0, 'deductions': 0, 'overtime': 0,
              ...row,
            }),
          ]);
      await t.pumpWidget(MaterialApp(key: UniqueKey(), home: const MyAccountScreen(me: me)));
      await t.pump();
      await t.pump();
      await t.tap(find.byKey(const Key('hub-salary')));
      await t.pumpAndSettle();
    }

    final page = find.byKey(const Key('page-salary'));
    Finder on(String s) => find.descendant(of: page, matching: find.textContaining(s));

    await open({'days_present': 13, 'days_absent': 14, 'absence_deduction': 186750, 'net': 213250});
    expect(on('لێبڕینی ڕۆژانی بێ پارە'), findsOneWidget);
    expect(on('−186,750 د.'), findsOneWidget);
    expect(on('213,250 د.'), findsOneWidget);
    expect(on('خڕکردنەوە'), findsNothing);
    expect(on('بۆ نزیکترین 250 دینار خڕ دەکرێتەوە'), findsOneWidget);

    await open({'overtime': 13333, 'absence_deduction': 83, 'net': 413250});
    expect(on('لێبڕینی ڕۆژانی بێ پارە'), findsNothing, reason: 'he was never absent');
    expect(on('خڕکردنەوە'), findsOneWidget);
    expect(on('−83 د.'), findsOneWidget);
    expect(on('+13,333 د.'), findsOneWidget);

    await open({'deductions': 6600, 'absence_deduction': -100, 'net': 393500});
    expect(on('+100 د.'), findsOneWidget, reason: '393,400 goes up to 393,500');

    // مووچەی دۆلاری: خڕ ناکرێتەوە
    await open({'monthly_salary': 504750, 'salary_usd': 300, 'net': 504750});
    expect(on('÷ 30'), findsOneWidget);
    expect(on('250 دینار'), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('days without a list: one line per run of days, newest first', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    MyMonth.loader = (_) async => MyMonth(DateTime(2026, 9), workerId: 1, rows: const [], unpaid: [
          for (final d in [1, 2, 3, 5, 6, 7, 8, 9, 10, 21, 22, 15]) UnpaidDay(DateTime(2026, 9, d), 'morning', absent: false),
        ]);
    addTearDown(() => MyMonth.loader = null);
    WorkerHome.itemsLoader = () async => const [];
    addTearDown(() => WorkerHome.itemsLoader = null);
    const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'ئەحمەد',
        workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:00', end: '13:00')]);
    await t.pumpWidget(const MaterialApp(home: MyAccountScreen(me: me)));
    await t.pump();
    await t.pump();
    await t.tap(find.byKey(const Key('hub-unpaid')));
    await t.pumpAndSettle();
    final runs = find.byKey(const Key('missing-runs'));
    List<String> texts() => [
          for (final e in find.descendant(of: runs, matching: find.byType(Text)).evaluate()) (e.widget as Text).data ?? '',
        ];
    expect(texts(), [
      '21 – 22 ئەیلوول', 'دووشەممە تا سێشەممە', '2 ڕۆژ',
      '15 ئەیلوول', 'سێشەممە', '1 ڕۆژ',
      '5 – 10 ئەیلوول', 'شەممە تا پێنجشەممە', '6 ڕۆژ',
      '1 – 3 ئەیلوول', 'سێشەممە تا پێنجشەممە', '3 ڕۆژ',
    ]);
    expect(find.text('12 ڕۆژ: ئامادەبوون تۆمار نەکراوە'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
