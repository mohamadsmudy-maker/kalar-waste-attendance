import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'best_fix.dart';
import 'offline_cache.dart';
import 'place_geometry.dart';
import 'precise_location.dart';

/// شێوەی شوێن: بازنە (خاڵ و تیرە) یان هێڵ (بەسەر کۆڵانەکاندا)
enum PlaceShape { circle, line }

/// 📍 شوێنی کارکردنی کەسێک: بازنەیەک، یان هێڵێک و دووری ڕێگەپێدراو لێی (مەتر)
class AttendancePoint {
  final int workerId;
  final String name;
  final String job;
  final String team;
  final double lat;
  final double lng;
  final int radius;
  final String label;
  final DateTime? updatedAt;

  /// ئایا سویچی «شوێنی ناردن» چالاکە (تەنها لە my_attendance_point)
  final bool on;

  const AttendancePoint({
    this.workerId = 0,
    this.name = '',
    this.job = '',
    this.team = '',
    required this.lat,
    required this.lng,
    required this.radius,
    this.label = '',
    this.updatedAt,
    this.on = true,
    this.shape = PlaceShape.circle,
    this.path = const [],
    this.buffer = 30,
  });

  final PlaceShape shape;

  /// بەشەکانی هێڵ (هەر بەشێک کۆڵانێک یان پارچەیەک)
  final List<List<LatLng>> path;

  /// هێڵ: دووری ڕێگەپێدراو لە هەر دوو لای هێڵەکە (مەتر)
  final int buffer;

  bool get isLine => shape == PlaceShape.line && path.any((l) => l.length >= 2);

  LatLng get center => LatLng(lat, lng);

  /// ماوەی ڕێگەپێدراو: تیرەی بازنە، یان دووری لە هێڵ
  int get reach => isLine ? buffer : radius;

  double get lineLength => isLine ? pathLength(path) : 0;

  /// «بازنە ١٥٠ مەتر» یان «هێڵ ٤٢٠ مەتر»
  String get summary => isLine
      ? 'هێڵ ${AttendancePointService.formatMeters(lineLength)}'
      : 'بازنە ${AttendancePointService.formatMeters(radius.toDouble())}';

  /// خاڵەکان بۆ ڕێکخستنی کامێرای نەخشە
  List<LatLng> get outline {
    if (isLine) return [for (final l in path) ...l];
    final d = const Distance();
    return [for (final b in const [0.0, 90.0, 180.0, 270.0]) d.offset(center, radius.toDouble(), b)];
  }

  factory AttendancePoint.fromMap(Map<String, dynamic> m) => AttendancePoint(
        workerId: (m['worker_id'] as num?)?.toInt() ?? 0,
        name: '${m['name'] ?? ''}',
        job: '${m['job'] ?? ''}',
        team: '${m['team'] ?? ''}',
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        radius: (m['radius'] as num?)?.toInt() ?? 150,
        label: '${m['label'] ?? ''}',
        updatedAt: DateTime.tryParse('${m['updated_at'] ?? ''}')?.toLocal(),
        on: m['on'] != false,
        shape: m['shape'] == 'line' ? PlaceShape.line : PlaceShape.circle,
        path: parsePath(m['path']),
        buffer: (m['buffer'] as num?)?.toInt() ?? 30,
      );

  /// [[[lat,lng],…],…] ← بەشەکانی هێڵ (خاڵی هەڵە پشتگوێ دەخرێت)
  static List<List<LatLng>> parsePath(Object? raw) => raw is! List
      ? const []
      : [
          for (final line in raw)
            if (line is List)
              [
                for (final p in line)
                  if (p is List && p.length == 2 && p[0] is num && p[1] is num)
                    LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
              ],
        ];

  static List<List<List<double>>> encodePath(List<List<LatLng>> path) => [
        for (final line in path)
          [
            for (final p in line)
              [double.parse(p.latitude.toStringAsFixed(6)), double.parse(p.longitude.toStringAsFixed(6))],
          ],
      ];

  /// دووری (مەتر): لە ناوەندی بازنە، یان لە نزیکترین خاڵی هێڵ
  double distanceTo(double lat, double lng) => isLine
      ? distanceToPath(path, LatLng(lat, lng))
      : const Distance().as(LengthUnit.Meter, center, LatLng(lat, lng));

  /// ئایا ئەم شوێنە لە ناو شوێنی کارکردندایە؟ (وەک سێرڤەر: وردی GPS تا ٥٠ م لێخۆشبوونی هەیە)
  bool contains(double lat, double lng, {double? accuracy}) =>
      distanceTo(lat, lng) <= reach + (accuracy ?? 0).clamp(0, 50);
}

