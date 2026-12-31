// lib/widgets/home_kit.dart
//
// 🏅 پەڕەی سەرەکی: هەمان شێوە بۆ کرێکار، شۆفێر، چاودێر و ستافی ئیدارە.
//   • سەرەوە: لۆگۆی ئەپ، ناو، پیشە و کۆدی QR، و دۆخی ئەمڕۆ ([HomeHero])
//   • خوارەوە: کارتەکانی ئەو ڕۆڵە
// ڕەنگی ئەڵقەی دەوری لۆگۆکە دۆخەکەیە: سەوز = ئامادە، پرتەقاڵی = هێشتا دەستی پێ نەکردووە.
import 'package:flutter/material.dart';

import '../screens/attendance_widgets.dart' show kuDayNames;
import '../services/attendance_service.dart';
import '../services/server_clock.dart';
import '../theme.dart';
import 'app_drawer.dart';
import 'min_box.dart';
import 'pro_ui.dart';
import 'refresh_bus.dart';

/// ڕەنگی دۆخەکان لەسەر سەوزی تۆخ (لە دۆخی تاریکیشدا هەمان)
abstract final class HomeTone {
  static const ok = Color(0xFF3DBE73);
  /// بێ دۆخ: ستافی ئیدارە
  static const calm = AppColors.gold;

  /// هێشتا دەستی پێ نەکردووە یان تۆمار نەکراوە
  static const go = AppColors.hiVis;
  static const bad = Color(0xFFF08A7E);
  static const leave = Color(0xFF8DB4F2);
  static const off = Color(0xFF9AA5A0);
}

/// ئەوەی بەشی کار دەیدات بە پەڕەکە: دۆخ لە ژێر لۆگۆکە، و کارتەکانی خۆی
class HomeWork {
  const HomeWork({
    this.ring = HomeTone.calm,
    this.done = false,
    this.urgent = false,
    this.panel,
    this.top = const [],
    this.mid = const [],
    this.bottom = const [],
  });

  final Color ring;

  /// ✓ لەسەر لۆگۆکە
  final bool done;

  /// شتێکی بەپەلە لە [top] هەیە: لۆگۆکە بچووک دەبێتەوە، تا بێ سکرۆڵ ببینرێت
  final bool urgent;
  final Widget? panel;

  /// ڕاستەوخۆ لە ژێر لۆگۆکە، پێش مووچە، و لە کۆتاییدا
  final List<Widget> top, mid, bottom;
}

typedef HomeBuilder = Widget Function(BuildContext context, HomeWork work);

/// سەرپەڕەی ڕوون لەسەر لۆگۆکە: ☰ و بەروار. کە سکرۆڵ کرا سەوز دەبێت و ناوەکە دەردەکەوێت.
/// لەگەڵ `extendBodyBehindAppBar: true` بەکاردێت.
class HomeBar extends StatefulWidget implements PreferredSizeWidget {
  const HomeBar({super.key, required this.name});

  final String name;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  State<HomeBar> createState() => _HomeBarState();
}

class _HomeBarState extends State<HomeBar> {
  ScrollNotificationObserverState? _scroll;
  bool _moved = false, _past = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scroll?.removeListener(_onScroll);
    _scroll = ScrollNotificationObserver.maybeOf(context)?..addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll(ScrollNotification n) {
    if (n.depth != 0 || n.metrics.axis != Axis.vertical) return;
    // لیستی مێنیوی ☰ ـیش لە هەمان Scaffold دایە: کردنەوەی نابێت سەرپەڕەکە بکاتەوە بە شەفاف
    if (n.context?.findAncestorWidgetOfExactType<HomeBody>() == null) return;
    final moved = n.metrics.pixels > 6, past = n.metrics.pixels > 190;
    if (mounted && (moved != _moved || past != _past)) {
      setState(() {
        _moved = moved;
        _past = past;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final now = ServerClock.now();
    return AppBar(
      toolbarHeight: kToolbarHeight,
      backgroundColor: _moved ? AppColors.emblemDeep : Colors.transparent,
      surfaceTintColor: Colors.transparent,
      foregroundColor: Colors.white,
      iconTheme: const IconThemeData(color: Colors.white),
      elevation: 0,
      scrolledUnderElevation: 0,
      shape: const Border(),
      leading: const AppMenuButton(),
      titleSpacing: 4,
      centerTitle: false,
      title: _past
          ? Text(widget.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900))
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 14),
              child: Align(
                alignment: AlignmentDirectional.centerEnd,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('${kuDayNames[now.weekday - 1]} • ${AttendanceService.dmy(now)}',
                      style: const TextStyle(color: AppColors.goldSoft, fontSize: AppText.md, fontWeight: FontWeight.w700)),
                ),
              ),
            ),
    );
  }
}

