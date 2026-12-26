// پشتڕاستکردنەوەی وەرگرتن: کرێکار / شۆفێر (یان چاودێر بۆ ئەوانەی مۆبایلیان نییە)
// دەڵێت «بەڵێ وەرمگرت» یان «نا». «نا» سەرپەرشتیار ئاگادار دەکاتەوە.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'outbox.dart';

SupabaseClient get _db => Supabase.instance.client;

/// تۆمارێک کە چاوەڕێی پشتڕاستکردنەوەیە (یان پێشتر وەڵام دراوەتەوە)
class Receipt {
  const Receipt({
    required this.src,
    required this.id,
    required this.at,
    required this.title,
    this.detail = '',
    this.forId,
    this.forName = '',
    this.mine = true,
    this.status = 'pending',
    this.by = '',
    this.note,
  });

  /// store = مەخزەن (کەرەستە / گاز)، repair = وەرشە
  final String src;
  final int id;
  final DateTime at;
  final String title, detail, forName, by;
  final int? forId;

  /// بۆ خۆمە؟ false = بۆ کرێکارێکی بێ مۆبایلە (چاودێر پشتڕاستی دەکاتەوە)
  final bool mine;

  /// pending · yes · no · auto (دوای ٤٨ کاتژمێر بێ وەڵام)
  final String status;
  final String? note;

  bool get pending => status == 'pending';
  bool get repair => src == 'repair';

  Receipt copyWith({String? status, String? note}) => Receipt(
    src: src,
    id: id,
    at: at,
    title: title,
    detail: detail,
    forId: forId,
    forName: forName,
    mine: mine,
    status: status ?? this.status,
    by: by,
    note: note ?? this.note,
  );

  factory Receipt.fromMap(Map m) => Receipt(
    src: '${m['src']}',
    id: (m['id'] as num).toInt(),
    at: DateTime.tryParse('${m['at']}')?.toLocal() ?? DateTime.now(),
    title: '${m['title'] ?? ''}',
    detail: '${m['detail'] ?? ''}',
    forId: (m['for_id'] as num?)?.toInt(),
    forName: '${m['for_name'] ?? ''}',
    mine: m['mine'] == true,
    status: '${m['status'] ?? 'pending'}',
    by: '${m['by_name'] ?? ''}',
    note: m['note'] as String?,
  );
}

/// تۆمارێکی ڕەتکراوە (بۆ سەرپەرشتیار)
class ReceiptDenial {
  const ReceiptDenial({
    required this.src,
    required this.id,
    required this.at,
    required this.title,
    this.detail = '',
    this.forName = '',
    this.by = '',
    this.note,
  });

  final String src, title, detail, forName, by;
  final int id;
  final DateTime at;
  final String? note;

  factory ReceiptDenial.fromMap(Map m) => ReceiptDenial(
    src: '${m['src']}',
    id: (m['id'] as num).toInt(),
    at: DateTime.tryParse('${m['at']}')?.toLocal() ?? DateTime.now(),
    title: '${m['title'] ?? ''}',
    detail: '${m['detail'] ?? ''}',
    forName: '${m['for_name'] ?? ''}',
    by: '${m['by_name'] ?? ''}',
    note: m['note'] as String?,
  );
}

class ReceiptService {
  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<List<Receipt>> Function()? loader;
  @visibleForTesting
  static Future<String> Function(Receipt r, bool ok, String note)? sender;

  /// ژمارەی چاوەڕوانەکان، بۆ نیشاندان لە سەرەوەی شاشەکان
  static final pending = ValueNotifier<int>(0);

  static Future<List<Receipt>> mine({int days = 14}) async {
    final List<Receipt> l;
    if (loader case final f?) {
      l = await f();
    } else {
      final r = await _db.rpc('my_receipts', params: {'p_days': days}) as List;
      l = [for (final m in r) Receipt.fromMap(m as Map)];
    }
    pending.value = l.where((x) => x.pending).length;
    return l;
  }

  /// بارکردنەوەی ژمارەی چاوەڕوانەکان بێ هەڵە (ئەگەر ئینتەرنێت نەبوو، وەک خۆی دەمێنێتەوە)
  static Future<void> refresh() async {
    try {
      await mine();
    } catch (e) {
      debugPrint('⚠️ receipts: $e');
    }
  }

  static Future<String> confirm(Receipt r, bool ok, {String note = ''}) {
    if (sender case final f?) return f(r, ok, note);
    final params = {'p_src': r.src, 'p_id': r.id, 'p_ok': ok, 'p_note': note.trim()};
    return Outbox.run(
      label: '${ok ? 'وەرگرتن پشتڕاست کرایەوە' : 'وەرنەگیرا'}: ${r.title}',
      call: {'rpc': 'confirm_receipt', 'params': params},
      queued: 'queued',
      online: () async => '${await _db.rpc('confirm_receipt', params: params)}',
    );
  }

  static Future<List<ReceiptDenial>> denials({int days = 30}) async {
    final r = await _db.rpc('receipt_denials', params: {'p_days': days}) as List;
    return [for (final m in r) ReceiptDenial.fromMap(m as Map)];
  }

  static String message(String code) => switch (code) {
    'ok' => 'تۆمار کرا ✅',
    'queued' => 'بێ ئینتەرنێت هەڵگیرا، دواتر دەنێردرێت',
    'done' => 'پێشتر «نا» ی بۆ دراوە',
    'late' => 'زیاتر لە 7 ڕۆژ تێپەڕیوە',
    'forbidden' => 'دەسەڵاتت نییە',
    'not_found' => 'ئەم تۆمارە نەدۆزرایەوە',
    _ => 'کارەکە نەکرا',
  };
}
