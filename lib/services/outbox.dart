// lib/services/outbox.dart
//
// 📤 سندوقی ناردن: کارە مەیدانییەکان کە بێ ئینتەرنێت دەکرێن (لێبڕین/ئیزافی، داوای مۆڵەت،
// دان و هاتنی مەخزەن، چاککردنەوەی وەرشە، سکاڵا، تۆماری ئۆتۆمبێل) لێرە هەڵدەگیرێن و
// کاتێک ئینتەرنێت گەڕایەوە بە هەمان ڕیز خۆکار دەنێردرێن.
//
// هەر کارێک یەک «op» ـە: وێنەیەکی ئارەزوومەندانە (کە یەکەمجار بار دەکرێت) + یەک rpc یان insert.
// هەر کارێک کلیلی خۆی هەیە ([Once]): ئەگەر جاری یەکەم گەیشتبێت و تەنها وەڵامەکەی ون بووبێت، دووبارە تۆمار نابێتەوە.
// سێرڤەر هەموو پشکنینەکان دووبارە دەکاتەوە؛ ئەگەر ڕەتی کردەوە (بۆ نموونە «ئەوەندە لە مەخزەن نییە»)
// لە لیستی «ڕەتکراوەکان» دەردەکەوێت تا بەکارهێنەر بزانێت.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'offline_cache.dart';
import 'once.dart';

class OutboxOp {
  OutboxOp({
    required this.id,
    required this.label,
    required this.call,
    this.photoBucket,
    this.photoPath,
    this.photoFile,
    this.photoB64,
    required this.at,
    this.uid = '',
    this.key,
  });

  /// کلیلی کارەکە لای سێرڤەر ([Once])؛ کارە هەڵگیراوەکانی وەشانی کۆن نییانە
  final String? key;

  /// کێ تۆماری کرد: تەنها کاتێک هەمان کەس چووبێتە ژوورەوە دەنێردرێت
  final String uid;

  final String id;

  /// وەسفی کورت بۆ پیشاندان («لێبڕین: کاروان • 5,000»)
  final String label;

  /// {'rpc': ناو, 'params': {...}} یان {'insert': خشتە, 'row': {...}}
  final Map<String, dynamic> call;

  /// ناوی کارەکە لای سێرڤەر (فەنکشن یان خشتە)
  String get job => '${call['rpc'] ?? call['insert'] ?? ''}';

  /// وێنە: پێش ناردن لە [photoBucket]/[photoPath] بار دەکرێت
  final String? photoBucket;
  final String? photoPath;
  final String? photoFile;
  final String? photoB64;
  final DateTime at;

  Map<String, dynamic> toJson() => {
        'id': id,
        'label': label,
        'call': call,
        'bucket': photoBucket,
        'path': photoPath,
        'file': photoFile,
        'b64': photoB64,
        'at': at.toIso8601String(),
        'uid': uid,
        'key': ?key,
      };

  factory OutboxOp.fromJson(Map m) => OutboxOp(
        id: '${m['id']}',
        label: '${m['label']}',
        call: Map<String, dynamic>.from(m['call'] as Map),
        photoBucket: m['bucket'] as String?,
        photoPath: m['path'] as String?,
        photoFile: m['file'] as String?,
        photoB64: m['b64'] as String?,
        at: DateTime.tryParse('${m['at']}') ?? DateTime.now(),
        uid: '${m['uid'] ?? ''}',
        key: m['key'] as String?,
      );
}

class Outbox {
  Outbox._();

  static const _k = 'outbox.ops';
  static const _kFailed = 'outbox.failed';

  /// ژمارەی کارە چاوەڕوانەکان
  static final ValueNotifier<int> pending = ValueNotifier(0);

  /// ئەوانەی سێرڤەر ڕەتی کردنەوە: (وەسف، هۆکار)
  static final ValueNotifier<List<(String, String)>> failed = ValueNotifier(const []);

  /// تەنها بۆ تاقیکردنەوە: ناردنی ڕاستەقینە (rpc/insert) ← کۆدی ئەنجام
  @visibleForTesting
  static Future<String> Function(OutboxOp op)? debugSender;

  /// تەنها بۆ تاقیکردنەوە: هەڵگرتن لە بیرگە
  @visibleForTesting
  static Map<String, String>? memoryStore;

  /// پەیامی ڕەتکردنەوە (کۆد و ناوی کارەکە ← نووسین)؛ لە main دادەنرێت
  static String Function(String code, String job) describe = (c, _) => c;

  /// چەند چاوەڕێی وەڵام دەکات پێش ئەوەی کارەکە هەڵبگیرێت
  @visibleForTesting
  static Duration patience = const Duration(seconds: 25);

  static String _uid() {
    if (debugSender != null) return 'test';
    try {
      return Supabase.instance.client.auth.currentUser?.id ?? '';
    } catch (_) {
      return '';
    }
  }

  static Timer? _timer;
  static Future<bool>? _running;

