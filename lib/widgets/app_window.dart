// lib/widgets/app_window.dart
//
// 🪟 چوارچێوەی هاوبەشی هەموو پەنجەرەکان: سەرپەڕەی ڕەنگاوڕەنگ، ئایکۆن، دوگمەی داخستن،
// ناوەڕۆکی خشۆک و دوگمەی جێگیر. لە مۆبایل لە خوارەوە دێت، لە ویندۆز لە ناوەڕاست.
import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_sheet.dart';
import 'min_box.dart';
import 'pro_ui.dart';

/// 📄 لیست و زانیاری: هەمان ناوەڕۆکی پەنجەرە، بەڵام وەک پەیجێکی تەواو (نەک پەنجەرەی بچووک)
Future<T?> showAppPage<T>(BuildContext context, WidgetBuilder builder) => Navigator.of(context).push<T>(
      MaterialPageRoute(builder: (c) => AppPageScope(child: Builder(builder: builder))),
    );

/// ناوەڕۆکی پەنجەرەیەک لە ناو پەیجێکدایە؟ ([showAppPage])
class AppPageScope extends InheritedWidget {
  const AppPageScope({super.key, required super.child});

  static bool of(BuildContext context) => context.dependOnInheritedWidgetOfExactType<AppPageScope>() != null;

  @override
  bool updateShouldNotify(AppPageScope old) => false;
}

/// پەیجی هاوبەش بۆ هەموو چوارچێوەکانی پەنجەرە
class AppPageFrame extends StatelessWidget {
  const AppPageFrame({
    super.key,
    required this.title,
    this.titleKey,
    this.subtitle,
    this.icon,
    this.accent,
    this.trailing,
    this.children = const [],
    this.contentKey,
    this.body,
    this.footer,
    this.busy = false,
  });

  /// هەمان ئایکۆن و ڕەنگی پەنجەرەکە، تا پەیجەکان لە یەک نەچن
  final IconData? icon;
  final Color? accent;
  final String title;
  final Key? titleKey;
  final String? subtitle;
  final Widget? trailing;
  final List<Widget> children;
  final Key? contentKey;
  final Widget? body;
  final Widget? footer;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    return PopScope(
        canPop: !busy,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            backgroundColor: wide ? AppColors.paper : AppColors.surface,
            appBar: AppBar(
              titleSpacing: 4,
              title: Row(children: [
                if (icon != null) ...[
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: Color.lerp(accent ?? AppColors.brand, Colors.white, .12),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: Icon(icon, color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                ],
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                Text(title, key: titleKey, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                if (subtitle?.isNotEmpty ?? false)
                  Text(subtitle!,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: AppText.sm, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600)),
              ])),
              ]),
              actions: [if (trailing != null) Padding(padding: const EdgeInsetsDirectional.only(end: 12), child: Center(child: trailing))],
            ),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxWidth: wide ? ProWidth.form : 760),
                child: _content(context, wide),
              ),
            ),
            bottomNavigationBar: footer == null
                ? null
                : Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
                    decoration: BoxDecoration(color: AppColors.surface, border: Border(top: BorderSide(color: AppColors.line))),
                    child: SafeArea(
                      top: false,
                      // کۆمپیوتەر: دوگمەکە بە پانی ناوەڕۆکەکەیە، نەک هەموو شاشە
                      child: wide
                          ? Align(heightFactor: 1, child: SizedBox(width: 520, child: footer!))
                          : footer!,
                    ),
                  ),
          ),
        ),
      );
  }

  /// مۆبایل: پەڕەکە خۆی سپییە. کۆمپیوتەر: کارتێکی سپی لە ناوەڕاستی پاشبنەمای کاڵدا، وەک پەڕەکانی تر
  Widget _content(BuildContext context, bool wide) {
    final bottom = 24 + (footer == null ? MediaQuery.paddingOf(context).bottom : 0.0);
    if (!wide) return body ?? ListView(key: contentKey, padding: EdgeInsets.fromLTRB(16, 14, 16, bottom), children: children);
    if (body != null) {
      return Padding(
        padding: const EdgeInsets.all(20),
        child: ProCard(padding: EdgeInsets.zero, child: body!),
      );
    }
    return ListView(key: contentKey, padding: EdgeInsets.fromLTRB(16, 20, 16, bottom), children: [
      ProCard(
        padding: const EdgeInsets.fromLTRB(22, 18, 22, 22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    ]);
  }
}

/// کردنەوەی [AppWindow]: هەموو پەنجەرەکان بە هەمان ڕێکخستن
Future<T?> showAppWindow<T>(
  BuildContext context,
  WidgetBuilder builder, {
  double maxWidth = 600,
  bool dismissible = true,
}) =>
    showAppSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      backgroundColor: Colors.transparent,
      constraints: BoxConstraints(maxWidth: maxWidth),
      builder: builder,
    );

