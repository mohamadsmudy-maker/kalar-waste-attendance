import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/reports/people_report_screens.dart';
import 'package:kalar_waste_attendance/screens/reports/report_page.dart';
import 'package:kalar_waste_attendance/services/features.dart';
import 'package:kalar_waste_attendance/services/hub_pdf.dart';
import 'package:kalar_waste_attendance/services/people_reports.dart';
import 'package:kalar_waste_attendance/services/store_report.dart';
import 'package:kalar_waste_attendance/theme.dart';

final month = ReportRange.of(ReportSpan.month, DateTime(2026, 12, 18));

Map<String, dynamic> attData() => {
  'status': 'ok',
  'totals': {'present': 912, 'absent': 63, 'auto': 11, 'people': 219, 'days': 16},
  'prev': {'present': 880, 'absent': 100},
  'leave_days': 9, 'nodata': 3,
  'nodata_days': [
    {'d': '2026-12-21', 'team': 'ناوبازاڕ', 'shift': 'بەیانی'},
    {'d': '2026-12-21', 'team': 'ناوبازاڕ', 'shift': 'ئێواران'},
    {'d': '2026-12-19', 'team': 'کرێکارانی سەر جادە', 'shift': 'بەیانی'},
  ],
  'series': [for (var d = 1; d <= 18; d++) if (d % 7 != 4) {'d': '2026-12-${d.toString().padLeft(2, '0')}', 'p': 60, 'a': (d * 5) % 9}],
  'weekdays': [for (var d = 1; d <= 7; d++) if (d != 5) {'dow': d, 'p': 150, 'a': d * 4}],
  'teams': [
    {'team': 'street', 'name': 'کرێکارانی سەر جادە', 'shift': 'morning', 'shift_name': 'بەیانی', 'people': 79, 'p': 480, 'a': 20, 'pp': 470, 'pa': 40, 'nodata': 1},
    {'team': 'street', 'name': 'کرێکارانی سەر جادە', 'shift': 'evening', 'shift_name': 'ئێواران', 'people': 7, 'p': 40, 'a': 20, 'pp': 0, 'pa': 0, 'nodata': 0},
    {'team': 'compactor', 'name': 'سەیارەی کابیسە', 'shift': 'morning', 'shift_name': 'بەیانی', 'people': 66, 'p': 392, 'a': 23, 'pp': 410, 'pa': 60, 'nodata': 0},
  ],
  'jobs': {'worker': {'p': 700, 'a': 50}, 'driver': {'p': 212, 'a': 13}},
  'workers': [
    {'id': 1, 'name': 'هەرێم محمد', 'team': 'کرێکارانی سەر جادە', 'job': 'worker', 'p': 9, 'a': 6, 'auto': 2, 'leave': 0, 'last': '2026-12-17'},
    {'id': 2, 'name': 'سەلام', 'team': 'سەیارەی کابیسە', 'job': 'driver', 'p': 12, 'a': 3, 'auto': 0, 'leave': 4, 'last': '2026-12-12'},
    for (var i = 0; i < 40; i++) {'id': 10 + i, 'name': 'کرێکار $i', 'team': 'ناوبازاڕ', 'job': 'worker', 'p': 15, 'a': 0, 'auto': 0, 'leave': 0},
    {'id': 90, 'name': 'نوێ', 'team': 'ناوبازاڕ', 'job': 'worker', 'p': 2, 'a': 0},
  ],
  'leaves': [{'kind': 'sick', 'n': 2, 'days': 9, 'people': 2}],
  'app': {'accounts': 174, 'staff': 223, 'sessions': 11, 'people': 6, 'late': 2, 'early': 1, 'mocked': 0, 'checks': 4, 'missed': 1},
};

Map<String, dynamic> adjData() => {
  'status': 'ok',
  'ded': {'n': 12, 'sum': 85000, 'people': 9}, 'ot': {'n': 5, 'sum': 120000, 'days': 3, 'people': 4},
  'prev': {'ded': 100000, 'ot': 60000}, 'pending': 2, 'rejected': 0,
  'series': [for (final d in [2, 6, 9, 14]) {'d': '2026-12-${d.toString().padLeft(2, '0')}', 'ded': d * 2000, 'ot': 0}],
  'reasons': [
    {'ded': true, 'why': 'هێلەک لەبەر نەکردن', 'n': 7, 'sum': 45000},
    {'ded': true, 'why': 'زوو ڕۆیشتنەوە', 'n': 5, 'sum': 40000},
    {'ded': false, 'why': 'پاداشت', 'n': 5, 'sum': 120000},
  ],
  'givers': [{'name': 'دلێر هیدایەت', 'ded': 8, 'ot': 1, 'sum': 60000}, {'name': 'ئاراس', 'ded': 4, 'ot': 4, 'sum': 25000}],
  'teams': [{'name': 'کرێکارانی سەر جادە', 'ded': 60000, 'ot': 20000}, {'name': 'ناوبازاڕ', 'ded': 25000, 'ot': 100000}],
  'people': [
    {'id': 1, 'name': 'هەرێم محمد', 'team': 'کرێکارانی سەر جادە', 'ded': 25000, 'dn': 4, 'ot': 0, 'on': 0, 'od': 0},
    {'id': 2, 'name': 'سەلام', 'team': 'ناوبازاڕ', 'ded': 0, 'dn': 0, 'ot': 50000, 'on': 2, 'od': 2},
  ],
};

