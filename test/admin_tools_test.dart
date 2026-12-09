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

  test('account cards with a login QR', () async {
    final a = CreatedAccount.fromMap({
      'worker_id': 7,
      'name': 'ئەحمەد کەریم',
      'phone': '07501112233',
      'team': 'street',
      'password': '482913',
      'qr': 'KWA1:${'aB3_-' * 6}Zz',
    });
    expect(a.status, 'created', reason: 'new cards have no status from the server');
    expect(a.qr, startsWith('KWA1:'));
    final b = const CreatedAccount(workerId: 8, name: 'ب', phone: '07', team: 'street', password: '1', status: 'created')
        .withQr('KWA1:x');
    expect(b.qr, 'KWA1:x');
    expect(b.password, '1');
    final pdf = await AccountService.slipsPdf([a, b.withQr(null)], (_) => 'سەر جادە');
    expect(String.fromCharCodes(pdf.take(5)), '%PDF-');
    final out = Platform.environment['SHOT_DIR'];
    if (out != null) File('$out/qr_cards.pdf').writeAsBytesSync(pdf);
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

  test('admin notifications: only increases, none on first run, per-type switch', () {
    final now = AdminAlerts.fromJson({'requests': 3, 'leaves': 1, 'complaints': 2, 'mocked': 1,
        'not_submitted': ['ناوبازاڕ — شەفتی بەیانیان']})!;
    expect(AdminAlerts.diff(null, now), isEmpty, reason: 'first run on this phone');

    final before = ({'requests': 1, 'leaves': 1, 'complaints': 3, 'mocked': 0}, <String>{});
    final out = AdminAlerts.diff(before, now);
    expect([for (final o in out) o.$1], ['requests', 'mocked', 'not_submitted']);
    expect(out.first.$2, 'داواکاریی نوێی چاودێر');
    expect(out.first.$3, '2 دانەی نوێ • کۆی چاوەڕوان: 3');
    expect(out[2].$3, 'ناوبازاڕ — شەفتی بەیانیان');

    // دوای پەسەندکردن ژمارە کەم دەبێتەوە: ئاگادارکردنەوە نییە
    final after = AdminAlerts.fromJson({'requests': 2})!;
    expect(AdminAlerts.diff(({'requests': 3}, <String>{}), after), isEmpty);

    // کوژاندنەوەی جۆرێک
    final off = AdminAlerts.diff(before, now, off: {'requests', 'field'});
    expect([for (final o in off) o.$1], ['not_submitted']);
    expect(AdminAlerts.groupOf('gps_off'), 'field');
  });
}