class AppWindow extends StatelessWidget {
  const AppWindow({
    super.key,
    required this.title,
    this.titleKey,
    this.subtitle,
    this.icon,
    this.accent,
    this.leading,
    this.trailing,
    this.children = const [],
    this.contentKey,
    this.body,
    this.footer,
    this.busy = false,
    this.onClose,
    this.panel,
    this.maxHeight = .94,
  });

  final String title;
  final Key? titleKey;
  final String? subtitle;
  final IconData? icon;
  final Color? accent;

  /// لە جیاتی [icon] (بۆ نموونە پیتی یەکەمی ناو)
  final Widget? leading;

  /// لە نێوان ناونیشان و دوگمەی داخستن (بۆ نموونە بڕی پارە)
  final Widget? trailing;
  final List<Widget> children;
  final Key? contentKey;

  /// لە جیاتی [children]: ناوەڕۆکێک کە خۆی خشۆکە
  final Widget? body;

  /// دوگمەکانی خوارەوە: هەمیشە دیارن
  final Widget? footer;

  /// لە کاتی ناردن داناخرێت
  final bool busy;
  final VoidCallback? onClose;

  /// ڕەنگی تاریکی پەنجەرە (بۆ شاشەکانی نەخشە)؛ دەقەکان سپی دەبن
  final Color? panel;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    if (AppPageScope.of(context)) {
      return AppPageFrame(
          title: title,
          titleKey: titleKey,
          subtitle: subtitle,
          icon: icon,
          accent: accent,
          trailing: trailing,
          contentKey: contentKey,
          body: body,
          footer: footer,
          busy: busy,
          children: children);
    }
    final a = accent ?? AppColors.brand;
    final bg = panel ?? AppColors.surface;
    final dark = panel != null;
    final dialog = AppSheetScope.isDialog(context);
    final tint = Color.alphaBlend(a.withValues(alpha: dark ? .22 : .13), bg);
    return PopScope(
      canPop: !busy,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * maxHeight),
            child: Material(
              color: bg,
              borderRadius: dialog ? BorderRadius.circular(28) : const BorderRadius.vertical(top: Radius.circular(30)),
              clipBehavior: Clip.antiAlias,
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [tint, bg],
                    ),
                  ),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (!dialog)
                      Container(
                        margin: const EdgeInsets.only(top: 10),
                        width: 46,
                        height: 5,
                        decoration: BoxDecoration(
                          color: dark ? Colors.white38 : AppColors.outlineStrong,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 12, 10),
                      child: Row(children: [
                        if (leading != null || icon != null) ...[
                          leading ??
                              Container(
                                width: 52,
                                height: 52,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [Color.lerp(a, Colors.white, .16)!, a],
                                  ),
                                  boxShadow: [
                                    BoxShadow(color: a.withValues(alpha: .35), blurRadius: 14, offset: const Offset(0, 5)),
                                  ],
                                ),
                                child: Icon(icon, color: Colors.white, size: 26),
                              ),
                          const SizedBox(width: 14),
                        ],
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(title,
                                key: titleKey,
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: AppText.xl,
                                    color: dark ? Colors.white : AppColors.ink)),
                            if (subtitle?.isNotEmpty ?? false)
                              Text(subtitle!,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                      color: dark ? Colors.white70 : AppColors.muted,
                                      fontWeight: FontWeight.w700,
                                      fontSize: AppText.sm)),
                          ]),
                        ),
                        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'داخستن',
                          style: IconButton.styleFrom(
                            backgroundColor: dark ? Colors.white12 : AppColors.wash,
                            foregroundColor: dark ? Colors.white : AppColors.muted,
                          ),
                          onPressed: busy ? null : onClose ?? () => Navigator.of(context).pop(),
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ]),
                    ),
                  ]),
                ),
                Flexible(
                  child: body ??
                      SingleChildScrollView(
                        key: contentKey,
                        padding: EdgeInsets.fromLTRB(
                            18, 6, 18, 18 + (footer == null ? MediaQuery.paddingOf(context).bottom : 0)),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: children,
                        ),
                      ),
                ),
                if (footer != null)
                  Container(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                    decoration: BoxDecoration(
                      color: bg,
                      border: Border(top: BorderSide(color: dark ? Colors.white12 : AppColors.line)),
                    ),
                    child: SafeArea(top: false, child: footer!),
                  ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// ڕیزێکی کردار لەناو پەنجەرە: ئایکۆنی ڕەنگاوڕەنگ، ناونیشان و ڕوونکردنەوە
class AppWindowAction extends StatelessWidget {
  const AppWindowAction({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.color,
    this.danger = false,
    this.selected = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Color? color;
  final bool danger;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = danger ? AppColors.absent : color ?? AppColors.brand;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: selected ? c : AppColors.line, width: selected ? 1.8 : 1.2),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Semantics(
        button: true,
        selected: selected,
        child: Material(
          color: selected ? Color.alphaBlend(c.withValues(alpha: .08), AppColors.surface) : AppColors.surface,
          shape: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: c, size: 23),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: AppText.lg, color: danger ? c : AppColors.ink)),
                    if (subtitle?.isNotEmpty ?? false)
                      Text(subtitle!, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.45)),
                  ]),
                ),
                const SizedBox(width: 8),
                Icon(selected ? Icons.check_circle_rounded : Icons.chevron_right_rounded,
                    color: selected ? c : AppColors.muted, size: 22),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// تێبینییەکی ڕەنگاوڕەنگ لەناو پەنجەرە
