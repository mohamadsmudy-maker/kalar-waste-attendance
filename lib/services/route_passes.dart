// lib/services/route_passes.dart
//
// 🛣️ ڕێڕەوی چەند ڕۆژێک پێکەوە: هەر کۆڵانێک چەند جار پێیدا ڕۆیشتووە.
//   • کۆڵانەکان دابەش دەکرێن بۆ پارچەی ≤ ٤٠ مەتر (وەک داپۆشینی ئۆتۆمبێل).
//   • پارچەیەک «تێپەڕبوونی» هەیە ئەگەر ڕێڕەوەکە لە ٢٥ مەتریدا و بە ئاراستەی کۆڵانەکە ڕۆیشتبێت
//     (تەنها پەڕینەوە بە کۆڵانێکدا ناژمێردرێت).
//   • تێپەڕبوونی نوێ: ئەگەر لە دوایین جارەوە ١٠ خولەک تێپەڕیبێت (یان ڕۆژێکی ترە).
//   • ژمارەی کۆڵانێک = ناوەڕاستی (median) ژمارەی پارچە ڕۆیشتووەکانی، بۆ ئەوەی
//     تەنها پەڕینەوە بە چوارڕیانێکدا کۆڵانەکە بە «زۆر جار» نەژمێرێت.
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'attendance_service.dart' show TrackPoint;
import 'street_coverage.dart';

/// پارچەیەکی کۆڵان و تێپەڕبوونەکانی
class PassPiece {
  PassPiece(this.a, this.b, this.street, this.passes, this.days);

  final LatLng a;
  final LatLng b;

  /// ژمارەی کۆڵانەکە لە لیستی کۆڵانەکاندا
  final int street;
  final int passes;
  final int days;
}

/// کۆڵانێک و چەند جار پێیدا ڕۆیشتووە
class StreetPasses {
  const StreetPasses({
    required this.street,
    required this.name,
    required this.passes,
    required this.days,
    required this.meters,
    required this.at,
  });

  final int street;

  /// null = کۆڵانی بێ ناو
  final String? name;
  final int passes;

  /// لە چەند ڕۆژی جیاوازدا
  final int days;

  /// درێژیی ڕۆیشتوو لەم کۆڵانەدا
  final double meters;

  /// ناوەڕاستی بەشی ڕۆیشتوو (بۆ بردنی نەخشە)
  final LatLng at;
}

class RoutePasses {
  const RoutePasses(this.pieces, this.streets, this.days, this.meters);

  final List<PassPiece> pieces;

  /// زۆرترین جار سەرەتا
  final List<StreetPasses> streets;

  /// ڕۆژانی خاوەن ڕێڕەو
  final int days;

  /// کۆی ڕۆیشتن بە مەتر
  final double meters;

  int get maxPasses => pieces.fold(0, (a, p) => math.max(a, p.passes));
}

const _mLat = 110574.0;
final _mLng = 111320.0 * math.cos(34.63 * math.pi / 180);

double _dist(LatLng p, LatLng a, LatLng b) {
  final bx = (b.longitude - a.longitude) * _mLng, by = (b.latitude - a.latitude) * _mLat;
  final px = (p.longitude - a.longitude) * _mLng, py = (p.latitude - a.latitude) * _mLat;
  final l2 = bx * bx + by * by;
  final t = l2 == 0 ? 0.0 : ((px * bx + py * by) / l2).clamp(0.0, 1.0);
  final ex = px - t * bx, ey = py - t * by;
  return math.sqrt(ex * ex + ey * ey);
}

/// هێڵی ڕێڕەو (x→y) بە ئاراستەی پارچەکەیە (a→b، یان پێچەوانە): گۆشە ≤ ٤٥°
bool _along(LatLng a, LatLng b, LatLng x, LatLng y) {
  final ax = (b.longitude - a.longitude) * _mLng, ay = (b.latitude - a.latitude) * _mLat;
  final tx = (y.longitude - x.longitude) * _mLng, ty = (y.latitude - x.latitude) * _mLat;
  final l = math.sqrt(ax * ax + ay * ay) * math.sqrt(tx * tx + ty * ty);
  return l > 0 && (ax * tx + ay * ty).abs() / l >= math.cos(math.pi / 4);
}

