// lib/screens/home_gate.dart
//
// بەپێی دۆخی بەکارهێنەر شاشەی گونجاو دەکاتەوە:
// نەچووەتە ژوورەوە ← چوونەژوورەوە؛ چاوەڕوان ← «چاوەڕێی ئەدمین بکە»؛
// چاودێر ← لیستی ئامادەنەبوون؛ ئەدمین ← پانێڵی ئەدمین.
import 'dart:async';
import 'dart:math' as math;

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

class _SplashViewState extends State<SplashView> with TickerProviderStateMixin {
  // 🎬 جوڵەی سەرەتا (یەکجار): بازنەی زێڕین خۆی دەکێشێت ← نیشانە لە خوارەوە بەرز دەبێتەوە
  // ← تیشکێکی زێڕین بەسەریدا تێدەپەڕێت ← تێکست دەردەکەوێت.
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400));
  // 🌬 دوای ئەوە: درەوشانەوەیەکی هێواش و خاڵەکانی بارکردن (بەردەوام)
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  Animation<double> _iv(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: c));
  late final _ring = _iv(0.0, 0.42, Curves.easeInOutCubic);
  late final _rise = _iv(0.18, 0.62, Curves.easeOutBack);
  late final _fade = _iv(0.18, 0.42);
  late final _shine = _iv(0.58, 0.86, Curves.easeInOut);
  late final _title = _iv(0.68, 0.92);
  late final _status = _iv(0.82, 1.0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (MediaQuery.of(context).disableAnimations) {
        _c.value = 1; // کەسێک جوڵەی کوژاندووەتەوە
      } else {
        _c.forward();
      }
      _loop.repeat();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _loop.dispose();
    super.dispose();
  }

  static const _gold = Color(0xFFD9B45A);
  static const _goldSoft = Color(0xFFE9D9A6);

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).shortestSide < 400 ? 230.0 : 270.0;
    return Scaffold(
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
            SizedBox(
              width: size + 56,
              height: size + 56,
              child: AnimatedBuilder(
                animation: Listenable.merge([_c, _loop]),
                builder: (context, child) {
                  // درەوشانەوە دوای تەواوبوونی جوڵەی سەرەتا
                  final breathe = _c.isCompleted ? (1 - (2 * _loop.value - 1).abs()) : 0.0;
                  return Stack(alignment: Alignment.center, children: [
                    // هالەی زێڕین
                    Container(
                      width: size,
                      height: size,
                      decoration: BoxDecoration(shape: BoxShape.circle, boxShadow: [
                        BoxShadow(
                          color: _gold.withValues(alpha: (0.30 + 0.12 * breathe) * _fade.value),
                          blurRadius: 50 + 20 * breathe,
                          spreadRadius: 4 + 6 * breathe,
                        ),
                      ]),
                    ),
                    // بازنەی زێڕین کە خۆی دەکێشێت
                    CustomPaint(
                      size: Size.square(size + 40),
                      painter: _RingPainter(progress: _ring.value, color: _gold),
                    ),
                    // نیشانەکە: لە خوارەوە بەرز دەبێتەوە
                    Opacity(
                      opacity: _fade.value,
                      child: Transform.translate(
                        offset: Offset(0, 60 * (1 - _rise.value)),
                        child: Transform.scale(
                          scale: 0.72 + 0.28 * _rise.value,
                          child: Stack(children: [
                            child!,
                            // تیشکی زێڕین بەسەر نیشانەکەدا
                            if (_shine.value > 0 && _shine.value < 1)
                              ClipOval(
                                child: SizedBox(
                                  width: size,
                                  height: size,
                                  child: FractionalTranslation(
                                    translation: Offset(-1.2 + 2.4 * _shine.value, 0),
                                    child: Transform.rotate(
                                      angle: -0.45,
                                      child: const DecoratedBox(
                                        decoration: BoxDecoration(
                                          gradient: LinearGradient(colors: [
                                            Color(0x00FFF6D8),
                                            Color(0x66FFF6D8),
                                            Color(0x00FFF6D8),
                                          ], stops: [0.35, 0.5, 0.65]),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ]);
                },
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 36, offset: Offset(0, 16))],
                  ),
                  child: AppEmblem(splash: true, size: size),
                ),
              ),
            ),
            const SizedBox(height: 26),
            FadeTransition(
              opacity: _title,
              child: SlideTransition(
                position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(_title),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32),
                  child: Text('سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontFamily: AppTheme.display, fontSize: 20, fontWeight: FontWeight.w700,
                          height: 1.6, color: _goldSoft)),
                ),
              ),
            ),
            const SizedBox(height: 56),
            FadeTransition(
              opacity: _status,
              child: Column(children: [
                AnimatedBuilder(
                  animation: _loop,
                  builder: (context, _) => Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < 3; i++)
                      Builder(builder: (context) {
                        // سێ خاڵی زێڕین کە بە نۆرە بەرز دەبنەوە
                        final t = ((_loop.value - i * 0.15) % 1.0);
                        final up = t < 0.4 ? (1 - ((t / 0.4) * 2 - 1).abs()) : 0.0;
                        return Container(
                          margin: const EdgeInsets.symmetric(horizontal: 4),
                          transform: Matrix4.translationValues(0, -7 * up, 0),
                          width: 8,
                          height: 8,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color.lerp(const Color(0x66D9B45A), _goldSoft, up),
                          ),
                        );
                      }),
                  ]),
                ),
                const SizedBox(height: 16),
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
}

/// بازنەیەکی زێڕین کە لە سەرەوە دەست پێدەکات و بە دەوری نیشانەکەدا خۆی دەکێشێت
class _RingPainter extends CustomPainter {
  _RingPainter({required this.progress, required this.color});

  final double progress;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0) return;
    final rect = Offset.zero & size;
    final r = rect.deflate(3);
    final sweep = 2 * math.pi * progress;
    canvas.drawArc(
      r,
      -math.pi / 2,
      sweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: 0.85),
    );
    // خاڵێکی ڕووناک لە سەری هێڵەکە
    if (progress < 1) {
      final a = -math.pi / 2 + sweep;
      final c = r.center + Offset(math.cos(a), math.sin(a)) * (r.width / 2);
      canvas.drawCircle(c, 6, Paint()..color = const Color(0x55FFF6D8)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6));
      canvas.drawCircle(c, 2.6, Paint()..color = const Color(0xFFFFF6D8));
    }
  }

  @override
  bool shouldRepaint(_RingPainter old) => old.progress != progress;
}
