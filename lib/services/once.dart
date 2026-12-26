// lib/services/once.dart
//
// 🔂 هەر کارێک تەنها یەک جار تۆمار دەکرێت.
//
// لەسەر ئینتەرنێتی لاواز کارەکە دەگاتە سێرڤەر بەڵام وەڵامەکەی ناگەڕێتەوە، و ئەپەکە دووبارە دەینێرێتەوە.
// بۆیە هەر کارێک (لێبڕین، مەخزەن، وەرشە، تۆماری ئۆتۆمبێل…) کلیلێکی هەڕەمەکیی خۆی هەیە:
// سێرڤەر (فەنکشنی once) هەر کلیلێک یەک جار جێبەجێ دەکات و جارەکانی تر هەمان وەڵام دەداتەوە.
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_cache.dart' show isNetworkError;

class Once {
  Once._();

  /// بۆ تاقیکردنەوە: لەبری Supabase
  @visibleForTesting
  static Future<dynamic> Function(String fn, Map<String, dynamic> params)? debugRpc;

  static final _rnd = Random.secure();

  /// کلیلی کارێکی نوێ (uuid v4)
  static String newKey() {
    final b = List.generate(16, (_) => _rnd.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = [for (final x in b) x.toRadixString(16).padLeft(2, '0')].join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// سێرڤەر هێشتا فەنکشنی once ی نییە: کارەکان بە ڕێگای پێشوو دەنێردرێن
  static bool _oldServer = false;

  @visibleForTesting
  static void reset() {
    _oldServer = false;
    _tries.clear();
  }

  // ── کارە ڕاستەوخۆکان (بێ سندوقی ناردن): بەکارهێنەر خۆی دووبارە دوگمەکە دادەگرێت ──
  // هەمان کار تا وەڵامی نەگات هەمان کلیلی هەیە. دوای ١٠ خولەک بە کارێکی نوێ دادەنرێت،
  // چونکە لەوانەیە بەڕاستی هەمان شت دووبارە بکرێتەوە.
  static const _sameFor = Duration(minutes: 10);
  static final _tries = <String, (String key, DateTime at)>{};

  static String _tag(String job, Map<String, dynamic> same) => '$job ${jsonEncode(same)}';

  /// کلیلی هەوڵی پێشووی هەمان کار، یان کلیلێکی نوێ
  static String keyFor(String job, Map<String, dynamic> same) {
    final now = DateTime.now();
    _tries.removeWhere((_, t) => now.difference(t.$2) > _sameFor);
    return _tries.putIfAbsent(_tag(job, same), () => (newKey(), now)).$1;
  }

  /// وەڵامەکەی گەیشت: جاری داهاتوو کارێکی نوێیە
  static void answered(String job, Map<String, dynamic> same) => _tries.remove(_tag(job, same));

  /// ناردنی کارێک. [job] ناوی فەنکشن یان خشتەکەیە و [args] پارامیتەرەکانی.
  ///
  /// [key]: کلیلی کارەکە (سندوقی ناردن). بێ ئەوە، هەوڵدانەوەی هەمان [same] (بنەڕەت: هەموو [args])
  /// هەمان کلیل بەکاردەهێنێت. [plain]: ڕێگای کۆن، بۆ سێرڤەرێک کە once ی نییە.
  static Future<dynamic> send(
    String job,
    Map<String, dynamic> args, {
    String? key,
    Map<String, dynamic>? same,
    required Future<dynamic> Function() plain,
  }) async {
    if (key != null) return _call(job, args, key, plain);
    final tag = same ?? args;
    try {
      final r = await _call(job, args, keyFor(job, tag), plain);
      answered(job, tag);
      return r;
    } catch (e) {
      // سێرڤەر وەڵامی دایەوە (ڕەتی کردەوە): هیچ تۆمار نەکراوە
      if (!isNetworkError(e)) answered(job, tag);
      rethrow;
    }
  }

  static Future<dynamic> _call(
      String job, Map<String, dynamic> args, String key, Future<dynamic> Function() plain) async {
    if (_oldServer) return plain();
    final params = {'p_key': key, 'p_job': job, 'p_args': args};
    try {
      return await (debugRpc?.call('once', params) ?? Supabase.instance.client.rpc('once', params: params));
    } on PostgrestException catch (e) {
      // PGRST202 = فەنکشنەکە لە سێرڤەردا نییە
      final missing = e.code == 'PGRST202';
      if (!missing && e.message != 'unknown_job') rethrow;
      if (missing) _oldServer = true;
      return plain();
    }
  }
}
