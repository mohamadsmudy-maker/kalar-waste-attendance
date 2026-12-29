// lib/screens/attendance_widgets.dart
//
// بەشە هاوبەشەکانی شاشەکانی ئامادەنەبوون (چاودێر و سەرپەرشتیار).

import '../theme.dart';
import '../widgets/pro_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:geolocator/geolocator.dart';
import 'package:image_picker/image_picker.dart';

import '../services/attendance_service.dart';
import '../services/digits.dart';
import '../services/fine_doc_pdf.dart';
import '../services/duty_service.dart' show WorkerShift;
import '../services/features.dart';
import '../widgets/att_alert.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_window.dart';
import '../widgets/min_box.dart';

// ڕەنگی دۆخەکان بۆ نووسین و ئایکۆن: لە دۆخی تاریکدا کاڵتر دەبن بۆ ئەوەی بخوێنرێنەوە.
// بۆ پاشبنەمای دوگمە (نووسینی سپی لەسەرە) AppColors.fill(...) بەکاربهێنە.
Color get attGreen => Color(AppColors.dark ? 0xFF36A36F : 0xFF14563C); // سەوزی شارەوانی (بۆ «ئامادە» یش)
Color get attRed => Color(AppColors.dark ? 0xFFEE6257 : 0xFFC23B30);
Color get attOrange => AppColors.hiVisText; // پرتەقاڵی جلی کرێکاران
Color get attBlue => Color(AppColors.dark ? 0xFF5B8FEE : 0xFF2D6BCF);

/// جۆری پەیامی کورت (toast)
enum AttToast { ok, error, info, warn }

/// 💬 پەیامی کورتی خوارەوە: هێڵی ڕەنگ، ئایکۆن، دوگمەی کار. بە لایەکدا دەخزێت.
/// [ok] = false → هەڵە؛ [kind] ئەگەر دانرا لەسەر [ok] زاڵە؛ تەنها [icon] = زانیاری (بێ لایەن).
void attSnack(BuildContext context, String msg,
    {bool ok = true, AttToast? kind, IconData? icon, String? actionLabel, VoidCallback? onAction}) {
  final k = kind ?? (!ok ? AttToast.error : (icon != null ? AttToast.info : AttToast.ok));
  // نیشانەکە خۆی لە ئایکۆنەکەدایە؛ ئیمۆجی دووبارەی مەکە
  final text = msg
      .replaceAll(RegExp(r'^\s*[✅❌⚠]\uFE0F?\s*|\s*[✅❌⚠]\uFE0F?\s*$'), '')
      .replaceAll(RegExp(r'\s*[✅❌⚠]\uFE0F?\s*'), '. ');
  final (Color c, IconData ic) = switch (k) {
    AttToast.ok => (const Color(0xFF34C77B), Icons.check_rounded),
    AttToast.error => (const Color(0xFFFF6B6B), Icons.error_outline_rounded),
    AttToast.info => (const Color(0xFF6BA4FF), Icons.info_outline_rounded),
    AttToast.warn => (const Color(0xFFFFB84D), Icons.warning_amber_rounded),
  };
  final wide = MediaQuery.sizeOf(context).width > 700;
  // دەقی درێژ کاتی زیاتری دەوێت بۆ خوێندنەوە
  final base = actionLabel != null ? 4200 : (k == AttToast.ok ? 2400 : 3800);
  final dur = Duration(milliseconds: (base + text.length * 25).clamp(2800, 8000));
  final m = ScaffoldMessenger.of(context);
  m.hideCurrentSnackBar();
  m.showSnackBar(SnackBar(
    behavior: SnackBarBehavior.floating,
    width: wide ? 480 : null,
    margin: wide ? null : const EdgeInsets.fromLTRB(14, 0, 14, 16),
    elevation: 0,
    padding: EdgeInsets.zero,
    clipBehavior: Clip.antiAlias,
    dismissDirection: DismissDirection.horizontal,
    duration: dur,
    backgroundColor: Colors.transparent,
    content: Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF16231D),
          borderRadius: BorderRadius.circular(AppRadius.xl - 2),
          border: Border.all(color: c.withValues(alpha: .35)),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: .28), blurRadius: 22, offset: const Offset(0, 8)),
            BoxShadow(color: c.withValues(alpha: .16), blurRadius: 18),
          ],
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 14, 12),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [c.withValues(alpha: .32), c.withValues(alpha: .12)],
                  ),
                  borderRadius: BorderRadius.circular(AppRadius.md + 1),
                ),
                child: Icon(icon ?? ic, size: 22, color: c),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(text,
                    style: const TextStyle(color: Colors.white, fontSize: AppText.md, fontWeight: FontWeight.w700, height: 1.5)),
              ),
              if (actionLabel != null) ...[
                const SizedBox(width: 8),
                TextButton(
                  style: TextButton.styleFrom(
                    foregroundColor: c,
                    backgroundColor: c.withValues(alpha: .14),
                    minimumSize: const Size(0, 36),
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
                    textStyle: TextStyle(
                        fontFamily: AppTheme.body, fontFamilyFallback: AppTheme.fallback, fontWeight: FontWeight.w900, fontSize: AppText.md),
                  ),
                  onPressed: () {
                    m.hideCurrentSnackBar();
                    onAction?.call();
                  },
                  child: Text(actionLabel),
                ),
              ],
            ]),
          ),
          // هێڵی ڕەنگی جۆری پەیامەکە
          Container(height: 3, color: c.withValues(alpha: .75)),
        ]),
      ),
    ),
  ));
}

/// 🕐 هەموو کاتێک بە ١٢ کاتژمێری: "1:30 د.ن" (نەک "13:30")
String attTime(DateTime t) => attPretty(_hm24(t));

/// «ئەمڕۆ 2:45 د.ن»، «دوێنێ 7:00 ب.ن»، یان «9/12/2026» (بە [time] کاتەکەشی)
String attAgo(DateTime t, {bool time = false}) {
  final now = DateTime.now();
  final days = DateTime(now.year, now.month, now.day).difference(DateTime(t.year, t.month, t.day)).inDays;
  return switch (days) {
    0 => 'ئەمڕۆ ${attTime(t)}',
    1 => 'دوێنێ ${attTime(t)}',
    _ => '${t.day}/${t.month}/${t.year}${time ? ' ${attTime(t)}' : ''}',
  };
}

String _hm24(DateTime t) => '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// "13:30" ← "1:30 د.ن"؛ بەتاڵ ← "—"
String attPretty(String hhmm) {
  final p = hhmm.split(':');
  final h = p.length == 2 ? int.tryParse(p[0]) : null;
  if (h == null) return '—';
  final h12 = h % 12 == 0 ? 12 : h % 12;
  return '$h12:${p[1].padLeft(2, '0')} ${h < 12 ? 'ب.ن' : 'د.ن'}';
}

/// کات بە شێوەی ١٢ کاتژمێری: "1:30 د.ن"
String attClock(DateTime t) => attTime(t);

/// "5:30 ب.ن – 11:30 ب.ن"، یان بەتاڵ ئەگەر کات دانەنرابێت
String attShiftHours(WorkerShift s) =>
    s.start.isEmpty && s.end.isEmpty ? '' : '${attPretty(s.start)} – ${attPretty(s.end)}';

/// 135 خولەک ← "2 کاتژمێر و 15 خولەک"
String attDuration(Duration d) {
  final h = d.inHours, m = d.inMinutes % 60;
  if (h == 0) return '$m خولەک';
  return m == 0 ? '$h کاتژمێر' : '$h کاتژمێر و $m خولەک';
}

/// [card]: لەسەر پەڕەیەکی بەتاڵ، لە ناو کارتێکی سپیدا (نەک نووسینێکی تەنیا لە ناوەڕاستی پەڕە)
Widget attErrorView(String msg, VoidCallback retry, {bool card = false}) {
  final body = Padding(
    padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 24),
    child: SizedBox(
      width: double.infinity,
      child: Column(children: [
        Container(
          width: 72,
          height: 72,
          decoration: BoxDecoration(color: attRed.withValues(alpha: .08), shape: BoxShape.circle),
          child: Icon(Icons.wifi_off_rounded, size: 34, color: attRed),
        ),
        const SizedBox(height: 14),
        Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Text('ئینتەرنێت بپشکنە و دووبارە هەوڵ بدەرەوە',
            textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: retry,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('هەوڵدانەوە'),
        ),
      ]),
    ),
  );
  return card ? ProCard(padding: EdgeInsets.zero, child: body) : body;
}

/// هیچ شتێک نییە: ئایکۆن، ڕستەیەک، [hint] (دواتر چی ڕوودەدات) و [action] (هەنگاوی داهاتوو)
Widget attEmptyView(IconData icon, String msg, {String? hint, Widget? action, bool card = false}) {
  final body = Padding(
    padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
    child: SizedBox(
      width: double.infinity,
      child: Column(children: [
        Container(
          width: 76,
          height: 76,
          decoration: BoxDecoration(color: card ? AppColors.wash : AppColors.line, shape: BoxShape.circle),
          child: Icon(icon, size: 36, color: AppColors.muted),
        ),
        const SizedBox(height: 14),
        Text(msg, textAlign: TextAlign.center, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
        if (hint != null) ...[
          const SizedBox(height: 4),
          Text(hint,
              textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.sm, height: 1.6, color: AppColors.muted)),
        ],
        if (action != null) ...[const SizedBox(height: 16), action],
      ]),
    ),
  );
  return card ? ProCard(padding: EdgeInsets.zero, child: body) : body;
}

