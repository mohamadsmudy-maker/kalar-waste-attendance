// lib/services/worker_notices.dart
//
// 🔔 ئاگادارکردنەوەی کرێکار: کاتێک چاودێر ئامادەنەبوونی دەدات (بۆ نموونە «زوو ڕۆیشتەوە»)
// یان لێبڕینی دەکات، کرێکار ئاگادارییەک لەسەر مۆبایلەکەی وەردەگرێت و لە ئەپەکەدا
// لیستی ئەو ڕۆژانە دەبینێت. تا ئەپەکە کراوە بێت هەر ١٥ خولەک جارێک دەپشکنێت.
import 'app_settings.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'attendance_service.dart';
import 'push_service.dart';

class WorkerNotices {
  WorkerNotices._();

  /// دوایین لیست (شاشەکان گوێی لێ دەگرن)؛ null = هێشتا بار نەکراوە
  static final ValueNotifier<List<WorkerNotice>?> current = ValueNotifier(null);

  /// بۆ تاقیکردنەوە
  static Future<List<WorkerNotice>> Function() loader = AttendanceService.myNotices;

  static const _kSeen = 'worker.notices.seen';
  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;
  static Timer? _timer;

  static void start() {
    _timer?.cancel();
    unawaited(refresh());
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => refresh());
  }

  static void stop() {
    _timer?.cancel();
    _timer = null;
  }

  static Future<void> refresh() async {
    try {
      final list = await loader();
      current.value = list;
      await _notifyNew(list);
    } catch (e) {
      debugPrint('⚠️ worker notices: $e');
      current.value ??= const [];
    }
  }

  /// یەکەم جار (دوای دامەزراندن) هەمووی وەک بینراو هەژمار دەکرێت، تەنها شتی نوێ ئاگادار دەکاتەوە
  static Future<void> _notifyNew(List<WorkerNotice> list) async {
    final p = await SharedPreferences.getInstance();
    final had = p.getStringList(_kSeen);
    final seen = had?.toSet() ?? <String>{};
    // کەرەستە: ئەگەر Firebase کار بکات سێرڤەر خۆی ئاگاداری دەکاتەوە (دووبارە نەبێتەوە)
    final fresh = [
      for (final n in list)
        if (!seen.contains(n.key) && !(n.isItem && PushService.active)) n,
    ];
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
