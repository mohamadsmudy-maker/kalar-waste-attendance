// lib/screens/reports/report_kit.dart
//
// 🧩 بەشە هاوبەشەکانی هەموو ڕاپۆرتەکان (مەخزەن، گاز، وەرشە، کارمەندان …):
// شریتی ماوە (هەفتە/مانگ/ساڵ + پێشوو/دواتر)، کارتی سەرەکی، کارت، هێڵکاری ستوونی، ڕیزی ڕیزکراو.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/store_report.dart'
    show ReportRange, ReportSpan, kuMonths;
import '../../services/store_service.dart' show storeQty;
import '../../theme.dart';
import '../../widgets/pro_ui.dart';

/// شریتی ماوە لە ژێر AppBar
class ReportPeriodBar extends StatelessWidget {
  const ReportPeriodBar({
    super.key,
    required this.range,
    required this.onChange,
  });
  final ReportRange range;
  final ValueChanged<ReportRange> onChange;

  Future<void> _pick(BuildContext context) async {
    final now = DateTime.now();
    final last = DateTime(now.year, now.month, now.day);
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: last,
      initialDateRange: DateTimeRange(
        start: range.from.isAfter(last) ? last : range.from,
        end: range.to.isAfter(last) ? last : range.to,
      ),
      helpText: 'ماوەی ڕاپۆرت',
      saveText: 'باشە',
    );
    if (r != null) onChange(ReportRange(ReportSpan.custom, r.start, r.end));
  }

  DateTime _anchor() {
    final now = DateTime.now();
    return range.contains(now) ? now : range.to;
  }

  @override
  Widget build(BuildContext context) {
    final canNext = !range.shift(1).from.isAfter(DateTime.now());
    Widget nav(IconData i, String tip, VoidCallback? on, Key key) => IconButton(
          key: key,
          tooltip: tip,
          onPressed: on,
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: on == null ? .04 : .12),
            foregroundColor: Colors.white,
            disabledForegroundColor: Colors.white24,
          ),
          icon: Icon(i),
        );
    final spans = Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(children: [
        for (final (s, t) in const [(ReportSpan.week, 'هەفتە'), (ReportSpan.month, 'مانگ'), (ReportSpan.year, 'ساڵ')])
          Expanded(
            child: Semantics(
              button: true,
              selected: s == range.span,
              child: Material(
                color: s == range.span ? AppColors.gold : Colors.transparent,
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: InkWell(
                  key: Key('span-${s.name}'),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  onTap: s == range.span ? null : () => onChange(ReportRange.of(s, _anchor())),
                  child: Container(
                    constraints: const BoxConstraints(minHeight: 38),
                    alignment: Alignment.center,
                    child: Text(t,
                        style: TextStyle(fontWeight: FontWeight.w800, color: s == range.span ? AppColors.brandDeep : Colors.white)),
                  ),
                ),
              ),
            ),
          ),
        IconButton(
          key: const Key('span-custom'),
          tooltip: 'ماوەی دڵخواز',
          isSelected: range.span == ReportSpan.custom,
          onPressed: () => _pick(context),
          icon: Icon(Icons.date_range_rounded, color: range.span == ReportSpan.custom ? AppColors.gold : Colors.white),
        ),
      ]),
    );
    final period = Row(children: [
      nav(Icons.chevron_left_rounded, 'پێشوو', () => onChange(range.shift(-1)), const Key('period-prev')),
      Expanded(
        child: Text(range.label,
            key: const Key('period-label'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w900)),
      ),
      nav(Icons.chevron_right_rounded, 'دواتر', canNext ? () => onChange(range.shift(1)) : null, const Key('period-next')),
    ]);
    return Container(
      // هەمان ڕەنگی سەرپەڕە: یەک پارچەن
      color: Theme.of(context).appBarTheme.backgroundColor ?? AppColors.brand,
      padding: const EdgeInsets.fromLTRB(12, 2, 12, 12),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: LayoutBuilder(
            builder: (_, c) => c.maxWidth >= 700
                ? Row(children: [Expanded(child: spans), const SizedBox(width: 20), Expanded(child: period)])
                : Column(children: [spans, const SizedBox(height: 8), period]),
          ),
        ),
      ),
    );
  }
}

