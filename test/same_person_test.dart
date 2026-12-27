// test/same_person_test.dart
//
// 👤 یەک کەس بە دوو مووچە (جادە + کابیسە): یەک سکان، هەردوو بەش و کۆکەیان لە ئەپەکەی خۆیدا،
// و سەرپەرشتیار لە پرۆفایلدا دوو تۆمارەکە پێکەوە دەبەستێتەوە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/payout_screen.dart';
import 'package:kalar_waste_attendance/screens/worker/worker_home.dart';
import 'package:kalar_waste_attendance/screens/worker_profile_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/duty_service.dart';
import 'package:kalar_waste_attendance/services/my_month.dart';
import 'package:kalar_waste_attendance/services/payout_service.dart';
import 'package:kalar_waste_attendance/services/same_person.dart';

// هەمان شێوەی وەڵامی pay_lookup بۆ کەسێک بە دوو بەش (ناو و ژمارەکان دروستکراون)
const _lookup = {
  'status': 'ok', 'id': 12, 'name': 'دلێر سەردار', 'job': 'worker', 'title': 'ژینگەپارێز', 'team': 'street',
  'closed': true, 'amount': 350000, 'paid_at': null, 'paid_by': null, 'paid_amount': null,
  'parts': [
    {'title': 'ژینگەپارێز', 'team': 'جادە', 'shift': 'morning', 'days': 18, 'amount': 198000},
    {'title': 'ژینگەپارێز سەر کابیسە', 'team': 'کابیسە', 'shift': 'evening', 'days': 12, 'amount': 152000},
  ],
};

Future<void> _scan(WidgetTester t, PayTarget target, {List<String>? calls}) async {
  await t.pumpWidget(MaterialApp(
    home: PayoutScreen(
      month: DateTime(2026, 11),
      loader: (_) async => const [],
      counter: (_) async => 213,
      closedCheck: (_) async => true,
      lookup: (code, m) async => target,
      recorder: (w, m, scanned) async {
        calls?.add('pay $w ${m.month}');
        return 'ok';
      },
    ),
  ));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const Key('pay-manual')));
  await t.pumpAndSettle();
  await t.enterText(find.byKey(const Key('pay-manual-code')), '34');
  await t.tap(find.byKey(const Key('pay-manual-go')));
  await t.pumpAndSettle();
}

