// lib/services/my_month.dart
//
// 🧮 مانگێکی کارمەند: ڕۆژەکان و پارەکەی.
// کارتی پەڕەی یەکەم و «مووچە و لێبڕینەکانم» هەردووکیان لێرەوە دەخوێننەوە،
// بۆیە هەرگیز دوو ژمارەی جیاواز پیشان نادەن.
import 'package:flutter/foundation.dart';

import 'attendance_service.dart';
import 'same_person.dart';
import 'server_clock.dart';

/// دۆخی هەر ڕۆژێکی مانگ لە ڕۆژژمێرەکەدا
enum MonthDay { paid, friday, leave, absent, missing, today, future }

@immutable
class MyMonth {
  const MyMonth(
    this.month, {
    this.workerId,
    this.rows = const [],
    this.adjustments = const [],
    this.unpaid = const [],
    this.leaves = const [],
    this.places = const {},
  });

  final DateTime month;
  final int? workerId;
  final List<AttReportRow> rows;
  final List<AttAdjustment> adjustments;

  /// ڕۆژانی بێ پارە و هۆکارەکەیان
  final List<UnpaidDay> unpaid;
  final List<Leave> leaves;

  /// دوو تۆماری هەمان کەس (دوو مووچە): ژمارەی تۆمار ← ناوی کارەکەی
  final Map<int, String> places;

  /// مووچەکە لە چەند شوێن یان شەفتەوە دێت
  bool get split => rows.length > 1;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  static Future<MyMonth> Function(DateTime month)? loader;

  /// دوایین مانگی ئێستا کە بار کرا: «مووچە و لێبڕینەکانم» یەکسەر پیشانی دەدات و پاشان نوێی دەکاتەوە
  static MyMonth? _latest;
  static MyMonth? latestOf(int? workerId, DateTime month) {
    final m = _latest;
    return m != null && m.workerId == workerId && m.month.year == month.year && m.month.month == month.month ? m : null;
  }

  static Future<MyMonth> load(DateTime month, {int? workerId}) async {
    if (loader case final fake?) return fake(month);
    final (rows, adjustments, unpaid, leaves) = await (
      AttendanceService.myMonth(month),
      AttendanceService.adjustments(month),
      // ئەگەر سێرڤەر کۆن بێت: تەنها ئامادەنەبوونەکان
      AttendanceService.myUnpaidDays(month).catchError((Object _) async => [
            for (final (d, sh) in await AttendanceService.myAbsences(month)) UnpaidDay(d, sh),
          ]),
      AttendanceService.leaves(workerId: workerId).catchError((Object _) => <Leave>[]),
    ).wait;
    // تەنها ئەوانەی دوو تۆماریان هەیە پێویستیان بە ناوی شوێنەکانە
    final places = rows.map((r) => r.workerId).toSet().length < 2
        ? const <int, String>{}
        : await SamePerson.records()
            .then((l) => {for (final p in l) p.id: p.label})
            .catchError((Object _) => <int, String>{});
    final m = MyMonth(month,
        workerId: workerId, rows: rows, adjustments: adjustments, unpaid: unpaid, leaves: leaves, places: places);
    if (m.isCurrent) _latest = m;
    return m;
  }

  bool get isCurrent {
    final now = ServerClock.now();
    return month.year == now.year && month.month == now.month;
  }

  /// چەند ڕۆژی مانگ دەژمێردرێت (ئەم مانگە: تەنها ڕۆژە تێپەڕیوەکان، بێ ئەمڕۆ)
  int get span => isCurrent ? (ServerClock.now().day - 1).clamp(0, 30) : 30;

  /// تەنها چەند ڕۆژێکی دیاریکراو: ئیشی شەفت، یان شەفتێک کە ئیتر نەیماوە
  bool isStint(AttReportRow r) => r.isShiftWork || !r.active;

  // ڕیزی چەند ڕۆژێک ڕۆژەکانی خۆی هەیە؛ ڕۆژە گوازراوەکان لە ڕیزی بنەڕەتی دەرهاتوون
  int paidDays(AttReportRow r) =>
      isStint(r) ? (r.paidDays ?? r.daysPresent) : (span - r.daysAbsent - r.movedDays).clamp(0, span);

  /// ڕۆژانی دوای لابردنی شەفتێک ئامادەنەبوون نین
  int absentDays(AttReportRow r) => isStint(r) ? 0 : r.daysAbsent;

  /// ڕۆژانێک کە بەڕاستی وەک ئامادەنەبوو تۆمار کراون (سێرڤەری کۆن: هەموو ڕۆژە بێ پارەکان)
  num get absentCount => unpaid.isEmpty ? sum(absentDays) : unpaid.where((u) => u.absent).length;

  /// ڕۆژانێک کە لیستیان نەنێردراوە: کارمەندەکە هۆکاری نییە، بۆیە نابێت وەک نەهاتن پیشان بدرێت
  int get missingCount => unpaid.where((u) => !u.absent).length;
  num dayPay(AttReportRow r) => r.monthlyRate / 30;
  num basePay(AttReportRow r) => isStint(r) ? r.salary - r.absenceDeduction : (dayPay(r) * paidDays(r)).round();
  // خەرجیی خواردن یان هەر زیادەیەکی تر کە لە net ـدایە
  num extra(AttReportRow r) => r.net - (r.salary - r.absenceDeduction - r.deductions + r.overtime);
  num earned(AttReportRow r) => basePay(r) + r.overtime - r.deductions + extra(r);

  num sum(num Function(AttReportRow) f) => rows.fold<num>(0, (a, r) => a + f(r));

  /// ئەم مانگە: پارەی ڕۆژە تێپەڕیوەکان؛ مانگێکی تەواوبوو: پارەی کۆتایی
  num get total => isCurrent ? sum(earned) : sum((r) => r.net);

  List<UnpaidDay> unpaidOn(DateTime d) =>
      unpaid.where((u) => u.day.year == d.year && u.day.month == d.month && u.day.day == d.day).toList();

  /// دۆخی هەر ڕۆژێک: 1 ← دۆخ
  Map<int, MonthDay> get days {
    final now = ServerClock.now();
    final last = DateTime(month.year, month.month + 1, 0).day;
    return {
      for (var d = 1; d <= last; d++) d: isCurrent && d >= now.day ? (d == now.day ? MonthDay.today : MonthDay.future) : _past(d),
    };
  }

  MonthDay _past(int d) {
    final date = DateTime(month.year, month.month, d);
    final un = unpaidOn(date);
    if (un.any((u) => u.absent)) return MonthDay.absent;
    if (un.isNotEmpty) return MonthDay.missing;
    if (leaves.any((l) => l.status == 'approved' && !date.isBefore(_day(l.from)) && !date.isAfter(_day(l.to)))) {
      return MonthDay.leave;
    }
    return date.weekday == DateTime.friday ? MonthDay.friday : MonthDay.paid;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);
}