class AttendancePointService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<AttendancePoint?> Function()? debugMine;

  /// خاڵی خۆم (null = هیچ خاڵێک نییە)
  static Future<AttendancePoint?> mine() async {
    if (debugMine != null) return debugMine!();
    // هەڵدەگیرێت: بێ ئینتەرنێتیش دەزانرێت لە ناو شوێنەکەیدایە یان نا
    final r = await OfflineCache.fetch('my_attendance_point', () => _db.rpc('my_attendance_point'));
    if (r is! Map) return null;
    return AttendancePoint.fromMap(Map<String, dynamic>.from(r));
  }

  /// خاڵی هەموو ستاف (تەنها سەرپەرشتیار)
  static Future<List<AttendancePoint>> list() async {
    final rows = await _db.rpc('attendance_points_list') as List;
    return [for (final r in rows) AttendancePoint.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<String> save(int workerId, double lat, double lng, int radius, String label) async =>
      '${await _db.rpc('set_attendance_point', params: {
            'p_worker': workerId,
            'p_lat': lat,
            'p_lng': lng,
            'p_radius': radius,
            'p_label': label.trim(),
          })}';

  static Future<String> clear(int workerId) async =>
      '${await _db.rpc('clear_attendance_point', params: {'p_worker': workerId})}';

  /// بۆ تاقیکردنەوە: لەبری Supabase
  @visibleForTesting
  static Future<String> Function(List<int> workers, AttendancePoint place)? debugSave;

  /// دانانی یەک شوێن بۆ یەک یان چەند کەسێک. تەنها بازنە بۆ یەک کەس بە فەنکشنی کۆن
  /// دەچێت؛ هێڵ و کۆمەڵ پێویستیان بە save_work_place ـە.
  static Future<String> savePlace(List<int> workers, AttendancePoint place) async {
    if (debugSave != null) return debugSave!(workers, place);
    if (workers.length == 1 && !place.isLine) {
      return save(workers.first, place.lat, place.lng, place.radius, place.label);
    }
    return '${await _db.rpc('save_work_place', params: {
          'p_workers': workers,
          'p_shape': place.shape.name,
          if (place.isLine) ...{
            'p_path': AttendancePoint.encodePath(place.path.where((l) => l.length >= 2).toList()),
            'p_buffer': place.buffer,
          } else ...{
            'p_lat': place.lat,
            'p_lng': place.lng,
            'p_radius': place.radius,
          },
          'p_label': place.label.trim(),
        })}';
  }

  static Future<String> clearMany(List<int> workers) async => workers.length == 1
      ? clear(workers.first)
      : '${await _db.rpc('clear_work_places', params: {'p_workers': workers})}';

  /// null ئەگەر لە ناو شوێنەکەدایە؛ ئەگەرنا پەیامێک بە دووری
  static String? outsideMessage(AttendancePoint p, double lat, double lng, {double? accuracy}) {
    if (p.contains(lat, lng, accuracy: accuracy)) return null;
    final away = (p.distanceTo(lat, lng) - p.reach).clamp(0, double.infinity);
    final where = p.label.trim().isEmpty ? 'شوێنی کارکردنت' : '«${p.label.trim()}»';
    return 'تۆ ${formatMeters(away.toDouble())} لە $where دووریت. '
        '${p.isLine ? 'تەنها لە ${p.buffer} مەتری هێڵی کارکردنەکەتەوە' : 'تەنها لە ناو بازنەی ${p.radius} مەتریدا'} '
        'دەتوانیت ئامادەبوون بنێریت.';
  }

  static String formatMeters(double m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} مەتر';

  /// شوێنی ئێستا (وردترین خوێندنەوە لە چەند چرکەیەکدا)؛ یان دوایین شوێنی ناسراو
  /// ئەگەر تازە بێت؛ ئەگەرنا null
  static Future<Position?> here() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      await PreciseLocation.ensure(); // تەنها «نزیکەیی» درابێت: داوای ورد دەکات، بەڵام ڕێگری ناکات
      return await bestFix(
          (limit) => Geolocator.getCurrentPosition(
              locationSettings: LocationSettings(accuracy: LocationAccuracy.high, timeLimit: limit)),
          timeout: const Duration(seconds: 10));
    } catch (e) {
      debugPrint('⚠️ location: $e');
      if (kIsWeb) return null;
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && DateTime.now().difference(last.timestamp).inMinutes <= 3) return last;
      } catch (_) {}
      return null;
    }
  }
}
