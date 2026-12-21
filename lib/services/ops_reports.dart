// lib/services/ops_reports.dart
//
// 📊 داتای ڕاپۆرتی گاز (fuel_report) و ڕاپۆرتی وەرشە (workshop_report) بۆ هەر ماوەیەک.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'store_report.dart' show ReportRange;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
DateTime _d(Object? v) => DateTime.tryParse('${v ?? ''}') ?? DateTime(2000);

Future<Map> _call(String fn, ReportRange r) async {
  final m = await Supabase.instance.client
      .rpc(fn, params: {'p_from': ReportRange.iso(r.from), 'p_to': ReportRange.iso(r.to)}) as Map;
  if (m['status'] != 'ok') throw Exception('${m['status']}');
  return m;
}

// ───────────────────────── گاز ─────────────────────────

class FuelVehicleRow {
  const FuelVehicleRow({
    required this.id,
    required this.name,
    this.plate,
    this.driver,
    this.quota,
    this.liters = 0,
    this.fills = 0,
    this.cost = 0,
    this.km = 0,
    this.lastAt,
  });

  factory FuelVehicleRow.fromMap(Map m) => FuelVehicleRow(
        id: _n(m['id']).toInt(),
        name: '${m['name'] ?? ''}',
        plate: m['plate'] as String?,
        driver: m['driver'] as String?,
        quota: m['quota'] == null ? null : _n(m['quota']),
        liters: _n(m['liters']),
        fills: _n(m['fills']).toInt(),
        cost: _n(m['cost']),
        km: _n(m['km']),
        lastAt: m['last_at'] == null ? null : _d(m['last_at']).toLocal(),
      );

  final int id;
  final String name;
  final String? plate, driver;
  final num? quota;
  final num liters, cost, km;
  final int fills;
  final DateTime? lastAt;

  String get label => plate == null || plate!.isEmpty ? name : '$name ($plate)';

  /// لیتر بۆ هەر ١٠٠ کم (ئەگەر کیلۆمەتر بەس بێت)
  double? get per100 => km >= 20 && liters > 0 ? liters / km * 100 : null;
}

class FuelDriverRow {
  const FuelDriverRow({required this.id, required this.name, this.liters = 0, this.fills = 0, this.vehicles = const []});

  factory FuelDriverRow.fromMap(Map m) => FuelDriverRow(
        id: _n(m['id']).toInt(),
        name: '${m['name'] ?? ''}',
        liters: _n(m['liters']),
        fills: _n(m['fills']).toInt(),
        vehicles: [for (final v in (m['vehicles'] as List? ?? const [])) '$v'],
      );

  final int id;
  final String name;
  final num liters;
  final int fills;
  final List<String> vehicles;
}

class FuelReport {
  const FuelReport({
    required this.range,
    this.months = 1,
    this.liters = 0,
    this.cost = 0,
    this.fills = 0,
    this.vehicleCount = 0,
    this.prevLiters = 0,
    this.prevCost = 0,
    this.km = 0,
    this.series = const [],
    this.vehicles = const [],
    this.drivers = const [],
  });

  factory FuelReport.fromMap(ReportRange range, Map m) {
    final t = (m['totals'] as Map?) ?? const {};
    final p = (m['prev'] as Map?) ?? const {};
    return FuelReport(
      range: range,
      months: _n(m['months']).toInt().clamp(1, 1200),
      liters: _n(t['liters']),
      cost: _n(t['cost']),
      fills: _n(t['fills']).toInt(),
      vehicleCount: _n(t['vehicles']).toInt(),
      prevLiters: _n(p['liters']),
      prevCost: _n(p['cost']),
      km: _n(m['km']),
      series: [
        for (final s in (m['series'] as List? ?? const []))
          (d: _d((s as Map)['d']), liters: _n(s['liters']), cost: _n(s['cost'])),
      ],
      vehicles: [for (final v in (m['vehicles'] as List? ?? const [])) FuelVehicleRow.fromMap(v as Map)],
      drivers: [for (final v in (m['drivers'] as List? ?? const [])) FuelDriverRow.fromMap(v as Map)],
    );
  }

