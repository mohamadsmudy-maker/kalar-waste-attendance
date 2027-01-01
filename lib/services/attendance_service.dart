// lib/services/attendance_service.dart
//
// 🧹 ئامادەبوونی کرێکارانی ژینگەپارێزی کەلار (supabase/migrations/20261122000000_attendance.sql)
//
// چاودێر: لیستی کرێکارانی تیمی خۆی دەبینێت، ئامادەنەبوونەکان نیشانە دەکات و دەینێرێت.
// سەرپەرشتیار: پەسەندکردنی داواکاری، مووچە، لێبڕین/ئیزافی و ڕاپۆرتی مانگانە.
import 'dart:async' show TimeoutException;

import 'package:flutter/foundation.dart' show Uint8List;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'digits.dart';
import 'duty_service.dart' show WorkerShift;
import 'offline_cache.dart';
import 'once.dart';
import 'outbox.dart';
import 'payroll_excel.dart' show PayrollRow;
import 'server_clock.dart';

/// تیمێک (سەر جادە، ناوبازاڕ، سەیارەی کابیسە)
class AttTeam {
  const AttTeam({
    required this.key,
    required this.name,
    this.sort = 0,
    this.worksTogether = false,
    this.detailedTracking = true,
    this.selfAttendance = false,
    this.phoneAuto = false,
    this.fridayFrom,
    this.fridayTo,
  });

  /// 🕌 لەم ڕۆژەوە هەینی کار دەکات (null = هەینی پشووە)، تا [fridayTo] ئەگەر کوژێنرابێتەوە
  final DateTime? fridayFrom;
  final DateTime? fridayTo;

  /// ئێستا سویچی «هەینی کار دەکات» هەڵکراوە؟
  bool get worksFridays => fridayFrom != null && fridayTo == null;

  /// ئەم ڕۆژە هەینییە و ئەم تیمە کار دەکات: هەر کەسێک ئامادە بێت یەک ڕۆژی ئیزافی وەردەگرێت.
  /// هەمان یاسای سێرڤەر (friday_work): لە سەرەتای ئەو مانگەوەی هەڵکراوە.
  bool fridayWork(DateTime day) {
    final from = fridayFrom, to = fridayTo;
    if (day.weekday != DateTime.friday || from == null) return false;
    final d = DateTime(day.year, day.month, day.day);
    return !d.isBefore(DateTime(from.year, from.month)) && (to == null || !d.isAfter(to));
  }

  /// 🛣 ڕێڕەوی ورد بۆ کرێکارانی ئەم تیمە
  final bool detailedTracking;

  /// 🚦 قۆناغی ٢ (پایلۆت) بۆ ئەم تیمە: کرێکارەکانی خۆیان دوگمەی کار دادەگرن
  final bool selfAttendance;

  /// 📱 ئامادەبوونی خۆکار تەنها بۆ ئەم تیمە (سویچی هەمووان جیایە)
  final bool phoneAuto;

  final String key;
  final String name;
  final int sort;

  /// کرێکارەکانی بەیەکەوە کار دەکەن (وەک کابیسە)؛ لە «دوو مۆبایل پێکەوە» دەردەهێنرێن
  final bool worksTogether;

  factory AttTeam.fromMap(Map<String, dynamic> m) => AttTeam(
    key: '${m['key']}',
    name: '${m['name'] ?? m['key']}',
    sort: (m['sort'] as num?)?.toInt() ?? 0,
    worksTogether: m['works_together'] == true,
    detailedTracking: m['detailed_tracking'] != false,
    selfAttendance: m['self_attendance'] == true,
    phoneAuto: m['phone_auto'] == true,
    fridayFrom: DateTime.tryParse('${m['friday_from'] ?? ''}'),
    fridayTo: DateTime.tryParse('${m['friday_to'] ?? ''}'),
  );
}

/// ڕیزێک لە خشتەی ئامادەنەبوونی هەموو کرێکاران (کرێکار × شەفت)
class MonthGridRow {
  const MonthGridRow({
    required this.workerId,
    required this.name,
    required this.team,
    required this.shift,
    required this.codes,
    this.early = const {},
    this.job = 'worker',
    this.title = '',
    this.borrowedFrom,
  });

  /// ناوی تیمی خۆی، ئەگەر ئەم ڕیزە لە لیستی تیمێکی تردایە (وەک جێگرەوە لێرە کاری کردووە).
  /// ئەوکاتە [codes] تەنها ئەو ڕۆژانەیە کە لەم تیمە بووە.
  final String? borrowedFrom;

  /// worker | driver | supervisor ، و ناونیشانی کار (بۆ نموونە «شۆفێر گسک»)
  final String job;
  final String title;

  final int workerId;
  final String name;
  final String team;
  final String shift;

  /// یەک پیت بۆ هەر ڕۆژێک: P ئامادە، A ئامادەنەبوون، L مۆڵەت، T لە تیمێکی تر، - تۆمار نییە
  final String codes;

  /// ئەو ڕۆژانەی زوو ڕۆیشتووە (ژمارەی ڕۆژ)
  final Set<int> early;

  String code(int day) => day >= 1 && day <= codes.length ? codes[day - 1] : '-';
  int count(String c) => c.allMatches(codes).length;

  factory MonthGridRow.fromMap(Map<String, dynamic> m) => MonthGridRow(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team']}',
    shift: '${m['shift']}',
    codes: '${m['codes'] ?? ''}',
    early: {for (final d in (m['early'] as List? ?? const [])) (d as num).toInt()},
    job: '${m['job'] ?? 'worker'}',
    title: '${m['title'] ?? ''}',
    borrowedFrom: m['borrowed_from'] as String?,
  );
}

/// دۆخی ڕۆژێک لە ڕۆژژمێری کرێکارێک
class DayStatus {
  const DayStatus({
    required this.day,
    required this.shift,
    required this.status,
    this.startedAt,
    this.endedEarly = false,
    this.endReason,
  });

  final DateTime day;
  final String shift;

  /// present | absent | leave | none
  final String status;
  final DateTime? startedAt;
  final bool endedEarly;
  final String? endReason;

  /// هەینییەک کە دۆخەکەی لە شەممەی دواترەوە هاتووە: هات ← ئامادە، نەهات ← ئامادەنەبوون
  bool get bySaturday => endReason == 'saturday';

  String get saturdayNote => status == 'absent' ? 'شەممەی دوای نەهات' : 'شەممەی دوای هات';

  factory DayStatus.fromMap(Map<String, dynamic> m) => DayStatus(
    day: DateTime.parse('${m['day']}'),
    shift: '${m['shift']}',
    status: '${m['status'] ?? 'none'}',
    startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
    endedEarly: m['ended_early'] == true,
    endReason: m['end_reason'] as String?,
  );
}

/// شەفت (بەیانیان / ئێواران). کاتەکان بۆ هەر تیمێک جیان: [TeamHours].
class AttShift {
  const AttShift({required this.key, required this.name, this.sort = 0});

  final String key;
  final String name;
  final int sort;

  factory AttShift.fromMap(Map<String, dynamic> m) =>
      AttShift(key: '${m['key']}', name: '${m['name'] ?? m['key']}', sort: (m['sort'] as num?)?.toInt() ?? 0);
}

/// کاتەکانی تیمێک لە شەفتێکدا ("05:30"، یان بەتاڵ)
class TeamHours {
  const TeamHours({this.start = '', this.end = '', this.deadline = ''});

  /// کاتی کار
  final String start;
  final String end;

  /// دوایین کاتی ناردنی ئامادەنەبوون؛ بەتاڵ = تا کۆتایی ڕۆژ
  final String deadline;

  TeamHours copyWith({String? start, String? end, String? deadline}) =>
      TeamHours(start: start ?? this.start, end: end ?? this.end, deadline: deadline ?? this.deadline);
}

/// کرێکارێک لە لیستی ئەمڕۆ. [present] null = هێشتا نەنێردراوە.
class AttRosterEntry {
  const AttRosterEntry({
    required this.workerId,
    required this.name,
    this.phone = '',
    this.present,
    this.startedAt,
    this.onLeave = false,
    this.hasPhone = true,
    this.endedEarlyAt,
    this.endReason,
    this.borrowedFrom,
    this.lentTo,
    this.replacesName,
    this.replacesId,
    this.assignmentId,
    this.absentNote,
    this.job = 'worker',
    this.phoneState,
    this.startedBy,
    this.startUntil,
  });

  final int workerId;
  final String name;
  final String phone;
  final bool? present;

  /// هۆکاری ئامادەنەبوون (بۆ نموونە «زوو ڕۆیشتەوە — نەخۆش بوو»)
  final String? absentNote;

  /// worker | driver | supervisor (سێرڤەری کۆن: هەمیشە worker)
  final String job;
  bool get isDriver => job == 'driver';

  /// جێگرەوە: ئەمڕۆ لە تیمێکی ترەوە هاتووە بۆ ئەم تیمە (ناوی تیمی خۆی)
  final String? borrowedFrom;

  /// ئەمڕۆ گوازراوەتەوە بۆ تیمێکی تر (ناوی ئەو تیمە) — لێرە ئامادەنەبوون نییە
  final String? lentTo;

  /// لە شوێنی کێ کار دەکات
  final String? replacesName;

  /// ژمارەی ئەو کەسە: دوو کەس لەوانەیە هەمان ناویان هەبێت (null = سێرڤەری کۆن)
  final int? replacesId;

  /// ژمارەی گواستنەوەکە (بۆ هەڵوەشاندنەوە)؛ null = هێشتا نەگەیشتووەتە سێرڤەر
  final int? assignmentId;

  bool get isBorrowed => borrowedFrom != null;
  bool get isLent => lentTo != null;

  /// 🔁 ئەم جێگرەوەیە لە شوێنی [w] دانراوە؟
  bool replaces(AttRosterEntry w) =>
      isBorrowed &&
      w.workerId != workerId &&
      (replacesId != null ? replacesId == w.workerId : replacesName != null && replacesName == w.name);

  /// کەی دەوامی دەست پێکرد: خۆی، یان [startedBy] بە مۆبایلی خۆی بۆی کردووە
  final DateTime? startedAt;

  /// 🤝 کێ بە مۆبایلی خۆی دەستی پێکردووە (null = خۆی)
  final String? startedBy;

  /// ⏰ ئەمڕۆ: دوا کاتی دەستپێکردن (null = سنووری نییە: یاسا کوژاوەیە، دەستی پێکردووە، مۆڵەتی هەیە…)
  final DateTime? startUntil;

  /// دەستی پێ نەکردووە و کاتەکەی تەواو بووە
  bool startClosed(DateTime now) => startedAt == null && startUntil != null && now.isAfter(startUntil!);

  /// مۆڵەتی پەسەندکراوی هەیە (ئامادەنەبوون نییە)
  final bool onLeave;

  /// قۆناغی ١: مۆبایلی هەیە؟ قۆناغی ٢: خۆی دەستپێکردن تۆمار دەکات؟ (ئەگەر نا، لە لیستی چاودێردایە)
  final bool hasPhone;

  /// بۆچی لە لیستی چاودێردایە: no_phone | no_account | no_login | no_photo | new_phone | ready؛ null = نەزانراو
  final String? phoneState;

  /// کاری پێش کات جێهێشتووە: کەی و بۆچی (sick | personal | other)
  final DateTime? endedEarlyAt;
  final String? endReason;

  factory AttRosterEntry.fromMap(Map<String, dynamic> m) => AttRosterEntry(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    phone: '${m['phone'] ?? ''}',
    present: m['present'] as bool?,
    startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
    onLeave: m['on_leave'] == true,
    hasPhone: m['has_phone'] != false,
    endedEarlyAt: DateTime.tryParse('${m['ended_early_at'] ?? ''}')?.toLocal(),
    endReason: m['end_reason'] as String?,
    borrowedFrom: m['borrowed_from'] as String?,
    lentTo: m['lent_to'] as String?,
    replacesName: m['replaces_name'] as String?,
    replacesId: (m['replaces_id'] as num?)?.toInt(),
    assignmentId: (m['assignment_id'] as num?)?.toInt(),
    absentNote: m['absent_note'] as String?,
    job: '${m['job'] ?? 'worker'}',
    phoneState: m['phone_state'] as String?,
    startedBy: m['started_by'] as String?,
    startUntil: DateTime.tryParse('${m['start_until'] ?? ''}')?.toLocal(),
  );

  /// هەمان کەس، ئێستا بە دەست وەک ئامادە تۆمار کراوە
  AttRosterEntry asPresent() => _with(present: true);

  /// هەمان کەس، ئێستا بە مۆبایلی کەسێکی تر دەستی پێکرد
  AttRosterEntry asStarted(DateTime at, String? by) => _with(present: present, startedAt: at, startedBy: by);

  AttRosterEntry _with({required bool? present, DateTime? startedAt, String? startedBy}) => AttRosterEntry(
    workerId: workerId,
    name: name,
    phone: phone,
    present: present,
    startedAt: startedAt ?? this.startedAt,
    startedBy: startedBy ?? this.startedBy,
    onLeave: onLeave,
    hasPhone: hasPhone,
    endedEarlyAt: endedEarlyAt,
    endReason: endReason,
    borrowedFrom: borrowedFrom,
    lentTo: lentTo,
    replacesName: replacesName,
    replacesId: replacesId,
    assignmentId: assignmentId,
    absentNote: present == true ? null : absentNote,
    job: job,
    phoneState: phoneState,
  );

  /// 📴 کرێکاری ئەم تیمە: گواستنەوەکەی بۆ [to] هێشتا لەم مۆبایلەدایە (null = گەڕێنرایەوە بۆ تیمی خۆی)
  AttRosterEntry asLent(String? to) => AttRosterEntry(
    workerId: workerId,
    name: name,
    phone: phone,
    onLeave: onLeave,
    hasPhone: hasPhone,
    lentTo: to,
    job: job,
    phoneState: phoneState,
    startUntil: startUntil,
  );
}

/// 🔁 جێگرەوەیان هەیە، بەڵام خۆیان «ئامادە» تۆمار کراون: ڕۆژەکە بۆ هەردووکیان دەژمێردرێت
List<AttRosterEntry> replacedButPresent(List<AttRosterEntry> roster) => [
  for (final w in roster)
    if (w.present == true && !w.onLeave && !w.isLent && roster.any((r) => r.present != false && r.replaces(w))) w,
];

/// 📋 دۆخی ئەمڕۆی کرێکار بۆ شەفتێک
class TodayStatus {
  const TodayStatus({
    required this.shift,
    required this.shiftName,
    required this.status,
    this.note,
    this.startedAt,
    this.startedBy = '',
  });

  final String shift;
  final String shiftName;

  /// present | absent | leave | pending
  final String status;
  final String? note;

  /// دەوامی ئەمڕۆ لە سێرڤەر؛ [startedBy]: ناوی ئەوەی بە مۆبایلی خۆی بۆی دەستی پێکردووە (بەتاڵ = خۆی)
  final DateTime? startedAt;
  final String startedBy;

  factory TodayStatus.fromMap(Map<String, dynamic> m) => TodayStatus(
        shift: '${m['shift']}',
        shiftName: '${m['shift_name'] ?? m['shift']}',
        status: '${m['status'] ?? 'pending'}',
        note: m['note'] as String?,
        startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
        startedBy: '${m['started_by'] ?? ''}',
      );
}

