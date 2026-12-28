// lib/widgets/pro_frame.dart
//
// 🖥️ چوارچێوەی هاوبەشی پەڕەکان.
// کۆمپیوتەر (لە تەنیشت لیستی لا): سەرپەڕەیەکی ڕووناک، ناونیشان لە دەستپێکەوە، دوگمەکان لە کۆتایی،
// تابەکان وەک هێڵێکی ژێر ناونیشان. مۆبایل: هەمان شریتی سەوزی ئەپەکە.
// هەر پەڕەیەک [ProBar] بەکاردێنێت؛ خۆی دەزانێت لە کوێیە، بۆیە پەڕەکان پێویست ناکات بپرسن.
import 'package:flutter/material.dart';

import '../theme.dart';
import 'pro_ui.dart';

/// نیشانەی ئەوەی کە پەڕەکە لە ناوچەی ناوەڕۆکی کۆمپیوتەردایە (لەگەڵ Theme دەڕوات)
class ProDesk extends ThemeExtension<ProDesk> {
  const ProDesk();

  /// بەرزیی سەرپەڕە: هەمان بەرزیی سەرەوەی لیستی لا، تا هێڵەکان لە یەک ئاستدا بن
  static const double bar = 72;

  /// بۆشایی لای پەڕەکان (وەک [ProPage])
  static const double side = 24;

  /// بەرزیی هێڵی تابەکان
  static const double tabs = 46;

  static bool of(BuildContext context) => Theme.of(context).extension<ProDesk>() != null;

  /// Themeـی ناوچەی ناوەڕۆک: سەرپەڕەی ڕووناک لە جیاتی شریتی سەوز
  static ThemeData theme(ThemeData base) => base.copyWith(
        extensions: [...base.extensions.values.where((e) => e is! ProDesk), const ProDesk()],
        appBarTheme: base.appBarTheme.copyWith(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          surfaceTintColor: Colors.transparent,
          toolbarHeight: bar,
          centerTitle: false,
          titleSpacing: 12,
          titleTextStyle: base.appBarTheme.titleTextStyle?.copyWith(fontSize: 20, color: AppColors.ink),
          iconTheme: IconThemeData(color: AppColors.ink),
          actionsIconTheme: IconThemeData(color: AppColors.ink),
          shape: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        tabBarTheme: base.tabBarTheme.copyWith(
          labelColor: AppColors.fg(AppColors.brand),
          unselectedLabelColor: AppColors.muted,
          indicatorColor: AppColors.brand,
        ),
      );

  @override
  ProDesk copyWith() => const ProDesk();

  @override
  ProDesk lerp(ProDesk? other, double t) => this;
}

/// سەرپەڕەی هەموو پەڕەکان. هەمان ناوی پارامەتری [AppBar]؛ لە کۆمپیوتەر شێوەی [ProDesk]
class ProBar extends StatelessWidget implements PreferredSizeWidget {
  ProBar({
    super.key,
    required this.title,
    this.actions = const [],
    this.leading,
    this.bottom,
    this.titleSpacing,
    this.line = true,
  }) : preferredSize = AppBar(bottom: bottom).preferredSize;

  final Widget title;
  final List<Widget> actions;
  final Widget? leading;
  final PreferredSizeWidget? bottom;
  final double? titleSpacing;

  /// هێڵی ژێر سەرپەڕە (نا: کاتێک تابەکان ڕاستەوخۆ لە ژێریدان)
  final bool line;

  @override
  final Size preferredSize;

  /// دوگمەکانی سەرپەڕە لە کۆمپیوتەر: چوارگۆشەی بچووک بە لێوار
  static ButtonStyle buttonStyle() => IconButton.styleFrom(
        foregroundColor: AppColors.ink,
        backgroundColor: AppColors.surface,
        fixedSize: const Size(40, 40),
        minimumSize: const Size(40, 40),
        padding: EdgeInsets.zero,
        iconSize: 20,
        side: BorderSide(color: AppColors.line),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      );