/// بەراورد بە ماوەی پێشوو: «12٪ زیاتر لە مانگی پێشوو»
/// [upIsBad]: بۆ تێچوو و گاز زیادبوون خراپە (ڕەنگی پرتەقاڵی)
({String text, Color color, IconData? icon}) reportDelta(
  num now,
  num prev,
  String prevLabel, {
  bool upIsBad = true,
}) {
  if (prev <= 0) {
    return (
      text: now > 0 ? 'نوێ: $prevLabel هیچ نەبوو' : 'هیچ نییە',
      color: Colors.white60,
      icon: null,
    );
  }
  final p = ((now - prev) / prev * 100).round();
  if (p == 0) {
    return (
      text: 'وەک $prevLabel',
      color: Colors.white70,
      icon: Icons.trending_flat_rounded,
    );
  }
  final bad = upIsBad ? p > 0 : p < 0;
  return (
    text: '${p.abs()}٪ ${p > 0 ? 'زیاتر' : 'کەمتر'} لە $prevLabel',
    color: bad ? const Color(0xFFFFC98B) : const Color(0xFF9FE3B9),
    icon: p > 0 ? Icons.trending_up_rounded : Icons.trending_down_rounded,
  );
}

/// کارتی سەرەکی (سەوزی تۆخ): ژمارەی گەورە، یەکە، بەراورد، و چەند خانەی بچووک.
/// شوێنی پان: ژمارەکە لە لای ڕاست و خانەکان لە تەنیشتی، بۆ ئەوەی کورت بێت
class ReportHero extends StatelessWidget {
  const ReportHero({
    super.key,
    required this.label,
    required this.value,
    required this.unit,
    required this.delta,
    this.minis = const [],
    this.note,
  });
  final String label, value, unit;
  final ({String text, Color color, IconData? icon}) delta;
  final List<(IconData, String, String)> minis;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final main = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Text(label, style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: AppText.md)),
      const SizedBox(height: 2),
      Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value,
                key: const Key('hero-value'),
                style: TextStyle(
                    fontFamily: AppTheme.display,
                    fontFamilyFallback: AppTheme.fallback,
                    color: Colors.white,
                    fontSize: 38,
                    height: 1.25,
                    fontWeight: FontWeight.w900)),
          ),
        ),
        const SizedBox(width: 8),
        Text(unit, style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w800)),
      ]),
      const SizedBox(height: 4),
      Row(children: [
        if (delta.icon != null) ...[Icon(delta.icon, color: delta.color, size: 18), const SizedBox(width: 6)],
        Flexible(
          child: Text(delta.text,
              key: const Key('hero-delta'), style: TextStyle(color: delta.color, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
        ),
      ]),
      if (note != null)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(note!, style: const TextStyle(color: Color(0xA6FFFFFF), fontSize: AppText.sm)),
        ),
    ]);
    final cells = Row(children: [
      for (final (i, (icon, v, l)) in minis.indexed) ...[
        if (i > 0) const SizedBox(width: 8),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: AppColors.gold, size: 19),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(v, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.xl)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(l, style: const TextStyle(color: Color(0xB8FFFFFF), fontSize: AppText.sm)),
              ),
            ]),
          ),
        ),
      ],
    ]);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: minis.isEmpty
          ? main
          : LayoutBuilder(
              builder: (_, c) => c.maxWidth >= 640
                  ? Row(children: [Expanded(flex: 5, child: main), const SizedBox(width: 20), Expanded(flex: 6, child: cells)])
                  : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [main, const SizedBox(height: 14), cells]),
            ),
    );
  }
}

/// کارتێکی سپی بە ناونیشان
class ReportCard extends StatelessWidget {
  const ReportCard({super.key, required this.title, this.trailing, this.icon, required this.child});
  final String title;
  final Widget? trailing;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => ProCard(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading(title, icon: icon, boxed: false, trailing: trailing),
          const SizedBox(height: 12),
          child,
        ]),
      );
}

/// پەیامێکی بەتاڵ لە ناو کارت
class ReportEmpty extends StatelessWidget {
  const ReportEmpty(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 22, horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Text(text, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      );
}

/// خاڵێکی هێڵکاری: کات و بڕ
class ReportPoint {
  const ReportPoint(this.d, this.v);
  final DateTime d;
  final num v;
}

/// ستوونێک: بڕ، ناوی کورتی ژێر ستوونەکە، ناوی تەواو، و وردەکاری (بۆ نموونە بەشەکانی)
class ReportColumn {
  const ReportColumn(this.value, this.short, this.long, [this.detail]);
  final num value;
  final String short, long;
  final String? detail;
}

/// هێڵکاری ستوونی: یەک ڕەنگ، هێڵی پێوانەی کاڵ. دەستلێدان یان ماوس لەسەر ستوونێک ← ژمارەکەی
class ReportColumns extends StatefulWidget {
  const ReportColumns({super.key, required this.columns, required this.unit, this.color, this.height = 190});
  final List<ReportColumn> columns;
  final String unit;
  final Color? color;
  final double height;

  @override
  State<ReportColumns> createState() => _ReportColumnsState();
}

class _ReportColumnsState extends State<ReportColumns> {
  int? _picked;

