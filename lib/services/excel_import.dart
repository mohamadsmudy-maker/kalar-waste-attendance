// lib/services/excel_import.dart
//
// 📥 بزوێنەری هاوبەشی «نوێکردنەوە بە Excel» بۆ هەر لیستێک (ئۆتۆمبێل، مەخزەن، زانیاری تایبەتی…):
//   ١. لیستی ئێستا دادەبەزێت؛ هەر ڕیزێک ژمارەی خۆی هەیە
//   ٢. لە Excel دەگۆڕدرێت: ڕیزی بێ ژمارە = نوێ، دۆخ «ناچالاک» = لابردن
//   ٣. فایلەکە دەخوێندرێتەوە و لەگەڵ سیستەم بەراورد دەکرێت؛ هەموو گۆڕانکارییەک و هەموو هەڵەیەک
//      (بە ژمارەی ڕیزەوە) پێش تۆمارکردن پیشان دەدرێت
//   ٤. تەنها ڕیزە گۆڕاوەکان بە یەک جار دەنێردرێن (هەمووی یان هیچی، لە ڕێگەی once)
// هەر لیستێک تەنها [ImportSpec] ـێکە: ستوونەکان، ڕیزەکانی ئێستا و ناوی فەنکشنی سێرڤەر.
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart' show AttendanceService;
import 'once.dart';
import 'payroll_import.dart' show importKey;
import 'xlsx_reader.dart';
import 'xlsx_writer.dart';

const importIdHeader = 'ژمارە (دەستی لێ مەدە)';
const importStateHeader = 'دۆخ';
const importActive = 'چالاک', importInactive = 'ناچالاک';

enum ImportType { text, integer, number, date, phone, choice }

/// ستوونێکی لیستەکە
class ImportField {
  const ImportField(
    this.key,
    this.header, {
    this.type = ImportType.text,
    this.required = false,
    this.max = 60,
    this.min,
    this.choices = const {},
    this.readOnly = false,
    this.width = 18,
    this.hint,
    this.onlyIfChanged = false,
  });

  /// تەنها ئەگەر گۆڕابێت دەنێردرێت (بۆ نموونە بڕی مەخزەن: ژمارەیەکی کۆن نابێت بڕی ئێستا بگۆڕێت)
  final bool onlyIfChanged;

  /// ناوی ستوون لە سێرڤەر
  final String key;
  final String header;
  final ImportType type;
  final bool required;

  /// درێژترین دەق، یان گەورەترین ژمارە
  final num max;
  final num? min;

  /// بۆ [ImportType.choice]: نرخ ← ناو (بۆ نموونە driver_id ← ناوی شۆفێر)
  final Map<Object, String> choices;

  /// تەنها بۆ ناسینەوە پیشان دەدرێت (بۆ نموونە ناوی کارمەند لە زانیاری تایبەتی)
  final bool readOnly;
  final double width;

  /// ڕوونکردنەوەیەک بۆ هەڵە (بۆ نموونە «کابیسە، لۆری…»)
  final String? hint;
}

/// پێناسەی لیستێک
class ImportSpec {
  const ImportSpec({
    required this.job,
    required this.title,
    required this.sheet,
    required this.fields,
    required this.rows,
    this.allowNew = true,
    this.allowState = true,
    this.duplicateKeys = const [],
    this.note,
  });

  /// ناوی فەنکشنی سێرڤەر (هەمان ناو لە once)
  final String job;
  final String title, sheet;
  final List<ImportField> fields;

  /// ڕیزەکانی ئێستا: {'id': …, 'active': bool, key: value…}
  final List<Map<String, Object?>> rows;
  final bool allowNew, allowState;

  /// ستوونانەی دەبێت دووبارە نەبن (بۆ نموونە ناو، تابلۆ)
  final List<String> duplicateKeys;

  /// ڕێنمایی زیادە لە سەرەوەی فایلەکە
  final String? note;

