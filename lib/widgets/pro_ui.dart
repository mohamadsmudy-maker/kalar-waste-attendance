// lib/widgets/pro_ui.dart
//
// ✨ پارچە هاوبەشەکانی ڕووکاری پەڕەکان: کارت، پانێڵ، ژمارە، نیشانە، سویچ و تابلۆی ئۆتۆمبێل.
// هەر پەڕەیەک ئەمانە بەکاردێنێت بۆ ئەوەی گۆشە، بۆشایی، ڕەنگ و دۆخی «ماوس لەسەرە» لە هەموو شوێنێک یەک بن.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// پانیی پەڕەکان لە شاشەی پان
class ProWidth {
  ProWidth._();

  /// فۆڕم و خوێندنەوە
  static const double form = 880;

  /// داشبۆرد و لیست
  static const double page = 1240;
}

/// ناوەڕۆکی پەڕەیەکی خشۆک: لە ناوەڕاست، بە پانییەکی یەکگرتوو و بۆشایی گونجاو بۆ مۆبایل و کۆمپیوتەر
class ProPage extends StatelessWidget {
  const ProPage({super.key, required this.children, this.maxWidth = ProWidth.page, this.bottom = 28, this.controller, this.listKey});

  final List<Widget> children;
  final double maxWidth;
  final double bottom;
  final ScrollController? controller;
  final Key? listKey;

  /// بۆشایی لاکان: مۆبایل ١٤، کۆمپیوتەر ٢٤
  static double side(double width) => width >= 900 ? 24 : 14;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        // لاکان هێندە فراوان دەبن کە ناوەڕۆک لە [maxWidth] پانتر نەبێت؛ هەر بەشێک کاتێک نزیک دەبێتەوە دروست دەکرێت
        final s = math.max(side(c.maxWidth), (c.maxWidth - maxWidth) / 2);
        return ListView.builder(
          key: listKey,
          controller: controller,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: EdgeInsets.fromLTRB(s, side(c.maxWidth) < 20 ? 12 : 20, s, bottom + MediaQuery.paddingOf(context).bottom),
          itemCount: children.length,
          itemBuilder: (_, i) => children[i],
        );
      });
}

/// چوارگۆشەی ئایکۆن
class ProIcon extends StatelessWidget {
  const ProIcon(this.icon, {super.key, this.color, this.size = 40, this.solid = false});

  final IconData icon;
  final Color? color;
  final double size;
  final bool solid;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.brand;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: solid ? AppColors.fill(c) : AppColors.fg(c).withValues(alpha: .11),
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(icon, size: size * .54, color: solid ? Colors.white : AppColors.onTint(c, min: 3)),
    );
  }
}

/// کارتێک: ئەگەر [onTap] هەبێت، بە ماوس لێوارەکەی ڕەنگ دەگرێت و کەمێک بەرز دەبێتەوە
class ProCard extends StatefulWidget {
  const ProCard({
    super.key,
    required this.child,
    this.onTap,
    this.inkKey,
    this.padding = const EdgeInsets.all(16),
    this.radius = AppRadius.xl,
    this.accent,
    this.color,
    this.selected = false,
    this.border,
  });

  final Widget child;
  final VoidCallback? onTap;

  /// کلیلی ناوچەی دەستلێدان (بۆ تاقیکردنەوە)
  final Key? inkKey;
  final EdgeInsetsGeometry padding;
  final double radius;

  /// ڕەنگی لێوار کاتێک هەڵبژێردراوە یان ماوس لەسەرییەتی
  final Color? accent;
  final Color? color;
  final bool selected;
  final Color? border;

  @override
  State<ProCard> createState() => _ProCardState();
}

class _ProCardState extends State<ProCard> {
  bool _hot = false;

  @override
  Widget build(BuildContext context) {
    final a = widget.accent ?? AppColors.brand;
    final r = BorderRadius.circular(widget.radius);
    final base = widget.color ?? AppColors.surface;
    final hot = _hot && widget.onTap != null;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: r,
        boxShadow: hot ? const [BoxShadow(color: Color(0x1F0A3F24), blurRadius: 20, offset: Offset(0, 8))] : const [],
      ),
      child: Material(
        color: widget.selected ? Color.alphaBlend(a.withValues(alpha: .08), base) : base,
        shape: RoundedRectangleBorder(
          borderRadius: r,
          side: BorderSide(
            color: widget.selected ? a : (hot ? a.withValues(alpha: .55) : widget.border ?? AppColors.line),
            width: widget.selected ? 1.6 : 1,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: widget.onTap == null
            ? Padding(padding: widget.padding, child: widget.child)
            : InkWell(
                key: widget.inkKey,
                onTap: widget.onTap,
                hoverColor: Colors.transparent,
                onHover: (h) => setState(() => _hot = h),
                child: Padding(padding: widget.padding, child: widget.child),
              ),
      ),
    );
  }
}