  @override
  void didUpdateWidget(ReportColumns old) {
    super.didUpdateWidget(old);
    if (old.columns.length != widget.columns.length) _picked = null;
  }

  /// ژمارەیەکی خڕ لەسەرووی زۆرترینەوە (1، 2، 2.5، 5 × 10ⁿ)
  static num _nice(num v) {
    final p = math.pow(10, (math.log(v) / math.ln10).floor());
    for (final m in const [1, 2, 2.5, 5]) {
      if (v <= m * p) return m * p;
    }
    return 10 * p;
  }

  @override
  Widget build(BuildContext context) {
    final cols = widget.columns;
    final maxV = cols.fold<num>(0, (a, c) => math.max(a, c.value));
    if (maxV <= 0) return const ReportEmpty('لەم ماوەیەدا هیچ نییە');
    final top = _nice(maxV);
    final color = widget.color ?? AppColors.brand;
    final step = cols.length <= 12 ? 1 : (cols.length / 8).ceil();
    final pi = _picked != null && _picked! < cols.length ? _picked : null;
    final pick = pi == null ? null : cols[pi];
    // نیوەکەش دەنووسرێت ئەگەر ژمارەیەکی تەواو بێت
    final ticks = [top, if (top % 2 == 0) top ~/ 2, 0];
    final tick = TextStyle(fontSize: AppText.xs, color: AppColors.muted);
    final gutter = [
          for (final t in ticks)
            (TextPainter(
              text: TextSpan(text: storeQty(t), style: DefaultTextStyle.of(context).style.merge(tick)),
              textDirection: TextDirection.ltr,
              textScaler: MediaQuery.textScalerOf(context),
            )..layout())
                .width,
        ].reduce(math.max) +
        10;
    const labels = 22.0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        pick != null ? '${pick.long}: ${storeQty(pick.value)} ${widget.unit}' : 'زۆرترین: ${storeQty(maxV)} ${widget.unit}',
        key: const Key('bars-head'),
        style: const TextStyle(fontWeight: FontWeight.w800),
      ),
      if (pick?.detail != null) Text(pick!.detail!, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
      const SizedBox(height: 14),
      SizedBox(
        height: widget.height,
        child: Directionality(
          textDirection: TextDirection.ltr, // کات لە چەپەوە بۆ ڕاست
          child: LayoutBuilder(builder: (_, c) {
            final plot = c.maxHeight - labels;
            return Stack(clipBehavior: Clip.none, children: [
              for (final t in ticks)
                Positioned(
                  left: 0,
                  right: 0,
                  top: plot * (1 - t / top) - 8,
                  height: 16,
                  child: Row(children: [
                    SizedBox(width: gutter - 8, child: Text(storeQty(t), textAlign: TextAlign.right, maxLines: 1, style: tick)),
                    const SizedBox(width: 8),
                    Expanded(child: Container(height: 1, color: AppColors.line)),
                  ]),
                ),
              Positioned.fill(
                left: gutter,
                child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  for (final (i, x) in cols.indexed)
                    Expanded(
                      child: Tooltip(
                        message: x.value <= 0 ? x.long : '${x.long}\n${storeQty(x.value)} ${widget.unit}',
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () => setState(() => _picked = _picked == i ? null : i),
                          child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                            if (x.value > 0)
                              Container(
                                height: math.max(3, plot * x.value / top),
                                constraints: const BoxConstraints(maxWidth: 24),
                                margin: const EdgeInsets.symmetric(horizontal: 1),
                                decoration: BoxDecoration(
                                  color: color.withValues(alpha: pi == null || pi == i ? 1 : .35),
                                  borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                                ),
                              ),
                            SizedBox(
                              height: labels,
                              child: i % step == 0 || pi == i
                                  ? Align(
                                      alignment: Alignment.bottomCenter,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(x.short,
                                            style: tick.copyWith(
                                                color: pi == i ? AppColors.ink : null, fontWeight: pi == i ? FontWeight.w800 : null)),
                                      ),
                                    )
                                  : null,
                            ),
                          ]),
                        ),
                      ),
                    ),
                ]),
              ),
            ]);
          }),
        ),
      ),
    ]);
  }
}

