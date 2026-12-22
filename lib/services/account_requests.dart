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

/// 📱 کرێکارێک مۆبایلەکەی گۆڕیوە و داوای ڕێگەپێدان دەکات
class DeviceRequest {
  const DeviceRequest({
    required this.id,
    required this.name,
    required this.phone,
    required this.requestedAt,
    this.boundAt,
    this.workerName,
    this.workerTeam,
  });

  final String id;
  final String name;
  final String phone;
  final DateTime requestedAt;

  /// کەی بە مۆبایلە کۆنەکەوە بەسترابوو
  final DateTime? boundAt;
  final String? workerName;
  final String? workerTeam;

  factory DeviceRequest.fromMap(Map<String, dynamic> m) => DeviceRequest(
    id: '${m['id']}',
    name: '${m['name'] ?? ''}'.trim(),
    phone: '${m['phone'] ?? ''}'.trim(),
    requestedAt: DateTime.tryParse('${m['requested_at']}')?.toLocal() ?? DateTime.now(),
    boundAt: DateTime.tryParse('${m['bound_at']}')?.toLocal(),
    workerName: m['worker_name'] as String?,
    workerTeam: m['worker_team'] as String?,
  );

  @visibleForTesting
  static Future<List<DeviceRequest>> Function()? debugLoader;

  static Future<List<DeviceRequest>> load() async {
    final l = debugLoader;
    if (l != null) return l();
    final rows = await Supabase.instance.client.rpc('device_requests') as List;
    return [for (final r in rows) DeviceRequest.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// سەرپەرشتیار: ڕەتکردنەوە (مۆبایلە کۆنەکە دەمێنێت) → 'ok' | 'forbidden'
  static Future<String> deny(String id) async =>
      '${await Supabase.instance.client.rpc('deny_device_request', params: {'p_user': id})}';

  /// کرێکار: داوای ڕێگەپێدان → 'ok' | 'not_bound' | 'not_found'
  static Future<String> send() async => '${await Supabase.instance.client.rpc('request_new_device')}';

  /// کرێکار: کەی داوای کردووە (null = هێشتا نا)
  static Future<DateTime?> mine() async {
    final v = await Supabase.instance.client.rpc('my_device_request');
    return v == null ? null : DateTime.tryParse('$v')?.toLocal();
  }
}
