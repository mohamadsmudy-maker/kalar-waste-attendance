// lib/services/battery_guard.dart
//
// 🔋 Battery optimization: ئەندرۆید (بەتایبەتی Xiaomi، Samsung، Huawei) ئەپی پشتەوە دەکوژێنێت بۆ
// پاراستنی پاتری، بۆیە ڕێڕەوی کرێکار پچڕپچڕ دەبێت. دوای دەستپێکردنی کار، ئەگەر ڕێگە نەدرابێت،
// ئەپەکە دەڵێت چی بکات و پەنجەرەی سیستەم دەکاتەوە (هەر ٣ ڕۆژ جارێک تا ڕێگە دەدرێت).
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../widgets/att_alert.dart';

class BatteryGuard {
  BatteryGuard._();

  static const _kAsked = 'battery.asked';

  /// ئایا ئەپەکە ڕێگەی هەیە لە پشتەوە بەبێ ڕێگری کار بکات؟
  static Future<bool> allowed() async {
    if (kIsWeb || !Platform.isAndroid) return true;
    try {
      return await Permission.ignoreBatteryOptimizations.isGranted;
    } catch (_) {
      return true;
    }
  }

  static Future<void> askIfNeeded(BuildContext context, {bool force = false}) async {
    if (await allowed() || !context.mounted) return;
    final p = await SharedPreferences.getInstance();
    final last = DateTime.tryParse(p.getString(_kAsked) ?? '');
    if (!force && last != null && DateTime.now().difference(last) < const Duration(days: 3)) return;
    await p.setString(_kAsked, DateTime.now().toIso8601String());
    if (!context.mounted) return;
    final go = await showDialog<bool>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          icon: const Icon(Icons.battery_alert_rounded, size: 40),
          title: const Text('یەک ڕێکخستنی گرنگ'),
          content: const Text(
            'مۆبایلەکەت بۆ پاراستنی پاتری ئەپەکە لە پشتەوە دەکوژێنێت، و شوێنەکەت لە کاتی کاردا نانێردرێت '
            '(وەک ئەوە دەردەکەوێت کە نەبوویت).\n\n'
            'لە پەنجەرەی داهاتوودا «Allow / ڕێگەدان» دابگرە.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('دواتر')),
            FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('باشە')),
          ],
        ),
      ),
    );
    if (go != true) return;
    try {
      await Permission.ignoreBatteryOptimizations.request();
    } catch (e) {
      debugPrint('⚠️ battery optimization: $e');
    }
  }
}