/// لۆگۆکە و کارتەکان لە یەک سکرۆڵدا. ڕاکێشان بۆ خوارەوە هەموو کارتەکان نوێ دەکاتەوە.
class HomeBody extends StatelessWidget {
  const HomeBody({super.key, required this.hero, required this.children, this.onRefresh});

  final Widget hero;
  final List<Widget> children;
  final Future<void> Function()? onRefresh;

  static Future<void> _all() {
    RefreshBus.fire();
    return Future<void>.delayed(const Duration(milliseconds: 700));
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        edgeOffset: MediaQuery.paddingOf(context).top,
        onRefresh: onRefresh ?? _all,
        // ListView نا: کارتێک کە لە شاشە دەرچوو نابێت دووبارە لە سێرڤەر بار بکرێتەوە
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            hero,
            SafeArea(
              top: false,
              child: Center(
                heightFactor: 1,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 760),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 2, 14, 28),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
                  ),
                ),
              ),
            ),
          ]),
        ),
      );
}

class HomeHero extends StatelessWidget {
  const HomeHero({
    super.key,
    required this.name,
    this.chips = const [],
    this.code,
    this.onCode,
    this.small = false,
    this.work = const HomeWork(),
  });

  /// لۆگۆیەکی بچووکتر: چاودێر و مەخزەن شتی زیاتریان لە خوارەوە هەیە
  final bool small;

  final String name;

  /// پیشە و تیم
  final List<String> chips;

  /// «KW-00123»: بە دەستلێدان QR ـەکە دەکرێتەوە
  final String? code;
  final VoidCallback? onCode;
  final HomeWork work;

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final size = work.urgent || mq.textScaler.scale(10) > 13 ? 88.0 : (small || mq.size.height < 720 ? 116.0 : 148.0);
    return Container(
      decoration: const BoxDecoration(
        gradient: AppColors.emblemGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
        boxShadow: [BoxShadow(color: Color(0x33062219), blurRadius: 22, offset: Offset(0, 8))],
      ),
      padding: EdgeInsets.fromLTRB(16, mq.padding.top, 16, 18),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(children: [
            _Medal(size: size, ring: work.ring, done: work.done),
            const SizedBox(height: 10),
            Semantics(
              header: true,
              child: Text(name,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900, height: 1.3)),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 6,
              children: [
                for (final c in chips) _Chip(c),
                if (code != null) _Chip(code!, onTap: onCode),
              ],
            ),
            if (work.panel != null) ...[const SizedBox(height: 6), work.panel!],
          ]),
        ),
      ),
    );
  }
}

/// لۆگۆکە بە ئەڵقەی دۆخ
class _Medal extends StatelessWidget {
  const _Medal({required this.size, required this.ring, required this.done});

  final double size;
  final Color ring;
  final bool done;

  @override
  Widget build(BuildContext context) => Stack(clipBehavior: Clip.none, children: [
        AnimatedContainer(
          key: const Key('home-medal'),
          duration: const Duration(milliseconds: 350),
          width: size + 14,
          height: size + 14,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.emblemDeep,
            border: Border.all(color: ring, width: 5),
            boxShadow: [BoxShadow(color: ring.withValues(alpha: .38), blurRadius: 30, spreadRadius: 1)],
          ),
          child: ClipOval(child: AppEmblem(size: size)),
        ),
        if (done)
          PositionedDirectional(
            top: 0,
            start: size * .06,
            child: Container(
              key: const Key('home-done'),
              width: size * .26,
              height: size * .26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: ring,
                border: Border.all(color: Colors.white, width: 3),
              ),
              child: FittedBox(child: Icon(Icons.check_rounded, color: AppColors.emblemDeep)),
            ),
          ),
      ]);
}