/// پرسیاری «دڵنیایت؟» پێش کارێکی نەگەڕاوە (سڕینەوە، هەڵوەشاندنەوە). true = بەڵێ
Future<bool> attConfirm(BuildContext context,
    {required String title, String message = '', String action = 'سڕینەوە', bool danger = true}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        icon: Icon(
            danger
                ? (RegExp('سڕ|لاببە|لابردن').hasMatch(action) ? Icons.delete_outline_rounded : Icons.warning_amber_rounded)
                : Icons.help_outline_rounded,
            color: danger ? attRed : attGreen,
            size: 32),
        title: Text(title),
        content: message.isEmpty ? null : Text(message),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: danger ? AppColors.fill(attRed) : AppColors.fill(attGreen)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    ),
  );
  return r == true;
}

/// دەقێک وەردەگرێت؛ null = پاشگەزبوونەوە
Future<String?> promptText(BuildContext context,
    {required String title, String hint = '', String action = 'باشە', String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        icon: const Icon(Icons.edit_note_rounded),
        title: Text(title),
        content: TextField(
          controller: c,
          autofocus: true,
          maxLength: 300,
          decoration: InputDecoration(hintText: hint),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(action)),
        ],
      ),
    ),
  );
}

/// 🧾 چوارچێوەی پەنجەرەی خوارەوە (هەمان شێوەی لێبڕین/مۆڵەت): سەرپەڕە، ناوەڕۆک، دوگمەی جێگیر
class AttSheetFrame extends StatelessWidget {
  const AttSheetFrame({
    super.key,
    required this.title,
    required this.subtitle,
    required this.accent,
    required this.children,
    this.button,
    this.icon,
    this.contentKey,
  });

  final String title;
  final String subtitle;
  final Color accent;
  final IconData? icon;
  final List<Widget> children;

  /// null ← پەنجەرەی تەنها زانیاری: داخستن لە سەرپەڕەیە
  final Widget? button;
  final Key? contentKey;

  static Color get line => AppColors.line;
  static Color get soft => AppColors.wash;

  static Widget label(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Expanded(
            child: Text(t,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
          ),
          ?trailing,
        ]),
      );

  static Widget info(String text, {Color? color, IconData icon = Icons.info_outline_rounded}) => _infoBox(text, color ?? attBlue, icon);

  static Widget _infoBox(String text, Color color, IconData icon) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .08),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: color.withValues(alpha: .22)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, height: 1.45))),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    if (AppPageScope.of(context)) {
      // پەیج: دوگمەی «داخستن» پێویست نییە (گەڕانەوە هەیە)
      final close = button is _SheetClose;
      return AppPageFrame(
        title: title,
        subtitle: subtitle,
        icon: icon,
        accent: accent,
        contentKey: contentKey,
        footer: button == null || close ? null : MinBox(height: 56, child: button!),
        children: children,
      );
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .94),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AttSheetHeader(title: title, subtitle: subtitle, accent: accent, icon: icon),
            Flexible(
              child: SingleChildScrollView(
                key: contentKey,
                padding: EdgeInsets.fromLTRB(18, 6, 18, button == null ? 18 + MediaQuery.paddingOf(context).bottom : 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
              ),
            ),
            if (button != null)
              Container(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  border: Border(top: BorderSide(color: AppColors.line)),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: .05), blurRadius: 14, offset: const Offset(0, -4))],
                ),
                child: SafeArea(top: false, child: MinBox(height: 56, child: button!)),
              ),
          ]),
        ),
      ),
    );
  }
}

/// 🏷️ سەرپەڕەی هاوبەشی پەنجەرەکان: دەستگرە، ئایکۆنی پڕ، ناونیشان، داخستن.
/// هەمان شێوەی سەرپەڕەی [AppWindow]
class AttSheetHeader extends StatelessWidget {
  const AttSheetHeader(
      {super.key, required this.title, this.subtitle = '', required this.accent, this.icon, this.locked = false, this.onClose, this.handle = true});

  final String title;
  final String subtitle;
  final Color accent;

  /// null ← پیتی یەکەمی ناونیشان (بۆ ناوی کەس)
  final IconData? icon;

  /// لە کاتی ناردن: داخستن ناچالاکە
  final bool locked;
  final VoidCallback? onClose;

  /// false لەناو Dialog ـی ناوەڕاست
  final bool handle;

  @override
  Widget build(BuildContext context) => DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [accent.withValues(alpha: .13), accent.withValues(alpha: 0)],
          ),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (handle && !AppSheetScope.isDialog(context))
            Container(
              margin: const EdgeInsets.only(top: 10),
              width: 46,
              height: 5,
              decoration: BoxDecoration(color: AppColors.outlineStrong, borderRadius: BorderRadius.circular(3)),
            ),
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(18, 14, 10, 8),
            child: Row(children: [
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color.lerp(accent, Colors.white, .16)!, accent],
                  ),
                  boxShadow: [BoxShadow(color: accent.withValues(alpha: .35), blurRadius: 14, offset: const Offset(0, 5))],
                ),
                child: icon != null
                    ? Icon(icon, color: Colors.white, size: 26)
                    : Text(title.trim().isEmpty ? '?' : title.trim().characters.first,
                        style: const TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: Colors.white)),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Semantics(
                    header: true,
                    child: Text(title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                  ),
                  if (subtitle.isNotEmpty)
                    Text(subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: AppColors.fg(accent), fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                ]),
              ),
              IconButton(
                tooltip: 'داخستن',
                style: IconButton.styleFrom(backgroundColor: AppColors.wash, foregroundColor: AppColors.muted),
                onPressed: locked ? null : (onClose ?? () => Navigator.pop(context)),
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
          ),
        ]),
      );
}

/// دوگمەی گەورەی خوارەوەی پەنجەرە
Widget attSheetButton({required String label, required IconData icon, required Color color, VoidCallback? onPressed, Key? key}) {
  final b = FilledButton.icon(
      key: key,
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.fill(color),
        foregroundColor: Colors.white,
        disabledBackgroundColor: AppColors.line,
        disabledForegroundColor: AppColors.muted,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg + 2)),
      ),
      onPressed: onPressed,
      icon: Icon(icon),
      label: Text(label, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
    );
  // دوگمەی داخستن لە پەیجدا پێویست نییە
  return icon == Icons.close_rounded ? _SheetClose(b) : b;
}

class _SheetClose extends StatelessWidget {
  const _SheetClose(this.child);
  final Widget child;
  @override
  Widget build(BuildContext context) => child;
}

/// پەنجەرەی خوارەوە بە پانی سنووردار (بۆ کۆمپیوتەر)
Future<T?> showAttSheet<T>(BuildContext context, WidgetBuilder builder) => showAppSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: builder,
    );

/// پەنجەرەی لیستی درێژ: سەرپەڕەی هاوبەش و لیستێکی خشاو بە بەرزییەکی جێگیر
Widget attSheetBox(BuildContext context, {required AttSheetHeader header, required Widget child, double height = .8}) =>
    Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Material(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * height),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              header,
              const SizedBox(height: 8),
              Expanded(child: SafeArea(top: false, child: child)),
            ]),
          ),
        ),
      ),
    );

/// ڕیزێکی کرداری پەنجەرە: هەمان شێوەی [AppWindowAction]
Widget attSheetRow({
  Key? key,
  required IconData icon,
  required String title,
  String? sub,
  Color? color,
  bool danger = false,
  Widget? trailing,
  VoidCallback? onTap,
}) {
  final c = danger ? attRed : (color ?? attGreen);
  return Padding(
    padding: const EdgeInsets.only(bottom: 9),
    child: Material(
      color: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: AppColors.line, width: 1.2),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: key,
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null ? .5 : 1,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: AppColors.fg(c), size: 23),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      style: TextStyle(
                          fontSize: AppText.lg, fontWeight: FontWeight.w800, color: danger ? AppColors.fg(attRed) : null)),
                  if (sub != null && sub.isNotEmpty)
                    Text(sub, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.45)),
                ]),
              ),
              const SizedBox(width: 8),
              trailing ?? Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 22),
            ]),
          ),
        ),
      ),
    ),
  );
}

/// 📷 وێنە لە کامێرا یان گەلەری
Future<ImageSource?> attPickImageSource(BuildContext context, {String title = 'وێنە زیاد بکە'}) =>
    showAttSheet<ImageSource>(
      context,
      (c) => AttSheetFrame(
        title: title,
        subtitle: 'وێنەکە لە کوێوە بێت؟',
        accent: attGreen,
        icon: Icons.add_a_photo_rounded,
        children: [
          attSheetRow(
              icon: Icons.photo_camera_rounded,
              title: 'کامێرا',
              sub: 'ئێستا وێنەیەک بگرە',
              onTap: () => Navigator.pop(c, ImageSource.camera)),
          attSheetRow(
              icon: Icons.photo_library_rounded,
              title: 'گەلەری',
              sub: 'وێنەیەکی پێشوو هەڵبژێرە',
              color: attBlue,
              onTap: () => Navigator.pop(c, ImageSource.gallery)),
        ],
      ),
    );