  List<ImportField> get editable => [for (final f in fields) if (!f.readOnly) f];
}

enum ImportChangeKind { added, changed, deactivated, reactivated }

class ImportChange {
  const ImportChange(this.kind, this.line, this.id, this.title, this.values,
      {this.what = const [], this.active = true, this.changed = const {}});
  final ImportChangeKind kind;
  final int line;
  final Object? id;
  final String title;

  /// هەموو ستوونە دەستکاریکراوەکان (نەک تەنها گۆڕاوەکان)
  final Map<String, Object?> values;
  final bool active;

  /// «تابلۆ: 12345 بۆ 67890»
  final List<String> what;

  /// ستوونە گۆڕاوەکان
  final Set<String> changed;
}

class ImportPlan {
  const ImportPlan({this.changes = const [], this.errors = const [], this.same = 0, this.missing = 0});
  final List<ImportChange> changes;
  final List<(int, String)> errors;
  final int same, missing;
  bool get ok => errors.isEmpty;
  Iterable<ImportChange> of(ImportChangeKind k) => changes.where((c) => c.kind == k);
}

// ═══════════════════════════════ دەق و ژمارە ═══════════════════════════════

String importDigits(String s) {
  const a = '٠١٢٣٤٥٦٧٨٩', p = '۰۱۲۳۴۵۶۷۸۹';
  final b = StringBuffer();
  for (final ch in s.split('')) {
    final i = a.indexOf(ch), j = p.indexOf(ch);
    b.write(i >= 0 ? '$i' : j >= 0 ? '$j' : ch);
  }
  return b.toString();
}

String _text(Object? v) {
  if (v == null) return '';
  if (v is num) return v == v.roundToDouble() ? v.toStringAsFixed(0) : '$v';
  return '$v'.trim().replaceAll(RegExp(r'\s+'), ' ');
}

String importPhone(Object? v) {
  if (v == null) return '';
  var d = importDigits(v is num ? v.toStringAsFixed(0) : '$v').replaceAll(RegExp(r'\D'), '');
  if (d.length == 10 && d.startsWith('7')) d = '0$d';
  return d;
}

String _ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// بەروار: ژمارەی Excel، «2026-05-01»، یان «1/5/2026» (ڕۆژ/مانگ/ساڵ)
DateTime? importDate(Object? v) {
  if (v == null) return null;
  if (v is num) {
    if (v < 1 || v > 80000) return null;
    final d = DateTime.utc(1899, 12, 30).add(Duration(days: v.floor()));
    return DateTime(d.year, d.month, d.day);
  }
  final s = importDigits('$v').trim();
  if (s.isEmpty) return null;
  var m = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})').firstMatch(s);
  if (m != null) return _date(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!));
  m = RegExp(r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4})$').firstMatch(s);
  if (m != null) return _date(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
  return null;
}

DateTime? _date(int y, int mo, int d) {
  if (y < 1900 || y > 2100 || mo < 1 || mo > 12 || d < 1 || d > 31) return null;
  final x = DateTime(y, mo, d);
  return x.month == mo ? x : null;
}

/// نرخ وەک دەق بۆ پیشاندان
String importShow(ImportField f, Object? v) {
  if (v == null || (v is String && v.isEmpty)) return '—';
  return switch (f.type) {
    ImportType.choice => f.choices[v] ?? '$v',
    ImportType.number => v is num ? AttendanceService.money(v) : '$v',
    _ => '$v',
  };
}

/// بۆ بەراورد: هەردوو لا وەک یەک شێوە
Object? _norm(ImportField f, Object? v) {
  if (v == null) return null;
  if (v is String && v.trim().isEmpty) return null;
  return switch (f.type) {
    ImportType.integer || ImportType.number => v is num ? v : num.tryParse('$v'),
    ImportType.date => v is DateTime ? _ymd(v) : '$v'.substring(0, ('$v').length.clamp(0, 10)),
    ImportType.phone => importPhone(v).isEmpty ? null : importPhone(v),
    ImportType.choice => v,
    ImportType.text => '$v'.trim(),
  };
}

