// lib/screens/home_gate.dart
//
// بەپێی دۆخی بەکارهێنەر شاشەی گونجاو دەکاتەوە:
// نەچووەتە ژوورەوە ← چوونەژوورەوە؛ چاوەڕوان ← «چاوەڕێی ئەدمین بکە»؛
// چاودێر ← لیستی ئامادەنەبوون؛ ئەدمین ← پانێڵی ئەدمین.
import 'dart:async';

import 'package:flutter/material.dart';

import '../theme.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../services/account_requests.dart';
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

  /// دۆخی سپلاش و کەمترین ماوەی پیشاندانی (تەنها یەکەم جار)
  String _status = 'ئامادەکردن...';
  bool _firstLoad = true;

  void _setStatus(String s) {
    if (mounted && _status != s) setState(() => _status = s);
  }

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
    final minShow = _firstLoad ? Future<void>.delayed(const Duration(milliseconds: 1800)) : Future<void>.value();
    _firstLoad = false;
    try {
      _setStatus('پەیوەندی بە سێرڤەر...');
      final me = AuthService.signedIn ? await AttendanceService.me() : null;
      String? problem;
      if (me != null) {
        _setStatus('بارکردنی زانیارییەکان...');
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
      _setStatus('ئامادەیە');
      await minShow;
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
    if (_loading) return SplashView(status: _status);
    if (!AuthService.signedIn) return const LoginScreen();
    final me = _me;
    if (_error || me == null) {
      return _Waiting(
        icon: Icons.wifi_off_rounded,
        text: 'نەتوانرا زانیارییەکانت بار بکرێن.\nئینتەرنێت بپشکنە.',
        onRefresh: _load,
      );
    }
    if (_deviceProblem == 'other_device') return _DeviceLocked(onRefresh: _load);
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

/// 📱 ئەکاونتەکە بە مۆبایلێکی ترەوە بەستراوە: کرێکار لێرەوە داوای ڕێگەپێدان لە ئەدمین دەکات
class _DeviceLocked extends StatefulWidget {
  const _DeviceLocked({required this.onRefresh});

  final VoidCallback onRefresh;

  @override
  State<_DeviceLocked> createState() => _DeviceLockedState();
}

class _DeviceLockedState extends State<_DeviceLocked> {
  DateTime? _sentAt;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    DeviceRequest.mine().then((v) {
      if (mounted) setState(() => _sentAt = v);
    }).catchError((Object _) {});
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      final r = await DeviceRequest.send();
      if (!mounted) return;
      if (r == 'ok') {
        setState(() => _sentAt = DateTime.now());
      } else if (r == 'not_bound') {
        widget.onRefresh(); // پێشتر ڕێگەی پێدراوە
      } else {
        attSnack(context, 'داواکارییەکە نەنێردرا', ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'داواکارییەکە نەنێردرا'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final sent = _sentAt;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(28),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Icon(Icons.phonelink_lock_rounded, size: 64, color: attGreen),
                const SizedBox(height: 16),
                const Text(
                  'ئەم ئەکاونتە بە مۆبایلێکی ترەوە بەستراوە و تەنها لەوێ دەکرێتەوە.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Text(
                  sent == null
                      ? 'ئەگەر مۆبایلەکەت گۆڕیوە، دوگمەی خوارەوە دابگرە. داواکارییەکەت دەچێتە لای بەڕێوەبەر.'
                      : 'کاتێک بەڕێوەبەر ڕێگەی پێدایت، «نوێکردنەوە» دابگرە.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 14.5, color: Colors.grey.shade700),
                ),
                const SizedBox(height: 22),
                if (sent != null)
                  Container(
                    key: const ValueKey('device-request-sent'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: attGreen.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: attGreen.withValues(alpha: 0.3)),
                    ),
                    child: Column(children: [
                      const Icon(Icons.mark_email_read_rounded, color: attGreen, size: 30),
                      const SizedBox(height: 6),
                      const Text('داواکارییەکەت نێردرا ✅',
                          style: TextStyle(color: attGreen, fontSize: 16, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('${AttendanceService.dmy(sent)} • ${attClock(sent)}',
                          style: TextStyle(color: Colors.grey.shade700)),
                    ]),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('device-request'),
                      style: FilledButton.styleFrom(
                        backgroundColor: attGreen,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      ),
                      onPressed: _busy ? null : _send,
                      icon: _busy
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_to_mobile_rounded),
                      label: const Text('داوای ڕێگەپێدان لە بەڕێوەبەر',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: widget.onRefresh,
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
/// 🌿 سپلاش (وەک ڕێبەری کەلار): لۆگۆ بە گەورەبوون و دەرکەوتن، ناوی ئەپ، و دۆخی بارکردن
class SplashView extends StatefulWidget {
  const SplashView({super.key, this.status = 'ئامادەکردن...'});

  final String status;

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200))
    ..forward();
  late final Animation<double> _logo = CurvedAnimation(parent: _c, curve: const Interval(0, 0.7, curve: Curves.easeOutBack));
  late final Animation<double> _fade = CurvedAnimation(parent: _c, curve: const Interval(0, 0.5, curve: Curves.easeOut));
  late final Animation<double> _text = CurvedAnimation(parent: _c, curve: const Interval(0.35, 1, curve: Curves.easeOut));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF14503A), Color(0xFF0B3326), Color(0xFF06221A)], // هەمان سەوزی لۆگۆ زێڕینەکە
            ),
          ),
          child: SizedBox.expand(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
              FadeTransition(
                opacity: _fade,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.5, end: 1).animate(_logo),
                  child: DecoratedBox(
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(color: Color(0x80000000), blurRadius: 36, offset: Offset(0, 16)),
                        BoxShadow(color: Color(0x33D9B45A), blurRadius: 50, spreadRadius: 4), // درەوشانەوەی زێڕین
                      ],
                    ),
                    child: AppEmblem(splash: true, size: MediaQuery.sizeOf(context).shortestSide < 400 ? 230 : 270),
                  ),
                ),
              ),
              const SizedBox(height: 40),
              FadeTransition(
                opacity: _text,
                child: SlideTransition(
                  position: Tween(begin: const Offset(0, 0.4), end: Offset.zero).animate(_text),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 32),
                    child: Text('سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontFamily: AppTheme.display, fontSize: 20, fontWeight: FontWeight.w700,
                            height: 1.6, color: Color(0xFFE9D9A6))),
                  ),
                ),
              ),
              const SizedBox(height: 64),
              FadeTransition(
                opacity: _text,
                child: Column(children: [
                  const SizedBox(
                    width: 24,
                    height: 24,
                    child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white),
                  ),
                  const SizedBox(height: 14),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 250),
                    child: Text(widget.status,
                        key: ValueKey(widget.status), style: const TextStyle(fontSize: 14.5, color: Color(0xB3FFFFFF))),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      );
}
