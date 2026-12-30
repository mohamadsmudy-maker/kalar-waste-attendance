// lib/services/start_reminders.dart
//
// 🔔 بیرخستنەوەی کرێکار لەسەر مۆبایلەکەی خۆی (بێ ئینتەرنێتیش کار دەکات):
//   ١) 15 خولەک پێش سەرەتای کار
//   ٢) ئەگەر هێشتا دەستی پێ نەکردبوو، پێش داخستنی دوگمەکە
// ڕۆژی پشوو و مۆڵەت لە [MyStarts]دا نین، و کە دەستی پێکرد ئەوانەی ئەو شەفتە لادەبرێن.
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

import 'duty_service.dart';
import 'features.dart';
import 'my_starts.dart';
import 'server_clock.dart';
import 'supervisor_reminders.dart' show PlannedReminder;

class StartReminders {
  StartReminders._();

  static const before = Duration(minutes: 15);
  static const _baseId = 5200;
  static const maxCount = 40;

  /// ئاگادارییەکان (بێ دانان) — بۆ تاقیکردنەوەش
  static List<PlannedReminder> plan(MyStarts data, {required DateTime now, bool Function(MyStart s)? done}) {
    final out = <PlannedReminder>[];
    void add(DateTime at, String title, String body) {
      if (at.isAfter(now) && out.length < maxCount) out.add(PlannedReminder(_baseId + out.length, at.toUtc(), title, body));
    }

    for (final s in data.list) {
      if (s.started || (done?.call(s) ?? false)) continue;
      final until = s.until;
      // سەیارەی گۆڕدراو یان هێنراو لەوانەیە سەرەتای خۆی هەبێت
      final due = until?.subtract(Duration(minutes: data.late)) ?? s.at;
      add(
        due.subtract(before),
        '⏰ کارەکەت دوای ${before.inMinutes} خولەک دەست پێ دەکات',
        '${s.name}: ${clock(due)}. کە گەیشتیتە شوێنی ئامادەبوون، ئەپەکە بکەرەوە و «دەستپێکردنی کار» دابگرە.'
            '${until == null ? '' : ' دوا کات: ${clock(until)}.'}',
      );
      final half = until == null ? before.inMinutes : (data.late ~/ 2).clamp(1, before.inMinutes);
      add(
        due.add(Duration(minutes: half)),
        '⚠️ هێشتا دەستت بە کار نەکردووە',
        until == null
            ? '${s.name} ${clock(due)} دەستی پێکرد. ئەپەکە بکەرەوە و «دەستپێکردنی کار» دابگرە.'
            : 'تا ${clock(until)} کاتت هەیە. دوای ئەوە بە ئامادەنەبوو دەژمێردرێیت.',
      );
    }
    return out;
  }

  /// "5:30 ب.ن"
  static String clock(DateTime t) {
    final l = t.toLocal(), h = l.hour % 12 == 0 ? 12 : l.hour % 12;
    return '$h:${'${l.minute}'.padLeft(2, '0')} ${l.hour < 12 ? 'ب.ن' : 'د.ن'}';
  }

  /// بۆ تاقیکردنەوە دەگۆڕدرێت: هەموو کۆنەکان لادەبات و ئەمانە دادەنێت
  @visibleForTesting
  static Future<void> Function(List<PlannedReminder> list) setter = _set;

  static String? _last;
  static bool _busy = false;
  static List<PlannedReminder>? _next;

  /// دوای هەر گۆڕانێک: کاتەکان لە سێرڤەرەوە هاتن، دەستی پێکرد، کۆتایی هات، سویچەکە گۆڕا.
  /// [ready]: دەتوانێت دەست پێ بکات (وێنەکەی پەسەند کراوە)
  static Future<void> refresh({bool ready = true}) async {
    if (!ready || !FeatureService.current.value.startReminders) return _apply(const []);
    final data = MyStarts.current.value, duty = DutyService.instance;
    if (data == null) return; // هێشتا کاتەکان نازانین: ئەوانەی پێشتر دانراون دەمێننەوە
    return _apply(plan(data,
        now: ServerClock.now(),
        done: (s) => (duty.active && duty.shift == s.shift && _today(s)) || duty.doneOn(s.day, s.shift)));
  }

  /// دەوامەکەی ئێستا هی ئەم شەفتەیە (نەک هەمان شەفتی ڕۆژانی داهاتوو)
  static bool _today(MyStart s) {
    final began = DutyService.instance.startedAt;
    return began != null && !began.isBefore(s.at.subtract(const Duration(hours: 1))) && began.isBefore(s.end);
  }

  /// چوونەدەرەوە: ئاگادارییەکانی ئەم کەسە لەسەر مۆبایلەکە نامێننەوە
  static Future<void> clear() => _apply(const []);

  /// یەک لە دوای یەک؛ ئەگەر لە کاتی داناندا گۆڕا، تەنها دوایینیان دادەنرێت
  static Future<void> _apply(List<PlannedReminder> list) async {
    _next = list;
    if (_busy) return;
    _busy = true;
    try {
      while (_next != null) {
        final now = _next!;
        _next = null;
        final key = [
          _skew.inMinutes,
          for (final r in now) '${r.id} ${r.atUtc.toIso8601String()} ${r.title} ${r.body}',
        ].join('\n');
        if (key == _last) continue;
        try {
          await setter(now);
          _last = key;
        } catch (e) {
          debugPrint('⚠️ start reminders: $e');
        }
      }
    } finally {
      _busy = false;
    }
  }

  @visibleForTesting
  static void resetForTest() {
    _last = null;
    _next = null;
    _busy = false;
    setter = _set;
  }

  /// کاتژمێری مۆبایل هەڵەیە؟ ئاگادارییەکان بە کاتژمێری مۆبایل دادەنرێن
  static Duration get _skew => ServerClock.skew ?? Duration.zero;

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  static Future<void> _set(List<PlannedReminder> list) async {
    if (kIsWeb || (defaultTargetPlatform != TargetPlatform.android && defaultTargetPlatform != TargetPlatform.iOS)) return;
    if (!_ready) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_logo'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      _ready = true;
    }
    for (var id = _baseId; id < _baseId + maxCount; id++) {
      await _plugin.cancel(id: id);
    }
    if (list.isEmpty) return;
    // بێ مۆڵەتی «ئاگاداری لە کاتی خۆیدا» ئەندرۆید لەوانەیە کاتژمێرێک دوای بخات
    final android = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    final exact = await android?.canScheduleExactNotifications() ?? false;
    final skew = _skew;
    for (final r in list) {
      await _plugin.zonedSchedule(
        id: r.id,
        title: r.title,
        body: r.body,
        scheduledDate: tz.TZDateTime.from(r.atUtc.add(skew), tz.UTC),
        androidScheduleMode: exact ? AndroidScheduleMode.exactAllowWhileIdle : AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'start',
            'بیرخستنەوەی سەرەتای کار',
            importance: Importance.max,
            priority: Priority.high,
            // دەقی درێژ بە تەواوی دەردەکەوێت
            styleInformation: BigTextStyleInformation(r.body),
          ),
          iOS: const DarwinNotificationDetails(presentSound: true),
        ),
      );
    }
  }
}
