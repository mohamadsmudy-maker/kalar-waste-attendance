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

  bool get _danger => RegExp('سڕ|ڕەتکردنەوە|لابردن|لاببر|هەڵوەشاندنەوە|ساختە|پاککردنەوە').hasMatch(_titleText);

  Color _accent(BuildContext context) {
    final i = icon;
    if (i is Icon && i.color != null) return i.color!;
    if (_danger) return const Color(0xFFC0392B);
    // پرسیاری ئاسایی (چوونەدەرەوە؟ ناردن؟) سەوزی ئەپە؛ پرتەقاڵی تەنها بۆ کارێک کە نەکرا
    if (_titleText.contains('نەکراو') || _titleText.contains('نەنێردرا')) return AppColors.warn;
    return AppColors.brand;
  }

  /// ئایکۆنی گونجاو بەپێی ناونیشان: یەکەم وشەی دۆزراوە
  static const _icons = <(String, IconData)>[
    ('ساختە', Icons.gpp_maybe_rounded),
    ('سڕ|لابردن|لاببر|پاککردنەوە', Icons.delete_outline_rounded),
    ('ڕەتکردنەوە', Icons.block_rounded),
    ('هەڵوەشاندنەوە', Icons.undo_rounded),
    ('پاشەکەوت نەکرا', Icons.save_outlined),
    ('نەنێردرا', Icons.outbox_rounded),
    ('ناردن', Icons.send_rounded),
    ('چوونەدەرەوە|کۆتایی کار', Icons.logout_rounded),
    ('وەرت نەگرتووە', Icons.report_gmailerrorred_rounded),
    ('پاسۆرد', Icons.password_rounded),
    ('کارتی نوێ|باج', Icons.badge_outlined),
    ('مۆبایل', Icons.phone_android_rounded),
    ('ئەکاونت', Icons.manage_accounts_rounded),
    ('وێنە', Icons.photo_camera_outlined),
    ('دۆلار', Icons.currency_exchange_rounded),
    ('پشوو', Icons.event_available_rounded),
    ('هۆکار|لێبڕین', Icons.gavel_rounded),
    ('کیلۆمەتر', Icons.speed_rounded),
    ('ژماردن', Icons.fact_check_outlined),
    ('هێنایەوە|مەخزەن', Icons.assignment_return_outlined),
    ('جل', Icons.checkroom_rounded),
    ('وەرشە', Icons.build_rounded),
    ('ئۆتۆمبێل', Icons.local_shipping_rounded),
    ('وەشان', Icons.system_update_rounded),
    ('هەڵگیراو', Icons.cloud_upload_outlined),
    ('ناو', Icons.edit_rounded),
    ('؟', Icons.help_outline_rounded),
  ];

  IconData get _defaultIcon {
    final t = _titleText;
    for (final (k, i) in _icons) {
      if (RegExp(k).hasMatch(t)) return i;
    }
    return Icons.info_outline_rounded;
  }

  @override
  Widget build(BuildContext context) {
    final accent = _accent(context);
    final acts = actions ?? const [];
    final wide = MediaQuery.sizeOf(context).width > 600;
    final simple = content is Text;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AppColors.surface,
        surfaceTintColor: Colors.transparent,
        insetPadding: EdgeInsets.symmetric(horizontal: wide ? 40 : 20, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 480),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── سەرپەڕە: ڕەنگی نەرم + ئایکۆنی گەورە لەناو هالەدا ──
              Container(
                height: 108,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [accent.withValues(alpha: .20), accent.withValues(alpha: .04)],
                  ),
                ),
                child: TweenAnimationBuilder<double>(
                  tween: Tween(begin: .55, end: 1),
                  duration: const Duration(milliseconds: 420),
                  curve: Curves.easeOutBack,
                  builder: (context, t, child) => Transform.scale(scale: t, child: child),
                  child: Container(
                    width: 84,
                    height: 84,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(shape: BoxShape.circle, color: accent.withValues(alpha: .14)),
                    child: Container(
                      width: 62,
                      height: 62,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color.lerp(accent, Colors.white, .18)!, accent],
                        ),
                        boxShadow: [BoxShadow(color: accent.withValues(alpha: .45), blurRadius: 16, offset: const Offset(0, 6))],
                      ),
                      child: IconTheme(
                        data: const IconThemeData(color: Colors.white, size: 30),
                        child: icon is Icon ? Icon((icon as Icon).icon, color: Colors.white, size: 30) : (icon ?? Icon(_defaultIcon)),
                      ),
                    ),
                  ),
                ),
              ),
              // ── ناونیشان ──
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 6, 24, 0),
                child: DefaultTextStyle.merge(
                  style: TextStyle(fontSize: AppText.xl + 1, fontWeight: FontWeight.w900, color: AppColors.ink, height: 1.35),
                  textAlign: TextAlign.center,
                  child: title ?? const SizedBox(),
                ),
              ),
              // ── ناوەڕۆک ──
              if (content != null)
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(24, 10, 24, 2),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(fontSize: AppText.md, height: 1.7, color: AppColors.fg(const Color(0xFF4B5563))),
                      textAlign: simple ? TextAlign.center : TextAlign.start,
                      child: content!,
                    ),
                  ),
                ),
              const SizedBox(height: 20),
              // ── دوگمەکان ──
              if (acts.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                  child: acts.length <= 2
                      ? Row(
                          children: [
                            for (var k = 0; k < acts.length; k++) ...[
                              if (k > 0) const SizedBox(width: 10),
                              Expanded(flex: acts.length == 2 && k == 1 ? 6 : 5, child: _ActionBox(accent: accent, child: acts[k])),
                            ],
                          ],
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var k = acts.length - 1; k >= 0; k--) ...[
                              _ActionBox(accent: accent, child: acts[k]),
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

/// دوگمەکان بەرزییەکی یەکسان و پانی تەواویان هەیە؛ دوگمەی سەرەکی بە ڕەنگی هۆشدارییەکە
class _ActionBox extends StatelessWidget {
  const _ActionBox({required this.child, required this.accent});

  final Widget child;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    const shape = RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)));
    const size = WidgetStatePropertyAll(Size(64, 50));
    final text = WidgetStatePropertyAll(TextStyle(
        fontSize: AppText.lg, fontWeight: FontWeight.w800, fontFamily: AppTheme.body, fontFamilyFallback: AppTheme.fallback));
    final theme = Theme.of(context);
    return Theme(
      data: theme.copyWith(
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(
            minimumSize: size,
            shape: WidgetStatePropertyAll(shape),
            textStyle: text,
            foregroundColor: WidgetStatePropertyAll(AppColors.ink),
            backgroundColor: WidgetStatePropertyAll(AppColors.wash),
            side: const WidgetStatePropertyAll(BorderSide.none),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: (theme.filledButtonTheme.style ?? const ButtonStyle()).merge(ButtonStyle(
            minimumSize: size,
            shape: WidgetStatePropertyAll(shape),
            textStyle: text,
            backgroundColor: WidgetStatePropertyAll(accent),
            foregroundColor: const WidgetStatePropertyAll(Colors.white),
            elevation: const WidgetStatePropertyAll(0),
          )),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: ButtonStyle(minimumSize: size, shape: WidgetStatePropertyAll(shape), textStyle: text),
        ),
      ),
      child: child,
    );
  }
}
