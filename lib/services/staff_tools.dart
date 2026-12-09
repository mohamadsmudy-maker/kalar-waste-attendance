// lib/services/staff_tools.dart
//
// 🧰 ئامرازەکانی ستاف (ئەدمین):
//   • جل و ئامێری دراو بە کرێکار
//   • بەسەرچوونی بەڵگەنامەکان
//   • ماوەی مۆڵەتی ساڵانە
//   • ڕاپۆرتی چاودێران
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';

SupabaseClient get _db => Supabase.instance.client;

DateTime? _date(Object? v) => v == null ? null : DateTime.tryParse('$v');

// ═══════════════════════════════════════════════════════════════════
// 👕 جل و ئامێر
// ═══════════════════════════════════════════════════════════════════
class Equipment {
  const Equipment({
    required this.id,
    required this.item,
    this.qty = 1,
    required this.givenOn,
    this.returnedOn,
    this.note = '',
    this.createdBy = '',
  });

  final int id;
  final String item;
  final int qty;
  final DateTime givenOn;
  final DateTime? returnedOn;
  final String note;
  final String createdBy;

  bool get returned => returnedOn != null;

  static Equipment fromMap(Map m) => Equipment(
    id: (m['id'] as num).toInt(),
    item: '${m['item'] ?? ''}',
    qty: (m['qty'] as num?)?.toInt() ?? 1,
    givenOn: _date(m['given_on']) ?? DateTime.now(),
    returnedOn: _date(m['returned_on']),
    note: '${m['note'] ?? ''}',
    createdBy: '${m['created_by'] ?? ''}',
  );

  /// ناوە باوەکان بۆ هەڵبژاردنی خێرا
  static const common = ['جلی کار', 'جلی بریقەدار', 'پێڵاو', 'دەستکێش', 'کڵاو', 'گسک', 'خاکەناز', 'ماسک', 'چاکەت'];

  static Future<List<Equipment>> list(int workerId) async {
    final rows =
        await _db
                .from('worker_equipment')
                .select()
                .eq('worker_id', workerId)
                .order('returned_on', nullsFirst: true)
                .order('given_on', ascending: false)
            as List;
    return [for (final r in rows) fromMap(r as Map)];
  }

  static Future<void> add(
    int workerId,
    String item, {
    int qty = 1,
    DateTime? givenOn,
    String note = '',
    String by = '',
  }) => _db.from('worker_equipment').insert({
    'worker_id': workerId,
    'item': item.trim(),
    'qty': qty,
    if (givenOn != null) 'given_on': AttendanceService.ymd(givenOn),
    'note': note.trim(),
    'created_by': by,
  });

  /// [on] = null ← هێشتا لای کرێکارە (گەڕانەوە هەڵدەوەشێتەوە)
  static Future<void> setReturned(int id, DateTime? on) =>
      _db.from('worker_equipment').update({'returned_on': on == null ? null : AttendanceService.ymd(on)}).eq('id', id);

  static Future<void> delete(int id) => _db.from('worker_equipment').delete().eq('id', id);
}

// ═══════════════════════════════════════════════════════════════════
// ⏰ بەسەرچوونی بەڵگەنامە
// ═══════════════════════════════════════════════════════════════════
class ExpiringDoc {
  const ExpiringDoc({
    required this.workerId,
    required this.name,
    required this.team,
    required this.title,
    required this.owner,
    required this.expiresOn,
    required this.daysLeft,
  });

  final int workerId;
  final String name;
  final String team;
  final String title;

  /// «خۆی» یان «منداڵ: سارا»
  final String owner;
  final DateTime expiresOn;
  final int daysLeft;

  bool get expired => daysLeft < 0;

  static ExpiringDoc fromMap(Map m) {
    final d = WorkerDocument(
      id: '${m['id']}',
      title: '${m['title'] ?? ''}',
      path: '',
      relation: '${m['relation'] ?? ''}',
      person: '${m['person'] ?? ''}',
    );
    return ExpiringDoc(
      workerId: (m['worker_id'] as num).toInt(),
      name: '${m['name'] ?? ''}',
      team: '${m['team'] ?? ''}',
      title: d.title.replaceAll(' - پێشەوە', '').replaceAll(' - پشتەوە', ''),
      owner: d.ownerLabel,
      expiresOn: _date(m['expires_on']) ?? DateTime.now(),
      daysLeft: (m['days_left'] as num?)?.toInt() ?? 0,
    );
  }

