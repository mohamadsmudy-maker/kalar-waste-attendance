// lib/services/connectivity.dart
//
// 📶 ئایا سێرڤەرەکەمان دەگات؟ «وایفای هەیە» بەس نییە.
//   • گۆڕانی تۆڕ تەنها ئاماژەیە؛ بڕیار بە داواکارییەکی بچووکە لە سێرڤەری خۆمان.
//   • تا OfflineCache.offline ڕاست بێت، خۆی بەردەوام تاقی دەکاتەوە. بۆیە یەک شکست
//     هەرگیز ئەپەکە لە زانیاریی کۆندا ناهێڵێتەوە.
import 'dart:async';
import 'dart:math';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/widgets.dart';

import 'offline_cache.dart';
import 'offline_http.dart';

class AppConnectivity {
  AppConnectivity._();

  /// چاوەڕوانی نێوان دوو هەوڵ، و ماوەی هەر هەوڵێک (چرکە): سەرەتا خێرا، پاشان هێواش بۆ باتری.
  /// گەڕانەوەی ئینتەرنێت لە خراپترین حاڵەتدا بە ٣٠ چرکە دەزانرێت.
  static const _waits = [2, 4, 8, 15, 20];
  static const _limits = [4, 6, 8, 10, 10];

  /// ئەپەکە لە پشتەوەیە (بۆ نموونە لە کاتی دەوام): خولەکێک جارێک بەسە
  static const _hiddenWait = 60;

  /// ئێستا خەریکی پشکنینە (بۆ نووسراوی خوارەوە)
  static final ValueNotifier<bool> checking = ValueNotifier(false);

  /// دوایین پشکنین سەلماندی کە سێرڤەر ناگات
  static bool down = false;

  static Future<bool> Function()? _ask;
  static StreamSubscription<bool>? _net;
  static Future<bool>? _running;
  static Timer? _timer;
  static int _tries = 0, _round = 0;
  static DateTime? _askedAt, _onlineSince;

  /// وایفای یان داتای مۆبایل هەیە؟ (یەکەم دۆخ، پاشان هەر گۆڕانێک)
  static Stream<bool> deviceNetwork() async* {
    bool any(List<ConnectivityResult> r) => r.any((x) => x != ConnectivityResult.none);
    final c = Connectivity();
    yield any(await c.checkConnectivity());
    yield* c.onConnectivityChanged.map(any);
  }

  /// [ask]: ئایا سێرڤەر وەڵام دەداتەوە؟
  static void start({required Future<bool> Function() ask, Stream<bool>? network}) {
    stop();
    _ask = ask;
    OfflineCache.offline.addListener(_changed);
    _net = network?.listen((has) {
      if (has) {
        retry();
      } else {
        OfflineCache.offline.value = true;
      }
    }, onError: (Object e) => debugPrint('⚠️ connectivity: $e'));
    _changed();
  }

  static void stop() {
    OfflineCache.offline.removeListener(_changed);
    _net?.cancel();
    _timer?.cancel();
    _net = null;
    _timer = null;
    _ask = null;
    _askedAt = null;
    _onlineSince = null;
    _running = null;
    _round++;
    checking.value = false;
    _tries = 0;
    down = false;
  }

  static void _changed() {
    _timer?.cancel();
    if (!OfflineCache.offline.value) {
      _onlineSince = DateTime.now();
      down = false;
      return;
    }
    // ئینتەرنێتی لاواز کە دێت و دەچێت: ماوەکان هێواشتر دەبن، نەک لە سەرەتاوە دەست پێ بکەنەوە
    final since = _onlineSince;
    if (since == null || DateTime.now().difference(since) > const Duration(minutes: 1)) _tries = 0;
    _plan();
  }

  static void _plan() {
    _timer?.cancel();
    if (_ask == null) return;
    final state = WidgetsBinding.instance.lifecycleState;
    final hidden = state == AppLifecycleState.hidden || state == AppLifecycleState.paused;
    final wait = _waits[min(_tries, _waits.length - 1)];
    _timer = Timer(Duration(seconds: hidden ? _hiddenWait : wait), () {
      _tries++;
      check();
    });
  }

  /// ئێستا بپشکنە → true = سێرڤەر وەڵامی دایەوە. دوو بانگ لە هەمان کاتدا یەک هەوڵن.
  static Future<bool> check() {
    if (_running case final now?) return now;
    final round = ++_round;
    return _running = _check(round).whenComplete(() {
      if (round != _round) return;
      _running = null;
      checking.value = false;
    });
  }

  static Future<bool> _check(int round) async {
    final ask = _ask;
    if (ask == null) return !OfflineCache.offline.value;
    checking.value = true;
    final at = _askedAt = DateTime.now();
    var ok = false;
    try {
      ok = await ask().timeout(Duration(seconds: _limits[min(_tries, _limits.length - 1)]));
    } catch (e) {
      debugPrint('📶 server not reachable: $e');
    }
    // لەو ماوەیەدا داواکارییەکی تر وەڵامی وەرگرت
    ok = ok || (OfflineHttpClient.answeredAt?.isAfter(at) ?? false);
    if (!ok && round != _round) return false; // هەوڵێکی نوێتر بڕیار دەدات
    down = !ok;
    final was = OfflineCache.offline.value;
    OfflineCache.offline.value = !ok;
    if (!ok && was) _plan();
    return ok;
  }

  /// ئەپەکە کرایەوە، تۆڕ گۆڕا یان بەکارهێنەر دەستی لێدا: یەکسەر هەوڵێکی نوێ
  /// (ئەوەی پێشوو لەوانەیە هێشتا لەسەر تۆڕە مردووەکە هەڵواسرابێت)
  static Future<bool> retry() {
    _tries = 0;
    _running = null;
    return check();
  }

  /// پەڕەیەک لە هەڵگیراوەوە کرایەوە: چاوەڕێی کاتی هەوڵی داهاتوو مەکە
  static void nudge() {
    if (_ask == null || _running != null) return;
    final at = _askedAt;
    if (at == null || DateTime.now().difference(at) > const Duration(seconds: 3)) unawaited(check());
  }
}
