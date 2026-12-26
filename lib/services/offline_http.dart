// lib/services/offline_http.dart
//
// 📴 هەڵگرتنی هەموو خوێندنەوەکانی سێرڤەر بۆ کاتی نەبوونی ئینتەرنێت.
//
// ئەم http.Client ـە دەدرێت بە Supabase.initialize. هەر داواکارییەکی خوێندنەوە
// (GET ی خشتەکان + فەنکشنە stable ـەکان لە read_rpcs.g.dart) کە سەرکەوتوو بێت،
// وەڵامەکەی لە مۆبایل/کۆمپیوتەرەکەدا هەڵدەگیرێت. ئەگەر دواتر ئینتەرنێت نەبوو،
// هەمان وەڵام دەدرێتەوە و لە خوارەوەی شاشە «ئینتەرنێت نییە» دەردەکەوێت.
// بەم شێوەیە هەموو پەڕەکان (سەرپەرشتیار، مەخزەن، وەرشە، ڕاپۆرت، پرۆفایل…) بێ ئینتەرنێت
// دوایین زانیاریی خۆیان پیشان دەدەن، بەبێ ئەوەی هەر پەڕەیەک جیا دەستکاری بکرێت.
//
// نووسین (insert/update/rpc ی نووسین) و چوونەژوورەوە هەرگیز هەڵناگیرێن.
// زانیارییەکان بەپێی بەکارهێنەر جیا دەکرێنەوە، و لە کاتی چوونەدەرەوە دەسڕدرێنەوە.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'offline_cache.dart';
import 'outbox.dart';
import 'read_rpcs.g.dart';

class OfflineHttpClient extends http.BaseClient {
  OfflineHttpClient([http.Client? inner, this.timeout = const Duration(seconds: 20)]) : _inner = inner ?? http.Client();

  final http.Client _inner;
  final Duration timeout;

  /// ژمارەی ئەو جارانەی وەڵام لە هەڵگیراوەوە درا (بۆ OfflineCache.fetch)
  static int cacheHits = 0;

  /// تەنها بۆ تاقیکردنەوە: شوێنی هەڵگرتن لە بیرگە
  @visibleForTesting
  static Map<String, String>? memoryStore;

  /// ئایا ئەم داواکارییە خوێندنەوەیە و دەکرێت هەڵبگیرێت؟
  static bool isReadRequest(http.BaseRequest r) {
    final path = r.url.path;
    if (!path.startsWith('/rest/v1/')) return false;
    if (r.method == 'GET') return true;
    if (r.method == 'POST' && path.startsWith('/rest/v1/rpc/')) {
      return readOnlyRpcs.contains(path.substring('/rest/v1/rpc/'.length));
    }
    return false;
  }

  /// بەکارهێنەر لە JWT ـی Authorization (تا زانیاریی کەسێک نەدرێت بە کەسێکی تر)
  static String userOf(Map<String, String> headers) {
    final auth = headers['Authorization'] ?? headers['authorization'] ?? '';
    final parts = auth.replaceFirst('Bearer ', '').split('.');
    if (parts.length != 3) return 'anon';
    try {
      final m = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map;
      return m['role'] == 'anon' ? 'anon' : '${m['sub'] ?? 'anon'}';
    } catch (_) {
      return 'anon';
    }
  }

  static String _hash(String s) {
    // FNV-1a 32 bit (بە چوار seed → ١٢٨ bit) — لە وێبیش (JavaScript) دروست کار دەکات
    final bytes = utf8.encode(s);
    String h(int seed) {
      var x = seed;
      for (final c in bytes) {
        x ^= c;
        // x * 16777619 بە ڕێگەی shift بۆ ئەوەی لە ٥٣ bit تێنەپەڕێت
        x = (x + (x << 1) + (x << 4) + (x << 7) + (x << 8) + (x << 24)) & 0xFFFFFFFF;
      }
      return x.toRadixString(16).padLeft(8, '0');
    }

    return h(0x811c9dc5) + h(0x050c5d1f) + h(0x2b6d9a7e) + h(0x7f3a91c3);
  }