/// 🔔 ئاگاداریی کرێکار: ڕۆژێک کە ئامادەنەبوون دراوە یان لێبڕین کراوە
class WorkerNotice {
  const WorkerNotice({
    required this.kind,
    required this.date,
    required this.title,
    required this.at,
    this.shiftName,
    this.amount,
  });

  /// `absent` | `fine` | `item` (کەرەستەی پێدراو) | `item_return` (گەڕێنراوە بۆ مەخزەن)
  final String kind;
  final DateTime date;
  final String title;
  final String? shiftName;
  final num? amount;
  final DateTime at;

  bool get isFine => kind == 'fine';
  bool get isItem => kind == 'item' || kind == 'item_return';

  /// ناسنامەی یەکتا بۆ «بینراوە/نەبینراوە»
  String get key => '$kind|${AttendanceService.ymd(date)}|$title|${at.toIso8601String()}';

  /// دێڕێک بۆ ئاگادارکردنەوەی مۆبایل
  String get line => isItem
      ? '${kind == 'item' ? 'پێت درا' : 'گەڕێنرایەوە'}: $title'
      : isFine
      ? 'لێبڕین ${AttendanceService.ymd(date)}: $title${amount == null ? '' : ' (${AttendanceService.money(amount!)})'}'
      : 'ئامادەنەبوون ${AttendanceService.ymd(date)}${shiftName == null ? '' : ' — $shiftName'}${title == 'ئامادەنەبوون' ? '' : ': $title'}';

  factory WorkerNotice.fromMap(Map<String, dynamic> m) => WorkerNotice(
        kind: '${m['kind']}',
        date: DateTime.parse('${m['work_date']}'),
        title: '${m['title'] ?? ''}',
        shiftName: m['shift_name'] as String?,
        amount: m['amount'] as num?,
        at: DateTime.tryParse('${m['at'] ?? ''}')?.toLocal() ?? DateTime.now(),
      );
}

/// کرێکارێکی تیمێکی تر کە دەتوانێت ببێتە جێگرەوە
class AvailableWorker {
  const AvailableWorker({
    required this.workerId,
    required this.name,
    required this.team,
    this.teamName = '',
    this.hasPhone = true,
    this.startedAt,
    this.marked,
  });

  final int workerId;
  final String name;
  final String team;
  final String teamName;
  final bool hasPhone;

  /// لە لیستە نێردراوەکەی تیمی خۆیدا: ئامادە / ئامادەنەبوو (null = هێشتا نەنێردراوە)
  final bool? marked;

  /// ئەمڕۆ دەوامی دەست پێکردووە (واتە هاتووە)
  final DateTime? startedAt;

  factory AvailableWorker.fromMap(Map<String, dynamic> m) => AvailableWorker(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team'] ?? ''}',
    teamName: '${m['team_name'] ?? m['team'] ?? ''}',
    hasPhone: m['has_phone'] != false,
    startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
    marked: m['marked'] as bool?,
  );
}

/// جۆرەکانی مۆڵەت و هۆکاری جێهێشتنی کار
const leaveKinds = {'sick': 'نەخۆشی', 'personal': 'کاری تایبەت', 'other': 'هی تر'};
const endReasons = {'sick': 'نەخۆشی', 'personal': 'کاری تایبەت', 'other': 'هۆکاری تر'};

/// مۆڵەتێک
class Leave {
  const Leave({
    required this.id,
    required this.workerId,
    required this.from,
    required this.to,
    required this.kind,
    required this.status,
    this.shift,
    this.note = '',
    this.workerName = '',
    this.team = '',
    this.requestedByName = '',
    this.reviewedBy = '',
    this.reviewNote = '',
    this.createdAt,
    this.extra = false,
    this.checkedBy = '',
    this.checkNote = '',
  });

  final int id;
  final int workerId;
  final DateTime from;
  final DateTime to;
  final String? shift;

  /// sick | personal | other
  final String kind;

  /// waiting (چاوەڕێی چاودێر) | pending (چاوەڕێی سەرپەرشتیار) | approved | rejected | cancelled
  final String status;
  final String note;
  final String workerName;
  final String team;
  final String requestedByName;
  final String reviewedBy;
  final String reviewNote;
  final DateTime? createdAt;

  /// زیادە لە سنووری مانگ: تەنها سەرپەرشتیار، بە هۆکارەوە
  final bool extra;

  /// چاودێرێک کە ناردی بۆ سەرپەرشتیار
  final String checkedBy;
  final String checkNote;

  /// چاوەڕێی بڕیارە (چاودێر یان سەرپەرشتیار)
  bool get open => status == 'waiting' || status == 'pending';

  int get days => to.difference(from).inDays + 1;
  String get kindName => leaveKinds[kind] ?? kind;

  factory Leave.fromMap(Map<String, dynamic> m) {
    final w = m['workers'];
    return Leave(
      id: (m['id'] as num).toInt(),
      workerId: (m['worker_id'] as num).toInt(),
      from: DateTime.parse('${m['from_date']}'),
      to: DateTime.parse('${m['to_date']}'),
      shift: m['shift'] as String?,
      kind: '${m['kind']}',
      status: '${m['status']}',
      note: '${m['note'] ?? ''}',
      workerName: w is Map ? '${w['name'] ?? ''}' : '',
      team: w is Map ? '${w['team'] ?? ''}' : '',
      requestedByName: '${m['requested_by_name'] ?? ''}',
      reviewedBy: '${m['reviewed_by'] ?? ''}',
      reviewNote: '${m['review_note'] ?? ''}',
      createdAt: DateTime.tryParse('${m['created_at'] ?? ''}')?.toLocal(),
      extra: m['extra'] == true,
      checkedBy: '${m['checked_by'] ?? ''}',
      checkNote: '${m['check_note'] ?? ''}',
    );
  }
}

/// دۆخی ناردنی ئەمڕۆ بەپێی کاتی سێرڤەر
class AttStatus {
  const AttStatus({
    required this.date,
    this.now = '',
    this.deadline = '',
    this.open = true,
    this.submittedAt,
    this.absentCount = 0,
    this.totalCount = 0,
    this.restDay,
    this.submittedBy,
    this.receivedAt,
    this.deviceTime = false,
  });

  /// کێ لیستەکەی نارد
  final String? submittedBy;

  /// 📴 بێ ئینتەرنێت نێردرابوو و ئەم کاتە گەیشت (null = ڕاستەوخۆ نێردرا)
  final DateTime? receivedAt;

  /// کاتی ناردنەکە لە مۆبایلەوەیە، نەک لە سێرڤەر
  final bool deviceTime;

  /// بێ ئینتەرنێت: دۆخی هەڵگیراو بۆ ئێستا؛ کراوە/داخراو بەپێی کۆتا کات حساب دەکرێتەوە
  AttStatus offlineAt(DateTime t, {required bool sameDay}) {
    final hm = '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
    return AttStatus(
      date: DateTime(t.year, t.month, t.day),
      now: hm,
      deadline: deadline,
      open: deadline.isEmpty || hm.compareTo(deadline) <= 0,
      submittedAt: sameDay ? submittedAt : null,
      absentCount: sameDay ? absentCount : 0,
      totalCount: sameDay ? totalCount : 0,
      restDay: sameDay ? restDay : null,
      submittedBy: sameDay ? submittedBy : null,
      receivedAt: sameDay ? receivedAt : null,
      deviceTime: sameDay && deviceTime,
    );
  }

  /// 📶 لەم مۆبایلەوە نێردرا، بەڵام ئینتەرنێت پێش نوێبوونەوەی دۆخەکە نەما ([AttendanceService.sentHere])
  AttStatus sentAt(DateTime at, {required int absent, required int total}) => AttStatus(
    date: date,
    now: now,
    deadline: deadline,
    open: open,
    submittedAt: at,
    absentCount: absent,
    totalCount: total,
    restDay: restDay,
  );

  /// ئەمڕۆ پشووە؟ «هەینی» یان ناوی پشووە فەرمییەکە
  final String? restDay;

  final DateTime date;
  final String now;
  final String deadline;
  final bool open;
  final DateTime? submittedAt;
  final int absentCount;
  final int totalCount;

  bool get submitted => submittedAt != null;

  factory AttStatus.fromMap(Map<String, dynamic> m) => AttStatus(
    date: DateTime.tryParse('${m['date']}') ?? DateTime.now(),
    now: '${m['now'] ?? ''}',
    deadline: '${m['deadline'] ?? ''}',
    open: m['open'] != false,
    submittedAt: DateTime.tryParse('${m['submitted_at'] ?? ''}')?.toLocal(),
    absentCount: (m['absent_count'] as num?)?.toInt() ?? 0,
    totalCount: (m['total_count'] as num?)?.toInt() ?? 0,
    restDay: m['rest_day'] as String?,
    submittedBy: m['submitted_by'] as String?,
    receivedAt: DateTime.tryParse('${m['received_at'] ?? ''}')?.toLocal(),
    deviceTime: m['device_time'] == true,
  );
}

/// تۆمارێکی گۆڕانکاری
class AuditEntry {
  const AuditEntry({required this.id, required this.at, required this.tbl, required this.action, required this.summary,
      this.actorName = '', this.workerId});

  final int id;
  final DateTime at;
  final String tbl;

  /// insert | update | delete
  final String action;
  final String summary;
  final String actorName;
  final int? workerId;

  factory AuditEntry.fromMap(Map<String, dynamic> m) => AuditEntry(
    id: (m['id'] as num).toInt(),
    at: DateTime.parse('${m['at']}').toLocal(),
    tbl: '${m['tbl']}',
    action: '${m['action']}',
    summary: '${m['summary'] ?? ''}',
    actorName: '${m['actor_name'] ?? 'سیستەم'}',
    workerId: (m['worker_id'] as num?)?.toInt(),
  );
}

/// پشوویەکی فەرمی
class Holiday {
  const Holiday(this.day, this.name);

  final DateTime day;
  final String name;

  factory Holiday.fromMap(Map<String, dynamic> m) => Holiday(DateTime.parse('${m['day']}'), '${m['name'] ?? ''}');
}

/// شەفت و مووچەی مانگانەی کرێکارێک
class AttShiftSalary {
  const AttShiftSalary(this.shift, this.salary, {this.team, this.currency = 'IQD'});

  final String shift;
  final num salary;

  /// IQD | USD — دۆلار بە نرخی هەر مانگێک دەکرێتە دینار
  final String currency;
  bool get isUsd => currency == 'USD';

  /// «400,000 د.» یان «300 \$»
  String get label => isUsd ? '${AttendanceService.money(salary)}\u00A0\$' : '${AttendanceService.money(salary)}\u00A0د.';

  /// تیمی ئەم شەفتە ئەگەر جیاواز بێت لە تیمی سەرەکی (null = هەمان تیم)
  final String? team;

  Map<String, dynamic> toJson() => {'shift': shift, 'salary': salary};
}

/// کرێکار بە شەفت و مووچەکانییەوە (بۆ سەرپەرشتیار)
class AttWorker {
  const AttWorker({
    required this.id,
    required this.team,
    required this.name,
    this.phone = '',
    this.note = '',
    this.active = true,
    this.shifts = const [],
    this.job = 'worker',
    this.photo,
    this.hireDate,
    this.faceRef,
    this.faceStatus = 'none',
    this.hasPhone = true,
    this.foreignWorker = false,
    this.title = '',
    this.foodAllowance = 0,
    this.payrollGroup = '',
    this.payMode = 'attendance',
  });

  /// attendance (بە پێی ڕۆژانی کار) | fixed (جێگیر، لێبڕین/ئیزافی هەیە) | locked (جێگیری تەواو)
  final String payMode;

  /// دەرماڵەی خواردنی مانگانە (دینار)
  final num foodAllowance;

  /// پەڕەی تایبەت لە لیستی مووچەدا (بۆ نموونە «شارەوانی»)؛ بەتاڵ = ئاسایی
  final String payrollGroup;

  /// کرێکاری بیانی (لە لیستی مووچەدا پەڕەی جیا)
  final bool foreignWorker;

  /// ناونیشانی کار لە لیستی مووچەدا (بۆ نموونە «ژمێریار»)
  final String title;

  final int id;
  final String team;
  final String name;
  final String phone;
  final String note;
  final bool active;
  final List<AttShiftSalary> shifts;

  /// `worker` (کرێکار)، `driver` (شۆفێر) یان `supervisor` (چاودێر)
  final String job;

  /// وێنەی پرۆفایل لە Storage (worker_docs)
  final String? photo;
  final DateTime? hireDate;

  /// وێنەی سەرەکی بۆ بەراوردکردن و دۆخەکەی: none | pending | approved | rejected
  final String? faceRef;
  final String faceStatus;

  /// مۆبایلی هەیە؟ (کرێکاری بەتەمەن بێ مۆبایل: چاودێر بە دەست تۆماری دەکات)
  final bool hasPhone;

  bool get isDriver => job == 'driver';
  bool get isSupervisor => job == 'supervisor';
  String get jobName => jobNames[job] ?? 'کرێکار';

  factory AttWorker.fromMap(Map<String, dynamic> m) => AttWorker(
    id: (m['id'] as num).toInt(),
    team: '${m['team']}',
    name: '${m['name'] ?? ''}',
    phone: '${m['phone'] ?? ''}',
    note: '${m['note'] ?? ''}',
    active: m['active'] != false,
    job: '${m['job'] ?? 'worker'}',
    photo: m['photo'] as String?,
    hireDate: DateTime.tryParse('${m['hire_date'] ?? ''}'),
    faceRef: m['face_ref'] as String?,
    faceStatus: '${m['face_status'] ?? 'none'}',
    hasPhone: m['has_phone'] != false,
    foreignWorker: m['foreign_worker'] == true,
    title: '${m['title'] ?? ''}',
    foodAllowance: (m['food_allowance'] as num?) ?? 0,
    payrollGroup: '${m['payroll_group'] ?? ''}',
    payMode: '${m['pay_mode'] ?? 'attendance'}',
    shifts: [
      for (final s in (m['worker_shifts'] as List? ?? const []))
        AttShiftSalary('${(s as Map)['shift']}', (s['monthly_salary'] as num?) ?? 0,
            team: s['team'] as String?, currency: '${s['currency'] ?? 'IQD'}'),
    ],
  );
}

/// شێوەکانی مووچە
const payModes = {
  'attendance': 'بە پێی ڕۆژانی کار',
  'fixed': 'جێگیر (لێبڕین و ئیزافی هەیە)',
  'locked': 'جێگیری تەواو (هیچ ناگۆڕێت)',
};

/// پیشەکان
const jobNames = {'worker': 'کرێکار', 'driver': 'شۆفێر', 'supervisor': 'چاودێر', 'staff': 'ستاف'};

/// زانیاری هەستیاری کرێکار (تەنها سەرپەرشتیار و خودی کرێکار)
class WorkerPrivate {
  const WorkerPrivate({
    this.nationalId = '',
    this.birthDate,
    this.address = '',
    this.emergencyName = '',
    this.emergencyPhone = '',
    this.extra = const [],
  });

  final String nationalId;
  final DateTime? birthDate;
  final String address;
  final String emergencyName;
  final String emergencyPhone;

  /// خانەی زیادە: (ناونیشان، نرخ)
  final List<(String, String)> extra;

