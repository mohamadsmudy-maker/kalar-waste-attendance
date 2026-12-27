// 🧾 پەڕەی کردارەکان (لە خوارەوە دەردەکەوێت): سەرپەڕە + کۆمەڵە کردار بە ئایکۆنی ڕەنگاوڕەنگ
// لە جیاتی مینیوی ئاسایی (PopupMenu) بۆ کرێکار و بۆ «⋮»ی سەرەوە.
import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/app_sheet.dart';

class SheetAction {
  const SheetAction(this.value, this.icon, this.title, {this.subtitle, this._color, this.enabled = true});

  final String value;
  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? _color;

  /// false = دیارە بەڵام کاڵ و دەست لێدانی ناکرێت
  final bool enabled;
  Color get color => _color ?? AppColors.brand;
}

class SheetSection {
  const SheetSection(this.title, this.actions, {this.grid = false});

  /// null = بێ ناونیشان
  final String? title;
  final List<SheetAction> actions;

  /// true = خانەی چوارگۆشە لە تەنیشت یەک (بۆ دەستپێگەیشتنی خێرا)
  final bool grid;
}

/// شوێنی سکڕۆڵی هەر مەنیوێک، بۆ ئەوەی دوای گەڕانەوە لە هەمان شوێن بکرێتەوە
final Map<String, double> _sheetOffsets = {};

/// مەنیوەکە لە سەرەتاوە دەکرێتەوە (نەک لە شوێنی پێشوو)
void resetActionSheetScroll(String key) => _sheetOffsets.remove(key);