/// سەری بەشێک: ئایکۆن، ناونیشان، ڕوونکردنەوەی کورت و شتێک لە کۆتاییدا
class ProHeading extends StatelessWidget {
  const ProHeading(this.title,
      {super.key, this.icon, this.color, this.hint, this.trailing, this.count, this.boxed = true, this.padding = EdgeInsets.zero});

  final String title;
  final IconData? icon;
  final Color? color;
  final String? hint;
  final Widget? trailing;
  final int? count;

  /// ئایکۆن لەناو چوارگۆشەیەکی ڕەنگدا (سەری بەشێک)، یان تەنها ئایکۆن (سەری پانێڵێک کە ڕیزەکانی خۆیان چوارگۆشەیان هەیە)
  final bool boxed;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          if (icon != null) ...[
            if (boxed) ProIcon(icon!, color: color, size: 36) else Icon(icon!, color: AppColors.fg(color ?? AppColors.brand), size: 21),
            SizedBox(width: boxed ? 12 : 8),
          ],
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(
                  child: Text(title,
                      style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, height: 1.35, color: AppColors.ink)),
                ),
                if (count != null) ...[const SizedBox(width: 8), ProTag('$count', color: color ?? AppColors.brand)],
              ]),
              if (hint?.isNotEmpty ?? false)
                Text(hint!, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.5)),
            ]),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ]),
      );
}

/// پانێڵ: کارتێک بە سەر و ڕیزەکانەوە، هێڵێکی تەنک لە نێوانیان
class ProPanel extends StatelessWidget {
  const ProPanel({
    super.key,
    this.title,
    this.icon,
    this.color,
    this.hint,
    this.trailing,
    this.count,
    this.dividers = true,
    this.inset = const EdgeInsets.symmetric(horizontal: 8),
    this.fill = false,
    required this.children,
  });

  /// لە ڕیزێکدا لەگەڵ کارتێکی بەرزتر: ڕیزەکان بە یەکسانی بەسەر هەموو بەرزییەکەدا دابەش دەبن
  /// (تەنها لە ناو IntrinsicHeight یان بەرزییەکی دیاریکراو)
  final bool fill;

  final String? title;
  final IconData? icon;
  final Color? color;
  final String? hint;
  final Widget? trailing;
  final int? count;
  final bool dividers;

  /// بۆشایی لاکانی ڕیزەکان
  final EdgeInsetsGeometry inset;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ProCard(
        padding: EdgeInsets.zero,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (title != null)
            ProHeading(title!,
                icon: icon,
                color: color,
                hint: hint,
                trailing: trailing,
                count: count,
                boxed: false,
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 6)),
          if (fill) Expanded(child: _rows()) else _rows(),
        ]),
      );

  Widget _rows() => Padding(
        padding: inset.add(EdgeInsets.only(top: title == null ? 6 : 0, bottom: 8)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, w) in children.indexed) ...[
            if (i > 0 && dividers) Divider(height: 1, indent: 8, endIndent: 8, color: AppColors.line),
            if (fill) Expanded(child: Center(child: w)) else w,
          ],
        ]),
      );
}

/// ڕیزێکی سویچ: ئایکۆن، ناو و ڕوونکردنەوە
class ProSwitchTile extends StatelessWidget {
  const ProSwitchTile({
    super.key,
    required this.title,
    this.subtitle,
    this.icon,
    this.color,
    required this.value,
    required this.onChanged,
    this.switchKey,
  });

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
  final bool value;
  final ValueChanged<bool>? onChanged;
  final Key? switchKey;

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          key: switchKey,
          value: value,
          onChanged: onChanged,
          contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
          secondary: icon == null ? null : ProIcon(icon!, color: value ? color ?? AppColors.brand : AppColors.muted),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: subtitle == null ? null : Text(subtitle!, style: const TextStyle(fontSize: AppText.sm)),
        ),
      );
}

