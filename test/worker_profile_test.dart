// test/worker_profile_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/worker_profile_screen.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/pay_history.dart';
import 'package:kalar_waste_attendance/services/staff_tools.dart';

const _worker = AttWorker(
  id: 1,
  team: 'street',
  name: 'ئەحمەد محەمەد',
  phone: '07501234567',
  job: 'driver',
  shifts: [AttShiftSalary('morning', 350000), AttShiftSalary('evening', 200000)],
);
final _private = WorkerPrivate(nationalId: '199012345678', birthDate: DateTime(1990, 3, 4), address: 'کەلار', extra: [('جۆری خوێن', 'O+')]);
const _teams = [AttTeam(key: 'street', name: 'کرێکارانی سەر جادە')];
const _shifts = [AttShift(key: 'morning', name: 'شەفتی بەیانیان'), AttShift(key: 'evening', name: 'شەفتی ئێواران')];

final _history = PayHistory.group([
  {'month': '2026-11-01', 'shift': 'morning', 'net': 350000, 'work_days': 30, 'notes': '', 'closed': true},
  {'month': '2026-11-01', 'shift': 'evening', 'net': 150000, 'work_days': 22, 'notes': '8 ڕۆژ ئامادەنەبوون', 'closed': true},
  {'month': '2026-12-01', 'shift': 'morning', 'net': 100000, 'work_days': 9, 'notes': '', 'closed': false},
]);