/// 📋 هەڵبژاردنێک لە لیستێکی کورت (شەفت، تیم…) بە پەڕەی خوارەوە
Future<T?> attPickSheet<T>(
  BuildContext context, {
  required String title,
  required List<(T, String, String?)> options,
  IconData icon = Icons.checklist_rounded,
  Color? accent,
}) {
  final a = accent ?? attGreen;
  return showAttSheet<T>(
    context,
    (c) => Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(c).height * .86),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        ),
        clipBehavior: Clip.antiAlias,
        child: SafeArea(
          top: false,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AttSheetHeader(title: title, accent: a, icon: icon),
            // لیستی درێژ (زۆر تیم) دەخشێنرێت
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(18, 8, 18, 18),
                itemCount: options.length,
                separatorBuilder: (_, _) => const SizedBox(height: 9),
                itemBuilder: (_, i) {
                  final o = options[i];
                  final shape = RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg + 2),
                    side: BorderSide(color: AppColors.line, width: 1.2),
                  );
                  return Material(
                    color: AppColors.surface,
                    shape: shape,
                    child: InkWell(
                      customBorder: shape,
                      onTap: () => Navigator.pop(c, o.$1),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(o.$2, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800)),
                              if (o.$3 != null && o.$3!.isNotEmpty)
                                Text(o.$3!, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                            ]),
                          ),
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(color: a.withValues(alpha: .12), shape: BoxShape.circle),
                            child: Icon(Icons.chevron_right_rounded, color: AppColors.fg(a), size: 22),
                          ),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ]),
        ),
      ),
    ),
  );
}

/// ✏️ چاودێر: داوای چاککردنی هاتوو/نەهاتوو بۆ سەرپەرشتیار. → هۆکار، یان null
/// [nowPresent]: نیشانەی ئێستا؛ داواکە پێچەوانەکەیەتی. [noButton]: دوگمەی کاری دانەگرتووە (ئامادەبوونی خۆکار)
Future<String?> showCorrectionDialog(BuildContext context,
    {required String name, required bool nowPresent, bool noButton = false}) {
  final c = TextEditingController();
  final quick = noButton
      ? const ['مۆبایلەکەی کار ناکات', 'پاتریی نەما', 'دوگمەکەی لەبیر چوو']
      : [
          'بە هەڵە نیشانم کرد',
          // ⏰ ئەوەی دوای کاتی خۆی بێت ئامادەنەبووە: درەنگهاتن هۆکاری چاککردن نییە
          if (!FeatureService.current.value.lateIsAbsent) 'دواتر هات',
          'لە شوێنێکی تر کاری دەکرد',
        ];
  Widget state(String label, bool present, {bool faded = false}) {
    final col = present ? attGreen : attRed;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
      decoration: BoxDecoration(
        color: faded ? AttSheetFrame.soft : col.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: faded ? AttSheetFrame.line : col, width: faded ? 1 : 1.6),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text(label, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        Icon(present ? Icons.check_circle_rounded : Icons.cancel_rounded, color: faded ? AppColors.muted : AppColors.fg(col), size: 28),
        Text(present ? 'هاتوو' : 'نەهاتوو',
            style: TextStyle(
                fontWeight: FontWeight.w900,
                color: faded ? AppColors.muted : AppColors.fg(col),
                decoration: faded ? TextDecoration.lineThrough : null)),
      ]),
    );
  }

  return showAttSheet<String>(
    context,
    (ctx) => StatefulBuilder(
      builder: (ctx, set) {
        final ok = c.text.trim().length >= 2;
        return AttSheetFrame(
          title: name,
          subtitle: 'داوای چاککردن',
          accent: attBlue,
          button: attSheetButton(
            label: 'ناردن بۆ سەرپەرشتیار',
            icon: Icons.send_rounded,
            color: attBlue,
            onPressed: ok ? () => Navigator.pop(ctx, c.text.trim()) : null,
          ),
          children: [
            AttSheetFrame.info(noButton
                ? 'دوگمەی دەستپێکردنی کاری دانەگرتووە. داواکە دەچێت بۆ سەرپەرشتیار و دوای پەسەندکردن وەک ئامادە تۆمار دەکرێت.'
                : 'کاتی ناردن تەواو بووە؛ گۆڕانکاری وەک پێشنیار دەچێت بۆ سەرپەرشتیار و دوای پەسەندکردن جێبەجێ دەبێت.'),
            AttSheetFrame.label('گۆڕانکاری'),
            Row(children: [
              Expanded(child: state('ئێستا', nowPresent, faded: true)),
              Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(Icons.arrow_forward_rounded, color: AppColors.muted),
              ),
              Expanded(child: state('دەبێت ببێت', !nowPresent)),
            ]),
            AttSheetFrame.label('هۆکار'),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final q in quick)
                ChoiceChip(
                  label: Text(q),
                  selected: c.text == q,
                  showCheckmark: false,
                  labelStyle: TextStyle(fontWeight: FontWeight.w800, color: c.text == q ? Colors.white : AppColors.ink),
                  selectedColor: AppColors.fill(attBlue),
                  backgroundColor: AttSheetFrame.soft,
                  side: BorderSide(color: c.text == q ? attBlue : AttSheetFrame.line),
                  shape: const StadiumBorder(),
                  onSelected: (_) => set(() => c.text = q),
                ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: c,
              maxLength: 300,
              minLines: 2,
              maxLines: 4,
              onChanged: (_) => set(() {}),
              decoration: InputDecoration(
                labelText: 'هۆکار (پێویستە)',
                alignLabelWithHint: true,
                filled: true,
                fillColor: AttSheetFrame.soft,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
              ),
            ),
          ],
        );
      },
    ),
  );
}

/// تۆمارکردنی ئیزافی کار یان لێبڕین بۆ کرێکارێک. true = تۆمار کرا.
/// لێبڕین: هۆکار لە لیستی سەرپەرشتیار هەڵدەبژێردرێت و بڕەکەی خۆکارانە دادەنرێت.
/// [admin] نەبێت (چاودێر) بڕی هۆکارەکانی لیست ناگۆڕدرێت؛ «هۆکاری تر» ڕوونکردنەوەی دەوێت.
Future<bool?> showAdjustmentDialog(
  BuildContext context, {
  required int workerId,
  required String workerName,
  required String kind,
  required List<AttShift> shifts,
  String? shift,
  bool admin = false,
  Future<List<FineReason>> Function()? reasonsLoader,
  ValueChanged<String>? onSaved,
}) {
  return showAppSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (_) => _AdjustmentDialog(
      workerId: workerId,
      workerName: workerName,
      kind: kind,
      shifts: shifts,
      shift: shift,
      admin: admin,
      reasonsLoader: reasonsLoader ?? AttendanceService.fineReasons,
      onSaved: onSaved,
    ),
  );
}

class _AdjustmentDialog extends StatefulWidget {
  const _AdjustmentDialog({
    required this.workerId,
    required this.workerName,
    required this.kind,
    required this.shifts,
    required this.admin,
    required this.reasonsLoader,
    this.shift,
    this.onSaved,
  });

  /// جۆری تۆمارکراو (overtime/deduction)، چونکە لە ناو پەڕەکەدا دەگۆڕدرێت
  final ValueChanged<String>? onSaved;

  final int workerId;
  final String workerName;
  final String kind;
  final List<AttShift> shifts;
  final String? shift;
  final bool admin;
  final Future<List<FineReason>> Function() reasonsLoader;

  @override
  State<_AdjustmentDialog> createState() => _AdjustmentDialogState();
}

class _AdjustmentDialogState extends State<_AdjustmentDialog> {
  late String _kind = widget.kind;
  late String? _shift = widget.shift;
  final _amount = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  bool _saving = false;

  List<FineReason>? _reasons;

  /// 📷 بەڵگە: وێنە و شوێن (ئارەزوومەندانە)
  Uint8List? _photo;
  Position? _pos;
  bool _locating = false;

  Future<void> _takePhoto() async {
    try {
      final x = await ImagePicker().pickImage(source: ImageSource.camera, maxWidth: 1280, imageQuality: 70);
      if (x == null) return;
      final b = await x.readAsBytes();
      if (mounted) setState(() => _photo = b);
      if (_pos == null) _locate(); // شوێنەکەش لەگەڵ وێنەکە
    } catch (e) {
      debugPrint('⚠️ fine photo: $e');
    }
  }

