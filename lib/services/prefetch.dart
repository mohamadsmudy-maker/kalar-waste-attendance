// lib/services/prefetch.dart
//
// 📦 ئەو پەڕانەی هێشتا نەکراونەتەوە پێشوەختە دەهێنێت، تا بێ ئینتەرنێتیش یەکەم جار بکرێنەوە:
//   • چاودێر: لیستی هەموو تیم و شەفتەکانی (نەک تەنها ئەوەی لەسەر شاشەیە)
//   • هەرکەسێک کرێکارە: «مووچە و لێبڕینەکانم» و شوێنی ناردنی ئامادەبوون
// هەمان فەنکشنی پەڕەکان بانگ دەکات، چونکە هەڵگرتنەکە بەپێی خودی داواکارییەکەیە.
import 'package:flutter/foundation.dart';

import 'attendance_point_service.dart';
import 'attendance_service.dart';
import 'offline_cache.dart';
import 'server_clock.dart';
import 'staff_tools.dart';

class Prefetch {
  Prefetch._();

  /// کێ چووەتە ژوورەوە (HomeGate دایدەنێت)
  static AppUser? _me;
  static DateTime? _at;
  static bool _running = false;

  /// زووتر لەمە دووبارە نابێتەوە؛ دەنا هەر کردنەوەیەکی ئەپەکە داتای مۆبایل خەرج دەکات
  static const _every = Duration(minutes: 30);

  static set me(AppUser? me) {
    if (me?.id != _me?.id) _at = null;
    _me = me;
  }

  static Future<void> run() async {
    final me = _me, last = _at, now = DateTime.now();
    if (me == null || _running || OfflineCache.offline.value) return;
    if (last != null && last.day == now.day && now.difference(last) < _every) return;
    _running = true;
    try {
      // با ئەو پەڕەیەی لەبەردەمیدایە یەکەم جار بار بێت
      await Future<void>.delayed(const Duration(seconds: 4));
      await load(me);
      if (!OfflineCache.offline.value) _at = DateTime.now();
    } finally {
      _running = false;
    }
  }

  /// یەک لە دوای یەک، بۆ ئەوەی ئینتەرنێتی لاواز بۆ خودی بەکارهێنەر بمێنێتەوە
  @visibleForTesting
  static Future<void> load(AppUser me) async {
    Future<T?> get<T>(Future<T> Function() call) async {
      if (OfflineCache.offline.value) return null;
      try {
        return await call();
      } catch (e) {
        debugPrint('⚠️ prefetch: $e');
        return null;
      }
    }

    if (me.isSupervisor) {
      final teams = await get(AttendanceService.myTeams) ?? const [];
      final shifts = await get(AttendanceService.shifts) ?? const [];
      for (final t in teams) {
        for (final s in shifts) {
          await get(() => AttendanceService.roster(t.key, s.key));
          await get(() => AttendanceService.status(t.key, s.key));
        }
      }
      await get(AttendanceService.allTeams);
    }
    final id = me.workerId;
    if (id == null) return;
    final now = ServerClock.now();
    final month = DateTime(now.year, now.month);
    await get(AttendancePointService.mine);
    await get(() => AttendanceService.myMonth(month));
    await get(() => AttendanceService.adjustments(month));
    await get(() => AttendanceService.myUnpaidDays(month));
    await get(() => AttendanceService.leaves(workerId: id));
    await get(Equipment.mine);
  }
}