Future<void> _open(WidgetTester tester, ProfileMode mode) async {
  tester.view.physicalSize = const Size(1080, 9000);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(MaterialApp(
    home: WorkerProfileScreen(
      workerId: 1,
      mode: mode,
      teams: _teams,
      shifts: _shifts,
      loader: () async => (_worker, mode == ProfileMode.supervisor ? null : _private, const <WorkerDocument>[]),
      payLoader: () async => _history,
    ),
  ));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('admin can edit everything', (tester) async {
    await _open(tester, ProfileMode.admin);
    expect(find.text('ئەحمەد محەمەد'), findsOneWidget);
    expect(find.text('شۆفێر'), findsWidgets);
    expect(find.text('350,000\u00A0د.'), findsOneWidget, reason: 'admin sees salaries');
    expect(find.text('بەڵگەنامەکان'), findsNothing, reason: 'other tabs are hidden until chosen');
    await _tab(tester, 'بەڵگەنامە');
    expect(find.text('بەڵگەنامەی نوێ'), findsOneWidget);
    await _tab(tester, 'ئەکاونت و QR');
    expect(find.byKey(const ValueKey('identity-qr-tile')), findsOneWidget, reason: 'identity QR for the store');
    expect(find.text('وێنەی سەرەکی (بۆ بەراورد)'), findsOneWidget, reason: 'only the admin sees the reference photo');
    await _tab(tester, 'زانیاری');
    expect(find.widgetWithText(TextField, 'ژمارەی کارتی نیشتمانی'), findsOneWidget);
    expect(find.text('پاشەکەوتکردن'), findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'ناونیشان (گەڕەک، شەقام)'), 'کەلار، گەڕەکی نوێ');
    await tester.pump();
    expect(find.text('پاشەکەوتکردن'), findsOneWidget, reason: 'save appears after a change');
  });

  testWidgets('supervisor sees only basic info', (tester) async {
    await _open(tester, ProfileMode.supervisor);
    expect(find.text('ئەحمەد محەمەد'), findsOneWidget);
    // QR ـی ناسنامە لە هەموو پرۆفایلێکدا هەیە (بۆ مەخزەن)
    await tester.tap(find.byKey(const ValueKey('profile-qr')));
    await tester.pumpAndSettle();
    expect(find.text('KW-00001'), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('زانیاری کەسی'), findsNothing);
    expect(find.text('بەڵگەنامەکان'), findsNothing);
    expect(find.text('وێنەی سەرەکی (بۆ بەراورد)'), findsNothing);
    expect(find.textContaining('350,000'), findsNothing);
  });

  testWidgets('worker sees no personal details and no reference photo', (tester) async {
    await _open(tester, ProfileMode.self);
    expect(find.text('ئەحمەد محەمەد'), findsOneWidget);
    expect(find.text('199012345678'), findsNothing, reason: 'ID number is admin-only, even for the worker');
    expect(find.text('ڕۆژی دامەزراندن'), findsNothing, reason: 'hire date is admin-only');
    expect(find.text('07501234567'), findsWidgets, reason: 'worker sees own phone');
    expect(find.text('4/3/1990'), findsOneWidget, reason: 'worker sees own birth date');
    expect(find.text('ناونیشان'), findsNothing);
    expect(find.text('وێنەی سەرەکی (بۆ بەراورد)'), findsNothing);
    expect(find.byType(TextField), findsNothing);
    // نایبینێت: بەڵگەنامەکان، تێبینییە زیادەکانی سەرپەرشتیار
    expect(find.text('بەڵگەنامەکان'), findsNothing);
    expect(find.text('بەڵگەنامەی نوێ'), findsNothing);
    expect(find.text('زانیاری زیاتر'), findsNothing);
    expect(find.text('O+'), findsNothing);
  });

  testWidgets('admin still sees documents and extra details', (tester) async {
    await _open(tester, ProfileMode.admin);
    await _tab(tester, 'زانیاری');
    expect(find.text('زانیاری زیاتر'), findsOneWidget);
    await _tab(tester, 'بەڵگەنامە');
    expect(find.text('بەڵگەنامەکان'), findsOneWidget);
  });

  testWidgets('supervisor profile shows the supervisor job', (tester) async {
    tester.view.physicalSize = const Size(1080, 5000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 30,
        mode: ProfileMode.admin,
        teams: _teams,
        shifts: _shifts,
        loader: () async => (
          const AttWorker(id: 30, team: 'street', name: 'چاودێری جادە', job: 'supervisor',
              shifts: [AttShiftSalary('morning', 600000)]),
          null,
          const <WorkerDocument>[],
        ),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('پرۆفایلی چاودێر'), findsOneWidget);
    expect(find.text('چاودێر'), findsWidgets);
    expect(tester.takeException(), isNull);
  });

  testWidgets('worker sees own shift hours, and empty fields are hidden', (tester) async {
    tester.view.physicalSize = const Size(1080, 6000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 1,
        mode: ProfileMode.self,
        shifts: _shifts,
        shiftHours: const {'morning': '5:00 ب.ن – 1:00 د.ن'},
        loader: () async => (_worker, const WorkerPrivate(nationalId: '199012345678'), const <WorkerDocument>[]),
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('5:00 ب.ن – 1:00 د.ن'), findsOneWidget);
    expect(find.text('ڕۆژی دامەزراندن'), findsNothing, reason: 'empty: hidden');
    expect(find.text('199012345678'), findsNothing, reason: 'personal details are admin-only');
    expect(tester.takeException(), isNull);
  });

  testWidgets('admin sees pay history month by month; others do not', (tester) async {
    expect(_history.first.month, DateTime(2026, 12), reason: 'newest first');
    expect(_history.last.net, 500000, reason: 'both shifts summed');
    await _open(tester, ProfileMode.admin);
    expect(find.text('مووچەی مانگەکان'), findsOneWidget);
    expect(find.text('تشرینی 2 2026'), findsOneWidget);
    expect(find.text('500,000 د.'), findsOneWidget);
    expect(find.text('تا ئێستا'), findsOneWidget, reason: 'open month is marked');
    await tester.tap(find.text('تشرینی 2 2026'));
    await tester.pumpAndSettle();
    expect(find.text('شەفتی ئێواران: 150,000 د. • 22 ڕۆژ کار'), findsOneWidget);
    expect(find.text('8 ڕۆژ ئامادەنەبوون'), findsOneWidget);
    await _open(tester, ProfileMode.self);
    expect(find.text('مووچەی مانگەکان'), findsNothing);
  });

  testWidgets('family documents are grouped by person and can be printed', (tester) async {
    tester.view.physicalSize = const Size(1080, 12000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    const docs = [
      WorkerDocument(id: 'a', title: 'کارتی نیشتمانی - پێشەوە', path: '1/a.jpg'),
      WorkerDocument(id: 'b', title: 'کارتی نیشتمانی - پشتەوە', path: '1/b.jpg'),
      WorkerDocument(id: 'c', title: 'کارتی نیشتمانی - پێشەوە', path: '1/c.jpg', relation: 'child', person: 'سارا'),
    ];
    await tester.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 1,
        mode: ProfileMode.admin,
        teams: _teams,
        shifts: _shifts,
        loader: () async => (_worker, _private, docs),
        payLoader: () async => _history,
      ),
    ));
    await tester.pumpAndSettle();
    await _tab(tester, 'بەڵگەنامە');
    expect(find.text('خۆی'), findsOneWidget);
    expect(find.text('منداڵ: سارا'), findsOneWidget);
    expect(find.text('PDF بۆ چاپ'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('doc-action-pdf')));
    await tester.pumpAndSettle();
    expect(find.text('کام بەڵگەنامە؟'), findsOneWidget, reason: 'choose which documents go into the PDF');
    expect(find.text('هی کێ؟'), findsOneWidget);
    await tester.tap(find.byTooltip('داخستن').last);
    await tester.pumpAndSettle();

    await tester.tap(find.text('بەڵگەنامەی نوێ'));
    await tester.pumpAndSettle();
    expect(find.text('هی کێیە؟'), findsOneWidget);
    expect(find.byKey(const ValueKey('known-child|سارا')), findsOneWidget, reason: 'known family members offered');
    expect(find.text('کارتی دەنگدان'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('owner-child')));
    await tester.pumpAndSettle();
    expect(find.textContaining('منداڵەکانی پێشوو: سارا'), findsOneWidget, reason: 'a second child is clearly a new one');
    await tester.tap(find.byKey(const ValueKey('owner-spouse')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('کارتی نیشتمانی').last);
    await tester.pumpAndSettle();
    expect(find.text('ناوەکە بنووسە'), findsOneWidget, reason: 'a family card needs the person name');
    await tester.enterText(find.widgetWithText(TextField, 'ناوی هاوسەر'), 'فاطمە');
    await tester.pumpAndSettle();
    expect(find.text('دواتر: وێنەی «کارتی نیشتمانی»'), findsOneWidget);
  });

  testWidgets('equipment, badge and document expiry for the admin', (tester) async {
    tester.view.physicalSize = const Size(1080, 14000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final soon = DateTime.now().add(const Duration(days: 10));
    final docs = [
      WorkerDocument(id: 'l', title: 'مۆڵەتی شۆفێری', path: '1/l.jpg', expiresOn: soon),
    ];
    final equip = [
      Equipment(id: 1, item: 'جلی کار', qty: 2, givenOn: DateTime(2026, 11, 2)),
      Equipment(id: 2, item: 'گسک', qty: 1, givenOn: DateTime(2026, 10, 1), returnedOn: DateTime(2026, 11, 1)),
    ];
    await tester.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 1,
        mode: ProfileMode.admin,
        teams: _teams,
        shifts: _shifts,
        loader: () async => (_worker, _private, docs),
        payLoader: () async => _history,
        staffLoader: () async => equip,
      ),
    ));
    await tester.pumpAndSettle();
    await _tab(tester, 'بەڵگەنامە');
    expect(find.text('باجی کرێکار'), findsOneWidget);
    expect(find.text('10 ڕۆژ'), findsOneWidget, reason: 'expiry shown compactly on the card');
    await _tab(tester, 'زانیاری');
    expect(find.text('جل و ئامێر'), findsOneWidget);
    expect(find.text('جلی کار × 2'), findsOneWidget);
    expect(find.text('لای کرێکارە (1)'), findsOneWidget);
    expect(find.text('گەڕاوەتەوە (1)'), findsOneWidget);

    await tester.tap(find.text('زیادکردن'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(ChoiceChip, 'پێڵاو'), findsOneWidget);
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'تۆمارکردن')).onPressed, isNull);
    await tester.tap(find.widgetWithText(ChoiceChip, 'پێڵاو'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'تۆمارکردن')).onPressed, isNotNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the supervisor sees no equipment/badge controls', (tester) async {
    tester.view.physicalSize = const Size(1080, 9000);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(
      home: WorkerProfileScreen(
        workerId: 1,
        mode: ProfileMode.supervisor,
        teams: _teams,
        shifts: _shifts,
        loader: () async => (_worker, null, const <WorkerDocument>[]),
        payLoader: () async => _history,
        staffLoader: () async => <Equipment>[],
      ),
    ));
    await tester.pumpAndSettle();
    expect(find.text('جل و ئامێر'), findsNothing);
    expect(find.text('باجی کرێکار'), findsNothing);
  });
}
