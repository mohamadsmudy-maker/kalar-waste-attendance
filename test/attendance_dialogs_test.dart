// test/attendance_dialogs_test.dart
//
// فۆرمی کرێکار و دیالۆگی ئیزافی/لێبڕین بێ هەڵەی ڕووکار دەکرێنەوە.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/attendance_widgets.dart';
import 'package:kalar_waste_attendance/services/attendance_service.dart';
import 'package:kalar_waste_attendance/services/features.dart';

const _shifts = [
  AttShift(key: 'morning', name: 'شەفتی بەیانیان'),
  AttShift(key: 'evening', name: 'شەفتی ئێواران'),
];

Future<BuildContext> _host(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 3200);
  tester.view.devicePixelRatio = 2.6;
  addTearDown(tester.view.reset);
  late BuildContext ctx;
  await tester.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) {
    ctx = c;
    return const SizedBox();
  }))));
  return ctx;
}

void main() {
  testWidgets('correction request: needs a reason, shows present → absent', (tester) async {
    final ctx = await _host(tester);
    final result = showCorrectionDialog(ctx, name: 'ئەحمەد', nowPresent: true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('نەهاتوو'), findsOneWidget);
    final send = find.widgetWithText(FilledButton, 'ناردن بۆ سەرپەرشتیار');
    expect(tester.widget<FilledButton>(send).onPressed, isNull);
    await tester.tap(find.text('بە هەڵە نیشانم کرد'));
    await tester.pumpAndSettle();
    await tester.tap(send);
    await tester.pumpAndSettle();
    expect(await result, 'بە هەڵە نیشانم کرد');
  });

  testWidgets('«came later» is no reason for a correction while late means absent', (tester) async {
    addTearDown(() => FeatureService.current.value = const Features());
    for (final strict in [true, false]) {
      FeatureService.current.value = Features({'late_is_absent': strict});
      final ctx = await _host(tester);
      showCorrectionDialog(ctx, name: 'ئەحمەد', nowPresent: false);
      await tester.pumpAndSettle();
      expect(find.text('دواتر هات'), strict ? findsNothing : findsOneWidget);
      expect(find.text('بە هەڵە نیشانم کرد'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('admin worker form returns both shifts with salaries', (tester) async {
    final ctx = await _host(tester);
    final result = showWorkerForm(ctx, title: 'کرێکاری نوێ', shifts: _shifts, withSalary: true);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);

    await tester.enterText(find.byType(TextField).first, 'ئەحمەد محەمەد');
    await tester.tap(find.text('شەفتی ئێواران'));
    await tester.pumpAndSettle();
    final salaries = find.widgetWithText(TextField, 'مووچەی مانگانەی شەفتی بەیانیان');
    await tester.enterText(salaries, '300000');
    await tester.enterText(find.widgetWithText(TextField, 'مووچەی مانگانەی شەفتی ئێواران'), '300');
    // ئێواران بە دۆلار
    await tester.tap(find.text('\$').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('پاشەکەوت'));
    await tester.pumpAndSettle();

    final f = await result;
    expect(f!.name, 'ئەحمەد محەمەد');
    expect([for (final s in f.shifts) '${s.shift}:${s.salary}:${s.currency}'], ['morning:300000:IQD', 'evening:300:USD']);
    expect(f.job, 'worker', reason: 'admin form returns the job');
  });

  testWidgets('supervisor form hides salaries', (tester) async {
    final ctx = await _host(tester);
    showWorkerForm(ctx, title: 'داوای زیادکردنی کرێکار', shifts: _shifts);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('مووچە'), findsNothing);
  });

  testWidgets('overtime / deduction dialog opens', (tester) async {
    final ctx = await _host(tester);
    showAdjustmentDialog(ctx, workerId: 1, workerName: 'کەریم', kind: 'overtime', shifts: _shifts, shift: 'morning');
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('کەریم'), findsOneWidget);
    expect(find.text('بە ڕۆژ'), findsOneWidget, reason: 'overtime defaults to days');
    expect(find.textContaining('بۆ نموونە 6'), findsOneWidget);
    await tester.tap(find.text('بە پارە'));
    await tester.pump();
    expect(find.text('بڕ (دینار)'), findsOneWidget);
    await tester.tap(find.text('لێبڕین'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('leave request form', (tester) async {
    final ctx = await _host(tester);
    final result = showLeaveForm(ctx, title: 'داوای مۆڵەت', today: DateTime(2026, 11, 23), shifts: _shifts);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('نەخۆشی'), findsOneWidget);
    await tester.tap(find.text('کاری تایبەت'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'هۆکار / تێبینی'), 'سەفەر');
    expect(find.byKey(const Key('leave-days')), findsOneWidget);
    expect(find.text('3 ڕۆژ'), findsOneWidget, reason: 'the quick choice');
    await tester.tap(find.text('3 ڕۆژ'));
    await tester.pump();
    expect(find.text('3 ڕۆژ'), findsNWidgets(2), reason: 'the choice and the total');
    await tester.ensureVisible(find.byKey(const Key('leave-save')));
    await tester.tap(find.byKey(const Key('leave-save')));
    await tester.pumpAndSettle();
    final f = await result;
    expect(f!.kind, 'personal');
    expect(f.to, DateTime(2026, 11, 25));
    expect(find.text('مۆڵەتی ساڵانە'), findsNothing);
    expect(f.note, 'سەفەر');
    expect(f.from, DateTime(2026, 11, 23));
    expect(f.shift, isNull, reason: 'all shifts by default');
  });

  testWidgets('a worker asking for leave must write the reason', (tester) async {
    final ctx = await _host(tester);
    final result = showLeaveForm(ctx, title: 'داوای مۆڵەت', today: DateTime(2026, 11, 23));
    await tester.pumpAndSettle();
    expect(find.text('پێویستە'), findsOneWidget);
    expect(find.textContaining('سەرەتا دەچێت بۆ چاودێرەکەت'), findsOneWidget);
    final save = find.byKey(const Key('leave-save'));
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNull, reason: 'no reason yet');
    await tester.enterText(find.widgetWithText(TextField, 'هۆکار / تێبینی'), 'نەخۆشم');
    await tester.pump();
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect((await result)!.note, 'نەخۆشم');
  });

  testWidgets('a supervisor asking for a worker: the reason is optional', (tester) async {
    final ctx = await _host(tester);
    showLeaveForm(ctx, title: 'مۆڵەت', today: DateTime(2026, 11, 23), workerName: 'ئەحمەد');
    await tester.pumpAndSettle();
    expect(find.text('ئارەزوومەندانە'), findsOneWidget);
    final save = find.byKey(const Key('leave-save'));
    await tester.ensureVisible(save);
    expect(tester.widget<FilledButton>(save).onPressed, isNotNull);
  });

  testWidgets('supervisor fine: pick a reason, amount is fixed', (tester) async {
    final ctx = await _host(tester);
    showAdjustmentDialog(ctx,
        workerId: 1,
        workerName: 'کەریم',
        kind: 'deduction',
        shifts: _shifts,
        reasonsLoader: () async => const [
              FineReason(id: 1, title: 'هێلەکی لەبەر نەکردووە', amount: 5000),
              FineReason(id: 2, title: 'کارەکەی بە باشی نەکردووە', amount: 10000),
            ]);
    await tester.pumpAndSettle();
    expect(find.text('هێلەکی لەبەر نەکردووە'), findsOneWidget);
    expect(find.text('5,000'), findsOneWidget);
    await tester.tap(find.text('هێلەکی لەبەر نەکردووە'));
    await tester.pump();
    final amount = tester.widget<TextField>(find.widgetWithText(TextField, 'بڕ (دینار)'));
    expect(amount.controller!.text, '5000');
    expect(amount.enabled, isFalse, reason: 'supervisors cannot change the amount');
    await tester.tap(find.text('هۆکاری تر'));
    await tester.pump();
    expect(tester.widget<TextField>(find.widgetWithText(TextField, 'بڕ (دینار)')).enabled, isTrue);
    expect(find.text('ڕوونکردنەوە (پێویستە)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'بڕ (دینار)'), '7500');
    await tester.pump();
    expect(find.text('تۆمارکردنی لێبڕین • 7,500'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
