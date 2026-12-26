// lib/services/backup_service.dart
//
// 💾 یەدەگ:
//   • [Backup] هەموو داتاکان دەکاتە فایلێکی zip (هەر خشتەیەک فایلێکی JSON).
//     سێرڤەر خۆی لیستی خشتەکان دەدات (backup_index)، بۆیە خشتەی نوێ لەبیر ناکرێت.
//   • [AutoBackup] کۆمپیوتەری سەرپەرشتیار: ڕۆژی جارێک خۆکار لە Documents\Kalar-Backup،
//     لەگەڵ وێنە و بەڵگەنامەکان (تەنها ئەوانەی نوێن).
//
// گەڕاندنەوە: tool/restore_backup.py
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'file_export.dart' show isDesktop;

/// فایلێک لە سێرڤەر (وێنەی بەڵگەنامە، وەسڵ…)
typedef CloudFile = ({String bucket, String name, int size});

/// یەدەگێکی ئامادە. [missing] = ئەو خشتانەی نەهێنران؛ بەتاڵ نەبێت، یەدەگەکە تەواو نییە
class BackupFile {
  const BackupFile(this.bytes, this.counts, this.missing, this.files);
  final Uint8List bytes;
  final Map<String, int> counts;
  final List<String> missing;
  final List<CloudFile> files;

  bool get complete => missing.isEmpty;
  int get rows => counts.values.fold(0, (a, n) => a + n);
}

class Backup {
  Backup._();

  static SupabaseClient get _db => Supabase.instance.client;
  static const _page = 2000;

  // ── بۆ تاقیکردنەوە دەگۆڕدرێن ──
  static Future<Map<String, dynamic>> Function() index =
      () async => Map<String, dynamic>.from(await _db.rpc('backup_index') as Map);
  static Future<List<dynamic>> Function(String table, int from, int limit) rows = (table, from, limit) async =>
      await _db.rpc('backup_rows', params: {'p_table': table, 'p_from': from, 'p_limit': limit}) as List;
  static Future<Uint8List> Function(CloudFile f) download = (f) => _db.storage.from(f.bucket).download(f.name);
  static Future<void> Function(int rows, String where) saved =
      (rows, where) => _db.rpc('backup_saved', params: {'p_rows': rows, 'p_where': where});

  /// سێرڤەرێک کە هێشتا backup_index ی نییە: ئەو خشتانەی سەرپەرشتیار ڕاستەوخۆ دەیانخوێنێتەوە.
  /// مانگە داخراوەکان لێرەوە ناخوێنرێنەوە، بۆیە ئەم یەدەگە بە «تەواو نییە» دادەنرێت.
  static const _oldTables = [
    'teams', 'shifts', 'team_shift_hours', 'profiles', 'supervisor_teams', 'workers', 'worker_shifts', //
    'worker_private', 'worker_documents', 'worker_requests', 'worker_equipment', 'submissions', 'attendance',
    'attendance_corrections', 'attendance_points', 'adjustments', 'fine_reasons', 'leaves', 'assignments', 'holidays',
    'exchange_rates', 'salary_payouts', 'shift_work', 'work_kinds', 'duty_sessions', 'presence_checks', 'face_flags',
    'vehicles', 'vehicle_documents', 'vehicle_logs', 'vehicle_repairs', 'vehicle_repair_parts', 'vehicle_repair_events',
    'vehicle_swaps', 'vehicle_zones', 'store_items', 'store_moves', 'store_lots', 'store_lot_returns', 'street_rules',
    'street_marks', 'coverage_daily', 'complaints', 'audit_log',
  ];

  /// → هەموو داتاکان لە یەک zip ـدا. [onProgress] (خشتە، ژمارەی ڕیز)
  static Future<BackupFile> build({void Function(String, int)? onProgress}) async {
    final missing = <String>[];
    List<String> tables;
    var read = rows;
    var files = const <CloudFile>[];
    try {
      final ix = await index();
      tables = [for (final k in (ix['tables'] as Map).keys) '$k'];
      files = [
        for (final f in ix['files'] as List? ?? const [])
          (bucket: '${(f as Map)['bucket']}', name: '${f['name']}', size: (f['size'] as num?)?.toInt() ?? 0),
      ];
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      tables = _oldTables;
      missing.add('closed_months');
      read = (table, from, limit) async => await _db.from(table).select().range(from, from + limit - 1) as List;
    }

    final archive = Archive();
    void add(String name, Object json, {bool pretty = false}) {
      final b = utf8.encode(pretty ? const JsonEncoder.withIndent('  ').convert(json) : jsonEncode(json));
      archive.addFile(ArchiveFile(name, b.length, b));
    }

    final counts = <String, int>{};
    for (final t in tables) {
      try {
        final all = <dynamic>[];
        while (true) {
          final part = await read(t, all.length, _page);
          all.addAll(part);
          if (part.length < _page) break;
        }
        add('$t.json', all);
        counts[t] = all.length;
        onProgress?.call(t, all.length);
      } on PostgrestException catch (e) {
        // خشتەیەک ڕێگەی نەدا: یەدەگەکە بەردەوام دەبێت، بەڵام بە «تەواو نییە» نیشان دەدرێت
        debugPrint('⚠️ backup $t: $e');
        missing.add(t);
      }
    }
    add('_info.json', {
      'created_at': DateTime.now().toIso8601String(),
      'tables': counts,
      'missing': missing,
      'files': files.length,
      'note': 'Kalar waste attendance — one JSON file per table. Restore: tool/restore_backup.py',
    }, pretty: true);
    return BackupFile(Uint8List.fromList(ZipEncoder().encode(archive)), counts, missing, files);
  }
}