  factory WorkerPrivate.fromMap(Map<String, dynamic> m) => WorkerPrivate(
    nationalId: '${m['national_id'] ?? ''}',
    birthDate: DateTime.tryParse('${m['birth_date'] ?? ''}'),
    address: '${m['address'] ?? ''}',
    emergencyName: '${m['emergency_name'] ?? ''}',
    emergencyPhone: '${m['emergency_phone'] ?? ''}',
    extra: [for (final e in (m['extra'] as List? ?? const [])) ('${(e as Map)['label'] ?? ''}', '${e['value'] ?? ''}')],
  );

  Map<String, dynamic> toRow(int workerId) {
    String? t(String v) => v.trim().isEmpty ? null : v.trim();
    return {
      'worker_id': workerId,
      'national_id': t(nationalId),
      'birth_date': birthDate == null ? null : AttendanceService.ymd(birthDate!),
      'address': t(address),
      'emergency_name': t(emergencyName),
      'emergency_phone': t(emergencyPhone),
      'extra': [
        for (final (l, v) in extra)
          if (l.trim().isNotEmpty || v.trim().isNotEmpty) {'label': l.trim(), 'value': v.trim()},
      ],
      'updated_at': DateTime.now().toUtc().toIso8601String(),
    };
  }
}

/// بەڵگەنامەیەکی کرێکار (کارتی نیشتمانی، بڕوانامە، ...)
class WorkerDocument {
  const WorkerDocument({
    required this.id,
    required this.title,
    required this.path,
    this.createdAt,
    this.relation = '',
    this.person = '',
    this.expiresOn,
  });

  final String id;
  final String title;
  final String path;
  final DateTime? createdAt;

  /// ⏰ کاتی بەسەرچوون (مۆڵەتی شۆفێری، کارتی نیشتەجێبوون…)
  final DateTime? expiresOn;

  /// 👪 خاوەنی بەڵگەنامەکە: '' = کرێکار خۆی، یان spouse | child | father | mother | other
  final String relation;

  /// ناوی ئەو کەسە (بۆ کرێکار خۆی بەتاڵە)
  final String person;

  /// پەیوەندییەکان بە ڕیز (بۆ هەڵبژاردن و ڕیزکردن)
  static const relations = {'': 'خۆی', 'spouse': 'هاوسەر', 'child': 'منداڵ', 'father': 'باوک', 'mother': 'دایک', 'other': 'تر'};

  /// کلیلی خاوەن بۆ کۆکردنەوە: «child|سارا»
  String get ownerKey => relation.isEmpty ? '' : '$relation|${person.trim()}';

  /// «منداڵ: سارا»
  String get ownerLabel => relation.isEmpty ? 'خۆی' : '${relations[relation] ?? relation}: ${person.trim()}';

  factory WorkerDocument.fromMap(Map<String, dynamic> m) => WorkerDocument(
    id: '${m['id']}',
    title: '${m['title'] ?? ''}',
    path: '${m['path']}',
    createdAt: DateTime.tryParse('${m['created_at'] ?? ''}')?.toLocal(),
    relation: '${m['relation'] ?? ''}',
    person: '${m['person'] ?? ''}',
    expiresOn: m['expires_on'] == null ? null : DateTime.tryParse('${m['expires_on']}'),
  );
}

/// داواکاری زیادکردن یان لابردنی کرێکار
/// ✏️ داوای چاککردنی ئامادەبوون
class AttCorrection {
  AttCorrection({
    required this.id,
    required this.workerId,
    required this.name,
    required this.team,
    required this.teamName,
    required this.shift,
    required this.shiftName,
    required this.date,
    required this.present,
    required this.currentPresent,
    required this.reason,
    required this.status,
    required this.requestedByName,
    required this.createdAt,
    this.reviewNote = '',
  });

  final int id;
  final int workerId;
  final String name;
  final String team;
  final String teamName;
  final String shift;
  final String shiftName;
  final DateTime date;

  /// دۆخی داواکراو
  final bool present;

  /// دۆخی ئێستای تۆمارکراو (null = هیچ تۆمار نەکراوە)
  final bool? currentPresent;
  final String reason;
  final String status;
  final String requestedByName;
  final DateTime createdAt;
  final String reviewNote;

