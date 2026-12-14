// lib/services/ops_service.dart
//
// 🛠 کارە ئیدارییەکان:
//   • 🔒 داخستن/کردنەوەی مانگ (دوای دانی مووچە)
//   • 🧹 سڕینەوەی سێلفی کۆن (Supabase بێبەرامبەر تەنها ١ گیگابایتی هەیە)
//   • 📊 ئاماری مانگ
//   • 💾 پشتگیری (Backup) — هەموو خشتەکان لە یەک فایلی zip
//   • 🚛 سەیارەکان (گەشت، سووتەمەنی، چاککردنەوە)
//   • 📣 سکاڵاکان
import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';
import 'outbox.dart';

SupabaseClient get _db => Supabase.instance.client;
String _ymd(DateTime d) => AttendanceService.ymd(d);
num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

// ═══════════════════════════════════════════════════════════════════
// 🔒 داخستنی مانگ
// ═══════════════════════════════════════════════════════════════════
class ClosedMonth {
  const ClosedMonth({required this.month, required this.closedAt, required this.closedBy});
  final DateTime month;
  final DateTime? closedAt;
  final String closedBy;

  factory ClosedMonth.fromMap(Map<String, dynamic> m) => ClosedMonth(
        month: DateTime.parse('${m['month']}'),
        closedAt: _t(m['closed_at']),
        closedBy: '${m['closed_by'] ?? ''}',
      );
}

class MonthLock {
  MonthLock._();

  static Future<List<ClosedMonth>> list() async {
    final rows = await _db.from('closed_months').select('month, closed_at, closed_by').order('month', ascending: false)
        as List;
    return [for (final r in rows) ClosedMonth.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<bool> isClosed(DateTime month) async {
    final r = await _db.rpc('month_closed', params: {'p_day': _ymd(month)});
    return r == true;
  }

  /// → 'ok' | 'forbidden' | 'future' | 'already'
  static Future<String> close(DateTime month) async =>
      '${await _db.rpc('close_month', params: {'p_month': _ymd(DateTime(month.year, month.month))})}';

  /// → 'ok' | 'forbidden' | 'not_closed'
  static Future<String> reopen(DateTime month) async =>
      '${await _db.rpc('reopen_month', params: {'p_month': _ymd(DateTime(month.year, month.month))})}';
}

// ═══════════════════════════════════════════════════════════════════
// 🧹 سێلفی کۆن
// ═══════════════════════════════════════════════════════════════════
class SelfieCleanup {
  SelfieCleanup._();

  static const _kLast = 'selfies.cleanup.last';

  /// هەموو سێلفییە کۆنەکان دەسڕێتەوە → ژمارەی سڕاوەکان
  static Future<int> run({int maxRounds = 20}) async {
    var total = 0;
    for (var i = 0; i < maxRounds; i++) {
      final rows = await _db.rpc('old_selfies', params: {'p_limit': 500}) as List;
      final paths = [for (final r in rows) '$r'];
      if (paths.isEmpty) break;
      for (var j = 0; j < paths.length; j += 100) {
        final part = paths.sublist(j, j + 100 > paths.length ? paths.length : j + 100);
        await _db.storage.from('selfies').remove(part);
      }
      total += paths.length;
      if (paths.length < 500) break;
    }
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLast, DateTime.now().toIso8601String());
    return total;
  }

  /// ڕۆژی جارێک، بێدەنگ (لە کاتی کردنەوەی ئەپی ئەدمین)
  static Future<void> daily() async {
    try {
      final p = await SharedPreferences.getInstance();
      final last = DateTime.tryParse(p.getString(_kLast) ?? '');
      if (last != null && DateTime.now().difference(last) < const Duration(hours: 20)) return;
      final n = await run();
      if (n > 0) debugPrint('🧹 $n old selfies removed');
      // ڕێڕەوی وردی کۆن (track_keep_days)
      final t = await _db.rpc('purge_track_points');
      debugPrint('🧹 old route points removed: $t');
    } catch (e) {
      debugPrint('⚠️ selfie cleanup: $e');
    }
  }
}

// ═══════════════════════════════════════════════════════════════════
// 📊 ئامار
// ═══════════════════════════════════════════════════════════════════
class TeamStat {
  const TeamStat({
    required this.team,
    required this.name,
    required this.supervisors,
    required this.workers,
    required this.present,
    required this.absent,
    required this.prevPresent,
    required this.prevAbsent,
    required this.missedChecks,
    required this.mockDays,
  });

