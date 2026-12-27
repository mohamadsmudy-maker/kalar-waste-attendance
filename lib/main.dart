// lib/main.dart
//
// 🧹 ئامادەبوونی کرێکارانی ژینگەپارێزی کەلار
//
// کلیلەکانی Supabase لە کاتی build دا دەدرێن:
//   flutter run --dart-define=SUPABASE_URL=https://xxxx.supabase.co --dart-define=SUPABASE_ANON_KEY=...
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/attendance_widgets.dart' show attTime;
import 'screens/home_gate.dart';
import 'services/app_settings.dart';
import 'services/attendance_service.dart';
import 'services/auth_service.dart' show SessionStorage;
import 'services/error_reporter.dart';
import 'services/connectivity.dart';
import 'services/offline_cache.dart';
import 'services/offline_http.dart';
import 'services/outbox.dart';
import 'services/duty_service.dart';
import 'services/prefetch.dart';
import 'services/server_clock.dart';
import 'services/store_service.dart' show StoreService;
import 'theme.dart';
import 'widgets/att_alert.dart';
import 'widgets/refresh_bus.dart';

const _url = String.fromEnvironment('SUPABASE_URL');
const _key = String.fromEnvironment('SUPABASE_ANON_KEY');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // ⚙️ فۆنت و قەبارەی نووسینی هەڵبژێردراو، پێش کێشانی یەکەم شاشە
  await AppSettings.load();
  if (_url.isNotEmpty && _key.isNotEmpty) {
    // 📴 هەموو خوێندنەوەکان هەڵدەگیرێن تا بێ ئینتەرنێت پیشان بدرێنەوە
    final net = OfflineHttpClient.net();
    await Supabase.initialize(
      url: _url,
      publishableKey: _key,
      httpClient: OfflineHttpClient(net),
      authOptions: FlutterAuthClientOptions(localStorage: SessionStorage(_url)),
    );
    // 📶 هەر لە سەرەتاوە بزانە سێرڤەر دەگات: ئەگەر نا، زانیاریی هەڵگیراو یەکسەر دێت
    AppConnectivity.start(
      ask: () => OfflineHttpClient.ask(net, _url, _key),
      network: AppConnectivity.deviceNetwork(),
    );
    unawaited(AppConnectivity.check());
    // ناردنە دواخراوەکانی چاودێر (بێ ئینتەرنێت) کاتێک ئینتەرنێت گەڕایەوە
    OfflineQueue.sender = AttendanceService.sendPending;
    await OfflineQueue.init();
    // 📤 کارە مەیدانییە دواخراوەکان (لێبڕین، مۆڵەت، مەخزەن، وەرشە…)
    Outbox.describe = (code) {
      final s = StoreService.message(code);
      return s != code ? s : AttendanceService.message(code);
    };
    await Outbox.init();
    OfflineQueue.before = Outbox.flush;
    await ServerClock.restore();
    // 📶 ئینتەرنێت گەڕایەوە: هەموو کارە هەڵگیراوەکان یەکسەر
    OfflineCache.offline.addListener(() {
      if (OfflineCache.offline.value) return;
      sendEverythingKept();
      RefreshBus.internetBack();
    });
    ErrorReporter.install();
  }
  runApp(const WasteAttendanceApp(configured: _url != '' && _key != ''));
}

/// 📴 → 📶 لیستی ئامادەبوون، کارەکانی تر، و دەوام و ڕێڕەو و سێلفی کە بێ ئینتەرنێت هەڵگیراون
void sendEverythingKept() {
  if (OfflineQueue.pending.value > 0) {
    unawaited(OfflineQueue.flush()); // خۆی سەرەتا Outbox دەنێرێت
  } else if (Outbox.pending.value > 0) {
    unawaited(Outbox.flush());
  }
  unawaited(DutyService.instance.flush());
  unawaited(Prefetch.run());
}

/// بۆ پیشاندانی پەنجەرە لە دەرەوەی پەڕەکان (بۆ نموونە لە نووسراوی خوارەوە)
final appNavigatorKey = GlobalKey<NavigatorState>();

/// قەبارەی نووسین لەسەر کۆمپیوتەر (پانی ≥ 900)
const desktopTextScale = 1.2;

class WasteAttendanceApp extends StatefulWidget {
  const WasteAttendanceApp({super.key, this.configured = true});

  final bool configured;

  @override
  State<WasteAttendanceApp> createState() => _WasteAttendanceAppState();
}

class _WasteAttendanceAppState extends State<WasteAttendanceApp> with WidgetsBindingObserver {
  bool? _wasDark;
  Timer? _minute;

  static void _checkDay() => RefreshBus.checkDay(ServerClock.now());