  Future<void> _locate() async {
    setState(() => _locating = true);
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      final p = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 20)));
      if (mounted) setState(() => _pos = p);
    } catch (e) {
      debugPrint('⚠️ fine location: $e');
      if (mounted) attSnack(context, 'شوێن نەدۆزرایەوە — GPS هەڵبکە', ok: false);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  /// null = «هۆکاری تر»
  FineReason? _reason;
  bool _other = false;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() {
      if (mounted) setState(() {});
    });
    widget.reasonsLoader().then((r) {
      if (mounted) setState(() => _reasons = r);
    }).catchError((Object e) {
      debugPrint('⚠️ fine reasons: $e');
      if (mounted) setState(() => _reasons = const []);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  bool get _deduction => _kind == 'deduction';

  /// ئیزافی بە ڕۆژ (بڕەکە سێرڤەر لە مووچەی شەفتەکەوە دەیژمێرێت)
  bool _byDays = true;
  bool get _days => !_deduction && _byDays;

  /// بڕەکە دەستکاری دەکرێت؟ (ئیزافی، سەرپەرشتیار، یان «هۆکاری تر»)
  bool get _amountEditable => !_deduction || widget.admin || _reason == null;

  void _pickReason(FineReason? r) {
    setState(() {
      _reason = r;
      _other = r == null;
      if (r != null) _amount.text = '${r.amount.round()}';
      if (r == null && !widget.admin) _amount.clear();
    });
  }

  /// ڕۆژ یان دینار؛ null = نەنووسراوە
  num? get _typed => _days ? parseNum(_amount.text) : parseDinar(_amount.text);

  Future<void> _save() async {
    final amount = _typed;
    if (_days) {
      if (amount == null || amount <= 0 || amount > 31) {
        attSnack(context, 'ژمارەی ڕۆژەکان بنووسە (1 تا 31)', ok: false);
        return;
      }
      await _store(amount: 1, days: amount);
      return;
    }
    if (_deduction && _reason == null && !_other && (_reasons?.isNotEmpty ?? false)) {
      attSnack(context, 'هۆکارێک هەڵبژێرە', ok: false);
      return;
    }
    if (amount == null || amount <= 0) {
      attSnack(context, 'بڕەکە بنووسە', ok: false);
      return;
    }
    if (_deduction && _reason == null && !widget.admin && _note.text.trim().length < 3) {
      attSnack(context, 'بۆ «هۆکاری تر» ڕوونکردنەوە بنووسە', ok: false);
      return;
    }
    await _store(amount: amount);
  }

  Future<void> _store({required num amount, num? days}) async {
    setState(() => _saving = true);
    try {
      final saved = await AttendanceService.addAdjustment(
        workerId: widget.workerId,
        kind: _kind,
        amount: amount,
        days: days,
        date: _date,
        shift: _shift,
        note: _note.text,
        reasonId: _deduction ? _reason?.id : null,
        photo: _deduction ? _photo : null,
        lat: _deduction ? _pos?.latitude : null,
        lng: _deduction ? _pos?.longitude : null,
      );
      if (!mounted) return;
      widget.onSaved?.call(_kind);
      // 📴 بێ ئینتەرنێت: هەڵگیرا و دواتر دەنێردرێت
      if (saved.id < 0) {
        attSnack(context, AttendanceService.message('queued'));
        Navigator.pop(context, true);
        return;
      }
      // لێبڕین: پێشنیاری چاپکردنی بەڵگەنامە (تەنها سەرپەرشتیار؛ چاودێر دوای ناردن وێنەکە نابینێتەوە)
      if (_deduction && widget.admin) await _offerPrint(saved);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      debugPrint('⚠️ adjustment: $e');
      if (mounted) {
        setState(() => _saving = false);
        attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
      }
    }
  }

  Future<void> _offerPrint(AttAdjustment a) async {
    final print = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('تۆمار کرا'),
          content: const Text('بەڵگەنامەی لێبڕین (PDF) دروست بکەیت؟ دەتوانیت چاپی بکەیت و بیدەیت بە کرێکارەکە.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نا، سوپاس')),
            FilledButton.icon(
              onPressed: () => Navigator.pop(ctx, true),
              icon: const Icon(Icons.picture_as_pdf_rounded),
              label: const Text('بەڵگەنامە'),
            ),
          ],
        ),
      ),
    );
    if (print != true) return;
    try {
      final teams = await AttendanceService.teams().catchError((Object _) => <AttTeam>[]);
      await FineDocPdf.share(
        a,
        teamName: teams.where((t) => t.key == a.team).map((t) => t.name).firstOrNull ?? a.team,
        shiftName: widget.shifts.where((s) => s.key == a.shift).map((s) => s.name).firstOrNull ?? '',
      );
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  }

  Color get _accent => _deduction ? attRed : attGreen;

  static Color get _line => AppColors.line;
  static Color get _soft => AppColors.wash;

  Widget _label(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
          const Spacer(),
          ?trailing,
        ]),
      );

  /// دوو کارتی گەورە: لێبڕین / ئیزافی کار
  Widget _kindPicker() {
    Widget tile(String value, IconData icon, String title, String sub, Color c) {
      final on = _kind == value;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: on ? c : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: on ? c : _line, width: 1.4),
            boxShadow: on ? [BoxShadow(color: c.withValues(alpha: .25), blurRadius: 12, offset: const Offset(0, 4))] : null,
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: _saving ? null : () => setState(() => _kind = value),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 14, 10, 12),
                child: Column(children: [
                  Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      color: on ? Colors.white.withValues(alpha: .2) : c.withValues(alpha: .1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 22, color: on ? Colors.white : AppColors.fg(c)),
                  ),
                  const SizedBox(height: 6),
                  Text(title,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: on ? Colors.white : AppColors.ink)),
                  Text(sub,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      style: TextStyle(fontSize: AppText.xs, color: on ? Colors.white70 : AppColors.muted)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Row(children: [
      tile('deduction', Icons.remove_circle_rounded, 'لێبڕین', 'لە مووچە کەم دەکات', attRed),
      const SizedBox(width: 10),
      tile('overtime', Icons.more_time_rounded, 'ئیزافی کار', 'بۆ مووچە زیاد دەکات', attGreen),
    ]);
  }

  /// بڕی خێرا: ڕۆژ یان پارە
  Widget _quickAmounts() {
    final values = _days ? const ['1', '2', '3', '6'] : const ['5000', '10000', '15000', '25000'];
    final cur = _amount.text.replaceAll(',', '').trim();
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(children: [
        for (var i = 0; i < values.length; i++) ...[
          if (i > 0) const SizedBox(width: 6),
          Expanded(
            child: Material(
              color: cur == values[i] ? _accent : _soft,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: _saving ? null : () => setState(() => _amount.text = values[i]),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 9),
                  child: Text(
                    _days ? '${values[i]} ڕۆژ' : AttendanceService.money(num.parse(values[i])),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: AppText.sm, color: cur == values[i] ? Colors.white : AppColors.ink),
                  ),
                ),
              ),
            ),
          ),
        ],
      ]),
    );
  }

  /// هۆکارێک: ڕیزێکی گەورە بە بڕەکەی
  Widget _reasonTile({required String title, String? amount, required bool on, required VoidCallback onTap, IconData? icon}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Material(
          color: on ? attRed.withValues(alpha: .07) : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: on ? attRed : _line, width: on ? 1.6 : 1),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: _saving ? null : onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 22,
                  height: 22,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? AppColors.fill(attRed) : Colors.transparent,
                    border: Border.all(color: on ? attRed : const Color(0xFFC5CFC9), width: 2),
                  ),
                  child: on ? const Icon(Icons.check_rounded, size: 14, color: Colors.white) : null,
                ),
                const SizedBox(width: 12),
                if (icon != null) ...[Icon(icon, size: 18, color: AppColors.muted), const SizedBox(width: 6)],
                Expanded(
                  child: Text(title,
                      style: TextStyle(fontWeight: on ? FontWeight.w900 : FontWeight.w700, fontSize: AppText.md)),
                ),
                if (amount != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: on ? attRed : _soft,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: Text(amount,
                        textDirection: TextDirection.ltr,
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: AppText.sm, color: on ? Colors.white : AppColors.ink)),
                  ),
              ]),
            ),
          ),
        ),
      );

  /// بڕ: گەورە لە ناوەڕاست
  Widget _amountField() {
    final locked = !(_days || _amountEditable);
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      decoration: BoxDecoration(
        color: locked ? _soft : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: locked ? _soft : _accent.withValues(alpha: .5), width: 1.4),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: _amount,
          enabled: !locked,
          textAlign: TextAlign.center,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: _days
              ? [const LatinDigitsFormatter(), FilteringTextInputFormatter.allow(RegExp(r'^\d{0,2}(\.5?)?'))]
              : wholeInput,
          style: TextStyle(fontSize: AppText.h1, fontWeight: FontWeight.w900, color: locked ? AppColors.ink : _accent),
          decoration: InputDecoration(
            labelText: _days ? null : 'بڕ (دینار)',
            hintText: _days ? 'بۆ نموونە 6 (5 هەینی + 1 پشوو)' : '0',
            hintStyle: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w600, color: AppColors.muted),
            floatingLabelAlignment: FloatingLabelAlignment.center,
            filled: false,
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            disabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            suffixText: _days ? 'ڕۆژ' : 'د.ع',
            suffixStyle: TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted),
            prefixIcon: locked ? Icon(Icons.lock_rounded, size: 18, color: AppColors.muted) : null,
          ),
        ),
        if (_days || locked)
          Text(
            _days ? 'بڕەکە خۆکارانە: مووچەی ڕۆژێک × ژمارەی ڕۆژ' : 'بڕەکە لەلایەن بەڕێوەبەرەوە دیاری کراوە',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w600),
          ),
      ]),
    );
  }

  /// شەفت و بەروار: دوو خانەی بچووک لە تەنیشت یەک
  Widget _whenRow() {
    Widget box({required IconData icon, required String label, required String value, VoidCallback? onTap}) => Expanded(
          child: Material(
            color: _soft,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: _saving ? null : onTap,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
                child: Row(children: [
                  Icon(icon, size: 20, color: AppColors.fg(attGreen)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(label, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w700)),
                      Text(value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                    ]),
                  ),
                  Icon(Icons.expand_more_rounded, size: 18, color: AppColors.muted),
                ]),
              ),
            ),
          ),
        );
    final shiftName = widget.shifts.where((s) => s.key == _shift).map((s) => s.name).firstOrNull ?? 'دیاری نەکراو';
    return Row(children: [
      if (widget.shifts.length > 1) ...[
        box(
          icon: Icons.schedule_rounded,
          label: 'شەفت',
          value: shiftName,
          onTap: () async {
            final v = await showAppWindow<String>(
              context,
              maxWidth: 480,
              (ctx) => AppWindow(
                title: 'شەفت',
                subtitle: 'بۆ کام شەفت تۆمار بکرێت؟',
                icon: Icons.schedule_rounded,
                accent: attGreen,
                children: [
                  for (final s in [null, ...widget.shifts])
                    AppWindowAction(
                      icon: s == null ? Icons.help_outline_rounded : Icons.schedule_rounded,
                      color: s == null ? AppColors.muted : attGreen,
                      selected: s?.key == _shift,
                      title: s?.name ?? 'دیاری نەکراو',
                      onTap: () => Navigator.pop(ctx, s?.key ?? ''),
                    ),
                ],
              ),
            );
            if (v != null) setState(() => _shift = v.isEmpty ? null : v);
          },
        ),
        const SizedBox(width: 10),
      ],
      box(
        icon: Icons.calendar_month_rounded,
        label: 'بەروار',
        value: AttendanceService.dmy(_date),
        onTap: () async {
          final d = await showDatePicker(
            context: context,
            initialDate: _date,
            firstDate: DateTime.now().subtract(const Duration(days: 62)),
            lastDate: DateTime.now().add(const Duration(days: 1)),
          );
          if (d != null) setState(() => _date = d);
        },
      ),
    ]);
  }

  /// بەشی بەڵگە: وێنە و شوێن
  Widget _evidence() {
    Widget tile({required Widget child, required VoidCallback? onTap, required bool done}) => Expanded(
          child: Material(
            color: done ? attGreen.withValues(alpha: .07) : AppColors.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              side: BorderSide(color: done ? attGreen.withValues(alpha: .6) : _line, width: 1.2),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(onTap: _saving ? null : onTap, child: SizedBox(height: 92, child: child)),
          ),
        );
    Widget inner(IconData icon, String title, String sub, Color c) => Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 26, color: AppColors.fg(c)),
            const SizedBox(height: 4),
            Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.fg(c))),
            Text(sub, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ],
        );
    return Row(children: [
      tile(
        done: _photo != null,
        onTap: _takePhoto,
        child: _photo == null
            ? inner(Icons.photo_camera_rounded, 'وێنە', 'وێنەی شوێنەکە', attGreen)
            : Stack(fit: StackFit.expand, children: [
                Image.memory(_photo!, fit: BoxFit.cover),
                Container(color: Colors.black26),
                const Center(
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.check_circle_rounded, color: Colors.white, size: 26),
                    Text('وێنەی تر', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ]),
      ),
      const SizedBox(width: 10),
      tile(
        done: _pos != null,
        onTap: _locating ? null : _locate,
        child: _locating
            ? const Center(child: SizedBox(width: 24, height: 24, child: CircularProgressIndicator(strokeWidth: 2.4)))
            : _pos == null
                ? inner(Icons.my_location_rounded, 'لۆکەیشن', 'شوێنی ئێستا', attGreen)
                : inner(Icons.location_on_rounded, 'لۆکەیشن ✓', '± ${_pos!.accuracy.round()} مەتر', attGreen),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final reasons = _reasons;
    final amount = _typed;
    final saveLabel = _deduction
        ? (amount != null && amount > 0 ? 'تۆمارکردنی لێبڕین • ${AttendanceService.money(amount)}' : 'تۆمارکردنی لێبڕین')
        : (widget.admin ? 'تۆمارکردنی ئیزافی' : 'ناردنی ئیزافی بۆ سەرپەرشتیار');
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .94),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AttSheetHeader(
              title: widget.workerName,
              subtitle: _deduction ? 'لێبڕین لە مووچە' : 'ئیزافی کار',
              accent: _accent,
              locked: _saving,
            ),
            // ── ناوەڕۆک ──
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _kindPicker(),
                  if (_deduction) ...[
                    _label('هۆکار'),
                    if (reasons == null)
                      const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator())
                    else ...[
                      for (final r in reasons)
                        _reasonTile(
                          title: r.title,
                          amount: AttendanceService.money(r.amount),
                          on: _reason?.id == r.id,
                          onTap: () => _pickReason(r),
                        ),
                      _reasonTile(
                        title: 'هۆکاری تر',
                        icon: Icons.edit_note_rounded,
                        on: _other,
                        onTap: () => _pickReason(null),
                      ),
                    ],
                  ],
                  if (!_deduction) ...[
                    if (!widget.admin)
                      Container(
                        margin: const EdgeInsets.only(top: 14),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: attOrange.withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(AppRadius.md),
                        ),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Icon(Icons.info_outline_rounded, size: 18, color: attOrange),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'ئیزافی پێشنیارە: دەچێت بۆ سەرپەرشتیار و تا پەسەندی نەکات لە مووچەدا هەژمار ناکرێت.',
                              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ]),
                      ),
                    _label('چۆن؟'),
                    SegmentedButton<bool>(
                      showSelectedIcon: false,
                      segments: const [
                        ButtonSegment(value: true, label: Text('بە ڕۆژ'), icon: Icon(Icons.event_available_rounded)),
                        ButtonSegment(value: false, label: Text('بە پارە'), icon: Icon(Icons.payments_rounded)),
                      ],
                      selected: {_byDays},
                      onSelectionChanged: (s) => setState(() {
                        _byDays = s.first;
                        _amount.clear();
                      }),
                    ),
                  ],
                  _label(_days ? 'ژمارەی ڕۆژ' : 'بڕ'),
                  _amountField(),
                  if (_days || (_amountEditable && (!_deduction || widget.admin || _other))) _quickAmounts(),
                  _label('کەی؟'),
                  _whenRow(),
                  if (_deduction) ...[
                    _label('بەڵگە',
                        trailing: Text('ئارەزوومەندانە', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted))),
                    _evidence(),
                  ],
                  _label(_deduction && _other && !widget.admin ? 'ڕوونکردنەوە' : 'تێبینی'),
                  TextField(
                    controller: _note,
                    maxLength: 300,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: _deduction && _other && !widget.admin ? 'ڕوونکردنەوە (پێویستە)' : 'تێبینی (ئارەزوومەندانە)',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: _soft,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                    ),
                  ),
                ]),
              ),
            ),
            // ── دوگمەی تۆمارکردن ──
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.wash))),
              child: SafeArea(
                top: false,
                child: MinBox(
                  height: 54,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    onPressed: _saving ? null : _save,
                    icon: _saving
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4, color: Colors.white))
                        : Icon(_deduction ? Icons.remove_circle_outline_rounded : Icons.add_circle_outline_rounded),
                    label: Text(saveLabel, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// فۆرمی کرێکار: ناو، مۆبایل و شەفتەکان. ئەگەر [withSalary] بێت مووچەی
/// هەر شەفتێکیش دەپرسێت (سەرپەرشتیار). ئەنجام: null = پاشگەزبوونەوە.
class AttWorkerForm {
  const AttWorkerForm({required this.name, required this.phone, required this.shifts, this.note = '', this.job});

  final String name;
  final String phone;
  final String note;
  final List<AttShiftSalary> shifts;

  /// `worker` | `driver` | `supervisor` (تەنها لە فۆرمی سەرپەرشتیار)
  final String? job;
}

Future<AttWorkerForm?> showWorkerForm(
  BuildContext context, {
  required String title,
  required List<AttShift> shifts,
  bool withSalary = false,
  bool editableName = true,
  String noteLabel = 'تێبینی',
  AttWorkerForm? initial,
  String action = 'پاشەکەوت',
}) {
  return showDialog<AttWorkerForm>(
    context: context,
    builder: (_) => _WorkerFormDialog(
      title: title,
      shifts: shifts,
      withSalary: withSalary,
      editableName: editableName,
      noteLabel: noteLabel,
      initial: initial,
      action: action,
    ),
  );
}

class _WorkerFormDialog extends StatefulWidget {
  const _WorkerFormDialog({
    required this.title,
    required this.shifts,
    required this.withSalary,
    required this.editableName,
    required this.noteLabel,
    required this.action,
    this.initial,
  });

  final String title;
  final List<AttShift> shifts;
  final bool withSalary;
  final bool editableName;
  final String noteLabel;
  final String action;
  final AttWorkerForm? initial;

  @override
  State<_WorkerFormDialog> createState() => _WorkerFormDialogState();
}

class _WorkerFormDialogState extends State<_WorkerFormDialog> {
  late final _name = TextEditingController(text: widget.initial?.name ?? '');
  late final _phone = TextEditingController(text: widget.initial?.phone ?? '');
  late final _note = TextEditingController(text: widget.initial?.note ?? '');
  late String _job = widget.initial?.job ?? 'worker';
  final Map<String, bool> _on = {};
  final Map<String, TextEditingController> _salary = {};

  /// IQD | USD بۆ هەر شەفتێک
  final Map<String, String> _currency = {};

  @override
  void initState() {
    super.initState();
    for (final s in widget.shifts) {
      final cur = widget.initial?.shifts.where((x) => x.shift == s.key).firstOrNull;
      _on[s.key] = cur != null || (widget.initial == null && s == widget.shifts.first);
      _salary[s.key] = TextEditingController(text: cur == null || cur.salary == 0 ? '' : '${cur.salary.round()}');
      _currency[s.key] = cur?.currency ?? 'IQD';
    }
  }

  void _ok() {
    if (_name.text.trim().length < 2) {
      attSnack(context, 'ناوی کرێکار بنووسە', ok: false);
      return;
    }
    final shifts = [
      for (final s in widget.shifts)
        if (_on[s.key] == true)
          AttShiftSalary(s.key, parseDinar(_salary[s.key]!.text) ?? 0, currency: _currency[s.key]!),
    ];
    if (shifts.isEmpty) {
      attSnack(context, 'لانیکەم یەک شەفت هەڵبژێرە', ok: false);
      return;
    }
    Navigator.pop(
        context, AttWorkerForm(
          name: _name.text.trim(),
          phone: _phone.text.trim(),
          note: _note.text.trim(),
          shifts: shifts,
          job: widget.withSalary ? _job : null,
        ));
  }

  static const _gold = Color(0xFFD4A537);
  static Color get _line => AppColors.line;
  static Color get _soft => AppColors.wash;

  IconData _shiftIcon(AttShift s) {
    final k = '${s.key} ${s.name}';
    if (k.contains('morning') || k.contains('بەیان')) return Icons.wb_sunny_rounded;
    if (k.contains('evening') || k.contains('ئێوار')) return Icons.nights_stay_rounded;
    return Icons.schedule_rounded;
  }

  IconData _jobIcon(String k) => switch (k) {
        'driver' => Icons.local_shipping_rounded,
        'supervisor' => Icons.badge_rounded,
        'staff' => Icons.business_center_rounded,
        _ => Icons.cleaning_services_rounded,
      };

  Widget _label(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(bottom: 8, top: 4),
        child: Row(children: [
          Icon(icon, size: 17, color: AppColors.fg(attGreen)),
          const SizedBox(width: 6),
          Text(text, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.deepText)),
        ]),
      );

  InputDecoration _dec(String label, IconData icon) => InputDecoration(
        labelText: label,
        counterText: '',
        filled: true,
        fillColor: _soft,
        prefixIcon: Icon(icon, color: AppColors.fg(attGreen)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 16),
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: _line)),
        enabledBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: _line)),
        focusedBorder:
            OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: attGreen, width: 2)),
      );

  Widget _shiftCard(AttShift s) {
    final on = _on[s.key] == true;
    return Material(
      color: on ? attGreen.withValues(alpha: .08) : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: on ? attGreen : _line, width: on ? 2 : 1.2),
      ),
      child: InkWell(
        key: Key('wf-shift-${s.key}'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => setState(() => _on[s.key] = !on),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: on ? AppColors.fill(attGreen) : _soft,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(_shiftIcon(s), color: on ? _gold : AppColors.fg(attGreen), size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                s.name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: on ? AppColors.deepText : AppColors.ink),
              ),
            ),
            AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              width: 24,
              height: 24,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on ? AppColors.fill(attGreen) : Colors.transparent,
                border: Border.all(color: on ? attGreen : const Color(0xFFB5C2BA), width: 2),
              ),
              child: on ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
            ),
          ]),
        ),
      ),
    );
  }

  Widget _salaryRow(AttShift s) => Padding(
        padding: const EdgeInsets.only(top: 10),
        child: LayoutBuilder(builder: (ctx, bc) {
          final field = TextField(
              controller: _salary[s.key],
              keyboardType: TextInputType.number,
              inputFormatters: wholeInput,
              decoration: _dec('مووچەی مانگانەی ${s.name}', Icons.payments_rounded),
            );
          // دینار یان دۆلار (دۆلار بە نرخی هەر مانگێک دەکرێتە دینار)
          final cur = SegmentedButton<String>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: 'IQD', label: Text('دینار')),
              ButtonSegment(value: 'USD', label: Text('\$')),
            ],
            selected: {_currency[s.key]!},
            onSelectionChanged: (v) => setState(() => _currency[s.key] = v.first),
          );
          // شاشەی تەسک: خانەی مووچە بە پانی تەواو، دراو لە ژێریدا
          if (bc.maxWidth < 460) {
            return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              field,
              const SizedBox(height: 8),
              cur,
            ]);
          }
          return Row(children: [Expanded(child: field), const SizedBox(width: 8), cur]);
        }),
      );

  @override
  Widget build(BuildContext context) {
    final request = !widget.withSalary;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        constraints: const BoxConstraints(maxWidth: 540),
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
        backgroundColor: AppColors.surface,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 540),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AttSheetHeader(
                title: widget.title,
                subtitle: request ? 'دوای ناردن، سەرپەرشتیار پەسەندی دەکات' : 'ناو، پیشە، شەفت و مووچە',
                accent: attGreen,
                icon: widget.initial == null ? Icons.person_add_alt_1_rounded : Icons.edit_rounded,
                handle: false,
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _label(Icons.person_rounded, 'زانیاری کەسی'),
                      TextField(
                        controller: _name,
                        enabled: widget.editableName,
                        maxLength: 120,
                        textInputAction: TextInputAction.next,
                        decoration: _dec('ناوی سیانی', Icons.badge_outlined),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _phone,
                        enabled: widget.editableName,
                        keyboardType: TextInputType.phone,
                        inputFormatters: const [LatinDigitsFormatter()],
                        maxLength: 30,
                        textDirection: TextDirection.ltr,
                        textAlign: TextAlign.right,
                        decoration: _dec('ژمارەی مۆبایل (ئارەزوومەندانە)', Icons.phone_rounded),
                      ),
                      if (widget.withSalary) ...[
                        const SizedBox(height: 16),
                        _label(Icons.work_rounded, 'پیشە'),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final e in jobNames.entries)
                            ChoiceChip(
                              avatar: Icon(_jobIcon(e.key), size: 18, color: _job == e.key ? Colors.white : AppColors.fg(attGreen)),
                              label: Text(e.value),
                              selected: _job == e.key,
                              showCheckmark: false,
                              onSelected: (_) => setState(() => _job = e.key),
                            ),
                        ]),
                        if (_job == 'supervisor')
                          Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text('چاودێر لە لیستی ئامادەنەبوون و نەخشەدا نییە؛ تەنها پرۆفایل و مووچەی هەیە.',
                                style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                          ),
                      ],
                      const SizedBox(height: 16),
                      _label(Icons.schedule_rounded, 'شەفتەکان'),
                      LayoutBuilder(builder: (ctx, bc) {
                        final cols = bc.maxWidth >= 380 && widget.shifts.length > 1 ? 2 : 1;
                        final w = (bc.maxWidth - (cols - 1) * 10) / cols;
                        return Wrap(spacing: 10, runSpacing: 10, children: [
                          for (final s in widget.shifts) SizedBox(width: w, child: _shiftCard(s)),
                        ]);
                      }),
                      if (widget.withSalary)
                        for (final s in widget.shifts)
                          if (_on[s.key] == true) _salaryRow(s),
                      const SizedBox(height: 16),
                      _label(Icons.sticky_note_2_rounded, widget.noteLabel),
                      TextField(
                        controller: _note,
                        maxLength: 300,
                        minLines: 2,
                        maxLines: 4,
                        decoration: _dec('بنووسە… (ئارەزوومەندانە)', Icons.edit_note_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 18),
                child: Row(children: [
                  Expanded(
                    child: MinBox(
                      height: 54,
                      child: FilledButton.icon(
                        key: const Key('wf-submit'),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.fill(attGreen),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                        ),
                        onPressed: _ok,
                        icon: Icon(request ? Icons.send_rounded : Icons.check_rounded, color: _gold),
                        label: Text(widget.action, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  MinBox(
                    height: 54,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.deepText,
                        side: BorderSide(color: _line, width: 1.4),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                        padding: const EdgeInsets.symmetric(horizontal: 18),
                      ),
                      onPressed: () => Navigator.pop(context),
                      child: const Text('پاشگەزبوونەوە', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ]),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// چیپی دۆخی داواکاری
Widget attRequestStatusChip(String status) {
  final (label, color) = switch (status) {
    'approved' => ('پەسەندکرا', attGreen),
    'rejected' => ('ڕەتکرایەوە', attRed),
    _ => ('چاوەڕوانی سەرپەرشتیار', attOrange),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
  );
}

/// فۆرمی داوای مۆڵەت
class LeaveForm {
  const LeaveForm({required this.from, required this.to, required this.kind, this.note = '', this.shift});

  final DateTime from;
  final DateTime to;
  final String kind;
  final String note;

  /// null = هەموو شەفتەکان
  final String? shift;
}

Future<LeaveForm?> showLeaveForm(BuildContext context,
    {required String title,
    required DateTime today,
    List<AttShift> shifts = const [],
    bool pastAllowed = false,
    String? workerName}) {
  return showAppSheet<LeaveForm>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: const BoxConstraints(maxWidth: 600),
    builder: (_) => _LeaveDialog(
        title: title, today: today, shifts: shifts, pastAllowed: pastAllowed, workerName: workerName),
  );
}

/// ناوی ڕۆژی هەفتە بە کوردی
String attWeekday(DateTime d) =>
    const ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'][d.weekday - 1];

class _LeaveDialog extends StatefulWidget {
  const _LeaveDialog(
      {required this.title, required this.today, required this.shifts, required this.pastAllowed, this.workerName});

  final String title;
  final DateTime today;
  final List<AttShift> shifts;
  final bool pastAllowed;
  final String? workerName;

  @override
  State<_LeaveDialog> createState() => _LeaveDialogState();
}

class _LeaveDialogState extends State<_LeaveDialog> {
  late final DateTime _today = DateTime(widget.today.year, widget.today.month, widget.today.day);
  late DateTime _from = _today;
  late DateTime _to = _from;
  String _kind = 'sick';
  String? _shift;
  final _note = TextEditingController();

  static Color get _line => AppColors.line;
  static Color get _soft => AppColors.wash;
  static Map<String, (IconData, String, Color)> get _kindStyle => {
    'sick': (Icons.healing_rounded, 'نەخۆشی', attRed),
    'personal': (Icons.person_pin_circle_rounded, 'کاری تایبەت', attBlue),
    'other': (Icons.more_horiz_rounded, 'هی تر', attOrange),
  };

  Color get _accent => _kindStyle[_kind]?.$3 ?? attGreen;

  /// کەسێک بۆ خۆی داوا دەکات (نەک چاودێر/سەرپەرشتیار بۆ کەسێکی تر)
  bool get _self => widget.workerName == null;
  int get _days => _to.difference(_from).inDays + 1;

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick(bool from) async {
    final first = widget.pastAllowed ? DateTime(_today.year - 1) : _today.subtract(const Duration(days: 7));
    final d = await showDatePicker(
      context: context,
      initialDate: from ? _from : _to,
      firstDate: from ? first : _from,
      lastDate: _today.add(const Duration(days: 180)),
    );
    if (d == null) return;
    setState(() {
      if (from) {
        _from = d;
        if (_to.isBefore(d)) _to = d;
      } else {
        _to = d;
      }
    });
  }

  /// ماوەی خێرا: لە [start]ـەوە بۆ [days] ڕۆژ
  void _quick(int startOffset, int days) => setState(() {
        _from = _today.add(Duration(days: startOffset));
        _to = _from.add(Duration(days: days - 1));
      });

  bool _isQuick(int startOffset, int days) =>
      _from == _today.add(Duration(days: startOffset)) && _days == days;

  Widget _label(String t, {Widget? trailing}) => Padding(
        padding: const EdgeInsets.only(top: 18, bottom: 8),
        child: Row(children: [
          Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
          const Spacer(),
          ?trailing,
        ]),
      );

  /// سێ کارتی گەورە: نەخۆشی / کاری تایبەت / هی تر
  Widget _kindPicker() {
    Widget tile(String key) {
      final (icon, name, c) = _kindStyle[key] ?? (Icons.event_busy_rounded, leaveKinds[key] ?? key, attGreen);
      final on = _kind == key;
      return Expanded(
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          decoration: BoxDecoration(
            color: on ? c : AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(color: on ? c : _line, width: 1.4),
          ),
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              key: Key('leave-kind-$key'),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: () => setState(() => _kind = key),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
                child: Column(children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: on ? Colors.white.withValues(alpha: .2) : c.withValues(alpha: .1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, size: 22, color: on ? Colors.white : AppColors.fg(c)),
                  ),
                  const SizedBox(height: 6),
                  Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: on ? Colors.white : AppColors.ink)),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    final keys = leaveKinds.keys.toList();
    return Row(children: [
      for (var i = 0; i < keys.length; i++) ...[if (i > 0) const SizedBox(width: 8), tile(keys[i])],
    ]);
  }

  /// ماوە خێراکان: ئەمڕۆ، سبەی، ٢ ڕۆژ، ٣ ڕۆژ، هەفتەیەک
  Widget _quickRow() {
    Widget chip(String label, int start, int days) {
      final on = _isQuick(start, days);
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 6),
        child: ChoiceChip(
          label: Text(label),
          selected: on,
          showCheckmark: false,
          labelStyle: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink),
          selectedColor: _accent,
          backgroundColor: _soft,
          side: BorderSide(color: on ? _accent : _line),
          shape: const StadiumBorder(),
          onSelected: (_) => _quick(start, days),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(children: [
        chip('ئەمڕۆ', 0, 1),
        chip('سبەی', 1, 1),
        chip('2 ڕۆژ', 0, 2),
        chip('3 ڕۆژ', 0, 3),
        chip('هەفتەیەک', 0, 7),
      ]),
    );
  }

  /// کارتی ماوە: لە ← تا، بە ژمارەی ڕۆژ لە ناوەڕاست
  Widget _rangeCard() {
    Widget end(bool from) {
      final d = from ? _from : _to;
      return Expanded(
        child: Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            key: Key(from ? 'leave-from' : 'leave-to'),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => _pick(from),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
              child: Column(children: [
                Text(from ? 'لە' : 'تا',
                    style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w800)),
                Text('${d.day}',
                    style: TextStyle(fontSize: 30, height: 1.1, fontWeight: FontWeight.w900, color: _accent)),
                Text('${attWeekday(d)} • ${d.month}/${d.year}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w700, color: AppColors.muted)),
              ]),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(color: _accent.withValues(alpha: .07), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(children: [
        end(true),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: _accent, borderRadius: BorderRadius.circular(AppRadius.xl)),
              child: Text('$_days ڕۆژ',
                  key: const Key('leave-days'),
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
            ),
            const SizedBox(height: 4),
            Icon(Icons.arrow_forward_rounded, size: 18, color: _accent),
          ]),
        ),
        end(false),
      ]),
    );
  }

  Widget _shiftRow() => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final s in [null, ...widget.shifts])
          ChoiceChip(
            label: Text(s?.name ?? 'هەموو شەفتەکان'),
            selected: _shift == s?.key,
            showCheckmark: false,
            labelStyle: TextStyle(fontWeight: FontWeight.w800, color: _shift == s?.key ? Colors.white : AppColors.ink),
            selectedColor: AppColors.fill(attGreen),
            backgroundColor: _soft,
            side: BorderSide(color: _shift == s?.key ? attGreen : _line),
            shape: const StadiumBorder(),
            onSelected: (_) => setState(() => _shift = s?.key),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final name = widget.workerName?.trim() ?? '';
    final past = _from.isBefore(_today);
    final saveLabel = widget.pastAllowed ? 'تۆمارکردنی مۆڵەت • $_days ڕۆژ' : 'ناردنی داواکاری • $_days ڕۆژ';
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .94),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AttSheetHeader(
              title: name.isEmpty ? widget.title : name,
              subtitle: name.isEmpty ? 'مۆڵەت' : (widget.pastAllowed ? 'زیادکردنی مۆڵەت' : 'داوای مۆڵەت'),
              accent: _accent,
              icon: name.isEmpty ? Icons.event_busy_rounded : null,
            ),
            // ── ناوەڕۆک ──
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 6, 18, 12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _label('جۆری مۆڵەت'),
                  _kindPicker(),
                  _label('ماوە'),
                  _quickRow(),
                  const SizedBox(height: 10),
                  _rangeCard(),
                  if (past)
                    Padding(
                      padding: const EdgeInsets.only(top: 6),
                      child: Text('⚠ ڕۆژی ڕابردووی تێدایە',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontSize: AppText.sm, color: attOrange, fontWeight: FontWeight.w800)),
                    ),
                  if (widget.shifts.length > 1) ...[
                    _label('شەفت'),
                    _shiftRow(),
                  ],
                  _label('هۆکار',
                      trailing: Text(_self ? 'پێویستە' : 'ئارەزوومەندانە',
                          style: TextStyle(fontSize: AppText.xs, color: _self ? attRed : AppColors.muted))),
                  TextField(
                    controller: _note,
                    onChanged: _self ? (_) => setState(() {}) : null,
                    maxLength: 500,
                    minLines: 2,
                    maxLines: 4,
                    decoration: InputDecoration(
                      labelText: 'هۆکار / تێبینی',
                      alignLabelWithHint: true,
                      filled: true,
                      fillColor: _soft,
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                    ),
                  ),
                  if (!widget.pastAllowed)
                    Container(
                      margin: const EdgeInsets.only(top: 12),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: attBlue.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: attBlue),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '${_self && FeatureService.current.value.leaveViaSupervisor ? 'داواکارییەکە سەرەتا دەچێت بۆ چاودێرەکەت، پاشان بۆ سەرپەرشتیار.' : 'داواکارییەکە دەچێت بۆ سەرپەرشتیار.'} '
                            'دوای پەسەندکردن ئەو ڕۆژانە وەک هاتوو دەژمێردرێن. '
                            'لە مانگێکدا ${FeatureService.current.value.leaveMonthly} جار؛ زیاتر لەوە تەنها سەرپەرشتیار بڕیار دەدات.',
                            style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700),
                          ),
                        ),
                      ]),
                    ),
                ]),
              ),
            ),
            // ── دوگمە ──
            Container(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              decoration: BoxDecoration(border: Border(top: BorderSide(color: AppColors.wash))),
              child: SafeArea(
                top: false,
                child: MinBox(
                  height: 54,
                  child: FilledButton.icon(
                    key: const Key('leave-save'),
                    style: FilledButton.styleFrom(
                      backgroundColor: _accent,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    // کەسێک بۆ خۆی داوا دەکات: هۆکار پێویستە
                    onPressed: _self && _note.text.trim().isEmpty
                        ? null
                        : () => Navigator.pop(
                            context, LeaveForm(from: _from, to: _to, kind: _kind, note: _note.text.trim(), shift: _shift)),
                    icon: Icon(widget.pastAllowed ? Icons.check_rounded : Icons.send_rounded),
                    label: Text(saveLabel, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// چیپی دۆخی مۆڵەت
Widget leaveStatusChip(String status) {
  final (label, color) = switch (status) {
    'approved' => ('پەسەندکرا', attGreen),
    'rejected' => ('ڕەتکرایەوە', attRed),
    'cancelled' => ('هەڵوەشێنرایەوە', AppColors.muted),
    'waiting' => ('چاوەڕوانی چاودێر', attOrange),
    _ => ('چاوەڕوانی سەرپەرشتیار', attOrange),
  };
  return Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.xl)),
    child: Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
  );
}

/// دۆخی کرێکار بەپێی ئەپ (بۆ ڕەنگکردنی لیست):
/// 🟢 هات (دوگمەی کاری داگرت) • 🔴 نەهات • 🔵 مۆڵەت • ⚪ بێ ئەپ: بێ مۆبایل یان هێشتا ئامادە نییە (بە چاو بپشکنە)
/// waiting: هێشتا کاتی ماوە دوگمەکە دابگرێت (تەنها لە لیستی چاودێردا؛ [appPresence] نایگەڕێنێتەوە)
enum AppPresence { came, waiting, notCame, leave, noPhone }

AppPresence appPresence({required bool onLeave, required bool hasPhone, required bool started}) {
  if (onLeave) return AppPresence.leave;
  if (started) return AppPresence.came;
  if (!hasPhone) return AppPresence.noPhone;
  return AppPresence.notCame;
}

/// 📱 بۆچی ئەم کەسە خۆی دەست پێ ناکات (سێرڤەری کۆن هۆکارەکە نانێرێت: «بێ مۆبایل»)
(String, IconData) noAppLabel(String? phoneState) => switch (phoneState) {
      'no_account' => ('ئەکاونتی نییە', Icons.person_off_rounded),
      'no_login' => ('نەچووەتە ژوورەوەی ئەپ', Icons.phonelink_off_rounded),
      'no_photo' => ('وێنەی سەرەکی نییە', Icons.no_photography_rounded),
      'new_phone' => ('چاوەڕێی مۆبایلی نوێ', Icons.phonelink_setup_rounded),
      'ready' => ('ئەمجارە بە لیست', Icons.fact_check_rounded),
      _ => ('بێ مۆبایل', Icons.phone_disabled_rounded),
    };

Color presenceColor(AppPresence p) => switch (p) {
      AppPresence.came => attGreen,
      AppPresence.waiting => attOrange,
      AppPresence.notCame => attRed,
      AppPresence.leave => attBlue,
      AppPresence.noPhone => const Color(0xFF546E7A), // blueGrey 600: ≥ 4.5 لەسەر سپی
    };

/// ڕێنمایی ڕەنگەکان + ژمارەکان
Widget presenceLegend(Map<AppPresence, int> counts) {
  Widget item(AppPresence p, String label) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: presenceColor(p), shape: BoxShape.circle),
        ),
        const SizedBox(width: 4),
        Text('$label ${counts[p] ?? 0}', style: TextStyle(color: presenceColor(p), fontWeight: FontWeight.w800)),
      ]);
  return Wrap(spacing: 14, runSpacing: 6, children: [
    item(AppPresence.came, 'هاتوون'),
    item(AppPresence.notCame, 'نەهاتوون'),
    item(AppPresence.leave, 'مۆڵەت'),
    if ((counts[AppPresence.noPhone] ?? 0) > 0) item(AppPresence.noPhone, 'بێ ئەپ'),
  ]);
}

