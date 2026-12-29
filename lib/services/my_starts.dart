// lib/services/my_starts.dart
//
// ⏰ تا کەی دەتوانم دەست بە کار بکەم؟
// دوای «late_minutes» خولەک لە سەرەتای کار دوگمەکە دادەخرێت و ئەو کەسە بە ئامادەنەبوو دەژمێردرێت.
// سێرڤەر کاتەکانی یەک هەفتە دەنێرێت (my_starts، بێ ڕۆژی پشوو و مۆڵەت) و لەسەر مۆبایل هەڵدەگیرێن،
// بۆیە دوگمەکە بێ ئینتەرنێتیش لە کاتی ڕاستدا دادەخرێت. بڕیاری کۆتایی هەمیشە لای سێرڤەرە.
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'duty_service.dart';
import 'features.dart';
import 'offline_cache.dart';
import 'server_clock.dart';

/// شەفتێک کە خۆم دەستی پێ دەکەم
class MyStart {
  const MyStart({
    required this.day,
    required this.shift,
    required this.at,
    required this.end,
    this.name = '',
    this.until,
    this.started = false,
  });

  /// ڕۆژی شەفتەکە (شەفتی شەو: ڕۆژی دەستپێکەکەی)
  final DateTime day;
  final String shift, name;

  /// سەرەتا و کۆتایی شەفتەکە
  final DateTime at, end;

  /// دوا کاتی دەستپێکردن؛ null = سنووری نییە
  final DateTime? until;

  /// سێرڤەر دەوامێکی هەیە (بە مۆبایلی خۆی یان هی چاودێر)
  final bool started;

  factory MyStart.fromMap(Map<String, dynamic> m) => MyStart(
        day: DateTime.parse('${m['day']}'),
        shift: '${m['shift']}',
        name: '${m['name'] ?? m['shift']}',
        at: DateTime.parse('${m['at']}').toLocal(),
        end: DateTime.parse('${m['end']}').toLocal(),
        until: DateTime.tryParse('${m['until'] ?? ''}')?.toLocal(),
        started: m['started'] == true,
      );
}

/// سنووری دەستپێکردنی شەفتەکەی ئێستا
class StartWindow {
  const StartWindow({required this.at, required this.until});

  /// کار کەی دەستی پێکرد
  final DateTime at;

  /// دوا کاتی دەستپێکردن
  final DateTime until;

  bool closed(DateTime now) => now.isAfter(until);
}

class MyStarts {
  const MyStarts({required this.from, required this.to, this.late = 30, this.list = const []});

  /// ئەو ڕۆژانەی سێرڤەر وەڵامی داونەتەوە: شەفتێک کە تێیدا نەبێت پشوو یان مۆڵەتە
  final DateTime from, to;

  /// چەند خولەک دوای سەرەتای کار
  final int late;
  final List<MyStart> list;

  factory MyStarts.fromMap(Map<String, dynamic> m) => MyStarts(
        from: DateTime.parse('${m['from']}'),
        to: DateTime.parse('${m['to']}'),
        late: (m['late'] as num?)?.toInt() ?? 30,
        list: [
          for (final e in (m['starts'] as List? ?? const [])) MyStart.fromMap(Map<String, dynamic>.from(e as Map)),
        ],
      );

  bool covers(DateTime now) {
    final d = DateTime(now.year, now.month, now.day);
    return !d.isBefore(from) && !d.isAfter(to);
  }

  static final ValueNotifier<MyStarts?> current = ValueNotifier(null);

  static const _key = 'my_starts';

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  @visibleForTesting
  static Future<dynamic> Function() loader = _fetch;
  static Future<dynamic> _fetch() async {
    // یەکەم جار: ئەوەی لەسەر مۆبایلە، تا وەڵامی سێرڤەر دێت
    if (current.value == null) _use(await OfflineCache.peek(_key));
    return OfflineCache.fetch(_key, () => Supabase.instance.client.rpc('my_starts'));
  }

  static void _use(dynamic data) {
    if (data is Map) current.value = MyStarts.fromMap(Map<String, dynamic>.from(data));
  }

  static Future<void> load() async {
    try {
      _use(await loader());
    } catch (e) {
      debugPrint('⚠️ my starts: $e');
    }
  }

  /// سنووری ئەم شەفتە لە ئێستادا؛ null = سنووری نییە (یاساکە کوژاوەیە، کاتی کار نییە، پشوو یان مۆڵەتە،
  /// چاودێرە، یان پێشتر لەم شەفتەدا دەستی پێکردووە)
  static StartWindow? window(WorkerShift s, {required String job, DateTime? at}) {
    final f = FeatureService.current.value, now = at ?? ServerClock.now();
    if (!f.lateIsAbsent || !s.self || (job != 'worker' && job != 'driver')) return null;
    final data = current.value, duty = DutyService.instance;
    if (data != null && data.covers(now)) {
      final e = data.list
          .where((x) =>
              x.shift == s.key && !now.isBefore(x.at.subtract(const Duration(hours: 1))) && now.isBefore(x.end))
          .firstOrNull;
      if (e == null || e.until == null || e.started || duty.doneOn(e.day, s.key)) return null;
      return StartWindow(at: e.at, until: e.until!);
    }
    // هێشتا وەڵامی سێرڤەر نەگەیشتووە: کاتی شەفتەکە خۆی (هەینی دیار نییە، بۆیە سنووری بۆ دانانرێت)
    final start = DutyService.shiftStart(s, now);
    if (start == null || start.weekday == DateTime.friday || duty.doneOn(start, s.key)) return null;
    return StartWindow(at: start, until: start.add(Duration(minutes: f.lateMinutes)));
  }
}
