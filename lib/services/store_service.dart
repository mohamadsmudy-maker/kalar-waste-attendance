import 'dart:math';
// lib/services/store_service.dart
//
// 📦 مەخزەن: بڕی ماوە، هاتن، دان بە کرێکار/ئۆتۆمبێل (بە QR)، گەڕانەوە، کیلۆمەتری ئۆتۆمبێل.
// تەنها سەرپەرشتیار و ئەو چاودێرانەی سەرپەرشتیار کردوونی بە «بەرپرسی مەخزەن».
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_tools.dart';
import 'once.dart';
import 'outbox.dart';

SupabaseClient get _db => Supabase.instance.client;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// ژمارەی جوان: 12.0 → 12 ، 12.5 → 12.5 ، 1200 → 1,200
String storeQty(num v) {
  // سەرەتا خڕ دەکرێتەوە، ئینجا دابەش دەکرێت: 49.99 → 50، نەک «49.10»
  final tenths = (v.abs() * 10).round();
  final frac = tenths % 10;
  final s = '${tenths ~/ 10}';
  final b = StringBuffer(v < 0 && tenths > 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  if (frac != 0) b.write('.$frac');
  return b.toString();
}

class StoreItem {
  const StoreItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.kind,
    this.minQty = 0,
    this.active = true,
    this.inQty = 0,
    this.outQty = 0,
    this.onHand = 0,
    this.monthOut = 0,
    this.lastAt,
    this.avgPrice,
    this.avgMonth = 0,
    this.lifeDays,
    this.held = 0,
  });

  /// لای چاودێرەکانە (بە کۆمەڵ دراوە، هێشتا دابەش نەکراوە) — لە [onHand] نییە
  final num held;

  /// بەکارهێنانی مانگانە (٣ مانگی ڕابردوو ÷ ٣)
  final num avgMonth;

  /// ماوەی بەکارهێنانی ئاسایی (ڕۆژ)، بۆ نموونە جزمە ١٨٠
  final int? lifeDays;

  /// پێشنیاری کڕین: بەشی مانگێک + کەمترین بڕ − ئەوەی ماوە (null ئەگەر پێویست نەبێت)
  num? get buySuggestion {
    if (!active || (!low && (avgMonth <= 0 || onHand >= avgMonth * .5))) return null;
    final need = (avgMonth + minQty - onHand).ceil();
    return need > 0 ? need : null;
  }

  /// نرخی ناوەندی دانەیەک (لە هاتنە نرخدارەکان)
  final num? avgPrice;

  final int id;
  final String name, unit, kind;
  final num minQty, inQty, outQty, onHand, monthOut;
  final bool active;
  final DateTime? lastAt;

  bool get fuel => kind == 'fuel';
  bool get low => active && (onHand <= 0 || (minQty > 0 && onHand <= minQty));

  factory StoreItem.fromMap(Map m) => StoreItem(
    id: _n(m['item_id'] ?? m['id']).toInt(),
    name: '${m['name'] ?? ''}',
    unit: '${m['unit'] ?? 'دانە'}',
    kind: '${m['kind'] ?? 'item'}',
    minQty: _n(m['min_qty']),
    active: m['active'] != false,
    inQty: _n(m['in_qty']),
    outQty: _n(m['out_qty']),
    onHand: _n(m['on_hand']),
    monthOut: _n(m['month_out']),
    lastAt: _t(m['last_at']),
    avgPrice: m['avg_price'] == null ? null : _n(m['avg_price']),
    avgMonth: _n(m['avg_month']),
    lifeDays: m['life_days'] == null ? null : _n(m['life_days']).toInt(),
    held: _n(m['held']),
  );
}

