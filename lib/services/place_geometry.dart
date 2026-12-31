// 📐 هەژماردنی شوێن لەسەر زەوی: دووری لە هێڵ، درێژی، لەکاندن بە کۆڵان و
// ڕێگای نێوان دوو خاڵ بەسەر کۆڵانەکاندا.
//
// دووری بە هەمان ڕێگەی سێرڤەر (path_distance_m): پڕۆژەکردنی ناوخۆیی بە مەتر،
// کە بۆ ماوەی ناو شارێک وردە.
import 'dart:collection';
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'street_coverage.dart' show Street;

const _mPerDegLat = 110574.0;
const _mPerDegLng = 111320.0;

double _cos(double lat) => math.cos(lat * math.pi / 180);

/// (مەتر بەرەو ڕۆژهەڵات، مەتر بەرەو باکوور) لە خاڵی [o]
({double x, double y}) _xy(LatLng p, LatLng o) => (
      x: (p.longitude - o.longitude) * _mPerDegLng * _cos(o.latitude),
      y: (p.latitude - o.latitude) * _mPerDegLat,
    );

double metersBetween(LatLng a, LatLng b) {
  final d = _xy(b, a);
  return math.sqrt(d.x * d.x + d.y * d.y);
}

/// نزیکترین خاڵ لەسەر پارچەی [a]–[b] بۆ [p]، و دووری (مەتر)
({double meters, LatLng point}) nearestOnSegment(LatLng p, LatLng a, LatLng b) {
  final s = _xy(a, p), e = _xy(b, p);
  final dx = e.x - s.x, dy = e.y - s.y;
  final len = dx * dx + dy * dy;
  final t = len == 0 ? 0.0 : (-(s.x * dx + s.y * dy) / len).clamp(0.0, 1.0);
  final x = s.x + t * dx, y = s.y + t * dy;
  return (
    meters: math.sqrt(x * x + y * y),
    point: LatLng(a.latitude + (b.latitude - a.latitude) * t, a.longitude + (b.longitude - a.longitude) * t),
  );
}

/// نزیکترین خاڵی هێڵەکە بۆ [p]، و دووری (null ئەگەر هێڵ نەبێت)
({double meters, LatLng point})? nearestOnPath(List<List<LatLng>> path, LatLng p) {
  ({double meters, LatLng point})? best;
  for (final line in path) {
    for (var i = 0; i + 1 < line.length; i++) {
      final n = nearestOnSegment(p, line[i], line[i + 1]);
      if (best == null || n.meters < best.meters) best = n;
    }
  }
  return best;
}

/// کورتترین دووری [p] لە هەموو بەشەکانی هێڵەکە (∞ ئەگەر هێڵ نەبێت)
double distanceToPath(List<List<LatLng>> path, LatLng p) => nearestOnPath(path, p)?.meters ?? double.infinity;

double pathLength(List<List<LatLng>> path) {
  var m = 0.0;
  for (final line in path) {
    for (var i = 0; i + 1 < line.length; i++) {
      m += metersBetween(line[i], line[i + 1]);
    }
  }
  return m;
}

/// خاڵێکی لکاو بە کۆڵانێکەوە
class StreetSnap {
  const StreetSnap(this.point, this.street, this.segment, this.meters);

  final LatLng point;

  /// ژمارەی کۆڵان لە لیستەکە، و پارچەکەی (نێوان خاڵی [segment] و [segment]+1)
  final int street;
  final int segment;

  /// دووری لە شوێنی دەستلێدانەکە
  final double meters;
}

/// 🧲 کۆڵانەکان وەک تۆڕێک: خاڵی هاوبەش (هەمان شوێن) دوو کۆڵان بەیەک دەگەیەنێت
class StreetGraph {
  StreetGraph(this.streets) {
    for (final s in streets) {
      int? prev;
      for (final p in s.points) {
        final id = _node(p);
        if (prev != null && prev != id) {
          final w = metersBetween(_nodes[prev], _nodes[id]);
          _adj[prev].add((id, w));
          _adj[id].add((prev, w));
        }
        prev = id;
      }
    }
  }

