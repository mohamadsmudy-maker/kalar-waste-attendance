// lib/services/staff_import.dart
//
// 👥 نوێکردنەوەی لیستی کارمەندان بە Excel:
//   ١. لیستی ئێستا دادەبەزێت (هەر کەسێک ژمارەی خۆی هەیە)
//   ٢. لە Excel دەگۆڕدرێت: ڕیزی نوێ (بێ ژمارە) = کارمەندی نوێ، «دۆخ: ناچالاک» = وازی هێناوە
//   ٣. فایلەکە دەخوێندرێتەوە و لەگەڵ سیستەم بەراورد دەکرێت؛ پێش تۆمارکردن پیشان دەدرێت کێ زیاد دەبێت،
//      کێ دەگۆڕدرێت و کێ ناچالاک دەبێت. هەموو گۆڕانکارییەکان پێکەوە تۆمار دەکرێن (staff_import)، یان هیچیان.
// کەسێک کە لە فایلەکەدا نییە دەستی لێ نادرێت.

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';
import 'once.dart';
import 'payroll_import.dart' show importKey;
import 'xlsx_reader.dart';
import 'xlsx_writer.dart';

const staffIdHeader = 'ژمارە (دەستی لێ مەدە)';
const staffActive = 'چالاک', staffInactive = 'ناچالاک';

String _shiftWord(AttShift s) => s.name.replaceFirst('شەفتی ', '').trim();
String staffSalaryHeader(AttShift s) => 'مووچەی ${_shiftWord(s)}';

/// ڕیزێکی فایلەکە
class StaffRow {
  const StaffRow({
    required this.line,
    this.id,
    required this.name,
    required this.job,
    required this.team,
    this.phone = '',
    this.active = true,
    this.shifts = const {},
  });

  /// ژمارەی ڕیز لە Excel (بۆ پیشاندانی هەڵە)
  final int line;
  final int? id;
  final String name, job, team, phone;
  final bool active;

  /// شەفت بۆ (مووچە، دراو)؛ شەفتێک کە نییە = ئەو شەفتەی نییە
  final Map<String, (num, String)> shifts;
}

enum StaffChangeKind { added, changed, deactivated, reactivated }

class StaffChange {
  const StaffChange(this.kind, this.row, {this.before, this.what = const []});
  final StaffChangeKind kind;
  final StaffRow row;
  final AttWorker? before;

  /// چی گۆڕاوە: «تیم: ناوبازاڕ بۆ سەر جادە»
  final List<String> what;
}

class StaffPlan {
  const StaffPlan({this.changes = const [], this.errors = const [], this.same = 0, this.missing = 0, this.shiftKeys = const []});

  final List<StaffChange> changes;

  /// (ڕیز، هەڵە)
  final List<(int, String)> errors;

  /// وەک خۆیان ماونەتەوە
  final int same;

  /// چالاکن بەڵام لە فایلەکەدا نین (دەستیان لێ نادرێت)
  final int missing;

  /// ئەو شەفتانەی ستوونی مووچەیان لە فایلەکەدا هەیە
  final List<String> shiftKeys;

  Iterable<StaffChange> of(StaffChangeKind k) => changes.where((c) => c.kind == k);
  bool get ok => errors.isEmpty;
}

