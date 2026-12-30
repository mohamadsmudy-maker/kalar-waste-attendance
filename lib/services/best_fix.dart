// 🎯 وردترین شوێن.
//
// خوێندنەوەی یەکەم زۆرجار لە تاوەر یان Wi-Fi ـە (±١٠٠ مەتر)، و geolocator دوای یەکەم وەڵام یەکسەر GPS
// دەکوژێنێتەوە؛ دووبارە پرسینیش هەمان وەڵام دەداتەوە. بۆیە لە ئەندرۆید GPS ـی خۆی مۆبایلەکە ([readGps])
// بەردەوام هەڵدەکرێت تا شوێنێکی ورد دێت. لە مۆبایلی تر چەند جارێکی تر دەپرسین و وردترینیان هەڵدەبژێرین.
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';

/// ئەوەندە وردە (مەتر) هیچی تری ناوێت
const clearFix = 20.0;

/// لەمە ناڕوونتر (مەتر) شوێنی تاوەرە، نەک هی کەسەکە (نەخشەکەش هەر لەوێوە «±» دەنووسێت)
const towerFix = 50.0;

const _gps = MethodChannel('kalar/gps');

/// 🛰 تەنها ئەندرۆید (GpsFix.kt): GPS تا [limit] کار دەکات و کە گەیشتە [enough] مەتر دەوەستێت.
/// null = هیچ ساتەلایتێکی نەدۆزیەوە (ژوورەوە) یان GPS کوژاوەیە.
Future<Position?> readGps(Duration limit, {double enough = clearFix}) async {
  final map = await _gps
      .invokeMapMethod<String, Object?>('read', {'ms': limit.inMilliseconds, 'enough': enough})
      .timeout(limit + const Duration(seconds: 3));
  return map == null ? null : Position.fromMap(map);
}

/// شوێنی ئێستای ئەم مۆبایلە، وردترینی بەردەست لە ماوەی [timeout]دا
Future<Position> currentFix({required Duration timeout, Duration? gpsTime}) => bestFix(
      (limit) => Geolocator.getCurrentPosition(
          locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: limit)),
      timeout: timeout,
      gpsTime: gpsTime,
    );

/// [read] یەک خوێندنەوە دەکات لە ماوەی [limit]دا. هەڵەی خوێندنەوەی یەکەم دەگەڕێتەوە بۆ
/// بانگکەر؛ هەڵەی دواتر کۆتایی بە باشترکردن دەهێنێت.
/// [gpsTime]: GPS چەند چاوەڕێ بکرێت (لە [timeout] تێناپەڕێت). بنەڕەت بۆ کاتێکە کەسێک چاوەڕێیە:
/// شوێنی تاوەر ١٥ چرکە، Wi-Fi ـی نزیک ٦ چرکە.
Future<Position> bestFix(
  Future<Position> Function(Duration limit) read, {
  required Duration timeout,
  double goodEnough = clearFix,
  int extraReads = 4,
  Duration pause = const Duration(milliseconds: 700),
  Duration? gpsTime,
}) async {
  final clock = Stopwatch()..start();
  var best = await read(timeout);
  // GPSی ساختە وەک خۆی دەگەڕێتەوە، تا بناسرێتەوە
  if (best.isMocked || best.accuracy <= goodEnough) return best;

  var more = extraReads;
  final left = timeout - clock.elapsed, want = gpsTime ?? Duration(seconds: best.accuracy > towerFix ? 15 : 6);
  final limit = want < left ? want : left;
  if (limit >= const Duration(seconds: 1)) {
    try {
      final p = await readGps(limit, enough: goodEnough);
      if (p != null && p.accuracy < best.accuracy) best = p;
      more = 1; // لەم ماوەیەدا لەوانەیە Wi-Fi شوێنێکی باشتری دۆزیبێتەوە
    } on MissingPluginException {
      // iPhone، وێب و ویندۆز
    } catch (e) {
      debugPrint('⚠️ gps: $e');
      more = 1;
    }
  }
  for (var i = 0; i < more && !best.isMocked && best.accuracy > goodEnough; i++) {
    await Future<void>.delayed(pause);
    try {
      final p = await read(const Duration(seconds: 3));
      if (p.accuracy < best.accuracy) best = p;
    } catch (_) {
      break;
    }
  }
  return best;
}
