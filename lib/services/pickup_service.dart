// lib/services/pickup_service.dart
//
// 🪪 QR ـەکانی سەرپەرشتیار بۆ وەرگرتنی کەرەستە لە مەخزەن:
//   • بۆ خۆی: QR ـی ناسنامەی کارمەندەکەی (KW).
//   • بۆ لایەنی تر: QR ـی KP بە ناوی ئەو لایەنەی کەرەستەکەی بۆ دەبات (هەمیشە کار دەکات؛ هەر لایەنێک یەک QR).
import 'package:supabase_flutter/supabase_flutter.dart';

SupabaseClient get _db => Supabase.instance.client;

/// QR ـی «بۆ لایەنی تر»
String pickupCode(int id) => 'KP:$id';
String pickupNumber(int id) => 'KP-${id.toString().padLeft(5, '0')}';

class PickupService {
  PickupService._();

  /// بۆ تاقیکردنەوە: لەبری Supabase
  static Future<int?> Function() staffLoader = _staff;
  static Future<List<String>> Function() partiesLoader = _parties;
  static Future<Map<String, dynamic>> Function(String party) ticketMaker = _ticket;

  /// کارمەندی بەستراو بەم ئەکاونتە (سەرپەرشتیاریش)
  static Future<int?> _staff() async => ((await _db.rpc('my_own_staff_id')) as num?)?.toInt();

  static Future<List<String>> _parties() async => [for (final p in (await _db.rpc('my_pickup_parties') as List? ?? const [])) '$p'];

  static Future<Map<String, dynamic>> _ticket(String party) async =>
      Map<String, dynamic>.from(await _db.rpc('pickup_ticket', params: {'p_party': party}) as Map);

  static Future<int?> staff() => staffLoader();
  static Future<List<String>> parties() => partiesLoader();

  /// → (ژمارە، ناوی لایەن) یان پەیامی هەڵە
  static Future<Object> ticket(String party) async {
    final r = await ticketMaker(party);
    if (r['status'] == 'ok') return ((r['id'] as num).toInt(), '${r['party']}');
    return switch ('${r['status']}') {
      'off' => 'سەرپەرشتیار QR ـی «بۆ لایەنی تر»ی ڕاگرتووە (کۆنترۆڵ)',
      'no_staff' => 'ئەکاونتەکەت بە تۆماری کارمەندێکەوە نەبەستراوە',
      'invalid' => 'ناوی لایەنەکە بنووسە (لانیکەم ٢ پیت)',
      'forbidden' => 'تەنها سەرپەرشتیار',
      _ => 'QR دروست نەبوو، دووبارە هەوڵ بدە',
    };
  }
}
