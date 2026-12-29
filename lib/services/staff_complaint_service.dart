// lib/services/staff_complaint_service.dart
//
// 📣 سکاڵای کارمەندان: کرێکار یان چاودێر بە نووسین، وێنە یان دەنگ سکاڵا دەنێرێت؛ تەنها سەرپەرشتیار دەیبینێت.
//   وێنە و دەنگ لە bucketی complaints لە ژێر staff/<uid>/ دادەنرێن. ناردن بە Once (هەمان سکاڵا دوو جار نا).
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'features.dart';
import 'once.dart';

SupabaseClient get _db => Supabase.instance.client;

class StaffComplaint {
  const StaffComplaint({
    required this.id,
    required this.at,
    this.body,
    this.hasPhoto = false,
    this.hasVoice = false,
    this.photo,
    this.voice,
    this.voiceSeconds,
    this.status = 'new',
    this.senderName = '',
    this.senderRole,
    this.team,
    this.phone,
    this.adminNote,
    this.seenBy,
    this.seenAt,
  });

  final int id;
  final DateTime at;
  final String? body;
  final bool hasPhoto, hasVoice;

  /// ڕێڕەوی فایلەکان (تەنها لە لیستی سەرپەرشتیاردا)
  final String? photo, voice;
  final int? voiceSeconds;

  /// new | seen | done
  final String status;
  final String senderName;
  final String? senderRole, team, phone, adminNote, seenBy;
  final DateTime? seenAt;

  bool get isNew => status == 'new';

  String get statusLabel => switch (status) {
        'new' => 'نێردرا',
        'seen' => 'سەرپەرشتیار بینی',
        _ => 'چارەسەر کرا',
      };

  String get roleLabel => switch (senderRole) {
        'supervisor' => 'چاودێر',
        'admin' => 'سەرپەرشتیار',
        _ => 'کرێکار',
      };

  static DateTime? _t(Object? v) => v == null ? null : DateTime.tryParse('$v')?.toLocal();

  factory StaffComplaint.fromMap(Map<String, dynamic> m) {
    String? s(String k) {
      final v = m[k];
      return v is String && v.trim().isNotEmpty ? v : null;
    }

    final photo = m['photo'], voice = m['voice'];
    return StaffComplaint(
      id: (m['id'] as num).toInt(),
      at: _t(m['created_at']) ?? DateTime.now(),
      body: s('body'),
      hasPhoto: photo is String || photo == true,
      hasVoice: voice is String || voice == true,
      photo: photo is String ? photo : null,
      voice: voice is String ? voice : null,
      voiceSeconds: (m['voice_seconds'] as num?)?.toInt(),
      status: s('status') ?? 'new',
      senderName: s('sender_name') ?? '',
      senderRole: s('sender_role'),
      team: s('team'),
      phone: s('phone'),
      adminNote: s('admin_note'),
      seenBy: s('seen_by'),
      seenAt: _t(m['seen_at']),
    );
  }
}

/// دەنگی تۆمارکراو
class VoiceClip {
  const VoiceClip(this.bytes, this.seconds, {this.ext = 'm4a', this.mime = 'audio/mp4'});

  final Uint8List bytes;
  final int seconds;
  final String ext, mime;
}

class StaffComplaintService {
  StaffComplaintService._();

  static const bucket = 'complaints';

  /// بۆ تاقیکردنەوە: لەبری Supabase
  static Future<List<StaffComplaint>> Function() mineLoader = _mine;
  static Future<List<StaffComplaint>> Function(String? status) listLoader = _list;
  static Future<String> Function({String? body, Uint8List? photo, VoiceClip? voice, required String key}) sender = _send;
  static Future<String> Function(int id, String status, String? note) marker = _mark;

  static List<StaffComplaint> _rows(Object? r) => [
        for (final m in (r as List? ?? const [])) StaffComplaint.fromMap(Map<String, dynamic>.from(m as Map)),
      ];