/// گازی نائاسایی (تەنها سەرپەرشتیار دەیبینێت)
class FuelAlert {
  const FuelAlert({
    required this.moveId,
    required this.vehicleId,
    required this.vehicle,
    required this.at,
    required this.liters,
    required this.kind,
    this.kmSince,
    this.rate,
    this.normalRate,
    this.by = '',
  });
  final int moveId, vehicleId;
  final String vehicle, kind, by;
  final DateTime at;
  final num liters;
  final int? kmSince;
  final num? rate, normalRate;

  String get title => switch (kind) {
    'twice' => 'دوو جار گاز لە یەک ڕۆژدا',
    'short' => 'دووبارە دوای تەنها ${kmSince ?? 0} کم',
    _ => 'مەسرەفی زۆر: ${storeQty(rate ?? 0)} لیتر بۆ هەر 100 کم',
  };

  String get detail => switch (kind) {
    'high' => 'ئاستی ئاسایی ئەم ئۆتۆمبێلە ${storeQty(normalRate ?? 0)} لیترە بۆ 100 کم',
    'short' => 'لە دوایین گازەوە تەنها ${kmSince ?? 0} کم ڕۆیشتووە',
    _ => 'هەمان ڕۆژ پێشتریش گازی پێدرابوو',
  };

  factory FuelAlert.fromMap(Map m) => FuelAlert(
    moveId: _n(m['move_id']).toInt(),
    vehicleId: _n(m['vehicle_id']).toInt(),
    vehicle: '${m['vehicle'] ?? ''}',
    at: _t(m['at']) ?? DateTime.now(),
    liters: _n(m['liters']),
    kind: '${m['kind'] ?? 'high'}',
    kmSince: m['km_since'] == null ? null : _n(m['km_since']).toInt(),
    rate: m['rate'] == null ? null : _n(m['rate']),
    normalRate: m['normal_rate'] == null ? null : _n(m['normal_rate']),
    by: '${m['by_name'] ?? ''}',
  );
}

/// ژماردنێکی مەخزەن: ژمارەی ڕاستەقینە بەراورد بە ژمارەی سیستەم
class StoreCount {
  const StoreCount({
    required this.id,
    required this.at,
    required this.item,
    required this.unit,
    required this.counted,
    required this.expected,
    required this.diff,
    this.value,
    this.by = '',
  });
  final int id;
  final DateTime at;
  final String item, unit, by;
  final num counted, expected, diff;
  final num? value;

  factory StoreCount.fromMap(Map m) => StoreCount(
    id: _n(m['id']).toInt(),
    at: _t(m['at']) ?? DateTime.now(),
    item: '${m['item'] ?? ''}',
    unit: '${m['unit'] ?? ''}',
    counted: _n(m['counted']),
    expected: _n(m['expected']),
    diff: _n(m['diff']),
    value: m['value'] == null ? null : _n(m['value']),
    by: '${m['by_name'] ?? ''}',
  );
}

/// ئەنجامی ژماردن
class CountResult {
  const CountResult(this.status, {this.expected = 0, this.diff = 0});
  final String status;
  final num expected, diff;
}

class StoreVehicle {
  const StoreVehicle({
    required this.id,
    required this.name,
    this.plate,
    this.driver,
    this.odometer,
    this.baseSet = false,
    this.kmMonth = 0,
    this.fuelMonth = 0,
    this.lastFuelAt,
    this.lastFuel,
    this.fuelQuota,
  });

  final int id;
  final String name;
  final String? plate, driver;

  /// گازی پێویستی مانگانە (لیتر)، null ← دیاری نەکراوە
  final num? fuelQuota;

  /// ماوەی ئەم مانگە لە گازی پێویست (نێگەتیڤ ← زیاتر دراوە)
  num? get fuelLeft => fuelQuota == null ? null : fuelQuota! - fuelMonth;
  final int? odometer;
  final bool baseSet;
  final num kmMonth, fuelMonth;
  final DateTime? lastFuelAt;
  final num? lastFuel;

  String get label => plate == null || plate!.isEmpty ? name : '$name ($plate)';
  String get qr => 'KV:$id';

