// lib/services/shift_work.dart
//
// 🧰 ئیشی شەفت: ئێوارانی لە ناکاو (گەڵابە، تەنکەر…) و چەند ڕۆژێک لە شوێنێکی تر.
// هەر تۆمارێک لە لیستی مووچەدا ڕیزێکی خۆی هەیە: نرخی مانگانە × ڕۆژ ÷ ٣٠.
// ڕۆژانی «جێگرەوە دابنێ»ش (ئەگەر نرخی ئەو شوێنە زیاترە) خۆکار لێرە دەردەکەون.
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';
import 'ops_service.dart' show Vehicle, VehicleService;

SupabaseClient get _db => Supabase.instance.client;

/// مووچەی ڕیزێک وەک لیستی کۆمپانیا: خڕکراوە بۆ نزیکترین ٢٥٠ (هەمان ژمێردنی سێرڤەر)
int shiftPay(num monthly, int days) => (monthly * days.clamp(0, 30) / 30 / 250).round() * 250;

int _int(Object? v) => (v as num?)?.toInt() ?? 0;

/// جۆری کار (گەڵابە، کابیسە…) لە شەفتێکدا: ناونیشان و نرخی شۆفێر و کرێکار
class WorkKind {
  const WorkKind({
    required this.id,
    required this.shift,
    required this.name,
    required this.driverTitle,
    required this.workerTitle,
    this.driverSalary,
    this.workerSalary,
    this.active = true,
  });

  final int id;
  final String shift, name, driverTitle, workerTitle;
  final num? driverSalary, workerSalary;
  final bool active;

  String title(String job) => job == 'driver' ? driverTitle : workerTitle;
  num? salary(String job) => job == 'driver' ? driverSalary : workerSalary;

  factory WorkKind.fromMap(Map<String, dynamic> m) => WorkKind(
        id: _int(m['id']),
        shift: '${m['shift']}',
        name: '${m['name']}',
        driverTitle: '${m['driver_title']}',
        workerTitle: '${m['worker_title']}',
        driverSalary: m['driver_salary'] as num?,
        workerSalary: m['worker_salary'] as num?,
        active: m['active'] != false,
      );
}

/// کەسێک بۆ هەڵبژاردن
class ShiftPerson {
  const ShiftPerson({
    required this.id,
    required this.name,
    this.job = 'worker',
    this.team = '',
    this.photo,
    this.salary,
    this.otherSalary,
    this.busy = const [],
  });

  final int id;
  final String name, job, team;
  final String? photo;

  /// مووچەی بنەڕەتی هەمان شەفت (null = ئەم شەفتەی نییە)
  final num? salary;

  /// مووچەی شەفتەکەی تر
  final num? otherSalary;

  /// ڕۆژانی هەڵبژێردراو کە پێشتر تۆمارکراون (ڕۆژ، ناونیشان)
  final List<(DateTime, String)> busy;

  factory ShiftPerson.fromMap(Map<String, dynamic> m) => ShiftPerson(
        id: _int(m['id']),
        name: '${m['name'] ?? ''}',
        job: '${m['job'] ?? 'worker'}',
        team: '${m['team'] ?? ''}',
        photo: m['photo'] as String?,
        salary: m['salary'] as num?,
        otherSalary: m['other_salary'] as num?,
        busy: [
          for (final b in (m['busy'] as List? ?? const []))
            (DateTime.parse('${(b as Map)['date']}'), '${b['title']}'),
        ],
      );
}

/// تۆمارێک: کەسێک، ڕۆژێک، شەفتێک
class ShiftEntry {
  const ShiftEntry({
    required this.id,
    required this.workerId,
    required this.name,
    required this.date,
    required this.shift,
    required this.title,
    required this.salary,
    this.job = 'worker',
    this.kind,
    this.vehicle,
    this.plate,
    this.note,
    this.by,
    this.auto = false,
  });

  final int id, workerId;
  final String name, shift, job, title;
  final DateTime date;
  final num salary;
  final String? kind, vehicle, plate, note, by;

  /// لە لیستی ئامادەبوونەوە هاتووە (چاودێر وەک جێگرەوە هێناویەتی): لێرە ناسڕدرێتەوە
  final bool auto;

  /// «کابیسە ٣ (١٢٣٤)»
  String? get vehicleLabel =>
      vehicle == null ? null : (plate == null || plate!.trim().isEmpty ? vehicle : '$vehicle (${plate!.trim()})');

  factory ShiftEntry.fromMap(Map<String, dynamic> m) => ShiftEntry(
        id: _int(m['id']),
        workerId: _int(m['worker_id']),
        name: '${m['name'] ?? ''}',
        date: DateTime.parse('${m['date']}'),
        shift: '${m['shift']}',
        job: '${m['job'] ?? 'worker'}',
        title: '${m['title'] ?? ''}',
        salary: (m['salary'] as num?) ?? 0,
        kind: m['kind'] as String?,
        vehicle: m['vehicle'] as String?,
        plate: m['plate'] as String?,
        note: m['note'] as String?,
        by: m['by'] as String?,
        auto: m['auto'] == true,
      );
}

/// کۆی کەسێک لە مانگێکدا بۆ یەک ناونیشان و نرخ (ڕیزێکی لیستی مووچە)
class ShiftTotal {
  ShiftTotal(this.workerId, this.name, this.shift, this.title, this.salary, {this.auto = false});

  final int workerId;
  final String name, shift, title;
  final num salary;
  final bool auto;
  final List<DateTime> days = [];