  bool get configured => widget.configured;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _readPlatform();
    if (configured) {
      _checkDay();
      _minute = Timer.periodic(const Duration(minutes: 1), (_) => _checkDay());
    }
  }

  @override
  void dispose() {
    _minute?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _readPlatform() =>
      AppSettings.platformDark.value = WidgetsBinding.instance.platformDispatcher.platformBrightness == Brightness.dark;

  @override
  void didChangePlatformBrightness() => _readPlatform();

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed || !configured) return;
    sendEverythingKept();
    if (OfflineCache.offline.value) unawaited(AppConnectivity.retry());
    _checkDay();
  }

  /// 🌙 گۆڕینی ڕووناک/تاریک: هەموو شاشەکان دووبارە دەکێشرێنەوە بێ ئەوەی لە شوێنی خۆیان دەربچن
  void _applyDark() {
    final dark = AppSettings.isDark;
    AppColors.dark = dark;
    if (_wasDark != null && _wasDark != dark) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        void mark(Element e) {
          e.markNeedsBuild();
          e.visitChildren(mark);
        }

        WidgetsBinding.instance.rootElement?.visitChildren(mark);
      });
    }
    _wasDark = dark;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppSettings.look,
      builder: (context, _) {
        _applyDark();
        return MaterialApp(
          navigatorKey: appNavigatorKey,
          title: 'ژینگەپارێزان',
          debugShowCheckedModeBanner: false,
          // کوردی لە Flutter دا نییە؛ عەرەبی بۆ ئاراستەی ڕاست-بۆ-چەپ و ڕۆژژمێر
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar'), Locale('en')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: AppTheme.light(),
          themeMode: ThemeMode.light,
          builder: (context, child) {
            // 🖥️ کۆمپیوتەر: شاشە گەورە و دوورترە لە چاو، نووسین ٢٠٪ گەورەتر (ڕێکخستنی مۆبایل وەک خۆیەتی)
            final mq = MediaQuery.of(context);
            final desktop = mq.size.width >= 900;
            final base = mq.textScaler.scale(1);
            final screen = desktop && base < desktopTextScale ? desktopTextScale : base;
            // ⚙️ قەبارەی نووسین لە «ڕێکخستنەکان» (بچووک / ئاسایی / گەورە / زۆر گەورە)
            final scale = screen * AppSettings.textSize.value.factor;
            return MediaQuery(
              data: scale == base ? mq : mq.copyWith(textScaler: TextScaler.linear(scale)),
              child: OfflineBanner(child: child ?? const SizedBox.shrink()),
            );
          },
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
      },
    );
  }
}

/// 📴 نووسراوێکی بچووک لە خوارەوەی شاشە کاتێک ئینتەرنێت نییە یان ناردنێک چاوەڕوانە
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([OfflineCache.offline, OfflineQueue.pending, Outbox.pending, Outbox.failed, AppConnectivity.checking]),
    builder: (context, _) {
      final off = OfflineCache.offline.value;
      final queued = OfflineQueue.pending.value;
      final waiting = Outbox.pending.value;
      final failed = Outbox.failed.value;
      final at = OfflineCache.savedAt;
      final text = [
        if (off)
          '📴 ئینتەرنێت نییە — دوایین زانیاریی هەڵگیراو'
              '${at == null ? '' : ' (${attTime(at)} ${at.day}/${at.month})'}'
              '${AppConnectivity.checking.value ? ' • پشکنین…' : ''}',
        if (queued > 0) '⏳ $queued ناردنی ئامادەنەبوون چاوەڕوانی ئینتەرنێتە',
        if (waiting > 0) '📤 $waiting کار هەڵگیراوە و کاتێک ئینتەرنێت هات دەنێردرێت',
        if (failed.isNotEmpty) '⚠️ ${failed.length} کار ڕەتکرایەوە — دەستی لێبدە',
      ].join('  •  ');
      // [child] هەمیشە لە هەمان شوێندایە: هاتن و چوونی نووسراوەکە هیچ پەڕەیەک ناجوڵێنێت
      return Column(
        children: [
          Expanded(child: child),
          if (text.isNotEmpty) Material(
            color: failed.isNotEmpty ? const Color(0xFFB3261E) : const Color(0xFF8A4B12),
            child: InkWell(
              onTap: waiting > 0 || failed.isNotEmpty ? _showOutbox : (off ? AppConnectivity.retry : null),
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Text(
                    text,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );
}

/// 📤 لیستی کارە هەڵگیراوەکان و ئەوانەی ڕەتکرانەوە
Future<void> _showOutbox() async {
  final ctx = appNavigatorKey.currentContext;
  if (ctx == null) return;
  final ops = await Outbox.list();
  if (!ctx.mounted) return;
  await showDialog<void>(
    context: ctx,
    builder: (c) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        title: const Text('کارە هەڵگیراوەکان'),
        content: SizedBox(
          width: 420,
          child: ListView(
            shrinkWrap: true,
            children: [
              if (ops.isNotEmpty) ...[
                const Text('📤 چاوەڕوانی ئینتەرنێتن (خۆکار دەنێردرێن):', style: TextStyle(fontWeight: FontWeight.w800)),
                for (final o in ops)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.schedule_send_rounded),
                    title: Text(o.label),
                    subtitle: Text('${attTime(o.at)} ${o.at.day}/${o.at.month}'),
                  ),
              ],
              if (Outbox.failed.value.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  '⚠️ سێرڤەر ڕەتی کردنەوە (دووبارە تۆماری بکەرەوە):',
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(Color(0xFFB3261E))),
                ),
                for (final f in Outbox.failed.value)
                  ListTile(
                    dense: true,
                    leading: Icon(Icons.error_outline_rounded, color: AppColors.fg(Color(0xFFB3261E))),
                    title: Text(f.$1),
                    subtitle: Text(f.$2),
                  ),
              ],
            ],
          ),
        ),
        actions: [
          if (Outbox.failed.value.isNotEmpty)
            TextButton(
              onPressed: () {
                Outbox.clearFailed();
                Navigator.pop(c);
              },
              child: const Text('سڕینەوەی ڕەتکراوەکان'),
            ),
          if (ops.isNotEmpty)
            TextButton(
              onPressed: () {
                Outbox.flush();
                Navigator.pop(c);
              },
              child: const Text('ئێستا بینێرە'),
            ),
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('داخستن')),
        ],
      ),
    ),
  );
}
