// lib/services/workshop_service.dart
//
// 🔧 وەرشە: چاککردنەوەی ئۆتۆمبێلەکان — پارچە، ژمارەی وەسڵ، نرخ، وێنەی وەسڵ، کیلۆمەتر.
// تەنها سەرپەرشتیار و ئەو چاودێرانەی سەرپەرشتیار کردوونی بە «بەرپرسی وەرشە».
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'digits.dart';
import 'once.dart';
import 'outbox.dart';

SupabaseClient get _db => Supabase.instance.client;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
int? _i(Object? v) => v == null ? null : _n(v).toInt();
String _s(Object? v) => v == null ? '' : '$v';

/// جۆرەکانی کار: (ناو، ئایکۆن-کۆد)
const repairKinds = <String, String>{
  'repair': 'چاککردنەوە',
  'oil': 'گۆڕینی زەیت',
  'service': 'سێرڤیس',
  'tires': 'تایە',
  'battery': 'پاتری',
  'electric': 'کارەبا',
  'body': 'بۆدی و بۆیە',
  'other': 'تر',
};

/// ستیکەری ئۆتۆمبێل: KV:5 یان KV-0005
int? vehicleIdFromQr(String raw) {
  final m = RegExp(r'^\s*KV[:\-]0*(\d{1,12})\s*$', caseSensitive: false).firstMatch(latinDigits(raw));
  return m == null ? null : int.tryParse(m.group(1)!);
}

class WorkshopVehicle {
  const WorkshopVehicle({
    required this.id,
    required this.name,
    this.plate,
    this.kind = 'compactor',
    this.active = true,
    this.driver,
    this.odometer,
    this.openCount = 0,
    this.countYear = 0,
    this.costMonth = 0,
    this.costYear = 0,
    this.lastDate,
    this.lastTitle,
    this.oilNextKm,
    this.fuelMonth = 0,
    this.fuelCostMonth = 0,
    this.kmMonth = 0,
    this.shopSince,
    this.shopNote = '',
    this.downMonth = 0,
  });

  final num fuelMonth, fuelCostMonth, kmMonth;

  /// لە وەرشەدایە لەم کاتەوە (null = لە کاردایە)
  final DateTime? shopSince;
  final String shopNote;

  /// ڕۆژانی وەستان لەم مانگەدا
  final int downMonth;
  bool get inShop => shopSince != null;

  /// چەند ڕۆژە لە وەرشەدایە (ڕۆژی یەکەم = ١)
  int get shopDays => shopSince == null ? 0 : DateTime.now().difference(shopSince!).inDays + 1;

  /// چاککردنەوە + گاز لەم مانگەدا
  num get totalMonth => costMonth + fuelCostMonth;

  /// دینار بۆ هەر کیلۆمەترێک (null ئەگەر کیلۆمەتر کەم بێت)
  num? get perKm => kmMonth >= 20 ? (totalMonth / kmMonth).round() : null;

  final int id;
  final String name, kind;
  final String? plate, driver, lastTitle;
  final bool active;
  final int? odometer, oilNextKm;
  final int openCount, countYear;
  final num costMonth, costYear;
  final DateTime? lastDate;

  String get label => plate == null || plate!.isEmpty ? name : '$name ($plate)';

  /// کیلۆمەتری ماوە بۆ گۆڕینی زەیت (نێگەتیڤ = تێپەڕیوە)
  int? get oilLeft => oilNextKm == null || odometer == null ? null : oilNextKm! - odometer!;

  factory WorkshopVehicle.fromMap(Map m) => WorkshopVehicle(
    id: _n(m['id']).toInt(),
    name: _s(m['name']),
    plate: m['plate'] as String?,
    kind: _s(m['kind']),
    active: m['active'] != false,
    driver: m['driver'] as String?,
    odometer: _i(m['odometer']),
    openCount: _n(m['open_count']).toInt(),
    countYear: _n(m['count_year']).toInt(),
    costMonth: _n(m['cost_month']),
    costYear: _n(m['cost_year']),
    lastDate: m['last_date'] == null ? null : DateTime.tryParse('${m['last_date']}'),
    lastTitle: m['last_title'] as String?,
    oilNextKm: _i(m['oil_next_km']),
    fuelMonth: _n(m['fuel_month']),
    fuelCostMonth: _n(m['fuel_cost_month']),
    kmMonth: _n(m['km_month']),
    shopSince: m['shop_since'] == null ? null : DateTime.tryParse('${m['shop_since']}')?.toLocal(),
    shopNote: '${m['shop_note'] ?? ''}',
    downMonth: _n(m['down_month']).toInt(),
  );
}