  /// لیتر بۆ هەر ١٠٠ کیلۆمەتر لەم مانگەدا (null ئەگەر کیلۆمەتر کەم بێت)
  double? get per100 => kmMonth >= 20 && fuelMonth > 0 ? fuelMonth / kmMonth * 100 : null;

  factory StoreVehicle.fromMap(Map m) => StoreVehicle(
    id: _n(m['id']).toInt(),
    name: '${m['name'] ?? ''}',
    plate: m['plate'] as String?,
    driver: m['driver'] as String?,
    odometer: m['odometer'] == null ? null : _n(m['odometer']).toInt(),
    baseSet: m['base_set'] == true,
    kmMonth: _n(m['km_month']),
    fuelMonth: _n(m['fuel_month']),
    lastFuelAt: _t(m['last_fuel_at']),
    lastFuel: m['last_fuel'] == null ? null : _n(m['last_fuel']),
    fuelQuota: m['fuel_quota'] == null ? null : _n(m['fuel_quota']),
  );
}

class StoreMove {
  const StoreMove({
    required this.id,
    required this.at,
    required this.kind,
    required this.item,
    required this.unit,
    required this.qty,
    this.workerId,
    this.worker,
    this.vehicleId,
    this.vehicle,
    this.odometer,
    this.cost,
    this.note = '',
    this.by = '',
    this.returned = false,
    this.closed,
    this.replaced,
    this.scanned,
    this.confirm,
    this.confirmNote,
  });

  final int id;
  final DateTime at;
  final String kind, item, unit, note, by;
  final num qty;
  final int? workerId, vehicleId, odometer;
  final String? worker, vehicle;
  final num? cost;
  final bool returned;

  /// کۆنەکە بۆچی داخرا (broken / lost / worn / other) — ئیتر ناگەڕێتەوە
  final String? closed;

  /// ئەمە لە جیاتی کۆنێک درا (هۆکارەکەی)
  final String? replaced;

  /// وەرگر بە QR ناسرایەوە؟ false = بە ناو هەڵبژێردرا (بێ سکان)، null = تۆماری کۆن
  final bool? scanned;

  /// پشتڕاستکردنەوەی وەرگر: pending · yes · no · auto · null (کۆن)
  final String? confirm;
  final String? confirmNote;

  /// کرێکار دەتوانێت بیگەڕێنێتەوە
  bool get returnable => kind == 'out' && workerId != null && !returned && closed == null;

  factory StoreMove.fromMap(Map m) => StoreMove(
    id: _n(m['id']).toInt(),
    at: _t(m['at']) ?? DateTime.now(),
    kind: '${m['kind']}',
    item: '${m['item'] ?? ''}',
    unit: '${m['unit'] ?? ''}',
    qty: _n(m['qty']),
    workerId: m['worker_id'] == null ? null : _n(m['worker_id']).toInt(),
    worker: m['worker'] as String?,
    vehicleId: m['vehicle_id'] == null ? null : _n(m['vehicle_id']).toInt(),
    vehicle: m['vehicle'] as String?,
    odometer: m['odometer'] == null ? null : _n(m['odometer']).toInt(),
    cost: m['cost'] == null ? null : _n(m['cost']),
    note: '${m['note'] ?? ''}',
    by: '${m['by_name'] ?? ''}',
    returned: m['returned'] == true,
    closed: m['closed'] as String?,
    replaced: m['replaced'] as String?,
    scanned: m['scanned'] as bool?,
    confirm: m['confirm'] as String?,
    confirmNote: m['confirm_note'] as String?,
  );
}

/// وەرگر: کرێکار یان ئۆتۆمبێل
class StoreTarget {
  const StoreTarget.worker(this.id, this.name, {this.sub = '', this.job = '', this.forParty}) : vehicle = false;
  const StoreTarget.vehicle(this.id, this.name, {this.sub = ''})
      : vehicle = true,
        job = '',
        forParty = null;

  final int id;
  final String name, sub;
  final bool vehicle;