/// دۆخی یەدەگی خۆکار لەسەر ئەم کۆمپیوتەرە
class AutoBackupState {
  const AutoBackupState({this.on = true, this.running = false, this.at, this.error, this.folder});

  /// لەسەر ئەم کۆمپیوتەرە چالاکە؟
  final bool on;
  final bool running;

  /// دوایین یەدەگی سەرکەوتوو لەسەر ئەم کۆمپیوتەرە
  final DateTime? at;
  final String? error;
  final String? folder;
}

/// کۆمپیوتەری سەرپەرشتیار: ڕۆژی جارێک، بێ ئەوەی کەس دوگمەیەک دابگرێت
class AutoBackup {
  AutoBackup._();

  static const folderName = 'Kalar-Backup';
  static const _kLast = 'backup.last', _kOn = 'backup.auto';

  /// هەموو ڕۆژەکانی مانگێک دەمێننەوە؛ لە کۆنتر: یەکەمی هەر مانگێک بۆ هەمیشە
  static const keepDays = 30;

  static final state = ValueNotifier(const AutoBackupState());

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Directory? debugFolder;
  @visibleForTesting
  static DateTime Function() clock = DateTime.now;

  static bool get available => debugFolder != null || isDesktop;

  static Timer? _timer;
  static Future<bool>? _running;

