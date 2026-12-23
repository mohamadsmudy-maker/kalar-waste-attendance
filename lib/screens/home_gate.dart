// lib/screens/home_gate.dart
//
// بەپێی دۆخی بەکارهێنەر شاشەی گونجاو دەکاتەوە:
// نەچووەتە ژوورەوە ← چوونەژوورەوە؛ چاوەڕوان ← «چاوەڕێی سەرپەرشتیار بکە»؛
// چاودێر ← لیستی ئامادەنەبوون؛ سەرپەرشتیار ← پانێڵی سەرپەرشتیار.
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
import '../services/mfa_service.dart';
import 'admin/admin_security.dart';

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

  /// 🔐 2FA چالاکە و هێشتا کۆدەکە نەنووسراوە
  bool _mfa = false;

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
    // جوڵەی سپلاش ٢.٦ چرکەیە؛ ١.٥ چرکەی تر لە کۆتایی دەمێنێتەوە
    final minShow = _firstLoad ? Future<void>.delayed(const Duration(milliseconds: 4100)) : Future<void>.value();
    _firstLoad = false;
    try {
      _setStatus('پەیوەندی بە سێرڤەر...');
      if (AuthService.signedIn && Mfa.needsCode()) {
        await minShow;
        if (mounted) setState(() => _mfa = true);
        return;
      }
      _mfa = false;
      final me = AuthService.signedIn ? await AttendanceService.me() : null;
      String? problem;
      if (me != null) {
        _setStatus('بارکردنی زانیارییەکان...');
        await ServerClock.sync();
        final f = await FeatureService.load();
        if (me.isWorker && f.deviceLock) {
          try {
            final r = await AttendanceService.bindDevice(await DeviceId.get()).timeout(const Duration(seconds: 8));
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

  // 🎬 کاتێک بارکردن تەواو دەبێت، سپلاش بە نەرمی کاڵ دەبێتەوە و ئەپەکە دەردەکەوێت
  @override
  Widget build(BuildContext context) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 420),
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        transitionBuilder: (child, a) => FadeTransition(
          opacity: a,
          child: ScaleTransition(scale: Tween<double>(begin: 0.98, end: 1).animate(a), child: child),
        ),
        child: KeyedSubtree(key: ValueKey(_loading), child: _body(context)),
      );

  Widget _body(BuildContext context) {
    if (_loading) return SplashView(status: _status);
    if (!AuthService.signedIn) return const LoginScreen();
    if (_mfa) return MfaCodeScreen(onDone: _load);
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
    if (me.isAdmin) return const IdleSignOut(child: AdminAttendanceScreen());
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
                Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w600)),
                const SizedBox(height: 24),
                FilledButton.icon(
                  style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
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

/// 📱 ئەکاونتەکە بە مۆبایلێکی ترەوە بەستراوە: کرێکار لێرەوە داوای ڕێگەپێدان لە سەرپەرشتیار دەکات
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
                Icon(Icons.phonelink_lock_rounded, size: 64, color: attGreen),
                const SizedBox(height: 16),
                const Text(
                  'ئەم ئەکاونتە بە مۆبایلێکی ترەوە بەستراوە و تەنها لەوێ دەکرێتەوە.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 10),
                Text(
                  sent == null
                      ? 'ئەگەر مۆبایلەکەت گۆڕیوە، دوگمەی خوارەوە دابگرە. داواکارییەکەت دەچێتە لای بەڕێوەبەر.'
                      : 'کاتێک بەڕێوەبەر ڕێگەی پێدایت، «نوێکردنەوە» دابگرە.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: AppText.md, color: AppColors.muted),
                ),
                const SizedBox(height: 22),
                if (sent != null)
                  Container(
                    key: const ValueKey('device-request-sent'),
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: attGreen.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: attGreen.withValues(alpha: 0.3)),
                    ),
                    child: Column(children: [
                      Icon(Icons.mark_email_read_rounded, color: attGreen, size: 30),
                      const SizedBox(height: 6),
                      Text('داواکارییەکەت نێردرا ✅',
                          style: TextStyle(color: attGreen, fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text('${AttendanceService.dmy(sent)} • ${attClock(sent)}',
                          style: TextStyle(color: AppColors.muted)),
                    ]),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const ValueKey('device-request'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.fill(attGreen),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _busy ? null : _send,
                      icon: _busy
                          ? const SizedBox(
                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                          : const Icon(Icons.send_to_mobile_rounded),
                      label: const Text('داوای ڕێگەپێدان لە بەڕێوەبەر',
                          style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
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
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  // ✨ تۆزی زێڕین کە بە هێواشی بەرز دەبێتەوە
  late final AnimationController _dust = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  // 🌬 دوای ئەوە: درەوشانەوەیەکی هێواش و خاڵەکانی بارکردن (بەردەوام)
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  Animation<double> _iv(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: c));
  // 🌅 بەرەبەیان: ڕووناکییەکی زێڕین لە پشت نیشانەکەوە هەڵدێت
  late final _dawn = _iv(0.0, 0.55, Curves.easeOutCubic);
  late final _ring = _iv(0.08, 0.5, Curves.easeInOutCubic);
  // نیشانەکە لە ناوەڕاستی شاشەوە (هەمان شوێنی سپلاشی مۆبایل) بەرز دەبێتەوە بۆ شوێنی خۆی
  late final _lift = _iv(0.3, 0.72, Curves.easeInOutCubic);
    late final _shine = _iv(0.6, 0.86, Curves.easeInOut);
  late final _title = _iv(0.66, 0.9);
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
      _dust.repeat();
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _loop.dispose();
    _dust.dispose();
    super.dispose();
  }

  static const _gold = AppColors.gold;
  static const _goldSoft = AppColors.goldSoft;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context).shortestSide < 400 ? 230.0 : 270.0;
    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.emblemMid, AppColors.brandDeep, Color(0xFF06221A)], // هەمان سەوزی لۆگۆ زێڕینەکە
          ),
        ),
        child: Stack(fit: StackFit.expand, children: [
          // ✨ تۆزی زێڕین
          IgnorePointer(
            child: AnimatedBuilder(
              animation: Listenable.merge([_dust, _title]),
              builder: (context, _) => CustomPaint(painter: _DustPainter(t: _dust.value, opacity: _title.value)),
            ),
          ),
          Column(mainAxisAlignment: MainAxisAlignment.center, children: [
            SizedBox(
              width: size + 56,
              height: size + 56,
              child: AnimatedBuilder(
                animation: Listenable.merge([_c, _loop]),
                builder: (context, child) {
                  // درەوشانەوە دوای تەواوبوونی جوڵەی سەرەتا
                  final breathe = _c.isCompleted ? (1 - (2 * _loop.value - 1).abs()) : 0.0;
                  // نیشانەکە سەرەتا لە ناوەڕاستی شاشەیە، وەک سپلاشی مۆبایل؛ دواتر بەرز دەبێتەوە
                  final dy = 101 * (1 - _lift.value); // نیوەی بەرزیی تێکست و بارکردنی خوارەوە
                  return Transform.translate(
                    offset: Offset(0, dy),
                    child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                    // 🌅 ڕووناکیی بەرەبەیان لە پشت نیشانەکە
                    Transform.translate(
                      offset: Offset(0, 40 * (1 - _dawn.value)),
                      child: Container(
                        width: (size + 160) * (0.6 + 0.4 * _dawn.value),
                        height: (size + 160) * (0.6 + 0.4 * _dawn.value),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: RadialGradient(colors: [
                            const Color(0xFFE9C46A).withValues(alpha: (0.34 + 0.10 * breathe) * _dawn.value),
                            const Color(0xFFE9C46A).withValues(alpha: 0.10 * _dawn.value),
                            const Color(0x00E9C46A),
                          ], stops: const [0.0, 0.5, 1.0]),
                        ),
                      ),
                    ),
                    // بازنەی زێڕین کە خۆی دەکێشێت
                    CustomPaint(
                      size: Size.square(size + 40),
                      painter: _RingPainter(progress: _ring.value, color: _gold),
                    ),
                    // نیشانەکە: لە خوارەوە بەرز دەبێتەوە
                    // سپلاشی مۆبایل لۆگۆکە بە ١٨٠ پیکسڵ پیشان دەدات؛ لێرەوە گەورە دەبێت
                    Transform.scale(
                          scale: (180 / size) + (1 - 180 / size) * _lift.value,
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
                  ]),
                  );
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
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 32),
                  child: Text('سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w700,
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
                      key: ValueKey(widget.status), style: const TextStyle(fontSize: AppText.md, color: Color(0xB3FFFFFF))),
                ),
              ]),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// ✨ چەند تۆزێکی زێڕینی بچووک کە بە هێواشی بەرز دەبنەوە (ژمارەکان جێگیرن، هەڕەمەکی نین)
class _DustPainter extends CustomPainter {
  _DustPainter({required this.t, required this.opacity});

  final double t;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final paint = Paint();
    for (var i = 0; i < 22; i++) {
      final x = ((i * 0.6180339) % 1.0);
      final speed = 0.6 + (i * 37 % 10) / 14;
      final phase = (i * 0.137) % 1.0;
      final y = 1.08 - ((t * speed + phase) % 1.0) * 1.16;
      final r = 0.8 + (i * 53 % 7) / 4;
      final sway = math.sin((t * 2 * math.pi * speed) + i) * 10;
      // لە خوارەوە و سەرەوە کاڵ دەبێتەوە
      final edge = (1 - ((y - 0.5).abs() * 2)).clamp(0.0, 1.0);
      final a = (0.2 + (i % 4) * 0.1) * edge * opacity;
      paint.color = const Color(0xFFF1DC9A).withValues(alpha: a);
      canvas.drawCircle(Offset(x * size.width + sway, y * size.height), r, paint);
    }
  }

  @override
  bool shouldRepaint(_DustPainter old) => old.t != t || old.opacity != opacity;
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
