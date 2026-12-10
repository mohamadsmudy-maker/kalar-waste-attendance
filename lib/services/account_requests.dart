// 👤 داواکاریی ئەکاونت: ئەو کەسانەی خۆیان ئەکاونتیان دروست کردووە و چاوەڕێی پەسەندکردنن.
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class AccountRequest {
  const AccountRequest({
    required this.id,
    required this.name,
    required this.phone,
    required this.createdAt,
    this.workerId,
    this.workerName,
    this.workerTeam,
    this.workerJob,
    this.workerTaken = false,
  });

  final String id;
  final String name;
  final String phone;
  final DateTime createdAt;

  /// ئەو کرێکارەی هەمان ژمارەی مۆبایلی هەیە (ئەگەر هەبێت)
  final int? workerId;
  final String? workerName;
  final String? workerTeam;
  final String? workerJob;

  /// ئەو کرێکارە پێشتر ئەکاونتێکی تری هەیە
  final bool workerTaken;

  bool get matched => workerId != null;

  factory AccountRequest.fromMap(Map<String, dynamic> m) => AccountRequest(
    id: '${m['id']}',
    name: '${m['name'] ?? ''}'.trim(),
    phone: '${m['phone'] ?? ''}'.trim(),
    createdAt: DateTime.tryParse('${m['created_at']}')?.toLocal() ?? DateTime.now(),
    workerId: (m['worker_id'] as num?)?.toInt(),
    workerName: m['worker_name'] as String?,
    workerTeam: m['worker_team'] as String?,
    workerJob: m['worker_job'] as String?,
    workerTaken: m['worker_taken'] == true,
  );

  /// تاقیکردنەوە/وێنە: بێ Supabase
  @visibleForTesting
  static Future<List<AccountRequest>> Function()? debugLoader;

  static Future<List<AccountRequest>> load() async {
    final l = debugLoader;
    if (l != null) return l();
    final rows = await Supabase.instance.client.rpc('account_requests') as List;
    return [for (final r in rows) AccountRequest.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ئەکاونتەکە دەسڕێتەوە → 'ok' | 'not_found' | 'forbidden'
  static Future<String> reject(String id) async =>
      '${await Supabase.instance.client.rpc('reject_account', params: {'p_user': id})}';
}
