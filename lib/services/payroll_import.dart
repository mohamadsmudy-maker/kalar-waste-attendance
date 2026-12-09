// lib/services/payroll_import.dart
//
// 📥 هاوردەکردنی لیستی مووچەی مانگێک لە Excel (هەمان شێوەی لیستی کۆمپانیا):
//   پەڕەکان: ئیدارە، شارەوانی (یان هەر پەڕەیەکی تایبەت)، شۆفێران، شۆفێر ئێواران،
//   بەیانیان، ئێواران، ژینگەی بیانی، پووختەی مووچە.
// ستوونەکان بە ناونیشانەکانیان دەدۆزرێنەوە (ڕیزبەندییان گرنگ نییە).
// ئەنجام وەک «مانگی داخراو» هەڵدەگیرێت: داشبۆرد، Excel و پسوولەکان ئەم ژمارانە پیشان دەدەن.
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'xlsx_reader.dart';
import 'xlsx_writer.dart';

SupabaseClient get _db => Supabase.instance.client;

/// ڕێکخستنی دەق بۆ بەراورد: ي/ى→ی، ك→ک، ة→ە، ڕ→ر، ێ→ی، ۆ→و، ڵ→ل، أ/إ/آ→ا، بێ بۆشایی
String importKey(String s) {
  const map = {
    'ي': 'ی', 'ى': 'ی', 'ك': 'ک', 'ة': 'ە', 'ڕ': 'ر', 'ێ': 'ی', 'ۆ': 'و', 'ڵ': 'ل',
    'أ': 'ا', 'إ': 'ا', 'آ': 'ا', 'ھ': 'ه', 'ؤ': 'و',
  };
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    if (RegExp(r'[\s‌‍ـً-ٟ()\-_/.:،,]').hasMatch(ch)) continue;
    b.write(map[ch] ?? ch);
  }
  return b.toString();
}

/// ژمارەی عەرەبی/فارسی → لاتینی
String _latinDigits(String s) {
  const a = '٠١٢٣٤٥٦٧٨٩', p = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = a.indexOf(ch), j = p.indexOf(ch);
    b.write(i >= 0 ? '$i' : j >= 0 ? '$j' : ch);
  }
  return b.toString();
}

/// (ژمارە، بە دۆلار؟) — "$300"، "1,250"، 300.0
(num?, bool) _money(Object? v) {
  if (v == null) return (null, false);
  if (v is num) return (v, false);
  final s = _latinDigits('$v');
  final usd = s.contains(r'$');
  final n = num.tryParse(s.replaceAll(RegExp(r'[^\d.\-]'), ''));
  return (n, usd);
}

String _phone(Object? v) {
  if (v == null) return '';
  var d = _latinDigits(v is num ? v.toStringAsFixed(0) : '$v').replaceAll(RegExp(r'\D'), '');
  if (d.length == 10 && d.startsWith('7')) d = '0$d';
  return d;
}

String _text(Object? v) {
  if (v == null) return '';
  if (v is num) return v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  return '$v'.trim().replaceAll(RegExp(r'\s+'), ' ');
}

/// جۆری پەڕە
class ImportSheetKind {
  const ImportSheetKind({required this.job, required this.shift, this.foreign = false, this.group});

  /// office (ئیدارە: کارمەند/چاودێر) | driver | worker | staff (پەڕەی تایبەت)
  final String job;
  final String shift;
  final bool foreign;

  /// پەڕەی تایبەت (بۆ نموونە «شارەوانی»)
  final String? group;
}

ImportSheetKind? sheetKind(String sheetName, String heading) {
  final n = importKey(sheetName), h = importKey(heading);
  if (n.contains('پوختە') || n.contains('پووختە')) return null;
  bool has(String k) => n.contains(importKey(k));
  final evening = has('ئێواران') || (!has('بەیانیان') && h.contains(importKey('ئێواران')));
  final shift = evening ? 'evening' : 'morning';
  if (has('بیانی') || (h.contains(importKey('بیانی')) && !has('ئیدارە'))) {
    return const ImportSheetKind(job: 'worker', shift: 'morning', foreign: true);
  }
  if (has('ئیدارە')) return const ImportSheetKind(job: 'office', shift: 'morning');
  if (has('شۆفێر') || (!has('بەیانیان') && !has('ئێواران') && h.contains(importKey('شۆفێر')))) {
    return ImportSheetKind(job: 'driver', shift: shift);
  }
  if (has('بەیانیان') || has('ئێواران') || h.contains(importKey('ژینگەپارێز'))) {
    return ImportSheetKind(job: 'worker', shift: shift);
  }
  // هەر پەڕەیەکی تر (بۆ نموونە «شارەوانی»): کارمەندانی ئەو لایەنە
  return ImportSheetKind(job: 'staff', shift: 'morning', group: sheetName.trim());
}

