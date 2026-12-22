import 'package:flutter/material.dart';

import '../theme.dart';

/// لە شاشەی پان (ویندۆز/وێب) پەڕەکانی خوارەوە وەک پەنجەرەیەکی ناوەڕاست
/// دەکرێنەوە؛ لە مۆبایل وەک پێشوو لە خوارەوە دێنە سەرەوە.
const double kSheetDialogBreakpoint = 840;

/// ئایا ئەم پەڕەیە وەک پەنجەرەی ناوەڕاست کراوەتەوە (دەستگرەی ڕاکێشان پێویست نییە)
class AppSheetScope extends InheritedWidget {
  const AppSheetScope({super.key, required this.dialog, required super.child});

  final bool dialog;

  static bool isDialog(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppSheetScope>()?.dialog ??
      false;

  @override
  bool updateShouldNotify(AppSheetScope old) => old.dialog != dialog;
}

bool useSheetDialog(BuildContext context) {
  final s = MediaQuery.sizeOf(context);
  return s.width >= kSheetDialogBreakpoint && s.height >= 480;
}

/// جێگرەوەی [showModalBottomSheet]: هەمان پارامیتەرەکان
Future<T?> showAppSheet<T>({
  required BuildContext context,
  required WidgetBuilder builder,
  bool isScrollControlled = false,
  bool useSafeArea = false,
  Color? backgroundColor,
  BoxConstraints? constraints,
  ShapeBorder? shape,
  bool? showDragHandle,
  bool isDismissible = true,
  bool enableDrag = true,
  Color? barrierColor,
}) {
  if (!useSheetDialog(context)) {
    return showModalBottomSheet<T>(
      context: context,
      builder: (c) => AppSheetScope(dialog: false, child: builder(c)),
      isScrollControlled: isScrollControlled,
      useSafeArea: useSafeArea,
      backgroundColor: backgroundColor,
      constraints: constraints,
      shape: shape,
      // پەڕەی ڕوون دەستگرەی خۆی هەیە: دەستگرەی دووەم (لە تیمەوە) دانانرێت
      showDragHandle: showDragHandle ?? (backgroundColor == Colors.transparent ? false : null),
      isDismissible: isDismissible,
      enableDrag: enableDrag,
      barrierColor: barrierColor,
    );
  }
  final size = MediaQuery.sizeOf(context);
  final maxW = (constraints?.maxWidth ?? 600).clamp(360.0, size.width - 64);
  return showDialog<T>(
    context: context,
    barrierDismissible: isDismissible,
    barrierColor: barrierColor,
    builder: (c) => Dialog(
      backgroundColor: backgroundColor ?? AppColors.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
      // بێ ئەمە dialogTheme هەموو پەنجەرەکان لە پانیی 520 دەبەستێت
      constraints: BoxConstraints(maxWidth: maxW.toDouble()),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxW.toDouble(),
          maxHeight: size.height * .9,
        ),
        child: AppSheetScope(
          dialog: true,
          child: Padding(
            padding: EdgeInsets.only(top: (showDragHandle ?? false) ? 14 : 0),
            child: Builder(builder: builder),
          ),
        ),
      ),
    ),
  );
}

/// ناوەڕۆکی پەڕە لە شاشەی پان بە پانییەکی خوێندنەوەیی لە ناوەڕاست
class WideBody extends StatelessWidget {
  const WideBody({super.key, required this.child, this.maxWidth = 980});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) => c.maxWidth <= maxWidth
        ? child
        : Align(
            alignment: Alignment.topCenter,
            child: SizedBox(width: maxWidth, height: c.maxHeight, child: child),
          ),
  );
}
