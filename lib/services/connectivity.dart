// lib/services/connectivity.dart
//
// پشکنینی ئینتەرنێت بە connectivity_plus + DNS probe.
// ئەپەکە لە کاتی دەستپێکردن و لە هەر گۆڕانکارییەکی تۆڕدا دەزانێت ئینتەرنێت هەیە یان نا.
import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';

import 'offline_cache.dart';

class AppConnectivity {
  AppConnectivity._();

  static final ValueNotifier<bool> online = ValueNotifier(true);
  static StreamSubscription<List<ConnectivityResult>>? _sub;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      final r = await Connectivity().checkConnectivity();
      _update(r);
      _sub = Connectivity().onConnectivityChanged.listen(_update);
    } catch (_) {}
  }

  static void dispose() {
    _sub?.cancel();
    _sub = null;
  }

  static void _update(List<ConnectivityResult> results) {
    final connected = results.any((r) => r != ConnectivityResult.none);
    if (connected && !online.value) {
      _verifyThenOnline();
    } else if (!connected) {
      online.value = false;
      OfflineCache.offline.value = true;
    }
  }

  static Future<void> _verifyThenOnline() async {
    try {
      final r = await InternetAddress.lookup('dns.google').timeout(const Duration(seconds: 3));
      if (r.isNotEmpty && r[0].rawAddress.isNotEmpty) {
        online.value = true;
        OfflineCache.offline.value = false;
      }
    } catch (_) {
      online.value = false;
    }
  }
}