class _Chip extends StatelessWidget {
  const _Chip(this.text, {this.onTap});

  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final code = onTap != null;
    final body = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: code ? const Color(0x26D9B45A) : const Color(0x24FFFFFF),
        borderRadius: BorderRadius.circular(99),
        border: code ? Border.all(color: const Color(0x99D9B45A)) : null,
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (code) ...[const Icon(Icons.qr_code_2_rounded, size: 18, color: AppColors.goldSoft), const SizedBox(width: 6)],
        Flexible(
          child: Text(text,
              maxLines: 2,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: code ? AppColors.goldSoft : Colors.white, fontSize: AppText.md, fontWeight: FontWeight.w700)),
        ),
      ]),
    );
    if (!code) return Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: body);
    return Tooltip(
      message: 'QR ـی ناسنامەکەم',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: const Key('worker-qr'),
          borderRadius: BorderRadius.circular(99),
          onTap: onTap,
          // ناوچەی دەستلێدان گەورەترە لە خۆی
          child: MinBox(height: 48, child: Center(widthFactor: 1, heightFactor: 1, child: body)),
        ),
      ),
    );
  }
}

/// چوارچێوەی دۆخی ئەمڕۆ، لە ژێر ناوەکە
class HomePanel extends StatelessWidget {
  const HomePanel({super.key, required this.children, this.onTap});

  final List<Widget> children;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: const Color(0x17FFFFFF),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
          ),
        ),
      );
}

/// دێڕی دۆخ: خاڵی ڕەنگدار، دۆخەکە، و تێبینییەکی کورت لەو لا
class HomeStatus extends StatelessWidget {
  const HomeStatus(this.title, {super.key, required this.color, this.note, this.more = false});

  final String title;
  final Color color;
  final String? note;

  /// تیرێک: پەڕەیەک دەکرێتەوە
  final bool more;

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 2,
            children: [
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(shape: BoxShape.circle, color: color)),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(title,
                      style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                ),
              ]),
              if (note != null)
                Text(note!,
                    style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        if (more) const Icon(Icons.chevron_right_rounded, color: Colors.white70, size: 22),
      ]);
}

/// نووسینێکی بچووک لەسەر سەوزەکە
class HomeText extends StatelessWidget {
  const HomeText(this.text, {super.key, this.color = const Color(0xD9FFFFFF)});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(text, style: TextStyle(color: color, fontSize: AppText.md, fontWeight: FontWeight.w700, height: 1.5)),
      );
}

/// سەرەتا و کۆتایی کار و چەندی تێپەڕیوە
class HomeTrack extends StatelessWidget {
  const HomeTrack({super.key, required this.start, required this.end, this.progress});

  final String start, end;
  final double? progress;

  static Widget _time(String t) => Flexible(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(t, style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w800)),
        ),
      );

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Row(children: [
          _time(start),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: ExcludeSemantics(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                    value: progress ?? 0,
                    minHeight: 7,
                    color: const Color(0xFF6FD3A0),
                    backgroundColor: const Color(0x33FFFFFF)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          _time(end),
        ]),
      );
}

/// دوگمەی گەورەی ناو [HomePanel]. [line]: تەنها لێوار (کۆتایی کار)
class HomeButton extends StatelessWidget {
  const HomeButton({
    super.key,
    required this.label,
    required this.icon,
    required this.onTap,
    this.color = AppColors.hiVis,
    this.line = false,
    this.busy = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final Color color;
  final bool line, busy;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(58),
            backgroundColor: line ? Colors.transparent : color,
            disabledBackgroundColor: line ? Colors.transparent : color,
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white,
            elevation: 0,
            side: line ? const BorderSide(color: Color(0x99FFFFFF), width: 1.4) : null,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
          ),
          onPressed: busy ? null : onTap,
          child: busy
              ? const SizedBox(width: 26, height: 26, child: CircularProgressIndicator(strokeWidth: 3, color: Colors.white))
              : FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(icon, size: 26),
                    const SizedBox(width: 10),
                    Text(label, style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                  ]),
                ),
        ),
      );
}

/// کارتێکی پەڕەی سەرەکی، بە بۆشایی سەرەوەی خۆی
class HomeCard extends StatelessWidget {
  const HomeCard({super.key, required this.children, this.onTap, this.inkKey, this.border, this.top = 12});

  final List<Widget> children;
  final VoidCallback? onTap;
  final Key? inkKey;
  final Color? border;

