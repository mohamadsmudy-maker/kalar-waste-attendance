// lib/services/dashboard_data.dart
//
// 📊 داتای داشبۆردی ئامار (لە لیستی مووچەوە): بۆ پەڕەکە و ڕاپۆرتی PDF.
// «بەپێی ڕۆژی هاتن» = کۆی ڕۆژانی کار ÷ 30.
import 'dart:ui' show Color;

import 'payroll_excel.dart';

/// پیشەکان: ناو و ڕەنگ (بۆ چارت و PDF)
const dashJobs = [
  ('worker', 'کرێکار', Color(0xFF14563C)), // سەوزی تۆخی لۆگۆکە
  ('driver', 'شۆفێر', Color(0xFF2D6BCF)),
  ('supervisor', 'چاودێر', Color(0xFF7B3FB5)),
  ('staff', 'ستاف (ئیدارە)', Color(0xFF8A5A00)),
];

/// کورتەی یەک پیشە لە یەک مانگدا
class JobMonth {
  JobMonth();

  final Set<int> people = {};
  num days = 0;
  num salary = 0;

  int get count => people.length;

  /// ژمارەی کەس بەپێی ڕۆژی هاتن (ڕۆژەکان ÷ ٣٠)
  double get equivalent => days / 30;

  /// ڕێژەی ئامادەبوون: ژمارە بەپێی ڕۆژ ÷ ژمارەی کەس
  double? get rate => count == 0 ? null : (equivalent / count).clamp(0, 1).toDouble();
}

/// کورتەی مانگێک
class MonthSummary {
  MonthSummary(this.month, List<PayrollRow> rows) {
    for (final r in rows) {
      final j = by.putIfAbsent(r.job, JobMonth.new);
      j.people.add(r.workerId);
      j.days += r.workDays;
      j.salary += r.net;
      salary += r.net;
      if (r.workerId > 0) {
        _ids.add(r.workerId);
      } else {
        _unlinked++;
      }
    }
  }

  final Set<int> _ids = {};
  int _unlinked = 0;

  /// ژمارەی کەس لە لیستی مووچە (هەر کەسێک یەک جار، تەنانەت ئەگەر لە دوو شەفت بێت)
  int get people => _ids.length + _unlinked;

  final DateTime month;
  final Map<String, JobMonth> by = {};
  num salary = 0;

  JobMonth job(String j) => by[j] ?? JobMonth();
  bool get empty => by.isEmpty;
}