void main() {
  testWidgets('one scan shows both halves and the total, and pays them together', (t) async {
    final calls = <String>[];
    await _scan(t, PayTarget.fromMap(_lookup), calls: calls);
    expect(find.text('350,000 دینار'), findsOneWidget, reason: 'the total');
    expect(find.text('2 بەشە، پێکەوە دەدرێن:'), findsOneWidget);
    expect(find.text('ژینگەپارێز سەر کابیسە'), findsOneWidget);
    expect(find.text('198,000 د.'), findsOneWidget);
    expect(find.text('152,000 د.'), findsOneWidget);
    expect(find.text('بەیانیان • 18 ڕۆژ'), findsOneWidget);
    expect(find.text('ئێواران • 12 ڕۆژ'), findsOneWidget);
    await t.tap(find.byKey(const Key('pay-confirm')));
    await t.pumpAndSettle();
    expect(calls, ['pay 12 11'], reason: 'one payout on the main record, whichever badge was scanned');
  });

  testWidgets('one salary: no parts; a different paid amount is pointed out', (t) async {
    await _scan(
        t,
        PayTarget.fromMap({
          ..._lookup,
          'parts': [(_lookup['parts']! as List).first],
          'paid_at': '2026-12-03T06:05:00Z', 'paid_by': 'ڕزگار', 'paid_amount': 198000,
        }));
    expect(find.byKey(const Key('pay-parts')), findsNothing);
    expect(find.byKey(const Key('pay-confirm')), findsNothing);
    expect(find.textContaining('ئەوەی پێی درا: 198,000 دینار'), findsOneWidget);
  });

  test('an old server without parts or worker_ids still works', () {
    final old = PayTarget.fromMap({'status': 'ok', 'id': 5, 'name': 'x', 'closed': true, 'amount': 1000});
    expect(old.parts, isEmpty);
    final p = Payout.fromMap({'id': 1, 'worker_id': 5, 'paid_at': '2026-12-03T06:05:00Z'});
    expect(p.workerIds, isEmpty);
    expect(Payout.fromMap({'id': 1, 'worker_id': 12, 'paid_at': '2026-12-03T06:05:00Z', 'worker_ids': [12, 34]}).workerIds,
        [12, 34], reason: 'both rows of the pay sheet get the paid mark');
  });

  testWidgets('the worker sees each half and the total', (t) async {
    await t.binding.setSurfaceSize(const Size(412, 2400));
    addTearDown(() => t.binding.setSurfaceSize(null));
    Map<String, dynamic> row(int id, String team, num rate, int days, int moved, num net, {String? work}) => {
          'worker_id': id, 'name': 'دلێر', 'team': team, 'shift': 'morning', 'monthly_salary': net, 'rate': rate,
          'days_present': days, 'days_absent': 0, 'days_leave': 0, 'paid_days': days, 'moved_days': moved,
          'absence_deduction': 0, 'deductions': 0, 'overtime': 0, 'net': net, 'work_title': work,
        };
    MyMonth.loader = (m) async => MyMonth(DateTime(2026, 11), workerId: 12, rows: [
          AttReportRow.fromMap(row(12, 'street', 330000, 18, 12, 198000)),
          AttReportRow.fromMap(row(34, 'compactor', 380000, 12, 0, 152000, work: 'ژینگەپارێز سەر کابیسە')),
        ], places: const {12: 'ژینگەپارێز', 34: 'ژینگەپارێز سەر کابیسە'});
    addTearDown(() => MyMonth.loader = null);
    WorkerHome.itemsLoader = () async => const [];
    addTearDown(() => WorkerHome.itemsLoader = null);
    const me = AppUser(
      id: 'u', role: 'worker', workerId: 12, workerName: 'دلێر',
      workerShifts: [WorkerShift(key: 'morning', name: 'بەیانیان', start: '05:00', end: '13:00')],
    );
    await t.pumpWidget(const MaterialApp(home: MyAccountScreen(me: me)));
    await t.pump();
    await t.pump();
    expect(find.text('350,000 دینار'), findsOneWidget, reason: 'the first number is the whole salary');
    expect(find.text('کۆتایی مانگ • 2 بەش'), findsOneWidget);
    await t.tap(find.byKey(const Key('hub-salary')));
    await t.pumpAndSettle();
    final split = find.byKey(const Key('salary-split'));
    Finder inSplit(String s) => find.descendant(of: split, matching: find.text(s));
    expect(inSplit('مووچەکەت لە 2 بەش پێکدێت'), findsOneWidget);
    expect(inSplit('ژینگەپارێز'), findsOneWidget);
    expect(inSplit('198,000 د.'), findsOneWidget);
    expect(inSplit('بەیانیان • 18 ڕۆژ'), findsOneWidget);
    expect(inSplit('ژینگەپارێز سەر کابیسە'), findsOneWidget);
    expect(inSplit('152,000 د.'), findsOneWidget);
    expect(inSplit('بەیانیان • 12 ڕۆژ'), findsOneWidget);
    expect(inSplit('350,000 د.'), findsOneWidget);
    expect(find.text('بەیانیان — ژینگەپارێز'), findsOneWidget, reason: 'then the details of each part');
    expect(find.text('بەیانیان — ژینگەپارێز سەر کابیسە'), findsOneWidget);
    expect(find.text('ڕۆژانی شوێنی تر (بە جیا)'), findsOneWidget, reason: 'days at the other place are not absences');
    expect(t.takeException(), isNull);
  });

  testWidgets('the admin links two records of the same person and can separate them', (t) async {
    t.view.physicalSize = const Size(1080, 6000);
    t.view.devicePixelRatio = 2.6;
    addTearDown(t.view.reset);
    final sent = <(int, int?)>[];
    var linked = false;
    SamePerson.loader = (w) async => [
          const PersonRecord(id: 5, name: 'شێرکۆ نەوزاد', title: 'شۆفێر تەنکەر', teamName: 'جادە', main: true),
          if (linked) const PersonRecord(id: 8, name: 'شێرکۆ نەوزاد', title: 'کرێکاری سەر کابیسە', teamName: 'کابیسە'),
        ];
    SamePerson.peopleLoader = () async => const [
          AttWorker(id: 5, team: 'street', name: 'شێرکۆ نەوزاد'),
          AttWorker(id: 9, team: 'street', name: 'ئاسۆ عەلی'),
          AttWorker(id: 8, team: 'compactor', name: 'شێركۆ  نەوزاد', title: 'کرێکاری سەر کابیسە'),
        ];
    SamePerson.sender = (w, o) async {
      sent.add((w, o));
      linked = o != null;
      return 'ok';
    };
    addTearDown(() {
      SamePerson.loader = null;
      SamePerson.peopleLoader = null;
      SamePerson.sender = null;
    });
    await t.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 5,
        mode: ProfileMode.admin,
        loader: () async => (
          const AttWorker(id: 5, team: 'street', name: 'شێرکۆ نەوزاد', job: 'driver', title: 'شۆفێر تەنکەر'),
          null,
          const <WorkerDocument>[],
        ),
      ),
    ));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('same-unlink')), findsNothing, reason: 'nothing to separate yet');
    await t.tap(find.byKey(const Key('same-link')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('same-pick-5')), findsNothing, reason: 'not himself');
    expect(t.getTopLeft(find.byKey(const Key('same-pick-8'))).dy, lessThan(t.getTopLeft(find.byKey(const Key('same-pick-9'))).dy),
        reason: 'the same name comes first, also with an Arabic letter');
    await t.enterText(find.byKey(const Key('same-search')), '٠٠٠٠٨');
    await t.pumpAndSettle();
    expect(find.byKey(const Key('same-pick-9')), findsNothing, reason: 'the badge number, typed with Kurdish digits');
    await t.tap(find.byKey(const Key('same-pick-8')));
    await t.pumpAndSettle();
    expect(find.text('ئەم دوو تۆمارە هەمان کەسن؟'), findsOneWidget);
    await t.tap(find.text('بەڵێ، ببەستەوە'));
    await t.pumpAndSettle();
    expect(sent, [(5, 8)]);
    expect(find.byKey(const Key('same-row-8')), findsOneWidget);
    expect(find.text('KW-00008'), findsOneWidget);
    await t.tap(find.byKey(const Key('same-unlink')));
    await t.pumpAndSettle();
    await t.tap(find.text('جیایان بکەرەوە'));
    await t.pumpAndSettle();
    expect(sent.last, (5, null));
    expect(find.byKey(const Key('same-row-8')), findsNothing);
    expect(t.takeException(), isNull);
  });

  testWidgets('no card while the server does not know it yet, and never for the worker', (t) async {
    SamePerson.loader = (_) async => throw Exception('no function');
    addTearDown(() => SamePerson.loader = null);
    for (final mode in [ProfileMode.admin, ProfileMode.self]) {
      await t.pumpWidget(MaterialApp(
        home: WorkerProfileScreen(
          key: ValueKey(mode),
          workerId: 1,
          mode: mode,
          loader: () async => (const AttWorker(id: 1, team: 'street', name: 'ئەحمەد'), null, const <WorkerDocument>[]),
        ),
      ));
      await t.pumpAndSettle();
      expect(find.text('ئەحمەد'), findsWidgets);
      expect(find.byKey(const Key('same-person')), findsNothing);
    }
  });
}