/// هەڵەی سێرڤەر بە کوردی (بۆ نموونە مانگی داخراو)؛ ئەگەرنا [fallback]
String friendlyError(Object e, [String fallback = 'کارەکە نەکرا. کەمێکی تر دووبارە هەوڵ بدە.']) {
  final s = '$e';
  if (s.contains('month_closed')) return 'ئەم مانگە داخراوە 🔒 — سەرپەرشتیار دەبێت سەرەتا لە «ڕاپۆرتی مانگ» بیکاتەوە';
  if (s.contains('row-level security') || s.contains('42501')) {
    return 'ڕێگەت پێ نەدراوە بۆ ئەم کارە. ئەگەر پێویستە، داوا لە سەرپەرشتیار بکە.';
  }
  if (s.contains('SocketException') || s.contains('Failed host lookup') || s.contains('ClientException')) {
    return 'ئینتەرنێت نییە. پەیوەندییەکەت بپشکنە و دووبارە هەوڵ بدە.';
  }
  if (s.contains('TimeoutException')) return 'سێرڤەر وەڵامی نەدایەوە. کەمێکی تر دووبارە هەوڵ بدە.';
  if (s.contains('23505') || s.contains('duplicate key')) return 'ئەمە پێشتر تۆمار کراوە.';
  return fallback;
}