  int get money => shiftPay(salary, days.length);
}

class ShiftMonth {
  const ShiftMonth({this.rows = const [], this.money = 0, this.closed = false});

  final List<ShiftEntry> rows;

  /// کۆی پارەی ڕیزەکان لە لیستی مووچە
  final num money;

  /// مانگەکە داخراوە: گۆڕین نییە
  final bool closed;

  /// ڕیزەکانی لیستی مووچە: (کەس، شەفت، ناونیشان، نرخ، جێگرەوە)
  List<ShiftTotal> get totals {
    final by = <(int, String, String, num, bool), ShiftTotal>{};
    for (final r in rows) {
      by
          .putIfAbsent((r.workerId, r.shift, r.title, r.salary, r.auto),
              () => ShiftTotal(r.workerId, r.name, r.shift, r.title, r.salary, auto: r.auto))
          .days
          .add(r.date);
    }
    for (final t in by.values) {
      t.days.sort();
    }
    return by.values.toList()
      ..sort((a, b) {
        final c = a.name.compareTo(b.name);
        return c != 0 ? c : a.title.compareTo(b.title);
      });
  }

  factory ShiftMonth.fromMap(Map<String, dynamic> m) => ShiftMonth(
        closed: m['closed'] == true,
        money: (m['money'] as num?) ?? 0,
        rows: [for (final r in (m['rows'] as List? ?? const [])) ShiftEntry.fromMap(Map<String, dynamic>.from(r as Map))],
      );
}

/// کەسێک کە تۆمار دەکرێت
class ShiftItem {
  const ShiftItem({required this.workerId, required this.job, required this.title, required this.salary});

  final int workerId;
  final String job, title;
  final num salary;

  Map<String, dynamic> toJson() => {'worker_id': workerId, 'job': job, 'title': title, 'salary': salary};
}

/// ئەنجامی تۆمارکردن
class ShiftSaved {
  const ShiftSaved(this.status, {this.saved = 0, this.replaced = 0, this.month});

  /// ok | forbidden | invalid | future | closed
  final String status;
  final int saved, replaced;

  /// مانگی داخراو (YYYY-MM)
  final String? month;

  bool get ok => status == 'ok';

  /// پەیامی سۆرانی بۆ هەر دۆخێک
  String get message => switch (status) {
        'ok' => replaced > 0 ? '${saved + replaced} تۆمار پاشەکەوت کرا ($replaced گۆڕا)' : '$saved تۆمار پاشەکەوت کرا',
        'closed' => 'مانگی ${month ?? ''} داخراوە؛ سەرەتا بیکەرەوە',
        'future' => 'ڕۆژی داهاتوو تۆمار ناکرێت',
        'forbidden' => 'تەنها سەرپەرشتیار دەتوانێت',
        _ => 'زانیارییەکان تەواو نین',
      };
}

/// داواکارییەکانی داتابەیس (لە تاقیکردنەوەدا دەگۆڕدرێت)
class ShiftWorkService {
  const ShiftWorkService();

  Future<ShiftMonth> month(DateTime m) async => ShiftMonth.fromMap(Map<String, dynamic>.from(
      await _db.rpc('shift_work_list', params: {'p_month': AttendanceService.ymd(DateTime(m.year, m.month))}) as Map));

  Future<List<ShiftPerson>> people(String shift, List<DateTime> dates) async {
    final rows = await _db.rpc('shift_work_people', params: {
      'p_shift': shift,
      'p_dates': [for (final d in dates) AttendanceService.ymd(d)],
    }) as List;
    return [for (final r in rows) ShiftPerson.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  Future<List<WorkKind>> kinds() async {
    final rows = await _db.rpc('work_kinds_list') as List;
    return [for (final r in rows) WorkKind.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  Future<ShiftSaved> save({
    required List<DateTime> dates,
    required String shift,
    required List<ShiftItem> items,
    int? kindId,
    int? vehicleId,
    String note = '',
  }) async {
    final r = Map<String, dynamic>.from(await _db.rpc('shift_work_save', params: {
      'p_dates': [for (final d in dates) AttendanceService.ymd(d)],
      'p_shift': shift,
      'p_kind': kindId,
      'p_items': [for (final i in items) i.toJson()],
      'p_vehicle': vehicleId,
      'p_note': note.trim(),
    }) as Map);
    return ShiftSaved('${r['status']}',
        saved: _int(r['saved']), replaced: _int(r['replaced']), month: r['month'] as String?);
  }

  /// → ok | forbidden | closed | invalid
  Future<String> delete(List<int> ids) async {
    final r = Map<String, dynamic>.from(await _db.rpc('shift_work_delete', params: {'p_ids': ids}) as Map);
    return '${r['status']}';
  }

  /// → ok | forbidden | invalid | duplicate
  Future<String> saveKind({
    int? id,
    required String shift,
    required String name,
    required String driverTitle,
    required String workerTitle,
    num? driverSalary,
    num? workerSalary,
    bool active = true,
  }) async {
    final r = Map<String, dynamic>.from(await _db.rpc('work_kind_save', params: {
      'p_id': id,
      'p_shift': shift,
      'p_name': name,
      'p_driver_title': driverTitle,
      'p_worker_title': workerTitle,
      'p_driver_salary': driverSalary,
      'p_worker_salary': workerSalary,
      'p_active': active,
    }) as Map);
    return '${r['status']}';
  }

  Future<List<Vehicle>> vehicles() => VehicleService.vehicles(activeOnly: true);
}
