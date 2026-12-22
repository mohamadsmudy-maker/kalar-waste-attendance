// lib/services/people_reports.dart
//
// 📊 داتای ڕاپۆرتەکانی ئامادەبوون، لێبڕین و ئیزافی، کارمەندان و جووڵەی ئۆتۆمبێل
// (attendance_report، adjust_report، staff_report، fleet_report).
import 'package:supabase_flutter/supabase_flutter.dart';

import 'store_report.dart' show ReportRange;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
int _i(Object? v) => _n(v).toInt();
DateTime? _d(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();
List<Map> _l(Object? v) => [for (final x in (v as List? ?? const [])) x as Map];
Map _m(Object? v) => v as Map? ?? const {};

Future<Map> _call(String fn, [ReportRange? r]) async {
  final m = await Supabase.instance.client.rpc(
    fn,
    params: r == null ? null : {'p_from': ReportRange.iso(r.from), 'p_to': ReportRange.iso(r.to)},
  ) as Map;
  if (m['status'] == 'range') throw Exception('ماوەکە زۆر درێژە: زۆرترین ساڵێک');
  if (m['status'] != 'ok') throw Exception('${m['status']}');
  return m;
}

/// ڕێژەی ئامادەبوون (٠–١)؛ null ← هیچ تۆمارێک نییە
double? presenceRate(int present, int absent) => present + absent == 0 ? null : present / (present + absent);

// ───────────────────────── ئامادەبوون ─────────────────────────

class AttTeamRow {
  AttTeamRow(Map m)
      : team = '${m['team']}',
        name = '${m['name'] ?? ''}',
        shift = '${m['shift_name'] ?? ''}',
        people = _i(m['people']),
        present = _i(m['p']),
        absent = _i(m['a']),
        prevPresent = _i(m['pp']),
        prevAbsent = _i(m['pa']),
        noData = _i(m['nodata']);

  final String team, name, shift;
  final int people, present, absent, prevPresent, prevAbsent, noData;
  double? get rate => presenceRate(present, absent);
  double? get prevRate => presenceRate(prevPresent, prevAbsent);
}

class AttPersonRow {
  AttPersonRow(Map m)
      : id = _i(m['id']),
        name = '${m['name'] ?? ''}',
        team = '${m['team'] ?? ''}',
        job = '${m['job'] ?? ''}',
        present = _i(m['p']),
        absent = _i(m['a']),
        auto = _i(m['auto']),
        leave = _i(m['leave']),
        last = _d(m['last']);

  final int id, present, absent, auto, leave;
  final String name, team, job;
  final DateTime? last;
  double? get rate => presenceRate(present, absent);
}

class AttendanceReport {
  AttendanceReport.fromMap(this.range, Map m)
      : present = _i(_m(m['totals'])['present']),
        absent = _i(_m(m['totals'])['absent']),
        auto = _i(_m(m['totals'])['auto']),
        people = _i(_m(m['totals'])['people']),
        days = _i(_m(m['totals'])['days']),
        prevPresent = _i(_m(m['prev'])['present']),
        prevAbsent = _i(_m(m['prev'])['absent']),
        leaveDays = _i(m['leave_days']),
        noData = _i(m['nodata']),
        noDataDays = [
          for (final x in _l(m['nodata_days'])) (d: _d(x['d'])!, team: '${x['team']}', shift: '${x['shift']}'),
        ],
        series = [for (final x in _l(m['series'])) (d: _d(x['d'])!, present: _i(x['p']), absent: _i(x['a']))],
        weekdays = [for (final x in _l(m['weekdays'])) (day: _i(x['dow']), present: _i(x['p']), absent: _i(x['a']))],
        teams = [for (final x in _l(m['teams'])) AttTeamRow(x)],
        workers = [for (final x in _l(m['workers'])) AttPersonRow(x)],
        leaves = [
          for (final x in _l(m['leaves']))
            (kind: '${x['kind']}', n: _i(x['n']), days: _i(x['days']), people: _i(x['people'])),
        ],
        _jobs = _m(m['jobs']),
        app = {for (final e in _m(m['app']).entries) '${e.key}': _i(e.value)};

  final ReportRange range;
  final int present, absent, auto, people, days, prevPresent, prevAbsent, leaveDays;

  /// شەفتی بێ داتا: لیست نەنێردراوە و کەس ئەپی بەکارنەهێناوە (لە ڕێژەدا نییە)
  final int noData;
  final List<({DateTime d, String team, String shift})> noDataDays;
  final List<({DateTime d, int present, int absent})> series;

  /// 1 = دووشەممە … 7 = یەکشەممە
  final List<({int day, int present, int absent})> weekdays;
  final List<AttTeamRow> teams;
  final List<AttPersonRow> workers;
  final List<({String kind, int n, int days, int people})> leaves;
  final Map _jobs;
  final Map<String, int> app;

  double? get rate => presenceRate(present, absent);
  double? get prevRate => presenceRate(prevPresent, prevAbsent);
  double? jobRate(String job) => presenceRate(_i(_m(_jobs[job])['p']), _i(_m(_jobs[job])['a']));

  /// ڕێژەی تیمێک بە هەموو شەفتەکانیەوە
  double? teamRate(String team) {
    final l = teams.where((t) => t.team == team);
    return presenceRate(l.fold(0, (a, t) => a + t.present), l.fold(0, (a, t) => a + t.absent));
  }

  List<AttPersonRow> get absentees => [for (final w in workers) if (w.absent > 0) w];
  List<AttPersonRow> get onLeave => [for (final w in workers) if (w.leave > 0) w]..sort((a, b) => b.leave.compareTo(a.leave));

  /// هیچ غیابێکیان نییە (بە لانیکەم نیوەی ڕۆژەکان تۆمارکراو)
  List<AttPersonRow> get perfect => [
        for (final w in workers)
          if (w.absent == 0 && w.present > 0 && w.present * 2 >= days) w,
      ]..sort((a, b) {
          final c = b.present.compareTo(a.present);
          return c != 0 ? c : a.name.compareTo(b.name);
        });

  static Future<AttendanceReport> Function(ReportRange r) loader =
      (r) async => AttendanceReport.fromMap(r, await _call('attendance_report', r));
}

// ───────────────────────── لێبڕین و ئیزافی ─────────────────────────

class AdjustPerson {
  AdjustPerson(Map m)
      : id = _i(m['id']),
        name = '${m['name'] ?? ''}',
        team = '${m['team'] ?? '—'}',
        deduction = _n(m['ded']),
        deductions = _i(m['dn']),
        overtime = _n(m['ot']),
        overtimes = _i(m['on']),
        overtimeDays = _n(m['od']);
  final int id, deductions, overtimes;
  final String name, team;
  final num deduction, overtime, overtimeDays;
}

class AdjustReport {
  AdjustReport.fromMap(this.range, Map m)
      : deduction = _n(_m(m['ded'])['sum']),
        deductions = _i(_m(m['ded'])['n']),
        deductionPeople = _i(_m(m['ded'])['people']),
        overtime = _n(_m(m['ot'])['sum']),
        overtimes = _i(_m(m['ot'])['n']),
        overtimeDays = _n(_m(m['ot'])['days']),
        overtimePeople = _i(_m(m['ot'])['people']),
        prevDeduction = _n(_m(m['prev'])['ded']),
        prevOvertime = _n(_m(m['prev'])['ot']),
        pending = _i(m['pending']),
        rejected = _i(m['rejected']),
        series = [for (final x in _l(m['series'])) (d: _d(x['d'])!, deduction: _n(x['ded']), overtime: _n(x['ot']))],
        reasons = [
          for (final x in _l(m['reasons'])) (deduction: x['ded'] == true, why: '${x['why']}', n: _i(x['n']), sum: _n(x['sum'])),
        ],
        givers = [
          for (final x in _l(m['givers']))
            (name: '${x['name']}', deductions: _i(x['ded']), overtimes: _i(x['ot']), sum: _n(x['sum'])),
        ],
        teams = [for (final x in _l(m['teams'])) (name: '${x['name']}', deduction: _n(x['ded']), overtime: _n(x['ot']))],
        people = [for (final x in _l(m['people'])) AdjustPerson(x)];

  final ReportRange range;
  final num deduction, overtime, overtimeDays, prevDeduction, prevOvertime;
  final int deductions, deductionPeople, overtimes, overtimePeople, pending, rejected;
  final List<({DateTime d, num deduction, num overtime})> series;
  final List<({bool deduction, String why, int n, num sum})> reasons;
  final List<({String name, int deductions, int overtimes, num sum})> givers;
  final List<({String name, num deduction, num overtime})> teams;
  final List<AdjustPerson> people;

  static Future<AdjustReport> Function(ReportRange r) loader =
      (r) async => AdjustReport.fromMap(r, await _call('adjust_report', r));
}

// ───────────────────────── کارمەندان ─────────────────────────

class StaffRow {
  StaffRow(Map m)
      : id = _i(m['id']),
        name = '${m['name'] ?? ''}',
        team = '${m['team'] ?? ''}',
        job = '${m['job'] ?? ''}',
        foreign = m['foreign'] == true,
        phone = m['phone'] == true,
        hasPhone = m['has_phone'] != false,
        photo = m['photo'] == true,
        hired = _d(m['hired']),
        docs = _i(m['docs']),
        account = m['account'] == true,
        seen = _d(m['seen']),
        items = _i(m['items']);

  final int id, docs, items;
  final String name, team, job;
  final bool foreign, phone, hasPhone, photo, account;
  final DateTime? hired, seen;

  /// زانیاریی کەم لە پڕۆفایلدا
  List<String> get missing => [
        if (!phone && hasPhone) 'ژمارەی مۆبایل',
        if (!photo) 'وێنە',
        if (hired == null) 'بەرواری دامەزراندن',
        if (docs == 0) 'بەڵگەنامە',
      ];
}

const jobNames = {'worker': 'کرێکار', 'driver': 'شۆفێر', 'supervisor': 'چاودێر', 'staff': 'ئیدارە'};

class StaffReport {
  StaffReport.fromMap(Map m)
      : removed = _i(m['removed']),
        rows = [for (final x in _l(m['rows'])) StaffRow(x)];

  final int removed;
  final List<StaffRow> rows;

  int count(bool Function(StaffRow r) f) => rows.where(f).length;

  /// پڕبوونەوەی زانیاری: چوار خانە بۆ هەر کەسێک
  double get complete =>
      rows.isEmpty ? 0 : 1 - rows.fold<int>(0, (a, r) => a + r.missing.length) / (rows.length * 4);

  Map<String, int> by(String Function(StaffRow r) f) {
    final out = <String, int>{};
    for (final r in rows) {
      out[f(r)] = (out[f(r)] ?? 0) + 1;
    }
    return out;
  }

  static Future<StaffReport> Function() loader = () async => StaffReport.fromMap(await _call('staff_report'));
}

// ───────────────────────── جووڵەی ئۆتۆمبێل ─────────────────────────

class FleetRow {
  FleetRow(Map m)
      : id = _i(m['id']),
        name = '${m['name'] ?? ''}',
        plate = '${m['plate'] ?? ''}',
        driver = m['driver'] as String?,
        km = _n(m['km']),
        days = _i(m['days']),
        trips = _i(m['trips']),
        down = _i(m['down']),
        stopped = m['stopped'] == true,
        swaps = _i(m['swaps']);

  final int id, days, trips, down, swaps;
  final String name, plate;
  final String? driver;
  final num km;
  final bool stopped;
  String get label => plate.isEmpty ? name : '$name ($plate)';
}

class FleetReport {
  FleetReport.fromMap(this.range, Map m)
      : vehicles = [for (final x in _l(m['vehicles'])) FleetRow(x)],
        prevKm = _n(m['prev_km']),
        series = [for (final x in _l(m['series'])) (d: _d(x['d'])!, km: _n(x['km']))],
        stops = [
          for (final x in _l(m['stops']))
            (vehicle: '${x['vehicle']}', from: _d(x['from'])!, to: _d(x['to']), note: '${x['note'] ?? ''}'),
        ],
        swaps = [for (final x in _l(m['swaps'])) (reason: '${x['reason']}', n: _i(x['n']))];

  final ReportRange range;
  final List<FleetRow> vehicles;
  final num prevKm;
  final List<({DateTime d, num km})> series;
  final List<({String vehicle, DateTime from, DateTime? to, String note})> stops;
  final List<({String reason, int n})> swaps;

  num get km => vehicles.fold<num>(0, (a, v) => a + v.km);
  int get trips => vehicles.fold(0, (a, v) => a + v.trips);
  int get downDays => vehicles.fold(0, (a, v) => a + v.down);
  List<FleetRow> get moved => [for (final v in vehicles) if (v.km > 0) v];
  List<FleetRow> get down => [for (final v in vehicles) if (v.down > 0) v]..sort((a, b) => b.down.compareTo(a.down));
  List<FleetRow> get idle => [for (final v in vehicles) if (v.km <= 0 && v.down == 0) v];

  static Future<FleetReport> Function(ReportRange r) loader =
      (r) async => FleetReport.fromMap(r, await _call('fleet_report', r));
}