String _digits(String s) {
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

String staffPhone(Object? v) {
  if (v == null) return '';
  var d = _digits(v is num ? v.toStringAsFixed(0) : '$v').replaceAll(RegExp(r'\D'), '');
  if (d.length == 10 && d.startsWith('7')) d = '0$d';
  return d;
}

String _money(num v, String currency) =>
    currency == 'USD' ? '${AttendanceService.money(v)} \$' : AttendanceService.money(v);

// ═══════════════════════════════ دابەزاندن ═══════════════════════════════

Uint8List buildStaffUpdateXlsx({
  required List<AttWorker> workers,
  required List<AttTeam> teams,
  required List<AttShift> shifts,
}) {
  String teamName(String k) => teams.where((t) => t.key == k).firstOrNull?.name ?? k;
  final list = [...workers]..sort((a, b) {
      if (a.active != b.active) return a.active ? -1 : 1;
      final t = teamName(a.team).compareTo(teamName(b.team));
      return t != 0 ? t : a.name.compareTo(b.name);
    });
  final cols = ['ژ', staffIdHeader, 'ناوی سیانی', 'پیشە', 'تیم', for (final s in shifts) staffSalaryHeader(s), 'ژمارەی مۆبایل', 'دۆخ'];
  final s = XSheet('کارمەندان');
  for (final (i, w) in [5.0, 14.0, 32.0, 12.0, 22.0, for (final _ in shifts) 16.0, 16.0, 11.0].indexed) {
    s.widths[i] = w;
  }
  s.merge(s.add([const XCell('نوێکردنەوەی لیستی کارمەندان', XStyle.title)], height: 28), 0, cols.length - 1);
  s.merge(
      s.add([
        const XCell(
            'ڕیزی نوێ بۆ کارمەندی نوێ (ژمارەکەی بەتاڵ بێت) • مووچەی بەتاڵ = ئەو شەفتەی نییە • '
            'دۆخ: چالاک / ناچالاک • ستوونی ژمارە مەگۆڕە',
            XStyle.plain),
      ]),
      0,
      cols.length - 1);
  s.add([for (final h in cols) XCell(h, XStyle.header)], height: 26);
  for (final (i, w) in list.indexed) {
    final sal = {for (final x in w.shifts) x.shift: x};
    s.add([
      XCell(i + 1),
      XCell(w.id),
      XCell(w.name.trim(), XStyle.name),
      XCell(jobNames[w.job] ?? w.job),
      XCell(teamName(w.team), XStyle.name),
      for (final sh in shifts)
        sal[sh.key] == null
            ? const XCell(null)
            : sal[sh.key]!.isUsd
                ? XCell('${AttendanceService.money(sal[sh.key]!.salary)} \$')
                : XCell(sal[sh.key]!.salary, XStyle.money),
      XCell(w.phone.trim()),
      XCell(w.active ? staffActive : staffInactive),
    ], height: 20);
  }
  return buildXlsx([s]);
}

// ═══════════════════════════════ خوێندنەوە و بەراورد ═══════════════════════════════

StaffPlan planStaffUpdate(
  Uint8List bytes, {
  required List<AttWorker> workers,
  required List<AttTeam> teams,
  required List<AttShift> shifts,
}) {
  final sheets = readXlsx(bytes);
  if (sheets.isEmpty) throw const XlsxFormatException('هیچ پەڕەیەک لەم فایلەدا نییە');
  // پەڕەیەک کە ستوونی «ناوی سیانی» ی هەیە
  for (final sh in sheets) {
    for (var r = 0; r < sh.rows.length && r < 15; r++) {
      final head = [for (final v in sh.rows[r]) _text(v)];
      if (head.any((h) => h.contains('ناو')) && head.any((h) => h.contains('پیشە'))) {
        return _plan(sh, r, head, workers: workers, teams: teams, shifts: shifts);
      }
    }
  }
  throw const XlsxFormatException('ستوونی «ناوی سیانی» و «پیشە» نەدۆزرانەوە. لیستەکە لێرەوە دابەزێنە و هەمان فایل بگۆڕە.');
}

StaffPlan _plan(
  XlsxSheet sh,
  int headRow,
  List<String> head, {
  required List<AttWorker> workers,
  required List<AttTeam> teams,
  required List<AttShift> shifts,
}) {
  int col(bool Function(String) f) => head.indexWhere(f);
  final cId = col((h) => h.contains('ژمارە') && !h.contains('مۆبایل') && h != 'ژ');
  final cName = col((h) => h.contains('ناو'));
  final cJob = col((h) => h.contains('پیشە'));
  final cTeam = col((h) => h.contains('تیم') || h.contains('شوێنی کار'));
  final cPhone = col((h) => h.contains('مۆبایل'));
  final cState = col((h) => h.contains('دۆخ'));
  final cShift = {
    for (final s in shifts)
      if (col((h) => h.contains('مووچە') && h.contains(_shiftWord(s))) case final c when c >= 0) s.key: c,
  };
  if (cId < 0) {
    throw const XlsxFormatException('ستوونی ژمارەی کارمەند نییە. لیستەکە لێرەوە دابەزێنە و هەمان فایل بگۆڕە.');
  }

  final byId = {for (final w in workers) w.id: w};
  final byName = <String, AttWorker>{for (final w in workers) importKey(w.name): w};
  final teamByName = {for (final t in teams) importKey(t.name): t.key, for (final t in teams) importKey(t.key): t.key};
  final jobByName = {for (final e in jobNames.entries) importKey(e.value): e.key, for (final k in jobNames.keys) k: k};
  String shiftLabel(String k) => _shiftWord(shifts.firstWhere((s) => s.key == k, orElse: () => AttShift(key: k, name: k)));
  String teamName(String k) => teams.where((t) => t.key == k).firstOrNull?.name ?? k;

  final errors = <(int, String)>[];
  final changes = <StaffChange>[];
  final seen = <int>{};
  final newNames = <String>{};
  var same = 0;

  for (var r = headRow + 1; r < sh.rows.length; r++) {
    final line = r + 1;
    String cell(int c) => c < 0 ? '' : _text(sh.cell(r, c));
    final name = cell(cName);
    final idText = _digits(cell(cId));
    if (name.isEmpty && idText.isEmpty) continue;
    final id = int.tryParse(idText);
    final before = id == null ? null : byId[id];
    if (idText.isNotEmpty && before == null) {
      errors.add((line, 'ژمارە $idText لە سیستەمدا نییە. ژمارەی کارمەندی نوێ بەتاڵ بهێڵەوە.'));
      continue;
    }
    if (id != null && !seen.add(id)) {
      errors.add((line, 'ژمارە $id دوو جار هاتووە'));
      continue;
    }
    if (name.length < 2) {
      errors.add((line, 'ناو نەنووسراوە'));
      continue;
    }
    if (name.length > 120) {
      errors.add((line, 'ناو زۆر درێژە'));
      continue;
    }
    if (before == null) {
      final twin = byName[importKey(name)];
      if (twin != null) {
        errors.add((line, '«$name» پێشتر هەیە (ژمارە ${twin.id})؛ ئەگەر هەمان کەسە ژمارەکەی بنووسە'));
        continue;
      }
      if (!newNames.add(importKey(name))) {
        errors.add((line, '«$name» دوو جار وەک کارمەندی نوێ هاتووە'));
        continue;
      }
    }

    final jobText = cell(cJob);
    final job = jobText.isEmpty ? (before?.job ?? 'worker') : jobByName[importKey(jobText)];
    if (job == null) {
      errors.add((line, 'پیشەی «$jobText» نەناسراوە (${jobNames.values.join('، ')})'));
      continue;
    }
    final teamText = cell(cTeam);
    var team = teamText.isEmpty ? before?.team : teamByName[importKey(teamText)];
    if (job == 'supervisor') team = 'supervisors';
    if (team == null) {
      errors.add((line, teamText.isEmpty ? 'تیم نەنووسراوە' : 'تیمی «$teamText» نەناسراوە'));
      continue;
    }

    final state = cell(cState);
    final active = state.isEmpty ? (before?.active ?? true) : !importKey(state).contains(importKey(staffInactive));

    final sal = <String, (num, String)>{};
    String? bad;
    for (final MapEntry(key: k, value: c) in cShift.entries) {
      final raw = sh.cell(r, c);
      if (raw == null || _text(raw).isEmpty) continue;
      final t = _digits(_text(raw));
      final usd = t.contains(r'$');
      final n = raw is num ? raw : num.tryParse(t.replaceAll(RegExp(r'[^\d.]'), ''));
      if (n == null || n < 0 || n > 100000000) {
        bad = 'مووچەی ${shiftLabel(k)} ژمارە نییە: «${_text(raw)}»';
        break;
      }
      sal[k] = (n, usd ? 'USD' : 'IQD');
    }
    if (bad != null) {
      errors.add((line, bad));
      continue;
    }
    // شەفتێک کە ستوونی لە فایلەکەدا نییە وەک خۆی دەمێنێت
    if (before != null) {
      for (final x in before.shifts) {
        if (!cShift.containsKey(x.shift)) sal[x.shift] = (x.salary, x.currency);
      }
    }
    if (active && sal.isEmpty) {
      errors.add((line, '«$name» هیچ مووچەیەکی شەفتی نییە'));
      continue;
    }
    final phone = cPhone < 0 ? (before?.phone ?? '') : staffPhone(sh.cell(r, cPhone));
    if (phone.length > 30) {
      errors.add((line, 'ژمارەی مۆبایل هەڵەیە'));
      continue;
    }

    final row = StaffRow(line: line, id: id, name: name, job: job, team: team, phone: phone, active: active, shifts: sal);
    if (before == null) {
      changes.add(StaffChange(StaffChangeKind.added, row));
      continue;
    }
    final what = <String>[
      if (before.name.trim() != name) 'ناو: ${before.name.trim()} بۆ $name',
      if (before.job != job) 'پیشە: ${jobNames[before.job] ?? before.job} بۆ ${jobNames[job]}',
      if (before.team != team && job != 'supervisor') 'تیم: ${teamName(before.team)} بۆ ${teamName(team)}',
      if (staffPhone(before.phone) != phone) 'مۆبایل: ${before.phone.trim().isEmpty ? '—' : before.phone.trim()} بۆ ${phone.isEmpty ? '—' : phone}',
      for (final s in shifts)
        if (_shiftDiff(before, s.key, sal[s.key]) case final d?) 'مووچەی ${_shiftWord(s)}: $d',
    ];
    if (before.active && !active) {
      changes.add(StaffChange(StaffChangeKind.deactivated, row, before: before, what: what));
    } else if (!before.active && active) {
      changes.add(StaffChange(StaffChangeKind.reactivated, row, before: before, what: what));
    } else if (what.isNotEmpty) {
      changes.add(StaffChange(StaffChangeKind.changed, row, before: before, what: what));
    } else {
      same++;
    }
  }
  final missing = workers.where((w) => w.active && !seen.contains(w.id)).length;
  return StaffPlan(changes: changes, errors: errors, same: same, missing: missing, shiftKeys: cShift.keys.toList());
}

String? _shiftDiff(AttWorker w, String shift, (num, String)? now) {
  final old = w.shifts.where((x) => x.shift == shift).firstOrNull;
  if (old == null && now == null) return null;
  if (old == null) return 'نوێ ${_money(now!.$1, now.$2)}';
  if (now == null) return 'لابرا (${_money(old.salary, old.currency)})';
  if (old.salary == now.$1 && old.currency == now.$2) return null;
  return '${_money(old.salary, old.currency)} بۆ ${_money(now.$1, now.$2)}';
}

// ═══════════════════════════════ تۆمارکردن ═══════════════════════════════

class StaffImport {
  StaffImport._();

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<Map<String, dynamic>> Function(List<Map<String, dynamic>> rows)? debugApply;

  static List<Map<String, dynamic>> payload(StaffPlan plan) => [
        for (final c in plan.changes)
          {
            'id': c.row.id,
            'name': c.row.name,
            'job': c.row.job,
            'team': c.row.team,
            'phone': c.row.phone,
            'active': c.row.active,
            'shifts': [
              for (final MapEntry(key: k, value: (n, cur)) in c.row.shifts.entries) {'shift': k, 'salary': n, 'currency': cur},
            ],
            // شەفتێک کە ستوونی هەیە و بەتاڵە: لادەبرێت
            'cleared': [for (final k in plan.shiftKeys) if (!c.row.shifts.containsKey(k)) k],
          },
      ];

  /// هەمووی پێکەوە، یان هیچی → (زیادکراو، گۆڕاو)
  static Future<(int, int)> apply(StaffPlan plan) async {
    final rows = payload(plan);
    final r = debugApply != null
        ? await debugApply!(rows)
        : Map<String, dynamic>.from(await Once.send('staff_import', {'p_rows': rows},
            plain: () => Supabase.instance.client.rpc('staff_import', params: {'p_rows': rows})) as Map);
    if (r['status'] != 'ok') throw Exception('${r['status']}');
    return ((r['added'] as num?)?.toInt() ?? 0, (r['changed'] as num?)?.toInt() ?? 0);
  }
}