/// چاککردنەوەیەک کە هەمان کاری پێشووی لە ماوەی ٣٠ ڕۆژدا دووبارە کردووەتەوە
class RepeatRepair {
  const RepeatRepair({
    required this.repairId,
    required this.vehicleId,
    required this.vehicle,
    required this.kind,
    required this.title,
    required this.date,
    required this.prevTitle,
    required this.prevDate,
    required this.gap,
  });
  final int repairId, vehicleId, gap;
  final String vehicle, kind, title, prevTitle;
  final DateTime date, prevDate;

  factory RepeatRepair.fromMap(Map m) => RepeatRepair(
    repairId: _n(m['repair_id']).toInt(),
    vehicleId: _n(m['vehicle_id']).toInt(),
    vehicle: _s(m['vehicle']),
    kind: _s(m['kind']),
    title: _s(m['title']),
    date: DateTime.tryParse('${m['work_date']}') ?? DateTime.now(),
    prevTitle: _s(m['prev_title']),
    prevDate: DateTime.tryParse('${m['prev_date']}') ?? DateTime.now(),
    gap: _n(m['gap']).toInt(),
  );
}

class RepairPart {
  const RepairPart(this.name, this.qty, this.price, {this.itemId, this.fromStore = false});
  final String name;
  final num qty, price;

  /// کەرەستەی مەخزەن (لە مەخزەن کەم دەبێتەوە)
  final int? itemId;
  final bool fromStore;

  num get total => (qty * price).round();
  Map<String, Object> toJson() => {'name': name.trim(), 'qty': qty, 'price': price, 'item': ?itemId};
}

/// کەرەستەیەکی مەخزەن بۆ پارچەی وەرشە
class WsStoreItem {
  const WsStoreItem(this.id, this.name, this.unit, this.onHand, {this.avgPrice, this.fuel = false});
  final int id;
  final String name, unit;
  final num onHand;
  final num? avgPrice;
  final bool fuel;
}

class Repair {
  const Repair({
    required this.id,
    required this.vehicleId,
    required this.vehicle,
    required this.date,
    required this.open,
    required this.kind,
    this.problem = '',
    this.work = '',
    this.shop = '',
    this.receiptNo = '',
    this.labor = 0,
    this.partsCost = 0,
    this.cost = 0,
    this.odometer,
    this.nextKm,
    this.photo,
    this.reportedBy = '',
    this.doneBy = '',
    this.parts = const [],
    this.mine = false,
    this.scanned,
    this.confirm,
    this.confirmNote,
  });

  final int id, vehicleId;
  final String vehicle, kind, problem, work, shop, receiptNo, reportedBy, doneBy;
  final DateTime date;
  final bool open, mine;

  /// ستیکەری ئۆتۆمبێل سکان کرا؟ false = لە لیستەوە (بێ سکان)
  final bool? scanned;

  /// پشتڕاستکردنەوەی شۆفێر: pending · yes · no · auto
  final String? confirm;
  final String? confirmNote;
  final num labor, partsCost, cost;
  final int? odometer, nextKm;
  final String? photo;
  final List<RepairPart> parts;

  String get title => work.isNotEmpty ? work : problem;
  String get kindName => repairKinds[kind] ?? kind;

  /// کێشەی ڕاپۆرتکراو کە جیاوازە لە ئەوەی کرا
  String? get reported => problem.isNotEmpty && work.isNotEmpty && problem != work ? problem : null;

