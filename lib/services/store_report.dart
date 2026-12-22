// lib/services/store_report.dart
//
// 📊 ڕاپۆرتی مەخزەن (store_report): کەرەستە، ڕەوتی دان، کرێکاران، ئۆتۆمبێل، شۆفێران و وەرشە
// بۆ هەفتە / مانگ / ساڵ — و فایلی Excel ـی هەمان ڕاپۆرت.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'store_service.dart' show storeQty;
import 'xlsx_writer.dart';

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
DateTime _d(Object? v) => DateTime.tryParse('${v ?? ''}') ?? DateTime(2000);
List<Map<String, dynamic>> _l(Object? v) =>
    v is List ? [for (final x in v) if (x is Map) Map<String, dynamic>.from(x)] : const [];

/// جۆری ماوە
enum ReportSpan { week, month, year, custom }

const kuMonths = [
  'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران', //
  'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم',
];

/// ماوەیەک: سەرەتا و کۆتایی (هەردووکیان لەناودا)
class ReportRange {
  const ReportRange(this.span, this.from, this.to);
  final ReportSpan span;
  final DateTime from, to;

  /// ماوەی ئێستا بۆ ئەو ڕۆژە (هەفتە لە شەممەوە دەست پێدەکات)
  factory ReportRange.of(ReportSpan span, DateTime day) {
    final d = DateTime(day.year, day.month, day.day);
    switch (span) {
      case ReportSpan.week:
        final start = d.subtract(Duration(days: (d.weekday + 1) % 7)); // شەممە
        return ReportRange(span, start, start.add(const Duration(days: 6)));
      case ReportSpan.month:
        return ReportRange(span, DateTime(d.year, d.month), DateTime(d.year, d.month + 1, 0));
      case ReportSpan.year:
        return ReportRange(span, DateTime(d.year), DateTime(d.year, 12, 31));
      case ReportSpan.custom:
        return ReportRange(span, d, d);
    }
  }

  ReportRange shift(int step) => switch (span) {
    ReportSpan.week => ReportRange.of(span, from.add(Duration(days: 7 * step))),
    ReportSpan.month => ReportRange.of(span, DateTime(from.year, from.month + step)),
    ReportSpan.year => ReportRange.of(span, DateTime(from.year + step)),
    ReportSpan.custom => ReportRange(
      span,
      DateTime(from.year, from.month, from.day + days * step),
      DateTime(to.year, to.month, to.day + days * step),
    ),
  };

  /// ژمارەی ڕۆژەکان (سەرەتا و کۆتایی لەناودا)
  int get days => DateTime.utc(to.year, to.month, to.day).difference(DateTime.utc(from.year, from.month, from.day)).inDays + 1;

  /// ماوەی درێژ: هێڵکاری مانگ بە مانگ (وەک سێرڤەر: زیاتر لە ٦٣ ڕۆژ)
  bool get monthly => days > 63;

  bool contains(DateTime t) => !t.isBefore(from) && !t.isAfter(to);

  String get label => switch (span) {
    ReportSpan.week => 'هەفتەی ${from.day}/${from.month} – ${to.day}/${to.month}/${to.year}',
    ReportSpan.month => '${kuMonths[from.month - 1]} ${from.year}',
    ReportSpan.year => 'ساڵی ${from.year}',
    ReportSpan.custom => '${from.day}/${from.month}/${from.year} – ${to.day}/${to.month}/${to.year}',
  };

  String get prevLabel => switch (span) {
    ReportSpan.week => 'هەفتەی پێشوو',
    ReportSpan.month => 'مانگی پێشوو',
    ReportSpan.year => 'ساڵی پێشوو',
    ReportSpan.custom => 'ماوەی پێشوو',
  };

  static String iso(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class RItem {
  const RItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.kind,
    this.given = 0,
    this.returned = 0,
    this.received = 0,
    this.value = 0,
    this.people = 0,
    this.vehicles = 0,
    this.onHand = 0,
    this.replaced = 0,
  });
  final int id;
  final String name, unit, kind;
  final num given, returned, received, value, onHand;

  /// چەندی لە جیاتی کۆنی شکاو/ون درا
  final num replaced;
  final int people, vehicles;
  bool get fuel => kind == 'fuel';