Map<String, dynamic> staffData() => {
  'status': 'ok', 'removed': 3,
  'rows': [
    {'id': 1, 'name': 'هەرێم محمد', 'team': 'ناوبازاڕ', 'job': 'worker', 'foreign': false, 'phone': false, 'has_phone': true, 'photo': false, 'docs': 0, 'account': false, 'items': 0},
    {'id': 2, 'name': 'سەلام', 'team': 'سەیارەی کابیسە', 'job': 'driver', 'foreign': true, 'phone': true, 'has_phone': true, 'photo': true, 'hired': '2025-01-01', 'docs': 2, 'account': true, 'seen': '2026-12-18T05:00:00Z', 'items': 2},
    {'id': 3, 'name': 'دلێر', 'team': 'چاودێران', 'job': 'supervisor', 'phone': true, 'has_phone': true, 'photo': false, 'docs': 0, 'account': true, 'items': 1},
    {'id': 4, 'name': 'بێ مۆبایل', 'team': 'ناوبازاڕ', 'job': 'worker', 'phone': false, 'has_phone': false, 'photo': true, 'hired': '2025-01-01', 'docs': 1, 'account': false, 'items': 0},
  ],
};

Map<String, dynamic> fleetData() => {
  'status': 'ok', 'prev_km': 5000,
  'series': [for (var d = 1; d <= 12; d++) {'d': '2026-12-${d.toString().padLeft(2, '0')}', 'km': 200.4 + d * 13}],
  'vehicles': [
    {'id': 15, 'name': '219', 'plate': '12345', 'driver': 'هەرێم محمد', 'km': 1310.4, 'days': 12, 'trips': 24, 'down': 2, 'stopped': false, 'swaps': 1},
    {'id': 16, 'name': '220', 'driver': 'سەلام', 'km': 900, 'days': 10, 'trips': 18, 'down': 0, 'stopped': false, 'swaps': 0},
    {'id': 17, 'name': '221', 'driver': null, 'km': 0, 'days': 0, 'trips': 0, 'down': 8, 'stopped': true, 'swaps': 0},
    {'id': 18, 'name': '205', 'driver': null, 'km': 0, 'days': 0, 'trips': 0, 'down': 0, 'stopped': false, 'swaps': 0},
  ],
  'stops': [{'vehicle': '221', 'from': '2026-12-11T06:00:00Z', 'to': null, 'note': 'ماتۆڕ'}, {'vehicle': '219', 'from': '2026-12-02T06:00:00Z', 'to': '2026-12-03T06:00:00Z', 'note': ''}],
  'swaps': [{'reason': 'broken', 'n': 1}],
};

void setLoaders() {
  AttendanceReport.loader = (r) async => AttendanceReport.fromMap(r, attData());
  AdjustReport.loader = (r) async => AdjustReport.fromMap(r, adjData());
  StaffReport.loader = () async => StaffReport.fromMap(staffData());
  FleetReport.loader = (r) async => FleetReport.fromMap(r, fleetData());
}