  @override
  Widget build(BuildContext context) {
    if (!ProDesk.of(context)) {
      return AppBar(title: title, actions: actions, leading: leading, bottom: bottom, titleSpacing: titleSpacing);
    }
    final t = Theme.of(context).appBarTheme;
    final back = leading ??
        ((ModalRoute.of(context)?.impliesAppBarDismissal ?? false)
            ? const Tooltip(
                message: 'گەڕانەوە (Alt+←)',
                child: TooltipVisibility(visible: false, child: BackButton()),
              )
            : null);
    return Material(
      color: t.backgroundColor,
      shape: line ? t.shape : null,
      child: IconButtonTheme(
        data: IconButtonThemeData(style: buttonStyle()),
        child: IconTheme.merge(
          data: IconThemeData(color: t.foregroundColor),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              height: ProDesk.bar,
              child: Padding(
                // دوگمەکان ٤ بۆشایی دەستلێدانیان لە هەر لایەک هەیە
                padding: EdgeInsetsDirectional.only(
                    start: back == null ? ProDesk.side : ProDesk.side - 4, end: actions.isEmpty ? ProDesk.side : ProDesk.side - 4),
                child: Row(children: [
                  if (back != null) ...[back, const SizedBox(width: 10)],
                  Expanded(
                    child: DefaultTextStyle(
                      style: t.titleTextStyle ?? const TextStyle(),
                      maxLines: 1,
                      softWrap: false,
                      overflow: TextOverflow.ellipsis,
                      child: Semantics(
                          header: true,
                          child: Align(alignment: AlignmentDirectional.centerStart, child: title)),
                    ),
                  ),
                  if (actions.isNotEmpty) const SizedBox(width: 12),
                  ...actions,
                ]),
              ),
            ),
            ?bottom,
          ]),
        ),
      ),
    );
  }
}

/// ناونیشان و ژێرناونیشانی سەرپەڕە: لە شریتی سەوز سپی و لە ناوەڕاست، لە کۆمپیوتەر لە دەستپێکەوە
class ProBarTitle extends StatelessWidget {
  const ProBarTitle(this.title, {super.key, this.subtitle, this.icon, this.color, this.titleKey, this.start = false});

  final String title;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
  final Key? titleKey;

  /// لە مۆبایلیش لە دەستپێکەوە (لەگەڵ ئایکۆن)
  final bool start;

  @override
  Widget build(BuildContext context) {
    final desk = ProDesk.of(context);
    final base = DefaultTextStyle.of(context).style;
    final left = desk || start;
    final text = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: left ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Text(title,
            key: titleKey,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontWeight: desk ? FontWeight.w800 : FontWeight.w900, height: 1.3)),
        if (subtitle?.isNotEmpty ?? false)
          Text(subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: AppText.sm,
                  height: 1.4,
                  fontWeight: FontWeight.w600,
                  color: desk ? AppColors.muted : base.color?.withValues(alpha: .8))),
      ],
    );
    if (icon == null) return text;
    return Row(mainAxisSize: left ? MainAxisSize.max : MainAxisSize.min, children: [
      if (desk)
        ProIcon(icon!, color: color, size: 38)
      else
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: Color.lerp(color ?? AppColors.brand, Colors.white, .12),
            borderRadius: BorderRadius.circular(AppRadius.md),
            border: Border.all(color: Colors.white24),
          ),
          child: Icon(icon, color: Colors.white, size: 20),
        ),
      SizedBox(width: desk ? 12 : 10),
      Flexible(child: text),
    ]);
  }
}

/// چەرخی «لە کاردایە» لە ناو دوگمەیەکی سەرپەڕە، بە ڕەنگی خودی سەرپەڕەکە
class ProBarBusy extends StatelessWidget {
  const ProBarBusy({super.key});

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2, color: Theme.of(context).appBarTheme.foregroundColor),
      );
}

/// تابەکانی ژێر ناونیشان لە کۆمپیوتەر: ئایکۆن، ناو و ژمارە؛ هەڵبژێردراو هێڵێکی سەوزی لە ژێردایە
class ProTabStrip extends StatelessWidget implements PreferredSizeWidget {
  const ProTabStrip({super.key, required this.items, required this.at, required this.onTap, this.keys});

  final List<(IconData, String, int)> items;
  final int at;
  final ValueChanged<int> onTap;

  /// کلیلی هەر تابێک (بۆ تاقیکردنەوە)
  final Key Function(int i)? keys;