class AppWindowNote extends StatelessWidget {
  const AppWindowNote(this.text, {super.key, this.icon = Icons.info_outline_rounded, this.color});

  final String text;
  final IconData icon;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final c = color ?? AppColors.brand;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: c.withValues(alpha: .08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: c.withValues(alpha: .22)),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: c),
        const SizedBox(width: 10),
        Expanded(
          child: Text(text, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, height: 1.5)),
        ),
      ]),
    );
  }
}

/// دوگمەی سەرەکیی خوارەوەی پەنجەرە
Widget appWindowButton({required String label, required VoidCallback? onPressed, IconData? icon, Color? color, Key? key}) =>
    MinBox(
      height: 52,
      child: FilledButton.icon(
        key: key,
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.fill(color ?? AppColors.brand),
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        ),
        onPressed: onPressed,
        icon: icon == null ? null : Icon(icon),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
      ),
    );

/// 🖼️ بینەری وێنە: پاشبنەمای تاریک، گەورەکردن بە پەنجە یان ماوس، و دوگمەی داخستن
Future<void> showPhotoViewer(BuildContext context, ImageProvider image, {String title = 'وێنە'}) => showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (c) {
        final size = MediaQuery.sizeOf(c);
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            backgroundColor: const Color(0xFF10151A),
            insetPadding: const EdgeInsets.all(14),
            constraints: BoxConstraints(maxWidth: 1000, maxHeight: size.height * .94),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(18, 8, 8, 8),
                child: Row(children: [
                  Expanded(
                    child: Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.lg)),
                  ),
                  IconButton(
                    tooltip: 'داخستن',
                    style: IconButton.styleFrom(backgroundColor: Colors.white12, foregroundColor: Colors.white),
                    onPressed: () => Navigator.of(c).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ]),
              ),
              Flexible(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: Image(
                    image: image,
                    fit: BoxFit.contain,
                    semanticLabel: title,
                    loadingBuilder: (_, child, p) => p == null
                        ? child
                        : const SizedBox(
                            height: 220,
                            child: Center(child: CircularProgressIndicator(color: Colors.white)),
                          ),
                    errorBuilder: (_, _, _) => const Padding(
                      padding: EdgeInsets.all(32),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        Icon(Icons.broken_image_rounded, color: Colors.white54, size: 48),
                        SizedBox(height: 10),
                        Text('وێنەکە بار نەبوو. ئینتەرنێت بپشکنە و دووبارە بیکەرەوە.',
                            textAlign: TextAlign.center, style: TextStyle(color: Colors.white70)),
                      ]),
                    ),
                  ),
                ),
              ),
            ]),
          ),
        );
      },
    );