/// ماوە بە کوردی: «٤٥ خولەک» یان «١ کاتژمێر و ٢٠ خولەک»
String attMinutes(int minutes) {
  if (minutes < 60) return '$minutes خولەک';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '$h کاتژمێر' : '$h کاتژمێر و $m خولەک';
}

/// 🧱 کارتەکان بە grid: مۆبایل ١ ستوون، تابلێت ٢، کۆمپیوتەر ٣ (لە جیاتی لیستی درێژ)
/// [even]: کارتەکانی هەر ڕیزێک یەک بەرزییان هەیە (ناوەڕۆکەکە نابێت LayoutBuilderی تێدا بێت)
Widget attCardGrid(List<Widget> cards, {double gap = 10, double minWidth = 330, bool even = false}) => LayoutBuilder(
      builder: (context, c) {
        // کارت لە ستوون کەمتر بوو: هەموو پانییەکە دەگرن، لایەکی بەتاڵ نامێنێتەوە
        final cols = (c.maxWidth / minWidth).floor().clamp(1, cards.length.clamp(1, 3));
        if (cols == 1) return Column(children: [for (final w in cards) Padding(padding: EdgeInsets.only(bottom: gap), child: w)]);
        if (even) {
          return Column(children: [
            for (var i = 0; i < cards.length; i += cols)
              Padding(
                padding: EdgeInsets.only(bottom: gap),
                child: IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (var j = i; j < i + cols; j++) ...[
                      if (j > i) SizedBox(width: gap),
                      Expanded(child: j < cards.length ? cards[j] : const SizedBox.shrink()),
                    ],
                  ]),
                ),
              ),
          ]);
        }
        final w = (c.maxWidth - gap * (cols - 1)) / cols;
        return Padding(
          padding: EdgeInsets.only(bottom: gap),
          child: Wrap(spacing: gap, runSpacing: gap, children: [for (final x in cards) SizedBox(width: w, child: x)]),
        );
      },
    );

