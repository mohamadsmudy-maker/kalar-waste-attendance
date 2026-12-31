// lib/services/start_for.dart
//
// 🤝 دەستپێکردنی کار بۆ کەسێکی تر: مۆبایلی نییە یان ئەمڕۆ کار ناکات. چاودێرەکەی بە مۆبایلی خۆی
// وێنەی کەسەکە دەگرێت و لەگەڵ کات و شوێن دەینێرێت
// (supabase/migrations/20270314000000_phase_two.sql: start_for).
//
// هەمان یاسای ٣٠ خولەک: دوای کاتی خۆی سێرڤەر وەری ناگرێت و کەسەکە ئامادەنەبووە.
// بێ ئینتەرنێت لە Outbox هەڵدەگیرێت. هەر دەستپێکردنێک ژمارەی خۆی هەیە، بۆیە ناردنەوە دووبارەی ناکاتەوە.
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'device_id.dart';
import 'duty_service.dart';
import 'outbox.dart';
import 'server_clock.dart';

/// کەسێک کە هێشتا دەستی بە کار نەکردووە
class StartPerson {
  const StartPerson({
    required this.workerId,
    required this.name,
    required this.shift,
    this.until,
  });

  final int workerId;
  final String name;
  final String shift;

  /// دوا کاتی دەستپێکردن (null = سنووری نییە)
  final DateTime? until;

  bool closed(DateTime now) => until != null && now.isAfter(until!);
}

class StartFor {
  StartFor._();

  static const _rpc = 'start_for', _bucket = 'selfies';

  /// بۆ تاقیکردنەوە دەگۆڕدرێن
  @visibleForTesting
  static Future<void> Function(String path, Uint8List photo)? uploader;
  @visibleForTesting
  static Future<String> Function(Map<String, dynamic> params)? poster;
  @visibleForTesting
  static bool? debugMobile;

  /// تەنها مۆبایل: کامێرا و شوێنی ڕاستەقینەی دەوێت
  static bool get mobile =>
      debugMobile ??
      (!kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS));

  /// 📴 ئەوانەی ئەمڕۆ لەم مۆبایلەوە دەستیان پێ کراوە و هێشتا نەگەیشتوونەتە سێرڤەر: (کەس، شەفت) ← کات
  static Future<Map<(int, String), DateTime>> waiting() async {
    if (Outbox.pending.value == 0) return const {};
    final today = ServerClock.now(), out = <(int, String), DateTime>{};
    for (final op in await Outbox.list()) {
      final p = op.call['params'];
      if (op.call['rpc'] != _rpc || p is! Map) continue;
      final at = DateTime.tryParse('${p['p_at']}')?.toLocal(), id = p['p_worker'];
      if (at == null || id is! int || at.year != today.year || at.month != today.month || at.day != today.day) continue;
      out[(id, '${p['p_shift']}')] = at;
    }
    return out;
  }

  /// [at] = ساتی دەستلێدان، بۆیە وێنەگرتن و ئینتەرنێتی خاو کەسەکە درەنگ ناخات
  static Future<String> send({
    required StartPerson person,
    required DateTime at,
    required bool trusted,
    Uint8List? photo,
    double? lat,
    double? lng,
    double? accuracy,
    bool mocked = false,
  }) async {
    final id = DutyService.newId();
    final path = photo == null ? null : '${person.workerId}/$id.jpg';
    final params = <String, dynamic>{
      'p_id': id,
      'p_worker': person.workerId,
      'p_shift': person.shift,
      'p_at': at.toUtc().toIso8601String(),
      'p_trusted': trusted,
      'p_lat': lat,
      'p_lng': lng,
      'p_acc': accuracy,
      'p_photo': path,
      'p_mock': mocked,
      'p_device': await DeviceId.get(),
    };
    return Outbox.run(
      online: () async {
        if (photo != null && !await _upload(path!, photo)) return 'forbidden';
        return (poster ?? _post)(params);
      },
      label: 'دەستپێکردن: ${person.name}',
      call: {'rpc': _rpc, 'params': params},
      queued: 'queued',
      photo: photo,
      photoBucket: _bucket,
      photoPath: path,
    );
  }

  static Future<String> _post(Map<String, dynamic> params) async =>
      '${await Supabase.instance.client.rpc(_rpc, params: params)}';

  /// false = ئەم ئەکاونتە ڕێگەی نییە وێنەی ئەم کەسە بنێرێت
  static Future<bool> _upload(String path, Uint8List photo) async {
    final fake = uploader;
    if (fake != null) {
      await fake(path, photo);
      return true;
    }
    try {
      await Supabase.instance.client.storage
          .from(_bucket)
          .uploadBinary(path, photo, fileOptions: const FileOptions(contentType: 'image/jpeg'));
      return true;
    } on StorageException catch (e) {
      if (e.statusCode == '409' || e.message.toLowerCase().contains('exist')) return true; // پێشتر گەیشتووە
      if (e.statusCode == '403' || e.message.contains('row-level security')) return false;
      rethrow;
    }
  }

  /// پەیامی هەر وەڵامێکی start_for؛ null = کۆدێکی ناسراو نییە
  static String? message(String code) => switch (code) {
        'ok' => 'دەستپێکردنی کار تۆمار کرا ✅',
        'queued' => 'ئینتەرنێت نییە: هەڵگیرا و خۆکار دەنێردرێت',
        'started' => 'پێشتر دەستی بە کار کردووە',
        'late' => 'کاتی دەستپێکردن تەواو بووە، بۆیە ئامادەنەبوو دەژمێردرێت',
        'hours' => 'ئێستا کاتی کاری ئەم شەفتە نییە',
        'no_hours' => 'کاتی کاری ئەم شەفتە دیاری نەکراوە؛ بە سەرپەرشتیار بڵێ',
        'phase1' => 'ئەم تیمە بە لیستی چاودێر تۆمار دەکرێت، نەک بە دوگمەی کار',
        'no_photo' => 'وێنەکە نەگیرا؛ دووبارە هەوڵ بدەرەوە',
        'other_device' => 'ئەکاونتەکەت بە مۆبایلێکی ترەوە بەستراوە؛ لەم مۆبایلەوە ناکرێت',
        'forbidden' => 'ڕێگەت نییە دەستپێکردنی ئەم کەسە تۆمار بکەیت',
        'leave' => 'ئەم کەسە ئەمڕۆ مۆڵەتی هەیە',
        'closed' => 'ئەم مانگە داخراوە؛ تەنها سەرپەرشتیار دەتوانێت بیگۆڕێت',
        'too_old' => 'زیاتر لە 7 ڕۆژ بێ ئینتەرنێت مایەوە و وەرنەگیرا؛ بە سەرپەرشتیار بڵێ',
        'invalid' => 'نەنێردرا؛ دووبارە هەوڵ بدەرەوە',
        _ => null,
      };
}
