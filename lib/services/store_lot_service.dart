// lib/services/store_lot_service.dart
//
// 📦 دانی کەرەستە بە کۆمەڵ لە ڕێگەی چاودێرەوە:
//   • مەخزەندار بۆ نموونە ٤٠ هێلەک دەداتە چاودێرێک (لۆت) ← لەسەر چاودێرەکە تۆمار دەکرێت
//   • چاودێر QR ـی کرێکار یەکە یەکە سکان دەکات ← دەچێتە سەر ئەکاونتی کرێکار و لە لای چاودێر کەم دەبێتەوە
//   • مەخزەندار لۆتەکە دادەخات ← ماوەکە دەگەڕێتەوە ناو مەخزەن
import 'package:supabase_flutter/supabase_flutter.dart';

import 'once.dart';
import 'outbox.dart';

SupabaseClient get _db => Supabase.instance.client;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// هۆکاری گۆڕینەوەی کۆنەکە (هەمان هۆکارەکانی مەخزەن)
const lotReasons = <(String, String)>[('broken', 'شکاوە'), ('lost', 'ون بووە'), ('worn', 'بەکەڵک نەماوە'), ('other', 'هۆکاری تر')];

String lotReasonLabel(String? r) => {for (final (k, v) in lotReasons) k: v}[r] ?? '';

class StoreLot {
  const StoreLot({
    required this.id,
    required this.itemId,
    required this.item,
    this.unit = 'دانە',
    required this.holder,
    required this.holderName,
    required this.qty,
    this.given = 0,
    this.remaining = 0,
    this.note = '',
    this.byName,
    this.at,
    this.closedAt,
    this.closedBy,
    this.returned,
    this.mine = false,
    int? taken,
    this.back = 0,
  }) : taken = taken ?? qty;

  factory StoreLot.fromJson(Map<String, dynamic> m) => StoreLot(
        id: _n(m['id']).toInt(),
        itemId: _n(m['item_id']).toInt(),
        item: '${m['item'] ?? ''}',
        unit: '${m['unit'] ?? 'دانە'}',
        holder: _n(m['holder']).toInt(),
        holderName: '${m['holder_name'] ?? ''}',
        qty: _n(m['qty']).toInt(),
        given: _n(m['given']).toInt(),
        remaining: _n(m['remaining']).toInt(),
        note: '${m['note'] ?? ''}',
        byName: m['by_name'] as String?,
        at: _t(m['at']),
        closedAt: _t(m['closed_at']),
        closedBy: m['closed_by'] as String?,
        returned: m['returned'] == null ? null : _n(m['returned']).toInt(),
        mine: m['mine'] == true,
        taken: m['taken'] == null ? null : _n(m['taken']).toInt(),
        back: m['back'] == null ? 0 : _n(m['back']).toInt(),
      );

  final int id, itemId, holder, qty, given, remaining;
  final String item, unit, holderName, note;
  final String? byName, closedBy;
  final DateTime? at, closedAt;
  final int? returned;
  final bool mine;

  /// ئەوەی لە سەرەتاوە درا بە چاودێر، و ئەوەی بەشبەش گەڕاوەتەوە مەخزەن
  final int taken, back;

  bool get open => closedAt == null;

  /// هەموو ئەوەی گەڕاوەتەوە مەخزەن (بەشبەش + کاتی داخستن)
  int get backTotal => open ? back : (returned ?? back);
  double get progress => qty == 0 ? 0 : given / qty;
}

/// گەڕانەوەیەک لە چاودێرەوە بۆ مەخزەن
class LotReturn {
  const LotReturn({required this.id, required this.qty, this.note = '', this.by, this.at});

  factory LotReturn.fromJson(Map<String, dynamic> m) => LotReturn(
        id: _n(m['id']).toInt(),
        qty: _n(m['qty']).toInt(),
        note: '${m['note'] ?? ''}',
        by: m['by_name'] as String?,
        at: _t(m['at']),
      );

  final int id, qty;
  final String note;
  final String? by;
  final DateTime? at;
}

class LotGiven {
  const LotGiven({required this.moveId, required this.workerId, required this.worker, this.title, this.at, this.replaced});

  factory LotGiven.fromJson(Map<String, dynamic> m) => LotGiven(
        moveId: _n(m['move_id']).toInt(),
        workerId: _n(m['worker_id']).toInt(),
        worker: '${m['worker'] ?? ''}',
        title: m['title'] as String?,
        at: _t(m['at']),
        replaced: m['replaced'] as String?,
      );

  final int moveId, workerId;
  final String worker;
  final String? title, replaced;
  final DateTime? at;

  /// تەنها هەمان ڕۆژ دەتوانرێت هەڵبوەشێنرێتەوە
  bool undoable(DateTime now) => at != null && at!.year == now.year && at!.month == now.month && at!.day == now.day;
}

class LotHolder {
  const LotHolder({required this.id, required this.name, this.title, this.team, this.hasAccount = true, this.openLots = 0});

  factory LotHolder.fromJson(Map<String, dynamic> m) => LotHolder(
        id: _n(m['id']).toInt(),
        name: '${m['name'] ?? ''}',
        title: m['title'] as String?,
        team: m['team'] as String?,
        hasAccount: m['has_account'] != false,
        openLots: _n(m['open_lots']).toInt(),
      );

  final int id;
  final String name;
  final String? title, team;
  final bool hasAccount;
  final int openLots;
}

/// ئەنجامی ناسینەوەی کرێکار پێش دان
class LotCheck {
  const LotCheck({required this.status, this.id, this.name, this.title, this.hasOpen = false, this.thisLot = false, this.lastDays});

