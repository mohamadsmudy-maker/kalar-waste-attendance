// lib/widgets/app_drawer.dart
//
// ☰ مێنیوی لای ڕاست، بە هەمان شێوە بۆ سەرپەرشتیار، چاودێر و کرێکار:
//   • سەرەوە: ناو و ڕۆڵ
//   • ناوەڕاست: ئەوەی تایبەتە بە خۆی ([AppDrawer.sections])
//   • خوارەوە، بۆ هەمووان: ڕێکخستنەکان، دۆخی تاریک، یارمەتی و چوونەدەرەوە
import 'dart:math';

import 'package:flutter/material.dart';

import '../screens/action_sheet.dart' show SheetAction, SheetSection;
import '../screens/admin/admin_screen.dart' show confirmSignOut;
import '../screens/help_screen.dart';
import '../screens/settings_screen.dart';
import '../services/admin_tools.dart' show appBuild;
import '../services/app_settings.dart';
import '../theme.dart';

/// دوگمەی ☰ بۆ `AppBar.leading`
class AppMenuButton extends StatelessWidget {
  const AppMenuButton({super.key});

  @override
  Widget build(BuildContext context) => IconButton(
        key: const Key('app-menu'),
        tooltip: 'مێنیو',
        icon: const Icon(Icons.menu_rounded),
        onPressed: Scaffold.of(context).openDrawer,
      );
}

/// دوگمەی گەڕانەوەی مۆبایل لە ناو PopScope: ئەگەر ☰ کراوە بوو، تەنها ئەو دادەخات (true)
bool closeAppMenu(GlobalKey<ScaffoldState> shell) {
  final s = shell.currentState;
  if (s == null || !s.isDrawerOpen) return false;
  s.closeDrawer();
  return true;
}

class AppDrawer extends StatelessWidget {
  const AppDrawer({
    super.key,
    required this.name,
    required this.role,
    this.place = '',
    this.sections = const [],
    this.counts,
    this.stayOpen = const {},
    required this.onSelect,
    this.onAccount,
    required this.settings,
    required this.help,
  });

  final String name;
  final String role;

  /// تیمەکەی
  final String place;

  final List<SheetSection> sections;

  /// ژمارەی چاوەڕوانی هەر کردارێک، لە کاتی کردنەوەی مێنیوەکەدا
  final Map<String, int> Function()? counts;

  /// ئەوانەی پەڕەیەک دەکەنەوە و دوای گەڕانەوە، مێنیوەکە هێشتا لە هەمان شوێن کراوەیە
  final Set<String> stayOpen;

  final ValueChanged<String> onSelect;

  /// پرۆفایل و پاسۆردی خۆی (سەرپەرشتیار)
  final VoidCallback? onAccount;
  final SettingsRole settings;

  /// بەشەکانی یارمەتی؛ یەکەمیان دەکرێتەوە
  final List<HelpRole> help;

  static void _dark(bool on) => AppSettings.setThemeMode(on ? AppThemeMode.dark : AppThemeMode.light);

