// lib/screens/home_gate.dart
//
// بەپێی دۆخی بەکارهێنەر شاشەی گونجاو دەکاتەوە:
// نەچووەتە ژوورەوە ← چوونەژوورەوە؛ چاوەڕوان ← «چاوەڕێی ئەدمین بکە»؛
// چاودێر ← لیستی ئامادەنەبوون؛ ئەدمین ← پانێڵی ئەدمین.
import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/admin_tools.dart';
import '../services/attendance_service.dart';
import '../services/offline_cache.dart';
import '../services/auth_service.dart';
import '../services/device_id.dart';
import '../services/features.dart';
import '../services/server_clock.dart';
import 'admin/admin_screen.dart';
import 'attendance_screen.dart';
import 'attendance_widgets.dart';
import 'login_screen.dart';
import 'worker/worker_home.dart';

class HomeGate extends StatefulWidget {
  const HomeGate({super.key});

  @override
  State<HomeGate> createState() => _HomeGateState();
}

class _HomeGateState extends State<HomeGate> {
  StreamSubscription<AuthState>? _sub;
  AppUser? _me;
  bool _loading = true;
  bool _error = false;

  /// 'other_device' | 'device_taken' ئەگەر ئەم مۆبایلە ڕێگەپێدراو نەبێت
  String? _deviceProblem;

  @override
  void initState() {
    super.initState();
    _sub = AuthService.changes.listen((s) {
      // دووبارە پشکنینی پاسۆرد (هەمان بەکارهێنەر) شاشەکە بار ناکاتەوە
      if (s.event == AuthChangeEvent.signedIn && s.session?.user.id == _me?.id) return;
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.signedOut) _load();
    });
    _load();
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = false;
    });
    try {
      final me = AuthService.signedIn ? await AttendanceService.me() : null;
      String? problem;
      if (me != null) {
        await ServerClock.sync();
        final f = await FeatureService.load();
        if (me.isWorker && f.deviceLock) {
          try {
            final r = await AttendanceService.bindDevice(await DeviceId.get());
            if (r == 'other_device' || r == 'device_taken') problem = r;
          } catch (e) {
            // بێ ئینتەرنێت: پشکنینی مۆبایل دواتر دەکرێت (سێرڤەر خۆی هەر ڕێگری دەکات)
            if (!isNetworkError(e)) rethrow;
          }
        }
      }
      if (mounted) {
        setState(() {
          _me = me;
          _deviceProblem = problem;
        });
      }
    } catch (e) {
      debugPrint('⚠️ me: $e');
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const SplashView();
    if (!AuthService.signedIn) return const LoginScreen();
    final me = _me;
    if (_error || me == null) {
      return _Waiting(
        icon: Icons.wifi_off_rounded,
        text: 'نەتوانرا زانیارییەکانت بار بکرێن.\nئینتەرنێت بپشکنە.',
        onRefresh: _load,
      );
    }
    if (_deviceProblem != null) {
      return _Waiting(
        icon: Icons.phonelink_lock_rounded,
        text: _deviceProblem == 'other_device'
            ? 'ئەم ئەکاونتە بە مۆبایلێکی ترەوە بەستراوە و تەنها لەوێ دەکرێتەوە.\n\n'
                'ئەگەر مۆبایلەکەت گۆڕیوە، بە بەڕێوەبەر بڵێ ڕێگە بە مۆبایلە نوێیەکەت بدات.'
            : 'ئەم مۆبایلە پێشتر بۆ ئەکاونتی کرێکارێکی تر بەکارهاتووە.\n\n'
                'هەر کرێکارێک دەبێت لەسەر مۆبایلی خۆی بچێتە ژوورەوە.',
        onRefresh: _load,
      );
    }
    // وەشانی نوێی ئەپ؟ (تەنها ئەندرۆید، یەکجار لە هەر کردنەوەیەک)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) UpdateService.checkAndPrompt(context);
    });
    if (me.isAdmin) return const AdminAttendanceScreen();
    if (me.isSupervisor && me.teams.isNotEmpty) return AttendanceScreen(staffId: me.staffId, me: me);
    if (me.isWorker) return WorkerHome(me: me, onRefresh: _load);
    return _Waiting(
      icon: Icons.hourglass_top_rounded,
      text: 'سڵاو ${me.label} 👋\n\nئەکاونتەکەت دروست کرا.\n'
          'چاوەڕێ بکە تا بەڕێوەبەر ئەکاونتەکەت چالاک بکات، پاشان «نوێکردنەوە» دابگرە.',
      onRefresh: _load,
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({required this.icon, required this.text, required this.onRefresh});

  final IconData icon;
  final String text;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 64, color: attGreen),
                const SizedBox(height: 16),
                Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600)),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: attGreen),
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('نوێکردنەوە'),
                ),
                TextButton(onPressed: AuthService.signOut, child: const Text('چوونەدەرەوە')),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// 🌿 شاشەی کردنەوە: گرادیەنتی سەوز، لۆگۆ، ناوی ئەپ (وەک ڕێبەری کەلار)
class SplashView extends StatelessWidget {
  const SplashView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF064A26), Color(0xFF0A7C3E), Color(0xFF12994F)],
            ),
          ),
          child: SizedBox.expand(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              Container(
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFF7BE0A6), width: 4),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 30, offset: Offset(0, 12))],
                ),
                child: const AppLogo(size: 190),
              ),
              const SizedBox(height: 34),
              const Text('ئامادەبوونی کرێکاران',
                  style: TextStyle(
                      fontFamily: AppTheme.display, fontSize: 30, fontWeight: FontWeight.w800, color: Colors.white)),
              const SizedBox(height: 8),
              const Text('ژینگەپارێزی کەلار', style: TextStyle(fontSize: 16, color: Color(0xCCFFFFFF))),
              const SizedBox(height: 56),
              const SizedBox(
                width: 26,
                height: 26,
                child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
              ),
            ]),
          ),
        ),
      );
}
