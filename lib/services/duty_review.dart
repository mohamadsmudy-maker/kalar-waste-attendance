// lib/services/duty_review.dart
//
// 👁 پێداچوونەوەی هاتن: سێرڤەر ئەو هاتنانە دەدۆزێتەوە کە شتێکیان نائاساییە (درەنگ، دوور، کورت،
// بێ شوێن، سێلفی…). هیچ لێبڕینێک خۆکار نییە؛ سەرپەرشتیار خۆی بڕیار دەدات.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';

/// یەک هۆکار. ناوی خانەکان هەمان کلیلی کورتی سێرڤەرن (`_duty_issues`)
class ReviewIssue {
  const ReviewIssue(this.kind, {this.n = 0, this.of = 0, this.reason = '', this.at, this.byPhoneClock = false, this.by = ''});

  /// mock | face | far | refused | mock_try | no_photo | late | short | lost | no_place | gap | live | sent_late |
  /// missed | other_phone
  final String kind;

  /// ژمارەکە: خولەک، مەتر، لەسەد یان جار (بەپێی جۆر)
  final int n;

  /// «لە کۆی»: درێژی شەفت بە خولەک (short)
  final int of;

  /// هۆکاری ڕەتکردنەوە یان جێهێشتنی کار
  final String reason;
  final DateTime? at;

  /// بە کاتژمێری مۆبایل تۆمار کراوە (sent_late)
  final bool byPhoneClock;

  /// کێ بە مۆبایلی خۆی دەستی بۆ پێکرد (other_phone)
  final String by;

  static ReviewIssue fromMap(Map m) => ReviewIssue(
        '${m['k']}',
        n: (m['n'] as num?)?.toInt() ?? 0,
        of: (m['of'] as num?)?.toInt() ?? 0,
        // end_away: «auto» = سیستەم دایخست
        reason: '${m['r'] ?? (m['auto'] == true ? 'auto' : '')}',
        at: DateTime.tryParse('${m['at'] ?? ''}')?.toLocal(),
        byPhoneClock: m['dev'] == true,
        by: '${m['by'] ?? ''}',
      );
}

/// هاتنی کەسێک لە شەفتێکی ڕۆژێکدا، لەگەڵ هۆکارەکان و بڕیارەکە
class ReviewItem {
  const ReviewItem({
    required this.workerId,
    required this.name,
    required this.shift,
    required this.date,
    required this.issues,
    this.job = 'worker',
    this.team = '',
    this.faceRef,
    this.startedAt,
    this.endedAt,
    this.photo,
    this.faceScore,
    this.liveness,
    this.present,
    this.verdict,
    this.reviewedBy = '',
    this.reviewedAt,
  });

  final int workerId;
  final String name;
  final String job;

  /// کلیلی تیم و شەفت (ناوەکان لای ئەپن)
  final String team;
  final String shift;
  final DateTime date;

  /// null = دەستپێکردنەکە تۆمار نەکراوە (تەنها هەوڵ)
  final DateTime? startedAt;
  final DateTime? endedAt;
  final String? photo;
  final String? faceRef;
  final double? faceScore;
  final bool? liveness;

  /// بەپێی گرنگی
  final List<ReviewIssue> issues;

  /// ئێستا لە لیستی ئامادەبوون چۆن نووسراوە؛ null = هێشتا هیچ
  final bool? present;

  /// ok | absent | present؛ null = چاوەڕێی بڕیارە
  final String? verdict;
  final String reviewedBy;
  final DateTime? reviewedAt;

  bool get waiting => verdict == null;

  /// ئێستا بە «ئامادە» هەژمار دەکرێت؟ (بێ لیست: ئەوەی دەستی پێکردووە)
  bool get counted => present ?? startedAt != null;

  /// دوای بڕیارێکی نوێ لەم مۆبایلە (بێ دووبارە هێنانەوە لە سێرڤەر)
  ReviewItem decided(String verdict) => ReviewItem(
        workerId: workerId,
        name: name,
        job: job,
        team: team,
        shift: shift,
        date: date,
        issues: issues,
        startedAt: startedAt,
        endedAt: endedAt,
        photo: photo,
        faceRef: faceRef,
        faceScore: faceScore,
        liveness: liveness,
        present: switch (verdict) { 'absent' => false, 'present' => true, _ => present },
        verdict: verdict,
        reviewedAt: DateTime.now(),
      );