/// ڕیزێک کە دەکرێتەوە: ئایکۆن، ناو، ڕوونکردنەوە و تیرێک
class ProLinkTile extends StatelessWidget {
  const ProLinkTile({super.key, required this.icon, required this.title, this.subtitle, this.color, this.trailing, this.onTap, this.danger = false});

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final Widget? trailing;
  final VoidCallback? onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final c = danger ? AppColors.danger : color ?? AppColors.brand;
    final theme = Theme.of(context).listTileTheme;
    // ListTile نییە: بەرزیی خۆی دروست ڕادەگەیەنێت، بۆیە لە ڕیزی هاوبەرزدا و بە نووسینی گەورەش ناشکێت
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 56),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(children: [
              ProIcon(icon, color: c),
              const SizedBox(width: 14),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: (theme.titleTextStyle ?? const TextStyle())
                          .copyWith(fontWeight: FontWeight.w800, height: 1.4, color: danger ? AppColors.danger : null)),
                  if (subtitle?.isNotEmpty ?? false)
                    Text(subtitle!, style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted)),
                ]),
              ),
              if (trailing != null)
                ...[const SizedBox(width: 8), trailing!]
              else if (onTap != null)
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ]),
          ),
        ),
      ),
    );
  }
}

/// نیشانەی بچووک (دۆخ، ژمارە، جۆر)
class ProTag extends StatelessWidget {
  const ProTag(this.text, {super.key, this.color, this.icon, this.solid = false, this.ltr = false, this.maxLines = 1});

  final String text;
  final Color? color;
  final IconData? icon;
  final bool solid;

  /// ژمارەیەک بە نیشانەی + یان − لە پێشەوە
  final bool ltr;

  /// زیاتر لە 1: دەقی درێژ دەچێتە دێڕی دواتر، نابڕدرێت
  final int maxLines;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.brand;
    final fg = solid ? Colors.white : AppColors.onTint(c);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2.5),
      decoration: BoxDecoration(
        color: solid ? AppColors.fill(c) : c.withValues(alpha: .11),
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        if (icon != null) ...[Icon(icon, size: 14, color: fg), const SizedBox(width: 4)],
        Flexible(
          child: Text(text,
              maxLines: maxLines,
              overflow: TextOverflow.ellipsis,
              textDirection: ltr ? TextDirection.ltr : null,
              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, height: 1.45, color: fg)),
        ),
      ]),
    );
  }
}

/// ژمارەیەکی سەرەکی. بە [onTap] دەبێتە فلتەر (هەڵبژێردراو: ڕەنگدار)
class ProStat extends StatelessWidget {
  const ProStat({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.unit,
    this.note,
    this.color,
    this.quiet = false,
    this.selected = false,
    this.onTap,
    this.inkKey,
    this.trailing,
  });

  final IconData icon;
  final String label, value;
  final String? unit, note;

  /// شتێکی بچووک لە کۆتاییدا (گۆڕان، ژمارەی چاوەڕوان…)
  final Widget? trailing;
  final Color? color;

  /// ژمارەی سفر یان بێ گرنگی: خۆڵەمێشی
  final bool quiet;
  final bool selected;
  final VoidCallback? onTap;
  final Key? inkKey;

  @override
  Widget build(BuildContext context) {
    final c = quiet ? AppColors.muted : color ?? AppColors.brand;
    return Semantics(
      selected: onTap == null ? null : selected,
      button: onTap != null,
      child: ProCard(
        inkKey: inkKey,
        onTap: onTap,
        accent: color ?? AppColors.brand,
        selected: selected,
        radius: AppRadius.lg,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(children: [
          ProIcon(icon, color: c, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text.rich(
                      TextSpan(children: [
                        TextSpan(
                          text: value,
                          style: TextStyle(
                              fontFamily: AppTheme.display,
                              // span: بێ ئەمە پیتی کوردی دەچێتە سەر فۆنتی سیستەم
                              fontFamilyFallback: AppTheme.fallback,
                              fontSize: AppText.h2, fontWeight: FontWeight.w800, color: quiet ? c : AppColors.ink),
                        ),
                        if (unit != null)
                          TextSpan(text: ' $unit', style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.muted)),
                      ]),
                      maxLines: 1,
                      style: const TextStyle(height: 1.2),
                    ),
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 6), trailing!],
              ]),
              Text(label,
                  // نووسینی گەورە: دوو دێڕ، بۆ ئەوەی ناوەکە نەبڕدرێت
                  maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 2 : 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, height: 1.35, fontWeight: FontWeight.w700, color: AppColors.muted)),
              if (note != null)
                Text(note!,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.xs, height: 1.35, color: AppColors.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// ڕیزێکی یەکسان لە کارتەکان: هەموو ڕیزێک یەک بەرزی، بێ کارتی پچڕاو لە کۆتاییدا
class ProGrid extends StatelessWidget {
  const ProGrid(
      {super.key, required this.children, this.minWidth = 230, this.maxCols = 4, this.minCols = 1, this.gap = 10, this.even = false});

  final List<Widget> children;
  final double minWidth;
  final int maxCols, minCols;
  final double gap;

  /// کۆمەڵەیەکی جێگیر (ژمارە و فلتەر): 4 کارت دەبێتە 2×2، نەک 3 و یەکی تەنها
  final bool even;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        // نووسینی گەورە: ستوونی کەمتر
        final need = minWidth * (MediaQuery.textScalerOf(context).scale(1) / 1.2).clamp(1, 2);
        var cols = ((c.maxWidth + gap) / (need + gap)).floor().clamp(minCols, maxCols);
        while (even && cols > 2 && children.length > cols && children.length % cols == 1) {
          cols--;
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (var i = 0; i < children.length; i += cols) ...[
            if (i > 0) SizedBox(height: gap),
            if (cols == 1)
              children[i]
            else
              IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  for (var j = i; j < i + cols; j++) ...[
                    if (j > i) SizedBox(width: gap),
                    Expanded(child: j < children.length ? children[j] : const SizedBox.shrink()),
                  ],
                ]),
              ),
          ],
        ]);
      });
}

