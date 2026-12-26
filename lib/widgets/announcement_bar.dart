// lib/widgets/announcement_bar.dart
//
// 📢 شریتی «ئاگاداری» لە سەرەوەی ئەپی کرێکار و چاودێر: سەوز و سپی، یان سوور و سپی؛ دەقەکە بە هێواشی دەڕوات.
// دەستلێدان = هەموو ئاگادارییەکان بە دەقی تەواو. خۆکارەکان (غیاب، لێبڕین …) دوای بینینیان لە شریتەکە نامێنن.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../services/announcement_service.dart';
import '../services/attendance_service.dart';
import '../services/push_service.dart';
import '../theme.dart';
import 'app_window.dart';
import 'pro_ui.dart';
import 'refresh_bus.dart';

/// خۆی باری دەکات؛ کاتێک ئەپەکە دەگەڕێتەوە سەر شاشە یان پەیامێکی Firebase دێت یەکسەر نوێ دەبێتەوە،
/// و تا لەسەر شاشەیە هەر ١٠ خولەک جارێک
class AnnouncementBar extends StatefulWidget {
  const AnnouncementBar({super.key, this.margin = const EdgeInsets.fromLTRB(12, 10, 12, 2)});

  final EdgeInsetsGeometry margin;

  @override
  State<AnnouncementBar> createState() => _AnnouncementBarState();
}

class _AnnouncementBarState extends State<AnnouncementBar> with RefreshOn {
  @override
  void onRefreshAll() => _load();


  static const _kSeen = 'announcements.seen';
  List<Announcement> _items = const [];
  Timer? _timer;
  bool _onScreen = true;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    _load();
    _timer = Timer.periodic(const Duration(minutes: 10), (_) {
      if (_onScreen) _load();
    });
    _life = AppLifecycleListener(
      onResume: () {
        _onScreen = true;
        _load();
      },
      onHide: () => _onScreen = false,
    );
    PushService.received.addListener(_load);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life.dispose();
    PushService.received.removeListener(_load);
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final list = await AnnouncementService.mine();
      final seen = (await SharedPreferences.getInstance()).getStringList(_kSeen)?.toSet() ?? const <String>{};
      if (mounted) setState(() => _items = [for (final a in list) if (a.auto == null || !seen.contains('${a.id}')) a]);
    } catch (e) {
      debugPrint('⚠️ announcements: $e');
      // ئەوەی کۆتایی هاتووە با نەمێنێتەوە
      if (mounted) setState(() => _items = [for (final a in _items) if (a.live) a]);
    }
  }

  /// پەڕەی تەواو کرایەوە: ئاگادارییە خۆکارەکان بینران، بۆیە ئیتر لە شریتەکە نین
  Future<void> _open() async {
    final shown = _items;
    await showAnnouncements(context, shown);
    final auto = [for (final a in shown) if (a.auto != null) '${a.id}'];
    if (auto.isEmpty) return;
    if (mounted) setState(() => _items = [for (final a in _items) if (a.auto == null || !auto.contains('${a.id}')) a]);
    final p = await SharedPreferences.getInstance();
    final all = [...?p.getStringList(_kSeen), ...auto];
    await p.setStringList(_kSeen, all.length > 200 ? all.sublist(all.length - 200) : all);
  }

  @override
  Widget build(BuildContext context) => AnimatedSize(
        duration: const Duration(milliseconds: 220),
        alignment: Alignment.topCenter,
        child: _items.isEmpty
            ? const SizedBox(width: double.infinity)
            : Padding(
                padding: widget.margin,
                child: AnnouncementTicker(items: _items, onTap: _open),
              ),
      );
}

/// هەموو ئاگادارییەکان بە دەقی تەواو
Future<void> showAnnouncements(BuildContext context, List<Announcement> items) => showAppPage<void>(
      context,
      (_) => AppPageFrame(
        title: 'ئاگادارییەکان',
        subtitle: '${items.length} ئاگاداری',
        icon: Icons.campaign_rounded,
        children: [
          for (final (i, a) in items.indexed) ...[
            if (i > 0) const SizedBox(height: 12),
            ProCard(
              key: ValueKey('ann-${a.id}'),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  ProTag(AnnounceKind.title, icon: a.kind.icon, color: a.kind.color, solid: true),
                  if (a.personal) ...[const SizedBox(width: 6), ProTag('تەنها بۆ تۆ', icon: Icons.person_rounded, color: AppColors.muted)],
                  const Spacer(),
                  if (a.at != null)
                    Text(AttendanceService.dmy(a.at!), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
                const SizedBox(height: 10),
                Text(a.body, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700, height: 1.7)),
              ]),
            ),
          ],
        ],
      ),
    );

/// شریتەکە خۆی: ئاگادارییەکان یەک لە دوای یەک
class AnnouncementTicker extends StatefulWidget {
  const AnnouncementTicker({super.key, required this.items, this.onTap});

  final List<Announcement> items;
  final VoidCallback? onTap;

  @override
  State<AnnouncementTicker> createState() => _AnnouncementTickerState();
}