  /// پێشەوە و پشتەوەی هەمان کارت یەک دێڕن
  static List<ExpiringDoc> dedupe(List<ExpiringDoc> l) {
    final seen = <String>{};
    return [
      for (final d in l)
        if (seen.add('${d.workerId}|${d.owner}|${d.title}|${d.expiresOn}')) d,
    ];
  }

  static Future<List<ExpiringDoc>> load({int days = 30}) async {
    final rows = await _db.rpc('expiring_documents', params: {'p_days': days}) as List;
    return dedupe([for (final r in rows) fromMap(r as Map)]);
  }

  /// «٥ ڕۆژی ماوە» / «ئەمڕۆ» / «١٢ ڕۆژە بەسەرچووە»
  static String label(int daysLeft) => daysLeft < 0
      ? '${-daysLeft} ڕۆژە بەسەرچووە'
      : daysLeft == 0
      ? 'ئەمڕۆ بەسەردەچێت'
      : '$daysLeft ڕۆژی ماوە';

  /// کاتی بەسەرچوونی بەڵگەنامەیەک (هەردوو ڕووی کارت پێکەوە)
  static Future<void> setExpiry(List<String> docIds, DateTime? on) => _db
      .from('worker_documents')
      .update({'expires_on': on == null ? null : AttendanceService.ymd(on)})
      .inFilter('id', docIds);
}

// ═══════════════════════════════════════════════════════════════════
// 🏖 مۆڵەتی ساڵانە
// ═══════════════════════════════════════════════════════════════════
class LeaveBalance {
  const LeaveBalance({
    required this.year,
    required this.allowance,
    this.annual = 0,
    this.sick = 0,
    this.personal = 0,
    this.other = 0,
  });

  final int year, allowance, annual, sick, personal, other;

  int get remaining => allowance - annual;

  static LeaveBalance? fromJson(Object? v) {
    if (v is! Map) return null;
    int n(String k) => (v[k] as num?)?.toInt() ?? 0;
    return LeaveBalance(
      year: n('year'),
      allowance: n('allowance'),
      annual: n('annual'),
      sick: n('sick'),
      personal: n('personal'),
      other: n('other'),
    );
  }

  static Future<LeaveBalance?> load(int workerId, {int? year}) async =>
      fromJson(await _db.rpc('leave_balance', params: {'p_worker': workerId, 'p_year': year}));

  static Future<int> allowanceSetting() async {
    final r = await _db.rpc('leave_policy');
    return r is Map ? ((r['annual_days'] as num?)?.toInt() ?? 20) : 20;
  }

  /// → 'ok' | 'forbidden' | 'invalid'
  static Future<String> setAllowance(int days) async =>
      '${await _db.rpc('set_leave_policy', params: {'p_annual_days': days})}';
}

// ═══════════════════════════════════════════════════════════════════
// 📋 ڕاپۆرتی چاودێران
// ═══════════════════════════════════════════════════════════════════
class SupervisorRow {
  const SupervisorRow({
    required this.team,
    required this.teamName,
    required this.shift,
    required this.shiftName,
    this.supervisors = '',
    this.expected = 0,
    this.onTime = 0,
    this.late = 0,
    this.missing = 0,
    this.avgLateMinutes,
    this.absences = 0,
    this.deductions = 0,
    this.deductionAmount = 0,
  });

  final String team, teamName, shift, shiftName, supervisors;
  final int expected, onTime, late, missing, absences, deductions;
  final int? avgLateMinutes;
  final num deductionAmount;

  /// ڕێژەی ناردن لە کاتی خۆیدا (null = هیچ ڕۆژێک نەبووە)
  double? get onTimeRate => expected == 0 ? null : onTime / expected;

  static SupervisorRow fromMap(Map m) {
    int n(String k) => (m[k] as num?)?.toInt() ?? 0;
    return SupervisorRow(
      team: '${m['team']}',
      teamName: '${m['team_name'] ?? ''}',
      shift: '${m['shift']}',
      shiftName: '${m['shift_name'] ?? ''}',
      supervisors: '${m['supervisors'] ?? ''}',
      expected: n('expected'),
      onTime: n('on_time'),
      late: n('late'),
      missing: n('missing'),
      avgLateMinutes: (m['avg_late_minutes'] as num?)?.toInt(),
      absences: n('absences'),
      deductions: n('deductions'),
      deductionAmount: (m['deduction_amount'] as num?) ?? 0,
    );
  }

  static Future<List<SupervisorRow>> load(DateTime month) async {
    final rows = await _db.rpc(
      'supervisor_report',
      params: {'p_month': AttendanceService.ymd(DateTime(month.year, month.month))},
    ) as List;
    return [for (final r in rows) fromMap(r as Map)];
  }
}