  factory LotCheck.fromJson(Map<String, dynamic> m) => LotCheck(
        status: '${m['status'] ?? 'error'}',
        id: m['id'] == null ? null : _n(m['id']).toInt(),
        name: m['name'] as String?,
        title: m['title'] as String?,
        hasOpen: m['has_open'] == true,
        thisLot: m['this_lot'] == true,
        lastDays: m['last_days'] == null ? null : _n(m['last_days']).toInt(),
      );

  final String status;
  final int? id;
  final String? name, title;

  /// پێشتر هەمان کەرەستەی هەیە (هێشتا نەگەڕاوەتەوە/نەشکاوە)
  final bool hasOpen;

  /// لە هەمان لۆتەوە وەریگرتووە ← بە ئەگەری زۆر دوو جار سکان کراوە
  final bool thisLot;
  final int? lastDays;

  bool get ok => status == 'ok';
}

String lotMessage(String s) => switch (s) {
      'ok' => 'تۆمار کرا',
      'forbidden' => 'دەسەڵاتت نییە',
      'not_found' => 'نەدۆزرایەوە',
      'inactive' => 'ئەم کرێکارە لابراوە',
      'unknown' => 'ئەمە QR ـی باجی کرێکار نییە',
      'closed' => 'ئەم بەشە داخراوە',
      'empty' => 'هیچی لا نەماوە',
      'short' => 'ئەوەندە لە مەخزەن نییە',
      'invalid' => 'ژمارە یان زانیاری دروست نییە',
      'has_open' => 'پێشتر هەیەتی؛ هۆکاری گۆڕینەوە هەڵبژێرە',
      'too_late' => 'تەنها هەمان ڕۆژ هەڵدەوەشێتەوە',
      'used' => 'ناتوانرێت: دواتر گۆڕدراوەتەوە',
      'too_many' => 'ئەوەندە لای چاودێر نییە',
      _ => 'کارەکە نەکرا. کەمێکی تر دووبارە هەوڵ بدە.',
    };

/// API — بۆ تاقیکردنەوە دەگۆڕدرێت
class LotApi {
  LotApi._();

  static Future<List<StoreLot>> Function({int days}) list = ({int days = 60}) async {
    final r = await _db.rpc('store_lots_list', params: {'p_days': days}) as List;
    return [for (final m in r) StoreLot.fromJson(Map<String, dynamic>.from(m as Map))];
  };

  static Future<List<LotHolder>> Function() holders = () async {
    final r = await _db.rpc('store_lot_holders') as List;
    return [for (final m in r) LotHolder.fromJson(Map<String, dynamic>.from(m as Map))];
  };

  static Future<Map<String, dynamic>> Function(int item, int holder, int qty, String note) create =
      (item, holder, qty, note) =>
          _once('store_lot_create', {'p_item': item, 'p_holder': holder, 'p_qty': qty, 'p_note': note});

  static Future<List<LotGiven>> Function(int lot) given = (lot) async {
    final r = await _db.rpc('store_lot_given', params: {'p_lot': lot}) as List;
    return [for (final m in r) LotGiven.fromJson(Map<String, dynamic>.from(m as Map))];
  };

  static Future<LotCheck> Function(int lot, String code) check = (lot, code) async =>
      LotCheck.fromJson(Map<String, dynamic>.from(
          await _db.rpc('store_lot_check', params: {'p_lot': lot, 'p_code': code}) as Map));

  static Future<Map<String, dynamic>> Function(int lot, int worker, String? reason) give =
      (lot, worker, reason) => _once('store_lot_give', {'p_lot': lot, 'p_worker': worker, 'p_reason': reason});

  /// بێ ئینتەرنێت: دانەکە هەڵدەگیرێت و کاتێک ئینتەرنێت گەڕایەوە دەنێردرێت
  static Future<void> Function(int lot, int worker, String label) queueGive = (lot, worker, label) async {
    final params = {'p_lot': lot, 'p_worker': worker, 'p_reason': null};
    // هەمان کلیلی هەوڵەکەی [give]: ئەگەر ئەوە گەیشتبێت، دووەم دانە نادرێت
    await Outbox.add(
      label: label,
      key: Once.keyFor('store_lot_give', params),
      call: {'rpc': 'store_lot_give', 'params': params},
    );
    Once.answered('store_lot_give', params);
  };

  static Future<Map<String, dynamic>> _once(String fn, Map<String, dynamic> params) async =>
      Map<String, dynamic>.from(await Once.send(fn, params, plain: () => _db.rpc(fn, params: params)) as Map);

  static Future<String> Function(int move) undo =
      (move) async => '${await _db.rpc('store_lot_undo', params: {'p_move': move})}';

  /// گەڕاندنەوەی بەشێک لە لای چاودێرەوە بۆ مەخزەن
  static Future<Map<String, dynamic>> Function(int lot, int qty, String note) giveBack =
      (lot, qty, note) => _once('store_lot_return', {'p_lot': lot, 'p_qty': qty, 'p_note': note});

  static Future<List<LotReturn>> Function(int lot) returns = (lot) async {
    final r = await _db.rpc('store_lot_returns_list', params: {'p_lot': lot}) as List;
    return [for (final m in r) LotReturn.fromJson(Map<String, dynamic>.from(m as Map))];
  };

  static Future<Map<String, dynamic>> Function(int lot) close =
      (lot) async => Map<String, dynamic>.from(await _db.rpc('store_lot_close', params: {'p_lot': lot}) as Map);
}
