// lib/services/payroll_order.dart
//
// 🔢 لیستی مووچە بە هەمان ڕیزبەندی دوایین لیستی کۆمپانیا کە لە Excel ـەوە هاوردە کراوە، نەک بە پیتی ئەلفوبێ.
// کەسێکی نوێ دەچێتە کۆتایی گرووپی خۆی (کابیسە، ناوبازاڕ، سەر گڵابە…).
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'attendance_service.dart';
import 'ops_service.dart' show ClosedMonth, MonthLock;
import 'payroll_excel.dart';
import 'payroll_import.dart' show importKey;

class PayrollOrder {
  PayrollOrder._();

  /// بۆ تاقیکردنەوە: لەبری Supabase
  static Future<List<ClosedMonth>> Function() monthsLoader = MonthLock.list;
  static Future<List<PayrollRow>> Function(DateTime month) rowsLoader = AttendanceService.payroll;

  /// لیستی ئەو مانگە لە Excel ـی کۆمپانیاوە هاتووە (ئەم دەقە لە فەنکشنی import_month_payroll دایە)
  static bool isCompanyList(ClosedMonth m) => m.closedBy.startsWith('هاوردەکردنی Excel');

  /// [rows] وەک لیستی کۆمپانیا. ئەگەر لیستی کۆمپانیا نەبێت یان نەخوێنرێتەوە، وەک خۆیان دەمێننەوە.
  static Future<List<PayrollRow>> apply(List<PayrollRow> rows, DateTime month) async {
    try {
      final m = DateTime(month.year, month.month);
      final lists = [
        for (final c in await monthsLoader())
          if (isCompanyList(c)) DateTime(c.month.year, c.month.month),
      ]..sort();
      if (lists.isEmpty || lists.contains(m)) return rows;
      final model = lists.lastWhere((x) => x.isBefore(m), orElse: () => lists.first);
      return like(rows, await rowsLoader(model));
    } catch (e) {
      debugPrint('⚠️ payroll order: $e');
      return rows;
    }
  }

  /// [rows] بە ڕیزبەندی [company]، پەڕە بە پەڕە
  static List<PayrollRow> like(List<PayrollRow> rows, List<PayrollRow> company) {
    final model = {for (final g in payrollGroups(company)) g.sheet: g.rows};
    final mornings = {
      for (final r in rows)
        if (r.shift == 'morning' && r.workerId != 0) (r.workerId, r.title),
    };
    return [for (final g in payrollGroups(rows)) ..._sheetLike(g.rows, model[g.sheet] ?? const [], mornings)];
  }

  static List<PayrollRow> _sheetLike(List<PayrollRow> rows, List<PayrollRow> model, Set<(int, String)> mornings) {
    if (model.isEmpty) return rows;
    final found = <PayrollRow, int>{};
    final free = [for (var i = 0; i < model.length; i++) i];
    // هەمان کەس لە هەمان کاردا (کەسێک دەکرێت دوو ڕیزی هەبێت: جادە و کابیسە). سەرەتا بە تۆمارەکەی، پاشان بە ناو.
    bool sameWork(PayrollRow a, PayrollRow b) =>
        payrollPlace(a.title) == payrollPlace(b.title) || a.monthlySalary == b.monthlySalary;
    for (final same in <bool Function(PayrollRow, PayrollRow)>[
      (a, b) => a.workerId != 0 && a.workerId == b.workerId,
      (a, b) => importKey(a.name) == importKey(b.name),
    ]) {
      for (final r in rows) {
        if (found.containsKey(r)) continue;
        final i = free.indexWhere((i) => same(r, model[i]) && sameWork(r, model[i]));
        if (i >= 0) found[r] = free.removeAt(i);
      }
    }
    // کاری ئێواران لە ئەپەکەدا ناونیشانی خۆی نییە و هی بەیانیان دەنووسێت («سەر کابیسە»)؛
    // کۆمپانیا کارەکەی ئێواران دەنووسێت («سەر گڵابە»).
    String title(PayrollRow r) {
      final i = found[r];
      final own = r.shift != 'evening' || !mornings.contains((r.workerId, r.title));
      if (own || i == null || r.monthlySalary != model[i].monthlySalary) return r.title;
      return payrollPlace(r.title) == payrollPlace(model[i].title) ? r.title : model[i].title;
    }

    final order = [
      for (final (i, r) in rows.indexed)
        (found[r]?.toDouble() ?? _endOfGroup(payrollPlace(r.title), model) + .5, i, r),
    ]..sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
    return [
      for (final (_, _, r) in order) title(r) == r.title ? r : r.withTitle(title(r)),
    ];
  }

  /// کۆتا ڕیزی گرووپی [work] لە لیستەکەدا. چەند کەسێکی کەم لەناو گرووپێکی تردا بە گرووپ ناژمێردرێن.
  static int _endOfGroup(String work, List<PayrollRow> model) {
    final runs = <(int end, int size)>[];
    for (final (i, r) in model.indexed) {
      if (payrollPlace(r.title) != work) continue;
      if (runs.isNotEmpty && runs.last.$1 == i - 1) {
        runs.last = (i, runs.last.$2 + 1);
      } else {
        runs.add((i, 1));
      }
    }
    if (runs.isEmpty) return model.length;
    final biggest = runs.map((x) => x.$2).reduce(math.max);
    return runs.lastWhere((x) => x.$2 * 4 >= biggest).$1;
  }
}
