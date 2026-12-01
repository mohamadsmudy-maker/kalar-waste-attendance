// test/dashboard_test.dart — داشبۆردی ئامار: ژمارە بەپێی ڕۆژی هاتن = کۆی ڕۆژەکان ÷ 30
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/screens/admin/dashboard_screen.dart';
import 'package:kalar_waste_attendance/services/payroll_excel.dart';

void main() {
  test('workers by attendance days = total days / 30, drivers counted apart', () {
    final m = MonthSummary(DateTime(2026, 11), [
      for (var i = 0; i < 100; i++) PayrollRow(workerId: i, name: 'w', job: 'worker', shift: 'morning', workDays: 30, net: 1000),
      for (var i = 0; i < 100; i++) PayrollRow(workerId: 200 + i, name: 'w', job: 'worker', shift: 'morning', workDays: 0, net: 0),
      const PayrollRow(workerId: 900, name: 'd', job: 'driver', shift: 'morning', workDays: 15, net: 500),
    ]);
    expect(m.job('worker').count, 200);
    expect(m.job('worker').days, 3000);
    expect(m.job('worker').equivalent, 100);
    expect(m.job('worker').rate, 0.5);
    expect(m.job('driver').count, 1);
    expect(m.job('driver').equivalent, 0.5);
    expect(m.salary, 100500);
  });
}