  /// کاری کەسەکە (worker/driver/supervisor/...)؛ بۆ ئۆتۆمبێل بەتاڵە
  final String job;

  /// چاودێر: دەکرێت کەرەستەی لەسەر تۆمار بکرێت بۆ دابەشکردن بەسەر کرێکاران
  bool get supervisor => !vehicle && job == 'supervisor';

  /// QR ـی «بۆ لایەنی تر» (KP): کەرەستەکە بۆ ئەم لایەنە دەبرێت
  final String? forParty;

  /// تێبینیی دان: «بۆ: لایەن» لە پێشەوە
  String noteFor(String note) {
    final p = forParty, n = note.trim();
    if (p == null || p.isEmpty) return note;
    return n.isEmpty ? 'بۆ: $p' : 'بۆ: $p • $n';
  }
}

/// هۆکارەکانی گۆڕینەوەی کەرەستەی کۆن
const storeReasons = {'broken': 'شکاوە', 'lost': 'ون بووە', 'worn': 'بەکەڵک نەماوە', 'other': 'هۆکاری تر'};

/// جارێکی پێشووی دانی هەمان کەرەستە بە هەمان وەرگر
class LastGiven {
  const LastGiven({
    required this.id,
    required this.at,
    required this.qty,
    required this.state,
    this.days = 0,
    this.by = '',
    this.note = '',
  });
  final int id;
  final DateTime at;
  final num qty;

  /// open (لای خۆیەتی) / returned / broken / lost / worn / other
  final String state;
  final int days;
  final String by, note;
  bool get open => state == 'open';

  String get stateLabel => switch (state) {
    'open' => 'هێشتا لای خۆیەتی',
    'returned' => 'گەڕاوەتەوە',
    _ => '${storeReasons[state] ?? state} • گۆڕدرایەوە',
  };

  String get ago => days <= 0 ? 'ئەمڕۆ' : (days == 1 ? 'دوێنێ' : '$days ڕۆژ لەمەوبەر');

  factory LastGiven.fromMap(Map m) => LastGiven(
    id: _n(m['id']).toInt(),
    at: _t(m['at']) ?? DateTime.now(),
    qty: _n(m['qty']),
    state: '${m['state'] ?? 'open'}',
    days: _n(m['days']).toInt(),
    by: '${m['by_name'] ?? ''}',
    note: '${m['note'] ?? ''}',
  );
}

class IssueResult {
  const IssueResult(this.status, {this.onHand, this.odometer, this.replaced = false});
  final String status;
  final num? onHand;
  final int? odometer;
  final bool replaced;
  bool get ok => status == 'ok';

  /// 📴 بێ ئینتەرنێت هەڵگیرا؛ دواتر دەنێردرێت
  bool get queued => status == 'queued';
}

/// 📦 بەرپرسی مەخزەن (ستافی ئیدارە، یان هەر کەسێک کە ئێستا بەرپرسە)
class StoreKeeper {
  const StoreKeeper({this.profileId, this.workerId, required this.name, this.title, this.on = false, this.staff = true});

  factory StoreKeeper.fromJson(Map<String, dynamic> m) => StoreKeeper(
    profileId: m['id'] as String?,
    workerId: (m['worker_id'] as num?)?.toInt(),
    name: '${m['name'] ?? ''}',
    title: m['title'] as String?,
    on: m['store_keeper'] == true,
    staff: m['staff'] != false,
  );

  /// null ← ئەکاونتی نییە (سەرەتا دەبێت دروست بکرێت)
  final String? profileId;
  final int? workerId;
  final String name;
  final String? title;
  final bool on;

  /// false ← کەسێکی دەرەوەی ئیدارە کە پێشتر بەرپرس کراوە (بۆ لابردن پیشان دەدرێت)
  final bool staff;

  bool get hasAccount => profileId != null;
}

class StoreService {
  StoreService._();