// ═══════════════════════════════ دابەزاندن ═══════════════════════════════

Uint8List buildImportTemplate(ImportSpec spec) {
  final cols = [
    'ژ',
    importIdHeader,
    for (final f in spec.fields) f.header,
    if (spec.allowState) importStateHeader,
  ];
  final s = XSheet(spec.sheet);
  for (final (i, w) in [5.0, 14.0, for (final f in spec.fields) f.width, if (spec.allowState) 11.0].indexed) {
    s.widths[i] = w;
  }
  s.merge(s.add([XCell(spec.title, XStyle.title)], height: 28), 0, cols.length - 1);
  s.merge(
      s.add([
        XCell(
            [
              if (spec.allowNew) 'ڕیزی نوێ بۆ زیادکردن (ژمارەکەی بەتاڵ بێت)',
              if (spec.allowState) 'دۆخ: چالاک / ناچالاک',
              'ستوونی ژمارە مەگۆڕە',
              ?spec.note,
            ].join(' • '),
            XStyle.plain),
      ]),
      0,
      cols.length - 1);
  s.add([for (final h in cols) XCell(h, XStyle.header)], height: 26);
  final list = [...spec.rows]..sort((a, b) {
      final x = (a['active'] ?? true) == true ? 0 : 1, y = (b['active'] ?? true) == true ? 0 : 1;
      return x != y ? x.compareTo(y) : '${a[spec.fields.first.key] ?? ''}'.compareTo('${b[spec.fields.first.key] ?? ''}');
    });
  for (final (i, r) in list.indexed) {
    s.add([
      XCell(i + 1),
      XCell(r['id']),
      for (final f in spec.fields)
        switch (f.type) {
          ImportType.choice => XCell(r[f.key] == null ? null : f.choices[r[f.key]] ?? '${r[f.key]}', XStyle.name),
          ImportType.date => XCell(r[f.key] == null ? null : _norm(f, r[f.key])),
          ImportType.number || ImportType.integer => XCell(r[f.key] is num ? r[f.key] : null),
          _ => XCell(r[f.key] == null ? null : '${r[f.key]}', f.type == ImportType.text ? XStyle.name : XStyle.cell),
        },
      if (spec.allowState) XCell((r['active'] ?? true) == true ? importActive : importInactive),
    ], height: 20);
  }
  return buildXlsx([s]);
}

// ═══════════════════════════════ خوێندنەوە و بەراورد ═══════════════════════════════

ImportPlan planImport(ImportSpec spec, Uint8List bytes) {
  final sheets = readXlsx(bytes);
  for (final sh in sheets) {
    for (var r = 0; r < sh.rows.length && r < 15; r++) {
      final head = [for (final v in sh.rows[r]) _text(v)];
      if (head.contains(importIdHeader) || head.any((h) => h.startsWith('ژمارە (دەست'))) {
        return _plan(spec, sh, r, head);
      }
    }
  }
  throw XlsxFormatException('ستوونی «$importIdHeader» نەدۆزرایەوە. لیستەکە لێرەوە دابەزێنە و هەمان فایل بگۆڕە.');
}

