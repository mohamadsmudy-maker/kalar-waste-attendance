// lib/services/prefetch.dart
//
// پێشخستنی زانیارییە گرنگەکان بۆ کاتی بێ ئینتەرنێت.
// لە کاتی چوونەژوورەوە و کاتێک ئینتەرنێت گەڕایەوە بانگ دەکرێت.
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart';
import 'offline_cache.dart';

class Prefetch {
  Prefetch._();

  static bool _running = false;

  static Future<void> run() async {
    if (_running) return;
    _running = true;
    try {
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;
      if (user == null) return;

      final calls = <Future>[];

      calls.add(_safe(() => AttendanceService.myToday()));
      calls.add(_safe(() => AttendanceService.mySupervisors()));
      calls.add(_safe(() => AttendanceService.myTeams()));
      calls.add(_safe(() => AttendanceService.shifts()));
      calls.add(_safe(() => AttendanceService.myNotices()));
      calls.add(_safe(() => OfflineCache.fetch('me', () => db.rpc('my_profile'))));
      calls.add(_safe(() => OfflineCache.fetch('my_announcements', () => db.rpc('my_announcements'))));
      calls.add(_safe(() => OfflineCache.fetch('notices_on', () => db.rpc('notices_on'))));

      await Future.wait(calls);
      debugPrint('✅ prefetch: ${calls.length} RPCs cached');
    } finally {
      _running = false;
    }
  }

  static Future<void> _safe(Future<void> Function() fn) async {
    try {
      await fn().timeout(const Duration(seconds: 10));
    } catch (e) {
      debugPrint('⚠️ prefetch: $e');
    }
  }
}