  @override
  Size get preferredSize => const Size.fromHeight(ProDesk.tabs);

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        shape: Border(bottom: BorderSide(color: AppColors.line)),
        child: SizedBox(
          height: ProDesk.tabs,
          width: double.infinity,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: ProDesk.side - 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, (icon, label, n)) in items.indexed) _tab(i, icon, label, n),
            ]),
          ),
        ),
      );

  Widget _tab(int i, IconData icon, String label, int n) {
    final on = i == at;
    final c = on ? AppColors.fg(AppColors.brand) : AppColors.muted;
    return Semantics(
      selected: on,
      button: true,
      child: InkWell(
        key: keys?.call(i),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.md)),
        onTap: () => onTap(i),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: IntrinsicWidth(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: 19, color: c),
                  const SizedBox(width: 8),
                  Text(label,
                      style: TextStyle(
                          fontSize: AppText.md,
                          fontWeight: on ? FontWeight.w800 : FontWeight.w700,
                          color: on ? AppColors.ink : AppColors.muted)),
                  if (n > 0) ...[
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                      decoration: BoxDecoration(
                          color: AppColors.fill(AppColors.hiVis), borderRadius: BorderRadius.circular(AppRadius.xl)),
                      child: Text('$n',
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.xs)),
                    ),
                  ],
                ]),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                height: 3,
                decoration: BoxDecoration(
                  color: on ? AppColors.brand : Colors.transparent,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(3)),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// ناوەڕۆک لە ناوەڕاست بە پانیی پەڕەکان (شاشەی زۆر پان: لاکان بەتاڵ دەمێننەوە)
class ProLane extends StatelessWidget {
  const ProLane({super.key, required this.child, this.maxWidth = ProWidth.page + 2 * ProDesk.side});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(constraints: BoxConstraints(maxWidth: maxWidth), child: child),
      );
}

/// فلتەرێکی خڕ: ئایکۆن، ناو و ژمارە. هەمان شێوە لە هەموو لیستەکاندا (تیم، گرووپ، جۆر)
class ProPill extends StatelessWidget {
  const ProPill({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
    this.count,
    this.dot,
    this.inkKey,
    this.dense = false,
  });

  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final IconData? icon;
  final int? count;

  /// ڕیزی دووەمی فلتەر: لە کۆمپیوتەر نزمترە (لە مۆبایل هەر 44 بۆ پەنجە)
  final bool dense;

  /// خاڵێکی ڕەنگاوڕەنگ لە پێش ناوەکە (دۆخ، یان ڕەنگی تیم لەسەر نەخشە)
  final Color? dot;
  final Key? inkKey;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.ink;
    final low = dense && MediaQuery.sizeOf(context).width >= 900;
    return Semantics(
      selected: selected,
      button: true,
      child: Material(
        color: selected ? AppColors.fill(AppColors.brand) : AppColors.surface,
        shape: StadiumBorder(side: BorderSide(color: selected ? AppColors.fill(AppColors.brand) : AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: inkKey,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: low ? 36 : 44),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: low ? 12 : 14, vertical: low ? 4 : 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (icon != null) ...[
                  Icon(icon, size: low ? 16 : 18, color: selected ? Colors.white : AppColors.muted),
                  const SizedBox(width: 7),
                ],
                if (dot != null) ...[
                  Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 7),
                ],
                Text(label,
                    style: TextStyle(
                        color: fg,
                        fontSize: low ? AppText.sm : null,
                        fontWeight: selected ? FontWeight.w800 : FontWeight.w700)),
                if (count != null) ...[
                  const SizedBox(width: 8),
                  Container(
                    constraints: const BoxConstraints(minWidth: 24),
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                    decoration: BoxDecoration(
                      color: selected ? const Color(0x33000000) : AppColors.wash,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: Text('$count',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: AppText.sm,
                            fontWeight: FontWeight.w800,
                            color: selected ? Colors.white : AppColors.muted)),
                  ),
                ],
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// خانەی گەڕان: لە کۆمپیوتەر [width] پانە و لە تەنیشت فلتەرەکانە، لە مۆبایل بە پانیی پەڕەکە
class ProSearch extends StatelessWidget {
  const ProSearch({
    super.key,
    required this.hint,
    required this.onChanged,
    this.controller,
    this.fieldKey,
    this.onClear,
  });

  final String hint;
  final ValueChanged<String> onChanged;
  final TextEditingController? controller;
  final Key? fieldKey;

  /// دوگمەی «×»: تەنها کاتێک شتێک نووسراوە دەردەکەوێت
  final VoidCallback? onClear;

  /// پانیی خانەکە لە شاشەی پان
  static const double width = 320;

  @override
  Widget build(BuildContext context) => TextField(
        key: fieldKey,
        controller: controller,
        onChanged: onChanged,
        textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(color: AppColors.muted, fontSize: AppText.md),
          prefixIcon: const Icon(Icons.search_rounded, size: 20),
          suffixIcon: onClear == null
              ? null
              : IconButton(tooltip: 'سڕینەوە', onPressed: onClear, icon: const Icon(Icons.close_rounded, size: 18)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl), borderSide: BorderSide(color: AppColors.line)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl), borderSide: BorderSide(color: AppColors.line)),
        ),
      );
}