/// ڕیزێکی لیستەکە
class ImportRow {
  ImportRow({
    required this.sheet,
    required this.kind,
    required this.name,
    this.title = '',
    this.phone = '',
    this.food = 0,
    this.monthly = 0,
    this.workDays = 30,
    this.daily = 0,
    this.overtimeDays = 0,
    this.deductions = 0,
    this.bonus = 0,
    this.notes = '',
    this.net = 0,
    this.usd = false,
  });

  final String sheet;
  final ImportSheetKind kind;
  final String name, title, phone, notes;
  final num food, monthly, daily, overtimeDays, deductions, bonus, net;
  final int workDays;

  /// بڕەکان بە دۆلارن (کرێکاری بیانی)
  final bool usd;

  /// دوای هەڵسەنگاندن لە سێرڤەر
  int? workerId;
  String matchedName = '';
  String matchedBy = '';

  /// نرخی دینار (بۆ دۆلار × نرخ)
  Map<String, dynamic> toJson(num rate) {
    // دینار، بە ژمارەی تەواو (مووچەی ڕۆژانە 58,333.33 → 58,333)
    int iqd(num v) => (usd ? v * rate : v).round();
    final r = _fmtRate(rate);
    final usdNote = usd ? '${_fmtUsd(monthly)}\$ × $r' : '';
    return {
      'sheet': sheet,
      'name': name,
      'title': title,
      'phone': phone.isEmpty ? null : phone,
      'job': kind.job,
      'shift': kind.shift,
      'foreign_worker': kind.foreign,
      'payroll_group': kind.group,
      'food': iqd(food),
      'monthly_salary': iqd(monthly),
      'work_days': workDays,
      'daily': iqd(daily),
      'overtime_days': overtimeDays,
      'deductions': iqd(deductions),
      'overtime_money': iqd(bonus),
      'notes': [if (usdNote.isNotEmpty) usdNote, if (notes.isNotEmpty) notes].join(' — '),
      'net': iqd(net),
    };
  }

  num netIqd(num rate) => usd ? (net * rate).round() : net;
}

