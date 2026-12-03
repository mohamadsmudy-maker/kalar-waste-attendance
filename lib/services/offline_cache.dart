// lib/services/offline_cache.dart
//
// 📴 کارکردن بەبێ ئینتەرنێت:
//   • OfflineCache: هەر وەڵامێکی سێرڤەر (لیستی کرێکاران، تیمەکان، شەفتەکان، پرۆفایل، ...)
//     لە مۆبایلەکەدا هەڵدەگیرێت. ئەگەر ئینتەرنێت نەبوو، دوایین وەشانی هەڵگیراو پیشان دەدرێت
//     و لە سەرەوەی شاشە نووسراوێک دەردەکەوێت.
//   • OfflineQueue: ناردنی ئامادەنەبوونی چاودێر بەبێ ئینتەرنێت هەڵدەگیرێت و کاتێک ئینتەرنێت
//     گەڕایەوە خۆکار دەنێردرێت.
// تەنها هەڵەی ئینتەرنێت جێگرەوەی هەڵگیراو وەردەگرێت؛ هەڵەی دەسەڵات (forbidden ...) وەک خۆی دەمێنێت.
import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// ئایا ئەم هەڵەیە لە نەبوونی ئینتەرنێتەوەیە؟
bool isNetworkError(Object e) {
  if (e is TimeoutException) return true;
  final s = '$e';
  return s.contains('SocketException') ||
      s.contains('Failed host lookup') ||
      s.contains('ClientException') ||
      s.contains('HandshakeException') ||
      s.contains('Connection refused') ||
      s.contains('Connection reset') ||
      s.contains('Network is unreachable') ||
      s.contains('AuthRetryableFetchException');
}

class OfflineCache {
  OfflineCache._();

  /// true = ئێستا زانیاریی هەڵگیراو پیشان دەدرێت (ئینتەرنێت نییە)
  static final ValueNotifier<bool> offline = ValueNotifier(false);

  /// کاتی دوایین زانیاریی هەڵگیراو کە پیشان دراوە
  static DateTime? savedAt;

  static String _key(String key) {
    String uid = 'anon';
    try {
      uid = Supabase.instance.client.auth.currentUser?.id ?? 'anon';
    } catch (_) {}
    return 'cache.$uid.$key';
  }

  /// [network] لە سێرڤەر وەردەگرێت (JSON: List/Map/String/num)؛ سەرکەوتوو ← هەڵدەگیرێت.
  /// بێ ئینتەرنێت ← دوایین وەشانی هەڵگیراو؛ ئەگەر نەبوو هەڵەکە دەگەڕێتەوە.
  static Future<dynamic> fetch(String key, Future<dynamic> Function() network,
      {Duration timeout = const Duration(seconds: 15)}) async {
    final k = _key(key);
    try {
      final data = await network().timeout(timeout);
      offline.value = false;
      unawaited(SharedPreferences.getInstance().then((p) =>
          p.setString(k, jsonEncode({'at': DateTime.now().toIso8601String(), 'data': data})).catchError((_) => false)));
      return data;
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(k);
      if (raw == null) rethrow;
      final m = jsonDecode(raw) as Map;
      offline.value = true;
      savedAt = DateTime.tryParse('${m['at']}');
      debugPrint('📴 offline: $key from cache ($savedAt)');
      return m['data'];
    }
  }

  /// لە کاتی چوونەدەرەوە
  static Future<void> clearUser() async {
    final p = await SharedPreferences.getInstance();
    final prefix = _key('');
    for (final k in p.getKeys().where((k) => k.startsWith(prefix)).toList()) {
      await p.remove(k);
    }
  }
}

/// ناردنی ئامادەنەبوونی چاودێر کە بە هۆی نەبوونی ئینتەرنێت دواخراوە
class PendingSubmission {
  const PendingSubmission({
    required this.team,
    required this.shift,
    required this.absent,
    this.date,
    required this.savedAt,
    this.lat,
    this.lng,
    this.accuracy,
  });

  /// 📍 شوێنی چاودێر لە کاتی ناردن
  final double? lat;
  final double? lng;
  final double? accuracy;

  final String team;
  final String shift;
  final List<int> absent;

  /// null = ئەمڕۆ (کاتی ناردن)؛ بەڵام ڕۆژەکە هەڵدەگیرێت بۆ ئەوەی دوای نیوەشەو هەڵە نەبێت
  final String? date;
  final DateTime savedAt;

  Map<String, dynamic> toJson() =>
      {'team': team, 'shift': shift, 'absent': absent, 'date': date, 'at': savedAt.toIso8601String(),
       'lat': lat, 'lng': lng, 'acc': accuracy};

  factory PendingSubmission.fromJson(Map<String, dynamic> m) => PendingSubmission(
        team: '${m['team']}',
        shift: '${m['shift']}',
        absent: [for (final x in (m['absent'] as List? ?? const [])) (x as num).toInt()],
        date: m['date'] as String?,
        savedAt: DateTime.tryParse('${m['at']}') ?? DateTime.now(),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        accuracy: (m['acc'] as num?)?.toDouble(),
      );
}

class OfflineQueue {
  OfflineQueue._();

  static const _k = 'offline.submissions';

  /// ژمارەی ناردنە چاوەڕوانەکان (بۆ پیشاندان)
  static final ValueNotifier<int> pending = ValueNotifier(0);

  /// ئەنجامی دوایین ناردنی دواخراو (بۆ ئاگادارکردنەوەی چاودێر): (تیم/شەفت، ئەنجام)
  static final ValueNotifier<(String, String)?> lastResult = ValueNotifier(null);

  static Timer? _timer;
  static bool _flushing = false;

  static Future<List<PendingSubmission>> _load() async {
    final p = await SharedPreferences.getInstance();
    final raw = p.getString(_k);
    if (raw == null) return [];
    try {
      return [for (final m in jsonDecode(raw) as List) PendingSubmission.fromJson(Map<String, dynamic>.from(m as Map))];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<PendingSubmission> list) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_k, jsonEncode([for (final s in list) s.toJson()]));
    pending.value = list.length;
  }

  /// هەمان تیم/شەفت/ڕۆژ تەنها دوایین ناردن دەمێنێت
  static Future<void> add(PendingSubmission s) async {
    final list = (await _load())
      ..removeWhere((x) => x.team == s.team && x.shift == s.shift && x.date == s.date)
      ..add(s);
    await _save(list);
    _ensureTimer();
  }

  static Future<void> init() async {
    pending.value = (await _load()).length;
    if (pending.value > 0) {
      _ensureTimer();
      unawaited(flush());
    }
  }

  static void _ensureTimer() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => flush());
  }

  /// هەوڵدانەوە؛ [send] ناردنی ڕاستەقینەیە (submit_attendance)
  static Future<String> Function(PendingSubmission)? sender;

  static Future<void> flush() async {
    final send = sender;
    if (_flushing || send == null) return;
    _flushing = true;
    try {
      final list = await _load();
      final left = <PendingSubmission>[];
      for (final s in list) {
        try {
          final r = await send(s);
          lastResult.value = ('${s.team}/${s.shift}', r);
        } catch (e) {
          if (isNetworkError(e)) {
            left.add(s); // هێشتا ئینتەرنێت نییە
          } else {
            lastResult.value = ('${s.team}/${s.shift}', 'error');
          }
        }
      }
      await _save(left);
      if (left.isEmpty) {
        _timer?.cancel();
        _timer = null;
      }
    } finally {
      _flushing = false;
    }
  }
}
