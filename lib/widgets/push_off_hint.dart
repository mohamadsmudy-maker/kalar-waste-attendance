// lib/widgets/push_off_hint.dart
//
// 🔕 ئاگادارکردنەوەی مۆبایل کوژاوەیە: کارمەندەکە ئاگاداریی مووچە و پشووی بۆ نایەت. یەک دەستلێدان = هەڵکردن.
// ئەگەر دایخات، ٧ ڕۆژ دەرناکەوێتەوە.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme.dart';

class PushOffHint extends StatefulWidget {
  const PushOffHint({super.key, this.margin = const EdgeInsets.fromLTRB(12, 10, 12, 0)});

  final EdgeInsetsGeometry margin;

  /// بۆ تاقیکردنەوە: دۆخی مۆڵەت و داواکردنی
  @visibleForTesting
  static Future<PermissionStatus> Function()? debugStatus;
  @visibleForTesting
  static Future<PermissionStatus> Function()? debugRequest;

  @override
  State<PushOffHint> createState() => _PushOffHintState();
}

class _PushOffHintState extends State<PushOffHint> {
  static const _kHidden = 'push_off_hint.hidden';
  bool _off = false;
  Timer? _first;
  late final AppLifecycleListener _life = AppLifecycleListener(onResume: _check);

  @override
  void initState() {
    super.initState();
    _life; // گەڕانەوە لە ڕێکخستنەکانی مۆبایل ← دووبارە پشکنین
    // پەنجەرەی مۆڵەتی سیستەم یەکەم جار خۆی دێت؛ ئەمە دوای ئەوە دەپشکنێت
    _first = Timer(Duration(seconds: PushOffHint.debugStatus == null ? 4 : 0), _check);
  }

  @override
  void dispose() {
    _first?.cancel();
    _life.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    if (!mounted) return;
    if (PushOffHint.debugStatus == null && (kIsWeb || !Platform.isAndroid)) return;
    try {
      final s = await (PushOffHint.debugStatus ?? () => Permission.notification.status)();
      final last = DateTime.tryParse((await SharedPreferences.getInstance()).getString(_kHidden) ?? '');
      final hidden = last != null && DateTime.now().difference(last) < const Duration(days: 7);
      if (mounted) setState(() => _off = !s.isGranted && !hidden);
    } catch (e) {
      debugPrint('⚠️ push hint: $e');
    }
  }

  Future<void> _turnOn() async {
    try {
      final s = await (PushOffHint.debugRequest ?? () => Permission.notification.request())();
      // پێشتر دوو جار ڕەتی کردووەتەوە: مۆبایلەکە ئیتر ناپرسێت، تەنها لە ڕێکخستنەکانەوە
      if (s.isPermanentlyDenied) await openAppSettings();
    } catch (e) {
      debugPrint('⚠️ push hint: $e');
    }
    await _check();
  }

  Future<void> _hide() async {
    setState(() => _off = false);
    await (await SharedPreferences.getInstance()).setString(_kHidden, DateTime.now().toIso8601String());
  }

  @override
  Widget build(BuildContext context) {
    if (!_off) return const SizedBox(width: double.infinity);
    return Padding(
      padding: widget.margin,
      child: Container(
        key: const Key('push-off'),
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.hiVisText.withValues(alpha: .45)),
        ),
        child: Row(children: [
          Icon(Icons.notifications_off_rounded, color: AppColors.fg(AppColors.hiVisText)),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('ئاگادارکردنەوەت کوژاوەیە: کاتی مووچە و پشووت پێ ناگات.',
                style: TextStyle(fontWeight: FontWeight.w700, height: 1.5)),
          ),
          TextButton(
              key: const Key('push-on'), onPressed: _turnOn, child: const Text('هەڵیبکە', style: TextStyle(fontWeight: FontWeight.w900))),
          IconButton(tooltip: 'دواتر', onPressed: _hide, icon: Icon(Icons.close_rounded, size: 20, color: AppColors.muted)),
        ]),
      ),
    );
  }
}