String _fmtUsd(num v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
String _fmtRate(num r) {
  final s = r == r.roundToDouble() ? r.toStringAsFixed(0) : r.toStringAsFixed(2).replaceAll(RegExp(r'0$'), '');
  final parts = s.split('.');
  final int = parts[0].replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
  return parts.length > 1 ? '$int.${parts[1]}' : int;
}

/// پەڕەیەکی هاوردەکراو
class ImportSheet {
  ImportSheet(this.name, this.heading, this.kind, this.rows, this.fileTotal);

  final String name, heading;
  final ImportSheetKind kind;
  final List<ImportRow> rows;

  /// «کۆی گشتی»ی ناو فایلەکە (بۆ بەراورد)
  final num? fileTotal;

  bool get usd => rows.any((r) => r.usd);
  num total(num rate) => rows.fold<num>(0, (s, r) => s + r.netIqd(rate));

  /// کۆی ڕیزەکان بە یەکەی فایلەکە (دۆلار یان دینار)
  num get rawTotal => rows.fold<num>(0, (s, r) => s + r.net);
}

class ParsedPayroll {
  ParsedPayroll(this.sheets, {this.month, this.suggestedRate});

  final List<ImportSheet> sheets;

  /// مانگی ناو ناونیشانەکان («بۆ مانگی 11-2026»)
  final DateTime? month;

  /// نرخی دۆلار لە پەڕەی پووختە (دینار ÷ دۆلار)
  final num? suggestedRate;

  List<ImportRow> get rows => [for (final s in sheets) ...s.rows];
  bool get hasUsd => sheets.any((s) => s.usd);
}

/// ستوونەکان بە ناونیشان
Map<String, int> _columns(List<Object?> header) {
  final c = <String, int>{};
  for (var i = 0; i < header.length; i++) {
    final h = importKey(_text(header[i]));
    if (h.isEmpty) continue;
    void put(String k) => c.putIfAbsent(k, () => i);
    if (h == 'ژ' || h == 'ز' || h == 'ژمارە' && !c.containsKey('no')) {
      put('no');
    } else if (h.contains('ناونیشان')) {
      put('title');
    } else if (h.contains('ناو')) {
      put('name');
    } else if (h.contains('موبایل') || h.contains('مۆبایل') || h.contains('تەلەفون')) {
      put('phone');
    } else if (h.contains('خواردن')) {
      put('food');
    } else if (h.contains('مانگانە')) {
      put('monthly');
    } else if (h.contains('روژانە') && !h.contains('زیادە')) {
      put('daily');
    } else if (h.contains('روژیکار')) {
      put('days');
    } else if (h.contains('زیادە')) {
      put('ot_days');
    } else if (h.contains('سزا') || h.contains('لیبرین')) {
      put('deductions');
    } else if (h.contains('پاداشت')) {
      put('bonus');
    } else if (h.contains('تیبینی')) {
      put('notes');
    } else if (h.contains('وەرگیراو') || h.contains('پوختە') || h.contains('کوتایی')) {
      put('net');
    }
  }
  return c;
}

DateTime? _monthOf(String s) {
  final m = RegExp(r'مانگی\s*(\d{1,2})\s*[-_/\\ ]+\s*(\d{4})').firstMatch(_latinDigits(s));
  if (m == null) return null;
  final mo = int.parse(m[1]!), y = int.parse(m[2]!);
  if (mo < 1 || mo > 12) return null;
  return DateTime(y, mo);
}

ParsedPayroll parsePayrollXlsx(Uint8List bytes) {
  final book = readXlsx(bytes);
  final sheets = <ImportSheet>[];
  final months = <DateTime, int>{};
  XlsxSheet? summary;
  for (final s in book) {
    for (final r in s.rows) {
      for (final v in r) {
        if (v is String) {
          final m = _monthOf(v);
          if (m != null) months[m] = (months[m] ?? 0) + 1;
        }
      }
    }
    // ڕیزی ناونیشانەکان: «ناو» + «مووچە»
    var hi = -1;
    Map<String, int> cols = const {};
    for (var i = 0; i < s.rows.length && i < 40; i++) {
      final c = _columns(s.rows[i]);
      if (c.containsKey('name') && (c.containsKey('net') || c.containsKey('monthly'))) {
        hi = i;
        cols = c;
        break;
      }
    }
    if (hi < 0) {
      if (importKey(s.name).contains('پوختە') || importKey(s.name).contains('پووختە')) summary = s;
      continue;
    }
    // ناونیشانی پەڕە: نزیکترین دێڕ بە «لیست» لە سەرووی ناونیشانەکانەوە
    var heading = '';
    for (var i = hi - 1; i >= 0 && heading.isEmpty; i--) {
      for (final v in s.rows[i]) {
        if (v is String && v.contains('لیست') && _monthOf(v) != null) heading = v.trim();
      }
    }
    final kind = sheetKind(s.name, heading);
    if (kind == null) continue;
    final rows = <ImportRow>[];
    num? fileTotal;
    Object? at(List<Object?> r, String k) {
      final i = cols[k];
      return i == null || i >= r.length ? null : r[i];
    }

    for (var i = hi + 1; i < s.rows.length; i++) {
      final r = s.rows[i];
      if (r.whereType<String>().any((v) => v.contains('کۆی') || v.contains('كۆی') || v.contains('کوی گشتی'))) {
        fileTotal = _money(at(r, 'net')).$1 ?? _money(r.lastWhere((v) => v is num, orElse: () => null)).$1;
        break;
      }
      final name = _text(at(r, 'name'));
      final (net, netUsd) = _money(at(r, 'net'));
      final (monthly, mUsd) = _money(at(r, 'monthly'));
      if (name.isEmpty || RegExp(r'^\d+$').hasMatch(name) || (net == null && monthly == null)) continue;
      final usd = netUsd || mUsd;
      rows.add(ImportRow(
        sheet: s.name.trim(),
        kind: kind,
        name: name,
        title: _text(at(r, 'title')),
        phone: _phone(at(r, 'phone')),
        food: _money(at(r, 'food')).$1 ?? 0,
        monthly: monthly ?? 0,
        workDays: (_money(at(r, 'days')).$1 ?? 30).round(),
        daily: _money(at(r, 'daily')).$1 ?? 0,
        overtimeDays: _money(at(r, 'ot_days')).$1 ?? 0,
        deductions: _money(at(r, 'deductions')).$1 ?? 0,
        bonus: _money(at(r, 'bonus')).$1 ?? 0,
        notes: _text(at(r, 'notes')),
        net: net ?? monthly ?? 0,
        usd: usd,
      ));
    }
    if (rows.isNotEmpty) sheets.add(ImportSheet(s.name.trim(), heading, kind, rows, fileTotal));
  }

  // نرخی دۆلار: لە پووختە، ڕیزی «بیانی» (دینار) ÷ کۆی دۆلاری پەڕەی بیانی
  num? rate;
  final usdTotal = sheets.where((s) => s.usd).fold<num>(0, (a, s) => a + s.rawTotal);
  if (summary != null && usdTotal > 0) {
    for (final r in summary.rows) {
      if (!r.whereType<String>().any((v) => importKey(v).contains('بیانی'))) continue;
      final big = r.whereType<num>().where((v) => v > usdTotal * 100).toList();
      if (big.isNotEmpty) {
        rate = (big.first / usdTotal * 100).round() / 100;
        break;
      }
    }
  }
  DateTime? month;
  if (months.isNotEmpty) {
    month = (months.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).first.key;
  }
  return ParsedPayroll(sheets, month: month, suggestedRate: rate);
}

/// 🔍 یەک جیاوازی لە نێوان فایل و ژمێردنی سیستەم (کەس + شەفت)
class CompareRow {
  const CompareRow({
    required this.name,
    required this.shift,
    this.workerId,
    this.fileNet,
    this.systemNet,
    this.fileDays,
    this.systemDays,
  });

  final String name, shift;
  final int? workerId;

  /// null = لەو لایەدا نییە
  final num? fileNet, systemNet;
  final int? fileDays, systemDays;

  bool get onlyFile => systemNet == null;
  bool get onlySystem => fileNet == null;

  /// فایل − سیستەم
  num get diff => (fileNet ?? 0) - (systemNet ?? 0);

  factory CompareRow.fromMap(Map<String, dynamic> m) => CompareRow(
        name: '${m['name'] ?? ''}',
        shift: '${m['shift'] ?? ''}',
        workerId: (m['worker_id'] as num?)?.toInt(),
        fileNet: m['file_net'] as num?,
        systemNet: m['system_net'] as num?,
        fileDays: (m['file_days'] as num?)?.toInt(),
        systemDays: (m['system_days'] as num?)?.toInt(),
      );
}

/// 🔍 بەراوردی لیستی فایل لەگەڵ ژمێردنی سیستەم بۆ هەمان مانگ
class PayrollCompare {
  const PayrollCompare({this.systemTotal = 0, this.systemRows = 0, this.same = 0, this.rows = const [], this.error});

  final num systemTotal;
  final int systemRows;

  /// ژمارەی کەس+شەفت کە هەمان مووچە و ڕۆژیان هەیە
  final int same;

  /// تەنها جیاوازییەکان (گەورەترین جیاوازی یەکەم)
  final List<CompareRow> rows;
  final String? error;

  List<CompareRow> get differ => [for (final r in rows) if (!r.onlyFile && !r.onlySystem) r];
  List<CompareRow> get onlyFile => [for (final r in rows) if (r.onlyFile) r];
  List<CompareRow> get onlySystem => [for (final r in rows) if (r.onlySystem) r];

  static PayrollCompare? fromJson(Object? v) {
    if (v is! Map) return null;
    if (v['error'] != null) return PayrollCompare(error: '${v['error']}');
    return PayrollCompare(
      systemTotal: (v['system_total'] as num?) ?? 0,
      systemRows: (v['system_rows'] as num?)?.toInt() ?? 0,
      same: (v['same'] as num?)?.toInt() ?? 0,
      rows: [for (final r in (v['rows'] as List? ?? const [])) CompareRow.fromMap(Map<String, dynamic>.from(r as Map))],
    );
  }
}

/// ئەنجامی پشکنین/هەڵگرتن لە سێرڤەر
class ImportResult {
  ImportResult({
    required this.status,
    required this.matched,
    required this.unmatched,
    required this.closed,
    required this.attendanceRows,
    this.compare,
  });

  /// بەراورد لەگەڵ ژمێردنی سیستەم (تەنها لە پشکنیندا)
  final PayrollCompare? compare;

  /// 'checked' | 'ok' | 'already' | 'future' | 'forbidden'
  final String status;
  final int matched, unmatched;

  /// مانگەکە پێشتر داخراوە
  final bool closed;

  /// چەند تۆماری ئامادەبوون لەو مانگەدا هەیە
  final int attendanceRows;
}

class PayrollImport {
  PayrollImport._();

  /// پشکنین (apply=false) یان هەڵگرتن (apply=true). ڕیزەکان workerId و matchedName وەردەگرن.
  static Future<ImportResult> send(DateTime month, List<ImportRow> rows, num rate,
      {bool apply = false, bool replace = false}) async {
    final m = '${month.year}-${month.month.toString().padLeft(2, '0')}-01';
    final r = Map<String, dynamic>.from(await _db.rpc('import_month_payroll', params: {
      'p_month': m,
      'p_rows': [for (final x in rows) x.toJson(rate)],
      'p_apply': apply,
      'p_replace': replace,
    }) as Map);
    return applyResult(r, rows);
  }

  static ImportResult applyResult(Map<String, dynamic> r, List<ImportRow> rows) {
    final matches = (r['matches'] as List?) ?? const [];
    for (var i = 0; i < rows.length && i < matches.length; i++) {
      final x = Map<String, dynamic>.from(matches[i] as Map);
      rows[i].workerId = (x['worker_id'] as num?)?.toInt();
      rows[i].matchedName = '${x['worker_name'] ?? ''}';
      rows[i].matchedBy = '${x['by'] ?? ''}';
    }
    return ImportResult(
      status: '${r['status']}',
      matched: rows.where((x) => x.workerId != null).length,
      unmatched: rows.where((x) => x.workerId == null).length,
      closed: r['closed'] == true,
      attendanceRows: (r['attendance_rows'] as num?)?.toInt() ?? 0,
      compare: PayrollCompare.fromJson(r['compare']),
    );
  }
}

/// 📊 بەراوردەکە وەک Excel: هەر جیاوازییەک ڕیزێک
Uint8List buildCompareXlsx(PayrollCompare c, DateTime month, num fileTotal, {String Function(String shift)? shiftName}) {
  final sh = XSheet('بەراورد');
  final ym = '${month.month}-${month.year}';
  sh.add([XCell('بەراوردی لیستی مووچەی مانگی $ym لەگەڵ ژمێردنی سیستەم', XStyle.title)], height: 26);
  sh.merges.add('A1:H1');
  sh.add([
    XCell('کۆی فایل', XStyle.totalLabel),
    XCell(fileTotal, XStyle.totalMoney),
    XCell('کۆی سیستەم', XStyle.totalLabel),
    XCell(c.systemTotal, XStyle.totalMoney),
    XCell('جیاوازی', XStyle.totalLabel),
    XCell(fileTotal - c.systemTotal, XStyle.totalMoney),
  ]);
  sh.add([]);
  sh.add([
    for (final h in ['ناو', 'شەفت', 'مووچەی فایل', 'مووچەی سیستەم', 'جیاوازی', 'ڕۆژی فایل', 'ڕۆژی سیستەم', 'تێبینی'])
      XCell(h, XStyle.header),
  ]);
  for (final r in c.rows) {
    sh.add([
      XCell(r.name, XStyle.name),
      XCell(shiftName?.call(r.shift) ?? r.shift),
      XCell(r.fileNet, XStyle.money),
      XCell(r.systemNet, XStyle.money),
      XCell(r.diff, XStyle.money),
      XCell(r.fileDays),
      XCell(r.systemDays),
      XCell(r.onlyFile ? 'تەنها لە فایل' : (r.onlySystem ? 'تەنها لە سیستەم' : '')),
    ]);
  }
  sh.widths.addAll({0: 30, 1: 12, 2: 15, 3: 15, 4: 14, 5: 10, 6: 11, 7: 16});
  return buildXlsx([sh]);
}
