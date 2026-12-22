// lib/services/pay_history.dart
//
// 💰 مێژووی مووچەی کرێکارێک، مانگ بە مانگ (سەرپەرشتیار).
import 'package:supabase_flutter/supabase_flutter.dart';

/// مووچەی کرێکارێک لە یەک مانگدا (هەموو شەفتەکانی پێکەوە)
class PayMonth {
  PayMonth(this.month, {this.closed = false});

  final DateTime month;

  /// مانگەکە داخراوە (لیستی هەڵگیراو)؛ ئەگەرنا ژمێردنی ئێستایە
  bool closed;
  final List<(String shift, num net, int days, String notes)> shifts = [];

  num get net => shifts.fold<num>(0, (a, s) => a + s.$2);
}

class PayHistory {
  PayHistory._();

  /// ڕیزەکانی سێرڤەر ← مانگەکان (نوێترین یەکەم)
  static List<PayMonth> group(List<Map<String, dynamic>> rows) {
    final by = <DateTime, PayMonth>{};
    for (final r in rows) {
      final d = DateTime.tryParse('${r['month']}');
      if (d == null) continue;
      final m = by.putIfAbsent(DateTime(d.year, d.month), () => PayMonth(DateTime(d.year, d.month)));
      if (r['closed'] == true) m.closed = true;
      m.shifts.add((
        '${r['shift'] ?? ''}',
        (r['net'] as num?) ?? 0,
        (r['work_days'] as num?)?.toInt() ?? 0,
        '${r['notes'] ?? ''}',
      ));
    }
    return by.values.toList()..sort((a, b) => b.month.compareTo(a.month));
  }

  static Future<List<PayMonth>> load(int workerId, {int months = 12}) async {
    final rows = await Supabase.instance.client
        .rpc('worker_pay_history', params: {'p_worker': workerId, 'p_months': months}) as List;
    return group([for (final r in rows) Map<String, dynamic>.from(r as Map)]);
  }
}
