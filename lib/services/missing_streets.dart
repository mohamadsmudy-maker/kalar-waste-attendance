// 🧹 کۆڵانە هەڵنەگیراوەکان: بۆ ڕۆژ و شەفتێک، هەموو سەیارەکان پێکەوە.
//
// • هەر سەیارەیەک لە گەڕەکەکانی خۆیدا دەژمێردرێت (computeCoverage).
// • ئەگەر دوو سەیارە یەک گەڕەکیان هەبێت، کۆڵانێک بە «هەڵگیراو» دادەنرێت
//   ئەگەر هەر یەکێکیان پێیدا ڕۆیشتبێت.
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

import 'neighborhood_service.dart';
import 'street_coverage.dart';
import 'vehicle_zones.dart';

/// کۆڵانێکی هەڵنەگیراو لە گەڕەکێکدا
class MissingStreet {
  MissingStreet(this.street, this.wayId, this.name, this.hood);

  /// ژمارەی کۆڵان لە لیستی هەموو کۆڵانەکان
  final int street;
  final int wayId;
  final String? name;
  final String hood;
  double meters = 0;

  /// پارچە هەڵنەگیراوەکان (بۆ کێشان لەسەر نەخشە)
  final List<(LatLng, LatLng)> segs = [];

  String get label => name ?? 'کۆڵانی بێ ناو';

  /// پارچە پێکەوەلکاوەکان وەک هێڵی درێژ (بۆ کێشانی ڕێکتر)
  List<List<LatLng>> get lines {
    final out = <List<LatLng>>[];
    for (final (a, b) in segs) {
      if (out.isNotEmpty && out.last.last == a) {
        out.last.add(b);
      } else {
        out.add([a, b]);
      }
    }
    return out;
  }
  LatLng get at => segs.isEmpty ? const LatLng(34.63, 45.32) : segs[segs.length ~/ 2].$1;
}

/// گەڕەکێک و کۆڵانە هەڵنەگیراوەکانی
class HoodMissing {
  HoodMissing(this.hood, this.vehicleIds);

  final String hood;
  final List<int> vehicleIds;
  double totalM = 0;
  double coveredM = 0;
  double skippedM = 0;
  final List<MissingStreet> streets = [];

  double get missingM => totalM - coveredM;
  double get percent => totalM == 0 ? 100 : coveredM / totalM * 100;
}

class MissingReport {
  const MissingReport(this.hoods);

  /// زۆرترین هەڵنەگیراو یەکەم
  final List<HoodMissing> hoods;

  int get streetCount => hoods.fold(0, (a, h) => a + h.streets.length);
  double get totalM => hoods.fold(0.0, (a, h) => a + h.totalM);
  double get coveredM => hoods.fold(0.0, (a, h) => a + h.coveredM);
  double get missingM => totalM - coveredM;
  double get percent => totalM == 0 ? 100 : coveredM / totalM * 100;
}

