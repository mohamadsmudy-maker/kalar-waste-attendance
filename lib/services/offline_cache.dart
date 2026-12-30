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

import 'connectivity.dart';
import 'offline_http.dart';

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

/// هەڵەیەکی کاتی: ئینتەرنێت نییە، یان سێرڤەر خۆی سەرقاڵە (statement timeout، deadlock، 429، 5xx) یان
/// کلیلی چوونەژوورەوە بەسەرچووە. سێرڤەر کارەکەی ڕەت نەکردووەتەوە، بۆیە کاری هەڵگیراو دەبێت بمێنێتەوە.
bool isTemporaryError(Object e) {
  if (isNetworkError(e) || e is AuthException) return true;
  final code = switch (e) {
    PostgrestException(:final code) => code ?? '',
    StorageException(:final statusCode) => statusCode ?? '',
    _ => '',
  };
  // کۆدی HTTP (وەڵامێک کە JSON نەبوو)
  if (code.length == 3) return const {'401', '408', '425', '429'}.contains(code) || code.startsWith('5');
  return code.startsWith('PGRST0') || // PostgREST ناگاتە بنکەی داتا
      code.startsWith('PGRST3') || // کلیلی چوونەژوورەوە
      code == '55P03' || // lock_timeout
      (code.length == 5 && const {'08', '40', '53', '57', '58'}.contains(code.substring(0, 2)));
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

  /// وەشانێکی هەڵگیراو هەیە: زیاتر لەمە چاوەڕێی سێرڤەر ناکرێت
  static const patience = Duration(seconds: 8);

  /// چاوەڕێی [live] دەکات، بەڵام هەر کاتێک زانرا سێرڤەر ناگات یەکسەر واز دەهێنێت
  /// (داواکارییەکە خۆی لە پشتەوە بەردەوام دەبێت).
  static Future<T> untilOffline<T>(Future<T> live, Duration within) async {
    if (offline.value) return live.timeout(within);
    final gate = Completer<T>();
    void stop() {
      if (offline.value && !gate.isCompleted) gate.completeError(TimeoutException('offline'));
    }

    offline.addListener(stop);
    try {
      return await Future.any([live, gate.future]).timeout(within);
    } finally {
      offline.removeListener(stop);
    }
  }

  static dynamic _saved(String raw) {
    final m = jsonDecode(raw) as Map;
    savedAt = DateTime.tryParse('${m['at']}');
    return m['data'];
  }

  /// دوایین وەشانی هەڵگیراو بەبێ پرسیارکردن لە سێرڤەر (null = نییە)
  static Future<dynamic> peek(String key) async {
    final raw = (await SharedPreferences.getInstance()).getString(_key(key));
    return raw == null ? null : (jsonDecode(raw) as Map)['data'];
  }

  /// 📝 شتێکی خودی ئەپەکە، نەک وەڵامی سێرڤەر (بۆ نموونە نیشانە نەنێردراوەکان): [peek] دەیخوێنێتەوە،
  /// null دەیسڕێتەوە، و لە کاتی چوونەدەرەوەدا لەگەڵ ئەوانی تر لادەچێت
  static Future<void> keep(String key, Object? data) async {
    final k = _key(key);
    final p = await SharedPreferences.getInstance();
    data == null
        ? await p.remove(k)
        : await p.setString(k, jsonEncode({'at': DateTime.now().toIso8601String(), 'data': data}));
  }

  /// [network] لە سێرڤەر وەردەگرێت (JSON: List/Map/String/num)؛ سەرکەوتوو ← هەڵدەگیرێت.
  /// بێ ئینتەرنێت ← یەکسەر دوایین وەشانی هەڵگیراو؛ ئەگەر نەبوو هەڵەکە دەگەڕێتەوە.
  static Future<dynamic> fetch(String key, Future<dynamic> Function() network,
      {Duration timeout = const Duration(seconds: 15)}) async {
    final k = _key(key);
    final p = await SharedPreferences.getInstance();
    if (offline.value) {
      final raw = p.getString(k);
      if (raw != null) {
        AppConnectivity.nudge();
        return _saved(raw);
      }
    }
    try {
      final hits = OfflineHttpClient.cacheHits;
      final live = network();
      final data = await (p.containsKey(k) ? untilOffline(live, patience) : live.timeout(timeout));
      // وەڵامەکە لە هەڵگیراوی http ـەوە بوو: کۆنە، بۆیە کاتەکەی نوێ ناکرێتەوە
      if (OfflineHttpClient.cacheHits == hits) {
        offline.value = false;
        unawaited(p
            .setString(k, jsonEncode({'at': DateTime.now().toIso8601String(), 'data': data}))
            .catchError((_) => false));
      }
      return data;
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      offline.value = true;
      final raw = p.getString(k);
      if (raw == null) rethrow;
      debugPrint('📴 offline: $key from cache ($savedAt)');
      return _saved(raw);
    }
  }

  /// لە کاتی چوونەدەرەوە
  static Future<void> clearUser() async {
    await OfflineHttpClient.clearAll();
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
    this.trusted = false,
    this.uid = '',
  });

  /// ئایا [savedAt] لە کاتژمێری سێرڤەرەوەیە (نەک کاتی مۆبایل)
  final bool trusted;

  /// کێ ناردی: بە ئەکاونتی کەسێکی تر نانێردرێت
  final String uid;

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
       'lat': lat, 'lng': lng, 'acc': accuracy, 'trusted': trusted, 'uid': uid};

  factory PendingSubmission.fromJson(Map<String, dynamic> m) => PendingSubmission(
        team: '${m['team']}',
        shift: '${m['shift']}',
        absent: [for (final x in (m['absent'] as List? ?? const [])) (x as num).toInt()],
        date: m['date'] as String?,
        savedAt: DateTime.tryParse('${m['at']}') ?? DateTime.now(),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        accuracy: (m['acc'] as num?)?.toDouble(),
        trusted: m['trusted'] == true,
        uid: '${m['uid'] ?? ''}',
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

  // خوێندن و نووسینی لیستەکە یەک لە دوای یەک (add و flush پێکەوە یەکتری ناسڕنەوە)
  static Future<void> _lock = Future.value();
  static Future<T> _locked<T>(Future<T> Function() fn) {
    final r = _lock.then((_) => fn());
    _lock = r.then((_) {}, onError: (_) {});
    return r;
  }

  /// تەنها بۆ تاقیکردنەوە: وەک کردنەوەی نوێی ئەپەکە (قوفڵی تاقیکردنەوەی پێشوو هەرگیز ناکرێتەوە)
  @visibleForTesting
  static void debugRestart() {
    _lock = Future.value();
    _timer?.cancel();
    _timer = null;
    _flushing = false;
    pending.value = 0;
  }

  static bool _same(PendingSubmission a, PendingSubmission b) =>
      a.team == b.team && a.shift == b.shift && a.date == b.date && a.savedAt == b.savedAt;

  /// هەمان تیم/شەفت/ڕۆژ تەنها دوایین ناردن دەمێنێت
  static Future<void> add(PendingSubmission s) => _locked(() async {
        final list = (await _load())
          ..removeWhere((x) => x.team == s.team && x.shift == s.shift && x.date == s.date)
          ..add(s);
        await _save(list);
        _ensureTimer();
      });

  /// ئایا لیستی ئەم تیم/شەفت/ڕۆژە نێردراوە و چاوەڕێی ئینتەرنێتە؟
  static Future<PendingSubmission?> find(String team, String shift, String date) => _locked(() async =>
      (await _load()).where((s) => s.team == team && s.shift == shift && s.date == date).firstOrNull);

  static String get uid {
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? '';
    } catch (_) {
      return '';
    }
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

  /// کارەکانی پێشتر (بۆ نموونە جێگرەوە) دەبێت پێش لیستەکە بگەن، چونکە دوای لیستەکە قوفڵ دەبێت.
  /// false = هێشتا ئینتەرنێت نییە.
  static Future<bool> Function()? before;

  static Future<void> flush() async {
    final send = sender;
    if (_flushing || send == null) return;
    _flushing = true;
    try {
      final list = await _locked(_load);
      if (list.isNotEmpty && before != null && !await before!()) return;
      final done = <PendingSubmission>[];
      final me = uid;
      for (final s in list) {
        if (s.uid.isNotEmpty && s.uid != me) continue; // چاوەڕێی خاوەنەکەی دەکات
        try {
          final r = await send(s);
          lastResult.value = ('${s.team}/${s.shift}', r);
          done.add(s);
        } catch (e) {
          if (!isTemporaryError(e)) {
            lastResult.value = ('${s.team}/${s.shift}', 'error');
            done.add(s);
          } // ئینتەرنێت نییە یان سێرڤەر سەرقاڵە: دەمێنێتەوە بۆ جاری داهاتوو
        }
      }
      // تەنها ئەوانەی نێردران لادەبرێن؛ ئەوەی لە کاتی ناردندا زیاد کرا (یان نوێ کرایەوە) دەمێنێت
      final left = await _locked(() async {
        final now = (await _load())..removeWhere((x) => done.any((d) => _same(d, x)));
        await _save(now);
        return now;
      });
      if (left.isEmpty) {
        _timer?.cancel();
        _timer = null;
      }
    } finally {
      _flushing = false;
    }
  }
}
