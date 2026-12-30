// lib/screens/attendance_points_screen.dart
//
// 🚫 کاتێک کەسێک لە دەرەوەی شوێنی ناردنی ئامادەبوونە: نەخشەیەکی بچووک بە بازنە یان هێڵەکە.
// دانانی شوێنەکان: lib/screens/places/
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../services/attendance_point_service.dart';
import '../services/precise_location.dart';
import '../theme.dart';
import '../widgets/app_window.dart';
import '../widgets/map_pin.dart';
import 'places/place_layers.dart';
import 'tracking_screen.dart' show NeighborhoodLayer, mapWithNotice, osmTiles;

// ═══════════════════════════════════════════════════════════════════════
// 🚫 لە دەرەوەی بازنە
// ═══════════════════════════════════════════════════════════════════════

/// پێشپشکنین و پیشاندانی نەخشە ئەگەر لە دەرەوەیە. true = ڕێگەپێدراوە.
/// [team]: ناردنی لیستی ئەو تیمە؛ بەتاڵ = ئامادەبوونی خۆی
Future<bool> ensureInsideAttendancePoint(BuildContext context, Position? pos, {required String shift, String? team}) async {
  final List<AttendancePoint> places;
  try {
    places = (await AttendancePointService.mine())?.of(shift, team: team) ?? const [];
  } catch (e) {
    debugPrint('⚠️ attendance point: $e');
    return true; // بێ ئینتەرنێت: سێرڤەر بڕیار دەدات
  }
  if (places.isEmpty) return true;
  final near = pos == null ? places.first : AttendancePointService.nearest(places, pos.latitude, pos.longitude);
  final msg = pos == null
      ? 'شوێنەکەت نەدۆزرایەوە — GPS هەڵبکە و دووبارە هەوڵ بدەرەوە'
      : AttendancePointService.outsideMessage(near, pos.latitude, pos.longitude, accuracy: pos.accuracy);
  if (msg == null) return true;
  // 🎯 تەنها «شوێنی نزیکەیی»: دووری بێ مانایە، لەوانەیە ڕێک لە شوێنەکەی بێت
  final rough = pos != null && pos.accuracy > vagueMeters && await PreciseLocation.isApproximate();
  if (!context.mounted) return false;
  await (rough ? showPreciseNeeded(context) : showPointBlockedSheet(context, near, pos, msg, places: places));
  return false;
}

/// 🎯 مۆبایلەکە تەنها شوێنی نزیکەیی دەدات: چۆن بکرێتە ورد
/// 🏁 کۆتایی کار: ئەگەر شوێنی کۆتایی کاری بۆ دانراوە، تەنها لەوێوە. true = ڕێگەپێدراوە.
/// [locate]: بۆ تاقیکردنەوە
Future<bool> ensureAtEndPlace(BuildContext context, {Future<Position?> Function() locate = AttendancePointService.here}) async {
  final AttendancePoint? p;
  try {
    p = await AttendancePointService.myEnd();
  } catch (e) {
    debugPrint('⚠️ end place: $e');
    return true; // نازانرێت: لە پێداچوونەوەدا دەردەکەوێت
  }
  if (p == null) return true;
  final pos = await locate();
  final msg = pos == null
      ? 'شوێنەکەت نەدۆزرایەوە — GPS هەڵبکە و دووبارە هەوڵ بدەرەوە'
      : AttendancePointService.outsideMessage(p, pos.latitude, pos.longitude, accuracy: pos.accuracy, end: true);
  if (msg == null) return true;
  final rough = pos != null && pos.accuracy > vagueMeters && await PreciseLocation.isApproximate();
  if (!context.mounted) return false;
  await (rough ? showPreciseNeeded(context) : showPointBlockedSheet(context, p, pos, msg, end: true));
  return false;
}