/// کردارێک هەڵدەبژێرێت ← value، یان null
/// [memoryKey]: شوێنی سکڕۆڵ لەبیر دەکات تا جاری داهاتوو لە هەمان شوێن بکرێتەوە
Future<String?> showActionSheet(BuildContext context,
    {required Widget header, required List<SheetSection> sections, String? memoryKey}) {
  final controller = ScrollController(initialScrollOffset: memoryKey == null ? 0 : _sheetOffsets[memoryKey] ?? 0);
  if (memoryKey != null) controller.addListener(() => _sheetOffsets[memoryKey] = controller.offset);
  final visible = [
    for (final s in sections)
      if (s.actions.isNotEmpty) s,
  ];
  return showAppSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: false,
    backgroundColor: Colors.transparent,
    barrierColor: const Color(0x8C0B1F14),
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88, maxWidth: 600),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.paper,
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // سەرپەڕە: هەمان ڕەنگی نەرمی پەنجەرەکانی تر + دوگمەی داخستن
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [AppColors.mint, AppColors.paper],
                  ),
                ),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!AppSheetScope.isDialog(ctx))
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      width: 46,
                      height: 5,
                      decoration: BoxDecoration(color: AppColors.outlineStrong, borderRadius: BorderRadius.circular(3)),
                    ),
                  Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 12, 8),
                    child: Row(children: [
                      Expanded(child: header),
                      const SizedBox(width: 8),
                      IconButton(
                        tooltip: 'داخستن',
                        style: IconButton.styleFrom(
                            backgroundColor: AppColors.surface, foregroundColor: AppColors.muted),
                        onPressed: () => Navigator.pop(ctx),
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ]),
                  ),
                ]),
              ),
              Flexible(
                child: ListView(
                  controller: controller,
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                  children: [
                    for (final s in visible) ...[
                      if (s.title != null)
                        Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(8, 12, 8, 6),
                          child: Text(
                            s.title!,
                            style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted),
                          ),
                        )
                      else
                        const SizedBox(height: 8),
                      if (s.grid)
                        _ActionGrid(s.actions)
                      else
                        DecoratedBox(
                          decoration: BoxDecoration(
                            color: AppColors.surface,
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            border: Border.all(color: AppColors.line),
                          ),
                          child: Column(
                            children: [
                              for (var i = 0; i < s.actions.length; i++) ...[
                                if (i > 0) Divider(height: 1, indent: 70, endIndent: 14, color: AppColors.line),
                                _ActionRow(s.actions[i], first: i == 0, last: i == s.actions.length - 1),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

/// خانەکان: هەر ڕیزێک تا ٣ (یان ٤ ئەگەر ڕێک ٤ بن)
class _ActionGrid extends StatelessWidget {
  const _ActionGrid(this.actions);

  final List<SheetAction> actions;

  @override
  Widget build(BuildContext context) {
    final per = actions.length == 4 ? 4 : (actions.length < 3 ? actions.length : 3);
    final rows = <List<SheetAction>>[
      for (var i = 0; i < actions.length; i += per)
        actions.sublist(i, i + per > actions.length ? actions.length : i + per),
    ];
    return Column(
      children: [
        for (var r = 0; r < rows.length; r++) ...[
          if (r > 0) const SizedBox(height: 10),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < per; i++) ...[
                  if (i > 0) const SizedBox(width: 10),
                  Expanded(child: i < rows[r].length ? _ActionTile(rows[r][i]) : const SizedBox()),
                ],
              ],
            ),
          ),
        ],
      ],
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile(this.a);

  final SheetAction a;

  @override
  Widget build(BuildContext context) {
    final tile = Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        side: BorderSide(color: AppColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: a.enabled ? () => Navigator.pop(context, a.value) : null,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 14, 6, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: a.color.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(a.icon, color: a.color, size: 24),
              ),
              const SizedBox(height: 8),
              Text(
                a.title,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.ink, height: 1.25),
              ),
              if (a.subtitle != null)
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Text(
                    a.subtitle!,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, height: 1.25),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return a.enabled ? tile : Opacity(opacity: 0.5, child: tile);
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow(this.a, {required this.first, required this.last});

  final SheetAction a;
  final bool first, last;

  @override
  Widget build(BuildContext context) {
    final danger = a.color == AppColors.absent;
    final row = InkWell(
      borderRadius: BorderRadius.vertical(
        top: first ? const Radius.circular(AppRadius.xl) : Radius.zero,
        bottom: last ? const Radius.circular(AppRadius.xl) : Radius.zero,
      ),
      onTap: a.enabled ? () => Navigator.pop(context, a.value) : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: a.color.withValues(alpha: 0.11),
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Icon(a.icon, color: a.color, size: 23),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a.title,
                    style: TextStyle(
                      fontSize: AppText.lg,
                      fontWeight: FontWeight.w800,
                      color: danger ? AppColors.absent : AppColors.ink,
                    ),
                  ),
                  if (a.subtitle != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        a.subtitle!,
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.3),
                      ),
                    ),
                ],
              ),
            ),
            if (a.enabled)
              Icon(Icons.chevron_right_rounded, color: AppColors.outlineStrong)
            else
              Icon(Icons.lock_rounded, color: AppColors.outlineStrong, size: 18),
          ],
        ),
      ),
    );
    return a.enabled ? row : Opacity(opacity: 0.5, child: row);
  }
}

/// سەرپەڕەی کەسێک: بازنەی پیتی یەکەم + ناو + زانیارییەکان (پیلی ڕەنگاوڕەنگ)
class SheetPersonHeader extends StatelessWidget {
  const SheetPersonHeader({super.key, required this.name, this.pills = const [], this.icon});

  final String name;
  final List<(String, Color)> pills;

  /// لە جیاتی پیتی یەکەم
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final initial = name.trim().isEmpty ? '؟' : name.trim().characters.first;
    return Row(
      children: [
        Container(
          width: 54,
          height: 54,
          alignment: Alignment.center,
          decoration: const BoxDecoration(shape: BoxShape.circle, gradient: AppColors.gradient),
          child: icon != null
              ? Icon(icon, color: Colors.white, size: 28)
              : Text(
                  initial,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900),
                ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.ink),
              ),
              if (pills.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final (t, c) in pills)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                        decoration: BoxDecoration(
                          color: c.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                        ),
                        child: Text(
                          t,
                          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: c),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