  factory Repair.fromMap(Map m) => Repair(
    id: _n(m['id']).toInt(),
    vehicleId: _n(m['vehicle_id']).toInt(),
    vehicle: _s(m['vehicle']),
    date: DateTime.parse('${m['work_date']}'),
    open: m['status'] == 'open',
    kind: _s(m['kind']).isEmpty ? 'repair' : _s(m['kind']),
    problem: _s(m['problem']),
    work: _s(m['work']),
    shop: _s(m['shop']),
    receiptNo: _s(m['receipt_no']),
    labor: _n(m['labor']),
    partsCost: _n(m['parts_cost']),
    cost: _n(m['cost']),
    odometer: _i(m['odometer']),
    nextKm: _i(m['next_km']),
    photo: m['photo'] as String?,
    reportedBy: _s(m['reported_by']),
    doneBy: _s(m['done_by']),
    mine: m['mine'] == true,
    scanned: m['scanned'] as bool?,
    confirm: m['confirm'] as String?,
    confirmNote: m['confirm_note'] as String?,
    parts: [
      for (final p in (m['parts'] as List? ?? const []))
        RepairPart(_s((p as Map)['name']), _n(p['qty']), _n(p['price']), fromStore: p['store'] == true),
    ],
  );
}

class VehicleCost {
  const VehicleCost(
    this.vehicleId,
    this.vehicle,
    this.repairs,
    this.parts,
    this.labor,
    this.total, {
    this.fuelLiters = 0,
    this.fuelCost = 0,
    this.km = 0,
    this.downDays = 0,
    this.repeats = 0,
  });
  final int vehicleId, repairs, downDays, repeats;
  final String vehicle;
  final num parts, labor, total, fuelLiters, fuelCost, km;

  num get all => total + fuelCost;
  num? get perKm => km >= 20 ? (all / km).round() : null;
}

/// ئاماری مانگێکی ئۆتۆمبێلێک
class VehicleMonth {
  const VehicleMonth(
    this.month, {
    this.repairs = 0,
    this.parts = 0,
    this.labor = 0,
    this.total = 0,
    this.kinds = const {},
    this.fuelLiters = 0,
    this.fuelCost = 0,
    this.km = 0,
    this.downDays = 0,
  });
  final int month, repairs, downDays;
  final num parts, labor, total, fuelLiters, fuelCost, km;

  /// تێچووی چاککردنەوە بەپێی جۆر
  final Map<String, num> kinds;

  num get all => total + fuelCost;

  /// لیتر بۆ ١٠٠ کم (تەنها کاتێک کیلۆمەتری بەس تۆمار کرابێت)
  num? get per100 => km >= 20 && fuelLiters > 0 ? fuelLiters / km * 100 : null;

  /// دینار بۆ هەر کیلۆمەترێک
  num? get perKm => km >= 20 ? all / km : null;

  bool get empty => repairs == 0 && fuelLiters == 0 && km == 0 && downDays == 0;

  /// کۆکردنەوەی چەند مانگێک (بۆ ساڵ)
  static VehicleMonth sum(Iterable<VehicleMonth> ms, {int month = 0}) {
    final k = <String, num>{};
    var r = 0, d = 0;
    num p = 0, l = 0, t = 0, fl = 0, fc = 0, km = 0;
    for (final m in ms) {
      r += m.repairs;
      d += m.downDays;
      p += m.parts;
      l += m.labor;
      t += m.total;
      fl += m.fuelLiters;
      fc += m.fuelCost;
      km += m.km;
      m.kinds.forEach((a, b) => k[a] = (k[a] ?? 0) + b);
    }
    return VehicleMonth(month,
        repairs: r, parts: p, labor: l, total: t, kinds: k, fuelLiters: fl, fuelCost: fc, km: km, downDays: d);
  }

  factory VehicleMonth.fromMap(Map m) => VehicleMonth(
        _n(m['month']).toInt(),
        repairs: _n(m['repairs']).toInt(),
        parts: _n(m['parts']),
        labor: _n(m['labor']),
        total: _n(m['total']),
        kinds: {
          for (final e in ((m['kinds'] as Map?) ?? const {}).entries)
            if (_n(e.value) > 0) '${e.key}': _n(e.value),
        },
        fuelLiters: _n(m['fuel_liters']),
        fuelCost: _n(m['fuel_cost']),
        km: _n(m['km']),
        downDays: _n(m['down_days']).toInt(),
      );
}

class SaveResult {
  const SaveResult(this.status, {this.cost, this.odometer, this.item, this.onHand});
  final String status;
  final num? cost, onHand;
  final int? odometer;

  /// بۆ «short»: کام کەرەستە بەس نییە
  final String? item;
  bool get ok => status == 'ok';

  /// 📴 بێ ئینتەرنێت هەڵگیرا؛ دواتر دەنێردرێت
  bool get queued => status == 'queued';
}