  /// 2 ئەگەر سەردێڕەکە دوگمەی خۆی هەبێت (48 بەرزە)، تا سەردێڕی هەموو کارتەکان لە یەک ئاستدا بن
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: ProCard(
          inkKey: inkKey,
          onTap: onTap,
          border: border,
          padding: EdgeInsets.fromLTRB(14, top, 14, 14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
        ),
      );
}

/// سەردێڕی کارت. [more]: «وردەکاری ›» (بە [onMore] دوگمەیەکی جیایە، ئەگەرنا هەموو کارتەکە)
class HomeHead extends StatelessWidget {
  const HomeHead(this.icon, this.title, {super.key, this.more, this.onMore, this.moreKey, this.tag});

  final IconData icon;
  final String title;
  final String? more;
  final VoidCallback? onMore;
  final Key? moreKey;
  final Widget? tag;

  @override
  Widget build(BuildContext context) {
    final c = AppColors.fg(AppColors.brand);
    // نووسینی زۆر گەورە: «وردەکاری» و نیشانەکە جێگەی سەردێڕەکە ناگرن
    final big = MediaQuery.textScalerOf(context).scale(10) > 15;
    final link = more == null
        ? null
        : Row(mainAxisSize: MainAxisSize.min, children: [
            if (!big) Text(more!, style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: c)),
            Icon(Icons.chevron_right_rounded, color: c, size: 20, semanticLabel: big ? more : null),
          ]);
    if (big && tag != null) {
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        HomeHead(icon, title, more: more, onMore: onMore, moreKey: moreKey),
        const SizedBox(height: 4),
        tag!,
      ]);
    }
    return Row(children: [
      Icon(icon, color: c, size: 22),
      const SizedBox(width: 8),
      Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
      if (tag != null) ...[const SizedBox(width: 8), Flexible(child: tag!)],
      if (link != null)
        onMore == null
            ? link
            : InkWell(
                key: moreKey,
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: onMore,
                child: MinBox(
                  height: 48,
                  child: Center(widthFactor: 1, heightFactor: 1, child: Padding(padding: const EdgeInsets.all(6), child: link)),
                ),
              ),
    ]);
  }
}

/// ژمارەکان لە ڕیزێکدا: (ژمارە، ناو، ڕەنگ)
class HomeCounts extends StatelessWidget {
  const HomeCounts(this.items, {super.key});

  final List<(String, String, Color)> items;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, (n, label, color)) in items.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                  decoration:
                      BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(n,
                          style: TextStyle(
                              fontSize: AppText.h2, fontWeight: FontWeight.w900, height: 1.25, color: AppColors.onTint(color))),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.muted)),
                    ),
                  ]),
                ),
              ),
            ],
          ]),
        ),
      );
}

/// دوگمەیەکی چوارگۆشە: بەشێک دەکاتەوە. [count] = چەند شت چاوەڕێن
class HomeTile extends StatelessWidget {
  const HomeTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.sub,
    required this.onTap,
    this.count = 0,
  });

  final IconData icon;
  final Color color;
  final String title, sub;
  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ProCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            ProIcon(icon, color: color),
            const Spacer(),
            if (count > 0)
              Container(
                constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                alignment: Alignment.center,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                decoration: BoxDecoration(color: AppColors.fill(AppColors.absent), borderRadius: BorderRadius.circular(99)),
                child: Text('$count',
                    style: const TextStyle(color: Colors.white, fontSize: AppText.md, fontWeight: FontWeight.w900, height: 1.2)),
              ),
          ]),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
          Text(sub, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w600, color: AppColors.muted)),
        ]),
      );
}

/// دوو دوو لە تەنیشت یەک؛ ئەگەر تاک بوو، دوایین هەموو پانییەکە دەگرێت
class HomePairs extends StatelessWidget {
  const HomePairs(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // نووسینی زۆر گەورە: یەک لە هەر ڕیزێکدا، تا وشەکان نەشکێن
        if (MediaQuery.textScalerOf(context).scale(10) > 15)
          for (final c in children) Padding(padding: const EdgeInsets.only(top: 12), child: c)
        else
          for (var i = 0; i < children.length; i += 2)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: children[i]),
                  if (i + 1 < children.length) ...[const SizedBox(width: 10), Expanded(child: children[i + 1])],
                ]),
              ),
            ),
      ]);
}