/// [days]: ڕۆژ ← خاڵەکانی ئەو ڕۆژە
RoutePasses computePasses({
  required List<Street> streets,
  required Map<DateTime, List<TrackPoint>> days,
  double tolerance = 25,
  double pieceLen = 40,
  double maxGap = 350,
  Duration newPass = const Duration(minutes: 10),
  double maxAccuracy = 50,
}) {
  // ١) هێڵەکانی ڕێڕەو (لەگەڵ کات) لە تۆڕێکی ٦٠ مەتری
  const cell = 60.0;
  (int, int) key(LatLng p) => ((p.longitude * _mLng / cell).floor(), (p.latitude * _mLat / cell).floor());
  final grid = <(int, int), List<(LatLng, LatLng, DateTime, int)>>{};
  var total = 0.0, withRoute = 0;
  final dayKeys = days.keys.toList()..sort();
  for (final (di, d) in dayKeys.indexed) {
    final pts = [
      for (final p in days[d]!)
        if (p.accuracy == null || p.accuracy! <= maxAccuracy) p,
    ]..sort((a, b) => a.at.compareTo(b.at));
    var moved = false;
    for (var i = 1; i < pts.length; i++) {
      final a = LatLng(pts[i - 1].lat, pts[i - 1].lng), b = LatLng(pts[i].lat, pts[i].lng);
      final len = meters(a, b);
      if (len > maxGap) continue;
      total += len;
      if (len > 0) moved = true;
      // وەستان (لەرزینی GPS) تێپەڕبوون نییە
      if (len < 3) continue;
      final ka = key(a), kb = key(b);
      for (var x = math.min(ka.$1, kb.$1) - 1; x <= math.max(ka.$1, kb.$1) + 1; x++) {
        for (var y = math.min(ka.$2, kb.$2) - 1; y <= math.max(ka.$2, kb.$2) + 1; y++) {
          (grid[(x, y)] ??= []).add((a, b, pts[i].at, di));
        }
      }
    }
    if (moved) withRoute++;
  }

  // ٢) پارچەکان و تێپەڕبوونەکانیان
  final pieces = <PassPiece>[];
  final byStreet = <int, List<PassPiece>>{};
  for (var si = 0; si < streets.length; si++) {
    final s = streets[si];
    for (var i = 1; i < s.points.length; i++) {
      final a = s.points[i - 1], b = s.points[i];
      final n = math.max(1, (meters(a, b) / pieceLen).ceil());
      for (var k = 0; k < n; k++) {
        final pa = LatLng(a.latitude + (b.latitude - a.latitude) * k / n, a.longitude + (b.longitude - a.longitude) * k / n);
        final pb = LatLng(
            a.latitude + (b.latitude - a.latitude) * (k + 1) / n, a.longitude + (b.longitude - a.longitude) * (k + 1) / n);
        final mid = LatLng((pa.latitude + pb.latitude) / 2, (pa.longitude + pb.longitude) / 2);
        final segs = grid[key(mid)];
        if (segs == null) continue;
        final hits = <(DateTime, int)>[
          for (final (x, y, t, di) in segs)
            if (_dist(mid, x, y) <= tolerance && _along(pa, pb, x, y)) (t, di),
        ];
        if (hits.isEmpty) continue;
        hits.sort((p, q) => p.$1.compareTo(q.$1));
        var passes = 1;
        for (var h = 1; h < hits.length; h++) {
          if (hits[h].$2 != hits[h - 1].$2 || hits[h].$1.difference(hits[h - 1].$1) > newPass) passes++;
        }
        final piece = PassPiece(pa, pb, si, passes, {for (final h in hits) h.$2}.length);
        pieces.add(piece);
        (byStreet[si] ??= []).add(piece);
      }
    }
  }

  // ٣) کۆڵانەکان
  final list = <StreetPasses>[];
  byStreet.forEach((si, ps) {
    final counts = [for (final p in ps) p.passes]..sort();
    final days = [for (final p in ps) p.days]..sort();
    final m = ps[ps.length ~/ 2];
    list.add(StreetPasses(
      street: si,
      name: streets[si].name,
      passes: counts[counts.length ~/ 2],
      days: days[days.length ~/ 2],
      meters: ps.fold(0.0, (a, p) => a + meters(p.a, p.b)),
      at: LatLng((m.a.latitude + m.b.latitude) / 2, (m.a.longitude + m.b.longitude) / 2),
    ));
  });
  // کەمتر لە ٤٠ مەتر: زۆربەی جار تەنها لەرزینی GPS ـە
  list.removeWhere((s) => s.meters < 40);
  list.sort((a, b) => b.passes != a.passes ? b.passes.compareTo(a.passes) : b.meters.compareTo(a.meters));
  return RoutePasses(pieces, list, withRoute, total);
}