Future<void> showPreciseNeeded(BuildContext context) => showAppWindow<void>(
      context,
      (ctx) => AppWindow(
        title: 'شوێنی ورد پێویستە',
        titleKey: const Key('precise-needed'),
        subtitle: 'مۆبایلەکەت تەنها شوێنی نزیکەیی دەدات',
        icon: Icons.gps_not_fixed_rounded,
        accent: AppColors.warn,
        footer: appWindowButton(
          key: const Key('precise-fix'),
          label: 'هەڵکردنی شوێنی ورد',
          icon: Icons.gps_fixed_rounded,
          onPressed: () {
            Navigator.pop(ctx);
            PreciseLocation.fix();
          },
        ),
        children: const [
          Text('بەم شێوەیە نازانرێت لە شوێنی ناردنی ئامادەبوونیت یان نا. ئەمە هەڵبکە، پاشان دووبارە هەوڵ بدەرەوە:',
              style: TextStyle(fontSize: AppText.md, height: 1.6)),
          SizedBox(height: 8),
          Text(PreciseLocation.settingsPath,
              textDirection: TextDirection.ltr,
              textAlign: TextAlign.right,
              style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800)),
        ],
      ),
    );

/// [p]: نزیکترین شوێن؛ [places]: هەموو ئەوانەی ڕێگەیان پێدراوە
Future<void> showPointBlockedSheet(BuildContext context, AttendancePoint p, Position? pos, String message,
        {List<AttendancePoint> places = const [], bool end = false}) =>
    showAppWindow<void>(
      context,
      (ctx) {
        final me = pos == null ? null : LatLng(pos.latitude, pos.longitude);
        return AppWindow(
          title: end ? 'لە شوێنی کۆتایی کار نیت' : 'لە شوێنی ناردنی ئامادەبوون نیت',
          titleKey: const Key('point-blocked'),
          subtitle: end
              ? 'کار تەنها لە ${p.isLine ? 'نزیک هێڵەکەوە' : 'ناو بازنەکەوە'} کۆتایی پێدێت'
              : p.isLine
                  ? 'ئامادەبوون تەنها لە نزیک هێڵەکەوە دەنێردرێت'
                  : 'ئامادەبوون تەنها لەناو بازنەکەوە دەنێردرێت',
          icon: Icons.wrong_location_rounded,
          accent: AppColors.absent,
          footer: appWindowButton(label: 'تێگەیشتم', onPressed: () => Navigator.pop(ctx)),
          children: [
              Text(message, style: const TextStyle(fontSize: AppText.md, height: 1.5)),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: SizedBox(
                  height: 220,
                  child: mapWithNotice(FlutterMap(
                    options: MapOptions(
                      initialCameraFit: CameraFit.coordinates(
                          coordinates: [...p.outline, ?me], padding: const EdgeInsets.all(36), maxZoom: 17),
                      initialCenter: p.center,
                    ),
                    children: [
                      osmTiles(),
                      const NeighborhoodLayer(tappable: false),
                      ...placeLayers([
                        for (final o in places)
                          if (!identical(o, p)) PlaceDraw(o, placeBlue),
                        PlaceDraw(p, placeBlue, strong: true),
                      ]),
                      if (me != null && !p.isLine)
                        PolylineLayer(polylines: [
                          Polyline(points: [me, p.center], color: AppColors.absent, strokeWidth: 2.5, pattern: StrokePattern.dashed(segments: const [8, 6])),
                        ]),
                      if (me != null) accuracyLayer([(me, pos!.accuracy, AppColors.absent)]),
                      MarkerLayer(markers: [
                        if (!p.isLine) pinMarker(p.center, size: 42, color: placeBlue),
                        if (me != null)
                          Marker(
                            point: me,
                            width: 20,
                            height: 20,
                            child: Container(
                              decoration: BoxDecoration(
                                color: AppColors.absent,
                                shape: BoxShape.circle,
                                border: Border.all(color: Colors.white, width: 3),
                                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                              ),
                            ),
                          ),
                      ]),
                    ],
                  )),
                ),
              ),
              const SizedBox(height: 8),
              Row(children: [
                Icon(Icons.circle, size: 10, color: placeBlue),
                SizedBox(width: 4),
                Text(end ? 'شوێنی کۆتایی کار' : 'شوێنی ناردنی ئامادەبوون', style: const TextStyle(fontSize: AppText.sm)),
                SizedBox(width: 14),
                Icon(Icons.circle, size: 10, color: AppColors.absent),
                SizedBox(width: 4),
                Text('تۆ', style: TextStyle(fontSize: AppText.sm)),
              ]),
          ],
        );
      },
    );
