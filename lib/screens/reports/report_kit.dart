// lib/screens/reports/report_kit.dart
//
// 🧩 بەشە هاوبەشەکانی ڕاپۆرتەکان (گاز، وەرشە …) بە هەمان شێوەی ڕاپۆرتی مەخزەن:
// شریتی ماوە (هەفتە/مانگ/ساڵ + پێشوو/دواتر)، کارتی سەرەکی، کارت، هێڵکاری ستوونی، ڕیزی ڕیزکراو.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/store_report.dart'
    show ReportRange, ReportSpan, kuMonths;
import '../../services/store_service.dart' show storeQty;
import '../../theme.dart';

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
    Widget nav(IconData i, String tip, VoidCallback? on, Key key) => Material(
      color: Colors.white.withValues(alpha: on == null ? .04 : .1),
      shape: const CircleBorder(),
      child: IconButton(
        key: key,
        tooltip: tip,
        onPressed: on,
        icon: Icon(i, color: on == null ? Colors.white24 : Colors.white),
      ),
    );
    return Container(
      color: AppColors.brandDeep,
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 14),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .08),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Row(
                  children: [
                    for (final (s, t) in const [
                      (ReportSpan.week, 'هەفتە'),
                      (ReportSpan.month, 'مانگ'),
                      (ReportSpan.year, 'ساڵ'),
                    ])
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: s == range.span,
                          child: GestureDetector(
                            key: Key('span-${s.name}'),
                            onTap: s == range.span
                                ? null
                                : () => onChange(ReportRange.of(s, _anchor())),
                            child: AnimatedContainer(
                              duration: const Duration(milliseconds: 180),
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: s == range.span
                                    ? AppColors.gold
                                    : Colors.transparent,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                              ),
                              child: Text(
                                t,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  color: s == range.span
                                      ? AppColors.brandDeep
                                      : Colors.white70,
                                ),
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
                      icon: Icon(
                        Icons.date_range_rounded,
                        color: range.span == ReportSpan.custom
                            ? AppColors.gold
                            : Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  nav(
                    Icons.chevron_left_rounded,
                    'پێشوو',
                    () => onChange(range.shift(-1)),
                    const Key('period-prev'),
                  ),
                  Expanded(
                    child: Text(
                      range.label,
                      key: const Key('period-label'),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: AppText.lg,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  ),
                  nav(
                    Icons.chevron_right_rounded,
                    'دواتر',
                    canNext ? () => onChange(range.shift(1)) : null,
                    const Key('period-next'),
                  ),
                ],
              ),
            ],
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

/// کارتی سەرەکی (سەوزی تۆخ): ژمارەی گەورە، یەکە، بەراورد، و چوار خانەی بچووک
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
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
    decoration: BoxDecoration(
      gradient: const LinearGradient(
        begin: AlignmentDirectional.topStart,
        end: AlignmentDirectional.bottomEnd,
        colors: [Color(0xFF0E3D2D), Color(0xFF1B5A41)],
      ),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      boxShadow: AppColors.softShadow,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withValues(alpha: .72),
            fontSize: AppText.md,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  value,
                  key: const Key('hero-value'),
                  style: TextStyle(
                    fontFamily: AppTheme.display,
                    color: Colors.white,
                    fontSize: 38,
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              unit,
              style: TextStyle(
                color: AppColors.gold,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            if (delta.icon != null) ...[
              Icon(delta.icon, color: delta.color, size: 18),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                delta.text,
                key: const Key('hero-delta'),
                style: TextStyle(
                  color: delta.color,
                  fontSize: AppText.sm,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        if (minis.isNotEmpty) ...[
          const SizedBox(height: 14),
          Row(
            children: [
              for (final (i, v, l) in minis)
                Expanded(
                  child: Container(
                    margin: const EdgeInsetsDirectional.only(end: 6),
                    padding: const EdgeInsets.symmetric(
                      vertical: 9,
                      horizontal: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Column(
                      children: [
                        Icon(i, color: AppColors.gold, size: 18),
                        const SizedBox(height: 4),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            v,
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w900,
                              fontSize: AppText.lg,
                            ),
                          ),
                        ),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            l,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: .65),
                              fontSize: AppText.xs,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ],
        if (note != null) ...[
          const SizedBox(height: 10),
          Text(
            note!,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .6),
              fontSize: AppText.xs,
            ),
          ),
        ],
      ],
    ),
  );
}

/// کارتێکی سپی بە ناونیشان
class ReportCard extends StatelessWidget {
  const ReportCard({
    super.key,
    required this.title,
    this.trailing,
    this.icon,
    required this.child,
  });
  final String title;
  final Widget? trailing;
  final IconData? icon;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            if (icon != null) ...[
              Icon(icon, color: AppColors.brand, size: 20),
              const SizedBox(width: 8),
            ],
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: AppText.lg,
                ),
              ),
            ),
            ?trailing,
          ],
        ),
        const SizedBox(height: 12),
        child,
      ],
    ),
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
    decoration: BoxDecoration(
      color: AppColors.wash,
      borderRadius: BorderRadius.circular(AppRadius.lg),
    ),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: AppColors.muted),
    ),
  );
}

