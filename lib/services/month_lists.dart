// lib/services/month_lists.dart
//
// 📋 لیستە نەنێردراوەکانی ئامادەبوونی مانگێک.
// لە مووچەدا ڕۆژی بێ لیست پارەی نییە، بۆیە هەموو ڕۆژێکی کاری مانگەکە دەژمێردرێت. «ڕاپۆرتی چاودێران»
// بۆ ئەمە ناشێت: ڕۆژەکان لە یەکەم ناردنی هەر تیمێکەوە دەژمێرێت، بۆیە تیمێک کە لە کۆتایی مانگەوە
// دەستی بە ناردن کردووە لەوێ «هیچی کەم نییە».
import 'attendance_service.dart';
import 'server_clock.dart';

/// تیم و شەفتێک لە مانگێکدا
class ListGap {
  const ListGap({required this.team, required this.shift, this.people = 0, this.missing = 0, this.expected = 0});

  final String team, shift;

  /// ئەوانەی مووچەیان بە پێی ڕۆژی کارە (لیست کار لە مووچەی جێگیر ناکات)
  final int people;

  /// ڕۆژانی کاری بێ لیست، لە کۆی ڕۆژانی کار
  final int missing, expected;

  /// ڕۆژ × کەس: ئەو ڕۆژانەی کە پارەیان بۆ ناژمێردرێت
  int get lost => people * missing;
}

class MonthLists {
  const MonthLists(this.gaps, {this.days = 0, this.workDays = 0});

  final List<ListGap> gaps;

  /// ڕۆژانێک کە ئامادەبوونی هەر کەسێکیان تێدا تۆمار کراوە، لە کۆی ڕۆژانی کار
  final int days, workDays;

  int get expected => gaps.fold(0, (a, g) => a + g.expected);
  int get missing => gaps.fold(0, (a, g) => a + g.missing);

  /// هیچ لیستێک نەنێردراوە بەڵام ئامادەبوون تۆمار کراوە: مانگەکە لە Excel ـەوە هاتووە
  bool get imported => missing == expected && days > 0 && days >= workDays * .6;

  /// بەشی ئەو ڕۆژانەی لیستیان هەیە (0–1)؛ لیستی تیمێکی 100 کەسی لە هی تیمێکی 5 کەسی گرنگترە
  double get covered {
    final all = gaps.fold(0, (a, g) => a + g.people * g.expected);
    return all == 0 ? 1 : 1 - gaps.fold(0, (a, g) => a + g.lost) / all;
  }

  /// ئەوانەی لیستیان کەمە: زۆرترین کاریگەری لەسەر مووچە لە سەرەوە
  List<ListGap> get worst =>
      [...gaps.where((g) => g.missing > 0)]..sort((a, b) => b.lost != a.lost ? b.lost - a.lost : b.missing - a.missing);

  /// [sent]: لیستە نێردراوەکان (تیم، شەفت، ڕۆژ). ئەمڕۆ ناژمێردرێت: لیستەکەی هێشتا کاتی ماوە.
  static MonthLists of({
    required DateTime month,
    required DateTime today,
    required List<AttWorker> workers,
    required Iterable<DateTime> holidays,
    required Set<(String, String, DateTime)> sent,
    int days = 0,
  }) {
    final off = {for (final h in holidays) DateTime(h.year, h.month, h.day)};
    final end = DateTime(today.year, today.month, today.day);
    final work = [
      for (var d = DateTime(month.year, month.month);
          d.month == month.month && d.isBefore(end);
          d = DateTime(d.year, d.month, d.day + 1))
        if (d.weekday != DateTime.friday && !off.contains(d)) d,
    ];
    final people = <(String, String), int>{};
    for (final w in workers) {
      if (!w.active || w.payMode != 'attendance') continue;
      for (final s in w.shifts) {
        final team = s.team ?? w.team;
        // چاودێران خۆیان لیستیان نییە: بە ناردنی لیستی تیمەکەیان تۆمار دەکرێن
        if (team != 'supervisors') people.update((team, s.shift), (n) => n + 1, ifAbsent: () => 1);
      }
    }
    return MonthLists([
      for (final MapEntry(key: (team, shift), value: n) in people.entries)
        ListGap(
          team: team,
          shift: shift,
          people: n,
          expected: work.length,
          missing: work.where((d) => !sent.contains((team, shift, d))).length,
        ),
    ], days: days, workDays: work.length);
  }

  /// [days] ئەگەر پێشتر زانراوە (داشبۆرد هەموو مانگەکان بە یەک جار دەهێنێت)
  static Future<MonthLists> load(DateTime month, {int? days}) async {
    final first = DateTime(month.year, month.month), last = DateTime(month.year, month.month + 1, 0);
    final (workers, holidays, sent, cover) = await (
      AttendanceService.workers(),
      AttendanceService.holidays(year: month.year),
      AttendanceService.sentLists(month),
      days != null ? Future.value({first: days}) : AttendanceService.attendanceCoverage(first, last),
    ).wait;
    return of(
      month: month,
      today: ServerClock.now(),
      workers: workers,
      holidays: [for (final h in holidays) h.day],
      sent: sent,
      days: cover[first] ?? 0,
    );
  }
}
