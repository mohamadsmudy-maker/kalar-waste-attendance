// 💰 دانی مووچە بە سکانی QR: پێدەر کارتی کارمەند دەخوێنێتەوە، تۆمار دەکرێت،
// کارمەندەکە ئاگادار دەکرێتەوە و لە ئێکسڵی مووچە ✓ لە خانەی ئیمزا دادەنرێت.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get _db => Supabase.instance.client;

/// بەشێکی مووچە: کارێک لە شوێنێک. هەندێک کەس دوو بەشیان هەیە (جادە و کابیسە، بەیانیان و ئێواران)
class PayPart {
  const PayPart({required this.title, this.team = '', this.shift = 'morning', this.days = 0, this.amount = 0});

  final String title, team, shift;
  final int days;
  final num amount;

  factory PayPart.fromMap(Map m) => PayPart(
    title: '${m['title'] ?? ''}',
    team: '${m['team'] ?? ''}',
    shift: '${m['shift'] ?? 'morning'}',
    days: (m['days'] as num?)?.toInt() ?? 0,
    amount: (m['amount'] as num?) ?? 0,
  );
}

/// کارمەندێکی ناسراو بە QR بۆ مانگێک
class PayTarget {
  const PayTarget({
    required this.id,
    required this.name,
    this.title = '',
    this.team = '',
    this.active = true,
    this.closed = false,
    this.amount,
    this.parts = const [],
    this.paidAt,
    this.paidBy,
    this.paidAmount,
  });

  final int id;
  final String name, title, team;
  final bool active;

  /// مانگەکە داخراوە؟ (بڕی مووچە تەنها لە مانگی داخراو دیارە)
  final bool closed;
  final num? amount;

  /// بەشەکانی [amount] (یەک بەش: مووچەیەکی ئاسایی)
  final List<PayPart> parts;
  final DateTime? paidAt;
  final String? paidBy;

  /// ئەو بڕەی کاتی دانەکە تۆمار کرا
  final num? paidAmount;

  bool get paid => paidAt != null;

  factory PayTarget.fromMap(Map m) => PayTarget(
    id: (m['id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    title: '${m['title'] ?? ''}',
    team: '${m['team'] ?? ''}',
    active: m['status'] == 'ok',
    closed: m['closed'] == true,
    amount: m['amount'] as num?,
    paidAt: DateTime.tryParse('${m['paid_at'] ?? ''}')?.toLocal(),
    paidBy: m['paid_by'] as String?,
    paidAmount: m['paid_amount'] as num?,
    parts: [for (final p in (m['parts'] as List? ?? const [])) PayPart.fromMap(p as Map)],
  );
}

/// تۆمارێکی مووچەی دراو
class Payout {
  const Payout({
    required this.id,
    required this.workerId,
    required this.name,
    required this.at,
    this.team = '',
    this.amount,
    this.scanned = true,
    this.by = '',
    this.mine = false,
    this.workerIds = const [],
  });

  final int id, workerId;

  /// هەموو تۆمارەکانی ئەو کەسە (دوو مووچە: ✓ بۆ هەردوو ڕیزی لیستەکە)
  final List<int> workerIds;
  final String name, team, by;
  final DateTime at;
  final num? amount;
  final bool scanned, mine;

  factory Payout.fromMap(Map m) => Payout(
    id: (m['id'] as num).toInt(),
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team'] ?? ''}',
    at: DateTime.tryParse('${m['paid_at']}')?.toLocal() ?? DateTime.now(),
    amount: m['amount'] as num?,
    scanned: m['scanned'] != false,
    by: '${m['paid_by'] ?? ''}',
    mine: m['mine'] == true,
    workerIds: [for (final i in (m['worker_ids'] as List? ?? const [])) (i as num).toInt()],
  );
}

class PayoutService {
  PayoutService._();

  @visibleForTesting
  static Future<bool> Function()? canUseOverride;

  static Future<bool> canUse() async {
    if (canUseOverride case final f?) return f();
    try {
      return await _db.rpc('is_payer') == true;
    } catch (_) {
      return false;
    }
  }

  static String _m(DateTime month) =>
      '${month.year}-${month.month.toString().padLeft(2, '0')}-01';

  /// وەڵام: PayTarget یان کۆدی هەڵە (forbidden / not_found / unknown)
  static Future<Object> lookup(String code, DateTime month) async {
    final r = await _db.rpc('pay_lookup', params: {'p_code': code, 'p_month': _m(month)}) as Map;
    final st = '${r['status']}';
    if (st == 'ok' || st == 'inactive') return PayTarget.fromMap(r);
    return st;
  }

  static Future<String> record(int worker, DateTime month, {bool scanned = true}) async {
    final r = await _db.rpc('pay_record',
        params: {'p_worker': worker, 'p_month': _m(month), 'p_scanned': scanned}) as Map;
    return '${r['status']}';
  }

  /// دانی مووچە تەنها دوای داخستنی مانگ کارایە
  static Future<bool> isClosed(DateTime month) async =>
      await _db.rpc('month_closed', params: {'p_day': _m(month)}) == true;

  static Future<String> undo(int id) async => '${await _db.rpc('pay_undo', params: {'p_id': id})}';

  static Future<List<Payout>> list(DateTime month) async {
    final r = await _db.rpc('pay_list', params: {'p_month': _m(month)}) as List;
    return [for (final m in r) Payout.fromMap(m as Map)];
  }

  static Future<int> expected(DateTime month) async =>
      ((await _db.rpc('pay_expected', params: {'p_month': _m(month)})) as num?)?.toInt() ?? 0;

  /// ئەو کرێکارانەی مووچەیان وەرگرتووە (بۆ ✓ لە ئێکسڵ). هەڵە ← کۆمەڵەی بەتاڵ.
  static Future<Set<int>> paidIds(DateTime month) async {
    try {
      return {for (final p in await list(month)) ...[p.workerId, ...p.workerIds]};
    } catch (e) {
      debugPrint('⚠️ payouts: $e');
      return {};
    }
  }

  static Future<List<Map>> payers() async => [for (final m in await _db.rpc('payers') as List) m as Map];

  static Future<String> setPayer(String profile, bool on) async =>
      '${await _db.rpc('set_payer', params: {'p_profile': profile, 'p_on': on})}';

  static String message(String code) => switch (code) {
    'ok' => 'مووچە تۆمار کرا و کارمەندەکە ئاگادار کرایەوە ✅',
    'already' => 'ئەم کەسە پێشتر مووچەی ئەم مانگەی وەرگرتووە',
    'forbidden' => 'دەسەڵاتی دانی مووچەت نییە',
    'not_found' => 'ئەم کارتە ناسراو نییە',
    'unknown' => 'ئەمە QR ـی باجی کارمەند نییە',
    'late' => 'تەنها لە ماوەی یەک کاتژمێردا دەتوانیت هەڵیبوەشێنیتەوە',
    'invalid' => 'مانگەکە هەڵەیە',
    'not_closed' => 'دانی مووچە دوای داخستنی مانگ لەلایەن سەرپەرشتیارەوە کارا دەبێت',
    _ => 'هەڵەیەک ڕوویدا ($code)',
  };
}