  factory RItem.fromMap(Map<String, dynamic> m) => RItem(
    id: _n(m['id']).toInt(),
    name: '${m['name'] ?? ''}',
    unit: '${m['unit'] ?? ''}',
    kind: '${m['kind'] ?? 'item'}',
    given: _n(m['given']),
    returned: _n(m['returned']),
    received: _n(m['received']),
    value: _n(m['value']),
    people: _n(m['people']).toInt(),
    vehicles: _n(m['vehicles']).toInt(),
    onHand: _n(m['on_hand']),
    replaced: _n(m['replaced']),
  );
}

/// خاڵێکی چارت: [b] سەرەتای ڕۆژ/هەفتە/مانگ
class RPoint {
  const RPoint(this.b, this.item, this.qty, this.value);
  final DateTime b;
  final int item;
  final num qty, value;
}

class RLine {
  const RLine(this.item, this.unit, this.qty, this.returned, [this.replaced = 0]);
  final String item, unit;
  final num qty, returned, replaced;
}

class RWorker {
  const RWorker({
    required this.id,
    required this.name,
    this.team = '',
    this.job = 'worker',
    this.qty = 0,
    this.value = 0,
    this.moves = 0,
    this.lastAt,
    this.items = const [],
  });
  final int id;
  final String name, team, job;
  final num qty, value;
  final int moves;
  final DateTime? lastAt;
  final List<RLine> items;

  factory RWorker.fromMap(Map<String, dynamic> m) => RWorker(
    id: _n(m['id']).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team'] ?? ''}',
    job: '${m['job'] ?? 'worker'}',
    qty: _n(m['qty']),
    value: _n(m['value']),
    moves: _n(m['moves']).toInt(),
    lastAt: m['last_at'] == null ? null : DateTime.tryParse('${m['last_at']}')?.toLocal(),
    items: [
      for (final x in _l(m['items']))
        RLine('${x['item'] ?? ''}', '${x['unit'] ?? ''}', _n(x['qty']), _n(x['returned']), _n(x['replaced'])),
    ],
  );

  /// بڕی کەرەستەیەکی دیاریکراو
  num of(String item) => items.where((l) => l.item == item).fold<num>(0, (a, l) => a + l.qty);
}

class RVehicle {
  const RVehicle({
    required this.id,
    required this.name,
    this.driver,
    this.fuel = 0,
    this.fuelValue = 0,
    this.parts = 0,
    this.partsValue = 0,
    this.workshop = 0,
    this.value = 0,
    this.moves = 0,
    this.km = 0,
  });
  final int id;
  final String name;
  final String? driver;
  final num fuel, fuelValue, parts, partsValue, workshop, value, km;
  final int moves;

  /// لیتر بۆ هەر ١٠٠ کم
  num? get per100 => km >= 20 && fuel > 0 ? fuel * 100 / km : null;

  factory RVehicle.fromMap(Map<String, dynamic> m) => RVehicle(
    id: _n(m['id']).toInt(),
    name: '${m['name'] ?? ''}',
    driver: m['driver'] as String?,
    fuel: _n(m['fuel']),
    fuelValue: _n(m['fuel_value']),
    parts: _n(m['parts']),
    partsValue: _n(m['parts_value']),
    workshop: _n(m['workshop']),
    value: _n(m['value']),
    moves: _n(m['moves']).toInt(),
    km: _n(m['km']),
  );
}

class RDriver {
  const RDriver({required this.id, required this.name, this.fuel = 0, this.fuelValue = 0, this.km = 0, this.vehicles = const []});
  final int id;
  final String name;
  final num fuel, fuelValue, km;
  final List<String> vehicles;

  factory RDriver.fromMap(Map<String, dynamic> m) => RDriver(
    id: _n(m['id']).toInt(),
    name: '${m['name'] ?? ''}',
    fuel: _n(m['fuel']),
    fuelValue: _n(m['fuel_value']),
    km: _n(m['km']),
    vehicles: [for (final v in (m['vehicles'] as List? ?? const [])) '$v'],
  );
}

class RPart {
  const RPart(this.item, this.unit, this.qty, this.value, this.vehicles);
  final String item, unit;
  final num qty, value;
  final int vehicles;
}

