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
//
// کلیلی چوونەژوورەوە هەر کاتژمێرێک بەسەردەچێت. بێ ئینتەرنێت، پاکێجی Supabase پێش هەر داواکارییەک
// ~١٢ چرکە هەوڵی نوێکردنەوەی دەدات و پاشان هەڵە دەدات، تەنانەت بۆ ئەوەی هەڵگیراویشە.
// بۆیە لەو کاتەدا هەمان دانیشتن دەدرێتەوە (_refresh) و کلیلە کۆنەکە تەنها بۆ خوێندنەوەی
// هەڵگیراو بەکاردێت؛ هەرگیز نانێردرێت بۆ سێرڤەر.
// زانیارییەکان بەپێی بەکارهێنەر جیا دەکرێنەوە، و لە کاتی چوونەدەرەوە دەسڕدرێنەوە.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show Supabase;

import 'connectivity.dart';
import 'offline_cache.dart';
import 'outbox.dart';
import 'read_rpcs.g.dart';

class OfflineHttpClient extends http.BaseClient {
  OfflineHttpClient([http.Client? inner, this.timeout = const Duration(seconds: 20), this.session = _currentSession])
      : _inner = inner ?? net();

  final http.Client _inner;
  final Duration timeout;

  /// دانیشتنی ئێستا (JSON)، ئەگەر کلیلی نوێکردنەوەکەی هەمان ئەوە بێت
  final Map<String, dynamic>? Function(String refreshToken) session;

  static Map<String, dynamic>? _currentSession(String refreshToken) {
    try {
      final s = Supabase.instance.client.auth.currentSession;
      return s != null && s.refreshToken == refreshToken ? s.toJson() : null;
    } catch (_) {
      return null; // هێشتا initialize تەواو نەبووە
    }
  }

  /// پەیوەندی دەبێت لە ٨ چرکەدا دروست بێت. ئەگەر نا، هێشتا هیچ نەنێردراوە؛ بۆیە کارەکە
  /// زوو و بێ مەترسیی دووبارەبوونەوە دەچێتە سندوقی ناردن.
  static http.Client net() =>
      kIsWeb ? http.Client() : IOClient(HttpClient()..connectionTimeout = OfflineCache.patience);

  /// بۆ AppConnectivity: سێرڤەر وەڵام دەداتەوە؟ (features گشتییە و پێش چوونەژوورەوەش کار دەکات)
  static Future<bool> ask(http.Client net, String url, String key) async {
    final r = await net.post(Uri.parse('$url/rest/v1/rpc/features'),
        headers: {'apikey': key, 'Content-Type': 'application/json'}, body: '{}');
    if (_down(r.statusCode)) return false;
    _answered(); // تەنانەت ئەگەر وەڵامەکە دوای کۆتایی چاوەڕوانی گەیشت
    return true;
  }

  /// دەروازەکە وەڵام دەداتەوە بەڵام سێرڤەرەکە لە پشتیەوە ناگات
  static bool _down(int status) => (status >= 502 && status <= 504) || (status >= 520 && status <= 530);

  /// کەی دواجار سێرڤەر وەڵامی دایەوە
  static DateTime? answeredAt;