  static String keyOf(http.BaseRequest r) {
    final body = r is http.Request ? r.body : '';
    final accept = r.headers['Accept'] ?? r.headers['accept'] ?? '';
    final prefer = r.headers['Prefer'] ?? r.headers['prefer'] ?? '';
    final profile = r.headers['Accept-Profile'] ?? r.headers['Content-Profile'] ?? '';
    return '${userOf(r.headers)}/${_hash('${r.method} ${r.url} $accept $prefer $profile $body')}';
  }

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    if (!isReadRequest(request)) return _inner.send(request);
    final key = keyOf(request);
    // بێ ئینتەرنێت: یەکسەر لە هەڵگیراوەوە بیدەرەوە (٠ چاوەڕوان)
    if (OfflineCache.offline.value) {
      final c = await _read(key);
      if (c != null) {
        cacheHits++;
        OfflineCache.savedAt = c.at;
        debugPrint('📴 offline (instant): ${request.url.path} from cache (${c.at})');
        return http.StreamedResponse(Stream.value(c.body), c.status,
            contentLength: c.body.length, request: request, headers: c.headers);
      }
    }
    try {
      final fast = OfflineCache.offline.value;
      final resp = await _inner.send(request).timeout(fast ? const Duration(seconds: 2) : timeout);
      final bytes = await resp.stream.toBytes();
      if (resp.statusCode >= 200 && resp.statusCode < 300) {
        OfflineCache.offline.value = false;
        if (Outbox.pending.value > 0) unawaited(Outbox.flush());
        unawaited(_write(key, resp.statusCode, resp.headers, bytes));
      }
      return http.StreamedResponse(Stream.value(bytes), resp.statusCode,
          contentLength: bytes.length,
          request: request,
          headers: resp.headers,
          reasonPhrase: resp.reasonPhrase,
          isRedirect: resp.isRedirect,
          persistentConnection: resp.persistentConnection);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final c = await _read(key);
      if (c == null) rethrow;
      cacheHits++;
      OfflineCache.savedAt = c.at;
      OfflineCache.offline.value = true;
      debugPrint('📴 offline: ${request.url.path} from cache (${c.at})');
      return http.StreamedResponse(Stream.value(c.body), c.status,
          contentLength: c.body.length, request: request, headers: c.headers);
    }
  }

  @override
  void close() => _inner.close();

  // ── هەڵگرتن ────────────────────────────────────────────────────────
  // مۆبایل/ویندۆز: فایل لە فۆڵدەری ئەپ (بۆ زانیاریی گەورە)؛ وێب: SharedPreferences (تەنها بچووک)

  static const _keep = {'content-type', 'content-range'};
  static const _maxFiles = 1200;
  static const _maxWebBytes = 500 * 1024;

  static Future<Directory?> _dir() async {
    if (kIsWeb) return null;
    try {
      final d = Directory('${(await getApplicationSupportDirectory()).path}/offline_http');
      if (!d.existsSync()) d.createSync(recursive: true);
      return d;
    } catch (_) {
      return null;
    }
  }

  static String _fileName(String key) => key.replaceAll('/', '_');

  static Future<void> _write(String key, int status, Map<String, String> headers, Uint8List body) async {
    final meta = jsonEncode({
      'status': status,
      'at': DateTime.now().toIso8601String(),
      'h': {for (final e in headers.entries) if (_keep.contains(e.key.toLowerCase())) e.key.toLowerCase(): e.value},
    });
    final record = '$meta\n${base64Encode(body)}';
    try {
      if (memoryStore != null) {
        memoryStore![key] = record;
        return;
      }
      final d = await _dir();
      if (d != null) {
        await File('${d.path}/${_fileName(key)}').writeAsString(record, flush: true);
        _prune(d);
      } else if (body.length <= _maxWebBytes) {
        final p = await SharedPreferences.getInstance();
        await p.setString('http.$key', record);
      }
    } catch (e) {
      debugPrint('⚠️ offline cache write: $e');
    }
  }

  static int _writes = 0;
  static void _prune(Directory d) {
    if (++_writes % 50 != 0) return;
    try {
      final files = d.listSync().whereType<File>().toList();
      if (files.length <= _maxFiles) return;
      files.sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
      for (final f in files.take(files.length - _maxFiles)) {
        f.deleteSync();
      }
    } catch (_) {}
  }

  static Future<({int status, DateTime? at, Map<String, String> headers, Uint8List body})?> _read(String key) async {
    try {
      String? record;
      if (memoryStore != null) {
        record = memoryStore![key];
      } else {
        final d = await _dir();
        if (d != null) {
          final f = File('${d.path}/${_fileName(key)}');
          if (f.existsSync()) record = await f.readAsString();
        } else {
          record = (await SharedPreferences.getInstance()).getString('http.$key');
        }
      }
      if (record == null) return null;
      final i = record.indexOf('\n');
      final meta = jsonDecode(record.substring(0, i)) as Map;
      return (
        status: (meta['status'] as num).toInt(),
        at: DateTime.tryParse('${meta['at']}'),
        headers: Map<String, String>.from(meta['h'] as Map),
        body: base64Decode(record.substring(i + 1)),
      );
    } catch (e) {
      debugPrint('⚠️ offline cache read: $e');
      return null;
    }
  }

  /// لە کاتی چوونەدەرەوە: هەموو زانیارییە هەڵگیراوەکان دەسڕدرێنەوە
  static Future<void> clearAll() async {
    try {
      memoryStore?.clear();
      final d = await _dir();
      if (d != null && d.existsSync()) d.deleteSync(recursive: true);
      final p = await SharedPreferences.getInstance();
      for (final k in p.getKeys().where((k) => k.startsWith('http.')).toList()) {
        await p.remove(k);
      }
    } catch (_) {}
  }
}
