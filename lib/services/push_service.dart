// lib/services/push_service.dart
//
// 🔔 ئاگادارکردنەوەی Firebase (FCM) بۆ سەرپەرشتیار و بەرپرسی وەرشە: تەنانەت کاتێک ئەپەکە بە تەواوی داخراوە.
//
// چۆن کار دەکات:
//  ١) ئەپی سەرپەرشتیار «تۆکن»ـی مۆبایلەکەی لە Supabase پاشەکەوت دەکات (save_push_token).
//  ٢) فەنکشنی push-alerts لە Supabase هەر ٢ خولەک جارێک ژمارەکان دەپشکنێت و ئەگەر شتێکی نوێ
//     هاتبوو، بۆ مۆبایلی هەموو سەرپەرشتیارەکان دەینێرێت.
//  ٣) دەستلێدانی ئاگادارکردنەوەکە بەشی پەیوەندیدار دەکاتەوە (AdminAlerts.tapped).
//
// ئەگەر Firebase ڕێک نەخرابێت (فایلی google-services.json نییە) هیچ نابێت و ئەپەکە
// وەک پێشوو بە پشکنینی ناوخۆیی ئاگادار دەکاتەوە.
import 'dart:async';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'admin_tools.dart';

class PushService {
  PushService._();

  static bool _started = false;

  /// true کاتێک تۆکن پاشەکەوت کرا و سێرڤەر ئامادەیە (ئیتر ئاگادارکردنەوەی ناوخۆیی پێویست نییە)
  static bool active = false;

  /// پەیامێک گەیشت کاتێک ئەپەکە کراوە بوو: لیستەکان یەکسەر نوێ دەبنەوە، بێ ئەوەی هەر خولەکێک بپرسن
  static final received = ValueNotifier<int>(0);

  static String? _token;

  /// گوێگرتنەکانی Firebase: لە چوونەدەرەوە دەوەستێنرێن، دەنا دوای چوونەژوورەوەی دووەم هەر پەیامێک دوو جار دەردەکەوێت
  static final _subs = <StreamSubscription<Object?>>[];

  static bool get _supported => !kIsWeb && Platform.isAndroid;

  /// سەرپەرشتیار و بەرپرسی وەرشە: یەک جار دوای چوونەژوورەوە
  static Future<void> startForAdmin() => start();

  /// [askPermission] false: مۆڵەتی ئاگادارکردنەوە لێرە ناپرسرێت (کرێکار لە کاتی دەستپێکردنی کار دەیپرسێت)
  static Future<void> start({bool askPermission = true}) async {
    if (!_supported || _started) return;
    _started = true;
    try {
      if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    } catch (e) {
      debugPrint('ℹ️ Firebase ڕێک نەخراوە (google-services.json نییە): $e');
      return;
    }
    try {
      await AdminAlerts.ensureReady();
      final fm = FirebaseMessaging.instance;
      if (askPermission) await fm.requestPermission();
      // تۆکنی ئاسایی FCM: فەنکشنی push-alerts بە API ـی HTTP v1 بۆی دەنێرێت
      // ignore: deprecated_member_use
      final token = await fm.getToken();
      if (token == null) return;
      _token = token;
      await _save(token);
      // ignore: deprecated_member_use
      _subs.add(fm.onTokenRefresh.listen((t) {
        _token = t;
        unawaited(_save(t));
      }));

      // ئەپ کراوەیە: Firebase خۆی پیشانی نادات، بۆیە بە ئاگادارکردنەوەی ناوخۆیی پیشانی دەدەین
      _subs.add(FirebaseMessaging.onMessage.listen((m) {
        received.value++;
        final n = m.notification;
        if (n == null) return;
        unawaited(AdminAlerts.showLocal(m.data['key'] ?? '', n.title ?? '', n.body ?? ''));
      }));
      // دەستلێدان کاتێک ئەپ لە پشتەوە بوو
      _subs.add(FirebaseMessaging.onMessageOpenedApp.listen((m) => AdminAlerts.tapped.value = m.data['key']));
      // دەستلێدان کاتێک ئەپ داخرابوو
      final first = await fm.getInitialMessage();
      if (first != null) AdminAlerts.tapped.value = first.data['key'];

      // ئایا سێرڤەر (فەنکشنی push-alerts + کلیلی Firebase) کار دەکات؟
      final ready = await Supabase.instance.client.rpc('push_ready');
      active = ready == true;
      AdminAlerts.remotePush = active;
    } catch (e) {
      debugPrint('⚠️ push: $e');
    }
  }

  /// جۆرە کوژێنراوەکان لەگەڵ تۆکن دەنێردرێن، بۆ ئەوەی سێرڤەر ئەوانە نەنێرێت
  static Future<void> _save(String token) async {
    final off = await AdminAlerts.offGroups();
    await Supabase.instance.client.rpc('save_push_token', params: {
      'p_token': token,
      'p_platform': 'android',
      'p_off': off.toList(),
    });
  }

  /// دوای گۆڕینی سویچێکی ئاگادارکردنەوە لە «کۆنترۆڵ»
  static Future<void> syncSettings() async {
    final t = _token;
    if (t == null) return;
    try {
      await _save(t);
    } catch (e) {
      debugPrint('⚠️ push settings: $e');
    }
  }

  /// چوونەدەرەوە: ئەم مۆبایلە ئیتر ئاگادار ناکرێتەوە
  static Future<void> stop() async {
    final t = _token;
    _token = null;
    _started = false;
    active = false;
    AdminAlerts.remotePush = false;
    for (final s in _subs) {
      unawaited(s.cancel());
    }
    _subs.clear();
    if (t == null) return;
    try {
      await Supabase.instance.client.rpc('delete_push_token', params: {'p_token': t});
    } catch (_) {}
  }
}
