// lib/services/start_ready.dart
//
// 🧭 پێش دەستپێکردنی کار (پێش سێلفی): شوێن، و ئاگادارکردنەوە بۆ پشکنینی لەناکاو.
// یەکەم جار پەنجەرەیەکی کورت دەڵێت بۆچی، پاشان پەنجەرەکانی سیستەم یەک لە دوای یەک دێن.
// ئەگەر شوێن ڕەت کرایەوە، سێلفی ناگیرێت (پێشتر دوای سێلفی دەپرسرا و وێنەکە بەفیڕۆ دەچوو).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';
import '../widgets/att_alert.dart';
import 'duty_service.dart' show DutyStartResult;

/// دۆخی ئێستای مۆبایل (بۆ تاقیکردنەوە دەگۆڕدرێت)
class StartPhone {
  const StartPhone({required this.gpsOn, required this.location, required this.notificationsAsked});

  final bool gpsOn;
  final LocationPermission location;

  /// null = ئەم مۆبایلە پێویستی بە مۆڵەتی ئاگادارکردنەوە نییە یان دراوە
  final bool? notificationsAsked;
}

class StartReady {
  StartReady._();

  static const _kNotifAsked = 'start.notif_asked';

  @visibleForTesting
  static Future<StartPhone> Function()? debugPhone;
  @visibleForTesting
  static Future<LocationPermission> Function()? debugRequestLocation;
  @visibleForTesting
  static Future<void> Function()? debugRequestNotifications;

  static Future<StartPhone> _phone() async {
    if (debugPhone != null) return debugPhone!();
    final gps = await Geolocator.isLocationServiceEnabled();
    final loc = await Geolocator.checkPermission();
    bool? notif;
    if (!kIsWeb && Platform.isAndroid) {
      try {
        final s = await Permission.notification.status;
        notif = s.isGranted || s.isPermanentlyDenied ? null : false;
      } catch (_) {}
    }
    return StartPhone(gpsOn: gps, location: loc, notificationsAsked: notif);
  }

  /// null = ئامادەیە؛ ئەگەرنا هۆکار (هەمان ئەنجامەکانی [DutyService.start])
  static Future<DutyStartResult?> ensure(BuildContext context) async {
    if (kIsWeb && debugPhone == null) return null;
    final p = await _phone();
    if (!p.gpsOn) return DutyStartResult.gpsOff;
    var loc = p.location;
    final needLoc = loc == LocationPermission.denied;
    // ئاگادارکردنەوە: ناچاری نییە، بۆیە هەر ٣ ڕۆژ جارێک زیاتر نا
    var needNotif = p.notificationsAsked == false;
    if (needNotif) {
      final prefs = await SharedPreferences.getInstance();
      final last = DateTime.tryParse(prefs.getString(_kNotifAsked) ?? '');
      needNotif = last == null || DateTime.now().difference(last) > const Duration(days: 3);
    }
    if (needLoc || needNotif) {
      if (!context.mounted) return DutyStartResult.denied;
      final go = await _explain(context, location: needLoc, notifications: needNotif);
      if (go != true) return needLoc ? DutyStartResult.denied : null;
      if (needLoc) loc = await (debugRequestLocation ?? Geolocator.requestPermission)();
      if (needNotif) {
        (await SharedPreferences.getInstance()).setString(_kNotifAsked, DateTime.now().toIso8601String());
        try {
          await (debugRequestNotifications ?? () => Permission.notification.request())();
        } catch (e) {
          debugPrint('⚠️ notification permission: $e');
        }
      }
    }
    if (loc == LocationPermission.deniedForever) return DutyStartResult.deniedForever;
    if (loc == LocationPermission.denied) return DutyStartResult.denied;
    return null;
  }

  static Future<bool?> _explain(BuildContext context, {required bool location, required bool notifications}) {
    Widget line(IconData icon, String title, String text) => Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: AppColors.fg(AppColors.brand)),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
                Text(text, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
          ]),
        );
    return showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          icon: const Icon(Icons.verified_user_rounded, size: 40),
          title: Text(location ? 'پێش دەستپێکردنی کار' : 'ئاگادارکردنەوە'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (location)
              line(Icons.location_on_rounded, 'شوێنەکەت',
                  'بۆ تۆمارکردنی ئامادەبوونت. تەنها لە کاتی کاردا دەنێردرێت، دوای کار نا.'),
            if (notifications)
              line(Icons.notifications_active_rounded, 'ئاگادارکردنەوە',
                  'بۆ پشکنینی لەناکاو و «لە کاردایت»؛ بەبێ ئەوە پشکنینەکان دەنگ نادەن.'),
            Text('لە پەنجەرەی داهاتوودا «Allow / ڕێگەدان» دابگرە.',
                style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.ink)),
          ]),
          actions: [
            TextButton(key: const Key('start-ready-later'), onPressed: () => Navigator.pop(c, false), child: const Text('دواتر')),
            FilledButton(key: const Key('start-ready-go'), onPressed: () => Navigator.pop(c, true), child: const Text('بەردەوام بە')),
          ],
        ),
      ),
    );
  }
}
