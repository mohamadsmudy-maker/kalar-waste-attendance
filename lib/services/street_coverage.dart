// 🛣️ کۆڵانەکانی کەلار و داپۆشینی سەیارەکان
//
// • کۆڵانەکان یەکجار لە OpenStreetMap (Overpass) دادەبەزرێن و لە مۆبایلەکە هەڵدەگیرێن.
// • هەر کۆڵانێک دابەش دەکرێت بۆ پارچەی ≤ ٤٠ مەتر؛ ئەگەر ڕێڕەوی GPS ـی سەیارەکە
//   لە نزیکی پارچەکە تێپەڕیبێت ← ڕۆیشتووە (سەوز)، ئەگەر نا ← نەڕۆیشتووە (سوور).
import 'dart:convert';
import 'dart:math' as math;
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'neighborhood_service.dart';

/// کۆڵانێک: ناو (ئەگەر هەبێت) و خاڵەکانی
class Street {
  const Street(this.name, this.points);

  final String? name;
  final List<LatLng> points;
}

/// پارچەیەکی کۆڵان
class StreetPiece {
  StreetPiece(this.a, this.b, this.name, this.hood, this.meters, [this.street = 0]);

  final LatLng a;
  final LatLng b;
  final String? name;
  final String? hood;
  final double meters;

  /// ژمارەی کۆڵانەکە (بۆ جیاکردنەوەی کۆڵانە بێ ناوەکان)
  final int street;
  bool covered = false;
}

/// ئەنجامی داپۆشین
class CoverageResult {
  const CoverageResult(this.pieces, this.outside);

  /// پارچەکانی ناو گەڕەکەکانی سەیارەکە
  final List<StreetPiece> pieces;

  /// پارچەی دەرەوەی گەڕەکەکانی کە پێیدا ڕۆیشتووە
  final List<StreetPiece> outside;

  double get totalM => pieces.fold(0.0, (a, p) => a + p.meters);
  double get coveredM => pieces.where((p) => p.covered).fold(0.0, (a, p) => a + p.meters);
  double get percent => totalM == 0 ? 0 : coveredM / totalM * 100;

  /// کۆڵانە نەڕۆیشتووەکان بەپێی ناو (درێژترین یەکەم)
  List<(String, String?, double, LatLng)> get missing {
    final m = <String, (String, String?, double, LatLng)>{};
    for (final p in pieces) {
      if (p.covered) continue;
      final k = '${p.hood ?? ''}|${p.name ?? '#${p.street}'}';
      final o = m[k];
      m[k] = (p.name ?? 'کۆڵانی بێ ناو', p.hood, (o?.$3 ?? 0) + p.meters, o?.$4 ?? p.a);
    }
    return m.values.toList()..sort((a, b) => b.$3.compareTo(a.$3));
  }

  /// ڕێژەی هەر گەڕەکێک
  Map<String, (double, double)> get byHood {
    final m = <String, (double, double)>{};
    for (final p in pieces) {
      final h = p.hood ?? '';
      final o = m[h] ?? (0.0, 0.0);
      m[h] = (o.$1 + (p.covered ? p.meters : 0), o.$2 + p.meters);
    }
    return m;
  }
}

// ── ژماردنی مەتر (نزیکەیی، بۆ ناوچەی کەلار بەسە) ──
const _mLat = 110574.0;
final _mLng = 111320.0 * math.cos(34.63 * math.pi / 180);

double _dx(LatLng a, LatLng b) => (b.longitude - a.longitude) * _mLng;
double _dy(LatLng a, LatLng b) => (b.latitude - a.latitude) * _mLat;
double meters(LatLng a, LatLng b) => math.sqrt(math.pow(_dx(a, b), 2) + math.pow(_dy(a, b), 2));

/// دووری خاڵ لە هێڵێک بە مەتر
double _segDist(LatLng p, LatLng a, LatLng b) {
  final bx = _dx(a, b), by = _dy(a, b);
  final px = _dx(a, p), py = _dy(a, p);
  final l2 = bx * bx + by * by;
  var t = l2 == 0 ? 0.0 : (px * bx + py * by) / l2;
  t = t.clamp(0.0, 1.0);
  final ex = px - t * bx, ey = py - t * by;
  return math.sqrt(ex * ex + ey * ey);
}