/// هێڵکاری ستوونی بۆ ماوەکە: هەموو ڕۆژەکان (یان مانگەکان بۆ ساڵ)
class ReportBars extends StatelessWidget {
  const ReportBars({super.key, required this.range, required this.points, required this.unit, this.color});
  final ReportRange range;
  final List<ReportPoint> points;
  final String unit;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final r = range, monthly = range.monthly;
    final sums = <DateTime, num>{};
    for (final p in points) {
      final k = monthly ? DateTime(p.d.year, p.d.month) : DateTime(p.d.year, p.d.month, p.d.day);
      sums[k] = (sums[k] ?? 0) + p.v;
    }
    return ReportColumns(unit: unit, color: color, columns: [
      if (monthly)
        for (var d = DateTime(r.from.year, r.from.month); !d.isAfter(r.to); d = DateTime(d.year, d.month + 1))
          ReportColumn(sums[d] ?? 0, '${d.month}', '${kuMonths[d.month - 1]} ${d.year}')
      else
        for (var d = DateTime(r.from.year, r.from.month, r.from.day); !d.isAfter(r.to); d = DateTime(d.year, d.month, d.day + 1))
          ReportColumn(sums[d] ?? 0, '${d.day}', '${d.day}/${d.month}/${d.year}'),
    ]);
  }
}

/// ڕیزێکی ڕیزکراو: پلە، ناو، وردەکاری، ژمارە، هێڵی بەراورد، و نیشانە بچووکەکان
class ReportRank extends StatelessWidget {
  const ReportRank({
    super.key,
    required this.rank,
    required this.title,
    this.sub = '',
    required this.value,
    required this.share,
    required this.color,
    this.chips = const [],
    this.onTap,
  });
  final int rank;
  final String title, sub, value;
  final double share;

  /// ڕەنگی هێڵی بەراورد (نووسینەکان هەمیشە ڕەنگی ئاساییان هەیە)
  final Color color;

  /// (دەق، ڕەنگ): تەنها سوور ڕەنگی خۆی دەهێڵێتەوە، چونکە ئاگادارکردنەوەیە
  final List<(String, Color)> chips;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (rank > 1) Divider(height: 1, color: AppColors.line),
        InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 28,
                height: 28,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.wash, shape: BoxShape.circle),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text('$rank', style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.muted)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: const TextStyle(fontWeight: FontWeight.w900, height: 1.4)),
                        if (sub.isNotEmpty)
                          Text(sub,
                              maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
                      ]),
                    ),
                    const SizedBox(width: 10),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Text(value, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w900)),
                    ),
                  ]),
                  const SizedBox(height: 7),
                  ProMeter(share.isNaN ? 0 : share, color: color, height: 5),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (t, c) in chips)
                        c == AppColors.danger
                            ? ProTag(t, color: c)
                            : Container(
                                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
                                decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.sm)),
                                child: Text(t, style: const TextStyle(fontSize: AppText.sm, height: 1.45, fontWeight: FontWeight.w700)),
                              ),
                    ]),
                  ],
                ]),
              ),
              if (onTap != null) ...[
                const SizedBox(width: 4),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
              ],
            ]),
          ),
        ),
      ]);
}

/// تابی بچووک بۆ گۆڕینی لیست (ئۆتۆمبێل / شۆفێر …)
class ReportTabs<T> extends StatelessWidget {
  const ReportTabs({super.key, required this.tabs, required this.value, required this.onChanged, this.keyOf});
  final List<(T, String, IconData, int)> tabs;
  final T value;
  final ValueChanged<T> onChanged;

  /// کلیلی هەر تابێک (بنەڕەت: tab-…)
  final Key Function(T tab)? keyOf;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(children: [
          for (final (k, t, _, n) in tabs)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                key: keyOf?.call(k) ?? Key('tab-$k'),
                showCheckmark: false,
                selected: k == value,
                onSelected: (_) => onChanged(k),
                label: Text('$t  $n'),
              ),
            ),
        ]),
      );
}

/// مۆبایل: یەک ستوون. کۆمپیوتەر: کارتی سەرەکی بە پانی هەموو پەڕەکە، لە ژێریدا دوو ستوون
class ReportLayout extends StatelessWidget {
  const ReportLayout({super.key, required this.left, required this.right, required this.onRefresh});
  final List<Widget> left, right;
  final Future<void> Function() onRefresh;

  static List<Widget> _gap(List<Widget> w) => [
        for (final (i, x) in w.indexed) ...[if (i > 0) const SizedBox(height: 14), x],
      ];

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: onRefresh,
        child: LayoutBuilder(builder: (_, c) {
          if (c.maxWidth < 1000) {
            return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 28), children: _gap([...left, ...right]));
          }
          final hero = left.isNotEmpty && left.first is ReportHero ? left.first : null;
          final side = math.max(24.0, (c.maxWidth - 1440) / 2);
          return ListView(padding: EdgeInsets.fromLTRB(side, 18, side, 28), children: [
            if (hero != null) ...[hero, const SizedBox(height: 14)],
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 5,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _gap(hero == null ? left : left.sublist(1))),
              ),
              const SizedBox(width: 14),
              Expanded(flex: 4, child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _gap(right))),
            ]),
          ]);
        }),
      );
}
