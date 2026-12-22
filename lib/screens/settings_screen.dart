// lib/screens/settings_screen.dart
//
// ⚙️ ڕێکخستنەکان: فۆنت، قەبارەی نووسین، نەخشە، ئاگادارکردنەوە، داتای ئۆفلاین و دەربارە.
// هەموو شتێک تەنها لەسەر ئەم ئامێرە پاشەکەوت دەکرێت.
import '../widgets/att_alert.dart';
import 'package:flutter/material.dart';

import '../services/admin_tools.dart' show AdminAlerts, appBuild;
import '../services/app_settings.dart';
import '../services/offline_cache.dart';
import '../services/offline_http.dart';
import '../services/outbox.dart';
import '../services/push_service.dart';
import '../services/supervisor_reminders.dart';
import '../theme.dart';
import 'attendance_widgets.dart';
import 'help_screen.dart';
import 'tracking_screen.dart' show MapStyle, mapStyle, loadMapStyle, setMapStyle, mapStyleIcon;
import '../widgets/app_sheet.dart';
import '../widgets/even_grid.dart';

enum SettingsRole { worker, supervisor, admin }

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, required this.role, this.helpRoles = const []});

  final SettingsRole role;

  /// بەشەکانی «یارمەتی» کە لە خوارەوە دەکرێنەوە
  final List<HelpRole> helpRoles;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  Set<String>? _adminOff;

  @override
  void initState() {
    super.initState();
    loadMapStyle();
    if (widget.role == SettingsRole.admin) {
      AdminAlerts.offGroups().then((o) {
        if (mounted) setState(() => _adminOff = o);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: AppBar(title: const Text('ڕێکخستنەکان')),
      body: WideBody(maxWidth: 820, child: ListenableBuilder(
        listenable: Listenable.merge([
          AppSettings.look,
          AppSettings.supervisorReminders,
          AppSettings.workerNotices,
          mapStyle,
          Outbox.pending,
          OfflineQueue.pending,
        ]),
        builder: (context, _) => Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 720),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
              children: [
                _preview(),
                _title(Icons.dark_mode_rounded, 'ڕەنگی ئەپ'),
                _themeGrid(),
                _title(Icons.font_download_rounded, 'جۆری فۆنت'),
                _fontGrid(),
                _title(Icons.format_size_rounded, 'قەبارەی نووسین'),
                _sizeGrid(),
                _title(Icons.map_rounded, 'نەخشە'),
                _mapGrid(),
                _title(Icons.notifications_rounded, 'ئاگادارکردنەوە'),
                ..._notifications(),
                _title(Icons.cloud_off_rounded, 'داتا و ئۆفلاین'),
                _data(),
                _title(Icons.info_outline_rounded, 'دەربارە'),
                _about(),
                const SizedBox(height: 16),
                Center(
                  child: TextButton.icon(
                    key: const Key('settings-reset'),
                    onPressed:
                        (AppSettings.font.value == AppFont.goran && AppSettings.textSize.value == AppTextSize.normal && AppSettings.themeMode.value == AppThemeMode.light)
                        ? null
                        : () => AppSettings.resetLook(),
                    icon: const Icon(Icons.restart_alt_rounded),
                    label: const Text('گەڕانەوەی ڕووکار بۆ بنەڕەت'),
                  ),
                ),
              ],
            ),
          ),
        ),
      )),
    );
  }

  // ── بەشەکان ─────────────────────────────────────────────

  Widget _title(IconData icon, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 22, 4, 10),
    child: Row(
      children: [
        Icon(icon, size: 20, color: AppColors.brand),
        const SizedBox(width: 8),
        Text(
          text,
          style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, color: AppColors.ink),
        ),
      ],
    ),
  );

  BoxDecoration _box({bool on = false}) => BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    border: Border.all(color: on ? AppColors.brand : AppColors.line, width: on ? 2 : 1),
    boxShadow: on ? AppColors.softShadow : null,
  );

  /// پێشبینین: هەر گۆڕانکارییەک یەکسەر لێرە دەردەکەوێت
  Widget _preview() {
    final f = AppSettings.font.value;
    return Container(
      key: const Key('settings-preview'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.visibility_rounded, color: AppColors.goldSoft, size: 18),
              const SizedBox(width: 6),
              Text(
                'پێشبینین • ${f.label} • ${AppSettings.textSize.value.label}',
                style: const TextStyle(color: AppColors.goldSoft, fontSize: AppText.sm, fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'ژینگەپارێزی کەلار',
            style: TextStyle(
              fontFamily: AppTheme.display,
              fontSize: AppText.h2,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'ئەمڕۆ ٤٢ لە ٤٨ کرێکار ئامادەن. لیستی تیمی ڕزگاری نێردرا.',
            style: TextStyle(color: Colors.white, fontSize: AppText.lg, height: 1.6),
          ),
          const SizedBox(height: 4),
          const Text('١٢٣٤٥٦٧٨٩٠  •  1234567890', style: TextStyle(color: AppColors.goldSoft, fontSize: AppText.md)),
        ],
      ),
    );
  }

  Widget _check(bool on) => AnimatedContainer(
    duration: const Duration(milliseconds: 180),
    width: 26,
    height: 26,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: on ? AppColors.brand : Colors.transparent,
      border: Border.all(color: on ? AppColors.brand : AppColors.outlineStrong, width: 2),
    ),
    child: on ? const Icon(Icons.check_rounded, size: 16, color: Colors.white) : null,
  );

  Widget _option({
    required Key key,
    required bool on,
    required VoidCallback onTap,
    required Widget leading,
    required String title,
    String? subtitle,
    TextStyle? titleStyle,
  }) => Semantics(
    selected: on,
    button: true,
    child: Material(
      color: Colors.transparent,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: _box(on: on),
          child: Row(
            children: [
              _check(on),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      style: (titleStyle ?? const TextStyle()).copyWith(
                        fontSize: titleStyle?.fontSize ?? 15.5,
                        fontWeight: FontWeight.w800,
                        color: on ? AppColors.brand : AppColors.ink,
                      ),
                    ),
                    if (subtitle != null) Text(subtitle, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              leading,
            ],
          ),
        ),
      ),
    ),
  );

  Widget _grid(List<Widget> items) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: EvenGrid(cols: (w) => (w / 165).floor().clamp(1, 3), children: items),
  );

  Widget _fontGrid() => _grid([
    for (final f in AppFont.values)
      _option(
        key: Key('font-${f.name}'),
        on: AppSettings.font.value == f,
        onTap: () => AppSettings.setFont(f),
        title: f.label,
        subtitle: f.latin,
        titleStyle: TextStyle(fontFamily: f.family, fontSize: AppText.xl),
        leading: Text(
          'کەلار',
          style: TextStyle(
            fontFamily: f.family,
            fontFamilyFallback: AppSettings.fallbackFor(f.family),
            fontSize: AppText.h2,
            fontWeight: FontWeight.w700,
            color: AppColors.muted,
          ),
        ),
      ),
  ]);

  Widget _themeGrid() => _grid([
    for (final (m, icon, c) in const [
      (AppThemeMode.light, Icons.light_mode_rounded, Color(0xFFE08A1E)),
      (AppThemeMode.dark, Icons.dark_mode_rounded, Color(0xFF5B6CD9)),
      (AppThemeMode.system, Icons.brightness_auto_rounded, Color(0xFF2D8F8F)),
    ])
      _option(
        key: Key('theme-${m.name}'),
        on: AppSettings.themeMode.value == m,
        onTap: () => AppSettings.setThemeMode(m),
        title: m.label,
        subtitle: m.latin,
        leading: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(color: c.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Icon(icon, color: c),
        ),
      ),
  ]);

  Widget _sizeGrid() => _grid([
    for (final s in AppTextSize.values)
      _option(
        key: Key('size-${s.name}'),
        on: AppSettings.textSize.value == s,
        onTap: () => AppSettings.setTextSize(s),
        title: s.label,
        subtitle: '${(s.factor * 100).round()}٪',
        leading: Text(
          'ئا',
          textScaler: TextScaler.noScaling,
          style: TextStyle(fontSize: AppText.xl * s.factor, fontWeight: FontWeight.w800, color: AppColors.muted),
        ),
      ),
  ]);

  Widget _mapGrid() => _grid([
    for (final (m, t, sub) in const [
      (MapStyle.dark, 'تاریک', 'وەک نەخشەی ڕێبەری کەلار'),
      (MapStyle.normal, 'ئاسایی', 'نەخشەی ڕووناک'),
      (MapStyle.satellite, 'وێنەی ئاسمانی', 'Satellite'),
    ])
      _option(
        key: Key('map-${m.name}'),
        on: mapStyle.value == m,
        onTap: () => setMapStyle(m),
        title: t,
        subtitle: sub,
        leading: Icon(mapStyleIcon(m), color: AppColors.muted),
      ),
  ]);

  Widget _switch({
    required Key key,
    required IconData icon,
    required Color color,
    required String title,
    required String subtitle,
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    decoration: _box(),
    clipBehavior: Clip.antiAlias,
    child: Material(
      color: Colors.transparent,
      child: SwitchListTile(
        key: key,
        value: value,
        onChanged: onChanged,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        secondary: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Icon(icon, color: color),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(subtitle),
      ),
    ),
  );

  List<Widget> _notifications() {
    final out = <Widget>[];
    if (widget.role == SettingsRole.supervisor) {
      out.add(
        _switch(
          key: const Key('notify-supervisor'),
          icon: Icons.alarm_rounded,
          color: AppColors.hiVisText,
          title: 'بیرخستنەوەی ناردنی لیست',
          subtitle: '${SupervisorReminders.minutesBefore} خولەک پێش کۆتا کاتی ناردنی ئامادەنەبوون',
          value: AppSettings.supervisorReminders.value,
          onChanged: (v) async {
            await AppSettings.setSupervisorReminders(v);
            // کوژاندنەوە: ئاگادارکردنەوە دانراوەکان یەکسەر لادەبرێن؛ هەڵکردنەوە لە کردنەوەی داهاتووی لیست دادەنرێتەوە
            if (!v) await SupervisorReminders.schedule(const []);
          },
        ),
      );
    }
    if (widget.role != SettingsRole.admin) {
      out.add(
        _switch(
          key: const Key('notify-worker'),
          icon: Icons.campaign_rounded,
          color: AppColors.leave,
          title: 'ئاگادارییەکانی خۆم',
          subtitle: 'لێبڕین، ئیزافی، کەرەستە و وەڵامی داواکارییەکانم',
          value: AppSettings.workerNotices.value,
          onChanged: AppSettings.setWorkerNotices,
        ),
      );
    }
    if (widget.role == SettingsRole.admin) {
      final off = _adminOff;
      if (off == null) {
        out.add(
          const Padding(
            padding: EdgeInsets.all(16),
            child: Center(child: CircularProgressIndicator()),
          ),
        );
      } else {
        final all = AdminAlerts.groups.keys.every((g) => !off.contains(g));
        out.add(
          _switch(
            key: const Key('notify-admin-all'),
            icon: Icons.notifications_active_rounded,
            color: AppColors.brand,
            title: 'هەموو ئاگادارکردنەوەکان',
            subtitle: '${AdminAlerts.groups.length - off.length} لە ${AdminAlerts.groups.length} چالاکە لەم ئامێرە',
            value: all,
            onChanged: (v) => _setAdmin(AdminAlerts.groups.keys, v),
          ),
        );
        out.add(
          Container(
            decoration: _box(),
            clipBehavior: Clip.antiAlias,
            child: Material(
              color: Colors.transparent,
              child: Column(
                children: [
                  for (final (i, MapEntry(key: g, value: (t, sub))) in AdminAlerts.groups.entries.indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                    SwitchListTile(
                      key: Key('notify-admin-$g'),
                      value: !off.contains(g),
                      onChanged: (v) => _setAdmin([g], v),
                      title: Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
                      subtitle: Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      }
    }
    return out;
  }

  Future<void> _setAdmin(Iterable<String> groups, bool on) async {
    for (final g in groups.toList()) {
      await AdminAlerts.setGroup(g, on);
    }
    final o = await AdminAlerts.offGroups();
    if (mounted) setState(() => _adminOff = o);
    await PushService.syncSettings();
  }

  Widget _data() {
    final waiting = Outbox.pending.value + OfflineQueue.pending.value;
    return Container(
      decoration: _box(),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: Column(
          children: [
            ListTile(
              leading: Icon(
                waiting == 0 ? Icons.cloud_done_rounded : Icons.cloud_upload_rounded,
                color: waiting == 0 ? AppColors.present : AppColors.hiVisText,
              ),
              title: Text(
                waiting == 0 ? 'هەموو شتێک نێردراوە' : '$waiting کار چاوەڕێی ئینتەرنێتە',
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
              subtitle: Text(
                waiting == 0
                    ? 'هیچ کارێک لەسەر ئەم ئامێرە نەماوە کە نەنێردرابێت'
                    : 'کاتێک ئینتەرنێت گەڕایەوە خۆکار دەنێردرێن. ئەپەکە دامەخە.',
              ),
            ),
            const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              key: const Key('settings-clear-cache'),
              leading: Icon(Icons.cleaning_services_rounded, color: AppColors.brand),
              title: const Text('سڕینەوەی داتای هەڵگیراو', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('ئەو لاپەڕانەی بۆ کاتی بێ ئینتەرنێت هەڵگیراون. کارە نەنێردراوەکان نەسڕدرێنەوە.'),
              onTap: _clearCache,
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _clearCache() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AttAlert(
        icon: Icon(Icons.delete_sweep_rounded, color: AppColors.danger),
        title: const Text('داتای هەڵگیراو بسڕدرێتەوە؟'),
        content: const Text(
          'ئەپەکە دووبارە زانیارییەکان لە سێرڤەر وەردەگرێتەوە. تا ئەو کاتە، بێ ئینتەرنێت ئەو لاپەڕانە بەتاڵ دەبن.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('سڕینەوە')),
        ],
      ),
    );
    if (ok != true) return;
    await OfflineHttpClient.clearAll();
    if (mounted) attSnack(context, 'داتای هەڵگیراو سڕایەوە');
  }

  Widget _about() => Container(
    decoration: _box(),
    clipBehavior: Clip.antiAlias,
    child: Material(
      color: Colors.transparent,
      child: Column(
        children: [
          ListTile(
            leading: ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: Image.asset(
                'assets/images/logo.png',
                width: 40,
                height: 40,
                errorBuilder: (_, _, _) => Icon(Icons.eco_rounded, color: AppColors.brand),
              ),
            ),
            title: const Text('ژینگەپارێزی کەلار', style: TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text(appBuild > 0 ? 'وەشانی $appBuild' : 'ئامادەبوون، مووچە، مەخزەن و وەرشە'),
          ),
          if (widget.helpRoles.isNotEmpty) ...[
            const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              key: const Key('settings-help'),
              leading: Icon(Icons.help_outline_rounded, color: AppColors.leave),
              title: const Text('یارمەتی', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('چۆن ئەپەکە بەکاربهێنم'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => HelpScreen(role: widget.helpRoles.first, roles: widget.helpRoles),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}

/// کردنەوەی ڕێکخستنەکان
Future<void> openSettings(BuildContext context, SettingsRole role, {List<HelpRole> help = const []}) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(role: role, helpRoles: help),
      ),
    );
