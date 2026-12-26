// lib/services/repair_request_service.dart
//
// 🔧 داواکاری چاککردنەوە: شۆفێر دەینێرێت ← وەرشە دەیبینێت ← قبوڵ / ڕەتکردنەوە (بە هۆ) ← چاککردنەوە.
// هەموو هەنگاوێک لە مێژوودا دەمێنێتەوە. (RPCی repair_requests / repair_mark_seen / repair_decide)
import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'once.dart';

SupabaseClient get _db => Supabase.instance.client;

num _n(Object? v) => v is num ? v : num.tryParse('${v ?? ''}') ?? 0;
String _s(Object? v) => v == null ? '' : '$v';
DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

/// هۆکانی ڕەتکردنەوە: کۆد ← ناو
const repairRejectReasons = <String, String>{
  'outside': 'پێویستە ببرێتە دەرەوە',
  'no_parts': 'ئەشیا دەست ناکەوێت',
  'other': 'هۆی تر',
};

class RepairEvent {
  const RepairEvent({required this.at, required this.kind, this.by = '', this.note = ''});

  final DateTime at;
  final String kind; // created · seen · accepted · rejected · done · reopened
  final String by, note;

  factory RepairEvent.fromMap(Map m) =>
      RepairEvent(at: _t(m['at']) ?? DateTime.now(), kind: _s(m['kind']), by: _s(m['by']), note: _s(m['note']));
}

class RepairRequest {
  const RepairRequest({
    required this.id,
    required this.vehicleId,
    required this.vehicle,
    required this.date,
    required this.status,
    required this.reqState,
    required this.description,
    required this.createdAt,
    this.plate = '',
    this.driver = '',
    this.urgent = false,
    this.work = '',
    this.cost,
    this.by = '',
    this.seenAt,
    this.seenBy = '',
    this.decidedAt,
    this.decidedBy = '',
    this.rejectReason,
    this.rejectNote = '',
    this.doneAt,
    this.doneBy = '',
    this.events = const [],
    this.photo,
  });

  final int id, vehicleId;
  final String vehicle, plate, driver, description, work, by, seenBy, decidedBy, rejectNote, doneBy;
  final String status; // open · done · rejected
  final String reqState; // new · seen · accepted · rejected
  final bool urgent;
  final DateTime date;
  final DateTime createdAt;
  final DateTime? seenAt, decidedAt, doneAt;
  final num? cost;
  final String? rejectReason;
  final List<RepairEvent> events;

  /// وێنەی کێشە کە شۆفێر ناردوویەتی (ڕێڕەو لە storage)
  final String? photo;

  bool get done => status == 'done';
  bool get rejected => status == 'rejected';
  bool get isNew => reqState == 'new';
  bool get isSeen => reqState == 'seen';

  /// چاوەڕێی بڕیاری وەرشەیە؟ (نوێ یان بینراو)
  bool get pending => !done && !rejected && (isNew || isSeen);

  String get rejectText {
    final r = repairRejectReasons[rejectReason] ?? '';
    return rejectNote.isEmpty ? r : (r.isEmpty ? rejectNote : '$r — $rejectNote');
  }

  /// دۆخی نیشاندان: (ناو، کۆد) — کۆد = new/seen/accepted/rejected/done
  (String, String) get stage {
    if (done) return ('چاککرایەوە', 'done');
    if (rejected) return ('ڕەتکرایەوە', 'rejected');
    if (isNew) return ('نێردرا — چاوەڕێی وەرشە', 'new');
    if (isSeen) return ('وەرشە بینی', 'seen');
    return ('قبوڵکرا — لە چاککردنەوەدایە', 'accepted');
  }

  factory RepairRequest.fromMap(Map m) => RepairRequest(
    id: _n(m['id']).toInt(),
    vehicleId: _n(m['vehicle_id']).toInt(),
    vehicle: _s(m['vehicle']),
    plate: _s(m['plate']),
    driver: _s(m['driver']),
    date: DateTime.tryParse('${m['work_date']}') ?? DateTime.now(),
    status: _s(m['status']).isEmpty ? 'open' : _s(m['status']),
    reqState: _s(m['req_state']).isEmpty ? 'accepted' : _s(m['req_state']),
    urgent: m['urgent'] == true,
    description: _s(m['description']),
    work: _s(m['work']),
    cost: m['cost'] == null ? null : _n(m['cost']),
    by: _s(m['created_by_name']),
    createdAt: _t(m['created_at']) ?? DateTime.now(),
    seenAt: _t(m['seen_at']),
    seenBy: _s(m['seen_by']),
    decidedAt: _t(m['decided_at']),
    decidedBy: _s(m['decided_by']),
    rejectReason: m['reject_reason'] == null ? null : _s(m['reject_reason']),
    rejectNote: _s(m['reject_note']),
    doneAt: _t(m['done_at']),
    doneBy: _s(m['done_by_name']),
    events: [
      for (final e in (m['events'] is List ? m['events'] as List : const [])) RepairEvent.fromMap(e as Map),
    ],
    photo: _s(m['problem_photo']).isEmpty ? null : _s(m['problem_photo']),
  );
}

class RepairRequestService {
  /// بۆ تێستەکان: لیستەکە بێ Supabase
  static Future<List<RepairRequest>> Function({int? vehicle}) loader = _load;

  static Future<List<RepairRequest>> _load({int? vehicle}) async {
    final r = await _db.rpc('repair_requests', params: {'p_vehicle': vehicle, 'p_limit': 300}) as List;
    return [for (final m in r) RepairRequest.fromMap(m as Map)];
  }

  static Future<List<RepairRequest>> list({int? vehicle}) => loader(vehicle: vehicle);

  /// شۆفێر: داواکاری بنێرە بۆ وەرشە
  static Future<void> send({
    required int vehicleId,
    required String description,
    bool urgent = false,
    Uint8List? photo,
  }) async {
    final path = photo == null ? null : await uploadPhoto(photo);
    final ask = {'vehicle_id': vehicleId, 'description': description.trim(), 'urgent': urgent};
    final row = {...ask, 'problem_photo': ?path};
    // هەوڵدانەوە بە هەمان دەق هەمان داواکارییە، با ناوی وێنەکە هەر جارێک نوێ بێت
    await Once.send('vehicle_repairs', row, same: ask, plain: () => _db.from('vehicle_repairs').insert(row));
  }

  /// وێنەی کێشە ← `user-id/کات.jpg` (هەر کەس تەنها لە فۆڵدەری خۆی دەنووسێت)
  static Future<String> uploadPhoto(Uint8List bytes) async {
    final uid = _db.auth.currentUser?.id ?? 'anon';
    final path = '$uid/${DateTime.now().millisecondsSinceEpoch}_${bytes.length}.jpg';
    await _db.storage
        .from('repair-req')
        .uploadBinary(path, bytes, fileOptions: const FileOptions(contentType: 'image/jpeg'));
    return path;
  }

  static Future<String?> photoUrl(String path) async {
    try {
      return await _db.storage.from('repair-req').createSignedUrl(path, 3600);
    } catch (_) {
      return null;
    }
  }

  /// وەرشە: بینیم (تەنها یەکەم جار دەنووسرێت)
  static Future<void> markSeen(int id) => _db.rpc('repair_mark_seen', params: {'p_id': id});

  static Future<void> accept(int id) => _db.rpc('repair_decide', params: {'p_id': id, 'p_decision': 'accept'});

  static Future<void> reject(int id, {required String reason, String? note}) =>
      _db.rpc('repair_decide', params: {'p_id': id, 'p_decision': 'reject', 'p_reason': reason, 'p_note': note});
}