class StoreReport {
  const StoreReport({
    required this.from,
    required this.to,
    this.bucket = 'day',
    this.value = 0,
    this.moves = 0,
    this.fuel = 0,
    this.itemsQty = 0,
    this.people = 0,
    this.vehicleCount = 0,
    this.workshopValue = 0,
    this.received = 0,
    this.returned = 0,
    this.replaced = 0,
    this.prevValue = 0,
    this.prevFuel = 0,
    this.prevItems = 0,
    this.items = const [],
    this.series = const [],
    this.workers = const [],
    this.vehicles = const [],
    this.drivers = const [],
    this.workshop = const [],
  });

  final DateTime from, to;
  final String bucket;
  final num value, fuel, itemsQty, workshopValue, received, returned, prevValue, prevFuel, prevItems;
  final int moves, people, vehicleCount, replaced;
  final List<RItem> items;
  final List<RPoint> series;
  final List<RWorker> workers;
  final List<RVehicle> vehicles;
  final List<RDriver> drivers;
  final List<RPart> workshop;

  bool get empty => moves == 0;

  factory StoreReport.fromMap(Map<String, dynamic> m) {
    final t = Map<String, dynamic>.from(m['totals'] as Map? ?? const {});
    final p = Map<String, dynamic>.from(m['prev'] as Map? ?? const {});
    return StoreReport(
      from: _d(m['from']),
      to: _d(m['to']),
      bucket: '${m['bucket'] ?? 'day'}',
      value: _n(t['value']),
      moves: _n(t['moves']).toInt(),
      fuel: _n(t['fuel']),
      itemsQty: _n(t['items']),
      people: _n(t['people']).toInt(),
      vehicleCount: _n(t['vehicles']).toInt(),
      workshopValue: _n(t['workshop']),
      received: _n(t['received']),
      returned: _n(t['returned']),
      replaced: _n(t['replaced']).toInt(),
      prevValue: _n(p['value']),
      prevFuel: _n(p['fuel']),
      prevItems: _n(p['items']),
      items: [for (final x in _l(m['items'])) RItem.fromMap(x)],
      series: [for (final x in _l(m['series'])) RPoint(_d(x['b']), _n(x['item']).toInt(), _n(x['qty']), _n(x['value']))],
      workers: [for (final x in _l(m['workers'])) RWorker.fromMap(x)],
      vehicles: [for (final x in _l(m['vehicles'])) RVehicle.fromMap(x)],
      drivers: [for (final x in _l(m['drivers'])) RDriver.fromMap(x)],
      workshop: [
        for (final x in _l(m['workshop']))
          RPart('${x['item'] ?? ''}', '${x['unit'] ?? ''}', _n(x['qty']), _n(x['value']), _n(x['vehicles']).toInt()),
      ],
    );
  }

  /// خانەکانی چارت (هەموو ڕۆژ/هەفتە/مانگەکانی ماوەکە، بەتاڵەکانیش)
  List<DateTime> get buckets {
    final out = <DateTime>[];
    switch (bucket) {
      case 'month':
        for (var d = DateTime(from.year, from.month); !d.isAfter(to); d = DateTime(d.year, d.month + 1)) {
          out.add(d);
        }
      case 'week':
        var d = from.subtract(Duration(days: from.weekday - 1)); // دووشەممە (وەک date_trunc)
        for (; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 7)) {
          out.add(d);
        }
      default:
        for (var d = from; !d.isAfter(to); d = DateTime(d.year, d.month, d.day + 1)) {
          out.add(d);
        }
    }
    return out;
  }

  /// ناوی کورتی خانەیەکی چارت
  String bucketLabel(DateTime b) => switch (bucket) {
    'month' => kuMonths[b.month - 1],
    'week' => '${b.day}/${b.month}',
    _ => '${b.day}',
  };
}

class StoreReportService {
  static Future<StoreReport> load(ReportRange r) async {
    final res = await Supabase.instance.client.rpc(
      'store_report',
      params: {'p_from': ReportRange.iso(r.from), 'p_to': ReportRange.iso(r.to)},
    );
    final m = Map<String, dynamic>.from(res as Map);
    if (m['status'] != 'ok') throw Exception('store_report: ${m['status']}');
    return StoreReport.fromMap(m);
  }