/// 🔢 کارتی ژمارە کە فلتەریشە (چاوەڕوان / پەسەندکراو / …)
class AttKpiTile extends StatelessWidget {
  const AttKpiTile({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.color,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final int? count;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => MediaQuery.sizeOf(context).width >= 900 ? _wide() : _narrow();

  /// کۆمپیوتەر: ئایکۆن لە تەنیشت ژمارە و ناوەکە (کارتێکی نزم)
  Widget _wide() => ProCard(
        selected: selected,
        accent: AppColors.fg(color),
        onTap: onTap,
        radius: AppRadius.lg,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Row(children: [
            ProIcon(icon, color: color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (count != null)
                    Text('$count',
                        style: TextStyle(
                            fontFamily: AppTheme.display,
                            fontWeight: FontWeight.w800,
                            fontSize: AppText.h2,
                            color: AppColors.ink,
                            height: 1.2)),
                  Text(label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: count == null ? AppText.md : AppText.sm,
                          fontWeight: FontWeight.w700,
                          color: count == null ? AppColors.ink : AppColors.muted)),
                ],
              ),
            ),
          ]),
        ),
      );

  Widget _narrow() => Material(
        color: selected ? color.withValues(alpha: .12) : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: selected ? color : AppColors.line, width: selected ? 1.6 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: color, size: 22),
              const SizedBox(height: 4),
              // ژمارەی گەورە بچووک دەبێتەوە، نەک دابەش بێت بەسەر دوو دێڕدا
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(count == null ? '—' : '$count',
                    maxLines: 1,
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, color: color, height: 1.1)),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(label, maxLines: 1, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
              ),
            ]),
          ),
        ),
      );
}

