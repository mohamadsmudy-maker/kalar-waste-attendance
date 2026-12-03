import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/admin_tools.dart';
import 'package:kalar_waste_attendance/services/guides_pdf.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('account cards PDF: one page per 10 workers', () async {
    final list = [
      for (var i = 0; i < 12; i++)
        CreatedAccount(workerId: i, name: 'کرێکاری ژمارە $i', phone: '0750000000$i', team: 'street', password: '12345$i', status: 'created'),
    ];
    final pdf = await AccountService.slipsPdf(list, (_) => 'کرێکارانی سەر جادە');
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final out = Platform.environment['SHOT_DIR'];
    if (out != null) File('$out/cards.pdf').writeAsBytesSync(pdf);
  });

  test('payslips PDF: three per page', () async {
    final rows = [
      for (var i = 0; i < 4; i++)
        PayrollRow(workerId: i, name: 'کرێکاری $i', job: 'worker', shift: 'morning', team: 'street', title: 'ژینگەپارێز',
            monthlySalary: 330000, daysAbsent: i, workDays: 30 - i, deductions: i == 1 ? 10000 : 0, overtime: i == 2 ? 25000 : 0,
            net: 330000 - i * 11000, notes: i == 0 ? '' : '$i ڕۆژ ئامادەنەبوون'),
    ];
    final pdf = await PayslipPdf.build(rows, DateTime(2026, 11), teamName: (_) => 'سەر جادە', shiftName: (_) => 'بەیانیان');
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final out = Platform.environment['SHOT_DIR'];
    if (out != null) File('$out/payslips.pdf').writeAsBytesSync(pdf);
  });

  test('printed guides: worker, phone settings, supervisor', () async {
    final pdf = await GuidesPdf.build();
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final out = Platform.environment['SHOT_DIR'];
    if (out != null) File('$out/guides.pdf').writeAsBytesSync(pdf);
  });

  test('build number from the APK file name', () {
    expect(UpdateService.buildFromName('ghiyabat-karkaran-29612345.apk'), 29612345);
    expect(UpdateService.buildFromName('ghiyabat-karkaran.apk'), isNull);
  });

  test('alerts in Kurdish', () {
    final a = AdminAlerts.fromJson({'requests': 2, 'mocked': 1, 'not_submitted': ['ناوبازاڕ — شەفتی بەیانیان']})!;
    expect(a.lines, ['داواکاریی زیادکردن/لابردن/چاککردن: 2', 'GPSی ساختە ئەمڕۆ: 1', 'ئامادەنەبوون نەنێردراوە: ناوبازاڕ — شەفتی بەیانیان']);
    expect(a.total, 4);
  });
}
