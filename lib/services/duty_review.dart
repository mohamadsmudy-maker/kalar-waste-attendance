// lib/services/duty_review.dart
//
// 👁 پێداچوونەوەی هاتن: سێرڤەر ئەو هاتنانە دەدۆزێتەوە کە شتێکیان نائاساییە (درەنگ، دوور، کورت،
// بێ شوێن، سێلفی…). هیچ لێبڕینێک خۆکار نییە؛ سەرپەرشتیار خۆی بڕیار دەدات.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';

/// یەک هۆکار. ناوی خانەکان هەمان کلیلی کورتی سێرڤەرن (`_duty_issues`)
class ReviewIssue {
  const ReviewIssue(this.kind, {this.n = 0, this.of = 0, this.reason = '', this.at, this.byPhoneClock = false});

  /// mock | face | far | refused | mock_try | no_photo | late | short | lost | no_place | gap | live | sent_late | missed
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

  static ReviewIssue fromMap(Map m) => ReviewIssue(
        '${m['k']}',
        n: (m['n'] as num?)?.toInt() ?? 0,
        of: (m['of'] as num?)?.toInt() ?? 0,
        reason: '${m['r'] ?? ''}',
        at: DateTime.tryParse('${m['at'] ?? ''}')?.toLocal(),
        byPhoneClock: m['dev'] == true,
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
  const PhoneReady({this.people = 0, this.ready = 0, this.noPhone = 0, this.noAccount = 0, this.noLogin = 0, this.noPhoto = 0});

  final int people, ready, noPhone, noAccount, noLogin, noPhoto;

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
    );
  }
}

class DutyReviewApi {
  DutyReviewApi._();

  /// بۆ تاقیکردنەوە دەگۆڕدرێن
  static Future<List<ReviewItem>> Function(DateTime from, DateTime to) load = _load;
  static Future<String> Function({required int workerId, required String shift, required DateTime date, String? verdict})
      set = _set;
  static Future<PhoneReady?> Function([String? team]) ready = _ready;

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

  static String message(String r) => switch (r) {
        'ok' => 'تۆمار کرا ✅',
        'closed' => 'ئەو مانگە داخراوە 🔒؛ سەرەتا لە «ڕاپۆرتی مانگ» بیکەرەوە',
        'leave' => 'ئەو ڕۆژە لە مۆڵەتدایە؛ سەرەتا مۆڵەتەکە لاببە',
        'forbidden' => 'تەنها سەرپەرشتیار دەتوانێت',
        _ => 'نەکرا. لیستەکە نوێ بکەرەوە و دووبارە هەوڵ بدە.',
      };
}
