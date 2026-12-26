// lib/services/worker_notices.dart
//
// 🔔 ئاگادارکردنەوەی کرێکار: کاتێک چاودێر ئامادەنەبوونی دەدات (بۆ نموونە «زوو ڕۆیشتەوە»)
// یان لێبڕینی دەکات، کرێکار ئاگادارییەک لەسەر مۆبایلەکەی وەردەگرێت و لە ئەپەکەدا
// لیستی ئەو ڕۆژانە دەبینێت. کاتێک ئەپەکە دەگەڕێتەوە سەر شاشە، یان پەیامێکی Firebase دێت، یەکسەر نوێ دەبێتەوە؛
// جگە لەوە تەنها جار جار دەپرسێت ([every])، چونکە 190 مۆبایل کە هەر خولەکێک بپرسن ئینتەرنێت و پاتری دەخۆن.
import 'app_settings.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'announcement_service.dart';
import 'attendance_service.dart';
import 'push_service.dart';

class WorkerNotices {
  WorkerNotices._();

  /// دوایین لیست (شاشەکان گوێی لێ دەگرن)؛ null = هێشتا بار نەکراوە
  static final ValueNotifier<List<WorkerNotice>?> current = ValueNotifier(null);

  /// بۆ تاقیکردنەوە
  static Future<List<WorkerNotice>> Function() loader = AttendanceService.myNotices;

  /// جۆرە چالاکەکانی ئاگاداریی خۆکار (سەرپەرشتیار کۆنترۆڵیان دەکات)؛ null = هێشتا نازانرێت
  static Set<String>? _on;

  /// بۆ تاقیکردنەوە
  static Future<Set<String>> Function() typesLoader = AnnouncementService.autoOn;

  /// ئەم مۆبایلە خۆی پیشانی بدات؟ ئەگەر Firebase کار بکات سێرڤەر خۆی دەینێرێت (دووبارە نەبێتەوە)
  static bool showsLocally(WorkerNotice n, {required bool push, Set<String>? on}) =>
      !push && (on == null || on.contains(n.isItem ? 'items' : n.isFine ? 'fine' : 'absent'));

  static const _kSeen = 'worker.notices.seen';
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _timer;
  static AppLifecycleListener? _life;
  static bool _busy = false;
  static bool _onScreen = true;
  static DateTime? _asked;

  /// هەر چەند خولەک جارێک بپرسێت؟ null = مەپرسە.
  /// Firebase کار بکات: سێرڤەر خۆی دەینێرێت، و لە پشتەوە هیچ پرسیارێک پێویست نییە.
  static Duration? every({required bool push, required bool onScreen}) => push
      ? (onScreen ? const Duration(minutes: 15) : null)
      : (onScreen ? const Duration(minutes: 3) : const Duration(minutes: 10));

  static void start() {
    _timer?.cancel();
    unawaited(refresh());
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      final gap = every(push: PushService.active, onScreen: _onScreen);
      final last = _asked;
      if (gap != null && (last == null || DateTime.now().difference(last) >= gap)) unawaited(refresh());
    });
    _life ??= AppLifecycleListener(
      onResume: () {
        _onScreen = true;
        unawaited(refresh());
      },
      onHide: () => _onScreen = false,
    );
    PushService.received
      ..removeListener(refresh)
      ..addListener(refresh);
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
    _life?.dispose();
    _life = null;
    PushService.received.removeListener(refresh);
  }

  static Future<void> refresh() async {
    if (_busy) return;
    _busy = true;
    _asked = DateTime.now();
    try {
      final list = await loader();
      current.value = list;
      await _notifyNew(list);
    } catch (e) {
      debugPrint('⚠️ worker notices: $e');
      current.value ??= const [];
    } finally {
      _busy = false;
    }
  }

  /// یەکەم جار (دوای دامەزراندن) هەمووی وەک بینراو هەژمار دەکرێت، تەنها شتی نوێ ئاگادار دەکاتەوە
  static Future<void> _notifyNew(List<WorkerNotice> list) async {
    final p = await SharedPreferences.getInstance();
    final had = p.getStringList(_kSeen);
    final seen = had?.toSet() ?? <String>{};
    final unseen = [for (final n in list) if (!seen.contains(n.key)) n];
    if (unseen.isNotEmpty && had != null) {
      try {
        _on = await typesLoader();
      } catch (e) {
        debugPrint('⚠️ notice types: $e');
      }
    }
    final fresh = [for (final n in unseen) if (showsLocally(n, push: PushService.active, on: _on)) n];
    await p.setStringList(_kSeen, [for (final n in list) n.key]);
    if (had == null || fresh.isEmpty || !AppSettings.workerNotices.value) return;
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    if (!_ready) {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('@drawable/ic_stat_logo'),
          iOS: DarwinInitializationSettings(),
        ),
      );
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    }
    await _plugin.show(
      id: 7101,
      title: fresh.every((n) => n.isItem)
          ? 'کەرەستە لە مەخزەنەوە'
          : fresh.any((n) => n.isFine)
              ? 'لێبڕین / ئامادەنەبوون تۆمار کرا'
              : 'ئامادەنەبوون تۆمار کرا',
      body: fresh.map((n) => n.line).join('\n'),
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'worker_notices',
          'ئامادەنەبوون و لێبڕین',
          importance: Importance.high,
          priority: Priority.high,
          styleInformation: BigTextStyleInformation(''),
        ),
      ),
    );
  }
}