  /// سێرڤەری سەرقاڵ: کەی یەکەم جار ئەم کارەی نەتوانی وەربگرێت. دوای [patienceWithServer] ڕەت دەکرێتەوە،
  /// تا کارێک کە هەرگیز سەرناکەوێت ئەوانی دوای خۆی بۆ هەمیشە ڕانەگرێت.
  static final _busySince = <String, DateTime>{};

  @visibleForTesting
  static Duration patienceWithServer = const Duration(minutes: 30);

  static bool _stillPatient(String id) {
    final since = _busySince.putIfAbsent(id, DateTime.now);
    return DateTime.now().difference(since) < patienceWithServer;
  }
  static Future<void> _lock = Future.value();

  static Future<T> _locked<T>(Future<T> Function() fn) {
    final r = _lock.then((_) => fn());
    _lock = r.then((_) {}, onError: (_) {});
    return r;
  }

  static Future<String?> _get(String k) async =>
      memoryStore != null ? memoryStore![k] : (await SharedPreferences.getInstance()).getString(k);

  static Future<void> _set(String k, String v) async {
    if (memoryStore != null) {
      memoryStore![k] = v;
    } else {
      await (await SharedPreferences.getInstance()).setString(k, v);
    }
  }

  static Future<List<OutboxOp>> _load() async {
    final raw = await _get(_k);
    if (raw == null) return [];
    try {
      return [for (final m in jsonDecode(raw) as List) OutboxOp.fromJson(m as Map)];
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<OutboxOp> ops) async {
    await _set(_k, jsonEncode([for (final o in ops) o.toJson()]));
    pending.value = ops.length;
  }

  /// تەنها بۆ تاقیکردنەوە: وەک کردنەوەی نوێی ئەپەکە (قوفڵی تاقیکردنەوەی پێشوو هەرگیز ناکرێتەوە)
  @visibleForTesting
  static void debugRestart() {
    _lock = Future.value();
    _running = null;
    _timer?.cancel();
    _timer = null;
    pending.value = 0;
  }

  static Future<void> init() async {
    pending.value = (await _load()).length;
    try {
      final raw = await _get(_kFailed);
      if (raw != null) {
        failed.value = [for (final m in jsonDecode(raw) as List) ('${(m as List)[0]}', '${m[1]}')];
      }
    } catch (_) {}
    if (pending.value > 0) {
      _ensureTimer();
      unawaited(flush());
    }
  }

  static void _ensureTimer() {
    _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => flush());
  }

  /// [online] ڕاستەوخۆ دەنێرێت. ئەگەر ئینتەرنێت نەبوو، کارەکە هەڵدەگیرێت و [queued] دەگەڕێتەوە.
  /// هەڵەی تر (دەسەڵات، زانیاریی هەڵە…) وەک خۆی دەمێنێت.
  ///
  /// [key]: هەمان ئەو کلیلەی [online] پێی ناردووە. وەڵامێکی درەنگ (دوای 25 چرکە) واتە کارەکە لەوانەیە
  /// هەر گەیشتبێت، بۆیە ناردنەوەکەی بە هەمان کلیلە.
  static Future<T> run<T>({
    required Future<T> Function() online,
    required String label,
    required Map<String, dynamic> call,
    required T queued,
    String? key,
    Uint8List? photo,
    String? photoBucket,
    String? photoPath,
  }) async {
    try {
      return await online().timeout(patience);
    } catch (e) {
      if (!isNetworkError(e)) rethrow;
      await add(
          label: label, call: call, key: key, photo: photo, photoBucket: photoBucket, photoPath: photoPath);
      return queued;
    }
  }

  static Future<void> add({
    required String label,
    required Map<String, dynamic> call,
    String? key,
    Uint8List? photo,
    String? photoBucket,
    String? photoPath,
  }) =>
      _locked(() async {
        final id = '${DateTime.now().microsecondsSinceEpoch}';
        String? file, b64;
        if (photo != null) {
          if (kIsWeb || memoryStore != null) {
            b64 = base64Encode(photo);
          } else {
            try {
              final d = Directory('${(await getApplicationSupportDirectory()).path}/outbox');
              if (!d.existsSync()) d.createSync(recursive: true);
              file = '${d.path}/$id.jpg';
              await File(file).writeAsBytes(photo, flush: true);
            } catch (_) {
              b64 = base64Encode(photo);
            }
          }
        }
        final ops = await _load()
          ..add(OutboxOp(
            id: id,
            label: label,
            call: call,
            photoBucket: photo == null ? null : photoBucket,
            photoPath: photo == null ? null : photoPath,
            photoFile: file,
            photoB64: b64,
            at: DateTime.now(),
            uid: _uid(),
            key: key,
          ));
        await _save(ops);
        _ensureTimer();
      });

