// 🧹 کۆڵانە هەڵنەگیراوەکان: بۆ ڕۆژ و شەفتێک، هەموو ئۆتۆمبێلەکان پێکەوە.
//
// • هەر ئۆتۆمبێلێک لە گەڕەکەکانی خۆیدا دەژمێردرێت (computeCoverage).
// • ئەگەر دوو ئۆتۆمبێل یەک گەڕەکیان هەبێت، کۆڵانێک بە «هەڵگیراو» دادەنرێت
//   ئەگەر هەر یەکێکیان پێیدا ڕۆیشتبێت.
import 'dart:math' as math;

import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'neighborhood_service.dart';
import 'street_coverage.dart';
import 'vehicle_zones.dart';

/// پارچە پێکەوەلکاوەکان وەک هێڵی درێژ (بۆ کێشانی ڕێکتر)
List<List<LatLng>> joinSegs(List<(LatLng, LatLng)> segs) {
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

  late final List<List<LatLng>> lines = joinSegs(segs);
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

  /// پارچە هەڵگیراوەکان (بۆ کێشان لەسەر نەخشە)
  final List<(LatLng, LatLng)> doneSegs = [];
  late final List<List<LatLng>> doneLines = joinSegs(doneSegs);

  double get missingM => totalM - coveredM;
  double get percent => totalM == 0 ? 100 : coveredM / totalM * 100;
}

class MissingReport {
  const MissingReport(this.hoods, [this.unmapped = const []]);

  /// گەڕەکە دیاریکراوەکان کە هێشتا هیچ کۆڵانێکیان لە نەخشەکەدا نییە (ناژمێردرێن)
  final List<String> unmapped;

  /// زۆرترین هەڵنەگیراو یەکەم
  final List<HoodMissing> hoods;

  int get streetCount => hoods.fold(0, (a, h) => a + h.streets.length);
  double get totalM => hoods.fold(0.0, (a, h) => a + h.totalM);
  double get coveredM => hoods.fold(0.0, (a, h) => a + h.coveredM);
  double get missingM => totalM - coveredM;
  double get percent => totalM == 0 ? 100 : coveredM / totalM * 100;
}

/// [zones]: تەنها گەڕەکەکانی شەفتەکە
/// [tracks]: ڕێڕەوی هەر ئۆتۆمبێلێک (vehicle id ← خاڵەکان)
/// [marks]: کۆڵانە «ڕۆیشتووە»ی دەستییەکانی هەر ئۆتۆمبێلێک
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
      h.doneSegs.add((p.a, p.b));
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
  return MissingReport(list, [for (final h in out.values) if (h.totalM <= 0 && h.skippedM <= 0) h.hood]);
}

/// دەقی کورت بۆ ناردن (WhatsApp / Viber)
/// [near]: ناوی نزیکترین شەقام بۆ کۆڵانێکی بێ ناو (null = نییە)
String missingReportText(HoodMissing h, String date, String vehicles, {String? Function(MissingStreet s)? near}) {
  String km(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} م';
  return [
    '🧹 کۆڵانە هەڵنەگیراوەکانی گەڕەکی ${h.hood}',
    '📅 $date • $vehicles',
    '${h.streets.length} کۆڵان • ${km(h.missingM)} • ${h.percent.round()}٪ هەڵگیراوە',
    '',
    for (final (i, s) in h.streets.indexed)
      '${i + 1}. ${s.label}${near?.call(s) == null ? '' : '، نزیک ${near!(s)}'} (${km(s.meters)})',
  ].join('\n');
}

/// ڕۆژێکی گەڕەکێک لە مێژوودا
class CoverageDay {
  const CoverageDay(this.date, this.shift, this.hood, this.vehicleIds, this.totalM, this.coveredM, this.missing);

  final DateTime date;
  final String shift;
  final String hood;
  final List<int> vehicleIds;
  final double totalM;
  final double coveredM;
  final List<int> missing;

  double get percent => totalM == 0 ? 100 : coveredM / totalM * 100;