/// ڕیزی فلتەر و گەڕان: شاشەی پان گەڕان لە کۆتایی هەمان ڕیزدایە؛ تەسک گەڕان لە سەرەوەیە و
/// فلتەرەکان یەک ڕیزی خشۆکن (لیستەکە ناکەوێتە خوارەوە)
class ProFilterRow extends StatelessWidget {
  const ProFilterRow({super.key, required this.filters, this.search, this.searchWidth = ProSearch.width});

  final List<Widget> filters;
  final Widget? search;
  final double searchWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        if (c.maxWidth < 760) {
          final line = SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              for (final (i, f) in filters.indexed) ...[if (i > 0) const SizedBox(width: 8), f],
            ]),
          );
          if (search == null) return Align(alignment: AlignmentDirectional.centerStart, child: line);
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            search!,
            if (filters.isNotEmpty) ...[
              const SizedBox(height: 10),
              Align(alignment: AlignmentDirectional.centerStart, child: line),
            ],
          ]);
        }
        final pills = Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: filters);
        if (search == null) return Align(alignment: AlignmentDirectional.centerStart, child: pills);
        return Row(children: [
          Expanded(child: pills),
          const SizedBox(width: 16),
          SizedBox(width: searchWidth, child: search),
        ]);
      });
}

/// 🌿 کارتی سەرەکیی پەڕە: هەمان سەوزی تۆخ لە هەموو بەشەکاندا، لۆگۆی کاڵ لە پشتەوە
class ProHero extends StatelessWidget {
  const ProHero({super.key, required this.child, this.padding, this.mark = false, this.onTap});

  final Widget child;
  final EdgeInsetsGeometry? padding;

  /// لۆگۆ وەک نیشانەی ئاوی لە گۆشەی کۆتایی
  final bool mark;
  final VoidCallback? onTap;

  /// نووسینی لاوەکی لەسەر سەوز
  static const soft = Color(0xCCFFFFFF);

  /// سەوزی کاڵ: ڕێژە و ئامادەبوون لەسەر کارتی تۆخ
  static const good = Color(0xFF7FE0A8);

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: Material(
          color: AppColors.brandDeep,
          child: Ink(
            decoration: const BoxDecoration(gradient: AppColors.emblemGradient),
            child: InkWell(
              onTap: onTap,
              child: Stack(children: [
                if (mark)
                  const PositionedDirectional(
                    end: -18,
                    top: -40,
                    child: ExcludeSemantics(child: Opacity(opacity: .07, child: AppEmblem(white: true, size: 190))),
                  ),
                Padding(padding: padding ?? const EdgeInsets.all(20), child: child),
              ]),
            ),
          ),
        ),
      );
}

/// ژمارەیەک لە خانەیەکی کاڵ لەسەر [ProHero]
class ProHeroStat extends StatelessWidget {
  const ProHeroStat(this.label, this.value, {super.key, this.dot, this.icon, this.note});

  final String label, value;
  final String? note;
  final Color? dot;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(14, 9, 12, 9),
        decoration: BoxDecoration(color: const Color(0x17FFFFFF), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(children: [
              if (dot != null) ...[
                Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 6),
              ],
              if (icon != null) ...[Icon(icon, size: 15, color: AppColors.goldSoft), const SizedBox(width: 6)],
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: AlignmentDirectional.centerStart,
                  child: Text(label,
                      maxLines: 1,
                      style: const TextStyle(color: ProHero.soft, fontSize: AppText.sm, fontWeight: FontWeight.w600)),
                ),
              ),
            ]),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(value,
                  maxLines: 1,
                  style: TextStyle(
                      fontFamily: AppTheme.display,
                      fontFamilyFallback: AppTheme.fallback,
                      color: Colors.white,
                      fontSize: AppText.h2,
                      fontWeight: FontWeight.w800,
                      height: 1.35)),
            ),
            if (note != null)
              Text(note!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: ProHero.soft, fontSize: AppText.xs, height: 1.4)),
          ],
        ),
      );
}
