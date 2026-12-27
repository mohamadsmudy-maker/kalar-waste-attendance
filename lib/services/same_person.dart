// 👤 یەک کەس بە دوو تۆمار: جادە + کابیسە، یان بەیانیان شۆفێر و ئێواران کرێکار.
// تۆمارەکان پێکەوە دەبەسترێن: یەک باج، یەک سکان، و هەموو مووچەکەی پێکەوە لە ئەپەکەیدا.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';

/// تۆمارێکی ئەو کەسە
class PersonRecord {
  const PersonRecord({
    required this.id,
    required this.name,
    this.title = '',
    this.teamName = '',
    this.active = true,
    this.main = false,
  });

  final int id;
  final String name, title, teamName;
  final bool active;

  /// تۆمارە سەرەکییەکە: دانی مووچە لەسەر ئەم تۆمارەیە
  final bool main;

  /// ناوی ئەو کارە (یان شوێنەکەی ئەگەر ناونیشانی نەبێت)
  String get label => title.isNotEmpty ? title : teamName;

  factory PersonRecord.fromMap(Map m) => PersonRecord(
    id: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    title: '${m['title'] ?? ''}',
    teamName: '${m['team_name'] ?? ''}',
    active: m['active'] != false,
    main: m['main'] == true,
  );
}

class SamePerson {
  SamePerson._();

  static SupabaseClient get _db => Supabase.instance.client;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  static Future<List<PersonRecord>> Function(int? worker)? loader;
  static Future<List<AttWorker>> Function()? peopleLoader;
  static Future<String> Function(int worker, int? other)? sender;

  /// تۆمارەکانی هەمان کەس (خۆی یەکەم). [worker] تەنها بۆ سەرپەرشتیار؛ null = خۆم
  static Future<List<PersonRecord>> records([int? worker]) async {
    if (loader case final f?) return f(worker);
    final r = await _db.rpc('person_records', params: {'p_worker': worker}) as List;
    return [for (final m in r) PersonRecord.fromMap(m as Map)];
  }

  /// هەموو کەسەکان بۆ هەڵبژاردن (ناچالاکیش: تۆماری کۆن)
  static Future<List<AttWorker>> people() =>
      peopleLoader != null ? peopleLoader!() : AttendanceService.workers(includeInactive: true);

  static Future<String> link(int worker, int other) async =>
      sender != null ? sender!(worker, other) : '${await _db.rpc('link_person', params: {'p_worker': worker, 'p_other': other})}';

  static Future<String> unlink(int worker) async =>
      sender != null ? sender!(worker, null) : '${await _db.rpc('unlink_person', params: {'p_worker': worker})}';

  static String message(String code) => switch (code) {
    'ok' => 'پێکەوە بەسترانەوە ✅',
    'already' => 'پێشتر پێکەوە بەستراون',
    'forbidden' => 'تەنها سەرپەرشتیار دەتوانێت',
    'not_found' => 'تۆمارەکە نەدۆزرایەوە',
    _ => 'کارەکە نەکرا ($code)',
  };
}