  static Future<bool> canUse() async {
    try {
      return await _db.rpc('is_store_keeper') == true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<StoreItem>> stock() async {
    final r = await _db.rpc('store_stock') as List;
    return [for (final m in r) StoreItem.fromMap(m as Map)];
  }

  static Future<List<StoreVehicle>> vehicles() async {
    final r = await _db.rpc('store_vehicles') as List;
    return [for (final m in r) StoreVehicle.fromMap(m as Map)];
  }

  /// گازی پێویستی مانگانە: {ئۆتۆمبێل: لیتر}، null/0 ← لابردن. → ژمارەی گۆڕاوەکان
  static Future<String> Function(Map<int, num?> quotas) setFuelQuotas = (quotas) async => '${await _db.rpc(
        'store_set_fuel_quotas',
        params: {
          'p_list': [
            for (final e in quotas.entries) {'id': e.key, 'qty': e.value},
          ],
        },
      )}';

  static Future<List<StoreMove>> history({int? item, int? worker, int? vehicle, int limit = 150}) async {
    final r = await _db.rpc(
      'store_history',
      params: {'p_item': item, 'p_worker': worker, 'p_vehicle': vehicle, 'p_limit': limit},
    ) as List;
    return [for (final m in r) StoreMove.fromMap(m as Map)];
  }

  /// هاتنی کەرەستە. [photo] وێنەی وەسڵەکەیە و تەنها یەک جار بار دەکرێت
  /// (هێڵەکانی تری هەمان وەسڵ تەنها [photoPath] دەنێرن).
  static Future<String> receive(int item, num qty,
      {num? cost,
      String note = '',
      String label = '',
      String? receipt,
      String? supplier,
      Uint8List? photo,
      String? photoPath}) {
    final params = {
      'p_item': item,
      'p_qty': qty,
      'p_cost': cost,
      'p_note': note,
      'p_receipt': (receipt ?? '').trim().isEmpty ? null : receipt!.trim(),
      'p_supplier': (supplier ?? '').trim().isEmpty ? null : supplier!.trim(),
      'p_photo': photoPath,
    };
    final key = Once.newKey();
    return Outbox.run(
      key: key,
      label: 'هاتنی کەرەستە${label.isEmpty ? '' : ': $label'} • $qty',
      call: {'rpc': 'store_receive', 'params': params},
      queued: 'queued',
      photo: photo,
      photoBucket: photo == null ? null : 'store',
      photoPath: photo == null ? null : photoPath,
      online: () async {
        if (photo != null && photoPath != null) {
          try {
            await _db.storage.from('store').uploadBinary(photoPath, photo,
                fileOptions: const FileOptions(contentType: 'image/jpeg'));
          } on StorageException catch (e) {
            // هەوڵدانەوە: وێنەکە پێشتر بار کراوە ← سەرکەوتووە
            if (e.statusCode != '409' && !e.message.toLowerCase().contains('exists')) rethrow;
          }
        }
        return '${await Once.send('store_receive', params, key: key, plain: () => _db.rpc('store_receive', params: params))}';
      },
    );
  }

  /// ڕێڕەوی وێنەی وەسڵ: ناسنامەی بەکارهێنەر + ژمارەیەکی هەڕەمەکیی پارێزراو؛
  /// کەس ناتوانێت وێنەی وەسڵی کەسێکی تر بگۆڕێت یان پێشبینیی بکات.
  static String receiptPath() {
    final uid = _db.auth.currentUser?.id ?? 'anon';
    final r = Random.secure();
    final rnd = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
    return 'receipts/$uid/${DateTime.now().millisecondsSinceEpoch}_$rnd.jpg';
  }

  /// لیستی هاتن (و دان) لە ماوەیەکدا، لەگەڵ ژمارەی وەسڵ و دابینکەر
  static Future<List<StoreReceipt>> receipts(DateTime from, DateTime to) async {
    final r = await _db.rpc('store_receipts', params: {'p_from': _d(from), 'p_to': _d(to)}) as List;
    return [for (final m in r) StoreReceipt.fromJson(Map<String, dynamic>.from(m as Map))];
  }