Future<void> pump(WidgetTester t, Widget home, {Size size = const Size(412, 5000)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(MaterialApp(theme: AppTheme.light(), home: home));
  await t.pumpAndSettle();
}

void main() {
  setUp(setLoaders);

  test('attendance rates, perfect and absentees', () {
    final r = AttendanceReport.fromMap(month, attData());
    expect(r.rate, closeTo(912 / 975, 1e-9));
    expect(r.jobRate('worker'), closeTo(700 / 750, 1e-9));
    expect(r.jobRate('staff'), isNull);
    // هەردوو شەفتی تیمەکە پێکەوە
    expect(r.teamRate('street'), closeTo(520 / 560, 1e-9));
    expect(r.absentees.map((w) => w.id), [1, 2]);
    // کەسێک کە تەنها دوو ڕۆژ تۆمار کراوە «بێ غیاب» نییە
    expect(r.perfect.length, 40);
  });

  test('empty report has no rate', () {
    final r = AttendanceReport.fromMap(month, const {'status': 'ok'});
    expect(r.rate, isNull);
    expect(r.noDataDays, isEmpty);
  });

  test('staff gaps: no phone is fine for someone without a phone', () {
    final r = StaffReport.fromMap(staffData());
    expect(r.rows[0].missing.length, 4);
    expect(r.rows[1].missing, isEmpty);
    expect(r.rows[3].missing, isEmpty);
    expect(r.complete, closeTo(1 - 7 / 16, 1e-9));
  });

  test('custom range: label, days and shift', () {
    final r = ReportRange(ReportSpan.custom, DateTime(2026, 12, 1), DateTime(2026, 12, 10));
    expect(r.days, 10);
    expect(r.monthly, isFalse);
    expect(r.shift(-1).from, DateTime(2026, 11, 21));
    expect(r.shift(-1).to, DateTime(2026, 11, 30));
    expect(ReportRange.of(ReportSpan.year, DateTime(2026, 3)).monthly, isTrue);
  });

  test('excel sheets keep numbers as numbers', () {
    const doc = ReportDoc(tables: [
      HubPdfTable('خشتە', ['ناو', 'بڕ'], [['ئاراز', '25,000']]),
      HubPdfTable('بەتاڵ', ['ناو'], []),
    ]);
    final s = doc.sheets('کانوونی یەکەم 2026');
    expect(s.length, 1);
    expect(s.single.rows[2][1]!.value, 25000);
    expect(s.single.rows[2][0]!.value, 'ئاراز');
  });

  testWidgets('attendance report: hero, no-data note, lists and person link', (t) async {
    final opened = <int>[];
    await pump(t, AttendanceReportScreen(initial: month, onPerson: (id, _) => opened.add(id)));
    expect(t.takeException(), isNull);
    expect(find.descendant(of: find.byKey(const Key('att-hero')), matching: find.text('94')), findsOneWidget);
    expect(find.textContaining('4 خاڵ باشتر'), findsOneWidget);
    expect(find.text('3 شەفت بێ داتایە'), findsOneWidget);
    await t.tap(find.text('هەرێم محمد'));
    expect(opened, [1]);
    await t.ensureVisible(find.textContaining('بێ غیاب  40'));
    await t.tap(find.textContaining('بێ غیاب  40'));
    await t.pumpAndSettle();
    expect(find.text('کرێکار 39'), findsNothing);
    await t.ensureVisible(find.byKey(const Key('report-all')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const Key('report-all')));
    await t.pumpAndSettle();
    expect(find.text('کرێکار 39'), findsOneWidget);
    await t.enterText(find.byKey(const Key('report-search')), 'کرێکار 7');
    await t.pumpAndSettle();
    expect(find.text('کرێکار 8'), findsNothing);
  });

  testWidgets('the number of late starts is shown only while late is not absent', (t) async {
    addTearDown(() => FeatureService.current.value = const Features());
    for (final strict in [true, false]) {
      FeatureService.current.value = Features({'late_is_absent': strict});
      await pump(t, AttendanceReportScreen(initial: month));
      expect(find.text('پێش کات ڕۆیشتوون'), findsOneWidget);
      expect(find.text('زیاتر لە 15 خولەک درەنگ'), strict ? findsNothing : findsOneWidget);
      await t.pumpWidget(const SizedBox());
    }
  });

  testWidgets('period buttons ask for the new range', (t) async {
    final asked = <ReportRange>[];
    AttendanceReport.loader = (r) async {
      asked.add(r);
      return AttendanceReport.fromMap(r, attData());
    };
    await pump(t, AttendanceReportScreen(initial: month));
    await t.tap(find.byKey(const Key('period-prev')));
    await t.pumpAndSettle();
    expect(asked.last.from, DateTime(2026, 11));
  });

  for (final (name, w) in <(String, Widget)>[
    ('attendance', AttendanceReportScreen(initial: month, onSupervisors: () {})),
    ('adjust', AdjustReportScreen(initial: month)),
    ('staff', const StaffReportScreen()),
    ('fleet', FleetReportScreen(initial: month)),
  ]) {
    testWidgets('$name report fits phone, small phone and desktop', (t) async {
      for (final s in const [Size(412, 5000), Size(340, 5000), Size(1400, 900)]) {
        await pump(t, w, size: s);
        expect(t.takeException(), isNull, reason: '$name $s');
      }
      final tabs = find.byType(ChoiceChip);
      for (var i = 0; i < tabs.evaluate().length; i++) {
        await t.ensureVisible(tabs.at(i));
        await t.tap(tabs.at(i));
        await t.pumpAndSettle();
        expect(t.takeException(), isNull, reason: '$name tab $i');
      }
    });
  }

  testWidgets('failed load shows retry', (t) async {
    AdjustReport.loader = (r) async => throw Exception('x');
    await pump(t, AdjustReportScreen(initial: month));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    setLoaders();
    await t.tap(find.text('هەوڵدانەوە'));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('adj-hero')), findsOneWidget);
  });
}
