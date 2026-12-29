// lib/screens/home_gate.dart
//
// بەپێی دۆخی بەکارهێنەر شاشەی گونجاو دەکاتەوە:
// نەچووەتە ژوورەوە ← چوونەژوورەوە؛ چاوەڕوان ← «چاوەڕێی سەرپەرشتیار بکە»؛
// چاودێر ← لیستی ئامادەنەبوون؛ سەرپەرشتیار ← پانێڵی سەرپەرشتیار.
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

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
import '../services/prefetch.dart';
import '../services/server_clock.dart';
import '../widgets/splash_emblem.dart';
import 'admin/admin_screen.dart';
import 'attendance_screen.dart';
import 'attendance_widgets.dart';
import 'login_screen.dart';
import 'worker/worker_home.dart';
import '../services/mfa_service.dart';
import 'admin/admin_security.dart';

class HomeGate extends StatefulWidget {
  const HomeGate({super.key});

  /// ئەپەکە دوای ئەم ماوەیە هاتەوە پێشەوە: پرۆفایل و سویچەکان نوێ دەکرێنەوە
  @visibleForTesting
  static Duration renewAfter = const Duration(minutes: 10);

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
  bool _intro = true;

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
      // چووە دەرەوە: ئەو پەڕانەی لەسەر ئەمەن دادەخرێن، تا چوونەژوورەوە دەربکەوێت
      if (s.event == AuthChangeEvent.signedOut && mounted) {
        Navigator.of(context, rootNavigator: true).popUntil((r) => r.isFirst);
      }
      if (s.event == AuthChangeEvent.signedIn || s.event == AuthChangeEvent.signedOut) _load();
    });
    _life = AppLifecycleListener(onResume: () {
      final at = _shownAt;
      if (at != null && DateTime.now().difference(at) >= HomeGate.renewAfter) unawaited(_renew());
    });
    _load();
  }

  /// ئەپەکە بە «گەڕانەوە» داناخرێت (بڕوانە MainActivity) و دەکرێت چەند ڕۆژ لە پشتەوە بمێنێتەوە:
  /// کە هاتەوە پێشەوە، کاتی کار و سویچەکان و تیمەکان نوێ دەبنەوە — بێ سپلاش و لە شوێنی خۆی
  late final AppLifecycleListener _life;
  DateTime? _shownAt;
  bool _renewing = false;

  Future<void> _renew() async {
    if (_renewing || _loading || _mfa || _me == null || !AuthService.signedIn) return;
    _renewing = true;
    final turn = _turn;
    try {
      final (me, problem) = await _ask();
      if (me != null && turn == _turn && !_loading) _show(me, problem);
    } catch (e) {
      debugPrint('⚠️ renew: $e'); // بێ ئینتەرنێت: ئەوەی هەیە دەمێنێتەوە
    } finally {
      _renewing = false;
    }
  }

  @override
  void dispose() {
    _life.dispose();
    _sub?.cancel();
    super.dispose();
  }

  /// ژمارەی ئەم بارکردنە: وەڵامی درەنگی بارکردنێکی کۆنتر پشتگوێ دەخرێت
  int _turn = 0;

  /// لە سێرڤەر: پرۆفایل، کاتژمێر، سویچەکان و بەستنەوەی مۆبایل → (پرۆفایل، گیروگرفتی مۆبایل)
  Future<(AppUser?, String?)> _ask() async {
    final me = AuthService.signedIn ? await AttendanceService.me() : null;
    if (me == null) return (null, null);
    _setStatus('بارکردنی زانیارییەکان...');
    final (_, f) = await (ServerClock.sync(), FeatureService.load()).wait;
    if (!me.isWorker || !f.deviceLock) return (me, null);
    try {
      final r = await AttendanceService.bindDevice(await DeviceId.get()).timeout(const Duration(seconds: 8));
      return (me, r == 'other_device' || r == 'device_taken' ? r : null);
    } catch (e) {
      // بێ ئینتەرنێت: پشکنینی مۆبایل دواتر دەکرێت (سێرڤەر خۆی هەر ڕێگری دەکات)
      if (!isNetworkError(e)) rethrow;
      return (me, null);
    }
  }

  /// پرۆفایل و سویچەکانی جاری پێشوو (null = یەکەم جارە لەم مۆبایلە)
  Future<AppUser?> _savedProfile() async {
    if (!AuthService.signedIn) return null;
    final me = await AttendanceService.savedMe();
    return me != null && await FeatureService.restore() ? me : null;
  }

  void _show(AppUser? me, String? problem) {
    _shownAt = DateTime.now();
    Prefetch.me = me;
    unawaited(Prefetch.run());
    if (!mounted) return;
    setState(() {
      _me = me;
      _deviceProblem = problem;
    });
  }

  Future<void> _load() async {
    final turn = ++_turn, first = _firstLoad;
    setState(() {
      _loading = true;
      _error = false;
    });
    // جوڵەی سپلاش ٣.٧ چرکەیە؛ ئەوەی دەمێنێتەوە بۆ بینینی لۆگۆ تەواوەکەیە
    _intro = _firstLoad;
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
      final asked = _ask()..ignore(); // هەڵەکەی لە خوارەوە دەگیرێت
      // ⚡ لەگەڵ کۆتایی سپلاش بە دوایین پرۆفایل دەکرێتەوە و چاوەڕێی سێرڤەر ناکات.
      // وەڵامەکە کە گەیشت، شاشەکە لە شوێنی خۆی نوێ دەبێتەوە.
      final saved = first ? await _savedProfile() : null;
      if (saved == null) {
        final (me, problem) = await asked;
        _setStatus('ئامادەیە');
        await minShow;
        if (turn == _turn) _show(me, problem);
        return;
      }
      (AppUser?, String?)? answer;
      final answered = asked.then<void>((r) => answer = r, onError: (Object e) => debugPrint('⚠️ me: $e'));
      await Future.any([answered, minShow]);
      _setStatus('ئامادەیە');
      await minShow;
      if (turn != _turn) return;
      if (answer case final r?) {
        _show(r.$1, r.$2);
      } else {
        _show(saved, null);
        unawaited(answered.then((_) {
          if (answer case final r? when turn == _turn) _show(r.$1, r.$2);
        }));
      }
    } catch (e) {
      debugPrint('⚠️ me: $e');
      // پێشتر کراوەتەوە: با هەر لە شوێنی خۆی بێت
      if (isNetworkError(e) && AuthService.signedIn && _me != null) {
        OfflineCache.offline.value = true;
        if (mounted) setState(() => _loading = false);
        return;
      }
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted && turn == _turn) setState(() => _loading = false);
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
    if (_loading) return SplashView(status: _status, intro: _intro);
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
    if (me.isAdmin) return IdleSignOut(child: AdminAttendanceScreen(me: me));
    if (me.isSupervisor && me.teams.isNotEmpty) return AttendanceScreen(staffId: me.staffId, me: me);
    if (me.isWorker) return WorkerHome(me: me, onRefresh: _load, onRenew: _renew);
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
    // 📱 مۆبایلی نوێ کەس بە ئامادەنەبوو ناژمێرێت، ئەگەر لە کاتی خۆیدا داوای کردبێت: چاودێر تۆماری دەکات
    final wait = FeatureService.current.value.newPhoneWait;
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
                      : 'کاتێک بەڕێوەبەر ڕێگەی پێدایت، «نوێکردنەوە» دابگرە.'
                          '${wait ? '\nئەگەر ئێستا کاتی کارە، بچۆ لای چاودێرەکەت با ئامادەبوونت تۆمار بکات.' : ''}',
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