  final String team;
  final String name;
  final String supervisors;
  final int workers;
  final int present;
  final int absent;
  final int prevPresent;
  final int prevAbsent;
  final int missedChecks;
  final int mockDays;

  /// ڕێژەی ئامادەنەبوون (٠–١)؛ null = هیچ تۆمارێک نییە
  double? get rate => present + absent == 0 ? null : absent / (present + absent);
  double? get prevRate => prevPresent + prevAbsent == 0 ? null : prevAbsent / (prevPresent + prevAbsent);

  factory TeamStat.fromMap(Map<String, dynamic> m) => TeamStat(
        team: '${m['team']}',
        name: '${m['name'] ?? m['team']}',
        supervisors: '${m['supervisors'] ?? ''}',
        workers: _n(m['workers']).toInt(),
        present: _n(m['present']).toInt(),
        absent: _n(m['absent']).toInt(),
        prevPresent: _n(m['prev_present']).toInt(),
        prevAbsent: _n(m['prev_absent']).toInt(),
        missedChecks: _n(m['missed_checks']).toInt(),
        mockDays: _n(m['mock_days']).toInt(),
      );
}

class MonthStats {
  const MonthStats({
    required this.teams,
    required this.topAbsent,
    required this.days,
    required this.pending,
    required this.closed,
  });

  final List<TeamStat> teams;

  /// (ناو، تیم، ژمارەی ئامادەنەبوون)
  final List<(int, String, String, int)> topAbsent;

  /// (ڕۆژ، ئامادەنەبوون، کۆ)
  final List<(DateTime, int, int)> days;
  final Map<String, int> pending;
  final bool closed;

  int get present => teams.fold(0, (a, t) => a + t.present);
  int get absent => teams.fold(0, (a, t) => a + t.absent);
  double? get rate => present + absent == 0 ? null : absent / (present + absent);
  double? get prevRate {
    final p = teams.fold(0, (a, t) => a + t.prevPresent), b = teams.fold(0, (a, t) => a + t.prevAbsent);
    return p + b == 0 ? null : b / (p + b);
  }

  factory MonthStats.fromMap(Map<String, dynamic> m) => MonthStats(
        teams: [for (final t in (m['teams'] as List? ?? const [])) TeamStat.fromMap(Map<String, dynamic>.from(t as Map))],
        topAbsent: [
          for (final t in (m['top_absent'] as List? ?? const []))
            if (t is Map) (_n(t['worker_id']).toInt(), '${t['name']}', '${t['team']}', _n(t['absent']).toInt()),
        ],
        days: [
          for (final d in (m['days'] as List? ?? const []))
            if (d is Map) (DateTime.parse('${d['day']}'), _n(d['absent']).toInt(), _n(d['total']).toInt()),
        ],
        pending: {
          for (final e in (m['pending'] as Map? ?? const {}).entries) '${e.key}': _n(e.value).toInt(),
        },
        closed: m['closed'] == true,
      );

  static Future<MonthStats?> load(DateTime month) async {
    final r = await _db.rpc('month_stats', params: {'p_month': _ymd(DateTime(month.year, month.month))});
    return r is Map ? MonthStats.fromMap(Map<String, dynamic>.from(r)) : null;
  }
}

// ═══════════════════════════════════════════════════════════════════
// 💾 پشتگیری
// ═══════════════════════════════════════════════════════════════════
class Backup {
  Backup._();

  /// خشتەکان بە ڕیزبەندی گرنگی؛ شوێنەکان (locations) زۆرن، بۆیە جیان
  static const tables = [
    'teams', 'shifts', 'team_shift_hours', 'profiles', 'supervisor_teams', 'workers', 'worker_shifts',
    'worker_private', 'worker_documents', 'worker_requests', 'submissions', 'attendance', 'adjustments',
    'fine_reasons', 'leaves', 'assignments', 'holidays', 'exchange_rates', 'closed_months', 'duty_sessions',
    'presence_checks', 'face_flags', 'vehicles', 'vehicle_logs', 'vehicle_repairs', 'complaints', 'audit_log',
  ];

  static Future<List<Map<String, dynamic>>> _all(String table) async {
    const page = 1000;
    final out = <Map<String, dynamic>>[];
    for (var from = 0;; from += page) {
      final rows = await _db.from(table).select().range(from, from + page - 1) as List;
      out.addAll([for (final r in rows) Map<String, dynamic>.from(r as Map)]);
      if (rows.length < page) break;
    }
    return out;
  }

