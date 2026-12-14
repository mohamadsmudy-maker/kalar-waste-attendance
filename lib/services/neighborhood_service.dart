import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:latlong2/latlong.dart';

/// 🏘️ گەڕەکێکی کەلار بە سنوورەکەی
class Neighborhood {
  const Neighborhood(this.name, this.points);

  final String name;
  final List<LatLng> points;

  /// ناوەندی سنوور، بۆ دانانی ناوەکە
  LatLng get center {
    var lat = 0.0, lng = 0.0;
    for (final p in points) {
      lat += p.latitude;
      lng += p.longitude;
    }
    return LatLng(lat / points.length, lng / points.length);
  }

  /// ڕووبەر بە کیلۆمەتری چوارگۆشە (نزیکەیی، shoelace)
  double get areaKm2 {
    if (points.length < 3) return 0;
    const mLat = 111.32;
    final mLng = 111.32 * _cos(center.latitude);
    var sum = 0.0;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      sum += (points[j].longitude * mLng) * (points[i].latitude * mLat) -
          (points[i].longitude * mLng) * (points[j].latitude * mLat);
    }
    return sum.abs() / 2;
  }

  static double _cos(double deg) => math.cos(deg * math.pi / 180);

  /// ئایا خاڵەکە لە ناو سنوورەکەدایە؟ (ray casting)
  bool contains(double lat, double lng) {
    var inside = false;
    for (var i = 0, j = points.length - 1; i < points.length; j = i++) {
      final a = points[i], b = points[j];
      if ((a.latitude > lat) != (b.latitude > lat) &&
          lng < (b.longitude - a.longitude) * (lat - a.latitude) / (b.latitude - a.latitude) + a.longitude) {
        inside = !inside;
      }
    }
    return inside;
  }
}

/// سنووری گەڕەکەکانی کەلار، لە هەمان داتای ئەپی ڕێبەری کەلار
class NeighborhoodService {
  static List<Neighborhood>? _cache;

  /// تەنها بۆ تاقیکردنەوە
  @visibleForTesting
  static set debugData(List<Neighborhood>? v) => _cache = v;

  static List<Neighborhood> get loaded => _cache ?? const [];

  static Future<List<Neighborhood>> load() async {
    if (_cache != null) return _cache!;
    try {
      final raw = await rootBundle.loadString('assets/data/kalar_neighborhoods.geojson');
      _cache = parse(raw);
    } catch (e) {
      debugPrint('⚠️ neighborhoods: $e');
      _cache = const [];
    }
    return _cache!;
  }

  static List<Neighborhood> parse(String geojson) {
    final data = jsonDecode(geojson) as Map<String, dynamic>;
    return [
      for (final f in data['features'] as List)
        if (((f['geometry']['coordinates'] as List).first as List).length >= 3)
          Neighborhood(
            '${f['properties']['name']}',
            [
              for (final c in (f['geometry']['coordinates'] as List).first as List)
                LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
            ],
          ),
    ];
  }

  /// ناوی ئەو گەڕەکەی خاڵەکەی تێدایە، یان null
  static String? nameAt(double? lat, double? lng) {
    if (lat == null || lng == null) return null;
    for (final n in loaded) {
      if (n.contains(lat, lng)) return n.name;
    }
    return null;
  }
}

/// ڕەنگی جیاواز بۆ هەر گەڕەکێک (هەمان ڕەنگ هەمیشە بۆ هەمان ناو)
const neighborhoodPalette = [
  0xFFD64550, 0xFF2E9E6B, 0xFFE08A2E, 0xFF4F5BD5, 0xFFB5476B, 0xFF2F8FD8, 0xFF7A9A3A,
];

int neighborhoodColor(String name) => neighborhoodPalette[name.hashCode.abs() % neighborhoodPalette.length];
