// lib/services/purge_service.dart
//
// 🗑 سڕینەوەی مانگە کۆنەکان (تەنها سەرپەرشتیار).
// سێرڤەر خۆی دەپشکنێت: مانگەکە داخراوە، لە ٣ مانگ کۆنترە، و یەدەگێکی تەواو لە ٢٤ کاتژمێری ڕابردوودا گیراوە.
// ئامادەبوون، دەوام، شوێن، لێبڕین و مۆڵەتی ئەو مانگە دەسڕدرێنەوە؛ مووچەی داخراو و دانی مووچە دەمێننەوە.
import 'package:supabase_flutter/supabase_flutter.dart';

/// مانگێک لە لیستی سڕینەوە
class PurgeMonth {
  const PurgeMonth({required this.month, required this.rows, required this.closed, required this.allowed});

  final DateTime month;

  /// ژمارەی ڕیزەکانی ئامادەبوون
  final int rows;

  /// مووچەکەی داخراوە
  final bool closed;

  /// دەتوانرێت بسڕدرێتەوە (داخراوە و بەسەندە کۆنە)
  final bool allowed;

  factory PurgeMonth.fromJson(Map m) => PurgeMonth(
        month: DateTime.parse('${m['month']}'),
        rows: (m['rows'] as num?)?.toInt() ?? 0,
        closed: m['closed'] == true,
        allowed: m['allowed'] == true,
      );

  /// ئەوەی سەرپەرشتیار بۆ دڵنیابوونەوە دەینووسێت: 2025-07
  String get code => '${month.year}-${month.month.toString().padLeft(2, '0')}';
}

class PurgeInfo {
  const PurgeInfo({required this.months, this.backupAt, this.backupBy = '', this.now});

  final List<PurgeMonth> months;
  final DateTime? backupAt;
  final String backupBy;
  final DateTime? now;

  /// یەدەگی ئەم ٢٤ کاتژمێرە (سێرڤەر بێ ئەوە ڕێگە نادات)
  bool get backupFresh {
    final at = backupAt;
    return at != null && (now ?? DateTime.now()).difference(at) < const Duration(hours: 24);
  }

  factory PurgeInfo.fromJson(Map m) {
    final b = m['backup'];
    return PurgeInfo(
      months: [for (final x in m['months'] as List? ?? const []) PurgeMonth.fromJson(x as Map)],
      backupAt: b is Map ? DateTime.tryParse('${b['at']}')?.toLocal() : null,
      backupBy: b is Map ? '${b['by'] ?? ''}' : '',
      now: DateTime.tryParse('${m['now']}')?.toLocal(),
    );
  }
}

class PurgeService {
  PurgeService._();

  static SupabaseClient get _db => Supabase.instance.client;

  // ── بۆ تاقیکردنەوە دەگۆڕدرێن ──
  static Future<PurgeInfo> Function() loader =
      () async => PurgeInfo.fromJson(await _db.rpc('purge_months') as Map);

  /// → {"ok": true, "total": n} یان {"error": "no_backup" | "not_closed" | "too_new" | "confirm" | "forbidden"}
  static Future<Map<String, dynamic>> Function(DateTime month, String confirm) purge = (month, confirm) async =>
      Map<String, dynamic>.from(await _db.rpc('purge_month', params: {
        'p_month': '${month.year}-${month.month.toString().padLeft(2, '0')}-01',
        'p_confirm': confirm,
      }) as Map);

  static String message(String code) => switch (code) {
        'no_backup' => 'سەرەتا یەدەگێکی تەواو بگرە (لە ٢٤ کاتژمێری ڕابردوودا)',
        'not_closed' => 'مووچەی ئەم مانگە هێشتا دانەخراوە',
        'too_new' => 'تەنها مانگی کۆنتر لە ٣ مانگ دەسڕدرێتەوە',
        'confirm' => 'مانگەکە بە دروستی نەنووسرا',
        'forbidden' => 'تەنها سەرپەرشتیار دەتوانێت',
        _ => 'نەسڕایەوە ($code)',
      };
}