  /// → فایلی zip: هەر خشتەیەک فایلێکی JSON. [onProgress] (خشتە، ژمارە)
  static Future<Uint8List> build({bool locations = false, void Function(String, int)? onProgress}) async {
    final archive = Archive();
    final counts = <String, Object>{};
    for (final t in [...tables, if (locations) 'locations']) {
      try {
        final rows = await _all(t);
        final bytes = utf8.encode(jsonEncode(rows));
        archive.addFile(ArchiveFile('$t.json', bytes.length, bytes));
        counts[t] = rows.length;
        onProgress?.call(t, rows.length);
      } catch (e) {
        debugPrint('⚠️ backup $t: $e');
        counts[t] = 'error: $e';
      }
    }
    try {
      final f = await _db.rpc('features');
      final b = utf8.encode(jsonEncode(f));
      archive.addFile(ArchiveFile('features.json', b.length, b));
    } catch (_) {}
    final info = utf8.encode(const JsonEncoder.withIndent('  ').convert({
      'created_at': DateTime.now().toIso8601String(),
      'tables': counts,
      'note': 'Kalar waste attendance backup — one JSON file per table',
    }));
    archive.addFile(ArchiveFile('_info.json', info.length, info));
    return Uint8List.fromList(ZipEncoder().encode(archive));
  }
}

// ═══════════════════════════════════════════════════════════════════
// 🚛 سەیارەکان
// ═══════════════════════════════════════════════════════════════════
const vehicleKinds = {
  'compactor': 'کابیسە',
  'truck': 'لۆری',
  'loader': 'شۆفڵ',
  'tanker': 'تانکەر',
  'other': 'تر',
};

class Vehicle {
  const Vehicle({
    required this.id,
    required this.name,
    this.plate,
    this.kind = 'compactor',
    this.driverId,
    this.driverName,
    this.active = true,
  });

  final int id;
  final String name;
  final String? plate;
  final String kind;
  final int? driverId;
  final String? driverName;
  final bool active;

  String get label => plate == null || plate!.isEmpty ? name : '$name ($plate)';

  factory Vehicle.fromMap(Map<String, dynamic> m) => Vehicle(
        id: _n(m['id']).toInt(),
        name: '${m['name']}',
        plate: m['plate'] as String?,
        kind: '${m['kind'] ?? 'compactor'}',
        driverId: m['driver_id'] == null ? null : _n(m['driver_id']).toInt(),
        driverName: (m['workers'] is Map) ? '${(m['workers'] as Map)['name']}' : null,
        active: m['active'] != false,
      );
}

class VehicleLog {
  const VehicleLog({
    required this.id,
    required this.vehicleId,
    required this.date,
    required this.trips,
    required this.fuelLiters,
    required this.fuelCost,
    this.odometer,
    this.note = '',
    this.by = '',
  });

  final int id;
  final int vehicleId;
  final DateTime date;
  final int trips;
  final num fuelLiters;
  final num fuelCost;
  final int? odometer;
  final String note;
  final String by;

  factory VehicleLog.fromMap(Map<String, dynamic> m) => VehicleLog(
        id: _n(m['id']).toInt(),
        vehicleId: _n(m['vehicle_id']).toInt(),
        date: DateTime.parse('${m['work_date']}'),
        trips: _n(m['trips']).toInt(),
        fuelLiters: _n(m['fuel_liters']),
        fuelCost: _n(m['fuel_cost']),
        odometer: m['odometer'] == null ? null : _n(m['odometer']).toInt(),
        note: '${m['note'] ?? ''}',
        by: '${m['created_by_name'] ?? ''}',
      );
}

class VehicleRepair {
  const VehicleRepair({
    required this.id,
    required this.vehicleId,
    required this.date,
    required this.description,
    this.cost,
    this.done = false,
    this.by = '',
  });

  final int id;
  final int vehicleId;
  final DateTime date;
  final String description;
  final num? cost;
  final bool done;
  final String by;

  factory VehicleRepair.fromMap(Map<String, dynamic> m) => VehicleRepair(
        id: _n(m['id']).toInt(),
        vehicleId: _n(m['vehicle_id']).toInt(),
        date: DateTime.parse('${m['work_date']}'),
        description: '${m['description']}',
        cost: m['cost'] == null ? null : _n(m['cost']),
        done: m['status'] == 'done',
        by: '${m['created_by_name'] ?? ''}',
      );
}

class VehicleMonth {
  const VehicleMonth({
    required this.vehicleId,
    required this.name,
    this.plate,
    required this.kind,
    this.driver,
    required this.days,
    required this.trips,
    required this.fuelLiters,
    required this.fuelCost,
    required this.repairs,
    required this.repairCost,
    required this.openRepairs,
  });