/// [tolerance]: چەند مەتر لە ڕێڕەوەکە بە «ڕۆیشتووە» دادەنرێت
/// [maxGap]: هێڵی نێوان دوو خاڵی GPS ـی زۆر دوور (هێڵی خراپ) ناژمێردرێت
CoverageResult computeCoverage({
  required List<Street> streets,
  required List<LatLng> track,
  required List<Neighborhood> hoods,
  double tolerance = 25,
  double pieceLen = 40,
  double maxGap = 350,
}) {
  // ١) ڕێڕەو ← هێڵەکان لە تۆڕێکی ٦٠ مەتری (بۆ خێرایی)
  const cell = 60.0;
  final origin = track.isEmpty ? const LatLng(34.63, 45.32) : track.first;
  (int, int) key(LatLng p) => ((_dx(origin, p) / cell).floor(), (_dy(origin, p) / cell).floor());
  final grid = <(int, int), List<(LatLng, LatLng)>>{};
  for (var i = 1; i < track.length; i++) {
    final a = track[i - 1], b = track[i];
    final d = meters(a, b);
    if (d > maxGap) continue;
    final ka = key(a), kb = key(b);
    for (var x = math.min(ka.$1, kb.$1) - 1; x <= math.max(ka.$1, kb.$1) + 1; x++) {
      for (var y = math.min(ka.$2, kb.$2) - 1; y <= math.max(ka.$2, kb.$2) + 1; y++) {
        (grid[(x, y)] ??= []).add((a, b));
      }
    }
  }
  bool near(LatLng p) {
    final segs = grid[key(p)];
    if (segs == null) return false;
    for (final (a, b) in segs) {
      if (_segDist(p, a, b) <= tolerance) return true;
    }
    return false;
  }

  // ٢) سنووری گەڕەکەکان (bbox بۆ خێرایی)
  final boxes = [
    for (final h in hoods)
      (
        h,
        h.points.map((p) => p.latitude).reduce(math.min),
        h.points.map((p) => p.latitude).reduce(math.max),
        h.points.map((p) => p.longitude).reduce(math.min),
        h.points.map((p) => p.longitude).reduce(math.max),
      ),
  ];
  String? hoodOf(LatLng p) {
    for (final (h, la, lb, ga, gb) in boxes) {
      if (p.latitude < la || p.latitude > lb || p.longitude < ga || p.longitude > gb) continue;
      if (h.contains(p.latitude, p.longitude)) return h.name;
    }
    return null;
  }

  // ٣) پارچەکان
  final inside = <StreetPiece>[], outside = <StreetPiece>[];
  for (var si = 0; si < streets.length; si++) {
    final s = streets[si];
    for (var i = 1; i < s.points.length; i++) {
      final a = s.points[i - 1], b = s.points[i];
      final len = meters(a, b);
      final n = math.max(1, (len / pieceLen).ceil());
      for (var k = 0; k < n; k++) {
        final pa = LatLng(a.latitude + (b.latitude - a.latitude) * k / n, a.longitude + (b.longitude - a.longitude) * k / n);
        final pb = LatLng(
            a.latitude + (b.latitude - a.latitude) * (k + 1) / n, a.longitude + (b.longitude - a.longitude) * (k + 1) / n);
        final mid = LatLng((pa.latitude + pb.latitude) / 2, (pa.longitude + pb.longitude) / 2);
        final h = hoodOf(mid);
        final covered = near(mid);
        if (h == null && !covered) continue;
        final piece = StreetPiece(pa, pb, s.name, h, len / n, si)..covered = covered;
        (h == null ? outside : inside).add(piece);
      }
    }
  }
  return CoverageResult(inside, outside);
}

/// کۆڵانەکانی کەلار لە OpenStreetMap
class StreetService {
  StreetService._();

  static List<Street>? _cache;
  static const _file = 'kalar_streets_v1.json';

  /// سنووری کەلار
  static const bbox = (34.575, 45.255, 34.690, 45.390);

  @visibleForTesting
  static set debugStreets(List<Street>? s) => _cache = s;

  static bool get loaded => _cache != null;

  /// [refresh]: دووبارە لە ئینتەرنێتەوە دابەزێنە
  static Future<List<Street>> load({bool refresh = false}) async {
    if (_cache != null && !refresh) return _cache!;
    if (!refresh) {
      final saved = await _readSaved();
      if (saved != null) return _cache = parseCompact(saved);
    }
    final (s, w, n, e) = bbox;
    const types = 'primary|secondary|tertiary|unclassified|residential|living_street|service|road|trunk|pedestrian';
    final q = '[out:json][timeout:90];way["highway"~"^($types)\$"]($s,$w,$n,$e);out tags geom;';
    final r = await http
        .post(Uri.parse('https://overpass-api.de/api/interpreter'), body: {'data': q})
        .timeout(const Duration(seconds: 120));
    if (r.statusCode != 200) throw Exception('overpass ${r.statusCode}');
    final compact = compactFromOverpass(utf8.decode(r.bodyBytes));
    await _save(compact);
    return _cache = parseCompact(compact);
  }

  /// Overpass JSON ← شێوەی کورت: [[ناو، [lat,lng,lat,lng…]], …]
  static String compactFromOverpass(String body) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final out = <List<Object?>>[];
    for (final el in (j['elements'] as List? ?? const [])) {
      final m = el as Map<String, dynamic>;
      final geom = m['geometry'] as List?;
      if (geom == null || geom.length < 2) continue;
      final tags = (m['tags'] as Map?) ?? const {};
      final name = (tags['name:ckb'] ?? tags['name:ku'] ?? tags['name']) as String?;
      out.add([
        name,
        [
          for (final g in geom) ...[
            double.parse(((g as Map)['lat'] as num).toStringAsFixed(6)),
            double.parse((g['lon'] as num).toStringAsFixed(6)),
          ],
        ],
      ]);
    }
    return jsonEncode(out);
  }

  static List<Street> parseCompact(String s) {
    final list = jsonDecode(s) as List;
    return [
      for (final e in list)
        Street(
          (e as List)[0] as String?,
          [
            for (var i = 0; i + 1 < (e[1] as List).length; i += 2)
              LatLng(((e[1] as List)[i] as num).toDouble(), ((e[1] as List)[i + 1] as num).toDouble()),
          ],
        ),
    ];
  }

  static Future<String?> _readSaved() async {
    try {
      if (kIsWeb) return (await SharedPreferences.getInstance()).getString(_file);
      final f = File('${(await getApplicationSupportDirectory()).path}/$_file');
      return await f.exists() ? await f.readAsString() : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> _save(String s) async {
    try {
      if (kIsWeb) {
        await (await SharedPreferences.getInstance()).setString(_file, s);
        return;
      }
      final f = File('${(await getApplicationSupportDirectory()).path}/$_file');
      await f.writeAsString(s);
    } catch (_) {}
  }
}
