import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/shift_work_entry_screen.dart';
import 'package:kalar_waste_attendance/screens/admin/shift_work_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/ops_service.dart' show Vehicle;
import 'package:kalar_waste_attendance/services/payroll_excel.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';
import 'package:kalar_waste_attendance/services/shift_work.dart';
import 'package:kalar_waste_attendance/widgets/pro_frame.dart';

final _today = DateTime(2026, 12, 22); // سێشەممە

ShiftEntry _entry(int id, int worker, String name, int day,
        {String shift = 'evening', String title = 'ژینگەپارێز سەر گڵابە', num salary = 210000, bool auto = false}) =>
    ShiftEntry(
        id: id, workerId: worker, name: name, date: DateTime(2026, 12, day), shift: shift, title: title, salary: salary, auto: auto);

class _Fake extends ShiftWorkService {
  _Fake({this.rows = const [], this.closed = false});

  final List<ShiftEntry> rows;
  final bool closed;
  final deleted = <int>[];
  final saved = <Map<String, Object?>>[];

  @override
  Future<ShiftMonth> month(DateTime m) async {
    final r = [for (final e in rows) if (e.date.year == m.year && e.date.month == m.month && !deleted.contains(e.id)) e];
    return ShiftMonth(rows: r, closed: closed, money: ShiftMonth(rows: r).totals.fold<num>(0, (a, t) => a + t.money));
  }

  @override
  Future<List<WorkKind>> kinds() async => const [
        WorkKind(id: 1, shift: 'evening', name: 'گەڵابە', driverTitle: 'شۆفێر گڵابە', workerTitle: 'ژینگەپارێز سەر گڵابە',
            workerSalary: 210000),
        WorkKind(id: 2, shift: 'evening', name: 'تەنکەر', driverTitle: 'شۆفێر تەنکەر', workerTitle: 'ژینگەپارێز سەر تەنکەر'),
        WorkKind(id: 3, shift: 'morning', name: 'کابیسە', driverTitle: 'شۆفێر کابیسە', workerTitle: 'ژینگەپارێز سەر کابیسە',
            driverSalary: 400000, workerSalary: 380000),
      ];

  @override
  Future<List<ShiftPerson>> people(String shift, List<DateTime> dates) async => [
        ShiftPerson(
          id: 10,
          name: 'ئارام',
          job: 'driver',
          salary: shift == 'morning' ? 400000 : null,
          busy: [for (final d in dates) if (d.day == 20) (d, 'شۆفێر تەنکەر')],
        ),
        ShiftPerson(id: 11, name: 'بەختیار', salary: shift == 'morning' ? 330000 : null),
      ];

  @override
  Future<ShiftSaved> save({
    required List<DateTime> dates,
    required String shift,
    required List<ShiftItem> items,
    int? kindId,
    int? vehicleId,
    String note = '',
  }) async {
    saved.add({
      'dates': dates,
      'shift': shift,
      'kind': kindId,
      'vehicle': vehicleId,
      'note': note,
      'items': [for (final i in items) i.toJson()],
    });
    return ShiftSaved('ok', saved: dates.length * items.length);
  }

  @override
  Future<String> delete(List<int> ids) async {
    deleted.addAll(ids);
    return 'ok';
  }

  @override
  Future<List<Vehicle>> vehicles() async => const [Vehicle(id: 5, name: 'گەڵابە ٢', plate: '4321')];
}

Future<void> _pump(WidgetTester tester, Widget screen, {Size size = const Size(400, 850)}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    builder: (_, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
    home: screen,
  ));
  await tester.pumpAndSettle();
}

Finder _day(int d) => find.byKey(ValueKey('day-2026-12-$d'));

/// لیستی پەڕەکە (ڕیزی فلتەرەکانیش لە مۆبایلدا ڕادەکێشرێت)
final _page = find.byType(Scrollable).first;