  final int vehicleId;
  final String name;
  final String? plate;
  final String kind;
  final String? driver;
  final int days;
  final int trips;
  final num fuelLiters;
  final num fuelCost;
  final int repairs;
  final num repairCost;
  final int openRepairs;

  factory VehicleMonth.fromMap(Map<String, dynamic> m) => VehicleMonth(
        vehicleId: _n(m['vehicle_id']).toInt(),
        name: '${m['name']}',
        plate: m['plate'] as String?,
        kind: '${m['kind']}',
        driver: m['driver'] as String?,
        days: _n(m['days']).toInt(),
        trips: _n(m['trips']).toInt(),
        fuelLiters: _n(m['fuel_liters']),
        fuelCost: _n(m['fuel_cost']),
        repairs: _n(m['repairs']).toInt(),
        repairCost: _n(m['repair_cost']),
        openRepairs: _n(m['open_repairs']).toInt(),
      );
}

class VehicleService {
  VehicleService._();

  static Future<List<Vehicle>> vehicles({bool activeOnly = false}) async {
    var q = _db.from('vehicles').select('*, workers(name)');
    if (activeOnly) q = q.eq('active', true);
    final rows = await q.order('name') as List;
    return [for (final r in rows) Vehicle.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> saveVehicle({
    int? id,
    required String name,
    String? plate,
    required String kind,
    int? driverId,
    bool active = true,
  }) async {
    final row = {
      'name': name.trim(),
      'plate': (plate ?? '').trim().isEmpty ? null : plate!.trim(),
      'kind': kind,
      'driver_id': driverId,
      'active': active,
    };
    if (id == null) {
      await _db.from('vehicles').insert(row);
    } else {
      await _db.from('vehicles').update(row).eq('id', id);
    }
  }

  static Future<List<VehicleMonth>> month(DateTime month) async {
    final rows = await _db.rpc('vehicle_month', params: {'p_month': _ymd(DateTime(month.year, month.month))}) as List;
    return [for (final r in rows) VehicleMonth.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<VehicleLog>> logs(int vehicleId, {int limit = 60}) async {
    final rows = await _db
        .from('vehicle_logs')
        .select()
        .eq('vehicle_id', vehicleId)
        .order('work_date', ascending: false)
        .order('id', ascending: false)
        .limit(limit) as List;
    return [for (final r in rows) VehicleLog.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<VehicleRepair>> repairs({int? vehicleId, bool openOnly = false}) async {
    var q = _db.from('vehicle_repairs').select();
    if (vehicleId != null) q = q.eq('vehicle_id', vehicleId);
    if (openOnly) q = q.eq('status', 'open');
    final rows = await q.order('work_date', ascending: false).limit(100) as List;
    return [for (final r in rows) VehicleRepair.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> addLog({
    required int vehicleId,
    required DateTime date,
    String? shift,
    required int trips,
    required num fuelLiters,
    required num fuelCost,
    int? odometer,
    String note = '',
  }) {
    final row = {
      'vehicle_id': vehicleId,
      'work_date': _ymd(date),
      'shift': shift,
      'trips': trips,
      'fuel_liters': fuelLiters,
      'fuel_cost': fuelCost,
      'odometer': odometer,
      'note': note.trim().isEmpty ? null : note.trim(),
    };
    // 📴 بێ ئینتەرنێت هەڵدەگیرێت و دواتر دەنێردرێت
    return Outbox.run(
      label: 'تۆماری ئۆتۆمبێل • ${_ymd(date)} • $trips گەشت',
      call: {'insert': 'vehicle_logs', 'row': row},
      queued: null,
      online: () async {
        await _db.from('vehicle_logs').insert(row);
      },
    );
  }

  static Future<void> deleteLog(int id) => _db.from('vehicle_logs').delete().eq('id', id);

  static Future<void> addRepair({required int vehicleId, required String description, num? cost}) =>
      _db.from('vehicle_repairs').insert({
        'vehicle_id': vehicleId,
        'description': description.trim(),
        'cost': cost,
      });

  /// تەنها ئەدمین
  static Future<void> closeRepair(int id, {num? cost, bool done = true}) =>
      _db.from('vehicle_repairs').update({'status': done ? 'done' : 'open', 'cost': ?cost}).eq('id', id);
}

// ═══════════════════════════════════════════════════════════════════
// 📣 سکاڵاکان
// ═══════════════════════════════════════════════════════════════════
const complaintSources = {'phone': 'تەلەفۆن', 'field': 'لە مەیدان', 'visit': 'سەردانی فەرمانگە', 'other': 'تر'};

class Complaint {
  const Complaint({
    required this.id,
    required this.createdAt,
    required this.area,
    this.description = '',
    this.team,
    this.lat,
    this.lng,
    this.photo,
    this.source = 'phone',
    this.citizenName = '',
    this.citizenPhone = '',
    this.status = 'open',
    this.by = '',
    this.resolvedAt,
    this.resolvedBy = '',
    this.resolvedNote = '',
  });

  final int id;
  final DateTime createdAt;
  final String area;
  final String description;
  final String? team;
  final double? lat;
  final double? lng;
  final String? photo;
  final String source;
  final String citizenName;
  final String citizenPhone;
  final String status;
  final String by;
  final DateTime? resolvedAt;
  final String resolvedBy;
  final String resolvedNote;

  bool get open => status == 'open';

  /// چەند کاتژمێری خایاند تا چارەسەر کرا
  Duration? get took => resolvedAt?.difference(createdAt);

  factory Complaint.fromMap(Map<String, dynamic> m) => Complaint(
        id: _n(m['id']).toInt(),
        createdAt: _t(m['created_at']) ?? DateTime.now(),
        area: '${m['area']}',
        description: '${m['description'] ?? ''}',
        team: m['team'] as String?,
        lat: m['lat'] == null ? null : _n(m['lat']).toDouble(),
        lng: m['lng'] == null ? null : _n(m['lng']).toDouble(),
        photo: m['photo'] as String?,
        source: '${m['source'] ?? 'phone'}',
        citizenName: '${m['citizen_name'] ?? ''}',
        citizenPhone: '${m['citizen_phone'] ?? ''}',
        status: '${m['status'] ?? 'open'}',
        by: '${m['created_by_name'] ?? ''}',
        resolvedAt: _t(m['resolved_at']),
        resolvedBy: '${m['resolved_by'] ?? ''}',
        resolvedNote: '${m['resolved_note'] ?? ''}',
      );
}

class ComplaintService {
  ComplaintService._();

  static Future<List<Complaint>> list({String? status, int limit = 200}) async {
    var q = _db.from('complaints').select();
    if (status != null) q = q.eq('status', status);
    final rows = await q.order('created_at', ascending: false).limit(limit) as List;
    return [for (final r in rows) Complaint.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  static Future<int> openCount() async {
    final rows = await _db.from('complaints').select('id').eq('status', 'open') as List;
    return rows.length;
  }

  static Future<void> add({
    required String area,
    String description = '',
    String? team,
    double? lat,
    double? lng,
    Uint8List? photo,
    String source = 'phone',
    String citizenName = '',
    String citizenPhone = '',
  }) async {
    final path = photo == null ? null : '${DateTime.now().millisecondsSinceEpoch}_${photo.length}.jpg';
    String? t(String s) => s.trim().isEmpty ? null : s.trim();
    final row = {
      'area': area.trim(),
      'description': t(description),
      'team': team,
      'lat': lat,
      'lng': lng,
      'photo': path,
      'source': source,
      'citizen_name': t(citizenName),
      'citizen_phone': t(citizenPhone),
    };
    // 📴 بێ ئینتەرنێت هەڵدەگیرێت (لەگەڵ وێنەکە) و دواتر دەنێردرێت
    await Outbox.run(
      label: 'سکاڵا • ${area.trim()}',
      call: {'insert': 'complaints', 'row': row},
      photo: photo,
      photoBucket: 'complaints',
      photoPath: path,
      queued: null,
      online: () async {
        if (photo != null) {
          await _db.storage.from('complaints').uploadBinary(path!, photo,
              fileOptions: const FileOptions(contentType: 'image/jpeg'));
        }
        await _db.from('complaints').insert(row);
      },
    );
  }

  static Future<void> setStatus(int id, String status, {String note = ''}) => _db
      .from('complaints')
      .update({'status': status, 'resolved_note': note.trim().isEmpty ? null : note.trim()}).eq('id', id);

  /// تەنها ئەدمین: گۆڕینی تیم
  static Future<void> setTeam(int id, String? team) => _db.from('complaints').update({'team': team}).eq('id', id);

  static Future<void> delete(int id) => _db.from('complaints').delete().eq('id', id);

  static Future<String?> photoUrl(String path) async {
    try {
      return await _db.storage.from('complaints').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }
}