  factory CoverageDay.fromMap(Map<String, dynamic> m) => CoverageDay(
        DateTime.parse('${m['work_date']}'),
        '${m['shift']}',
        '${m['hood']}',
        [for (final v in (m['vehicle_ids'] as List? ?? const [])) (v as num).toInt()],
        (m['total_m'] as num? ?? 0).toDouble(),
        (m['covered_m'] as num? ?? 0).toDouble(),
        [for (final v in (m['missing'] as List? ?? const [])) (v as num).toInt()],
      );
}

/// کورتەی مێژوو (چەند ڕۆژ)
class CoverageHistory {
  CoverageHistory(this.days);

  final List<CoverageDay> days;

  /// ڕێژەی هەر ڕۆژێک (هەموو گەڕەکەکان پێکەوە)
  List<(DateTime, double)> get daily {
    final m = <DateTime, (double, double)>{};
    for (final d in days) {
      final o = m[d.date] ?? (0.0, 0.0);
      m[d.date] = (o.$1 + d.coveredM, o.$2 + d.totalM);
    }
    final keys = m.keys.toList()..sort();
    return [for (final k in keys) (k, m[k]!.$2 == 0 ? 100.0 : m[k]!.$1 / m[k]!.$2 * 100)];
  }

  double get percent {
    final t = days.fold(0.0, (a, d) => a + d.totalM);
    return t == 0 ? 100 : days.fold(0.0, (a, d) => a + d.coveredM) / t * 100;
  }

  /// گەڕەکەکان: (ناو، ڕێژە، ژمارەی ڕۆژ، ئۆتۆمبێلەکانی دوایین ڕۆژ) — خراپترین یەکەم
  List<(String, double, int, List<int>)> get hoods {
    final m = <String, List<CoverageDay>>{};
    for (final d in days) {
      (m[d.hood] ??= []).add(d);
    }
    final out = [
      for (final e in m.entries)
        (
          e.key,
          () {
            final t = e.value.fold(0.0, (a, d) => a + d.totalM);
            return t == 0 ? 100.0 : e.value.fold(0.0, (a, d) => a + d.coveredM) / t * 100;
          }(),
          e.value.length,
          (e.value..sort((a, b) => a.date.compareTo(b.date))).last.vehicleIds,
        ),
    ];
    out.sort((a, b) => a.$2.compareTo(b.$2));
    return out;
  }

  /// ئەو کۆڵانانەی زۆرترین جار هەڵنەگیراون: (way id، گەڕەک، ژمارەی ڕۆژ)
  List<(int, String, int)> get repeat {
    final m = <(int, String), int>{};
    for (final d in days) {
      for (final w in d.missing.toSet()) {
        m[(w, d.hood)] = (m[(w, d.hood)] ?? 0) + 1;
      }
    }
    final out = [for (final e in m.entries) if (e.value >= 2) (e.key.$1, e.key.$2, e.value)];
    out.sort((a, b) => b.$3.compareTo(a.$3));
    return out;
  }
}

class CoverageHistoryService {
  CoverageHistoryService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// ئەنجامی ڕۆژێک پاشەکەوت دەکات (هەر جارێک دووبارە بکرێتەوە، نوێ دەبێتەوە)
  static Future<void> save(DateTime date, String shift, MissingReport r) async {
    if (r.hoods.isEmpty) return;
    final now = DateTime.now().toUtc().toIso8601String();
    await _db.from('coverage_daily').upsert([
      for (final h in r.hoods)
        {
          'work_date': _ymd(date),
          'shift': shift,
          'hood': h.hood,
          'vehicle_ids': h.vehicleIds,
          'total_m': h.totalM,
          'covered_m': h.coveredM,
          'missing': {for (final s in h.streets) if (s.wayId != 0) s.wayId}.toList(),
          'updated_at': now,
        },
    ]);
  }

  static Future<CoverageHistory> range(DateTime from, DateTime to, String shift) async {
    final rows = await _db
        .from('coverage_daily')
        .select()
        .eq('shift', shift)
        .gte('work_date', _ymd(from))
        .lte('work_date', _ymd(to))
        .order('work_date') as List;
    return CoverageHistory([for (final r in rows) CoverageDay.fromMap(Map<String, dynamic>.from(r as Map))]);
  }
}
