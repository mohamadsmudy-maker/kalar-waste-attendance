// lib/services/error_reporter.dart
//
// 🐞 هەڵەکانی ئەپ بە بێدەنگی بۆ داتابەیس دەنێردرێن (log_app_error) تا سەرپەرشتیار ببینێت
// پێش ئەوەی کەس گلەیی بکات. تەنها کاتێک کەسێک چووەتە ژوورەوە.
// هەڵەی ئینتەرنێت (نەبوونی هێڵ، کاتی تەواو) نانێردرێت؛ هەمان هەڵە لە هەمان دانیشتندا تەنها جارێک.
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_tools.dart' show appBuild;

class ErrorReporter {
  ErrorReporter._();

  static final _seen = <String>{};
  static int _sent = 0;

  /// هەڵەی تۆڕ — ئەمانە هەڵەی ئەپ نین
  static bool isNoise(Object e) {
    final s = '${e.runtimeType} $e';
    return RegExp(
      r'SocketException|ClientException|TimeoutException|HandshakeException|Failed host lookup|'
      r'Connection (closed|reset|refused)|Network is unreachable|AuthRetryableFetchException|XMLHttpRequest',
    ).hasMatch(s);
  }

  static String _first(StackTrace? st) {
    final lines = '${st ?? ''}'.split('\n').where((l) => l.contains('package:kalar_waste_attendance')).take(12);
    final s = lines.join('\n');
    return s.isEmpty ? '${st ?? ''}'.split('\n').take(12).join('\n') : s;
  }

  static void install() {
    final prev = FlutterError.onError;
    FlutterError.onError = (d) {
      prev?.call(d);
      report(d.exception, d.stack);
    };
    PlatformDispatcher.instance.onError = (e, st) {
      report(e, st);
      return false;
    };
  }

  static Future<void> report(Object e, StackTrace? st) async {
    try {
      if (kDebugMode || isNoise(e) || _sent >= 15) return;
      final db = Supabase.instance.client;
      if (db.auth.currentSession == null) return;
      final msg = '${e.runtimeType}: $e';
      final key = msg.length > 200 ? msg.substring(0, 200) : msg;
      if (!_seen.add(key)) return;
      _sent++;
      await db.rpc(
        'log_app_error',
        params: {
          'p_message': msg.length > 500 ? msg.substring(0, 500) : msg,
          'p_stack': _first(st),
          'p_platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
          'p_version': appBuild > 0 ? '$appBuild' : null,
        },
      );
    } catch (_) {
      // هەڵەی ناردنی هەڵە: هیچ
    }
  }
}

class AppError {
  const AppError({
    required this.id,
    required this.at,
    required this.lastAt,
    required this.count,
    required this.message,
    this.who = '',
    this.role = '',
    this.platform = '',
    this.version = '',
    this.stack = '',
  });

  final int id, count;
  final DateTime at, lastAt;
  final String message, who, role, platform, version, stack;

  factory AppError.fromMap(Map m) => AppError(
    id: (m['id'] as num).toInt(),
    at: DateTime.parse('${m['at']}').toLocal(),
    lastAt: DateTime.parse('${m['last_at']}').toLocal(),
    count: (m['count'] as num?)?.toInt() ?? 1,
    message: '${m['message'] ?? ''}',
    who: '${m['who'] ?? ''}',
    role: '${m['role'] ?? ''}',
    platform: '${m['platform'] ?? ''}',
    version: '${m['version'] ?? ''}',
    stack: '${m['stack'] ?? ''}',
  );

  static Future<List<AppError>> list() async {
    final r = await Supabase.instance.client.rpc('app_errors_list') as List;
    return [for (final m in r) AppError.fromMap(m as Map)];
  }

  static Future<String> clear() async => '${await Supabase.instance.client.rpc('app_errors_clear')}';
}