  final ReportRange range;
  final int months, fills, vehicleCount;
  final num liters, cost, prevLiters, prevCost, km;
  final List<({DateTime d, num liters, num cost})> series;
  final List<FuelVehicleRow> vehicles;
  final List<FuelDriverRow> drivers;

  /// پێویستی ماوەکە: پێویستی مانگانە × ژمارەی مانگەکان (هەفتە ← بەشی هەفتەیەک)
  num? needOf(FuelVehicleRow v) {
    final q = v.quota;
    if (q == null) return null;
    final days = range.to.difference(range.from).inDays + 1;
    return days < 28 ? q * days / 30 : q * months;
  }

  num get need => vehicles.fold<num>(0, (a, v) => a + (needOf(v) ?? 0));
  int get withQuota => vehicles.where((v) => v.quota != null).length;
  List<FuelVehicleRow> get over => [for (final v in vehicles) if ((needOf(v) ?? double.infinity) < v.liters) v];
  List<FuelVehicleRow> get idle => [for (final v in vehicles) if (v.liters <= 0) v];

  /// لیتر بۆ هەر ١٠٠ کم بۆ هەموو ئۆتۆمبێلەکان پێکەوە
  double? get per100 {
    num l = 0, k = 0;
    for (final v in vehicles) {
      if (v.km >= 20 && v.liters > 0) {
        l += v.liters;
        k += v.km;
      }
    }
    return k > 0 ? l / k * 100 : null;
  }

  static Future<FuelReport> Function(ReportRange r) loader =
      (r) async => FuelReport.fromMap(r, await _call('fuel_report', r));
}

// ───────────────────────── وەرشە ─────────────────────────

class WorkshopReport {
  const WorkshopReport({
    required this.range,
    this.repairs = 0,
    this.cost = 0,
    this.parts = 0,
    this.labor = 0,
    this.vehicleCount = 0,
    this.prevRepairs = 0,
    this.prevCost = 0,
    this.open = 0,
    this.openOld = 0,
    this.series = const [],
    this.kinds = const [],
    this.shops = const [],
  });

  factory WorkshopReport.fromMap(ReportRange range, Map m) {
    final t = (m['totals'] as Map?) ?? const {};
    final p = (m['prev'] as Map?) ?? const {};
    return WorkshopReport(
      range: range,
      repairs: _n(t['repairs']).toInt(),
      cost: _n(t['cost']),
      parts: _n(t['parts']),
      labor: _n(t['labor']),
      vehicleCount: _n(t['vehicles']).toInt(),
      prevRepairs: _n(p['repairs']).toInt(),
      prevCost: _n(p['cost']),
      open: _n(m['open']).toInt(),
      openOld: _n(m['open_old']).toInt(),
      series: [
        for (final s in (m['series'] as List? ?? const []))
          (d: _d((s as Map)['d']), cost: _n(s['cost']), n: _n(s['n']).toInt()),
      ],
      kinds: [
        for (final s in (m['kinds'] as List? ?? const []))
          (kind: '${(s as Map)['kind']}', n: _n(s['n']).toInt(), cost: _n(s['cost'])),
      ],
      shops: [
        for (final s in (m['shops'] as List? ?? const []))
          (shop: '${(s as Map)['shop']}', n: _n(s['n']).toInt(), cost: _n(s['cost'])),
      ],
    );
  }

  final ReportRange range;
  final int repairs, vehicleCount, prevRepairs, open, openOld;
  final num cost, parts, labor, prevCost;
  final List<({DateTime d, num cost, int n})> series;
  final List<({String kind, int n, num cost})> kinds;
  final List<({String shop, int n, num cost})> shops;

  /// تێچووی تر (جگە لە پارچە و کرێی دەست)
  num get other => (cost - parts - labor) > 0 ? cost - parts - labor : 0;

  static Future<WorkshopReport> Function(ReportRange r) loader =
      (r) async => WorkshopReport.fromMap(r, await _call('workshop_report', r));
}