/// لە شاشەی مۆبایلدا دەبێت خانەکە بگەیەنرێتە ناو شاشە
Future<void> _tapShown(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  test('pay is rounded to 250 like the company list', () {
    expect(shiftPay(380000, 4), 50750);
    expect(shiftPay(380000, 1), 12750);
    expect(shiftPay(400000, 13), 173250);
    expect(shiftPay(210000, 4), 28000);
    expect(shiftPay(330000, 31), 330000); // زیاتر لە ٣٠ ناژمێردرێت
  });

  test('money fields accept Kurdish digits and reject nonsense', () {
    expect(parseMoney('٣٨٠٠٠٠'), 380000);
    expect(parseMoney('۴۰۰,۰۰۰'), 400000);
    expect(parseMoney('210 000'), 210000);
    expect(parseMoney(''), isNull);
    expect(parseMoney('0'), isNull);
    expect(parseMoney('abc'), isNull);
    expect(parseMoney('99999999'), isNull);
  });

  test('one person with several rows becomes one line in the person report', () {
    PayrollRow row(String shift, String title, int days, num net, num salary) => PayrollRow(
        workerId: 7, name: 'ئارام', job: 'worker', shift: shift, title: title, workDays: days, net: net, monthlySalary: salary);
    final r = PayrollRow.combine([
      row('morning', 'ژینگەپارێز سەر کابیسە', 4, 50750, 380000), // ئیشی شەفت
      row('morning', 'ژینگەپارێز', 26, 286000, 330000),
      row('evening', 'ژینگەپارێز سەر گڵابە', 6, 42000, 210000),
    ])!;
    expect([r.title, r.workDays, r.net], ['ژینگەپارێز', 30, 378750]);
    expect(PayrollRow.combine(const []), isNull);
  });

  testWidgets('the worker sees the moved days and the other work apart', (tester) async {
    await tester.binding.setSurfaceSize(const Size(412, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    AttReportRow row(Map<String, dynamic> m) => AttReportRow.fromMap(
        {'worker_id': 1, 'name': 'ئارام', 'team': 'street', 'days_leave': 0, 'deductions': 0, 'overtime': 0, ...m});
    MyMonth.loader = (m) async => MyMonth(
          m,
          workerId: 1,
          rows: [
            row({'shift': 'morning', 'monthly_salary': 286000, 'rate': 330000, 'paid_days': 26, 'moved_days': 4,
                'days_present': 20, 'days_absent': 0, 'absence_deduction': 0, 'net': 286000}),
            row({'shift': 'morning', 'monthly_salary': 50750, 'rate': 380000, 'paid_days': 4, 'moved_days': 0,
                'work_title': 'ژینگەپارێز سەر کابیسە', 'days_present': 4, 'days_absent': 0, 'absence_deduction': 0, 'net': 50750}),
            // شەفتی ئێوارانی چەند ڕۆژێک کە لابراوە
            row({'shift': 'evening', 'active': false, 'monthly_salary': 210000, 'rate': 210000, 'paid_days': 7, 'moved_days': 0,
                'days_present': 6, 'days_absent': 23, 'absence_deduction': 161000, 'net': 49000}),
          ],
        );
    addTearDown(() => MyMonth.loader = null);
    WorkerHome.itemsLoader = () async => const <Equipment>[];
    addTearDown(() => WorkerHome.itemsLoader = null);
    const me = AppUser(id: 'u', role: 'worker', workerId: 1, workerName: 'ئارام',
        workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:00', end: '13:00')]);
    // مانگی پێشوو: ژمارەکان بە ڕۆژی ئەمڕۆوە بەستراو نین
    await tester.pumpWidget(const MaterialApp(home: MyAccountScreen(me: me)));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('مانگی پێشوو'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('hub-salary')));
    await tester.pumpAndSettle();
    expect(find.text('بەیانیان — ژینگەپارێز سەر کابیسە'), findsOneWidget);
    expect(find.text('ڕۆژانی شوێنی تر (بە جیا)'), findsOneWidget);
    expect(find.text('380,000 د.'), findsOneWidget);
    // هەر بەشێک دوو جار: لە پوختەی سەرەوە (بەشەکان و کۆیان) و لە کارتی خۆیدا
    final parts = find.byKey(const Key('salary-split'));
    for (final money in ['286,000 د.', '50,750 د.', '49,000 د.']) {
      expect(find.descendant(of: parts, matching: find.text(money)), findsOneWidget);
      expect(find.text(money), findsAtLeastNWidgets(2));
    }
    expect(find.descendant(of: parts, matching: find.text('385,750 د.')), findsOneWidget, reason: 'the total of the parts');
    expect(find.text('ئێواران — ئەم شەفتەت نەماوە'), findsOneWidget);
    expect(find.text('23'), findsNothing, reason: 'the days after the shift ended are not absences');
    expect(tester.takeException(), isNull);
  });

  test('entries become payroll rows per person, title and rate', () {
    final m = ShiftMonth(rows: [
      _entry(1, 11, 'بەختیار', 2),
      _entry(2, 11, 'بەختیار', 1),
      _entry(3, 11, 'بەختیار', 3, title: 'ژینگەپارێز سەر تەنکەر', salary: 330000),
    ]);
    expect([for (final t in m.totals) '${t.title} ${t.days.map((d) => d.day).join(',')} ${t.money}'], [
      'ژینگەپارێز سەر تەنکەر 3 11000',
      'ژینگەپارێز سەر گڵابە 1,2 14000',
    ]);
  });

  testWidgets('empty month explains both uses', (tester) async {
    await _pump(tester, ShiftWorkScreen(service: _Fake(), today: _today));
    expect(find.text('لەم مانگەدا هیچ تۆمار نەکراوە'), findsOneWidget);
    expect(find.text('ئێوارانی لە ناکاو'), findsOneWidget);
    expect(find.byKey(const ValueKey('shift-add')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('days, people and delete', (tester) async {
    final fake = _Fake(rows: [
      _entry(1, 10, 'ئارام', 20, title: 'شۆفێر گڵابە', salary: 400000),
      _entry(2, 11, 'بەختیار', 20),
      _entry(3, 11, 'بەختیار', 21),
      _entry(4, 11, 'بەختیار', 21, shift: 'morning', title: 'ژینگەپارێز سەر کابیسە', salary: 380000),
    ]);
    await _pump(tester, ShiftWorkScreen(service: fake, today: _today));
    // 13,250 (400,000 ÷ 30) + 14,000 (2 × 210,000 ÷ 30) + 12,750
    expect(tester.widget<Text>(find.byKey(const ValueKey('shift-money'))).data, contains('40,000'));
    await tester.scrollUntilVisible(find.byKey(const ValueKey('shift-chip-4')), 200, scrollable: _page);

    await _tapShown(tester, find.text('کەس بە کەس'));
    expect(find.textContaining('2 ڕۆژ × 210,000 ÷ 30 = 14,000'), findsOneWidget);
    expect(find.text('ڕۆژانی 20، 21'), findsOneWidget);

    await _tapShown(tester, find.text('ڕۆژ بە ڕۆژ'));
    await _tapShown(tester, find.widgetWithText(ProPill, 'ئێواران'));
    expect(find.byKey(const ValueKey('shift-chip-4')), findsNothing);
    final chip = find.byKey(const ValueKey('shift-chip-3'));
    await tester.scrollUntilVisible(chip, 200, scrollable: _page);
    await tester.tap(find.descendant(of: chip, matching: find.byTooltip('سڕینەوە')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'سڕینەوە'));
    await tester.pumpAndSettle();
    expect(fake.deleted, [3]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('substitutes from the attendance list are shown apart and cannot be deleted', (tester) async {
    const title = 'ژینگەپارێز سەر کابیسە';
    final fake = _Fake(rows: [
      _entry(-1, 11, 'بەختیار', 20, shift: 'morning', title: title, salary: 380000, auto: true),
      _entry(-2, 12, 'دلێر', 20, shift: 'morning', title: title, salary: 380000, auto: true),
      _entry(7, 10, 'ئارام', 20, shift: 'morning', title: title, salary: 380000),
    ]);
    await _pump(tester, ShiftWorkScreen(service: fake, today: _today));
    final chip = find.byKey(const ValueKey('shift-chip--1'));
    await tester.scrollUntilVisible(chip, 200, scrollable: _page);
    expect(find.text('جێگرەوە'), findsOneWidget, reason: 'one tag for the substitutes\' own card');
    expect(tester.widget<InputChip>(chip).onDeleted, isNull);
    expect(tester.widget<InputChip>(find.byKey(const ValueKey('shift-chip-7'))).onDeleted, isNotNull);
    expect(find.byTooltip('سڕینەوەی هەموویان'), findsNothing);
    await _tapShown(tester, chip);
    expect(find.textContaining('خۆکار لە لیستی ئامادەبوونەوە هاتووە'), findsOneWidget);
    await tester.tapAt(const Offset(5, 5));
    await tester.pumpAndSettle();
    await _tapShown(tester, find.text('کەس بە کەس'));
    expect(find.textContaining('$title (جێگرەوە) — 1 ڕۆژ'), findsNWidgets(2));
    expect(find.textContaining('$title — 1 ڕۆژ'), findsOneWidget);
    expect(fake.deleted, isEmpty);
    expect(tester.takeException(), isNull);
  });

  test('the server marks substitutes', () {
    Map<String, dynamic> row(int id, [bool? auto]) => {
          'id': id, 'worker_id': 1, 'name': 'x', 'date': '2026-12-05', 'shift': 'morning', 'title': 't', 'salary': 380000,
          'auto': ?auto,
        };
    final m = ShiftMonth.fromMap({'rows': [row(-1, true), row(4, false), row(5)]});
    expect([for (final r in m.rows) r.auto], [true, false, false], reason: 'an older server has no such field');
    expect(m.totals.length, 2);
  });

  testWidgets('a closed month is read only', (tester) async {
    await _pump(tester, ShiftWorkScreen(service: _Fake(rows: [_entry(1, 11, 'بەختیار', 2)], closed: true), today: _today));
    expect(find.textContaining('مانگەکە داخراوە'), findsOneWidget);
    expect(find.byKey(const ValueKey('shift-add')), findsNothing);
    final chip = find.byKey(const ValueKey('shift-chip-1'));
    await tester.scrollUntilVisible(chip, 200, scrollable: _page);
    expect(tester.widget<InputChip>(chip).onDeleted, isNull);
  });

  testWidgets('recording an emergency evening', (tester) async {
    final fake = _Fake();
    // بەرز: هەموو هەنگاوەکان پێکەوە دروست دەبن
    await _pump(tester, ShiftWorkScreen(service: fake, today: _today), size: const Size(420, 2000));
    await tester.tap(find.byKey(const ValueKey('shift-add')));
    await tester.pumpAndSettle();

    // بنەڕەت: ئێواران + گەڵابە، نرخی کرێکار پێشنیارکراوە
    expect(tester.widget<ChoiceChip>(find.byKey(const ValueKey('kind-1'))).selected, isTrue);
    expect(tester.widget<TextField>(find.byKey(const ValueKey('rate-worker'))).controller!.text, '210000');
    FilledButton save() => tester.widget<FilledButton>(find.byKey(const ValueKey('save')));
    expect(save().onPressed, isNull);
    expect(find.text('ڕۆژ هەڵبژێرە'), findsOneWidget);

    await _tapShown(tester, _day(20));
    await _tapShown(tester, _day(21));
    expect(tester.widget<InkWell>(_day(23)).onTap, isNull); // داهاتوو
    final below = tester.getTopLeft(find.byKey(const ValueKey('person-10'))).dy;
    await _tapShown(tester, find.byKey(const ValueKey('person-11')));
    // هەڵبژاردن ڕیزبەندییەکە ناگۆڕێت
    expect(tester.getTopLeft(find.byKey(const ValueKey('person-10'))).dy, below);
    expect(tester.getTopLeft(find.byKey(const ValueKey('person-11'))).dy, greaterThan(below));
    await _tapShown(tester, find.widgetWithText(ChoiceChip, 'هەڵبژێردراو (1)'));
    expect(find.byKey(const ValueKey('person-10')), findsNothing);
    await _tapShown(tester, find.widgetWithText(ChoiceChip, 'هەموو'));
    expect(save().onPressed, isNotNull);
    await _tapShown(tester, find.byKey(const ValueKey('person-10'))); // شۆفێر: نرخی نییە
    expect(save().onPressed, isNull);
    expect(find.text('نرخی مانگانە بنووسە'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('rate-driver')), '400000');
    await tester.pumpAndSettle();
    // 26,750 (400,000 × 2 ÷ 30) + 14,000
    expect(tester.widget<Text>(find.byKey(const ValueKey('estimate'))).data, contains('40,750'));

    await _tapShown(tester, find.byKey(const ValueKey('pick-vehicle')));
    await tester.tap(find.text('گەڵابە ٢ (4321)'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('save')));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 تۆماری کۆن دەگۆڕدرێت'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'تۆمار بکە'));
    await tester.pumpAndSettle();

    expect(find.byType(ShiftWorkEntryScreen), findsNothing);
    expect(fake.saved.single['shift'], 'evening');
    expect(fake.saved.single['kind'], 1);
    expect(fake.saved.single['vehicle'], 5);
    expect(fake.saved.single['dates'], [DateTime(2026, 12, 20), DateTime(2026, 12, 21)]);
    expect(fake.saved.single['items'], [
      {'worker_id': 11, 'job': 'worker', 'title': 'ژینگەپارێز سەر گڵابە', 'salary': 210000},
      {'worker_id': 10, 'job': 'driver', 'title': 'شۆفێر گڵابە', 'salary': 400000},
    ]);
    expect(tester.takeException(), isNull);
  });

  testWidgets('morning kinds, a custom rate and leaving without saving', (tester) async {
    await _pump(tester, ShiftWorkEntryScreen(service: _Fake(), today: _today, month: DateTime(2026, 12)),
        size: const Size(1300, 900));
    await tester.tap(find.text('بەیانیان'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(find.byKey(const ValueKey('rate-worker'))).controller!.text, '380000');
    await tester.tap(_day(1));
    await tester.tap(find.byKey(const ValueKey('person-11')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('rate-11')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '٣٦٠٠٠٠');
    await tester.tap(find.widgetWithText(FilledButton, 'باشە'));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(find.byKey(const ValueKey('estimate'))).data, contains('12,000'));
    expect(tester.takeException(), isNull);
  });
}
