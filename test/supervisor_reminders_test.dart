// test/supervisor_reminders_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:kalar_waste_attendance/services/supervisor_reminders.dart';

void main() {
  const slots = [
    ReminderSlot(teamName: 'سەر جادە', shiftName: 'شەفتی بەیانیان', deadline: '05:30', submittedToday: true),
    ReminderSlot(teamName: 'سەر جادە', shiftName: 'شەفتی ئێواران', deadline: '13:00'),
  ];

  test('15 minutes before each deadline, Iraq time, skipping Fridays and holidays', () {
    // سێشەممە 24/11/2026 کاتژمێر 04:00 ی عێراق = 01:00 UTC
    final now = DateTime.utc(2026, 11, 24, 1, 0);
    final plan = SupervisorReminders.plan(slots, nowUtc: now, holidays: {DateTime(2026, 11, 26)});
    // ئەمڕۆ: بەیانیان نێردراوە ← تەنها ئێواران (12:45 = 09:45 UTC)
    final today = plan.where((p) => p.atUtc.day == 24).toList();
    expect(today.length, 1);
    expect(today.single.atUtc, DateTime.utc(2026, 11, 24, 9, 45));
    expect(today.single.title, contains('شەفتی ئێواران'));
    // 26 پشووە، 27 هەینییە
    expect(plan.where((p) => p.atUtc.day == 26 || p.atUtc.day == 27), isEmpty);
    // بەیانیانی 25: 05:15 عێراق = 02:15 UTC
    expect(plan.any((p) => p.atUtc == DateTime.utc(2026, 11, 25, 2, 15)), isTrue);
    expect(plan.map((p) => p.id).toSet().length, plan.length, reason: 'unique ids');
  });

  test('a deadline that already passed today is not scheduled', () {
    final now = DateTime.utc(2026, 11, 24, 10, 0); // 13:00 ی عێراق
    final plan = SupervisorReminders.plan(slots, nowUtc: now);
    expect(plan.where((p) => p.atUtc.day == 24), isEmpty);
  });
}