/// 🌿 سپلاش: لۆگۆکە پارچە بە پارچە دروست دەبێت ([SplashEmblem])، ئینجا ناوی سیستەمەکە؛
/// دۆخی بارکردن لە سەرەتاوە لە خوارەوە دیارە
class SplashView extends StatefulWidget {
  const SplashView({super.key, this.status = 'ئامادەکردن...', this.intro = true});

  final String status;

  /// جوڵەی دروستبوون (تەنها لە کردنەوەی ئەپەکەدا). false ← لۆگۆکە یەکسەر تەواوە
  final bool intro;

  @override
  State<SplashView> createState() => _SplashViewState();
}

class _SplashViewState extends State<SplashView> with TickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 3700));
  // ✨ تۆز و پریشکی هێواش (بەردەوام)
  late final AnimationController _dust = AnimationController(vsync: this, duration: const Duration(seconds: 12));
  // خاڵەکانی بارکردن (بەردەوام)
  late final AnimationController _loop = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));

  Animation<double> _iv(double a, double b, [Curve c = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(a, b, curve: c));
  late final _title = _iv(0.72, 0.92);
  late final _status = _iv(0.0, 0.12);

  ui.Image? _sheet;
  bool _noSheet = false;

  @override
  void initState() {
    super.initState();
    _loop.repeat();
    _dust.repeat();
    loadSplashSheet().then((image) {
      if (!mounted) {
        image?.dispose();
        return;
      }
      setState(() {
        _sheet = image;
        _noSheet = image == null;
      });
      // کەسێک جوڵەی کوژاندووەتەوە، یان ئەپەکە پێشتر کراوەتەوە: یەکسەر تەواو
      if (!widget.intro || MediaQuery.of(context).disableAnimations) {
        _c.value = 1;
      } else {
        _c.forward();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    _loop.dispose();
    _dust.dispose();
    _sheet?.dispose();
    super.dispose();
  }

  static const _goldSoft = AppColors.goldSoft;

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final size = math.min(screen.width * 0.80, screen.height * 0.48).clamp(150.0, 420.0);
    final sheet = _sheet;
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
          SafeArea(
            child: Center(
              // پەنجەرەی بچووک + نووسینی گەورە: هەمووی پێکەوە بچووک دەبێتەوە
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: SizedBox(
                  width: math.min(screen.width, 820),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    SizedBox.square(
                      dimension: size,
                      child: sheet != null
                          ? SplashEmblem(sheet: sheet, progress: _c, idle: _dust, size: size)
                          : _noSheet
                              ? AppEmblem(splash: true, size: size)
                              : null,
                    ),
                    const SizedBox(height: 28),
                    FadeTransition(
                      opacity: _title,
                      child: SlideTransition(
                        position: Tween(begin: const Offset(0, 0.35), end: Offset.zero).animate(_title),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 32),
                          child: Text('سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                  fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w700,
                                  height: 1.6, color: _goldSoft)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                    FadeTransition(opacity: _status, child: _loading()),
                  ]),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _loading() => Column(children: [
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
      ]);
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
