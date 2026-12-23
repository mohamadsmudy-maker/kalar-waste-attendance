// lib/services/server_clock.dart
//
// ⏰ کاتژمێری سێرڤەر: ئەپ کات و بەروار لە سێرڤەر وەردەگرێت، نەک لە مۆبایل.
//
// لە هەر پەیوەندییەکی سەرکەوتوو بە سێرڤەر کاتی ڕاستەقینە وەردەگیرێت و
// لەوێوە بە Stopwatch (کاتژمێرێکی ناوخۆیی کە بە گۆڕینی کاتی مۆبایل ناگۆڕێت)
// بەردەوام دەبێت، بۆیە بێ ئینتەرنێتیش کاتەکە ڕاستە.
//
// ئەگەر مۆبایل بخەوێت (sleep) Stopwatch دەوەستێت؛ لەو کاتەدا کاتی مۆبایل
// پێشکەوتووترە و ئەو بەکاردێت — بەڵام گەڕاندنەوەی کاتی مۆبایل بۆ دواوە
// (بۆ ئەوەی کرێکار وا دەربخات زووتر هاتووە) هیچ کاریگەرییەکی نییە.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ServerClock {
  ServerClock._();

  static DateTime? _serverAt;
  static DateTime? _deviceAt;
  static final Stopwatch _sw = Stopwatch();
  static Duration? _skew;

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  @visibleForTesting
  static DateTime Function() deviceNow = DateTime.now;

  /// ئایا کاتی سێرڤەرمان هەیە (لەم کردنەوەیەی ئەپدا)
  static bool get trusted => _serverAt != null;

  /// جیاوازی کاتی مۆبایل لەگەڵ سێرڤەر (موجەب = مۆبایل لە پێشە)
  static Duration? get skew => _skew;

  /// کاتی مۆبایل زیاتر لە ٢ خولەک هەڵەیە؟
  static bool get phoneClockWrong => (_skew?.inSeconds.abs() ?? 0) > 120;

  /// کاتی ڕاستەقینە (بە ناوچەی کاتی مۆبایل بۆ پیشاندان)
  static DateTime now() {
    final server = _serverAt;
    if (server == null) return _offlineNow();
    final byStopwatch = _sw.elapsed;
    final byPhone = deviceNow().difference(_deviceAt!);
    // گەڕاندنەوەی کاتی مۆبایل بۆ دواوە پشتگوێ دەخرێت؛ خەوتنی مۆبایل (Stopwatch دەوەستێت) ڕاست دەکرێتەوە
    final elapsed = byPhone > byStopwatch ? byPhone : byStopwatch;
    return server.add(elapsed).toLocal();
  }

  /// دوایین کاتی سێرڤەر و جیاوازی مۆبایل، لە کردنەوەی پێشووی ئەپەوە
  static DateTime? _knownServer;
  static Duration _knownSkew = Duration.zero;
  static const _kServer = 'clock.server', _kSkew = 'clock.skew';

  /// ئەپ بێ ئینتەرنێت کرایەوە: کاتی مۆبایل بە هەمان جیاوازی پێشوو ڕاست دەکرێتەوە،
  /// و هەرگیز ناگەڕێتەوە پێش دوایین کاتی سێرڤەر (گەڕاندنەوەی کاتژمێری مۆبایل سوودی نییە).
  static DateTime _offlineNow() {
    final phone = deviceNow(), known = _knownServer;
    if (known == null) return phone;
    final fixed = phone.subtract(_knownSkew);
    if (!fixed.isBefore(known)) return fixed;
    return phone.isBefore(known) ? known.toLocal() : phone;
  }

  /// لە main بانگ دەکرێت
  static Future<void> restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      _knownServer = DateTime.tryParse(p.getString(_kServer) ?? '');
      _knownSkew = Duration(seconds: p.getInt(_kSkew) ?? 0);
    } catch (_) {}
  }

  static Future<void> _remember() async {
    try {
      final p = await SharedPreferences.getInstance();
      await p.setString(_kServer, _serverAt!.toIso8601String());
      await p.setInt(_kSkew, _skew!.inSeconds);
    } catch (_) {}
  }

  static DateTime? _lastSync;

  /// کاتی سێرڤەر وەردەگرێت. [force] نەبێت، زیاتر لە ٥ خولەک جارێک نا.
  static Future<bool> sync({bool force = true, Duration timeout = const Duration(seconds: 8)}) async {
    if (!force && _lastSync != null && deviceNow().difference(_lastSync!).abs() < const Duration(minutes: 5)) {
      return true;
    }
    try {
      final before = deviceNow();
      final sw = Stopwatch()..start();
      final r = await Supabase.instance.client
          .rpc('server_clock', params: {'p_device_time': before.toUtc().toIso8601String()}).timeout(timeout);
      sw.stop();
      final server = DateTime.tryParse('${(r as Map)['now']}');
      if (server == null) return false;
      // نیوەی کاتی چوون و هاتن
      set(server.toUtc().add(sw.elapsed ~/ 2), deviceAt: before.add(sw.elapsed ~/ 2));
      unawaited(_remember());
      return true;
    } catch (e) {
      debugPrint('⏰ server clock offline: $e');
      return false;
    }
  }

  /// کاتی سێرڤەر دادەنێت (بۆ sync و تاقیکردنەوە)
  @visibleForTesting
  static void set(DateTime serverUtc, {DateTime? deviceAt}) {
    _deviceAt = deviceAt ?? deviceNow();
    _serverAt = serverUtc.toUtc();
    _skew = _deviceAt!.toUtc().difference(_serverAt!);
    _lastSync = _deviceAt;
    _sw
      ..reset()
      ..start();
  }

  @visibleForTesting
  static void reset() {
    _serverAt = null;
    _deviceAt = null;
    _skew = null;
    _lastSync = null;
    _knownServer = null;
    _knownSkew = Duration.zero;
    _sw
      ..stop()
      ..reset();
    deviceNow = DateTime.now;
  }
}