  static Future<String?> receiptUrl(String path) async {
    try {
      return await _db.storage.from('store').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  static String _d(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static Future<IssueResult> issue(int item, num qty, StoreTarget to,
      {String note = '', int? replace, String? reason, String label = '', bool scanned = true}) {
    final params = {
      'p_item': item,
      'p_qty': qty,
      'p_worker': to.vehicle ? null : to.id,
      'p_vehicle': to.vehicle ? to.id : null,
      'p_note': note,
      'p_replace': replace,
      'p_reason': replace == null ? null : reason,
      'p_scanned': scanned,
    };
    final key = Once.newKey();
    return Outbox.run(
      key: key,
      label: 'دانی کەرەستە${label.isEmpty ? '' : ': $label'} • $qty ← ${to.name}',
      call: {'rpc': 'store_issue', 'params': params},
      queued: const IssueResult('queued'),
      online: () async {
        final r = await Once.send('store_issue', params, key: key, plain: () => _db.rpc('store_issue', params: params)) as Map;
        return IssueResult(
          '${r['status']}',
          onHand: r['on_hand'] == null ? null : _n(r['on_hand']),
          odometer: r['odometer'] == null ? null : _n(r['odometer']).toInt(),
          replaced: r['replaced'] == true,
        );
      },
    );
  }

  /// دوایین جارەکانی دانی ئەم کەرەستەیە بەم کەسە/ئۆتۆمبێلە
  static Future<List<LastGiven>> lastGiven(int item, StoreTarget to) async {
    final r = await _db.rpc(
      'store_last_given',
      params: {'p_item': item, 'p_worker': to.vehicle ? null : to.id, 'p_vehicle': to.vehicle ? to.id : null},
    ) as List;
    return [for (final m in r) LastGiven.fromMap(m as Map)];
  }

  static Future<String> giveBack(int moveId) async => '${await _db.rpc('store_return', params: {'p_move': moveId})}';

  static Future<CountResult> adjust(int item, num actual, {String note = ''}) async {
    final r = await _db.rpc('store_adjust', params: {'p_item': item, 'p_actual': actual, 'p_note': note});
    if (r is! Map) return CountResult('$r');
    return CountResult('${r['status']}', expected: _n(r['expected']), diff: _n(r['diff']));
  }

  /// مێژووی ژماردنەکان
  static Future<List<StoreCount>> counts({int? item, int limit = 50}) async {
    final r = await _db.rpc('store_counts', params: {'p_item': item, 'p_limit': limit}) as List;
    return [for (final m in r) StoreCount.fromMap(m as Map)];
  }

  /// گازی نائاسایی (تەنها سەرپەرشتیار)
  static Future<List<FuelAlert>> fuelAlerts(DateTime from, DateTime to) async {
    String d(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    final r = await _db.rpc('fuel_anomalies', params: {'p_from': d(from), 'p_to': d(to)}) as List;
    return [for (final m in r) FuelAlert.fromMap(m as Map)];
  }

  static Future<String> saveItem({
    int? id,
    required String name,
    required String unit,
    required String kind,
    num min = 0,
    bool active = true,
    int? lifeDays,
  }) async => '${await _db.rpc('store_item_save', params: {
    'p_id': id,
    'p_name': name,
    'p_unit': unit,
    'p_kind': kind,
    'p_min': min,
    'p_active': active,
    'p_life': lifeDays,
  })}';

  static Future<String> setOdometer(int vehicle, int km) async =>
      '${await _db.rpc('set_vehicle_odometer', params: {'p_vehicle': vehicle, 'p_km': km})}';

  /// QR → وەرگر؛ یان پەیامی هەڵە (String)
  static Future<Object> lookup(String code) async {
    final r = await _db.rpc('store_lookup', params: {'p_code': code}) as Map;
    final st = '${r['status']}';
    if (st == 'ok') {
      final team = '${r['team'] ?? ''}';
      final title = '${r['title'] ?? ''}';
      return r['type'] == 'vehicle'
          ? StoreTarget.vehicle(_n(r['id']).toInt(), '${r['name']}',
              sub: [for (final k in ['plate', 'driver']) if ('${r[k] ?? ''}'.isNotEmpty) '${r[k]}'].join(' • '))
          : StoreTarget.worker(
              _n(r['id']).toInt(),
              '${r['name']}',
              sub: [if (title.isNotEmpty) title, if (team.isNotEmpty) team].join(' • '),
              job: '${r['job'] ?? ''}',
              forParty: '${r['for'] ?? ''}'.trim().isEmpty ? null : '${r['for']}'.trim(),
            );
    }
    return switch (st) {
      'inactive' => 'ئەم کەسە/ئۆتۆمبێلە ناچالاکە',
      'not_found' => 'لە سیستەمەکەدا نییە',
      'off' => 'QR ـی «بۆ لایەنی تر» لە کۆنترۆڵ ڕاگیراوە',
      'expired' => 'ئەم QR ـە بەسەرچووە؛ با سەرپەرشتیار QR ـێکی نوێ دروست بکات',
      'forbidden' => 'دەسەڵاتی مەخزەنت نییە',
      _ => 'ئەمە QR ـی باجی کرێکار یان ستیکەری ئۆتۆمبێل نییە',
    };
  }

  static Future<List<StoreTarget>> people(String q) async {
    final r = await _db.rpc('store_people', params: {'p_q': q}) as List;
    return [
      for (final m in r)
        StoreTarget.worker(
          _n((m as Map)['id']).toInt(),
          '${m['name']}',
          sub: [if ('${m['title'] ?? ''}'.isNotEmpty) '${m['title']}', '${m['team'] ?? ''}'].join(' • '),
          job: '${m['job'] ?? ''}',
        ),
    ];
  }

  static Future<List<StoreKeeper>> keepers() async {
    final r = await _db.rpc('store_keepers') as List;
    return [for (final m in r) StoreKeeper.fromJson(Map<String, dynamic>.from(m as Map))];
  }

  static Future<String> setKeeper(String profile, bool on) async =>
      '${await _db.rpc('set_store_keeper', params: {'p_profile': profile, 'p_on': on})}';

  static String message(String s) => switch (s) {
    'ok' => 'تۆمار کرا',
    'forbidden' => 'دەسەڵاتت نییە',
    'invalid' => 'ژمارەکە دروست نییە',
    'not_found' => 'نەدۆزرایەوە یان ناچالاکە',
    'short' => 'ئەوەندە لە مەخزەن نییە',
    'whole' => 'بۆ کرێکار ژمارەی تەواو بنووسە (1 تا 100)',
    'vehicle_only' => 'گاز تەنها بە سکانی QR ـی ئۆتۆمبێل دەدرێت، کە لای شۆفێرەکەیەتی',
    'duplicate' => 'پێشتر تۆمار کراوە',
    'same' => 'هیچ جیاوازییەک نییە',
    'closed' => 'کۆنەکە پێشتر گۆڕدراوە یان گەڕاوەتەوە',
    _ => 'کارەکە نەکرا. کەمێکی تر دووبارە هەوڵ بدە.',
  };
}

/// 🏷 ستیکەری QR بۆ ئۆتۆمبێلەکان (٨ لە هەر پەڕەیەکی A4)
class VehicleStickerPdf {
  VehicleStickerPdf._();