/// هێڵی پێشکەوتن
class ProMeter extends StatelessWidget {
  const ProMeter(this.value, {super.key, this.color, this.height = 6, this.track});

  final double value;
  final Color? color, track;
  final double height;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(height),
        child: LinearProgressIndicator(
          value: value.clamp(0, 1).toDouble(),
          minHeight: height,
          color: color ?? AppColors.brand,
          backgroundColor: track ?? AppColors.line,
        ),
      );
}

/// چەند لە چەند چالاکە: خاڵێک بۆ هەر سویچێک
class ProDots extends StatelessWidget {
  const ProDots(this.on, this.total, {super.key, this.color});

  final int on, total;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(children: [
        for (var i = 0; i < total; i++)
          Expanded(
            child: Container(
              height: 5,
              margin: EdgeInsetsDirectional.only(end: i == total - 1 ? 0 : 3),
              decoration: BoxDecoration(
                color: i < on ? color ?? AppColors.brand : AppColors.line,
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
      ]);
}

/// تێبینییەکی ئارام: ئایکۆن و دەق، بێ چوارچێوەی گەورە
class ProHint extends StatelessWidget {
  const ProHint(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.color});

  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(padding: const EdgeInsets.only(top: 2), child: Icon(icon, size: 18, color: color ?? AppColors.muted)),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text,
              style: TextStyle(
                  fontSize: AppText.sm,
                  height: 1.55,
                  color: color ?? AppColors.muted,
                  fontWeight: color == null ? FontWeight.w500 : FontWeight.w700)),
        ),
      ]);
}

/// هەڵبژاردنی مانگ: پێشوو • مانگ • دواتر
class ProMonthBar extends StatelessWidget {
  const ProMonthBar(
      {super.key, required this.month, required this.onShift, this.locked = false, this.onDark = false, this.canNext = true});

  final DateTime month;
  final ValueChanged<int> onShift;
  final bool locked;

  /// نا: مانگی داهاتوو هێشتا هیچی تێدا نییە
  final bool canNext;

  /// لەسەر کارتی سەوزی تۆخ
  final bool onDark;

  @override
  Widget build(BuildContext context) {
    final fg = onDark ? Colors.white : AppColors.ink;
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: onDark ? const Color(0x1AFFFFFF) : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: onDark ? const Color(0x29FFFFFF) : AppColors.line),
      ),
      child: Row(children: [
        IconButton(tooltip: 'مانگی پێشوو', color: fg, onPressed: () => onShift(-1), icon: const Icon(Icons.chevron_left_rounded)),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(locked ? Icons.lock_rounded : Icons.calendar_month_rounded, size: 18, color: onDark ? AppColors.gold : AppColors.brand),
              const SizedBox(width: 8),
              Text('مانگی ${month.month}/${month.year}', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: fg)),
            ]),
          ),
        ),
        IconButton(
            tooltip: 'مانگی دواتر',
            color: fg,
            disabledColor: fg.withValues(alpha: .3),
            onPressed: canNext ? () => onShift(1) : null,
            icon: const Icon(Icons.chevron_right_rounded)),
      ]),
    );
  }
}

