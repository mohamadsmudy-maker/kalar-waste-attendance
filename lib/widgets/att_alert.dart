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
    if (_titleText.contains('؟') || _titleText.contains('نەکراو')) return AppColors.warn;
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
    ('سەیارە', Icons.local_shipping_rounded),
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
              // ── سەرپەڕە: باکگراوندی کاڵی ڕەنگی کارەکە + ئایکۆنی پڕ + ناونیشان ──
              Container(
                color: accent.withValues(alpha: AppColors.dark ? .16 : .07),
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(AppRadius.lg)),
                      child: IconTheme(
                        data: const IconThemeData(color: Colors.white, size: 25),
                        child: icon is Icon
                            ? Icon((icon as Icon).icon, color: Colors.white, size: 25)
                            : (icon ?? Icon(_defaultIcon)),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: DefaultTextStyle.merge(
                          style: TextStyle(
                              fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.ink, height: 1.35),
                          textAlign: TextAlign.start,
                          child: title ?? const SizedBox(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // ── ناوەڕۆک ──
              if (content != null)
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 16, 20, 2),
                    child: DefaultTextStyle.merge(
                      style: TextStyle(fontSize: 15, height: 1.65, color: AppColors.fg(Color(0xFF374151))),
                      child: content!,
                    ),
                  ),
                ),
              const SizedBox(height: 16),
              // ── دوگمەکان ──
              if (acts.isNotEmpty)
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 18),
                  child: acts.length <= 2
                      ? Row(
                          children: [
                            for (var k = 0; k < acts.length; k++) ...[
                              if (k > 0) const SizedBox(width: 10),
                              // کاری سەرەکی (دواهەمین) پانترە
                              Expanded(
                                flex: acts.length == 2 && k == 1 ? 6 : 5,
                                child: _ActionBox(danger: _danger, child: acts[k]),
                              ),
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
    const size = WidgetStatePropertyAll(Size(64, 50));
    final text = WidgetStatePropertyAll(TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, fontFamily: AppTheme.body));
    return Theme(
      data: Theme.of(context).copyWith(
        textButtonTheme: TextButtonThemeData(
          style: ButtonStyle(
            minimumSize: size,
            shape: WidgetStatePropertyAll(shape),
            textStyle: text,
            foregroundColor: WidgetStatePropertyAll(AppColors.ink),
            backgroundColor: WidgetStatePropertyAll(AppColors.wash),
          ),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: ButtonStyle(
            minimumSize: size,
            shape: WidgetStatePropertyAll(shape),
            textStyle: text,
            backgroundColor: danger
                ? WidgetStateProperty.resolveWith(
                    (st) => st.contains(WidgetState.disabled) ? AppColors.line : const Color(0xFFC0392B))
                : null,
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
