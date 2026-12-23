// 🎯 «شوێنی ورد» یان تەنها «شوێنی نزیکەیی»؟
//
// ئەندرۆید ١٢+ و iOS ١٤+ ڕێگە دەدەن کەسەکە تەنها شوێنی نزیکەیی بدات (Approximate): ئەو کاتە
// شوێنەکە دەکرێت نزیکەی کیلۆمەترێک هەڵە بێت. ئەپەکە کار دەکات، بەڵام داوای «ورد» دەکات.
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

class PreciseLocation {
  /// ڕێگای ڕێکخستنەکە لە مۆبایل (ئینگلیزی: بە دێڕێکی چەپ-بۆ-ڕاست پیشان بدرێت)
  static const settingsPath = 'Permissions > Location > Use precise location';

  /// دوو جار بەدوای یەکدا نەپرسرێت (بۆ نموونە پشکنینی شوێن و دواتر دەستپێکردنی کار)
  static const _askAgainAfter = Duration(minutes: 10);
  static DateTime? _askedAt;

  // بۆ تاقیکردنەوە: لەبری مۆبایل
  @visibleForTesting
  static Future<LocationAccuracyStatus> Function()? debugStatus;
  @visibleForTesting
  static Future<void> Function()? debugRequest;
  @visibleForTesting
  static Future<void> Function()? debugOpenSettings;

  @visibleForTesting
  static void resetForTest() {
    _askedAt = null;
    debugStatus = null;
    debugRequest = debugOpenSettings = null;
  }

  /// ئایا مۆبایلەکە تەنها شوێنی نزیکەیی دەدات؟ (ویندۆز و وێب ئەمەیان نییە)
  static Future<bool> isApproximate() async {
    final phone = !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
    if (!phone) return false;
    try {
      return await (debugStatus ?? Geolocator.getLocationAccuracy)() == LocationAccuracyStatus.reduced;
    } catch (_) {
      return false; // نەزانراو: ئاگاداری هەڵە مەدە
    }
  }

  /// ئەگەر نزیکەیی بوو، پەنجەرەی «بیگۆڕە بۆ شوێنی ورد» ی مۆبایل پیشان دەدات. true = وردە.
  static Future<bool> ensure({bool again = false}) async {
    if (!await isApproximate()) return true;
    final asked = _askedAt;
    if (!again && asked != null && DateTime.now().difference(asked) < _askAgainAfter) return false;
    _askedAt = DateTime.now();
    try {
      await (debugRequest ?? Geolocator.requestPermission)();
    } catch (e) {
      debugPrint('⚠️ precise location: $e');
    }
    return !await isApproximate();
  }

  /// دوگمەی «هەڵکردنی شوێنی ورد». دوای دوو ڕەتکردنەوە ئەندرۆید چیتر پەنجەرەکە پیشان نادات و یەکسەر
  /// دەگەڕێتەوە؛ ئەو کاتە ڕێکخستنەکانی ئەپ دەکرێتەوە.
  static Future<bool> fix() async {
    final sw = Stopwatch()..start();
    if (await ensure(again: true)) return true;
    if (sw.elapsedMilliseconds < 800) await (debugOpenSettings ?? Geolocator.openAppSettings)();
    return false;
  }
}
