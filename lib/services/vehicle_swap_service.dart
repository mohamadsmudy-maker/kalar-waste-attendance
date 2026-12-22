// lib/services/vehicle_swap_service.dart
//
// 🔄 گۆڕینی ئۆتۆمبێل: شۆفێر دەڵێت «ئۆتۆمبێلەکەم لەکار کەوتووە، ئۆتۆمبێلی فڵان بەکاردێنم»،
// چاودێری تیمەکەی (یان سەرپەرشتیار) پەسەندی دەکات. کیلۆمەتری ئەو ڕۆژە دەچێتە سەر ئەو ئۆتۆمبێلەی بەکاری هێناوە.
import 'package:supabase_flutter/supabase_flutter.dart';

const swapReasons = {
  'broken': 'خراپ بووە',
  'workshop': 'لە وەرشەیە',
  'other': 'هۆکاری تر',
};

const swapStatuses = {
  'pending': 'چاوەڕێی پەسەندکردن',
  'approved': 'پەسەند کرا',
  'rejected': 'ڕەت کرایەوە',
  'cancelled': 'هەڵوەشێنرایەوە',
};

String swapVehicleCode(int id) => 'KV-${id.toString().padLeft(4, '0')}';

/// «14:30» ← «14:30:00»
String? swapTimeLabel(String? t) => t == null || t.length < 5 ? null : t.substring(0, 5);

class VehicleSwap {
  const VehicleSwap({
    required this.id,
    required this.workDate,
    required this.driverId,
    required this.driver,
    this.fromVehicle,
    this.fromName,
    required this.toVehicle,
    required this.toName,
    this.toDriver,
    this.reason = 'broken',
    this.startAt,
    this.note,
    this.status = 'pending',
    this.decidedBy,
    this.decidedAt,
    this.decideNote,
    this.createdAt,
    this.canDecide = false,
    this.mine = false,
  });

  final int id;
  final DateTime workDate;
  final int driverId;
  final String driver;
  final int? fromVehicle;
  final String? fromName;
  final int toVehicle;
  final String toName;
  final String? toDriver;
  final String reason;

  /// «14:30» یان null (کاتی ئاسایی)
  final String? startAt;
  final String? note;
  final String status;
  final String? decidedBy;
  final DateTime? decidedAt;
  final String? decideNote;
  final DateTime? createdAt;
  final bool canDecide;
  final bool mine;

  bool get pending => status == 'pending';
  bool get approved => status == 'approved';
  bool get rejected => status == 'rejected';
  bool get active => pending || approved;
  String get reasonLabel => swapReasons[reason] ?? reason;
  String get statusLabel => swapStatuses[status] ?? status;

  factory VehicleSwap.fromJson(Map<String, dynamic> j) => VehicleSwap(
        id: (j['id'] as num).toInt(),
        workDate: DateTime.parse('${j['work_date']}'),
        driverId: (j['driver_id'] as num).toInt(),
        driver: '${j['driver'] ?? ''}',
        fromVehicle: (j['from_vehicle'] as num?)?.toInt(),
        fromName: (j['from_name'] as String?)?.trim().isEmpty ?? true ? null : (j['from_name'] as String).trim(),
        toVehicle: (j['to_vehicle'] as num).toInt(),
        toName: '${j['to_name'] ?? ''}'.trim(),
        toDriver: j['to_driver'] as String?,
        reason: '${j['reason'] ?? 'broken'}',
        startAt: swapTimeLabel(j['start_at'] as String?),
        note: j['note'] as String?,
        status: '${j['status'] ?? 'pending'}',
        decidedBy: j['decided_by'] as String?,
        decidedAt: j['decided_at'] == null ? null : DateTime.tryParse('${j['decided_at']}')?.toLocal(),
        decideNote: j['decide_note'] as String?,
        createdAt: j['created_at'] == null ? null : DateTime.tryParse('${j['created_at']}')?.toLocal(),
        canDecide: j['can_decide'] == true,
        mine: j['mine'] == true,
      );
}

class SwapVehicleOption {
  const SwapVehicleOption({required this.id, required this.name, this.plate, this.kind, this.driverId, this.driver, this.usedToday = 0});

  final int id;
  final String name;
  final String? plate;
  final String? kind;
  final int? driverId;
  final String? driver;
  final int usedToday;

  String get code => swapVehicleCode(id);
  String get label => plate == null || plate!.trim().isEmpty ? name : '$name (${plate!.trim()})';

  bool matches(String q) {
    final s = q.trim().toLowerCase();
    if (s.isEmpty) return true;
    return name.toLowerCase().contains(s) ||
        (plate ?? '').toLowerCase().contains(s) ||
        code.toLowerCase().contains(s) ||
        '$id' == s ||
        (driver ?? '').toLowerCase().contains(s);
  }

  factory SwapVehicleOption.fromJson(Map<String, dynamic> j) => SwapVehicleOption(
        id: (j['id'] as num).toInt(),
        name: '${j['name'] ?? ''}',
        plate: j['plate'] as String?,
        kind: j['kind'] as String?,
        driverId: (j['driver_id'] as num?)?.toInt(),
        driver: j['driver'] as String?,
        usedToday: (j['used_today'] as num?)?.toInt() ?? 0,
      );
}

class VehicleSwapService {
  VehicleSwapService._();

  static SupabaseClient get _db => Supabase.instance.client;

  static String _ymd(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  static String? _time(String? hhmm) => hhmm == null ? null : '$hhmm:00';

  /// [date] = کۆتا ڕۆژ (بنەڕەت: ئەمڕۆ)، [days] = چەند ڕۆژ بۆ دواوە
  static Future<List<VehicleSwap>> list({DateTime? date, int days = 1}) async {
    final rows = await _db.rpc('swaps_list', params: {'p_date': date == null ? null : _ymd(date), 'p_days': days}) as List;
    return [for (final r in rows) VehicleSwap.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  static Future<List<SwapVehicleOption>> options() async {
    final rows = await _db.rpc('swap_vehicle_options') as List;
    return [for (final r in rows) SwapVehicleOption.fromJson(Map<String, dynamic>.from(r as Map))];
  }

  static Future<void> request({required int toVehicle, String? startAt, String reason = 'broken', String? note}) =>
      _db.rpc('swap_request', params: {'p_to': toVehicle, 'p_start': _time(startAt), 'p_reason': reason, 'p_note': note});

  static Future<void> record(
          {required int driverId, required int toVehicle, String? startAt, String reason = 'broken', String? note}) =>
      _db.rpc('swap_record', params: {
        'p_driver': driverId,
        'p_to': toVehicle,
        'p_start': _time(startAt),
        'p_reason': reason,
        'p_note': note,
      });

  static Future<String> decide(int id, bool ok, {String? note}) async =>
      '${await _db.rpc('swap_decide', params: {'p_id': id, 'p_ok': ok, 'p_note': note})}';

  static Future<String> cancel(int id) async => '${await _db.rpc('swap_cancel', params: {'p_id': id})}';
}