ImportPlan _plan(ImportSpec spec, XlsxSheet sh, int headRow, List<String> head) {
  final cId = head.indexWhere((h) => h.startsWith('ژمارە (دەست'));
  final cState = spec.allowState ? head.indexOf(importStateHeader) : -1;
  final cols = {for (final f in spec.editable) f.key: head.indexOf(f.header)};
  final byId = {for (final r in spec.rows) '${r['id']}': r};
  final titleField = spec.fields.first;

  // ناو ← نرخ بۆ هەڵبژاردنەکان (بە ڕێکخستنی دەق)
  final choiceBy = {
    for (final f in spec.editable)
      if (f.type == ImportType.choice)
        f.key: {
          for (final e in f.choices.entries) importKey(e.value): e.key,
          for (final e in f.choices.entries) importKey('${e.key}'): e.key,
        },
  };
  // دووبارەبوون: نرخی ئێستای ڕیزەکانی تر
  final taken = {
    for (final k in spec.duplicateKeys)
      k: <String, Object?>{
        for (final r in spec.rows)
          if (r[k] != null && '${r[k]}'.trim().isNotEmpty) importKey('${r[k]}'): r['id'],
      },
  };
  final inFile = {for (final k in spec.duplicateKeys) k: <String, int>{}};

  final errors = <(int, String)>[];
  final changes = <ImportChange>[];
  final seen = <String>{};
  var same = 0;

  rows:
  for (var r = headRow + 1; r < sh.rows.length; r++) {
    final line = r + 1;
    final idText = importDigits(_text(sh.cell(r, cId)));
    final empty = idText.isEmpty && [for (final c in cols.values) if (c >= 0) _text(sh.cell(r, c))].every((t) => t.isEmpty);
    if (empty) continue;
    final before = idText.isEmpty ? null : byId[idText];
    if (idText.isNotEmpty && before == null) {
      errors.add((line, 'ژمارە $idText لە سیستەمدا نییە${spec.allowNew ? '. بۆ زیادکردن ژمارەکە بەتاڵ بهێڵەوە.' : '.'}'));
      continue;
    }
    if (before == null && !spec.allowNew) {
      errors.add((line, 'ژمارە نییە؛ لێرە تەنها ڕیزە هەبووەکان دەگۆڕدرێن'));
      continue;
    }
    if (idText.isNotEmpty && !seen.add(idText)) {
      errors.add((line, 'ژمارە $idText دوو جار هاتووە'));
      continue;
    }

    final values = <String, Object?>{};
    for (final f in spec.editable) {
      final c = cols[f.key]!;
      // ستوونێک کە لە فایلەکەدا نییە: نرخی ئێستا دەمێنێت
      if (c < 0) {
        values[f.key] = before?[f.key];
        continue;
      }
      final raw = sh.cell(r, c);
      final t = _text(raw);
      if (t.isEmpty) {
        if (f.required) {
          errors.add((line, '«${f.header}» نەنووسراوە'));
          continue rows;
        }
        values[f.key] = null;
        continue;
      }
      switch (f.type) {
        case ImportType.text:
          if (t.length > f.max) {
            errors.add((line, '«${f.header}» زۆر درێژە (زۆرترین ${f.max} پیت)'));
            continue rows;
          }
          // ژمارەی کوردی (٤٥٦) وەک ژمارەی ئاسایی هەڵدەگیرێت
          values[f.key] = importDigits(t);
        case ImportType.phone:
          final p = importPhone(raw);
          if (p.length < 7 || p.length > f.max) {
            errors.add((line, '«${f.header}» ژمارەیەکی دروست نییە: «$t»'));
            continue rows;
          }
          values[f.key] = p;
        case ImportType.integer || ImportType.number:
          final n = raw is num ? raw : num.tryParse(importDigits(t).replaceAll(RegExp(r'[^\d.\-]'), ''));
          final bad = n == null ||
              (f.type == ImportType.integer && n != n.roundToDouble()) ||
              (f.min != null && n < f.min!) ||
              n > f.max;
          if (bad) {
            errors.add((line, '«${f.header}» ژمارەیەکی دروست نییە: «$t»${f.min != null ? ' (${f.min} تا ${f.max})' : ''}'));
            continue rows;
          }
          values[f.key] = f.type == ImportType.integer ? n.toInt() : n;
        case ImportType.date:
          final d = importDate(raw);
          if (d == null) {
            errors.add((line, '«${f.header}» بەروارێکی دروست نییە: «$t» (بۆ نموونە 1990-05-21)'));
            continue rows;
          }
          values[f.key] = _ymd(d);
        case ImportType.choice:
          final v = choiceBy[f.key]![importKey(t)];
          if (v == null) {
            errors.add((line, '«${f.header}»: «$t» نەناسراوە${f.hint != null ? ' (${f.hint})' : ''}'));
            continue rows;
          }
          values[f.key] = v;
      }
    }

    // دووبارەبوون
    for (final k in spec.duplicateKeys) {
      final v = values[k];
      if (v == null) continue;
      final key = importKey('$v');
      final owner = taken[k]![key];
      final header = spec.fields.firstWhere((f) => f.key == k).header;
      if (owner != null && '$owner' != idText) {
        errors.add((line, '«$header»: «$v» پێشتر هەیە (ژمارە $owner)'));
        continue rows;
      }
      final other = inFile[k]![key];
      if (other != null) {
        errors.add((line, '«$header»: «$v» لە ڕیزی $other ـیشدا هاتووە'));
        continue rows;
      }
      inFile[k]![key] = line;
    }

    final stateText = cState < 0 ? '' : _text(sh.cell(r, cState));
    final active = stateText.isEmpty
        ? (before?['active'] ?? true) == true
        : !importKey(stateText).contains(importKey(importInactive));
    final title = '${values[titleField.key] ?? before?[titleField.key] ?? ''}';

    if (before == null) {
      changes.add(ImportChange(ImportChangeKind.added, line, null, title, values, active: active,
          changed: {for (final e in values.entries) if (e.value != null) e.key}, what: [
        for (final f in spec.editable)
          if (f.key != titleField.key && values[f.key] != null) '${f.header}: ${importShow(f, values[f.key])}',
      ]));
      continue;
    }
    final diff = [for (final f in spec.editable) if (_norm(f, before[f.key]) != _norm(f, values[f.key])) f];
    final what = [
      for (final f in diff) '${f.header}: ${importShow(f, _norm(f, before[f.key]))} بۆ ${importShow(f, _norm(f, values[f.key]))}',
    ];
    final was = (before['active'] ?? true) == true;
    final kind = was && !active
        ? ImportChangeKind.deactivated
        : !was && active
            ? ImportChangeKind.reactivated
            : what.isNotEmpty
                ? ImportChangeKind.changed
                : null;
    if (kind == null) {
      same++;
    } else {
      changes.add(ImportChange(kind, line, before['id'], title, values,
          what: what, active: active, changed: {for (final f in diff) f.key}));
    }
  }
  final missing = spec.allowState
      ? spec.rows.where((r) => (r['active'] ?? true) == true && !seen.contains('${r['id']}')).length
      : 0;
  return ImportPlan(changes: changes, errors: errors, same: same, missing: missing);
}