  static Future<Uint8List> build(List<StoreVehicle> list) async {
    final theme = await kurdishPdfTheme();
    final logo = await pdfLogo(PdfLogo.mark);
    final doc = pw.Document(theme: theme, title: 'ستیکەری ئۆتۆمبێل');
    const green = PdfColor.fromInt(0xFF14563C);
    const w = 90 * PdfPageFormat.mm, h = 62 * PdfPageFormat.mm;

    pw.Widget sticker(StoreVehicle v) => pw.Container(
      width: w,
      height: h,
      padding: const pw.EdgeInsets.all(8),
      decoration: pw.BoxDecoration(
        borderRadius: pw.BorderRadius.circular(8),
        border: pw.Border.all(color: PdfColors.grey500, width: .6, style: pw.BorderStyle.dashed),
      ),
      child: pw.Row(
        children: [
          pw.BarcodeWidget(
            barcode: pw.Barcode.qrCode(errorCorrectLevel: pw.BarcodeQRCorrectionLevel.high),
            data: v.qr,
            width: 44 * PdfPageFormat.mm,
            height: 44 * PdfPageFormat.mm,
            drawText: false,
          ),
          pw.SizedBox(width: 8),
          pw.Expanded(
            child: pw.Column(
              mainAxisAlignment: pw.MainAxisAlignment.center,
              children: [
                if (logo != null) pw.Image(logo, width: 28, height: 28),
                pw.SizedBox(height: 4),
                pw.Text(
                  v.name,
                  textAlign: pw.TextAlign.center,
                  style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold, color: green),
                ),
                if ((v.plate ?? '').isNotEmpty) pw.Text(v.plate!, style: const pw.TextStyle(fontSize: 11)),
                pw.SizedBox(height: 6),
                pw.Text('ژینگەپارێزی کەلار', style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700)),
                pw.Text(
                  'KV-${v.id.toString().padLeft(4, '0')}',
                  style: pw.TextStyle(fontSize: 8, fontWeight: pw.FontWeight.bold, color: green),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    for (var p = 0; p < list.length; p += 8) {
      final page = list.sublist(p, (p + 8).clamp(0, list.length));
      doc.addPage(
        pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(10 * PdfPageFormat.mm),
          textDirection: pw.TextDirection.rtl,
          build: (_) => pw.Wrap(
            spacing: 6 * PdfPageFormat.mm,
            runSpacing: 6 * PdfPageFormat.mm,
            children: [for (final v in page) sticker(v)],
          ),
        ),
      );
    }
    return doc.save();
  }
}


/// یەک هێڵی هاتن بۆ مەخزەن (لە ڕاپۆرتی وەسڵەکان)
class StoreReceipt {
  const StoreReceipt({
    required this.id,
    required this.item,
    required this.unit,
    required this.qty,
    this.itemId,
    this.at,
    this.cost,
    this.receiptNo,
    this.supplier,
    this.photo,
    this.note = '',
    this.by,
  });

  factory StoreReceipt.fromJson(Map<String, dynamic> m) => StoreReceipt(
        id: (m['id'] as num).toInt(),
        itemId: (m['item_id'] as num?)?.toInt(),
        item: '${m['item'] ?? ''}',
        unit: '${m['unit'] ?? ''}',
        qty: m['qty'] is num ? m['qty'] as num : num.tryParse('${m['qty']}') ?? 0,
        at: DateTime.tryParse('${m['at']}')?.toLocal(),
        cost: m['cost'] is num ? m['cost'] as num : num.tryParse('${m['cost'] ?? ''}'),
        receiptNo: m['receipt_no'] as String?,
        supplier: m['supplier'] as String?,
        photo: m['photo'] as String?,
        note: '${m['note'] ?? ''}',
        by: m['by_name'] as String?,
      );

  final int id;
  final int? itemId;
  final String item, unit, note;
  final num qty;
  final num? cost;
  final DateTime? at;
  final String? receiptNo, supplier, photo, by;

  /// کلیلی کۆکردنەوەی هێڵەکانی یەک وەسڵ
  String get group => receiptNo?.isNotEmpty == true
      ? 'n:$receiptNo|${supplier ?? ''}'
      : photo?.isNotEmpty == true
          ? 'p:$photo'
          : 'm:$id';
}