  final List<Street> streets;
  final _ids = <(int, int), int>{};
  final _nodes = <LatLng>[];
  final _adj = <List<(int, double)>>[];

  int _node(LatLng p) => _ids.putIfAbsent(((p.latitude * 1e6).round(), (p.longitude * 1e6).round()), () {
        _nodes.add(p);
        _adj.add([]);
        return _nodes.length - 1;
      });

  /// نزیکترین خاڵی سەر کۆڵان (تا [maxMeters])
  StreetSnap? snap(LatLng p, {double maxMeters = 25}) {
    StreetSnap? best;
    for (var k = 0; k < streets.length; k++) {
      final pts = streets[k].points;
      for (var i = 0; i + 1 < pts.length; i++) {
        final n = nearestOnSegment(p, pts[i], pts[i + 1]);
        if (n.meters <= maxMeters && (best == null || n.meters < best.meters)) {
          best = StreetSnap(n.point, k, i, n.meters);
        }
      }
    }
    return best;
  }

  /// ڕێگای نێوان دوو خاڵی لکاو بەسەر کۆڵانەکاندا (بە هەر دوو سەرەکەوە).
  /// null ئەگەر ڕێگایەکی کورت نەبێت (زیاتر لە ٣ ئەوەندەی دووری ڕاستەوخۆ + ١٥٠ م) —
  /// ئەو کاتە هێڵێکی ڕاست باشترە.
  List<LatLng>? route(StreetSnap a, StreetSnap b) {
    if (a.street == b.street && a.segment == b.segment) return [a.point, b.point];
    final direct = metersBetween(a.point, b.point);
    final limit = direct * 3 + 150;
    final dist = <int, double>{};
    final from = <int, int>{};
    // (دووری، خاڵ) ڕیزکراو — ڕیزبەندی پێشەنگی
    final queue = SplayTreeSet<(double, int)>((x, y) {
      final c = x.$1.compareTo(y.$1);
      return c != 0 ? c : x.$2.compareTo(y.$2);
    });
    void push(int node, double d, int? prev) {
      final old = dist[node];
      if (d > limit || (old != null && old <= d)) return;
      if (old != null) queue.remove((old, node));
      dist[node] = d;
      if (prev != null) from[node] = prev;
      queue.add((d, node));
    }

    for (final p in [streets[a.street].points[a.segment], streets[a.street].points[a.segment + 1]]) {
      push(_node(p), metersBetween(a.point, p), null);
    }
    final ends = {
      for (final p in [streets[b.street].points[b.segment], streets[b.street].points[b.segment + 1]])
        _node(p): metersBetween(p, b.point),
    };
    var bestTotal = double.infinity;
    int? bestEnd;
    while (queue.isNotEmpty) {
      final (d, node) = queue.first;
      queue.remove(queue.first);
      if (d >= bestTotal) break;
      final tail = ends[node];
      if (tail != null && d + tail < bestTotal) {
        bestTotal = d + tail;
        bestEnd = node;
      }
      for (final (next, w) in _adj[node]) {
        push(next, d + w, node);
      }
    }
    if (bestEnd == null || bestTotal > limit) return null;
    final back = <LatLng>[b.point];
    for (int? n = bestEnd; n != null; n = from[n]) {
      back.add(_nodes[n]);
    }
    back.add(a.point);
    return _dedupe(back.reversed.toList());
  }

  static List<LatLng> _dedupe(List<LatLng> pts) {
    final out = <LatLng>[pts.first];
    for (final p in pts.skip(1)) {
      if (metersBetween(out.last, p) > .5) out.add(p);
    }
    return out.length < 2 ? [pts.first, pts.last] : out;
  }
}