/// [zones]: تەنها گەڕەکەکانی شەفتەکە
/// [tracks]: ڕێڕەوی هەر سەیارەیەک (vehicle id ← خاڵەکان)
/// [marks]: کۆڵانە «ڕۆیشتووە»ی دەستییەکانی هەر سەیارەیەک
MissingReport computeMissing({
  required List<Street> streets,
  required List<Neighborhood> hoods,
  required List<VehicleZone> zones,
  required Map<int, List<LatLng>> tracks,
  Map<int, String> rules = const {},
  Map<int, Set<int>> marks = const {},
}) {
  final hoodByName = {for (final h in hoods) h.name: h};
  final byVehicle = <int, Set<String>>{};
  final byHood = <String, List<int>>{};
  for (final z in zones) {
    if (!hoodByName.containsKey(z.hood)) continue;
    (byVehicle[z.vehicleId] ??= {}).add(z.hood);
    final l = byHood[z.hood] ??= [];
    if (!l.contains(z.vehicleId)) l.add(z.vehicleId);
  }

  // چوارگۆشەی هەر کۆڵانێک (بۆ خێرایی)
  final boxes = [
    for (final s in streets)
      s.points.isEmpty
          ? (0.0, 0.0, 0.0, 0.0)
          : (
              s.points.map((p) => p.latitude).reduce(math.min),
              s.points.map((p) => p.latitude).reduce(math.max),
              s.points.map((p) => p.longitude).reduce(math.min),
              s.points.map((p) => p.longitude).reduce(math.max),
            ),
  ];

  // کلیلی پارچە ← (پارچە، ژمارەی گشتیی کۆڵان، هەڵگیراوە؟)
  final pieces = <String, (StreetPiece, int)>{};
  final covered = <String>{};
  final skipped = <String, (StreetPiece, int)>{};

  for (final e in byVehicle.entries) {
    final hs = [for (final n in e.value) hoodByName[n]!];
    var la = 90.0, lb = -90.0, ga = 180.0, gb = -180.0;
    for (final h in hs) {
      for (final p in h.points) {
        la = math.min(la, p.latitude);
        lb = math.max(lb, p.latitude);
        ga = math.min(ga, p.longitude);
        gb = math.max(gb, p.longitude);
      }
    }
    const pad = 0.0005;
    final idx = <int>[];
    for (var i = 0; i < streets.length; i++) {
      final b = boxes[i];
      if (streets[i].points.length < 2) continue;
      if (b.$2 < la - pad || b.$1 > lb + pad || b.$4 < ga - pad || b.$3 > gb + pad) continue;
      idx.add(i);
    }
    if (idx.isEmpty) continue;
    final res = computeCoverage(
      streets: [for (final i in idx) streets[i]],
      track: tracks[e.key] ?? const [],
      hoods: hs,
      rules: rules,
      manual: marks[e.key] ?? const {},
    );
    String key(StreetPiece p, int si) => '$si|${p.a.latitude}|${p.a.longitude}';
    for (final p in res.pieces) {
      final si = idx[p.street];
      final k = key(p, si);
      pieces[k] ??= (p, si);
      if (p.covered) covered.add(k);
    }
    for (final p in res.skipped) {
      final si = idx[p.street];
      skipped[key(p, si)] ??= (p, si);
    }
  }

  final out = <String, HoodMissing>{
    for (final e in byHood.entries) e.key: HoodMissing(e.key, e.value),
  };
  final miss = <String, MissingStreet>{};
  for (final e in pieces.entries) {
    final (p, si) = e.value;
    final h = out[p.hood];
    if (h == null) continue;
    h.totalM += p.meters;
    if (covered.contains(e.key)) {
      h.coveredM += p.meters;
      continue;
    }
    final m = miss['${p.hood}|$si'] ??= MissingStreet(si, streets[si].id, streets[si].name, p.hood!);
    m.meters += p.meters;
    m.segs.add((p.a, p.b));
  }
  for (final (p, _) in skipped.values) {
    out[p.hood]?.skippedM += p.meters;
  }
  for (final m in miss.values) {
    // پارچەی زۆر بچووک (≤ ١٥ م) بەزۆری تەنها گۆشەی کۆڵانێکی ترە
    if (m.meters < 15) {
      out[m.hood]!.coveredM += m.meters;
      continue;
    }
    out[m.hood]!.streets.add(m);
  }
  for (final h in out.values) {
    h.streets.sort((a, b) => b.meters.compareTo(a.meters));
  }
  final list = out.values.where((h) => h.totalM > 0).toList()
    ..sort((a, b) => b.missingM.compareTo(a.missingM));
  return MissingReport(list);
}

/// دەقی کورت بۆ ناردن (WhatsApp / Viber)
String missingReportText(HoodMissing h, String date, String vehicles) {
  String km(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} م';
  return [
    '🧹 کۆڵانە هەڵنەگیراوەکانی گەڕەکی ${h.hood}',
    '📅 $date • $vehicles',
    '${h.streets.length} کۆڵان • ${km(h.missingM)} • ${h.percent.round()}٪ هەڵگیراوە',
    '',
    for (var i = 0; i < h.streets.length; i++) '${i + 1}. ${h.streets[i].label} (${km(h.streets[i].meters)})',
  ].join('\n');
}