/// ℹ️ ڕوونکردنەوە لە پەنجەرەیەکدا (لە جیاتی دەقی درێژ لە سەرەوەی پەڕە)
Future<void> attShowInfo(BuildContext context, String title, String text) => showDialog<void>(
      context: context,
      builder: (c) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          icon: Icon(Icons.lightbulb_outline_rounded, color: attBlue),
          title: Text(title),
          content: Text(text, style: const TextStyle(height: 1.6)),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('تێگەیشتم'))],
        ),
      ),
    );

/// ئایکۆنی تیمێک (هەمان ئایکۆن لە ڕۆژانە، کارمەندان و نەخشە)
IconData teamIcon(String key) => switch (key) {
      'supervisors' => Icons.badge_rounded,
      'compactor' => Icons.local_shipping_rounded,
      'market' => Icons.storefront_rounded,
      _ => Icons.cleaning_services_rounded,
    };

/// 📌 لیستێک کە گەڕان و فلتەرەکانی لە کاتی سکڕۆڵدا هەمیشە لە سەرەوە دەمێننەوە.
/// [top] لەگەڵ لیستەکە سکڕۆڵ دەبێت، [sticky] جێگیرە، [body] ناوەڕۆکەکەیە.
Widget attStickyList({
  List<Widget> top = const [],
  required List<Widget> sticky,
  required List<Widget> body,
  double side = 12,
  double topPad = 12,
  double bottomPad = 28,
  Color? background,
  ScrollController? controller,
}) =>
    CustomScrollView(
      controller: controller,
      physics: const AlwaysScrollableScrollPhysics(),
      slivers: [
        if (top.isNotEmpty)
          SliverPadding(
            padding: EdgeInsets.fromLTRB(side, topPad, side, 0),
            sliver: SliverList.list(children: top),
          ),
        PinnedHeaderSliver(
          child: Container(
            key: const Key('sticky-bar'),
            color: background ?? AppColors.paper,
            // کۆمپیوتەر (بۆشایی لا 24): هەمان بۆشایی 16 ی نێوان کارتەکان
            padding: EdgeInsets.fromLTRB(side, top.isEmpty ? topPad : (side >= 24 ? 16 : 8), side, 8),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: sticky),
          ),
        ),
        SliverPadding(
          padding: EdgeInsets.fromLTRB(side, 4, side, bottomPad),
          sliver: SliverList.list(children: body),
        ),
      ],
    );


/// 📅 ناوی مانگ و ڕۆژ بە کوردی (هەمان شێوە لە هەموو ئەپەکەدا)
const kuMonthNames = [
  'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران',
  'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم',
];
const kuDayNames = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];

/// «سێشەممە، 15ی کانوونی یەکەم» (+ ساڵ ئەگەر year)
String kuLongDate(DateTime d, {bool year = false}) =>
    '${kuDayNames[d.weekday - 1]}، ${d.day}ی ${kuMonthNames[d.month - 1]}${year ? ' ${d.year}' : ''}';

/// سڵاوی کات: پێش ١٢ بەیانی، پێش ١٧ ڕۆژ، دواتر ئێوارە
String kuGreeting([DateTime? at]) {
  final h = (at ?? DateTime.now()).hour;
  return h < 12 ? 'بەیانیت باش' : (h < 17 ? 'ڕۆژت باش' : 'ئێوارەت باش');
}