class _AnnouncementTickerState extends State<AnnouncementTicker> {
  int _i = 0;

  @override
  void didUpdateWidget(AnnouncementTicker old) {
    super.didUpdateWidget(old);
    if (_i >= widget.items.length) _i = 0;
  }

  @override
  Widget build(BuildContext context) {
    if (widget.items.isEmpty) return const SizedBox.shrink();
    final a = widget.items[_i];
    final n = widget.items.length;
    const white = Colors.white;
    final height = 46 + (MediaQuery.textScalerOf(context).scale(10) - 10) * 2;
    return Semantics(
      button: widget.onTap != null,
      label: '${AnnounceKind.title}: ${a.body}',
      excludeSemantics: true,
      child: Material(
        color: a.kind.color,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: a.kind.color, width: 1.5),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: const Key('announcement-bar'),
          onTap: widget.onTap,
          child: SizedBox(
            height: height,
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ColoredBox(
                color: white,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    Icon(a.kind.icon, size: 20, color: a.kind.color),
                    const SizedBox(width: 6),
                    Text(AnnounceKind.title, style: TextStyle(color: a.kind.color, fontWeight: FontWeight.w900)),
                    if (n > 1) ...[
                      const SizedBox(width: 6),
                      Text('${_i + 1}/$n', style: TextStyle(color: a.kind.color, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                    ],
                  ]),
                ),
              ),
              Expanded(
                child: _Marquee(
                  key: ValueKey('${a.id}-$_i-${a.body}'),
                  text: a.body,
                  loop: n == 1,
                  onDone: () {
                    if (mounted && widget.items.length > 1) setState(() => _i = (_i + 1) % widget.items.length);
                  },
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// دەقێک کە لە شوێنەکەی جێی نابێتەوە: کەمێک دەوەستێت، بەرەو ڕاست دەڕوات تا کۆتاییەکەی دەردەکەوێت، و دیسان دەوەستێت.
/// ئەگەر جێی ببێتەوە ناجووڵێت.
class _Marquee extends StatefulWidget {
  const _Marquee({super.key, required this.text, required this.loop, required this.onDone});

  final String text;
  final bool loop;
  final VoidCallback onDone;

  @override
  State<_Marquee> createState() => _MarqueeState();
}

class _MarqueeState extends State<_Marquee> with SingleTickerProviderStateMixin {
  static const _style = TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.lg);
  static const _pad = 14.0;
  static const _speed = 46.0; // پیکسڵ لە چرکەیەکدا
  static const _rest = 1.6; // چرکە لە سەرەتا و کۆتایی

  late final AnimationController _c = AnimationController(vsync: this);
  double _travel = -1;

  @override
  void initState() {
    super.initState();
    _c.addStatusListener((s) {
      if (s != AnimationStatus.completed || !mounted) return;
      if (widget.loop) {
        if (_travel > 0) _c.forward(from: 0);
      } else {
        widget.onDone();
      }
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _start(double travel, bool still) {
    if (travel == _travel) return;
    _travel = travel;
    // کورتە یان جوڵە کوژاوەتەوە: تەنها دەوەستێت؛ ئەگەر چەند ئاگاداری هەبن دوای ٥ چرکە دەچێتە ئەوی تر
    final moving = travel > 0 && !still;
    if (!moving && widget.loop) return;
    _c.duration = Duration(milliseconds: moving ? ((travel / _speed + 2 * _rest) * 1000).round() : 5000);
    _c.forward(from: 0);
  }

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    final style = DefaultTextStyle.of(context).style.merge(_style);
    return LayoutBuilder(builder: (context, box) {
      final tp = TextPainter(
        text: TextSpan(text: widget.text, style: style),
        textDirection: TextDirection.rtl,
        textScaler: MediaQuery.textScalerOf(context),
        maxLines: 1,
      )..layout();
      final width = tp.width;
      tp.dispose();
      final travel = (width + 2 * _pad - box.maxWidth).ceilToDouble().clamp(0.0, double.infinity);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _start(travel, still);
      });
      final text = Text(widget.text, maxLines: 1, softWrap: false, overflow: still ? TextOverflow.ellipsis : TextOverflow.visible, style: _style);
      if (travel == 0 || still) {
        return Padding(padding: const EdgeInsets.symmetric(horizontal: _pad), child: Align(alignment: AlignmentDirectional.centerStart, child: text));
      }
      return ClipRect(
        child: OverflowBox(
          alignment: Alignment.centerRight,
          minWidth: width + 2 * _pad,
          maxWidth: width + 2 * _pad,
          child: AnimatedBuilder(
            animation: _c,
            builder: (_, child) {
              final total = travel / _speed + 2 * _rest;
              final p = ((_c.value * total - _rest) / (travel / _speed)).clamp(0.0, 1.0);
              return Transform.translate(offset: Offset(travel * p, 0), child: child);
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: _pad),
              child: Align(alignment: Alignment.centerRight, child: text),
            ),
          ),
        ),
      );
    });
  }
}