  static void _answered() {
    answeredAt = DateTime.now();
    OfflineCache.offline.value = false;
  }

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
    if (request is http.Request && _isRefresh(request)) return _refresh(request);
    if (!isReadRequest(request)) {
      _refuseStale(request);
      return _write(request);
    }
    final key = keyOf(request);
    final at = _arrived.remove(key);
    final fresh = at != null && DateTime.now().difference(at) < const Duration(seconds: 90);
    if (fresh || OfflineCache.offline.value) {
      final c = await _savedCopy(key, request);
      if (c != null) {
        if (!fresh) AppConnectivity.nudge();
        return c;
      }
    }
    _refuseStale(request);
    await _ensureReachable(request);
    var waiting = true;
    final live = _read(request, key, late: () => !waiting);
    try {
      return await OfflineCache.untilOffline(live, OfflineCache.patience);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      final c = await _savedCopy(key, request);
      if (c != null) {
        OfflineCache.offline.value = true;
        return c;
      }
      // هیچ هەڵنەگیراوە: جگە لە چاوەڕێکردنی سێرڤەر ڕێگەیەکی تر نییە
      if (e is TimeoutException && !OfflineCache.offline.value) {
        try {
          return await live.timeout(timeout - OfflineCache.patience);
        } catch (_) {}
      }
      OfflineCache.offline.value = true;
      rethrow;
    } finally {
      waiting = false;
    }
  }

  /// ئینتەرنێتی هێواش: ئەو وەڵامانەی دوای پیشاندانی وەشانی هەڵگیراو گەیشتن. پەڕەکە کە خۆی
  /// نوێ دەبێتەوە (RefreshBus.internetBack) ئەمە وەردەگرێت، نەک هەمان شت دووبارە دابەزێنێت.
  final _arrived = <String, DateTime>{};

  /// [late]: داواکارەکە وازی لە چاوەڕوانی هێناوە
  Future<http.StreamedResponse> _read(http.BaseRequest request, String key, {required bool Function() late}) async {
    final resp = await _inner.send(request);
    final bytes = await resp.stream.toBytes();
    if (_down(resp.statusCode)) throw http.ClientException('server ${resp.statusCode}', request.url);
    if (resp.statusCode >= 200 && resp.statusCode < 300) {
      final saved = _store(key, resp.statusCode, resp.headers, bytes);
      if (late()) {
        await saved;
        _arrived[key] = DateTime.now();
      } else {
        unawaited(saved);
      }
      if (Outbox.pending.value > 0) unawaited(Outbox.flush());
    }
    _answered();
    return http.StreamedResponse(Stream.value(bytes), resp.statusCode,
        contentLength: bytes.length,
        request: request,
        headers: resp.headers,
        reasonPhrase: resp.reasonPhrase,
        isRedirect: resp.isRedirect,
        persistentConnection: resp.persistentConnection);
  }

  /// سەلماوە سێرڤەر ناگات (بۆ نموونە داتای مۆبایل تەواو بووە): پێش ناردن خێرا بپشکنە، نەک
  /// ٨ چرکە چاوەڕێی پەیوەندی بکە. هیچ نەنێردراوە، بۆیە کارەکە بێ مەترسی دەچێتە سندوقی ناردن.
  static Future<void> _ensureReachable(http.BaseRequest r) async {
    if (!OfflineCache.offline.value || !AppConnectivity.down) return;
    if (await AppConnectivity.check().timeout(const Duration(seconds: 2), onTimeout: () => false)) return;
    throw http.ClientException('offline', r.url);
  }

  /// ڕیزەکانی ناردن یەک لە دوای یەکن: داواکارییەک کە لەسەر تۆڕێکی مردوو هەڵواسرابێت، نابێت
  /// ئەوانی تر بۆ هەمیشە ڕابگرێت. (بارکردنی وێنە لەسەر ئینتەرنێتی هێواش درێژترە)
  static Duration _limitOf(http.BaseRequest r) =>
      r.url.path.startsWith('/storage/') ? const Duration(minutes: 3) : const Duration(minutes: 1);

  Future<http.StreamedResponse> _write(http.BaseRequest request) async {
    await _ensureReachable(request);
    try {
      final resp = await _inner.send(request).timeout(_limitOf(request));
      if (request.url.path.startsWith('/rest/v1/') && _down(resp.statusCode)) {
        throw http.ClientException('server ${resp.statusCode}', request.url);
      }
      _answered();
      return resp;
    } catch (e) {
      if (isNetworkError(e)) OfflineCache.offline.value = true;
      rethrow;
    }
  }

  Future<http.StreamedResponse?> _savedCopy(String key, http.BaseRequest request) async {
    final c = await _load(key);
    if (c == null) return null;
    cacheHits++;
    OfflineCache.savedAt = c.at;
    return http.StreamedResponse(Stream.value(c.body), c.status,
        contentLength: c.body.length, request: request, headers: c.headers);
  }

  // ── نوێکردنەوەی کلیلی چوونەژوورەوە ─────────────────────────────────

  /// کلیلە بەسەرچووەکە کە بێ ئینتەرنێت هێشتا بەکاردێت
  static String? _stale;

  /// ئینتەرنێتی هێواش: وەڵامێک کە دوای کۆتایی چاوەڕوانی گەیشت، بۆ داواکاریی داهاتوو دەمێنێتەوە.
  /// (کلیلی نوێکردنەوە، وەڵام، کات)
  (String, http.Response, DateTime)? _late;

  static bool _isRefresh(http.Request r) =>
      r.url.path == '/auth/v1/token' && r.url.queryParameters['grant_type'] == 'refresh_token';

  /// وەک ئەوەی پاکێجەکە خۆی دەیکرد: بە کلیلی بەسەرچوو هیچ نانێردرێت. ئەگەر بینێردرایە،
  /// سێرڤەر ڕەتی دەکردەوە و کارێکی هەڵگیراو بە «ڕەتکراوە» دەژمێردرا.
  static void _refuseStale(http.BaseRequest r) {
    if (!OfflineCache.offline.value || r.headers['Authorization'] != 'Bearer $_stale') return;
    AppConnectivity.nudge();
    throw http.ClientException('offline: session not refreshed', r.url);
  }

  Future<http.StreamedResponse> _refresh(http.Request request) async {
    final token = '${(jsonDecode(request.body) as Map)['refresh_token']}';
    final old = session(token);
    http.StreamedResponse answer(List<int> body, int status, Map<String, String> headers) =>
        http.StreamedResponse(Stream.value(body), status, contentLength: body.length, request: request, headers: headers);
    http.StreamedResponse keep(Map<String, dynamic> s) {
      _stale = '${s['access_token']}';
      return answer(utf8.encode(jsonEncode(s)), 200, const {'content-type': 'application/json; charset=utf-8'});
    }

    if (old != null && OfflineCache.offline.value) return keep(old);
    if (_late case (final t, final r, final at) when t == token && DateTime.now().difference(at).inMinutes < 30) {
      _late = null;
      return answer(r.bodyBytes, r.statusCode, r.headers);
    }
    // هەر جارێک داواکارییەکی نوێ: ئەوەی پێشوو لەوانەیە لەسەر تۆڕێکی مردوو هەڵواسرابێت.
    // سێرڤەر ڕێگە دەدات هەمان کلیل دووبارە بەکاربێت ئەگەر وەڵامی یەکەم نەگەیشتبێت.
    var waiting = true;
    final live = _inner.send(request).then(http.Response.fromStream);
    live.then((r) {
      if (!waiting && r.statusCode == 200) _late = (token, r, DateTime.now());
    }).ignore();
    try {
      final r = await OfflineCache.untilOffline(live, OfflineCache.patience);
      if (_down(r.statusCode)) throw http.ClientException('server ${r.statusCode}', request.url);
      _answered();
      return answer(r.bodyBytes, r.statusCode, r.headers);
    } catch (e) {
      if (old == null || !isNetworkError(e)) rethrow;
      OfflineCache.offline.value = true;
      return keep(old);
    } finally {
      waiting = false;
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

  static Future<void> _store(String key, int status, Map<String, String> headers, Uint8List body) async {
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
        // بە یەک هەنگاو: ئەگەر ئەپەکە لە ناوەڕاستدا کوژایەوە، وەشانی پێشوو ساغ دەمێنێت
        final f = File('${d.path}/${_fileName(key)}');
        final tmp = File('${f.path}.${_writes++}.tmp');
        await tmp.writeAsString(record, flush: true);
        await tmp.rename(f.path);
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
    if (_writes % 50 != 0) return;
    try {
      final files = d.listSync().whereType<File>().toList();
      if (files.length <= _maxFiles) return;
      files.sort((a, b) => a.statSync().modified.compareTo(b.statSync().modified));
      for (final f in files.take(files.length - _maxFiles)) {
        f.deleteSync();
      }
    } catch (_) {}
  }

  static Future<({int status, DateTime? at, Map<String, String> headers, Uint8List body})?> _load(String key) async {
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