  static ReviewItem fromMap(Map m) => ReviewItem(
        workerId: (m['worker_id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        job: '${m['job'] ?? 'worker'}',
        team: '${m['team'] ?? ''}',
        shift: '${m['shift'] ?? ''}',
        date: DateTime.parse('${m['work_date']}'),
        startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
        endedAt: DateTime.tryParse('${m['ended_at'] ?? ''}')?.toLocal(),
        photo: m['photo'] as String?,
        faceRef: m['face_ref'] as String?,
        faceScore: (m['face_score'] as num?)?.toDouble(),
        liveness: m['liveness'] as bool?,
        issues: [for (final i in (m['issues'] as List? ?? const [])) if (i is Map) ReviewIssue.fromMap(i)],
        present: m['present'] as bool?,
        verdict: m['verdict'] as String?,
        reviewedBy: '${m['reviewed_by'] ?? ''}',
        reviewedAt: DateTime.tryParse('${m['reviewed_at'] ?? ''}')?.toLocal(),
      );
}

/// 📱 چەند کەس دەتوانن ئێستا بە مۆبایل دەست پێ بکەن، و ئەوانی تر چییان ماوە
class PhoneReady {
  const PhoneReady({
    this.people = 0,
    this.ready = 0,
    this.noPhone = 0,
    this.noAccount = 0,
    this.noLogin = 0,
    this.noPhoto = 0,
    this.newPhone = 0,
  });

  final int people, ready, noPhone, noAccount, noLogin, noPhoto;

  /// مۆبایلی نوێی هێناوە و چاوەڕێی ڕێگەپێدانە
  final int newPhone;

  static PhoneReady? fromJson(Object? v) {
    if (v is! Map) return null;
    int n(String k) => (v[k] as num?)?.toInt() ?? 0;
    return PhoneReady(
      people: n('people'),
      ready: n('ready'),
      noPhone: n('no_phone'),
      noAccount: n('no_account'),
      noLogin: n('no_login'),
      noPhoto: n('no_photo'),
      newPhone: n('new_phone'),
    );
  }
}

/// 🛟 شەفتێک کە کەم کەسی تێدا دەستی پێکردووە: لەوانەیە ئینتەرنێت یان سێرڤەر وەستابێت، بۆیە کەس خۆکار
/// ئامادەنەبوو نەکراوە. سەرپەرشتیار دەڵێت کێ هاتووە.
class HeldShift {
  const HeldShift({
    required this.team,
    required this.shift,
    required this.day,
    required this.people,
    this.teamName = '',
    this.shiftName = '',
    this.start,
    this.expected = 0,
    this.closed = false,
  });

  final String team, shift;
  final String teamName, shiftName;
  final DateTime day;
  final DateTime? start;

  /// هەموو ئەوانەی چاوەڕێ دەکران؛ [people] ئەوانەن کە هێشتا بڕیاریان لەسەر نەدراوە
  final int expected;
  final List<({int id, String name, bool driver})> people;

  /// مانگەکە داخراوە
  final bool closed;

  /// بۆ جیاکردنەوە: یەک شەفتی یەک ڕۆژ
  String get key => '$team/$shift/${AttendanceService.ymd(day)}';

  static HeldShift fromMap(Map m) => HeldShift(
        team: '${m['team']}',
        shift: '${m['shift']}',
        teamName: '${m['team_name'] ?? m['team']}',
        shiftName: '${m['shift_name'] ?? m['shift']}',
        day: DateTime.parse('${m['day']}'),
        start: DateTime.tryParse('${m['start'] ?? ''}')?.toLocal(),
        expected: (m['expected'] as num?)?.toInt() ?? 0,
        closed: m['closed'] == true,
        people: [
          for (final p in (m['people'] as List? ?? const []))
            if (p is Map) (id: (p['id'] as num).toInt(), name: '${p['name'] ?? ''}', driver: p['job'] == 'driver'),
        ],
      );
}

class DutyReviewApi {
  DutyReviewApi._();

  /// بۆ تاقیکردنەوە دەگۆڕدرێن
  static Future<List<ReviewItem>> Function(DateTime from, DateTime to) load = _load;
  static Future<String> Function({required int workerId, required String shift, required DateTime date, String? verdict})
      set = _set;
  static Future<PhoneReady?> Function([String? team]) ready = _ready;
  static Future<List<HeldShift>> Function() holds = _holds;
  static Future<String> Function(HeldShift h, Set<int> absent) decide = _decide;

  static SupabaseClient get _db => Supabase.instance.client;

  static Future<List<ReviewItem>> _load(DateTime from, DateTime to) async {
    final rows = await _db.rpc('duty_review', params: {
      'p_from': AttendanceService.ymd(from),
      'p_to': AttendanceService.ymd(to),
    }) as List;
    return [for (final r in rows) ReviewItem.fromMap(r as Map)];
  }

  /// بڕیاری سەرپەرشتیار: ok (وەک خۆی) | absent | present | null (گەڕاندنەوە)
  /// → ok | forbidden | invalid | closed | leave
  static Future<String> _set({
    required int workerId,
    required String shift,
    required DateTime date,
    String? verdict,
  }) async =>
      '${await _db.rpc('duty_review_set', params: {
            'p_worker': workerId,
            'p_shift': shift,
            'p_date': AttendanceService.ymd(date),
            'p_verdict': verdict,
          })}';

  static Future<PhoneReady?> _ready([String? team]) async =>
      PhoneReady.fromJson(await _db.rpc('phone_ready_counts', params: {'p_team': ?team}));

  /// شەفتە ڕاگیراوەکان. سێرڤەرێکی کۆن ئەم فەنکشنەی نییە: وەک هیچ
  static Future<List<HeldShift>> _holds() async {
    try {
      final rows = await _db.rpc('auto_holds_open') as List? ?? const [];
      return [for (final r in rows) HeldShift.fromMap(r as Map)];
    } on PostgrestException catch (e) {
      if (e.code == 'PGRST202') return const [];
      rethrow;
    }
  }

  /// [absent] نەهاتوون، ئەوانی تری لیستەکە هاتوون → ok | forbidden | not_found | done | closed
  static Future<String> _decide(HeldShift h, Set<int> absent) async => '${await _db.rpc('auto_hold_decide', params: {
        'p_team': h.team,
        'p_shift': h.shift,
        'p_date': AttendanceService.ymd(h.day),
        'p_absent': absent.toList(),
      })}';

  static String message(String r) => switch (r) {
        'ok' => 'تۆمار کرا ✅',
        'done' || 'not_found' => 'پێشتر بڕیاری لەسەر دراوە',
        'closed' => 'ئەو مانگە داخراوە 🔒؛ سەرەتا لە «ڕاپۆرتی مانگ» بیکەرەوە',
        'leave' => 'ئەو ڕۆژە لە مۆڵەتدایە؛ سەرەتا مۆڵەتەکە لاببە',
        'forbidden' => 'تەنها سەرپەرشتیار دەتوانێت',
        _ => 'نەکرا. لیستەکە نوێ بکەرەوە و دووبارە هەوڵ بدە.',
      };
}
