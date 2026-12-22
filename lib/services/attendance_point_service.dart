import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// 📍 شوێنی ناردنی ئامادەبوونی کەسێک: خاڵێک و تیرەیەک (مەتر)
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
  });

  LatLng get center => LatLng(lat, lng);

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
      );

  /// دووری (مەتر) لە ناوەندی خاڵەکە
  double distanceTo(double lat, double lng) =>
      const Distance().as(LengthUnit.Meter, center, LatLng(lat, lng));

  /// ئایا ئەم شوێنە لە ناو بازنەکەدایە؟ (وەک سێرڤەر: وردی GPS تا ٥٠ م لێخۆشبوونی هەیە)
  bool contains(double lat, double lng, {double? accuracy}) =>
      distanceTo(lat, lng) <= radius + (accuracy ?? 0).clamp(0, 50);
}

class AttendancePointService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<AttendancePoint?> Function()? debugMine;

  /// خاڵی خۆم (null = هیچ خاڵێک نییە)
  static Future<AttendancePoint?> mine() async {
    if (debugMine != null) return debugMine!();
    final r = await _db.rpc('my_attendance_point');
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

  /// null ئەگەر لە ناو بازنەکەدایە؛ ئەگەرنا پەیامێک بە دووری
  static String? outsideMessage(AttendancePoint p, double lat, double lng, {double? accuracy}) {
    if (p.contains(lat, lng, accuracy: accuracy)) return null;
    final away = (p.distanceTo(lat, lng) - p.radius).clamp(0, double.infinity);
    final where = p.label.trim().isEmpty ? 'شوێنی دیاریکراوی ناردن' : '«${p.label.trim()}»';
    return 'تۆ ${formatMeters(away.toDouble())} لە $where دووریت. '
        'تەنها لە ناو بازنەی ${p.radius} مەتریدا دەتوانیت ئامادەبوون بنێریت.';
  }

  static String formatMeters(double m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} مەتر';

  /// شوێنی ئێستا (١٠ چرکە)؛ یان دوایین شوێنی ناسراو ئەگەر تازە بێت؛ ئەگەرنا null
  static Future<Position?> here() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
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