  factory AttCorrection.fromMap(Map<String, dynamic> m) => AttCorrection(
        id: (m['id'] as num).toInt(),
        workerId: (m['worker_id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        team: '${m['team'] ?? ''}',
        teamName: '${m['team_name'] ?? m['team'] ?? ''}',
        shift: '${m['shift'] ?? ''}',
        shiftName: '${m['shift_name'] ?? m['shift'] ?? ''}',
        date: DateTime.parse('${m['work_date']}'),
        present: m['present'] == true,
        currentPresent: m['current_present'] as bool?,
        reason: '${m['reason'] ?? ''}',
        status: '${m['status'] ?? 'pending'}',
        requestedByName: '${m['requested_by_name'] ?? ''}',
        createdAt: DateTime.tryParse('${m['created_at']}')?.toLocal() ?? DateTime.now(),
        reviewNote: '${m['review_note'] ?? ''}',
      );
}

class AttRequest {
  const AttRequest({
    required this.id,
    required this.team,
    required this.kind,
    this.workerId,
    this.name = '',
    this.workerName = '',
    this.phone = '',
    this.shifts = const [],
    this.reason = '',
    this.status = 'pending',
    this.requestedByName = '',
    this.createdAt,
    this.reviewNote = '',
  });

  final int id;
  final String team;

  /// `add` یان `remove`
  final String kind;
  final int? workerId;
  final String name;

  /// ناوی کرێکار بۆ داواکاری لابردن
  final String workerName;
  final String phone;
  final List<AttShiftSalary> shifts;
  final String reason;

  /// `pending` | `approved` | `rejected`
  final String status;
  final String requestedByName;
  final DateTime? createdAt;
  final String reviewNote;

  bool get isAdd => kind == 'add';
  String get displayName => isAdd ? name : (workerName.isNotEmpty ? workerName : name);

  factory AttRequest.fromMap(Map<String, dynamic> m) {
    final w = m['workers'];
    return AttRequest(
      id: (m['id'] as num).toInt(),
      team: '${m['team']}',
      kind: '${m['kind']}',
      workerId: (m['worker_id'] as num?)?.toInt(),
      name: '${m['name'] ?? ''}',
      workerName: w is Map ? '${w['name'] ?? ''}' : '',
      phone: '${m['phone'] ?? ''}',
      shifts: [
        for (final s in (m['shifts'] as List? ?? const []))
          AttShiftSalary('${(s as Map)['shift']}', (s['salary'] as num?) ?? 0),
      ],
      reason: '${m['reason'] ?? ''}',
      status: '${m['status'] ?? 'pending'}',
      requestedByName: '${m['requested_by_name'] ?? ''}',
      createdAt: DateTime.tryParse('${m['created_at'] ?? ''}')?.toLocal(),
      reviewNote: '${m['review_note'] ?? ''}',
    );
  }
}

/// لێبڕین یان ئیزافی کار
/// ڕۆژێکی بێ پارە: [absent] = چاودێر وەک ئامادەنەبوو تۆماری کرد؛ نا = هیچ ئامادەبوونێک تۆمار نەکراوە
class UnpaidDay {
  const UnpaidDay(this.day, this.shift, {this.absent = true, this.note = ''});

  final DateTime day;
  final String shift;
  final bool absent;
  final String note;
}

class AttAdjustment {
  const AttAdjustment({
    required this.id,
    required this.workerId,
    required this.kind,
    required this.amount,
    required this.date,
    this.shift,
    this.note = '',
    this.workerName = '',
    this.createdBy = '',
    this.reason = '',
    this.status = 'approved',
    this.days,
    this.photo,
    this.lat,
    this.lng,
    this.team = '',
  });

  /// 📷 بەڵگە: ڕێڕەوی وێنە (bucketی complaints) و شوێن
  final String? photo;
  final double? lat;
  final double? lng;
  final String team;
  bool get hasEvidence => photo != null || lat != null;

  /// pending (ئیزافیی چاودێر، چاوەڕوانی سەرپەرشتیار) | approved | rejected
  final String status;
  bool get isPending => status == 'pending';
  bool get isRejected => status == 'rejected';

  /// ئیزافی بە ڕۆژ (ئەگەر هەبێت)
  final num? days;

  final int id;
  final int workerId;

  /// ناوی هۆکاری لێبڕین لە لیستەکە (ئەگەر هەبێت)
  final String reason;

  /// `deduction` یان `overtime`
  final String kind;
  final num amount;
  final DateTime date;
  final String? shift;
  final String note;
  final String workerName;
  final String createdBy;

  bool get isOvertime => kind == 'overtime';

  /// هۆکار و تێبینی بە یەکەوە
  String get why => [if (reason.isNotEmpty) reason, if (note.isNotEmpty) note].join(' — ');

  factory AttAdjustment.fromMap(Map<String, dynamic> m) {
    final w = m['workers'];
    final r = m['fine_reasons'];
    return AttAdjustment(
      id: (m['id'] as num).toInt(),
      workerId: (m['worker_id'] as num).toInt(),
      kind: '${m['kind']}',
      amount: (m['amount'] as num?) ?? 0,
      date: DateTime.tryParse('${m['work_date']}') ?? DateTime.now(),
      shift: m['shift'] as String?,
      note: '${m['note'] ?? ''}',
      workerName: w is Map ? '${w['name'] ?? ''}' : '',
      createdBy: '${m['created_by_name'] ?? ''}',
      reason: r is Map ? '${r['title'] ?? ''}' : '',
      status: '${m['status'] ?? 'approved'}',
      days: m['days'] as num?,
      photo: m['photo'] as String?,
      lat: (m['lat'] as num?)?.toDouble(),
      lng: (m['lng'] as num?)?.toDouble(),
      team: w is Map ? '${w['team'] ?? ''}' : '',
    );
  }
}

/// هۆکارێکی لێبڕین و بڕەکەی (سەرپەرشتیار دیاری دەکات)
class FineReason {
  const FineReason({required this.id, required this.title, required this.amount, this.active = true});

  final int id;
  final String title;
  final num amount;
  final bool active;

  factory FineReason.fromMap(Map<String, dynamic> m) => FineReason(
    id: (m['id'] as num).toInt(),
    title: '${m['title'] ?? ''}',
    amount: (m['amount'] as num?) ?? 0,
    active: m['active'] != false,
  );
}

/// ڕیزێکی ڕاپۆرتی مانگانە (کرێکار × شەفت)
class AttReportRow {
  const AttReportRow({
    required this.workerId,
    required this.name,
    required this.team,
    required this.shift,
    this.active = true,
    this.salary = 0,
    this.daysPresent = 0,
    this.daysAbsent = 0,
    this.daysLeave = 0,
    this.absenceDeduction = 0,
    this.deductions = 0,
    this.overtime = 0,
    this.net = 0,
    this.workTitle,
    this.rate,
    this.paidDays,
    this.movedDays = 0,
    this.restDaysWorked = 0,
    this.inDollars = false,
  });

  /// مووچەکە بە دۆلارە (مانگی کراوە)؛ [net] هەر بە دینارە، بەڵام خڕ ناکرێتەوە
  final bool inDollars;

  /// هەینی (یان پشوو)ـی کارکراو: هەر یەکەیان یەک ڕۆژی ئیزافییە و لە [overtime]ـدایە
  final int restDaysWorked;

  final int workerId;
  final String name;
  final String team;
  final String shift;

  /// false = وازی هێناوە، یان ئەم شەفتەی نەماوە: ڕۆژەکانی تا کۆتایی مانگ لە لیستەکەدا دەمێننەوە
  final bool active;

  /// بەشی مووچەی ئەم ڕیزە (ڕیزی ئیشی شەفت: پارەی ئەو ڕۆژانە)
  final num salary;

  /// ناونیشانی ئیشی شەفت؛ null = ڕیزی بنەڕەتی
  final String? workTitle;

  /// مووچەی مانگانەی تەواو (بۆ مووچەی ڕۆژێک)
  final num? rate;
  final int? paidDays;

  /// ڕۆژانی ڕیزی بنەڕەتی کە لە شوێنی تر حساب کراون
  final int movedDays;

  bool get isShiftWork => workTitle != null;
  num get monthlyRate => rate ?? salary;
  final int daysPresent;
  final int daysAbsent;

  /// ڕۆژانی مۆڵەتی پەسەندکراو (لە مووچە نابڕدرێن)
  final int daysLeave;
  final num absenceDeduction;
  final num deductions;
  final num overtime;

  /// بە دینار، بۆ نزیکترین 250 خڕ کراوەتەوە (مووچەی دۆلاری نا)
  final num net;

  /// [absenceDeduction] تەنها جیاوازیی خڕکردنەوەی [net]ـە، نەک پارەی ڕۆژێکی نەهاتوو
  bool get onlyRounding => daysAbsent == 0 && absenceDeduction != 0 && absenceDeduction.abs() <= 250;

  factory AttReportRow.fromMap(Map<String, dynamic> m) => AttReportRow(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team']}',
    shift: '${m['shift']}',
    active: m['active'] != false,
    salary: (m['monthly_salary'] as num?) ?? 0,
    daysPresent: (m['days_present'] as num?)?.toInt() ?? 0,
    daysAbsent: (m['days_absent'] as num?)?.toInt() ?? 0,
    daysLeave: (m['days_leave'] as num?)?.toInt() ?? 0,
    absenceDeduction: (m['absence_deduction'] as num?) ?? 0,
    deductions: (m['deductions'] as num?) ?? 0,
    overtime: (m['overtime'] as num?) ?? 0,
    net: (m['net'] as num?) ?? 0,
    workTitle: m['work_title'] as String?,
    rate: m['rate'] as num?,
    paidDays: (m['paid_days'] as num?)?.toInt(),
    movedDays: (m['moved_days'] as num?)?.toInt() ?? 0,
    restDaysWorked: (m['rest_days_worked'] as num?)?.toInt() ?? 0,
    inDollars: m['salary_usd'] != null,
  );
}

/// ناردنی تیمێک بۆ ڕۆژێک (بۆ پشکنینی سەرپەرشتیار)
class AttSubmission {
  const AttSubmission({
    required this.team,
    required this.shift,
    required this.date,
    this.submittedAt,
    this.submittedBy = '',
    this.absentCount = 0,
    this.totalCount = 0,
    this.lat,
    this.lng,
    this.accuracy,
  });

  /// 📍 شوێنی چاودێر لە کاتی ناردن
  final double? lat;
  final double? lng;
  final double? accuracy;
  bool get hasLocation => lat != null && lng != null;
  String get mapUrl => 'https://www.google.com/maps/search/?api=1&query=$lat,$lng';

  final String team;
  final String shift;
  final DateTime date;
  final DateTime? submittedAt;
  final String submittedBy;
  final int absentCount;
  final int totalCount;

  factory AttSubmission.fromMap(Map<String, dynamic> m) => AttSubmission(
    team: '${m['team']}',
    shift: '${m['shift']}',
    date: DateTime.tryParse('${m['work_date']}') ?? DateTime.now(),
    submittedAt: DateTime.tryParse('${m['submitted_at'] ?? ''}')?.toLocal(),
    submittedBy: '${m['submitted_by_name'] ?? ''}',
    absentCount: (m['absent_count'] as num?)?.toInt() ?? 0,
    totalCount: (m['total_count'] as num?)?.toInt() ?? 0,
    lat: (m['lat'] as num?)?.toDouble(),
    lng: (m['lng'] as num?)?.toDouble(),
    accuracy: (m['accuracy'] as num?)?.toDouble(),
  );
}

/// بەکارهێنەری ئەپ (چاودێر، سەرپەرشتیار، یان چاوەڕوانی ڕۆڵ)
class AppUser {
  const AppUser({
    required this.id,
    this.name = '',
    this.phone = '',
    this.role = 'pending',
    this.teams = const [],
    this.workerId,
    this.workerName = '',
    this.workerTeam = '',
    this.workerJob = '',
    this.workerTitle = '',
    this.noStillCheck = false,
    this.detailed = false,
    this.selfAttendance = false,
    this.workerTeamName = '',
    this.workerPhone = '',
    this.workerShifts = const [],
    this.deviceBoundAt,
    this.deviceBlockedAt,
    this.clockSkew,
    this.workerPhoto,
    this.staffId,
    this.staffPhoto,
    this.workerFaceStatus = 'none',
    this.workerFaceRef,
  });

  final String id;
  final String name;
  final String phone;

  /// `pending` | `supervisor` | `admin`
  final String role;
  final List<String> teams;

  /// تەنها بۆ ڕۆڵی کرێکار
  final int? workerId;
  final String workerName;
  final String workerTeam;

  /// worker | driver | supervisor | staff
  final String workerJob;

  /// ناونیشانی کار، وەک لە پرۆفایلەکەدا نووسراوە
  final String workerTitle;

  /// شۆفێری کابیسە و پاسەوان: پشکنینی مۆبایلی وەستاو نییە
  final bool noStillCheck;

  /// 🚦 تیمەکەی لە قۆناغی ٢ ـدایە (هەمووان یان پایلۆت): خۆی دوگمەی کار دادەگرێت
  final bool selfAttendance;

  /// 🛣 ڕێڕەوی ورد (کرێکار/چاودێر لە تیمێکی ڕێڕەوی ورد)
  final bool detailed;
  final String workerTeamName;
  final String workerPhone;
  final List<WorkerShift> workerShifts;

  /// وێنەی پرۆفایلی کرێکار (worker_docs)
  final String? workerPhoto;

  /// وێنەی سەرەکی: none | pending | approved | rejected
  final String workerFaceStatus;
  final String? workerFaceRef;

  /// پرۆفایلی ستافی ئەم ئەکاونتە (کرێکار یان چاودێر)
  final int? staffId;
  final String? staffPhoto;

  /// کەی بە مۆبایلێکەوە بەسترایەوە (null = هێشتا نا)
  final DateTime? deviceBoundAt;

  /// دوایین هەوڵی کردنەوە لە مۆبایلێکی تر
  final DateTime? deviceBlockedAt;

  /// جیاوازی کاتی مۆبایل لەگەڵ سێرڤەر بە چرکە (موجەب = مۆبایل لە پێشە)
  final int? clockSkew;
  bool get clockWrong => (clockSkew?.abs() ?? 0) > 120;

  bool get isAdmin => role == 'admin';
  bool get isWorker => role == 'worker' && workerId != null;
  bool get isSupervisor => role == 'supervisor';

  /// 👔 ستافی ئیدارە: تیمی نییە و چاودێر لیستی بۆ نانێرێت
  bool get isOffice => isWorker && workerJob == 'staff';

  /// پیشەی خۆی لە ئەپەکەدا: ستاف بە ناونیشانی کارەکەی، ئەوانی تر کرێکار یان شۆفێر
  String get workerRole => isOffice ? (workerTitle.isNotEmpty ? workerTitle : 'ئیدارە') : (jobNames[workerJob] ?? 'کرێکار');

  /// ئەوەی لە ژێر ناوەکەی دەنووسرێت: ستاف پیشەی خۆی، ئەوانی تر تیمەکەیان
  String get workerPlace => isOffice ? workerRole : workerTeamName;
  String get label => name.isNotEmpty ? name : phone;

  factory AppUser.fromMap(Map<String, dynamic> m) {
    final w = m['worker'] is Map ? Map<String, dynamic>.from(m['worker'] as Map) : null;
    final linked = m['workers'] is Map ? Map<String, dynamic>.from(m['workers'] as Map) : null;
    return AppUser(
      id: '${m['id']}',
      name: '${m['name'] ?? ''}',
      phone: '${m['phone'] ?? ''}',
      role: '${m['role'] ?? 'pending'}',
      teams: [
        for (final t in (m['teams'] as List? ?? m['supervisor_teams'] as List? ?? const []))
          t is Map ? '${t['team']}' : '$t',
      ],
      workerId: ((w?['id'] ?? m['worker_id']) as num?)?.toInt(),
      workerName: '${w?['name'] ?? linked?['name'] ?? ''}',
      workerTeam: '${w?['team'] ?? linked?['team'] ?? ''}',
      workerJob: '${w?['job'] ?? ''}',
      workerTitle: '${w?['title'] ?? ''}'.trim(),
      noStillCheck: w?['no_still_check'] == true,
      detailed: w?['detailed'] == true,
      selfAttendance: w?['self_attendance'] == true,
      workerTeamName: '${w?['team_name'] ?? ''}',
      workerPhone: '${w?['phone'] ?? ''}',
      workerShifts: [
        for (final s in (w?['shifts'] as List? ?? const [])) WorkerShift.fromMap(Map<String, dynamic>.from(s as Map)),
      ],
      workerPhoto: w?['photo'] as String?,
      workerFaceStatus: '${w?['face_status'] ?? 'none'}',
      workerFaceRef: w?['face_ref'] as String?,
      staffId: ((m['staff'] is Map ? (m['staff'] as Map)['id'] : null) as num?)?.toInt(),
      staffPhoto: m['staff'] is Map ? (m['staff'] as Map)['photo'] as String? : null,
      deviceBoundAt: DateTime.tryParse('${m['device_bound_at'] ?? ''}')?.toLocal(),
      deviceBlockedAt: DateTime.tryParse('${m['device_blocked_at'] ?? ''}')?.toLocal(),
      clockSkew: (m['clock_skew'] as num?)?.toInt(),
    );
  }
}

/// 👥 یەک لایەنی جووتێک لە پشکنینی هاوکات
class PairCheck {
  const PairCheck({
    required this.eventId,
    required this.at,
    required this.minutes,
    required this.workerId,
    required this.name,
    required this.team,
    this.faceRef,
    this.photo,
    this.liveness,
    required this.status,
    this.answeredAt,
  });

  final int eventId;
  final DateTime at;
  final int minutes;
  final int workerId;
  final String name;
  final String team;
  final String? faceRef;
  final String? photo;
  final bool? liveness;

  /// answered | late | missed | waiting | no_response
  final String status;
  final DateTime? answeredAt;

  factory PairCheck.fromMap(Map<String, dynamic> m) => PairCheck(
        eventId: (m['event_id'] as num).toInt(),
        at: DateTime.parse('${m['at']}').toLocal(),
        minutes: (m['minutes'] as num?)?.toInt() ?? 0,
        workerId: (m['worker_id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        team: '${m['team'] ?? ''}',
        faceRef: m['face_ref'] as String?,
        photo: m['photo'] as String?,
        liveness: m['liveness'] as bool?,
        status: '${m['status'] ?? ''}',
        answeredAt: m['answered_at'] == null ? null : DateTime.tryParse('${m['answered_at']}')?.toLocal(),
      );
}

/// ⏸ کۆی کاتی وەستانی کەسێک لە ڕۆژێکدا
class IdleRow {
  const IdleRow({
    required this.workerId,
    required this.name,
    required this.team,
    required this.workMinutes,
    required this.stoppedMinutes,
    required this.stops,
    required this.longest,
    required this.detailed,
  });

  final int workerId;
  final String name;
  final String team;
  final int workMinutes;
  final int stoppedMinutes;
  final int stops;
  final int longest;

  /// ڕێڕەوی وردی هەیە (بێ ئەوە ژمارەکان ورد نین)
  final bool detailed;

  /// ڕێژەی وەستان لە کاتی کار (٠–١)
  double get ratio => workMinutes <= 0 ? 0 : (stoppedMinutes / workMinutes).clamp(0, 1).toDouble();

  factory IdleRow.fromMap(Map<String, dynamic> m) => IdleRow(
        workerId: (m['worker_id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        team: '${m['team'] ?? ''}',
        workMinutes: (m['work_minutes'] as num?)?.toInt() ?? 0,
        stoppedMinutes: (m['stopped_minutes'] as num?)?.toInt() ?? 0,
        stops: (m['stops'] as num?)?.toInt() ?? 0,
        longest: (m['longest'] as num?)?.toInt() ?? 0,
        detailed: m['detailed'] == true,
      );
}

/// ⏸ یەک وەستان
class StopItem {
  const StopItem({required this.from, required this.to, required this.minutes, required this.lat, required this.lng});

  final DateTime from;
  final DateTime to;
  final int minutes;
  final double lat;
  final double lng;

  factory StopItem.fromMap(Map<String, dynamic> m) => StopItem(
        from: DateTime.parse('${m['from_at']}').toLocal(),
        to: DateTime.parse('${m['to_at']}').toLocal(),
        minutes: (m['minutes'] as num?)?.toInt() ?? 0,
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
      );
}

/// وەڵامی «ئێستا لە کوێیە؟»
class LocateResult {
  const LocateResult({this.answeredAt, this.lat, this.lng, this.accuracy});

  final DateTime? answeredAt;
  final double? lat;
  final double? lng;
  final double? accuracy;

  factory LocateResult.fromMap(Map<String, dynamic> m) => LocateResult(
        answeredAt: m['answered_at'] == null ? null : DateTime.tryParse('${m['answered_at']}')?.toLocal(),
        lat: (m['lat'] as num?)?.toDouble(),
        lng: (m['lng'] as num?)?.toDouble(),
        accuracy: (m['accuracy'] as num?)?.toDouble(),
      );
}

/// 📍 بۆشایی شوێن: gps_off (لۆکەیشن کوژاوە) یان silent (ماوەیەکی زۆر هیچ شوێنێک نەنێردراوە)
class LocationGap {
  const LocationGap({
    required this.workerId,
    required this.name,
    required this.team,
    required this.kind,
    required this.from,
    this.to,
    required this.minutes,
    this.battery,
  });

  /// 🔋 باتری کاتی کوژاندنەوەی لۆکەیشن، یان دوایین باتری پێش پچڕان
  final int? battery;

  final int workerId;
  final String name;
  final String team;
  final String kind;
  final DateTime from;

  /// null = هێشتا بەردەوامە
  final DateTime? to;
  final int minutes;

  bool get gpsOff => kind == 'gps_off';

  factory LocationGap.fromMap(Map<String, dynamic> m) => LocationGap(
        workerId: (m['worker_id'] as num).toInt(),
        name: '${m['name'] ?? ''}',
        team: '${m['team'] ?? ''}',
        kind: '${m['kind'] ?? ''}',
        from: DateTime.parse('${m['from_at']}').toLocal(),
        to: m['to_at'] == null ? null : DateTime.tryParse('${m['to_at']}')?.toLocal(),
        minutes: (m['minutes'] as num?)?.toInt() ?? 0,
        battery: (m['battery'] as num?)?.toInt(),
      );
}

/// کرێکارێک لە نەخشەی ڕۆژێکدا
class DutyOverview {
  const DutyOverview({
    required this.workerId,
    required this.name,
    this.startedAt,
    this.endedAt,
    this.points = 0,
    this.lastAt,
    this.lastLat,
    this.lastLng,
    this.lastAcc,
    this.photo,
    this.faceRef,
    this.liveness,
    this.faceScore,
    this.deviceTime = false,
    this.endReason,
    this.endNote = '',
    this.hasPhone = true,
    this.onLeave = false,
    this.job = 'worker',
    this.team = '',
    this.homeTeam = '',
    this.mocked = 0,
    this.startBattery,
    this.lastBattery,
    this.lastBatteryAt,
    this.phoneState,
  });

  /// بۆچی خۆی دەست پێ ناکات (وەک [AttRosterEntry.phoneState])
  final String? phoneState;

  /// 🔋 باتری لە دەستپێکردن و دوایین باتری ناردراو
  final int? startBattery;
  final int? lastBattery;
  final DateTime? lastBatteryAt;

  /// چەند جار GPSی ساختە بەکارهاتووە (Fake GPS)
  final int mocked;

  /// تیمی سەرەکی کرێکار؛ ئەگەر جیاواز بێت لە [team] ئەوا ئەمڕۆ جێگرەوەیە
  final String homeTeam;
  bool get isSubstitute => !isSupervisor && homeTeam.isNotEmpty && team.isNotEmpty && homeTeam != team;

  final int workerId;
  final String name;
  final DateTime? startedAt;

  /// worker | driver | supervisor
  final String job;

  /// تیمەکە (بۆ نەخشەی هەموو تیمەکان)
  final String team;

  bool get isSupervisor => job == 'supervisor';
  final DateTime? endedAt;
  final int points;
  final DateTime? lastAt;
  final double? lastLat;
  final double? lastLng;

  /// 🎯 وردی دوایین شوێن (±مەتر)؛ null = نەزانراو
  final double? lastAcc;

  /// سێلفی دەستپێکردن لە Storage
  final String? photo;

  /// وێنەی سەرەکی بۆ بەراورد، و ئایا زیندوویی پشکنرا
  final String? faceRef;
  final bool? liveness;

  /// 🤖 بەراوردی خۆکاری سێلفی بە وێنەی سەرەکی (٠–١٠٠)؛ null = نەپشکنرا
  final double? faceScore;

  /// هیچ کاتێک بە کاتی مۆبایل تۆمار کراوە (نەک کاتژمێری سێرڤەر)
  final bool deviceTime;

  /// کاری پێش کات جێهێشتووە: هۆکار و تێبینی
  final String? endReason;
  final String endNote;
  final bool hasPhone;
  final bool onLeave;

  factory DutyOverview.fromMap(Map<String, dynamic> m) => DutyOverview(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
    endedAt: DateTime.tryParse('${m['ended_at'] ?? ''}')?.toLocal(),
    points: (m['points'] as num?)?.toInt() ?? 0,
    lastAt: DateTime.tryParse('${m['last_at'] ?? ''}')?.toLocal(),
    lastLat: (m['last_lat'] as num?)?.toDouble(),
    lastLng: (m['last_lng'] as num?)?.toDouble(),
    lastAcc: (m['last_acc'] as num?)?.toDouble(),
    photo: m['photo'] as String?,
    faceRef: m['face_ref'] as String?,
    liveness: m['liveness'] as bool?,
    faceScore: (m['face_score'] as num?)?.toDouble(),
    deviceTime: m['device_time'] == true,
    endReason: m['end_reason'] as String?,
    endNote: '${m['end_note'] ?? ''}',
    hasPhone: m['has_phone'] != false,
    onLeave: m['on_leave'] == true,
    job: '${m['job'] ?? 'worker'}',
    team: '${m['team'] ?? ''}',
    homeTeam: '${m['home_team'] ?? ''}',
    mocked: (m['mocked'] as num?)?.toInt() ?? 0,
    startBattery: (m['start_battery'] as num?)?.toInt(),
    lastBattery: (m['last_battery'] as num?)?.toInt(),
    lastBatteryAt: DateTime.tryParse('${m['last_battery_at'] ?? ''}')?.toLocal(),
    phoneState: m['phone_state'] as String?,
  );
}

/// چاودێر و ئەپ یەک ناڵێن
class MismatchItem {
  const MismatchItem({
    required this.workerId,
    required this.name,
    required this.team,
    required this.shift,
    required this.kind,
    this.startedAt,
  });

  final int workerId;
  final String name;
  final String team;
  final String shift;

  /// `absent_but_checked_in` | `present_no_checkin`
  final String kind;
  final DateTime? startedAt;

  bool get absentButCheckedIn => kind == 'absent_but_checked_in';

  factory MismatchItem.fromMap(Map<String, dynamic> m) => MismatchItem(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team']}',
    shift: '${m['shift']}',
    kind: '${m['kind']}',
    startedAt: DateTime.tryParse('${m['started_at'] ?? ''}')?.toLocal(),
  );
}

/// پشکنینێکی لەناکاو
class CheckItem {
  const CheckItem({
    required this.workerId,
    required this.name,
    required this.team,
    required this.requestedAt,
    required this.status,
    this.answeredAt,
    this.windowMinutes = 10,
    this.photo,
    this.faceRef,
    this.liveness,
    this.faceScore,
    this.reason = 'random',
    this.stillMinutes,
  });

  final int workerId;
  final String name;
  final String team;
  final DateTime requestedAt;
  final DateTime? answeredAt;
  final int windowMinutes;
  final String? photo;
  final String? faceRef;
  final bool? liveness;

  /// 🤖 بەراوردی خۆکاری سێلفی بە وێنەی سەرەکی (٠–١٠٠)؛ null = نەپشکنرا
  final double? faceScore;

  /// random | stationary (مۆبایل [stillMinutes] خولەک لە یەک شوێن وەستا)
  final String reason;
  final int? stillMinutes;
  bool get stationary => reason == 'stationary';

  /// `answered` | `late` | `missed` | `waiting`
  final String status;

  bool get problem => status == 'missed' || status == 'late';

  factory CheckItem.fromMap(Map<String, dynamic> m) => CheckItem(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team']}',
    requestedAt: DateTime.parse('${m['requested_at']}').toLocal(),
    answeredAt: DateTime.tryParse('${m['answered_at'] ?? ''}')?.toLocal(),
    windowMinutes: (m['window_minutes'] as num?)?.toInt() ?? 10,
    photo: m['photo'] as String?,
    faceRef: m['face_ref'] as String?,
    liveness: m['liveness'] as bool?,
    faceScore: (m['face_score'] as num?)?.toDouble(),
    reason: '${m['reason'] ?? 'random'}',
    stillMinutes: (m['still_minutes'] as num?)?.toInt(),
    status: '${m['status']}',
  );
}

/// وێنەیەکی سەرەکی کە چاوەڕێی پەسەندکردنە
class PendingFace {
  const PendingFace({
    required this.workerId,
    required this.name,
    required this.team,
    required this.faceRef,
    this.photo,
    this.submittedAt,
    this.status = 'pending',
    this.reviewedBy,
    this.job = 'worker',
  });

  final int workerId;
  final String name;
  final String team;
  final String faceRef;

  /// worker | driver | staff | supervisor (بۆ گرووپکردن)
  final String job;

  /// pending | approved | rejected | none (سەرپەرشتیار داوای وێنەی نوێی کردووە)
  final String status;
  final String? reviewedBy;

  /// وێنەی پرۆفایل (کە سەرپەرشتیار گرتوویەتی) بۆ بەراورد
  final String? photo;
  final DateTime? submittedAt;

  factory PendingFace.fromMap(Map<String, dynamic> m) => PendingFace(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team']}',
    faceRef: '${m['face_ref']}',
    photo: m['photo'] as String?,
    submittedAt: DateTime.tryParse('${m['submitted_at'] ?? ''}')?.toLocal(),
    status: '${m['status'] ?? 'pending'}',
    reviewedBy: m['reviewed_by'] as String?,
    job: '${m['job'] ?? 'worker'}',
  );
}

/// «ئەمە ئەو نییە»
class FaceFlag {
  const FaceFlag({
    required this.workerId,
    required this.name,
    required this.team,
    this.photo,
    this.note = '',
    this.flaggedBy = '',
    this.at,
  });

  final int workerId;
  final String name;
  final String team;
  final String? photo;
  final String note;
  final String flaggedBy;
  final DateTime? at;

  factory FaceFlag.fromMap(Map<String, dynamic> m) => FaceFlag(
    workerId: (m['worker_id'] as num).toInt(),
    name: '${m['name'] ?? ''}',
    team: '${m['team']}',
    photo: m['photo'] as String?,
    note: '${m['note'] ?? ''}',
    flaggedBy: '${m['flagged_by'] ?? ''}',
    at: DateTime.tryParse('${m['created_at'] ?? ''}')?.toLocal(),
  );
}

/// دوو مۆبایل کە پێکەوە ڕۆیشتوون
class TogetherItem {
  const TogetherItem({
    required this.workerA,
    required this.nameA,
    required this.teamA,
    required this.workerB,
    required this.nameB,
    required this.teamB,
    required this.together,
    required this.points,
  });

  final int workerA;
  final String nameA;
  final String teamA;
  final int workerB;
  final String nameB;
  final String teamB;

  /// چەند جار لە یەک شوێن بوون، لە کۆی [points]
  final int together;
  final int points;

  int get percent => points == 0 ? 0 : (together * 100 / points).round().clamp(0, 100);

  factory TogetherItem.fromMap(Map<String, dynamic> m) => TogetherItem(
    workerA: (m['worker_a'] as num).toInt(),
    nameA: '${m['name_a'] ?? ''}',
    teamA: '${m['team_a']}',
    workerB: (m['worker_b'] as num).toInt(),
    nameB: '${m['name_b'] ?? ''}',
    teamB: '${m['team_b']}',
    together: (m['together'] as num?)?.toInt() ?? 0,
    points: (m['points'] as num?)?.toInt() ?? 0,
  );
}

/// خاڵێکی ڕێڕەوی کرێکار
class TrackPoint {
  const TrackPoint({
    required this.at,
    required this.lat,
    required this.lng,
    this.kind = 'track',
    this.receivedAt,
    this.accuracy,
  });

  final DateTime at;
  final DateTime? receivedAt;
  final String kind;
  final double lat;
  final double lng;
  final double? accuracy;

  /// زیاتر لە ١٠ خولەک دوای خۆی گەیشتووە (بێ ئینتەرنێت بووە)
  bool get sentLate => receivedAt != null && receivedAt!.difference(at).inMinutes > 10;

  factory TrackPoint.fromMap(Map<String, dynamic> m) => TrackPoint(
    at: DateTime.parse('${m['recorded_at']}').toLocal(),
    receivedAt: DateTime.tryParse('${m['received_at'] ?? ''}')?.toLocal(),
    kind: '${m['kind'] ?? 'track'}',
    lat: (m['lat'] as num).toDouble(),
    lng: (m['lng'] as num).toDouble(),
    accuracy: (m['accuracy'] as num?)?.toDouble(),
  );
}

class AttendanceService {
  AttendanceService._();

  static SupabaseClient get _db => Supabase.instance.client;

  /// "05:30:00" → "05:30"
  static String hhmm(Object? v) {
    final s = '${v ?? ''}';
    return s.length >= 5 ? s.substring(0, 5) : s;
  }

  /// بەروار بە شێوەی yyyy-MM-dd
  /// بەروار بۆ پیشاندان: ڕۆژ/مانگ/ساڵ (بۆ نموونە 31/9/2026). ymd تەنها بۆ داتابەیسە.
  static String dmy(DateTime d) => '${d.day}/${d.month}/${d.year}';

  static String ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// 1250000 → "1,250,000"
  static String money(num v) {
    final s = v.round().abs().toString();
    final b = StringBuffer(v < 0 ? '-' : '');
    for (var i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
      b.write(s[i]);
    }
    return b.toString();
  }

  /// پەیامی کوردی بۆ ئەنجامی RPC
  static String message(String code) => switch (code) {
    'ok' => 'نێردرا ✅',
    'forbidden' => 'دەسەڵاتت نییە',
    'closed' => 'کاتی ناردن تەواو بووە',
    'sent' => 'لیستەکە پێشتر نێردراوە و قوفڵە؛ بۆ هەڵەیەک «داوای چاککردن» بنێرە',
    'too_old' => 'زیاتر لە 7 ڕۆژ بێ ئینتەرنێت مایەوە و وەرنەگیرا؛ بە بەڕێوەبەر بڵێ',
    'month_closed' => 'ئەو مانگە داخراوە؛ تەنها بەڕێوەبەر دەتوانێت بیگۆڕێت',
    'out_of_point' => 'لە شوێنی ناردنی ئامادەبوون نیت — بگەڕێوە ئەوێ و دووبارە بنێرە',
    'no_location' => 'شوێنەکەت نەدۆزرایەوە — GPS هەڵبکە و دووبارە هەوڵ بدەرەوە',
    'queued' => '📴 ئینتەرنێت نییە — هەڵگیرا و کاتێک ئینتەرنێت گەڕایەوە خۆکار دەنێردرێت',
    'invalid' => 'زانیارییەکان تەواو نین',
    'empty' => 'هیچ کرێکارێک لەم شەفتەدا نییە',
    'duplicate' => 'پێشتر داواکاری بۆ ئەم کرێکارە نێردراوە',
    'not_found' => 'نەدۆزرایەوە',
    'already' => 'پێشتر بڕیاری لەسەر دراوە',
    'taken' => 'ئەم کرێکارە پێشتر ئەکاونتێکی پێوە بەستراوە',
    'disabled' => 'ئەم بەشە لەلایەن سەرپەرشتیارەوە ناچالاک کراوە',
    'overlap' => 'لەم ڕۆژانەدا پێشتر داوای مۆڵەت کراوە',
    'need_reason' => 'هۆکاری مۆڵەتەکە بنووسە',
    'need_note' => 'ئەمە زیاترە لە سنووری مۆڵەتی مانگ؛ هۆکارەکەی بنووسە',
    'same_team' => 'ئەم کرێکارە هەر لەم تیمەیە',
    'on_leave' => 'ئەم کرێکارە ئەو ڕۆژە مۆڵەتی هەیە',
    'leave' => 'ئەم کرێکارە ئەو ڕۆژە مۆڵەتی هەیە',
    'same' => 'هەر ئێستا بەو شێوەیە تۆمار کراوە',
    _ => 'کارەکە نەکرا. کەمێکی تر دووبارە هەوڵ بدە.',
  };

  // ── چاودێر ───────────────────────────────────────────────────────

  /// 🚪 ئامادە بوو بەڵام زوو ڕۆیشتەوە ← ئامادەنەبوون بۆ ئەمڕۆ (تەنانەت دوای کۆتا کاتی ناردن)
  static Future<String> markLeftEarly(int workerId, String shift, {String? note}) async {
    final r = '${await _db.rpc('mark_left_early', params: {'p_worker': workerId, 'p_shift': shift, 'p_note': note})}';
    return r == 'leave' ? 'on_leave' : r;
  }

  /// 🙋 چاودێر: ئامادەبوونی خۆی بۆ ئەمڕۆ
  static Future<String> submitMyAttendance(String shift, bool present,
          {double? lat, double? lng, double? accuracy}) =>
      _runOrKeep(
        'submit_my_attendance',
        {
          'p_shift': shift,
          'p_present': present,
          if (lat != null && lng != null) ...{'p_lat': lat, 'p_lng': lng, 'p_acc': accuracy},
        },
        label: present ? 'ئامادەبوونی خۆم' : 'ئامادەنەبوونی خۆم',
      );

  /// 📴 کارێکی چاودێر: ئێستا دەنێردرێت؛ بێ ئینتەرنێت لەگەڵ کاتی خۆی (p_at) هەڵدەگیرێت ← 'queued'
  /// [view]: ئەوەی لیستەکە پێویستی پێیەتی تا کارە هەڵگیراوەکە پیشان بدات (نانێردرێت بۆ سێرڤەر)
  static Future<String> _runOrKeep(String rpc, Map<String, dynamic> params,
          {required String label, bool timed = true, Map<String, dynamic>? view}) =>
      Outbox.run(
        label: label,
        online: () async => '${await _db.rpc(rpc, params: params)}',
        call: {
          'rpc': rpc,
          'params': {...params, if (timed) 'p_at': ServerClock.now().toUtc().toIso8601String()},
          'view': ?view,
        },
        queued: 'queued',
      );

  /// 📋 دۆخی ئەمڕۆی خۆم بۆ هەر شەفتێک
  static Future<List<TodayStatus>> myToday() async {
    final rows = await OfflineCache.fetch('my_today', () => _db.rpc('my_today')) as List;
    return [for (final r in rows) TodayStatus.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// 📞 چاودێرەکانی تیمەکەم: (ناو، ژمارە)
  static Future<List<(String, String)>> mySupervisors() async {
    final rows = await OfflineCache.fetch('my_supervisors', () => _db.rpc('my_supervisors')) as List;
    return [
      for (final r in rows) ('${(r as Map)['name'] ?? ''}', '${r['phone'] ?? ''}'),
    ];
  }

  /// 🔔 ئامادەنەبوون و لێبڕینەکانی خۆم (دوایین ٣٠ ڕۆژ)
  static Future<List<WorkerNotice>> myNotices() async {
    final rows = await OfflineCache.fetch('my_notices', () => _db.rpc('my_notices')) as List;
    return [for (final r in rows) WorkerNotice.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ئەو تیمانەی بەکارهێنەر چاودێرییان دەکات (سەرپەرشتیار: هەموو)
  static Future<List<AttTeam>> myTeams() async {
    try {
      final rows = await OfflineCache.fetch('my_teams', () => _db.rpc('my_teams')) as List;
      return [for (final r in rows) AttTeam.fromMap(Map<String, dynamic>.from(r as Map))];
    } catch (_) {
      return const [];
    }
  }

  static Future<List<AttShift>> shifts() async {
    final rows = await OfflineCache.fetch('shifts', () => _db.from('shifts').select().order('sort')) as List;
    final list = [for (final r in rows) AttShift.fromMap(Map<String, dynamic>.from(r as Map))];
    // شەفتی بەیانیان هەمیشە یەکەمە (لای ڕاست)، پاشان ئێواران، پاشان ئەوانی تر بە پێی sort
    int rank(AttShift s) => switch (s.key) { 'morning' => -2, 'evening' => -1, _ => s.sort };
    list.sort((a, b) => rank(a).compareTo(rank(b)));
    return list;
  }

  static Future<List<AttRosterEntry>> roster(String team, String shift, {DateTime? date}) async {
    // بێ ئینتەرنێت: دوایین لیستی هەڵگیراو. ئەگەر هی ڕۆژێکی تر بێت، تەنها ناوەکان (نەک نیشانەکانی ئەو ڕۆژە)
    final day = ymd(date ?? ServerClock.now());
    final data = await OfflineCache.fetch(
      'roster/$team/$shift/${date == null ? 'today' : day}',
      () async => {
        'day': day,
        'rows': await _db.rpc('roster', params: {'p_team': team, 'p_shift': shift, 'p_date': date == null ? null : ymd(date)}),
      },
    ) as Map;
    final sameDay = data['day'] == day;
    return [
      for (final r in data['rows'] as List)
        AttRosterEntry.fromMap({
          ...Map<String, dynamic>.from(r as Map),
          if (!sameDay)
            ...{
              'present': null,
              'started_at': null,
              'ended_early_at': null,
              'end_reason': null,
              'borrowed_from': null,
              'lent_to': null,
              'replaces_name': null,
              'replaces_id': null,
              'assignment_id': null,
              'started_by': null,
              'start_until': null,
            },
        }),
    ];
  }

  // ── جێگرەوە / گواستنەوەی کاتی ─────────────────────────────────────

  /// کرێکارانی تیمەکانی تر کە دەتوانن ئەمڕۆ ببنە جێگرەوە لە [toTeam]
  static Future<List<AvailableWorker>> availableWorkers(String toTeam, String shift, {DateTime? date}) async {
    final rows = await OfflineCache.fetch(
      'available/$toTeam/$shift/${date == null ? 'today' : ymd(date)}',
      () => _db.rpc(
        'available_workers',
        params: {'p_to_team': toTeam, 'p_shift': shift, 'p_date': date == null ? null : ymd(date)},
      ),
    ) as List;
    return [for (final r in rows) AvailableWorker.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ناوی هەموو تیمەکان (key → name)
  static Future<Map<String, String>> allTeams() async {
    final rows = await OfflineCache.fetch('all_teams', () => _db.rpc('all_teams')) as List;
    return {for (final r in rows) '${(r as Map)['key']}': '${r['name']}'};
  }

  /// → 'ok' | 'forbidden' | 'invalid' | 'same_team' | 'on_leave'
  /// [from]/[to]: ناوی تیمی خۆی و تیمە نوێیەکە، [replacesName]: لە شوێنی کێ — بۆ پیشاندانی کارە هەڵگیراوەکە
  static Future<String> assignWorker(
    int workerId,
    String toTeam, {
    DateTime? date,
    String? shift,
    int? replaces,
    String note = '',
    String name = '',
    String from = '',
    String to = '',
    String? replacesName,
    bool hasPhone = true,
  }) =>
      _runOrKeep(
      'assign_worker',
      {
        'p_worker': workerId,
        'p_to_team': toTeam,
        'p_date': ymd(date ?? ServerClock.now()),
        'p_shift': shift,
        'p_replaces': replaces,
        'p_note': note.trim().isEmpty ? null : note.trim(),
      },
      label: name.isEmpty ? 'جێگرەوە / گواستنەوە' : 'جێگرەوە: $name',
      view: {'name': name, 'from': from, 'to': to, 'replaces': ?replacesName, 'phone': hasPhone},
    );

  /// → 'ok' | 'forbidden' | 'not_found'
  static Future<String> cancelAssignment(int id) =>
      _runOrKeep('cancel_assignment', {'p_id': id}, label: 'هەڵوەشاندنەوەی جێگرەوە', timed: false);

  /// 📴 گواستنەوەیەک کە هێشتا نەگەیشتووەتە سێرڤەر، پێش ناردنی لادەبرێت ← false = لەوانەیە هەر ئێستا نێردرابێت
  static Future<bool> dropQueuedMove(int workerId, String shift) =>
      Outbox.drop((op) => op.call['rpc'] == 'assign_worker' && _moveOf(op, shift, ymd(ServerClock.now())) == workerId);

  /// ژمارەی ئەو کەسەی [op] لەم ڕۆژ و شەفتەدا دەیگوازێتەوە (null = هی ڕۆژ یان شەفتێکی ترە)
  static int? _moveOf(OutboxOp op, String shift, String day) {
    final p = op.call['params'];
    if (p is! Map || '${p['p_date']}' != day || (p['p_shift'] != null && p['p_shift'] != shift)) return null;
    return (p['p_worker'] as num?)?.toInt();
  }

  /// 📴 لیستی ئەمڕۆ لەگەڵ ئەو گواستنەوانەی لەم مۆبایلەدان و هێشتا نەگەیشتوونەتە سێرڤەر:
  /// جێگرەوە زیاد دەکرێت، ئەوەی چووەتە تیمێکی تر شین دەبێت، و هەڵوەشێنراوەکان لادەچن
  static Future<List<AttRosterEntry>> withQueuedMoves(List<AttRosterEntry> served, String team, String shift) async {
    if (Outbox.pending.value == 0) return served;
    final me = OfflineQueue.uid, day = ymd(ServerClock.now());
    final rows = [...served];
    for (final op in await Outbox.list()) {
      if (op.uid.isNotEmpty && me.isNotEmpty && op.uid != me) continue;
      final p = op.call['params'];
      if (p is! Map) continue;
      if (op.call['rpc'] == 'cancel_assignment') {
        final i = rows.indexWhere((r) => r.assignmentId != null && r.assignmentId == p['p_id']);
        if (i >= 0) rows[i].isBorrowed ? rows.removeAt(i) : rows[i] = rows[i].asLent(null);
        continue;
      }
      final id = op.call['rpc'] == 'assign_worker' ? _moveOf(op, shift, day) : null;
      if (id == null) continue;
      final view = op.call['view'] is Map ? op.call['view'] as Map : const {};
      String text(String k) => '${view[k] ?? ''}';
      final i = rows.indexWhere((r) => r.workerId == id);
      if (p['p_to_team'] != team) {
        if (i >= 0) {
          rows[i].isBorrowed ? rows.removeAt(i) : rows[i] = rows[i].asLent(text('to').isEmpty ? 'تیمێکی تر' : text('to'));
        }
      } else if (i < 0) {
        rows.add(AttRosterEntry(
          workerId: id,
          name: text('name').isEmpty ? op.label.replaceFirst('جێگرەوە: ', '') : text('name'),
          hasPhone: view['phone'] != false,
          borrowedFrom: text('from').isEmpty ? 'تیمێکی تر' : text('from'),
          replacesId: (p['p_replaces'] as num?)?.toInt(),
          replacesName: view['replaces'] as String?,
        ));
      }
    }
    return rows;
  }

  static Future<AttStatus?> status(String team, String shift) async {
    final today = ymd(ServerClock.now());
    final data = await OfflineCache.fetch('status/$team/$shift',
        () async => {'day': today, 'status': await _db.rpc('day_status', params: {'p_team': team, 'p_shift': shift})}) as Map;
    final r = data['status'];
    if (r is! Map) return null;
    final s = AttStatus.fromMap(Map<String, dynamic>.from(r));
    // لە مۆبایلەوە (بێ ئینتەرنێت): تەنها کۆتا کات بەکاردێت؛ «نێردراوە»ی ڕۆژێکی تر بەسەرچووە
    final sameDay = data['day'] == today;
    return sameDay && !OfflineCache.offline.value ? s : s.offlineAt(ServerClock.now(), sameDay: sameDay);
  }

  /// → 'ok' | 'forbidden' | 'closed' | 'invalid' | 'empty'
  /// [lat]/[lng]/[accuracy]: 📍 شوێنی چاودێر لە کاتی ناردن (ئەگەر GPS هەبوو)
  static Future<String> submit(String team, String shift, Iterable<int> absent,
      {DateTime? date, double? lat, double? lng, double? accuracy}) async {
    final at = ServerClock.now();
    try {
      // جێگرەوە هەڵگیراوەکان پێش لیستەکە: دوای ناردن قوفڵ دەبێت
      if (Outbox.pending.value > 0 && !await Outbox.flush()) throw TimeoutException('offline');
      return await _submitNow(team, shift, absent.toList(), date: date, lat: lat, lng: lng, accuracy: accuracy)
          .timeout(const Duration(seconds: 25));
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      // بێ ئینتەرنێت: هەڵدەگیرێت و دواتر بە کاتی ڕاستەقینەی خۆی خۆکار دەنێردرێت
      await OfflineQueue.add(PendingSubmission(
        team: team,
        shift: shift,
        absent: absent.toList(),
        // ڕۆژەکە هەڵدەگیرێت: ئەگەر دوای نیوەشەو نێردرا، بۆ ڕۆژی دواتر تۆمار نەکرێت
        date: ymd(date ?? at),
        savedAt: at,
        trusted: ServerClock.trusted,
        uid: OfflineQueue.uid,
        lat: lat,
        lng: lng,
        accuracy: accuracy,
      ));
      return 'queued';
    }
  }

  /// بۆ OfflineQueue: ناردنی ئامادەنەبوونێکی دواخراو
  static Future<String> sendPending(PendingSubmission s) => _submitNow(s.team, s.shift, s.absent,
      date: s.date == null ? null : DateTime.parse(s.date!), lat: s.lat, lng: s.lng, accuracy: s.accuracy,
      at: s.savedAt, trusted: s.trusted);

  static Future<String> _submitNow(String team, String shift, List<int> absent,
      {DateTime? date, double? lat, double? lng, double? accuracy, DateTime? at, bool trusted = false}) async {
    final r = await _db.rpc(
      'submit_attendance',
      params: {
        'p_team': team,
        'p_shift': shift,
        'p_absent': absent,
        'p_date': date == null ? null : ymd(date),
        // ئەپی کۆن/سێرڤەری کۆن: پارامەتری شوێن تەنها کاتێک دەنێردرێت کە هەبێت
        if (lat != null && lng != null) ...{'p_lat': lat, 'p_lng': lng, 'p_acc': accuracy},
        // 📴 تەنها بۆ ناردنی هەڵگیراو: کاتی ڕاستەقینەی ناردن
        if (at != null) ...{'p_at': at.toUtc().toIso8601String(), 'p_trusted': trusted},
      },
    );
    if ('$r' == 'ok') {
      final now = at ?? ServerClock.now();
      await OfflineCache.keep('sent/$team/$shift', {
        'day': ymd(date ?? now),
        'at': now.toIso8601String(),
        'absent': absent,
      }).catchError((Object _) {});
    }
    return '$r';
  }

  /// 📶 ئەو لیستەی ئەمڕۆ لەم مۆبایلەوە گەیشت: (کات، ئامادەنەبووەکان). ئەگەر ئینتەرنێت یەکسەر دوای ناردن نەما،
  /// دۆخی هەڵگیراو هێشتا دەڵێت «نەنێردراوە» و چاودێر وا دەزانێت دەبێت دووبارەی بکاتەوە.
  static Future<(DateTime, List<int>)?> sentHere(String team, String shift) async {
    final s = await OfflineCache.peek('sent/$team/$shift');
    final at = s is Map && s['day'] == ymd(ServerClock.now()) ? DateTime.tryParse('${s['at']}') : null;
    return at == null ? null : (at, [for (final x in (s as Map)['absent'] as List) (x as num).toInt()]);
  }

  static Future<String> requestAdd(
    String team,
    String name,
    String phone,
    List<AttShiftSalary> shifts, {
    String reason = '',
  }) async {
    final r = await _db.rpc(
      'request_add_worker',
      params: {
        'p_team': team,
        'p_name': name.trim(),
        'p_phone': phone.trim(),
        'p_shifts': [for (final s in shifts) s.toJson()],
        'p_reason': reason.trim(),
      },
    );
    return '$r';
  }

  static Future<String> requestRemove(int workerId, {String reason = ''}) async {
    final r = await _db.rpc('request_remove_worker', params: {'p_worker_id': workerId, 'p_reason': reason.trim()});
    return '$r';
  }

  /// ✏️ چاودێر: داوای چاککردنی ئامادەبوون (بە هەڵە هاتوو/نەهاتوو کراوە) ← سەرپەرشتیار پەسەندی دەکات
  /// → 'ok' | 'forbidden' | 'invalid' | 'closed' | 'duplicate' | 'same' | 'leave'
  static Future<String> requestCorrection({
    required int workerId,
    required String shift,
    required DateTime date,
    required bool present,
    required String reason,
  }) =>
      _runOrKeep(
        'request_correction',
        {
          'p_worker': workerId,
          'p_shift': shift,
          'p_date': ymd(date),
          'p_present': present,
          'p_reason': reason.trim(),
        },
        label: 'داوای چاککردنی ئامادەبوون • ${ymd(date)}',
        timed: false,
      );

  /// داواکانی چاککردن ([status] null = هەمووی)
  static Future<List<AttCorrection>> corrections({String? status = 'pending'}) async {
    final rows = await _db.rpc('corrections_list', params: {'p_status': status}) as List;
    return [for (final r in rows) AttCorrection.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ✏️ ئەم ڕۆژ و شەفتە: کێ داوای چاککردنی بۆ کراوە و چاوەڕێی سەرپەرشتیارە (ئەوانەی هێشتا لە مۆبایلەکەدانیش)
  static Future<Set<int>> askedCorrections(String shift, DateTime date) async {
    final day = ymd(date);
    return {
      for (final c in await corrections())
        if (c.shift == shift && ymd(c.date) == day) c.workerId,
      for (final op in await Outbox.list())
        if (op.call case {'rpc': 'request_correction', 'params': {'p_worker': final num id, 'p_shift': final s, 'p_date': final d}}
            when s == shift && d == day)
          id.toInt(),
    };
  }

  /// سەرپەرشتیار → 'ok' | 'forbidden' | 'not_found' | 'already' | 'closed'
  static Future<String> reviewCorrection(int id, bool approve, {String note = ''}) async =>
      '${await _db.rpc('review_correction', params: {'p_id': id, 'p_approve': approve, 'p_note': note.trim()})}';

  /// داواکارییەکان (چاودێر: هی تیمەکانی خۆی؛ سەرپەرشتیار: هەموو)
  static Future<List<AttRequest>> requests({bool pendingOnly = false, String? team}) async {
    var q = _db.from('worker_requests').select('*, workers(name)');
    if (pendingOnly) q = q.eq('status', 'pending');
    if (team != null) q = q.eq('team', team);
    final rows = await q.order('created_at', ascending: false).limit(200) as List;
    return [for (final r in rows) AttRequest.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// → تۆمارە پاشەکەوتکراوەکە (بۆ چاپکردنی بەڵگە)
  static Future<AttAdjustment> addAdjustment({
    required int workerId,
    required String kind,
    required num amount,
    required DateTime date,
    String? shift,
    String note = '',
    int? reasonId,
    num? days,
    Uint8List? photo,
    double? lat,
    double? lng,
  }) async {
    // 📷 بەڵگە: وێنە لە bucketی complaints (تەنها سەرپەرشتیار و چاودێر دەیبینن)
    final path = photo == null ? null : 'fines/$workerId/${DateTime.now().millisecondsSinceEpoch}.jpg';
    final insert = {
      'photo': ?path,
      'lat': ?lat,
      'lng': ?lng,
      'worker_id': workerId,
      'reason_id': ?reasonId,
      'days': ?days,
      'kind': kind,
      'amount': amount,
      'work_date': ymd(date),
      'shift': shift,
      'note': note.trim().isEmpty ? null : note.trim(),
    };
    // 📴 بێ ئینتەرنێت: هەڵدەگیرێت و دواتر دەنێردرێت (id = -1)
    final key = Once.newKey();
    return Outbox.run(
      key: key,
      label: '${kind == 'overtime' ? 'ئیزافی' : 'لێبڕین'} • ${ymd(date)} • $amount',
      call: {'insert': 'adjustments', 'row': insert},
      photo: photo,
      photoBucket: 'complaints',
      photoPath: path,
      queued: AttAdjustment(id: -1, workerId: workerId, kind: kind, amount: amount, date: date, shift: shift, note: note, days: days, status: 'queued'),
      online: () async {
        if (photo != null) {
          await _db.storage.from('complaints').uploadBinary(path!, photo,
              fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false));
        }
        final row = await Once.send('adjustments', insert,
            key: key,
            plain: () =>
                _db.from('adjustments').insert(insert).select('*, workers(name, team), fine_reasons(title)').single());
        return AttAdjustment.fromMap(Map<String, dynamic>.from(row as Map));
      },
    );
  }

  /// هۆکارەکانی لێبڕین ([activeOnly]: تەنها چالاکەکان، بۆ چاودێر)
  static Future<List<FineReason>> fineReasons({bool activeOnly = true}) async {
    var q = _db.from('fine_reasons').select();
    if (activeOnly) q = q.eq('active', true);
    final rows = await q.order('sort').order('id') as List;
    return [for (final r in rows) FineReason.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> saveFineReason({int? id, required String title, required num amount, bool active = true}) {
    final row = {'title': title.trim(), 'amount': amount, 'active': active};
    return id == null ? _db.from('fine_reasons').insert(row) : _db.from('fine_reasons').update(row).eq('id', id);
  }

  static Future<void> deleteFineReason(int id) => _db.from('fine_reasons').delete().eq('id', id);

  /// 🧾 تۆماری گۆڕانکارییەکان (سەرپەرشتیار)، نوێترین سەرەتا، ١٠٠ دانە لە هەر جارێکدا
  static Future<List<AuditEntry>> auditLog({int? workerId, List<String>? tables, DateTime? before}) async {
    var q = _db.from('audit_log').select('id, at, tbl, action, summary, actor_name, worker_id');
    if (workerId != null) q = q.eq('worker_id', workerId);
    if (tables != null && tables.isNotEmpty) q = q.inFilter('tbl', tables);
    if (before != null) q = q.lt('at', before.toUtc().toIso8601String());
    final rows = await q.order('at', ascending: false).limit(100) as List;
    return [for (final r in rows) AuditEntry.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  // ── نرخی دۆلار ───────────────────────────────────────────────────

  /// نرخی دۆلار بۆ مانگەکان (نوێترین سەرەتا)
  static Future<List<(DateTime, num)>> exchangeRates() async {
    final rows = await _db.from('exchange_rates').select('month, usd_iqd').order('month', ascending: false).limit(24) as List;
    return [
      for (final r in rows) (DateTime.parse('${(r as Map)['month']}'), (r['usd_iqd'] as num)),
    ];
  }

  static Future<void> setExchangeRate(DateTime month, num usdIqd) =>
      _db.from('exchange_rates').upsert({'month': ymd(DateTime(month.year, month.month)), 'usd_iqd': usdIqd});

  // ── پشووەکان ─────────────────────────────────────────────────────

  static Future<List<Holiday>> holidays({int? year}) async {
    var q = _db.from('holidays').select();
    if (year != null) q = q.gte('day', '$year-01-01').lte('day', '$year-12-31');
    final rows = await OfflineCache.fetch('holidays/${year ?? ''}', () => q.order('day')) as List;
    return [for (final r in rows) Holiday.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> saveHoliday(DateTime day, String name) =>
      _db.from('holidays').upsert({'day': ymd(day), 'name': name.trim()});

  static Future<void> deleteHoliday(DateTime day) => _db.from('holidays').delete().eq('day', ymd(day));

  /// ڕۆژی پشوو؟ → «هەینی»، ناوی پشووەکە، یان null
  static Future<String?> restDay(DateTime day) async {
    final r = await OfflineCache.fetch('rest_day/${ymd(day)}', () => _db.rpc('rest_day', params: {'p_day': ymd(day)}));
    return r is String && r.isNotEmpty ? r : null;
  }

  static Future<List<AttAdjustment>> adjustments(DateTime month, {String? team}) async {
    final from = DateTime(month.year, month.month);
    final to = DateTime(month.year, month.month + 1);
    final sel = team == null
        ? '*, workers(name, team), fine_reasons(title)'
        : '*, workers!inner(name, team), fine_reasons(title)';
    var q = _db.from('adjustments').select(sel).gte('work_date', ymd(from)).lt('work_date', ymd(to));
    if (team != null) q = q.eq('workers.team', team);
    final rows = await OfflineCache.fetch('adjustments/${ymd(from)}/${team ?? ''}', () => q.order('work_date', ascending: false)) as List;
    return [for (final r in rows) AttAdjustment.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  // ── بەکارهێنەر ─────────────────────────────────────────────────

  /// پرۆفایل و تیمەکانی بەکارهێنەری ئێستا؛ null ئەگەر نەچووبێتە ژوورەوە
  static Future<AppUser?> me() async {
    if (_db.auth.currentUser == null) return null;
    final r = await OfflineCache.fetch('me', () => _db.rpc('me'));
    return r is Map ? AppUser.fromMap(Map<String, dynamic>.from(r)) : null;
  }

  /// دوایین پرۆفایلی هەڵگیراو، بێ چاوەڕێکردنی سێرڤەر (null = یەکەم جارە لەم مۆبایلە)
  static Future<AppUser?> savedMe() async {
    final r = await OfflineCache.peek('me');
    return r is Map ? AppUser.fromMap(Map<String, dynamic>.from(r)) : null;
  }

  /// 👤 سەرپەرشتیار ناوی خۆی دەگۆڕێت → 'ok' | 'invalid' | 'forbidden'
  static Future<String> setMyName(String name) async => '${await _db.rpc('set_my_name', params: {'p_name': name.trim()})}';

  static Future<List<AppUser>> users() async {
    final rows = await OfflineCache.fetch(
        'users', () => _db.from('profiles').select('*, supervisor_teams(team), workers(name, team)').order('created_at')) as List;
    return [for (final r in rows) AppUser.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// → 'ok' | 'forbidden' | 'not_found' | 'invalid'
  /// → 'ok' | 'forbidden' | 'not_found' | 'invalid' | 'taken'
  static Future<String> setUserRole(String userId, String role, List<String> teams, {int? workerId}) async {
    final r = await _db.rpc(
      'set_user_role',
      params: {'p_user': userId, 'p_role': role, 'p_teams': teams, 'p_worker_id': workerId},
    );
    return '$r';
  }

  /// ئەکاونتەکە بەم مۆبایلەوە دەبەستێتەوە
  /// → 'ok' | 'other_device' | 'device_taken' | 'invalid' | 'not_found'
  static Future<String> bindDevice(String deviceId) async =>
      '${await _db.rpc('bind_device', params: {'p_device': deviceId})}';

  /// سەرپەرشتیار: ڕێگە بە مۆبایلی نوێ دەدات
  /// 🔑 سەرپەرشتیار: پاسۆردی نوێ → 'ok' | 'forbidden' | 'invalid' | 'not_found'
  static Future<String> setPassword(String userId, String password) async =>
      '${await _db.rpc('admin_set_password', params: {'p_user': userId, 'p_password': latinDigits(password)})}';

  static Future<String> resetDevice(String userId) async =>
      '${await _db.rpc('reset_device', params: {'p_user': userId})}';

  // ── کرێکار: ئەکاونتی خۆی ──────────────────────────────────────────

  /// مووچە، ئامادەنەبوون، لێبڕین و ئیزافی مانگێک (تەنها خۆی)
  static Future<List<AttReportRow>> myMonth(DateTime month) async {
    final rows = await OfflineCache.fetch('my_month/${ymd(DateTime(month.year, month.month))}',
        () => _db.rpc('my_month', params: {'p_month': ymd(DateTime(month.year, month.month))})) as List;
    return [for (final r in rows) AttReportRow.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ئەو ڕۆژانەی ئامادەنەبوون تۆمار کراوە (کرێکار تەنها هی خۆی دەبینێت)
  static Future<List<(DateTime, String)>> myAbsences(DateTime month) async {
    final rows = await OfflineCache.fetch(
      'my_absences/${ymd(DateTime(month.year, month.month))}',
      () => _db
          .from('attendance')
          .select('work_date, shift')
          .eq('present', false)
          .gte('work_date', ymd(DateTime(month.year, month.month)))
          .lt('work_date', ymd(DateTime(month.year, month.month + 1)))
          .order('work_date'),
    ) as List;
    return [for (final r in rows) (DateTime.parse('${(r as Map)['work_date']}'), '${r['shift']}')];
  }

  /// 🧾 ڕۆژانی بێ پارەی خۆم و هۆکارەکەیان (ئەم مانگە: تەنها ڕۆژە تێپەڕیوەکان)
  static Future<List<UnpaidDay>> myUnpaidDays(DateTime month) async {
    final m = ymd(DateTime(month.year, month.month));
    final rows = await OfflineCache.fetch('my_unpaid_days/$m', () => _db.rpc('my_unpaid_days', params: {'p_month': m})) as List;
    return [
      for (final r in rows)
        UnpaidDay(
          DateTime.parse('${(r as Map)['day']}'),
          '${r['shift']}',
          absent: r['kind'] == 'absent',
          note: '${r['note'] ?? ''}',
        ),
    ];
  }

  /// 📷 وێنەی بەڵگەی لێبڕین (سەرپەرشتیار، یان کارمەند بۆ هی خۆی)
  static Future<Uint8List> finePhoto(String path) => _db.storage.from('complaints').download(path);

  // ── شوێنی کرێکاران ────────────────────────────────────────────────

  static Future<List<DutyOverview>> dutyOverview(String team, DateTime date) async {
    final rows = await _db.rpc('duty_overview', params: {'p_team': team, 'p_date': ymd(date)}) as List;
    return [
      for (final r in rows) DutyOverview.fromMap({...Map<String, dynamic>.from(r as Map), 'team': team}),
    ];
  }

  /// 👥 دوو مۆبایل پێکەوە: هەر جووتێک، سێلفی و وێنەی سەرەکیی هەردووکیان
  static Future<List<PairCheck>> togetherChecks(DateTime date) async {
    final rows = await _db.rpc('together_checks', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) PairCheck.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ⏸ کاتی وەستانی هەموو کەسێک بۆ ڕۆژێک
  static Future<List<IdleRow>> idleReport(DateTime date) async {
    final rows = await _db.rpc('idle_report', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) IdleRow.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ⏸ وەستانەکانی کەسێک (کەی، چەند، لە کوێ)
  static Future<List<StopItem>> workerStops(int workerId, DateTime date) async {
    final rows = await _db.rpc('worker_stops', params: {'p_worker': workerId, 'p_date': ymd(date)}) as List;
    return [for (final r in rows) StopItem.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// 📍 «ئێستا لە کوێیە؟» → ژمارەی داواکاری؛ -1 ڕێگەپێنەدراو، -2 لە کاردا نییە
  static Future<int> requestLocate(int workerId) async =>
      ((await _db.rpc('request_locate', params: {'p_worker': workerId})) as num).toInt();

  static Future<LocateResult?> locateResult(int id) async {
    final r = await _db.rpc('locate_result', params: {'p_id': id});
    return r is Map ? LocateResult.fromMap(Map<String, dynamic>.from(r)) : null;
  }

  /// 📍 لۆکەیشنی کوژاو و ماوەی بێ شوێن لە کاتی کاردا
  static Future<List<LocationGap>> locationGaps(DateTime date) async {
    final rows = await _db.rpc('location_gaps', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) LocationGap.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<MismatchItem>> mismatchReport(DateTime date) async {
    final rows = await _db.rpc('mismatch_report', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) MismatchItem.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<TogetherItem>> togetherReport(DateTime date) async {
    final rows = await _db.rpc('together_report', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) TogetherItem.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// ڕۆژژمێری مانگێکی کرێکارێک (هەر ڕۆژ × هەر شەفت)
  static Future<List<DayStatus>> workerMonth(int workerId, DateTime month) async {
    final rows = await _db.rpc(
      'worker_month',
      params: {'p_worker': workerId, 'p_month': ymd(DateTime(month.year, month.month))},
    ) as List;
    return [for (final r in rows) DayStatus.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// خشتەی ئامادەنەبوونی هەموو کرێکاران بۆ مانگێک ([team] = null: هەموو تیمەکان)
  static Future<List<MonthGridRow>> monthGrid(DateTime month, {String? team, bool supervisors = false}) async {
    final rows = await _db.rpc(
      'month_grid',
      params: {'p_month': ymd(DateTime(month.year, month.month)), 'p_team': team, 'p_supervisors': supervisors},
    ) as List;
    return [for (final r in rows) MonthGridRow.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  // ── مۆڵەت ─────────────────────────────────────────────────────────

  /// [workerId] = null: کرێکار بۆ خۆی → 'ok' | 'forbidden' | 'disabled' | 'invalid' | 'overlap'
  static Future<String> requestLeave({
    int? workerId,
    required DateTime from,
    required DateTime to,
    required String kind,
    String note = '',
    String? shift,
  }) {
    final params = {'p_worker': workerId, 'p_from': ymd(from), 'p_to': ymd(to), 'p_kind': kind, 'p_note': note.trim(), 'p_shift': shift};
    return Outbox.run(
      label: 'داوای مۆڵەت • ${ymd(from)}${from == to ? '' : ' تا ${ymd(to)}'}',
      call: {'rpc': 'request_leave', 'params': params},
      queued: 'queued',
      online: () async => '${await _db.rpc('request_leave', params: params)}',
    );
  }

  static Future<String> reviewLeave(int id, bool approve, {String note = ''}) async =>
      '${await _db.rpc('review_leave', params: {'p_id': id, 'p_approve': approve, 'p_note': note.trim()})}';

  static Future<String> cancelLeave(int id) async => '${await _db.rpc('cancel_leave', params: {'p_id': id})}';

  /// مۆڵەتەکان (کرێکار: هی خۆی؛ چاودێر: تیمەکەی؛ سەرپەرشتیار: هەموو)
  /// [pendingOnly]: ئەوانەی چاوەڕێی بڕیاری سەرپەرشتیارن؛ [checker]: ئەوانەی چاوەڕێی چاودێرن
  static Future<List<Leave>> leaves({bool pendingOnly = false, int? workerId, bool checker = false}) async {
    var q = _db.from('leaves').select('*, workers(name, team)');
    if (pendingOnly) q = q.eq('status', checker ? 'waiting' : 'pending');
    if (workerId != null) q = q.eq('worker_id', workerId);
    final key = 'leaves/$pendingOnly${checker ? '/c' : ''}/${workerId ?? ''}';
    final rows = await OfflineCache.fetch(key, () => q.order('created_at', ascending: false).limit(200)) as List;
    return [for (final r in rows) Leave.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  // ── وێنەی سەرەکی ──────────────────────────────────────────────────

  /// کرێکار وێنەی سەرەکیی خۆی بار دەکات و دەینێرێت بۆ پەسەندکردن
  /// [onPath]: شوێنی وێنەکە لە Storage (بۆ هەڵگرتنی «پەنجەمۆری ڕووخسار» لەسەر مۆبایل)
  static Future<String> submitFaceRef(int workerId, Uint8List bytes, {void Function(String path)? onPath}) async {
    final path = '$workerId/face_${_newName()}.jpg';
    await _db.storage
        .from(_docsBucket)
        .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    final r = '${await _db.rpc('submit_face_ref', params: {'p_path': path})}';
    if (r == 'ok') onPath?.call(path);
    return r;
  }

  /// وێنەی سەرەکیی خۆی (کرێکار دەتوانێت تەنها هی خۆی بخوێنێتەوە)
  static Future<Uint8List> downloadFaceRef(String path) => _db.storage.from(_docsBucket).download(path);

  static Future<String> reviewFaceRef(int workerId, bool approve) async =>
      '${await _db.rpc('review_face_ref', params: {'p_worker': workerId, 'p_approve': approve})}';

  static Future<String> resetFaceRef(int workerId) async =>
      '${await _db.rpc('reset_face_ref', params: {'p_worker': workerId})}';

  /// هەموو ئەوانەی وێنەی سەرەکییان ناردووە
  static Future<List<PendingFace>> allFaces() async {
    final rows = await _db.rpc('all_faces') as List;
    return [for (final r in rows) PendingFace.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<PendingFace>> pendingFaces() async {
    final rows = await _db.rpc('pending_faces') as List;
    return [for (final r in rows) PendingFace.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<String> flagFace(int workerId, String? photo, {String note = ''}) async =>
      '${await _db.rpc('flag_face', params: {'p_worker': workerId, 'p_photo': photo, 'p_note': note})}';

  static Future<List<FaceFlag>> faceFlags(DateTime date) async {
    final rows = await _db.rpc('face_flags_report', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) FaceFlag.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<CheckItem>> checksReport(DateTime date) async {
    final rows = await _db.rpc('checks_report', params: {'p_date': ymd(date)}) as List;
    return [for (final r in rows) CheckItem.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static final Map<String, (DateTime, Future<String?>)> _photoUrls = {};

  /// لینکەکان ١ کاتژمێر کار دەکەن؛ دوای ٥٠ خولەک لینکی نوێ وەردەگیرێت
  /// (ئەپی سەرپەرشتیار لەسەر کۆمپیوتەر چەند کاتژمێر کراوە دەمێنێتەوە)
  static Future<String?> _signed(
      Map<String, (DateTime, Future<String?>)> cache, String bucket, String path) {
    final hit = cache[path];
    if (hit != null && DateTime.now().difference(hit.$1) < const Duration(minutes: 50)) return hit.$2;
    final f = () async {
      try {
        return await _db.storage.from(bucket).createSignedUrl(path, 3600);
      } catch (e) {
        cache.remove(path);
        return null;
      }
    }();
    cache[path] = (DateTime.now(), f);
    return f;
  }

  /// لینکی کاتی (١ کاتژمێر) بۆ بینینی سێلفی؛ null ئەگەر هێشتا بار نەکرابێت
  static Future<String?> photoUrl(String path) => _signed(_photoUrls, 'selfies', path);

  static Future<List<TrackPoint>> workerTrack(int workerId, DateTime date) async {
    final rows = await _db.rpc('worker_track', params: {'p_worker': workerId, 'p_date': ymd(date)}) as List;
    return [for (final r in rows) TrackPoint.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  // ── سەرپەرشتیار ───────────────────────────────────────────────────────

  static Future<int> pendingCount() async {
    try {
      final a = await _db.from('worker_requests').count().eq('status', 'pending');
      final b = await _db.from('adjustments').count().eq('status', 'pending');
      return a + b;
    } catch (_) {
      return 0;
    }
  }

  /// ئیزافییە پێشنیارکراوەکانی چاودێران (چاوەڕوانی سەرپەرشتیار)
  static Future<List<AttAdjustment>> pendingOvertime() async {
    final rows = await _db
        .from('adjustments')
        .select('*, workers(name, team), fine_reasons(title)')
        .eq('status', 'pending')
        .order('created_at') as List;
    return [for (final r in rows) AttAdjustment.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// → 'ok' | 'forbidden' | 'not_found' | 'already'
  static Future<String> reviewAdjustment(int id, bool approve, {String note = ''}) async =>
      '${await _db.rpc('review_adjustment', params: {'p_id': id, 'p_approve': approve, 'p_note': note})}';

  static Future<String> review(int id, bool approve, {String note = '', List<AttShiftSalary>? shifts}) async {
    final r = await _db.rpc(
      'review_request',
      params: {
        'p_id': id,
        'p_approve': approve,
        'p_note': note.trim(),
        'p_shifts': shifts == null ? null : [for (final s in shifts) s.toJson()],
      },
    );
    return '$r';
  }

  static Future<List<AttTeam>> teams() async {
    final rows = await OfflineCache.fetch('teams', () => _db.from('teams').select().order('sort')) as List;
    return [for (final r in rows) AttTeam.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> saveTeam(String key, String name, {bool? worksTogether, bool? detailedTracking}) => _db
      .from('teams')
      .update({'name': name.trim(), 'works_together': ?worksTogether, 'detailed_tracking': ?detailedTracking})
      .eq('key', key);

  /// 🚦 قۆناغی ٢ بۆ یەک تیم (پایلۆت) — تەنها سەرپەرشتیار
  static Future<void> setTeamPhase2(String key, bool on) =>
      _db.from('teams').update({'self_attendance': on}).eq('key', key);

  /// 📱 ئامادەبوونی خۆکار تەنها بۆ یەک تیم — تەنها سەرپەرشتیار
  static Future<void> setTeamAuto(String key, bool on) => _db.from('teams').update({'phone_auto': on}).eq('key', key);

  /// 🕌 تیمەکە هەینیش کار دەکات؟ (لە ئەمڕۆوە) → 'ok' | 'forbidden' | 'invalid'
  static Future<String> setTeamFriday(String key, bool on) async =>
      '${await _db.rpc('set_team_friday', params: {'p_team': key, 'p_on': on})}';

  static Future<void> saveShift(String key, String name) =>
      _db.from('shifts').update({'name': name.trim()}).eq('key', key);

  /// کاتەکان: "team/shift" ← TeamHours
  static Future<Map<String, TeamHours>> teamHours() async {
    final rows = await OfflineCache.fetch('team_hours', () => _db.from('team_shift_hours').select()) as List;
    return {
      for (final r in rows)
        '${(r as Map)['team']}/${r['shift']}': TeamHours(
          start: hhmm(r['start_time']),
          end: hhmm(r['end_time']),
          deadline: hhmm(r['deadline']),
        ),
    };
  }

  static Future<void> saveTeamHours(String team, String shift, TeamHours h) {
    String? t(String v) => v.isEmpty ? null : v;
    return _db.from('team_shift_hours').upsert({
      'team': team,
      'shift': shift,
      'start_time': t(h.start),
      'end_time': t(h.end),
      'deadline': t(h.deadline),
    });
  }

  static Future<List<AttWorker>> workers({String? team, bool includeInactive = false}) async {
    var q = _db.from('workers').select('*, worker_shifts(shift, monthly_salary, team, currency)');
    if (team != null) q = q.eq('team', team);
    if (!includeInactive) q = q.eq('active', true);
    final rows = await OfflineCache.fetch('workers/${team ?? ''}/$includeInactive', () => q.order('name')) as List;
    return [for (final r in rows) AttWorker.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  // ── پرۆفایلی کرێکار ───────────────────────────────────────────────

  static const _docsBucket = 'worker_docs';

  static Future<AttWorker?> worker(int id) async {
    final r = await _db.from('workers').select('*, worker_shifts(shift, monthly_salary, team, currency)').eq('id', id).maybeSingle();
    return r == null ? null : AttWorker.fromMap(r);
  }

  /// زانیاری هەستیار؛ null ئەگەر هێشتا نەنووسرابێت یان دەسەڵات نەبێت
  static Future<WorkerPrivate?> workerPrivate(int id) async {
    final r = await _db.from('worker_private').select().eq('worker_id', id).maybeSingle();
    return r == null ? null : WorkerPrivate.fromMap(r);
  }

  /// کرێکار/چاودێر: تەنها ڕۆژی لەدایکبوونی خۆی (باقی زانیاری کەسی تەنها بۆ سەرپەرشتیارە)
  static Future<DateTime?> myBirthDate() async {
    final r = await _db.rpc('my_birth_date');
    return r == null ? null : DateTime.tryParse('$r');
  }

  static Future<void> saveWorkerPrivate(int id, WorkerPrivate p) => _db.from('worker_private').upsert(p.toRow(id));

  static Future<void> saveWorkerProfile(
    int id, {
    required String job,
    DateTime? hireDate,
    required String phone,
    bool? hasPhone,
    bool? foreignWorker,
    String? title,
    num? foodAllowance,
    String? payrollGroup,
    String? payMode,
  }) => _db
      .from('workers')
      .update({
        'job': job,
        'has_phone': ?hasPhone,
        'foreign_worker': ?foreignWorker,
        if (title != null) 'title': title.trim().isEmpty ? null : title.trim(),
        'food_allowance': ?foodAllowance,
        'pay_mode': ?payMode,
        if (payrollGroup != null) 'payroll_group': payrollGroup.trim().isEmpty ? null : payrollGroup.trim(),
        'hire_date': hireDate == null ? null : ymd(hireDate),
        'phone': phone.trim().isEmpty ? null : phone.trim(),
      })
      .eq('id', id);

  static Future<List<WorkerDocument>> documents(int workerId) async {
    final rows = await _db.from('worker_documents').select().eq('worker_id', workerId).order('created_at') as List;
    return [for (final r in rows) WorkerDocument.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// هەموو بەڵگەنامەکانی هەموو کارمەندان (سەرپەرشتیار): (workerId, بەڵگەنامە)
  static Future<List<(int, WorkerDocument)>> allDocuments() async {
    final rows = await _db.from('worker_documents').select().order('created_at') as List;
    return [
      for (final r in rows)
        (((r as Map)['worker_id'] as num).toInt(), WorkerDocument.fromMap(Map<String, dynamic>.from(r))),
    ];
  }

  static String _newName() => DateTime.now().microsecondsSinceEpoch.toRadixString(36);

  /// وێنەی پرۆفایل دادەنێت (وێنەی کۆن دەسڕێتەوە)
  static Future<void> setWorkerPhoto(int workerId, Uint8List bytes, {String? oldPath}) async {
    final path = '$workerId/photo_${_newName()}.jpg';
    await _db.storage
        .from(_docsBucket)
        .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    await _db.from('workers').update({'photo': path}).eq('id', workerId);
    if (oldPath != null) {
      try {
        await _db.storage.from(_docsBucket).remove([oldPath]);
      } catch (_) {}
    }
  }

  static Future<void> addDocument(int workerId, String title, Uint8List bytes,
      {String relation = '', String person = ''}) async {
    final path = '$workerId/doc_${_newName()}.jpg';
    await _db.storage
        .from(_docsBucket)
        .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    await _db.from('worker_documents').insert({
      'worker_id': workerId,
      'title': title.trim(),
      'path': path,
      'relation': relation,
      'person': relation.isEmpty ? '' : person.trim(),
    });
  }

  /// وێنەی بەڵگەنامە (بۆ PDF)
  static Future<Uint8List> docBytes(String path) => _db.storage.from(_docsBucket).download(path);

  static Future<void> deleteDocument(WorkerDocument d) async {
    await _db.from('worker_documents').delete().eq('id', d.id);
    try {
      await _db.storage.from(_docsBucket).remove([d.path]);
    } catch (_) {}
  }

  static final Map<String, (DateTime, Future<String?>)> _docUrls = {};

  /// لینکی کاتی بۆ وێنە یان بەڵگەنامەیەک
  static Future<String?> docUrl(String path) => _signed(_docUrls, _docsBucket, path);

  /// زیادکردن یان دەستکاریی ڕاستەوخۆی سەرپەرشتیار
  /// → ژمارەی (id) کەسەکە
  static Future<int> saveWorker({
    int? id,
    required String team,
    required String name,
    String phone = '',
    String note = '',
    String? job,
    required List<AttShiftSalary> shifts,
  }) async {
    final row = {
      'job': ?job,
      'team': team,
      'name': name.trim(),
      'phone': phone.trim().isEmpty ? null : phone.trim(),
      'note': note.trim().isEmpty ? null : note.trim(),
    };
    final int wid;
    if (id == null) {
      final r = await _db.from('workers').insert(row).select('id').single();
      wid = (r['id'] as num).toInt();
    } else {
      await _db.from('workers').update(row).eq('id', id);
      wid = id;
    }
    final keep = shifts.map((s) => s.shift).toList();
    var del = _db.from('worker_shifts').delete().eq('worker_id', wid);
    if (keep.isNotEmpty) del = del.not('shift', 'in', '(${keep.join(',')})');
    await del;
    if (shifts.isNotEmpty) {
      await _db.from('worker_shifts').upsert([
        for (final s in shifts) {'worker_id': wid, 'shift': s.shift, 'monthly_salary': s.salary, 'currency': s.currency},
      ]);
    }
    return wid;
  }

  /// تیمی شەفتێک (null = هەمان تیمی سەرەکی)
  static Future<void> setShiftTeam(int workerId, String shift, String? team) =>
      _db.from('worker_shifts').update({'team': team}).eq('worker_id', workerId).eq('shift', shift);

  static Future<void> setWorkerActive(int id, bool active) => _db
      .from('workers')
      .update({'active': active, 'removed_at': active ? null : DateTime.now().toUtc().toIso8601String()})
      .eq('id', id);

  static Future<List<AttSubmission>> submissions(DateTime date) async {
    final rows = await _db.from('submissions').select().eq('work_date', ymd(date)) as List;
    return [for (final r in rows) AttSubmission.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// لیستە نێردراوەکانی مانگێک: (تیم، شەفت، ڕۆژ)
  static Future<Set<(String, String, DateTime)>> sentLists(DateTime month) async {
    final rows = await _db
        .from('submissions')
        .select('team, shift, work_date')
        .gte('work_date', ymd(DateTime(month.year, month.month)))
        .lt('work_date', ymd(DateTime(month.year, month.month + 1))) as List;
    return {for (final r in rows.cast<Map>()) ('${r['team']}', '${r['shift']}', DateTime.parse('${r['work_date']}'))};
  }

  static Future<void> deleteAdjustment(int id) => _db.from('adjustments').delete().eq('id', id);

  /// لیستی مووچەی مانگ (سەرپەرشتیار) — بۆ Excel
  static Future<List<PayrollRow>> payroll(DateTime month) async {
    final rows = await _db.rpc('payroll', params: {'p_month': ymd(DateTime(month.year, month.month))}) as List;
    return [for (final r in rows) PayrollRow.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// 📊 چەند ڕۆژی هەر مانگێک ئامادەبوونی بۆ تۆمار کراوە (تەنها سەرپەرشتیار) → {یەکەمی مانگ: ڕۆژ}
  static Future<Map<DateTime, int>> attendanceCoverage(DateTime from, DateTime to) async {
    final rows = await _db.rpc('attendance_coverage', params: {'p_from': ymd(from), 'p_to': ymd(to)}) as List;
    return {
      for (final r in rows)
        DateTime.parse('${(r as Map)['month']}'): (r['days'] as num?)?.toInt() ?? 0,
    };
  }

  static Future<List<AttReportRow>> monthReport(DateTime month) async {
    final rows = await _db.rpc('month_report', params: {'p_month': ymd(DateTime(month.year, month.month))}) as List;
    return [for (final r in rows) AttReportRow.fromMap(Map<String, dynamic>.from(r as Map))];
  }
}