/// تابلۆی ئۆتۆمبێل: ژمارەکەی خۆی لە جیاتی ئایکۆنێکی دووبارە (ناوی درێژ: ئایکۆن)
class ProVehicleBadge extends StatelessWidget {
  const ProVehicleBadge(this.name, {super.key, this.color, this.icon, this.width = 58, this.height = 46});

  final String name;

  /// null = ئاسایی؛ دەنا دۆخ (وەستاو، کێشە…)
  final Color? color;

  /// لە جیاتی بارهەڵگر (بۆ نموونە تراکتۆر)
  final IconData? icon;
  final double width, height;

  static bool isNumber(String name) => RegExp(r'^[0-9٠-٩]{1,5}$').hasMatch(name.trim());

  @override
  Widget build(BuildContext context) {
    final number = isNumber(name);
    final c = color == null ? AppColors.asphalt : AppColors.fill(color!);
    return Container(
      width: number ? width : height,
      height: height,
      alignment: Alignment.center,
      padding: const EdgeInsets.symmetric(horizontal: 5),
      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppRadius.md)),
      child: number
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(name.trim(),
                  style: TextStyle(
                      fontFamily: AppTheme.display,
                      color: Colors.white,
                      fontSize: AppText.xl,
                      height: 1.2,
                      letterSpacing: .4,
                      fontWeight: FontWeight.w800)),
            )
          : Icon(icon ?? Icons.local_shipping_rounded, color: Colors.white, size: 22),
    );
  }
}

/// ژمارەی تابلۆی ئۆتۆمبێل، وەک تابلۆیەکی بچووک
class ProPlate extends StatelessWidget {
  const ProPlate(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(6), border: Border.all(color: AppColors.outlineStrong)),
        child: Text(text,
            textDirection: TextDirection.ltr,
            maxLines: 1,
            style: const TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w800, letterSpacing: .6)),
      );
}

/// ڕەنگی بەشەکانی مووچە. بە ئامرازی پشکنینی ڕەنگ هەڵبژێردراون: کەسی ڕەنگکوێریش لێکیان جیادەکاتەوە
class ProPay {
  ProPay._();
  static Color paid({bool onDark = false}) => Color(onDark || AppColors.dark ? 0xFF35A58E : 0xFF148F77);
  static Color unpaid({bool onDark = false}) => Color(onDark || AppColors.dark ? 0xFFE07C4A : 0xFFE0762F);
  static Color fine({bool onDark = false}) => Color(onDark || AppColors.dark ? 0xFF9A86E8 : 0xFF6A5ACD);
}

/// کۆیەک کە بەسەر چەند بەشدا دابەش دەبێت: یەک هێڵ، هەر بەشێک بە پانی خۆی
class ProSplitBar extends StatelessWidget {
  const ProSplitBar(this.parts, {super.key, this.height = 10});

  /// (ناو و ژمارە بۆ تێبینیی سەر ماوس، بڕ، ڕەنگ)
  final List<(String, num, Color)> parts;
  final double height;

  @override
  Widget build(BuildContext context) {
    final shown = [for (final p in parts) if (p.$2 > 0) p];
    final whole = shown.fold<num>(0, (a, p) => a + p.$2);
    return ClipRRect(
      borderRadius: BorderRadius.circular(4),
      child: SizedBox(
        height: height,
        child: Row(children: [
          for (final (i, (label, v, c)) in shown.indexed) ...[
            if (i > 0) const SizedBox(width: 2),
            Expanded(
              flex: math.max(1, (v / whole * 1000).round()),
              child: Tooltip(message: label, child: ColoredBox(color: c, child: const SizedBox.expand())),
            ),
          ],
        ]),
      ),
    );
  }
}

/// چوارگۆشەی ڕەنگ لە تەنیشت ناوێک (ناسینەوەی بەشێک لە هێڵ یان چارت)
class ProSwatch extends StatelessWidget {
  const ProSwatch(this.color, {super.key});
  final Color color;

  @override
  Widget build(BuildContext context) =>
      Container(width: 10, height: 10, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)));
}

/// جێگرەوەی کارتێک تا داتاکەی دێت (بەرزییەکەی هەمان، بۆ ئەوەی پەڕەکە نەجووڵێت)
class ProLoading extends StatelessWidget {
  const ProLoading({super.key, this.height = 120});
  final double height;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: height,
        child: const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4))),
      );
}
