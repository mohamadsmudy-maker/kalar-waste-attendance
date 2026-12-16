import 'package:flutter/material.dart';

import '../theme.dart';

/// 🪟 پەنجەرەی پرسیار/ئاگاداری بە یەک شێوەی ڕێک بۆ هەموو ئەپەکە.
/// هەمان پارامەتەرەکانی AlertDialog: icon، title، content، actions.
class AttAlert extends StatelessWidget {
  const AttAlert({super.key, this.icon, this.title, this.content, this.actions});

  final Widget? icon;
  final Widget? title;
  final Widget? content;
  final List<Widget>? actions;

  /// ڕەنگی ئایکۆن (ئەگەر دانرابێت) بۆ باکگراوندی بازنەکە
  String get _titleText {
    final t = title;
    return t is Text ? (t.data ?? '') : '';
  }

  bool get _danger => RegExp('سڕینەوە|ڕەتکردنەوە|لابردن|هەڵوەشاندنەوە|ساختە|پاککردنەوە').hasMatch(_titleText);

  Color _accent(BuildContext context) {
    final i = icon;
    if (i is Icon && i.color != null) return i.color!;
    if (_danger) return AppColors.danger;
    if (_titleText.contains('؟')) return const Color(0xFFE08A00);
    return AppColors.brand;
  }

  IconData get _defaultIcon => _danger
      ? Icons.delete_outline_rounded
      : _titleText.contains('؟')
      ? Icons.help_outline_rounded
      : Icons.info_outline_rounded;

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    final acts = actions ?? const [];
    final wide = MediaQuery.sizeOf(context).width > 600;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: wide ? 40 : 18, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 500),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── سەرپەڕە: هێڵی ڕەنگ + ئایکۆن + ناونیشان ──
              Container(height: 5, color: accent),
              Padding(
                padding: const EdgeInsets.fromLTRB(22, 20, 22, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.lg)),
                      child: IconTheme(
                        data: IconThemeData(color: accent, size: 25),
                        child: icon is Icon ? Icon((icon as Icon).icon, color: accent, size: 25) : (icon ?? Icon(_defaultIcon)),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DefaultTextStyle.merge(
                        style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.ink, height: 1.35),
                        textAlign: TextAlign.start,
                        child: title ?? const SizedBox(),
                      ),
                    ),
                  ],
                ),
              ),
              // ── ناوەڕۆک ──
              if (content != null)
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(22, 14, 22, 4),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(fontSize: AppText.md, height: 1.65, color: AppColors.fg(Color(0xFF374151))),
                      child: content!,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              // ── دوگمەکان ──
              if (acts.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                  decoration: BoxDecoration(
                    color: AppColors.wash,
                    border: Border(top: BorderSide(color: AppColors.line)),
                  ),
                  child: acts.length <= 2
                      ? Row(
                          children: [
                            for (var k = 0; k < acts.length; k++) ...[
                              if (k > 0) const SizedBox(width: 10),
                              Expanded(child: _ActionBox(danger: _danger, child: acts[k])),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var k = acts.length - 1; k >= 0; k--) ...[
                              _ActionBox(danger: _danger, child: acts[k]),
                              if (k > 0) const SizedBox(height: 8),
                            ],
                          ],
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// دوگمەکان بەرزییەکی یەکسان و پانی تەواویان هەیە
class _ActionBox extends StatelessWidget {
  const _ActionBox({required this.child, this.danger = false});

  final Widget child;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)));
    const size = WidgetStatePropertyAll(Size(64, 48));
    final text = WidgetStatePropertyAll(TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, fontFamily: AppTheme.body));
    return Theme(
      data: Theme.of(context).copyWith(
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(
            minimumSize: size,
            shape: WidgetStatePropertyAll(shape),
            textStyle: text,
            foregroundColor: WidgetStatePropertyAll(AppColors.ink),
            backgroundColor: WidgetStatePropertyAll(Colors.white),
            side: WidgetStatePropertyAll(BorderSide(color: AppColors.line)),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: ButtonStyle(
            minimumSize: size,
            shape: WidgetStatePropertyAll(shape),
            textStyle: text,
          ).merge(Theme.of(context).filledButtonTheme.style),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: ButtonStyle(minimumSize: size, shape: WidgetStatePropertyAll(shape), textStyle: text),
        ),
      ),
      child: child,
    );
  }
}