  @override
  Widget build(BuildContext context) {
    void close() => Scaffold.of(context).closeDrawer();
    final waiting = counts?.call() ?? const {};
    return Drawer(
      key: const Key('app-drawer'),
      width: min(340, MediaQuery.sizeOf(context).width * .84),
      backgroundColor: AppColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadiusDirectional.horizontal(end: Radius.circular(AppRadius.xl)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(children: [
        _Head(name: name, role: role, place: place),
        Expanded(
          child: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 12),
              children: [
                for (final s in sections)
                  if (s.actions.isNotEmpty) ...[
                    if (s.title != null) _title(s.title!),
                    for (final a in s.actions)
                      _Item(
                        a,
                        count: waiting[a.value] ?? 0,
                        onTap: () {
                          if (!stayOpen.contains(a.value)) close();
                          onSelect(a.value);
                        },
                      ),
                    const _Line(),
                  ],
                _title('ڕێکخستن'),
                if (onAccount case final open?)
                  _Item(
                    const SheetAction('me', Icons.account_circle_rounded, 'هەژمارەکەم', color: Color(0xFF2B6CB0)),
                    onTap: () {
                      close();
                      open();
                    },
                  ),
                _Item(
                  SheetAction('settings', Icons.settings_rounded, 'ڕێکخستنی ئەپ', color: AppColors.brand),
                  // پەڕەیەک دەکاتەوە: دوای گەڕانەوە ☰ هێشتا لە هەمان شوێن کراوەیە
                  onTap: () => openSettings(context, settings, help: help),
                ),
                ListenableBuilder(
                  listenable: AppSettings.look,
                  builder: (context, _) => SwitchListTile(
                    key: const Key('menu-dark'),
                    value: AppSettings.isDark,
                    onChanged: _dark,
                    contentPadding: _Item.padding,
                    shape: _Item.shape,
                    secondary: const _Icon(Icons.dark_mode_rounded, Color(0xFF6A5ACD)),
                    title: Text('دۆخی تاریک', style: _Item.style(AppColors.ink)),
                  ),
                ),
                _Item(
                  const SheetAction('help', Icons.help_outline_rounded, 'یارمەتی', color: Color(0xFF0E7C86)),
                  onTap: () {
                    close();
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => HelpScreen(role: help.first, roles: help)));
                  },
                ),
                const _Line(),
                _Item(
                  SheetAction('out', Icons.logout_rounded, 'چوونەدەرەوە لە هەژمار', color: AppColors.absent),
                  onTap: () {
                    close();
                    confirmSignOut(context);
                  },
                ),
                if (appBuild > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Text('وەشانی $appBuild',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                  ),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  static Widget _title(String t) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 12, 4),
        child: Text(t, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
      );
}

/// سەرپەڕەی سەوز: پیتی یەکەمی ناو، ناو، ڕۆڵ و تیم
class _Head extends StatelessWidget {
  const _Head({required this.name, required this.role, required this.place});

  final String name, role, place;

  @override
  Widget build(BuildContext context) {
    final n = name.trim();
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(18, MediaQuery.paddingOf(context).top + 20, 18, 22),
      decoration: const BoxDecoration(
        gradient: AppColors.emblemGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(AppRadius.xl)),
      ),
      child: Row(children: [
        Container(
          width: 64,
          height: 64,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: Colors.white,
            border: Border.all(color: AppColors.gold, width: 2),
          ),
          child: ExcludeSemantics(
            child: MediaQuery.withNoTextScaling(
              child: n.isEmpty
                  ? const Icon(Icons.person_rounded, size: 34, color: AppColors.emblemDeep)
                  : Text(n.characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: AppText.h1, fontWeight: FontWeight.w900, color: AppColors.emblemDeep)),
            ),
          ),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
              n.isEmpty ? role : n,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w800, color: Colors.white, height: 1.35),
            ),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in [if (n.isNotEmpty) role, place])
                if (t.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0x2BFFFFFF),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: Text(t,
                        style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: Colors.white)),
                  ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

class _Item extends StatelessWidget {
  const _Item(this.a, {required this.onTap, this.count = 0});

  final SheetAction a;
  final VoidCallback onTap;
  final int count;

  static const padding = EdgeInsetsDirectional.fromSTEB(12, 0, 12, 0);
  static final shape = RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg));
  static TextStyle style(Color c) => TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700, color: c);

  @override
  Widget build(BuildContext context) => ListTile(
        key: Key('menu-${a.value}'),
        onTap: onTap,
        contentPadding: padding,
        shape: shape,
        leading: _Icon(a.icon, a.color),
        title: Text(a.title, style: style(a.value == 'out' ? AppColors.absent : AppColors.ink)),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (count > 0)
            Badge(
              backgroundColor: AppColors.fill(AppColors.hiVis),
              label: Text('$count', style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ]),
      );
}

class _Icon extends StatelessWidget {
  const _Icon(this.icon, this.color);

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          color: color.withValues(alpha: AppColors.dark ? .22 : .11),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Icon(icon, size: 23, color: AppColors.fg(color)),
      );
}

class _Line extends StatelessWidget {
  const _Line();

  @override
  Widget build(BuildContext context) => Divider(height: 17, indent: 12, endIndent: 12, color: AppColors.line);
}
