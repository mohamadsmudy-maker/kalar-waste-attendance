// test/staff_import_test.dart
//
// 👥 نوێکردنەوەی کارمەندان بە Excel: دابەزاندن، گۆڕین، بەراورد و پیشاندانی هەموو گۆڕانکارییەک پێش تۆمارکردن.
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/staff_import_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/staff_import.dart';
import 'package:kalar_waste_attendance/services/xlsx_writer.dart';

const teams = [AttTeam(key: 'bazar', name: 'ناوبازاڕ'), AttTeam(key: 'street', name: 'سەر جادە'), AttTeam(key: 'supervisors', name: 'چاودێران')];
const shifts = [AttShift(key: 'morning', name: 'شەفتی بەیانیان'), AttShift(key: 'evening', name: 'شەفتی ئێواران')];
const workers = [
  AttWorker(id: 11, team: 'bazar', name: 'ئارام کەریم', phone: '07501112233', shifts: [AttShiftSalary('morning', 390000)]),
  AttWorker(id: 12, team: 'street', name: 'دلێر عومەر', job: 'driver',
      shifts: [AttShiftSalary('morning', 450000), AttShiftSalary('evening', 200000)]),
  AttWorker(id: 13, team: 'street', name: 'سامان ئەحمەد', shifts: [AttShiftSalary('morning', 300, currency: 'USD')]),
  AttWorker(id: 14, team: 'bazar', name: 'کاوە هیوا', active: false, shifts: [AttShiftSalary('morning', 390000)]),
  AttWorker(id: 15, team: 'supervisors', name: 'هێمن ڕەزا', job: 'supervisor', shifts: [AttShiftSalary('morning', 600000)]),
];

/// فایلێک وەک ئەوەی بەکارهێنەر لە Excel دەیگۆڕێت
List<int> file(List<List<Object?>> rows) {
  final s = XSheet('کارمەندان')
    ..add([const XCell('نوێکردنەوەی لیستی کارمەندان')])
    ..add([for (final h in ['ژ', staffIdHeader, 'ناوی سیانی', 'پیشە', 'تیم', 'مووچەی بەیانیان', 'مووچەی ئێواران', 'ژمارەی مۆبایل', 'دۆخ']) XCell(h)]);
  for (final r in rows) {
    s.add([for (final v in r) XCell(v)]);
  }
  return buildXlsx([s]);
}

StaffPlan plan(List<int> bytes) =>
    planStaffUpdate(Uint8List.fromList(bytes), workers: workers, teams: teams, shifts: shifts);