  static Future<String> _send(OutboxOp op) async {
    if (debugSender != null) return debugSender!(op);
    if (op.photoBucket != null && op.photoPath != null) {
      Uint8List? bytes;
      if (op.photoFile != null && File(op.photoFile!).existsSync()) bytes = await File(op.photoFile!).readAsBytes();
      if (op.photoB64 != null) bytes = base64Decode(op.photoB64!);
      if (bytes != null) {
        try {
          await Supabase.instance.client.storage.from(op.photoBucket!).uploadBinary(op.photoPath!, bytes,
              fileOptions: const FileOptions(contentType: 'image/jpeg'));
        } on StorageException catch (e) {
          // جاری پێشوو بار کرا بەڵام ناردنەکە نەگەیشت ← وێنەکە هەیە، بەردەوام بە
          if (e.statusCode != '409' && !e.message.toLowerCase().contains('exists')) rethrow;
        }
      }
    }
    final c = op.call;
    final rpc = c['rpc'] != null;
    final name = '${rpc ? c['rpc'] : c['insert']}';
    final args = Map<String, dynamic>.from((rpc ? c['params'] : c['row']) as Map? ?? const {});
    Future<dynamic> plain() async => rpc
        ? Supabase.instance.client.rpc(name, params: args)
        : Supabase.instance.client.from(name).insert(args);
    final r = await (op.key == null ? plain() : Once.send(name, args, key: op.key, plain: plain));
    // ڕیزێکی خشتە (insert) هەڵەی نەدا = تۆمار کرا؛ `status` ی ڕیزەکە شتێکی ترە (چاوەڕوان، پەسەند)
    if (!rpc) return 'ok';
    if (r is Map) return '${r['status'] ?? 'ok'}';
    if (r is String) return r;
    return 'ok';
  }

  /// → false ئەگەر ئینتەرنێت هێشتا نییە. دوو بانگکردن لە هەمان کاتدا چاوەڕێی هەمان ناردن دەکەن.
  static Future<bool> flush() => _running ??= _flush().whenComplete(() => _running = null);

  static Future<bool> _flush() async {
    var online = true;
    {
      final ops = await _locked(_load);
      final done = <String>{};
      final rejected = <(String, String)>[];
      final me = _uid();
      for (final op in ops) {
        // کارێکی کەسێکی تر (پێش چوونەدەرەوە): چاوەڕێ دەکات تا ئەو بێتەوە
        if (op.uid.isNotEmpty && op.uid != me) continue;
        try {
          final r = await _send(op);
          done.add(op.id);
          if (r != 'ok') rejected.add((op.label, describe(r, op.job)));
        } catch (e) {
          if (isNetworkError(e) || (isTemporaryError(e) && _stillPatient(op.id))) {
            online = false; // بە ڕیز دەمێنێتەوە
            break;
          }
          done.add(op.id);
          rejected.add((op.label, describe('$e', op.job)));
        }
      }
      if (done.isEmpty) return online;
      await _locked(() async {
        final now = await _load();
        for (final o in now.where((o) => done.contains(o.id))) {
          if (o.photoFile != null) {
            try {
              File(o.photoFile!).deleteSync();
            } catch (_) {}
          }
        }
        _busySince.removeWhere((id, _) => done.contains(id));
        await _save([...now.where((o) => !done.contains(o.id))]);
        if (rejected.isNotEmpty) {
          failed.value = [...failed.value, ...rejected];
          await _set(_kFailed, jsonEncode([for (final f in failed.value) [f.$1, f.$2]]));
        }
        _restWhenEmpty();
      });
    }
    return online;
  }

  /// هیچ کارێک چاوەڕوان نییە: پشکنینی هەر خولەکێک دەوەستێت
  static void _restWhenEmpty() {
    if (pending.value > 0) return;
    _timer?.cancel();
    _timer = null;
  }

  /// لیستی چاوەڕوانەکان (بۆ پیشاندان)
  static Future<List<OutboxOp>> list() => _locked(_load);

  /// کارێکی چاوەڕوان پێش ناردنی لادەبرێت (بۆ نموونە جێگرەوەیەک کە بە هەڵە دانرا).
  /// false = لە سندوقەکەدا نییە: لەوانەیە هەر ئێستا نێردرابێت.
  static Future<bool> drop(bool Function(OutboxOp op) test) async {
    // ناردنێک کە دەستی پێکردووە، سەرەتا تەواو دەبێت
    await _running?.timeout(const Duration(seconds: 8), onTimeout: () => false);
    return _locked(() async {
      final ops = await _load(), gone = ops.where(test).toList();
      if (gone.isEmpty) return false;
      for (final o in gone) {
        if (o.photoFile == null) continue;
        try {
          File(o.photoFile!).deleteSync();
        } catch (_) {}
      }
      await _save([for (final o in ops) if (!gone.contains(o)) o]);
      _restWhenEmpty();
      return true;
    });
  }

  static Future<void> clearFailed() async {
    failed.value = const [];
    await _set(_kFailed, '[]');
  }
}