/// خاڵێکی هێڵکاری: کات و بڕ
class ReportPoint {
  const ReportPoint(this.d, this.v);
  final DateTime d;
  final num v;
}

/// هێڵکاری ستوونی بۆ ماوەکە: هەموو ڕۆژەکان (یان مانگەکان بۆ ساڵ)، بە دەستلێدان ژمارەکەی دەردەکەوێت
class ReportBars extends StatefulWidget {
  const ReportBars({
    super.key,
    required this.range,
    required this.points,
    required this.unit,
    this.color,
  });
  final ReportRange range;
  final List<ReportPoint> points;
  final String unit;
  final Color? color;

  @override
  State<ReportBars> createState() => _ReportBarsState();
}

class _ReportBarsState extends State<ReportBars> {
  int? _picked;

  bool get _monthly => widget.range.monthly;

  List<DateTime> get _buckets {
    final r = widget.range;
    if (_monthly) {
      return [
        for (
          var d = DateTime(r.from.year, r.from.month);
          !d.isAfter(r.to);
          d = DateTime(d.year, d.month + 1)
        )
          d,
      ];
    }
    return [
      for (
        var d = r.from;
        !d.isAfter(r.to);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
  }

  bool _same(DateTime a, DateTime b) => _monthly
      ? a.year == b.year && a.month == b.month
      : a.year == b.year && a.month == b.month && a.day == b.day;

  String _short(DateTime d) =>
      _monthly ? '${d.month}' : '${d.day}';

  String _long(DateTime d) => _monthly
      ? '${kuMonths[d.month - 1]} ${d.year}'
      : '${d.day}/${d.month}/${d.year}';

  @override
  Widget build(BuildContext context) {
    final b = _buckets;
    final vals = [
      for (final x in b)
        widget.points
            .where((p) => _same(p.d, x))
            .fold<num>(0, (a, p) => a + p.v),
    ];
    final maxV = vals.fold<num>(0, math.max);
    final color = widget.color ?? AppColors.brand;
    final step = b.length <= 12 ? 1 : (b.length / 8).ceil();
    final pi = _picked;
    final head = pi != null && pi < b.length
        ? '${_long(b[pi])}: ${storeQty(vals[pi])} ${widget.unit}'
        : 'زۆرترین: ${storeQty(maxV)} ${widget.unit}';
    if (maxV <= 0) return const ReportEmpty('لەم ماوەیەدا هیچ نییە');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          head,
          key: const Key('bars-head'),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 160,
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < b.length; i++)
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () =>
                          setState(() => _picked = _picked == i ? null : i),
                      child: Column(
                        children: [
                          Expanded(
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: FractionallySizedBox(
                                heightFactor: vals[i] <= 0
                                    ? .015
                                    : math.max(.03, vals[i] / maxV).toDouble(),
                                widthFactor: b.length > 20 ? .7 : .58,
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: vals[i] <= 0
                                        ? AppColors.line
                                        : color.withValues(
                                            alpha: pi == null || pi == i
                                                ? 1
                                                : .35,
                                          ),
                                    borderRadius: const BorderRadius.vertical(
                                      top: Radius.circular(6),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 16,
                            child: i % step == 0
                                ? FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      _short(b[i]),
                                      style: TextStyle(
                                        fontSize: AppText.xs,
                                        color: pi == i
                                            ? AppColors.ink
                                            : AppColors.muted,
                                        fontWeight: pi == i
                                            ? FontWeight.w800
                                            : FontWeight.w500,
                                      ),
                                    ),
                                  )
                                : null,
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

/// ڕیزێکی ڕیزکراو: پلە، ناو، وردەکاری، ژمارە، هێڵی بەراورد، و پارچە ڕەنگاوڕەنگەکان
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
  final Color color;
  final List<(String, Color)> chips;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final medal = switch (rank) {
      1 => AppColors.gold,
      2 => const Color(0xFFA9B4BC),
      3 => const Color(0xFFC98A5B),
      _ => null,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: AppColors.wash,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 30,
                  height: 30,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: medal ?? AppColors.surface,
                    shape: BoxShape.circle,
                    border: medal == null
                        ? Border.all(color: AppColors.line)
                        : null,
                  ),
                  child: Text(
                    '$rank',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppText.sm,
                      color: medal == null ? AppColors.muted : Colors.white,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: AppText.md,
                                  ),
                                ),
                                if (sub.isNotEmpty)
                                  Text(
                                    sub,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: AppColors.muted,
                                      fontSize: AppText.xs,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 140),
                            child: Text(
                              value,
                              textAlign: TextAlign.end,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: color,
                                fontSize: AppText.md,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(3),
                        child: LinearProgressIndicator(
                          minHeight: 5,
                          value: share.clamp(0, 1).toDouble(),
                          backgroundColor: AppColors.line,
                          color: color,
                        ),
                      ),
                      if (chips.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final (t, c) in chips)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: c.withValues(alpha: .1),
                                  borderRadius: BorderRadius.circular(
                                    AppRadius.sm,
                                  ),
                                ),
                                child: Text(
                                  t,
                                  style: TextStyle(
                                    fontSize: AppText.xs,
                                    fontWeight: FontWeight.w700,
                                    color: c,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null) ...[
                  const SizedBox(width: 4),
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      color: AppColors.muted,
                      size: 20,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// تابی بچووک بۆ گۆڕینی لیست (ئۆتۆمبێل / شۆفێر …)
class ReportTabs<T> extends StatelessWidget {
  const ReportTabs({
    super.key,
    required this.tabs,
    required this.value,
    required this.onChanged,
  });
  final List<(T, String, IconData, int)> tabs;
  final T value;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final (k, t, i, n) in tabs)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: ChoiceChip(
              key: Key('tab-$k'),
              selected: k == value,
              onSelected: (_) => onChanged(k),
              avatar: Icon(
                i,
                size: 17,
                color: k == value ? Colors.white : AppColors.muted,
              ),
              label: Text('$t ($n)'),
              labelStyle: TextStyle(
                fontWeight: FontWeight.w800,
                color: k == value ? Colors.white : AppColors.ink,
              ),
              selectedColor: AppColors.brandDeep,
              backgroundColor: AppColors.wash,
              showCheckmark: false,
              side: BorderSide(
                color: k == value ? AppColors.brandDeep : AppColors.line,
              ),
            ),
          ),
      ],
    ),
  );
}

/// دوو ستوون لە ویندۆزی پان، یەک ستوون لە مۆبایل
class ReportLayout extends StatelessWidget {
  const ReportLayout({
    super.key,
    required this.left,
    required this.right,
    required this.onRefresh,
  });
  final List<Widget> left, right;
  final Future<void> Function() onRefresh;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    List<Widget> gap(List<Widget> w) => [
      for (var i = 0; i < w.length; i++) ...[
        if (i > 0) const SizedBox(height: 12),
        w[i],
      ],
    ];
    if (wide) {
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: RefreshIndicator(
              onRefresh: onRefresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(8, 14, 16, 24),
                children: gap(left),
              ),
            ),
          ),
          Expanded(
            flex: 4,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 8, 24),
              children: gap(right),
            ),
          ),
        ],
      );
    }
    return RefreshIndicator(
      onRefresh: onRefresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: gap([...left, ...right]),
      ),
    );
  }
}
