// lib/services/supervisor_reminders.dart
//
// ⏰ ئاگادارکردنەوەی چاودێر: ١٥ خولەک پێش کۆتا کاتی ناردنی ئامادەنەبوون (بۆ هەر تیم و شەفتێکی).
// بۆ ٧ ڕۆژی داهاتوو لەسەر مۆبایلەکەی خۆی دادەنرێت (بێ ئینتەرنێتیش کار دەکات).
// ئەگەر ئەمڕۆ ناردی، ئاگادارکردنەوەی ئەمڕۆی ئەو شەفتە لادەبرێت. هەینی و پشووەکان ئاگادارکردنەوە نییە،
// مەگەر تیمەکە هەینی کار بکات (ناوبازاڕ).
import 'app_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// تیم و شەفتێک کە چاودێر دەبێت ئامادەنەبوونی بنێرێت
class ReminderSlot {
  const ReminderSlot({
    required this.teamName,
    required this.shiftName,
    required this.deadline,
    this.submittedToday = false,
    this.fridays = false,
  });

  /// تیمەکە هەینیش کار دەکات
  final bool fridays;

  final String teamName;
  final String shiftName;

  /// «HH:MM» بە کاتی عێراق
  final String deadline;
  final bool submittedToday;
}

class PlannedReminder {
  const PlannedReminder(this.id, this.atUtc, this.title, this.body);

  final int id;
  final DateTime atUtc;
  final String title;
  final String body;
}

class SupervisorReminders {
  static const minutesBefore = 15;
  static const days = 7;
  static const _baseId = 5000;
  static const _maxPerDay = 20;

  /// عێراق: UTC+3 (بێ کاتی هاوین)
  static const iraqOffset = Duration(hours: 3);

  /// کاتەکانی ئاگادارکردنەوە (بێ دانان) — بۆ تاقیکردنەوەش
  static List<PlannedReminder> plan(
    List<ReminderSlot> slots, {
    required DateTime nowUtc,
    Set<DateTime> holidays = const {},
  }) {
    final out = <PlannedReminder>[];
    final iraqNow = nowUtc.add(iraqOffset);
    final today = DateTime.utc(iraqNow.year, iraqNow.month, iraqNow.day);
    for (var d = 0; d < days; d++) {
      final day = today.add(Duration(days: d));
      if (holidays.contains(DateTime(day.year, day.month, day.day))) continue;
      for (var i = 0; i < slots.length && i < _maxPerDay; i++) {
        final s = slots[i];
        if (day.weekday == DateTime.friday && !s.fridays) continue;
        final p = s.deadline.split(':');
        final h = int.tryParse(p.first), m = p.length > 1 ? int.tryParse(p[1]) : 0;
        if (h == null || m == null) continue;
        if (d == 0 && s.submittedToday) continue;
        // کاتی عێراق ← UTC
        final at = DateTime.utc(day.year, day.month, day.day, h, m)
            .subtract(const Duration(minutes: minutesBefore))
            .subtract(iraqOffset);
        if (!at.isAfter(nowUtc)) continue;
        out.add(PlannedReminder(
          _baseId + d * _maxPerDay + i,
          at,
          '⏰ ${s.teamName} — ${s.shiftName}',
          '$minutesBefore خولەکی ماوە بۆ کۆتا کاتی ناردنی ئامادەنەبوون (${_pretty(s.deadline)}). ئەگەر نەتناردووە ئێستا بینێرە.',
        ));
      }
    }
    return out;
  }

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// هەموو ئاگادارکردنەوەکانی پێشوو لادەبات و نوێیان دادەنێت
  static Future<void> schedule(List<ReminderSlot> slots, {Set<DateTime> holidays = const {}}) async {
    if (kIsWeb) return;
    try {
      if (!_ready) {
        await _plugin.initialize(
          settings: const InitializationSettings(
            android: AndroidInitializationSettings('@drawable/ic_stat_logo'),
            iOS: DarwinInitializationSettings(),
          ),
        );
        await _plugin
            .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
            ?.requestNotificationsPermission();
        _ready = true;
      }
      for (var id = _baseId; id < _baseId + days * _maxPerDay; id++) {
        await _plugin.cancel(id: id);
      }
      // ⚙️ لە «ڕێکخستنەکان» کوژێنراوەتەوە: تەنها کۆنەکان لادەبرێن
      if (!AppSettings.supervisorReminders.value) return;
      for (final r in plan(slots, nowUtc: DateTime.now().toUtc(), holidays: holidays)) {
        await _plugin.zonedSchedule(
          id: r.id,
          title: r.title,
          body: r.body,
          scheduledDate: tz.TZDateTime.from(r.atUtc, tz.UTC),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails(
              'deadline',
              'کۆتا کاتی ئامادەنەبوون',
              importance: Importance.high,
              priority: Priority.high,
            ),
            iOS: DarwinNotificationDetails(presentSound: true),
          ),
        );
      }
    } catch (e) {
      debugPrint('⚠️ supervisor reminders: $e');
    }
  }
}

/// "13:00" ← "1:00 د.ن" (١٢ کاتژمێری)
String _pretty(String hhmm) {
  final p = hhmm.split(':');
  final h = p.length == 2 ? int.tryParse(p[0]) : null;
  if (h == null) return hhmm;
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${p[1].padLeft(2, '0')} ${h < 12 ? 'ب.ن' : 'د.ن'}';
}