/// 👷 کەسێک کە دەتوانرێت بکرێت بە بەرپرسی وەرشە (ستافی ئیدارە، یان کەسێکی تر کە ئێستا بەرپرسە)
class WorkshopStaff {
  const WorkshopStaff({this.profileId, this.workerId, required this.name, this.title = '', this.on = false, this.staff = true});

  factory WorkshopStaff.fromMap(Map m) => WorkshopStaff(
    profileId: m['id'] == null ? null : '${m['id']}',
    workerId: m['worker_id'] == null ? null : _n(m['worker_id']).toInt(),
    name: _s(m['name']),
    title: _s(m['title']),
    on: m['workshop'] == true,
    staff: m['staff'] != false,
  );

  /// null ← ئەکاونتی ئەپی نییە
  final String? profileId;
  final int? workerId;
  final String name, title;
  final bool on;

  /// false ← کەسێکی دەرەوەی ئیدارە کە پێشتر بەرپرس کراوە
  final bool staff;

  bool get hasAccount => profileId != null;
}

class WorkshopService {
  WorkshopService._();

  static Future<bool> canUse() async {
    try {
      return await _db.rpc('is_workshop') == true;
    } catch (_) {
      return false;
    }
  }

  static Future<List<WorkshopVehicle>> vehicles() async {
    final r = await _db.rpc('workshop_vehicles') as List;
    return [for (final m in r) WorkshopVehicle.fromMap(m as Map)];
  }

  static Future<List<Repair>> history({int? vehicle, int limit = 200}) async {
    final r = await _db.rpc('workshop_history', params: {'p_vehicle': vehicle, 'p_limit': limit}) as List;
    // داواکارییە ڕەتکراوەکان لە سندوقی داواکاری دەمێننەوە، نەک لە مێژووی چاککردنەوە
    return [for (final m in r) if ((m as Map)['status'] != 'rejected') Repair.fromMap(m)];
  }

  /// ١٢ مانگی ساڵێک بۆ ئۆتۆمبێلێک
  static Future<List<VehicleMonth>> stats(int vehicle, int year) async {
    final r = await _db.rpc('vehicle_stats', params: {'p_vehicle': vehicle, 'p_year': year}) as List;
    final byM = {for (final m in r) _n((m as Map)['month']).toInt(): VehicleMonth.fromMap(m)};
    return [for (var i = 1; i <= 12; i++) byM[i] ?? VehicleMonth(i)];
  }

  static Future<List<VehicleCost>> summary(DateTime from, DateTime to) async {
    String d(DateTime x) => '${x.year}-${x.month.toString().padLeft(2, '0')}-${x.day.toString().padLeft(2, '0')}';
    final r = await _db.rpc('workshop_summary', params: {'p_from': d(from), 'p_to': d(to)}) as List;
    return [
      for (final m in r)
        VehicleCost(
          _n((m as Map)['vehicle_id']).toInt(),
          _s(m['vehicle']),
          _n(m['repairs']).toInt(),
          _n(m['parts']),
          _n(m['labor']),
          _n(m['total']),
          fuelLiters: _n(m['fuel_liters']),
          fuelCost: _n(m['fuel_cost']),
          km: _n(m['km']),
          downDays: _n(m['down_days']).toInt(),
          repeats: _n(m['repeats']).toInt(),
        ),
    ];
  }

  /// چاککردنەوە دووبارەکانی ٩٠ ڕۆژی ڕابردوو
  static Future<List<RepeatRepair>> repeats({int days = 90}) async {
    final r = await _db.rpc('workshop_repeats', params: {'p_days': days}) as List;
    return [for (final m in r) RepeatRepair.fromMap(m as Map)];
  }

  /// ئۆتۆمبێل دەچێتە وەرشە (in = true) یان دەگەڕێتەوە سەر کار
  static Future<String> setInShop(int vehicle, bool inShop, {String note = ''}) async =>
      '${await _db.rpc('vehicle_shop', params: {'p_vehicle': vehicle, 'p_in': inShop, 'p_note': note})}';

  /// کەرەستەکانی مەخزەن (بڕی ماوە و نرخی ناوەندی)
  static Future<List<WsStoreItem>> storeItems() async {
    try {
      final r = await _db.rpc('workshop_store_items') as List;
      return [
        for (final m in r)
          WsStoreItem(
            _n((m as Map)['id']).toInt(),
            _s(m['name']),
            _s(m['unit']),
            _n(m['on_hand']),
            avgPrice: m['avg_price'] == null ? null : _n(m['avg_price']),
            fuel: m['kind'] == 'fuel',
          ),
      ];
    } catch (_) {
      return const [];
    }
  }