void main() {
  test('download, then read back unchanged: nothing to do', () {
    final p = plan(buildStaffUpdateXlsx(workers: workers, teams: teams, shifts: shifts));
    expect(p.errors, isEmpty);
    expect(p.changes, isEmpty);
    expect(p.same, 5, reason: 'dollar salaries and the inactive person survive the round trip');
  });

  test('a new person, a change, a leaver, a return', () {
    final p = plan(file([
      [1, 11, 'ئارام کەریم', 'کرێکار', 'سەر جادە', 390000, null, '0750 111 2233', 'چالاک'],
      [2, 12, 'دلێر عومەر', 'شۆفێر', 'سەر جادە', 475000, null, '', 'چالاک'],
      [3, 13, 'سامان ئەحمەد', 'کرێکار', 'سەر جادە', '300 \$', null, '', 'ناچالاک'],
      [4, 14, 'کاوە هیوا', 'کرێکار', 'ناوبازاڕ', 390000, null, '', 'چالاک'],
      [5, null, 'ڕێژین فەتاح عومەر', 'کرێکار', 'ناوبازاڕ', '٣٩٠٬٠٠٠', null, '٧٥٠١٢٣٤٥٦٧', ''],
    ]));
    expect(p.errors, isEmpty);
    StaffChange one(StaffChangeKind k) => p.of(k).single;
    expect(p.of(StaffChangeKind.changed).firstWhere((c) => c.row.id == 11).what, ['تیم: ناوبازاڕ بۆ سەر جادە'],
        reason: 'a phone written with spaces is the same phone');
    expect(p.of(StaffChangeKind.changed).length, 2);
    final dler = p.of(StaffChangeKind.changed).firstWhere((c) => c.row.id == 12);
    expect(dler.what, ['مووچەی بەیانیان: 450,000 بۆ 475,000', 'مووچەی ئێواران: لابرا (200,000)']);
    expect(one(StaffChangeKind.deactivated).row.id, 13);
    expect(one(StaffChangeKind.reactivated).row.id, 14);
    final added = one(StaffChangeKind.added).row;
    expect((added.name, added.team, added.phone, added.active), ('ڕێژین فەتاح عومەر', 'bazar', '07501234567', true));
    expect(added.shifts, {'morning': (390000, 'IQD')});
    expect(p.missing, 1, reason: 'the supervisor was not in the file and stays as he is');

    final rows = StaffImport.payload(p);
    final d = rows.firstWhere((r) => r['id'] == 12);
    expect(d['cleared'], ['evening']);
    expect(rows.firstWhere((r) => r['id'] == null)['name'], 'ڕێژین فەتاح عومەر');
  });

  test('every mistake is named with its row, and nothing is saved', () {
    final p = plan(file([
      [1, 99, 'کەسێکی نەناسراو', 'کرێکار', 'ناوبازاڕ', 1, null, '', ''],
      [2, 11, 'ئارام کەریم', 'پاسەوان', 'ناوبازاڕ', 1, null, '', ''],
      [3, 12, 'دلێر عومەر', 'شۆفێر', 'شوێنێکی تر', 1, null, '', ''],
      [4, 13, 'سامان ئەحمەد', 'کرێکار', 'سەر جادە', 'زۆر', null, '', ''],
      [5, 13, 'سامان ئەحمەد', 'کرێکار', 'سەر جادە', 1, null, '', ''],
      [6, null, 'ئارام  كەریم', 'کرێکار', 'ناوبازاڕ', 1, null, '', ''],
      [7, null, 'کەسی بێ مووچە', 'کرێکار', 'ناوبازاڕ', null, null, '', ''],
    ]));
    expect(p.ok, isFalse);
    expect([for (final (l, _) in p.errors) l], [3, 4, 5, 6, 7, 8, 9]);
    final msgs = [for (final (_, m) in p.errors) m].join('\n');
    for (final m in ['ژمارە 99 لە سیستەمدا نییە', 'پیشەی «پاسەوان» نەناسراوە', 'تیمی «شوێنێکی تر» نەناسراوە', 'مووچەی بەیانیان ژمارە نییە',
        '(ژمارە 11)', 'هیچ مووچەیەکی شەفتی نییە']) {
      expect(msgs, contains(m));
    }
  });

  test('a file that is not the staff list', () {
    final s = XSheet('x')..add([const XCell('بڕ'), const XCell('ڕێکەوت')]);
    expect(() => plan(buildXlsx([s])), throwsA(isA<Exception>()));
  });

  testWidgets('the page shows every change and saves only when asked', (t) async {
    t.view.physicalSize = const Size(420, 1800);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    List<Map<String, dynamic>>? sent;
    StaffImport.debugApply = (rows) async {
      sent = rows;
      return {'status': 'ok', 'added': 1, 'changed': 1};
    };
    addTearDown(() => StaffImport.debugApply = null);
    var bytes = file([
      [1, 11, 'ئارام کەریم', 'کرێکار', 'سەر جادە', 390000, null, '07501112233', 'چالاک'],
      [2, null, 'ڕێژین فەتاح', 'کرێکار', 'ناوبازاڕ', 390000, null, '', ''],
      [3, 99, 'نەناسراو', 'کرێکار', 'ناوبازاڕ', 1, null, '', ''],
    ]);
    await t.pumpWidget(MaterialApp(
      home: StaffImportScreen(
        teams: teams,
        shifts: shifts,
        workersLoader: () async => workers,
        picker: () async => ('کارمەندان.xlsx', Uint8List.fromList(bytes)),
      ),
    ));
    await t.tap(find.byKey(const Key('staff-pick')));
    await t.pumpAndSettle();
    expect(find.byKey(const Key('staff-errors')), findsOneWidget);
    expect(find.text('سەرەتا هەڵەکان لە فایلەکەدا چاک بکە'), findsOneWidget);
    expect(t.widget<FilledButton>(find.byKey(const Key('staff-apply'))).onPressed, isNull, reason: 'nothing with a mistake');

    bytes = file([
      [1, 11, 'ئارام کەریم', 'کرێکار', 'سەر جادە', 390000, null, '07501112233', 'چالاک'],
      [2, null, 'ڕێژین فەتاح', 'کرێکار', 'ناوبازاڕ', 390000, null, '', ''],
    ]);
    await t.tap(find.byKey(const Key('staff-pick')));
    await t.pumpAndSettle();
    expect(find.text('تیم: ناوبازاڕ بۆ سەر جادە'), findsOneWidget);
    expect(find.text('ڕێژین فەتاح'), findsOneWidget);
    await t.tap(find.byKey(const Key('staff-apply')));
    await t.pumpAndSettle();
    expect(find.text('تۆمارکردنی 2 گۆڕانکاری؟'), findsOneWidget, reason: 'asks first');
    await t.tap(find.text('تۆمارکردن').last);
    await t.pumpAndSettle();
    expect(sent?.length, 2);
  });
}
