// lib/services/announcement_service.dart
//
// 📢 ئاگاداری بۆ کارمەندان: سەرپەرشتیار (بۆ هەمووان) یان چاودێر (بۆ تیمەکانی خۆی) دەینووسێت،
// کرێکار و چاودێر لە سەرەوەی ئەپەکەیان دەیبینن.
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_cache.dart';

/// ڕەنگی شریتەکە. لە هەردووکیاندا «ئاگاداری» نووسراوە: بەشی ناونیشان سپی، دەقەکە لەسەر ڕەنگەکە
enum AnnounceKind {
  info('سەوز و سپی', Icons.campaign_rounded, Color(0xFF14663F)),
  urgent('سوور و سپی', Icons.warning_amber_rounded, Color(0xFFB3261E));

  const AnnounceKind(this.label, this.icon, this.color);

  /// ناوی ڕەنگەکە (بۆ هەڵبژاردن)
  final String label;
  final IconData icon;
  final Color color;

  static const title = 'ئاگاداری';

  static AnnounceKind of(Object? v) => values.asNameMap()['$v'] ?? info;
}

class Announcement {
  const Announcement({
    required this.id,
    required this.body,
    this.kind = AnnounceKind.info,
    this.teams = const [],
    this.people = const [],
    this.names = const [],
    this.personal = false,
    this.auto,
    this.active = true,
    this.endsAt,
    this.pushedAt,
    this.by = '',
    this.at,
    this.bySupervisor = false,
    this.mine = false,
  });

  /// چاودێر نووسیویەتی (نەک سەرپەرشتیار)
  final bool bySupervisor;

  /// من نووسیومە
  final bool mine;

  final int id;
  final String body;
  final AnnounceKind kind;

  /// بەتاڵ = هەموو کارمەندان (ئەگەر [people]یش بەتاڵ بێت)
  final List<String> teams;

  /// تەنها ئەم کەسانە، و ناوەکانیان
  final List<int> people;
  final List<String> names;

  /// لە ئەپی کارمەند: تەنها بۆ من نێردراوە
  final bool personal;

  /// جۆری ئاگاداریی خۆکار (absent، fine، …)؛ null = سەرپەرشتیار نووسیویەتی
  final String? auto;
  final bool active;

  /// null = بێ کۆتایی
  final DateTime? endsAt;

  /// دوا جار کە وەک ئاگادارکردنەوە نێردرا بۆ مۆبایلەکان
  final DateTime? pushedAt;
  final String by;
  final DateTime? at;

  bool endedAt(DateTime now) => endsAt != null && !endsAt!.isAfter(now);
  bool get live => active && !endedAt(DateTime.now());

  /// «٢ ڕۆژ ماوە»
  String get remaining {
    final e = endsAt;
    if (e == null) return 'بێ کۆتایی';
    final d = e.difference(DateTime.now());
    if (d.isNegative || d == Duration.zero) return 'تەواو بووە';
    if (d.inMinutes < 60) return '${d.inMinutes + 1} خولەک ماوە';
    if (d.inHours < 24) return '${(d.inMinutes / 60).round()} کاتژمێر ماوە';
    return '${(d.inHours / 24).round()} ڕۆژ ماوە';
  }

  factory Announcement.fromMap(Map<String, dynamic> m) => Announcement(
        id: (m['id'] as num).toInt(),
        body: '${m['body'] ?? ''}',
        kind: AnnounceKind.of(m['kind']),
        teams: [for (final t in (m['teams'] as List? ?? const [])) '$t'],
        people: [for (final p in (m['people'] as List? ?? const [])) (p as num).toInt()],
        names: [for (final n in (m['names'] as List? ?? const [])) '$n'],
        personal: m['personal'] == true,
        auto: m['auto'] as String?,
        active: m['active'] != false,
        endsAt: DateTime.tryParse('${m['ends_at'] ?? ''}')?.toLocal(),
        pushedAt: DateTime.tryParse('${m['pushed_at'] ?? ''}')?.toLocal(),
        by: '${m['created_by_name'] ?? ''}',
        at: DateTime.tryParse('${m['at'] ?? m['created_at'] ?? ''}')?.toLocal(),
        bySupervisor: m['by_role'] == 'supervisor',
        mine: m['mine'] == true,
      );
}

/// سویچی جۆرێکی ئاگاداریی خۆکار
class AutoNotice {
  const AutoNotice({required this.type, this.on = true, this.n, this.sent = 0});

  final String type;
  final bool on;

  /// سنوور (زۆر غیاب: چەند ڕۆژ، زۆر وەستان: چەند جار)
  final int? n;

  /// لە ٣٠ ڕۆژی ڕابردوودا چەند دانە چووە
  final int sent;
}

/// کارمەندێک بۆ هەڵبژاردن، لەگەڵ غیاب و وەستانی ٣٠ ڕۆژی ڕابردوو
class AnnounceStaff {
  const AnnounceStaff({
    required this.id,
    required this.name,
    this.job = '',
    this.team = '',
    this.absent = 0,
    this.still = 0,
    this.stillMinutes = 0,
    this.account = true,
    this.phone = false,
  });

  final int id;
  final String name;
  final String job;
  final String team;

  /// ڕۆژانی ئامادەنەبوون (مۆڵەت، هەینی و ڕۆژی بێ لیست ناژمێردرێن)
  final int absent;

  /// چەند جار لە کاتی کاردا ماوەیەکی زۆر لە یەک شوێن وەستاوە، و کۆی خولەکەکان
  final int still;
  final int stillMinutes;