  /// فایلی Excel: کورتە، کرێکاران (کێ چی بردووە)، ئۆتۆمبێل، شۆفێران، وەرشە
  static Uint8List excel(StoreReport r, String title) {
    XCell h(String s) => XCell(s, XStyle.header);
    XCell c(Object? v) => XCell(v);
    XCell m(num v) => XCell(v, XStyle.money);
    XSheet sheet(String name, String sub, List<String> head, List<double> widths) {
      final s = XSheet(name);
      s.add([XCell('ڕاپۆرتی مەخزەن — $title', XStyle.title)], height: 26);
      s.merge(1, 0, head.length - 1);
      s.add([XCell(sub, XStyle.subtitle)]);
      s.merge(2, 0, head.length - 1);
      s.add([for (final x in head) h(x)], height: 22);
      for (var i = 0; i < widths.length; i++) {
        s.widths[i] = widths[i];
      }
      return s;
    }

    final sum = sheet('کەرەستەکان', 'بەهای دراوە: ${storeQty(r.value)} دینار • جوڵە: ${r.moves}',
        ['کەرەستە', 'یەکە', 'دراوە', 'لە جیاتی کۆن', 'گەڕاوەتەوە', 'هاتووە', 'بەهای دراوە', 'کەسەکان', 'ئێستا ماوە'],
        [22, 9, 11, 13, 12, 11, 15, 10, 12]);
    for (final i in r.items) {
      sum.add([
        XCell(i.name, XStyle.name), c(i.unit), c(i.given), c(i.replaced), c(i.returned), c(i.received), m(i.value),
        c(i.people), c(i.onHand),
      ]);
    }

    final ws = sheet('کرێکاران', 'کێ چی بردووە', ['ناو', 'تیم', 'کەرەستە', 'بڕ', 'لە جیاتی کۆن', 'گەڕاوەتەوە', 'بەهای گشتی'],
        [28, 16, 18, 9, 13, 12, 15]);
    for (final w in r.workers) {
      var first = true;
      for (final l in w.items) {
        ws.add([
          XCell(first ? w.name : '', XStyle.name),
          c(first ? w.team : ''),
          c('${l.item} (${l.unit})'),
          c(l.qty),
          c(l.replaced),
          c(l.returned),
          first ? m(w.value) : c(null),
        ]);
        first = false;
      }
    }

    final vs = sheet('ئۆتۆمبێل', 'گاز و پارچە بۆ هەر ئۆتۆمبێلێک',
        ['ئۆتۆمبێل', 'شۆفێر', 'گاز (لیتر)', 'بەهای گاز', 'پارچە', 'بەهای پارچە', 'وەرشە', 'کیلۆمەتر', 'لیتر/١٠٠کم', 'کۆی بەها'],
        [24, 22, 11, 13, 9, 13, 12, 11, 11, 14]);
    for (final v in r.vehicles) {
      vs.add([
        XCell(v.name, XStyle.name), c(v.driver ?? ''), c(v.fuel), m(v.fuelValue), c(v.parts), m(v.partsValue),
        m(v.workshop), c(v.km.round()), c(v.per100 == null ? '' : num.parse(v.per100!.toStringAsFixed(1))), m(v.value),
      ]);
    }

    final ds = sheet('شۆفێران', 'گازی ئەو ئۆتۆمبێلانەی لێیان خوڕیوە', ['شۆفێر', 'ئۆتۆمبێل', 'گاز (لیتر)', 'بەهای گاز', 'کیلۆمەتر'],
        [24, 30, 11, 13, 11]);
    for (final d in r.drivers) {
      ds.add([XCell(d.name, XStyle.name), c(d.vehicles.join('، ')), c(d.fuel), m(d.fuelValue), c(d.km.round())]);
    }

    final wk = sheet('وەرشە', 'پارچەی مەخزەن بۆ چاککردنەوە', ['پارچە', 'یەکە', 'بڕ', 'بەها', 'ئۆتۆمبێل'], [24, 9, 9, 14, 10]);
    for (final p in r.workshop) {
      wk.add([XCell(p.item, XStyle.name), c(p.unit), c(p.qty), m(p.value), c(p.vehicles)]);
    }
    return buildXlsx([sum, ws, vs, ds, wk]);
  }
}
