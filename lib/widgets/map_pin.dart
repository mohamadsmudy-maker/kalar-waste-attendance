// 📍 نیشانە و بازنەی وردی لەسەر نەخشە.
//
// flutter_map بە بنەڕەت *ناوەڕاستی* نیشانەکە دەخاتە سەر خاڵەکە. ئایکۆنی 📍 بە نووکەکەی شوێن
// پیشان دەدات، بۆیە ئەوە نزیکەی ١٨ پیکسڵ هەڵە دەبوو (لە زووم ١٥دا ٧٠ مەتر). [pinMarker] نووکەکە
// ڕێک دەخاتە سەر خاڵەکە، و [accuracyLayer] پیشان دەدات شوێنەکە چەند مەتر دڵنیایە.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

/// نووکی ئایکۆنە بازنەییەکانی 📍 لە ٪٩٠ی باڵاکەیاندایە (خوارەوەی بەتاڵە)
const pinTip = .9;

/// لەمە زیاتر (مەتر) شوێنەکە ناڕوونە: لەسەر نەخشە بە ژمارە دیاری دەکرێت
const vagueMeters = 50.0;

/// «±9 م»، «±1.9 کم»
String accuracyText(double m) => m >= 1000 ? '±${(m / 1000).toStringAsFixed(1)} کم' : '±${m.round()} م';

/// نیشانەیەک کە نووکەکەی ڕێک لەسەر [point]ـە؛ [label] لەسەرووی ئایکۆنەکە دادەنرێت.
Marker pinMarker(
  LatLng point, {
  required Color color,
  double size = 44,
  IconData icon = Icons.location_on_rounded,
  List<Shadow>? shadows,
  Widget? label,
  double labelWidth = 120,
  VoidCallback? onTap,
}) {
  final width = label == null ? size : math.max(size, labelWidth);
  final height = size + (label == null ? 0 : 24);
  final pin = Icon(icon, size: size, color: color, shadows: shadows);
  // دەقی گەورە: ناوەکە بەرەو سەرەوە گەورە دەبێت، نووکەکە ناجووڵێت
  final child = label == null
      ? pin
      : Stack(clipBehavior: Clip.none, alignment: Alignment.bottomCenter, children: [
          pin,
          Positioned(left: 0, right: 0, bottom: size, child: Center(child: label)),
        ]);
  return Marker(
    point: point,
    width: width,
    height: height,
    alignment:
        Marker.computePixelAlignment(width: width, height: height, left: width / 2, top: height - size * (1 - pinTip)),
    child: onTap == null ? IgnorePointer(child: child) : GestureDetector(onTap: onTap, child: child),
  );
}

/// 🎯 بازنەی وردی GPS: کەسەکە لە شوێنێکی ناو بازنەکەدایە. لە ژێر نیشانەکان دابنرێت.
/// (شوێن، وردی بە مەتر یان null، ڕەنگ)
CircleLayer accuracyLayer(Iterable<(LatLng, double?, Color)> items) => CircleLayer(circles: [
      for (final (at, meters, color) in items)
        if (meters != null && meters > 0)
          CircleMarker(
            point: at,
            radius: meters,
            useRadiusInMeter: true,
            // بازنەی زۆر گەورە (شوێنی نزیکەیی): تەنها لێوارەکەی، با هەموو نەخشەکە ڕەنگ نەکات
            color: color.withValues(alpha: meters > 500 ? 0 : .14),
            borderColor: color.withValues(alpha: .6),
            borderStrokeWidth: 1.5,
          ),
    ]);