  static Future<List<StaffComplaint>> _mine() async => _rows(await _db.rpc('my_staff_complaints'));

  static Future<List<StaffComplaint>> _list(String? status) async =>
      _rows(await _db.rpc('staff_complaints_list', params: {'p_status': status}));

  static Future<List<StaffComplaint>> mine() => mineLoader();
  static Future<List<StaffComplaint>> list({String? status}) => listLoader(status);

  /// [key]: هەمان کلیل بۆ هەوڵدانەوە (Once)؛ فایلەکانیش بە هەمان ناو دادەنرێن
  static Future<String> send({String? body, Uint8List? photo, VoiceClip? voice, required String key}) =>
      sender(body: body, photo: photo, voice: voice, key: key);

  static Future<String> mark(int id, String status, {String? note}) => marker(id, status, note);

  static Future<void> _upload(String path, Uint8List bytes, String mime) async {
    try {
      await _db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime, upsert: false));
    } on StorageException catch (e) {
      // هەوڵی پێشوو گەیشتبوو و وەڵامەکەی نەگەڕایەوە: فایلەکە هەیە
      if (e.statusCode == '409' || e.message.toLowerCase().contains('exists') || e.message.contains('Duplicate')) return;
      rethrow;
    }
  }

  static Future<String> _send({String? body, Uint8List? photo, VoiceClip? voice, required String key}) async {
    final uid = _db.auth.currentUser?.id;
    if (uid == null) return 'forbidden';
    final dir = 'staff/$uid';
    final photoPath = photo == null ? null : '$dir/$key.jpg';
    final voicePath = voice == null ? null : '$dir/$key.${voice.ext}';
    if (photo != null) await _upload(photoPath!, photo, 'image/jpeg');
    if (voice != null) await _upload(voicePath!, voice.bytes, voice.mime);
    final args = {
      'p_body': (body ?? '').trim().isEmpty ? null : body!.trim(),
      'p_photo': photoPath,
      'p_voice': voicePath,
      'p_seconds': voice?.seconds,
    };
    final r = await Once.send('staff_complaint', args,
        key: key, plain: () => _db.rpc('send_staff_complaint', params: args));
    return '$r';
  }

  static Future<String> _mark(int id, String status, String? note) async =>
      '${await _db.rpc('set_staff_complaint', params: {'p_id': id, 'p_status': status, 'p_note': note})}';

  /// وێنە (تەنها سەرپەرشتیار)
  static Future<Uint8List> photoBytes(String path) => _db.storage.from(bucket).download(path);

  /// بەستەری کاتی بۆ لێدانی دەنگ (تەنها سەرپەرشتیار)
  static Future<String> voiceUrl(String path) => _db.storage.from(bucket).createSignedUrl(path, 3600);

  static String message(String r) => switch (r) {
        'ok' => 'سکاڵاکەت نێردرا بۆ سەرپەرشتیار',
        'empty' => 'شتێک بنووسە، یان وێنە یان دەنگ زیاد بکە',
        'limit' => 'لە ٢٤ کاتژمێردا زیاتر لە ${FeatureService.current.value.complaintsPerDay} سکاڵا نانێردرێت',
        'off' => 'سەرپەرشتیار ناردنی سکاڵای ڕاگرتووە',
        'part_off' => 'سەرپەرشتیار ناردنی وێنە یان دەنگی ڕاگرتووە؛ تەنها بە نووسین بینێرە',
        'invalid' => 'سکاڵاکە دروست نییە، دووبارە هەوڵ بدە',
        'forbidden' => 'ڕێگەت پێ نەدراوە',
        _ => 'نەنێردرا، دووبارە هەوڵ بدە',
      };

  @visibleForTesting
  static void resetLoaders() {
    mineLoader = _mine;
    listLoader = _list;
    sender = _send;
    marker = _mark;
  }
}
