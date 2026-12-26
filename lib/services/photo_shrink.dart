// lib/services/photo_shrink.dart
//
// 🗜 سێلفی پێش ناردن بچووک دەکرێتەوە: نزیکەی 95 کیلۆبایت ← 30.
// ڕووخسارەکە هەر ڕوون دەمێنێت (640 پیکسڵ)، بەڵام ئینتەرنێتی کەمتر دەوێت و شوێنی وێنەکان سێ ئەوەندە درەنگتر
// پڕ دەبێت. بەراوردی ڕووخسار پێش ئەمە، لەسەر مۆبایلەکە و بە وێنە تەواوەکە دەکرێت.
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;

/// درێژترین لای وێنەکە دوای بچووککردنەوە
const selfieSide = 640;

/// ئەگەر نەکرێتەوە یان بچووکتر نەبێت، وێنەکە وەک خۆی دەمێنێتەوە
Future<Uint8List> shrinkSelfie(Uint8List bytes) => compute(shrinkSelfieSync, bytes);

@visibleForTesting
Uint8List shrinkSelfieSync(Uint8List bytes) {
  try {
    final decoded = img.decodeJpg(bytes);
    if (decoded == null) return bytes;
    // سووڕانی کامێرا دەکرێتە بەشێک لە وێنەکە خۆی، چونکە زانیاریی EXIF نامێنێت
    var out = img.bakeOrientation(decoded);
    if (out.width > selfieSide || out.height > selfieSide) {
      out = out.width >= out.height
          ? img.copyResize(out, width: selfieSide, interpolation: img.Interpolation.average)
          : img.copyResize(out, height: selfieSide, interpolation: img.Interpolation.average);
    }
    out.exif.clear();
    final small = img.encodeJpg(out, quality: 62, chroma: img.JpegChroma.yuv420);
    return small.length < bytes.length ? small : bytes;
  } catch (e) {
    debugPrint('⚠️ shrink: $e');
    return bytes;
  }
}