  /// ناوی پارچە بەکارهاتووەکان ← دوایین نرخ
  static Future<Map<String, num>> partNames() async {
    try {
      final r = await _db.rpc('workshop_part_names') as List;
      return {for (final m in r) _s((m as Map)['name']): _n(m['last_price'])};
    } catch (_) {
      return const {};
    }
  }

  /// وێنەی وەسڵ ← ڕێڕەو لە storage
  static Future<String> uploadPhoto(int vehicle, Uint8List bytes) async {
    final path = '$vehicle/${DateTime.now().millisecondsSinceEpoch}_${bytes.length}.jpg';
    await _db.storage
        .from('workshop')
        .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  static Future<String?> photoUrl(String path) async {
    try {
      return await _db.storage.from('workshop').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  static Future<SaveResult> save({
    required int vehicle,
    required String kind,
    required String work,
    List<RepairPart> parts = const [],
    num labor = 0,
    String shop = '',
    String receipt = '',
    String? photo,
    Uint8List? photoBytes,
    int? odometer,
    int? nextKm,
    DateTime? date,
    int? repair,
    String label = '',
    bool scanned = false,
  }) async {
    // 📷 وێنەی وەسڵ: ڕێڕەوەکە پێشتر دیاری دەکرێت تا بێ ئینتەرنێتیش هەڵبگیرێت
    final photoPath = photoBytes == null ? photo : '$vehicle/${DateTime.now().millisecondsSinceEpoch}_${photoBytes.length}.jpg';
    final params = {
        'p_vehicle': vehicle,
        'p_kind': kind,
        'p_work': work.trim(),
        'p_parts': [for (final p in parts) p.toJson()],
        'p_labor': labor,
        'p_shop': shop.trim(),
        'p_receipt': receipt.trim(),
        'p_photo': photoPath,
        'p_odometer': odometer,
        'p_next_km': nextKm,
        'p_date': date == null
            ? null
            : '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
        'p_repair': repair,
        'p_scanned': scanned,
      };
    final key = Once.newKey();
    return Outbox.run(
      key: key,
      label: 'چاککردنەوە${label.isEmpty ? '' : ': $label'} • ${work.trim()}',
      call: {'rpc': 'workshop_save', 'params': params},
      photo: photoBytes,
      photoBucket: 'workshop',
      photoPath: photoPath,
      queued: const SaveResult('queued'),
      online: () async {
        if (photoBytes != null) {
          await _db.storage
              .from('workshop')
              .uploadBinary(photoPath!, photoBytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
        }
        final r =
            await Once.send('workshop_save', params, key: key, plain: () => _db.rpc('workshop_save', params: params)) as Map;
        return SaveResult(
          '${r['status']}',
          cost: r['cost'] == null ? null : _n(r['cost']),
          odometer: _i(r['odometer']),
          item: r['item'] as String?,
          onHand: r['on_hand'] == null ? null : _n(r['on_hand']),
        );
      },
    );
  }

  static Future<String> delete(int id) async => '${await _db.rpc('workshop_delete', params: {'p_id': id})}';

  /// بەرپرسی وەرشە دەبێت لە ستافی ئیدارە هەڵبژێردرێت (هەروەک بەرپرسی مەخزەن)
  static Future<List<WorkshopStaff>> staff() async {
    final r = await _db.rpc('workshop_staff') as List;
    return [for (final m in r) WorkshopStaff.fromMap(m as Map)];
  }

  static Future<String> setStaff(String profile, bool on) async =>
      '${await _db.rpc('set_workshop', params: {'p_profile': profile, 'p_on': on})}';

  static String message(String s) => switch (s) {
    'ok' => 'تۆمار کرا',
    'forbidden' => 'دەسەڵاتی وەرشەت نییە',
    'invalid' => 'زانیارییەکان دروست نین',
    'not_found' => 'نەدۆزرایەوە',
    'short' => 'ئەوەندە لە مەخزەن نییە',
    _ => 'کارەکە نەکرا. کەمێکی تر دووبارە هەوڵ بدە.',
  };
}