  /// بێ ئەکاونت ئاگادارییەکە نابینێت
  final bool account;

  /// مۆبایلەکەی ئاگادارکردنەوە وەردەگرێت
  final bool phone;

  factory AnnounceStaff.fromMap(Map<String, dynamic> m) => AnnounceStaff(
        id: (m['id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        job: '${m['job'] ?? ''}',
        team: '${m['team'] ?? ''}',
        absent: (m['absent'] as num?)?.toInt() ?? 0,
        still: (m['still'] as num?)?.toInt() ?? 0,
        stillMinutes: (m['still_min'] as num?)?.toInt() ?? 0,
        account: m['account'] == true,
        phone: m['phone'] == true,
      );
}

class AnnouncementService {
  AnnouncementService._();

  static SupabaseClient get _db => Supabase.instance.client;

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<List<Announcement>> Function()? debugMine;
  @visibleForTesting
  static Future<List<Announcement>> Function()? debugList;
  @visibleForTesting
  static Future<(String, int)> Function(Announcement a, int? hours, bool push)? debugSave;
  @visibleForTesting
  static Future<(int, int)> Function(List<String> teams, List<int> people)? debugReach;
  @visibleForTesting
  static Future<List<AnnounceStaff>> Function()? debugStaff;
  @visibleForTesting
  static Future<List<AutoNotice>> Function()? debugAuto;
  @visibleForTesting
  static Future<String> Function(String type, bool on, int? n)? debugSetAuto;

  static List<Announcement> _parse(Object? rows) =>
      [for (final r in (rows as List? ?? const [])) Announcement.fromMap(Map<String, dynamic>.from(r as Map))];

  /// ئەوانەی بۆ منن و هێشتا کاریان ماوە (بێ ئینتەرنێت: دوایین لیستی هەڵگیراو)
  static Future<List<Announcement>> mine() async {
    final list = debugMine != null
        ? await debugMine!()
        : _parse(await OfflineCache.fetch('my_announcements', () => _db.rpc('my_announcements')));
    return [for (final a in list) if (a.live) a];
  }

  static Future<List<Announcement>> list() async =>
      debugList != null ? await debugList!() : _parse(await _db.rpc('announcements_list'));

  /// چەند کەس دەیبینن، و چەند مۆبایل ئاگادارکردنەوە وەردەگرن
  static Future<(int, int)> reach(List<String> teams, [List<int> people = const []]) async {
    if (debugReach != null) return debugReach!(teams, people);
    final r = await _db.rpc('announcement_reach', params: {
      'p_teams': teams.isEmpty ? null : teams,
      'p_people': people.isEmpty ? null : people,
    });
    final m = r is Map ? r : const {};
    return ((m['people'] as num?)?.toInt() ?? 0, (m['phones'] as num?)?.toInt() ?? 0);
  }

  /// هەموو کارمەندی چالاک، بۆ هەڵبژاردنی کەسی دیاریکراو
  static Future<List<AnnounceStaff>> staff() async {
    if (debugStaff != null) return debugStaff!();
    final rows = await _db.rpc('announcement_staff', params: {'p_days': 30}) as List;
    return [for (final r in rows) AnnounceStaff.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// [hours]: ماوە لە ئێستاوە؛ null = بێ کۆتایی؛ -1 = وەک خۆی.
  /// → (دۆخ، ژمارەی ئەو کەسانەی ئاگادارکردنەوەیان بۆ چوو)
  static Future<(String, int)> save(Announcement a, {required int? hours, required bool push}) async {
    if (debugSave != null) return debugSave!(a, hours, push);
    final r = await _db.rpc('save_announcement', params: {
      'p_id': a.id == 0 ? null : a.id,
      'p_body': a.body,
      'p_kind': a.kind.name,
      'p_teams': a.teams.isEmpty ? null : a.teams,
      'p_hours': hours,
      'p_active': a.active,
      'p_push': push,
      'p_people': a.people.isEmpty ? null : a.people,
    });
    final m = r is Map ? r : const {};
    return ('${m['status'] ?? 'invalid'}', (m['pushed'] as num?)?.toInt() ?? 0);
  }

  /// سویچەکانی ئاگاداریی خۆکار
  static Future<List<AutoNotice>> auto() async {
    if (debugAuto != null) return debugAuto!();
    final rows = await _db.rpc('notice_settings_list') as List;
    return [
      for (final r in rows)
        if (r is Map)
          AutoNotice(
              type: '${r['type']}', on: r['on'] == true, n: (r['n'] as num?)?.toInt(), sent: (r['sent'] as num?)?.toInt() ?? 0),
    ];
  }

  static Future<String> setAuto(String type, bool on, {int? n}) async => debugSetAuto != null
      ? debugSetAuto!(type, on, n)
      : '${await _db.rpc('set_notice', params: {'p_type': type, 'p_on': on, 'p_n': n})}';

  /// ئەپی کارمەند: جۆرە چالاکەکان
  static Future<Set<String>> autoOn() async =>
      {for (final t in (await OfflineCache.fetch('notices_on', () => _db.rpc('notices_on')) as List? ?? const [])) '$t'};

  static Future<String> setActive(int id, bool on) async =>
      '${await _db.rpc('announcement_active', params: {'p_id': id, 'p_on': on})}';

  static Future<String> delete(int id) async => '${await _db.rpc('announcement_delete', params: {'p_id': id})}';
}
