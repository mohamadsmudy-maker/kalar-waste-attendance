// lib/main.dart
//
// 🧹 ئامادەبوونی کرێکارانی خۆڵ و خاشاکی کەلار
//
// کلیلەکانی Supabase لە کاتی build دا دەدرێن:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/attendance_widgets.dart' show attTime;
import 'screens/home_gate.dart';
import 'services/attendance_service.dart';
import 'services/error_reporter.dart';
import 'services/offline_cache.dart';
import 'theme.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (_url.isNotEmpty && _key.isNotEmpty) {
    await Supabase.initialize(url: _url, publishableKey: _key);
    // ناردنە دواخراوەکانی چاودێر (بێ ئینتەرنێت) کاتێک ئینتەرنێت گەڕایەوە
    OfflineQueue.sender = AttendanceService.sendPending;
    await OfflineQueue.init();
    ErrorReporter.install();
  }
  runApp(const WasteAttendanceApp(configured: _url != '' && _key != ''));
}

class WasteAttendanceApp extends StatelessWidget {
  const WasteAttendanceApp({super.key, this.configured = true});

  final bool configured;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'ژینگەپارێزان',
      debugShowCheckedModeBanner: false,
      // کوردی لە Flutter دا نییە؛ عەرەبی بۆ ئاراستەی ڕاست-بۆ-چەپ و ڕۆژژمێر
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: AppTheme.light(),
      themeMode: ThemeMode.light,
      builder: (context, child) => OfflineBanner(child: child ?? const SizedBox.shrink()),
      home: configured
          ? const HomeGate()
          : const Scaffold(
              body: Center(
                child: Padding(
                  padding: EdgeInsets.all(24),
                  child: Text(
                    'SUPABASE_URL و SUPABASE_ANON_KEY دانەنراون.\nبڕوانە README.md',
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                  ),
                ),
              ),
            ),
    );
  }
}

/// 📴 نووسراوێکی بچووک لە خوارەوەی شاشە کاتێک ئینتەرنێت نییە یان ناردنێک چاوەڕوانە
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: Listenable.merge([OfflineCache.offline, OfflineQueue.pending]),
        builder: (context, _) {
          final off = OfflineCache.offline.value;
          final queued = OfflineQueue.pending.value;
          if (!off && queued == 0) return child;
          final at = OfflineCache.savedAt;
          final text = [
            if (off)
              '📴 ئینتەرنێت نییە — دوایین زانیاریی هەڵگیراو'
                  '${at == null ? '' : ' (${attTime(at)} ${at.day}/${at.month})'}',
            if (queued > 0) '⏳ $queued ناردنی ئامادەنەبوون چاوەڕوانی ئینتەرنێتە',
          ].join('  •  ');
          return Column(children: [
            Expanded(child: child),
            Material(
              color: const Color(0xFF8A4B12),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(text,
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ),
              ),
            ),
          ]);
        },
      );
}