// ═══════════════════════════════ تۆمارکردن ═══════════════════════════════

class ExcelImport {
  ExcelImport._();

  @visibleForTesting
  static Future<Map<String, dynamic>> Function(String job, List<Map<String, dynamic>> rows)? debugApply;

  static List<Map<String, dynamic>> payload(ImportSpec spec, ImportPlan plan) => [
        for (final c in plan.changes)
          {
            'id': c.id,
            'active': c.active,
            for (final e in c.values.entries)
              if (!spec.fields.any((f) => f.key == e.key && f.onlyIfChanged) || c.changed.contains(e.key)) e.key: e.value,
          },
      ];

  /// → (زیادکراو، گۆڕاو)
  static Future<(int, int)> apply(ImportSpec spec, ImportPlan plan) async {
    final job = spec.job;
    final rows = payload(spec, plan);
    final r = debugApply != null
        ? await debugApply!(job, rows)
        : Map<String, dynamic>.from(await Once.send(job, {'p_rows': rows},
            plain: () => Supabase.instance.client.rpc(job, params: {'p_rows': rows})) as Map);
    if (r['status'] != 'ok') throw Exception('${r['status']}');
    return ((r['added'] as num?)?.toInt() ?? 0, (r['changed'] as num?)?.toInt() ?? 0);
  }
}