  /// لە کردنەوەی پانێڵی سەرپەرشتیار: نیو خولەک دواتر (تا پەڕەکان بار دەبن)، پاشان هەر ٣ کاتژمێر دەپشکنێت.
  /// ئەپی کۆمپیوتەر لەوانەیە چەند ڕۆژێک کراوە بێت.
  static void start() {
    if (!available || _timer != null) return;
    unawaited(_restore());
    _timer = Timer(const Duration(seconds: 30), () {
      unawaited(daily());
      _timer = Timer.periodic(const Duration(hours: 3), (_) => daily());
    });
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<Directory> folder() async =>
      debugFolder ?? Directory('${(await getApplicationDocumentsDirectory()).path}${Platform.pathSeparator}$folderName');

  static Future<void> _restore() async {
    try {
      final p = await SharedPreferences.getInstance();
      state.value = AutoBackupState(
          on: p.getBool(_kOn) ?? true, at: DateTime.tryParse(p.getString(_kLast) ?? ''), folder: (await folder()).path);
    } catch (e) {
      debugPrint('⚠️ auto backup state: $e');
    }
  }

  /// کۆمپیوتەرێکی هاوبەش: یەدەگی خۆکار لێرە بکوژێنەوە (فایلەکە مووچە و زانیاریی کەسیی تێدایە)
  static Future<void> setOn(bool on) async {
    await (await SharedPreferences.getInstance()).setBool(_kOn, on);
    final s = state.value;
    state.value = AutoBackupState(on: on, at: s.at, error: s.error, folder: s.folder);
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;
  static String _ymd(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// ئەمڕۆ هێشتا نەکراوە؟ → بیکە
  static Future<void> daily() async {
    if (!available) return;
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_kOn) == false) return;
    final last = DateTime.tryParse(p.getString(_kLast) ?? '');
    if (last != null && _sameDay(last, clock())) return;
    await run();
  }

  /// → سەرکەوت؟ دوو بانگکردن لە هەمان کاتدا هەمان یەدەگن
  static Future<bool> run({void Function(String, int)? onProgress}) =>
      _running ??= _run(onProgress).whenComplete(() => _running = null);

  static Future<bool> _run(void Function(String, int)? onProgress) async {
    final before = state.value;
    final dir = await folder();
    state.value = AutoBackupState(on: before.on, running: true, at: before.at, folder: dir.path);
    try {
      final b = await Backup.build(onProgress: onProgress);
      dir.createSync(recursive: true);
      final now = clock();
      if (!b.complete) {
        // نیوەی باشترە لە هیچ، بەڵام بە ناوێکی تر: نە جێی یەدەگێکی تەواو دەگرێتەوە و نە وەک یەدەگ دەژمێردرێت
        File('${dir.path}${Platform.pathSeparator}kalar-${_ymd(now)}-incomplete.zip').writeAsBytesSync(b.bytes, flush: true);
        throw 'یەدەگەکە تەواو نییە؛ نەهێنران: ${b.missing.join('، ')}';
      }
      final file = File('${dir.path}${Platform.pathSeparator}kalar-${_ymd(now)}.zip');
      // یەکەم جار بە ناوێکی کاتی: پچڕانێک نابێت یەدەگی پێشوو تێک بدات
      final part = File('${file.path}.part')..writeAsBytesSync(b.bytes, flush: true);
      _verify(part, b);
      if (file.existsSync()) file.deleteSync();
      part.renameSync(file.path);
      _prune(dir, now);
      final failedFiles = await _files(dir, b.files);
      await (await SharedPreferences.getInstance()).setString(_kLast, now.toIso8601String());
      // سێرڤەر دەزانێت یەدەگ هەیە (بۆ «ئامادەبوونی خستنەکار» لە مۆبایلیش)
      await Backup.saved(b.rows, folderName).catchError((Object e) => debugPrint('⚠️ backup saved: $e'));
      state.value = AutoBackupState(
        on: before.on,
        at: now,
        folder: dir.path,
        error: failedFiles == 0 ? null : '$failedFiles وێنە دانەبەزین؛ جاری داهاتوو دووبارە هەوڵ دەدرێتەوە',
      );
      return true;
    } catch (e) {
      debugPrint('⚠️ auto backup: $e');
      state.value = AutoBackupState(on: before.on, at: before.at, folder: dir.path, error: '$e');
      return false;
    }
  }

  /// فایلە نووسراوەکە دەخوێنرێتەوە: هەموو خشتەکانی تێدایە و دەکرێتەوە؟
  static void _verify(File f, BackupFile b) {
    final z = ZipDecoder().decodeBytes(f.readAsBytesSync(), verify: true);
    for (final e in b.counts.entries) {
      final x = z.findFile('${e.key}.json');
      if (x == null || (jsonDecode(utf8.decode(x.content as List<int>)) as List).length != e.value) {
        throw 'فایلەکە تەواو نییە (${e.key})';
      }
    }
  }

  static final _name = RegExp(r'^kalar-(\d{4})-(\d\d)-(\d\d)\.zip$');
  static final _half = RegExp(r'^kalar-\d{4}-\d\d-\d\d-incomplete\.zip$');

  /// تەنها یەدەگە کۆنەکانی خۆمان دەسڕدرێنەوە؛ هەر فایلێکی تر دەستی لێ نادرێت
  static void _prune(Directory dir, DateTime now) {
    final days = <(DateTime, File)>[];
    for (final f in dir.listSync().whereType<File>()) {
      final name = f.uri.pathSegments.last;
      // ئێستا یەدەگێکی تەواو هەیە: نیوەکان پێویست نین
      if (_half.hasMatch(name)) f.deleteSync();
      final m = _name.firstMatch(name);
      if (m != null) days.add((DateTime(int.parse(m[1]!), int.parse(m[2]!), int.parse(m[3]!)), f));
    }
    days.sort((a, b) => a.$1.compareTo(b.$1));
    final months = <String>{};
    for (final (d, f) in days) {
      final firstOfMonth = months.add('${d.year}-${d.month}');
      if (!firstOfMonth && now.difference(d).inDays > keepDays) f.deleteSync();
    }
  }

  /// وێنە و بەڵگەنامەکان: تەنها ئەوانەی هێشتا لەسەر کۆمپیوتەرەکە نین → ژمارەی سەرنەکەوتووەکان
  static Future<int> _files(Directory dir, List<CloudFile> files) async {
    var failed = 0;
    for (final f in files) {
      final parts = [f.bucket, ...f.name.split('/')];
      // ناوێکی نامۆ ناتوانێت لە دەرەوەی فۆڵدەرەکە بنووسێت
      if (parts.any((p) => p.isEmpty || p == '.' || p == '..' || !RegExp(r'^[\w\-. ()]+$').hasMatch(p))) continue;
      final out = File([dir.path, 'files', ...parts].join(Platform.pathSeparator));
      if (out.existsSync() && (f.size == 0 || out.lengthSync() == f.size)) continue;
      try {
        final bytes = await Backup.download(f);
        out.parent.createSync(recursive: true);
        out.writeAsBytesSync(bytes, flush: true);
      } catch (e) {
        debugPrint('⚠️ backup file ${f.bucket}/${f.name}: $e');
        failed++;
      }
    }
    return failed;
  }
}
