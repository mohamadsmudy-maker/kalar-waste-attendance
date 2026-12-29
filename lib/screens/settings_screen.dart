// lib/screens/settings_screen.dart
//
// ⚙️ ڕێکخستنەکان: ڕووکار (ڕەنگ، فۆنت، قەبارە)، نەخشە، ئاگادارکردنەوە، داتای ئۆفلاین و دەربارە.
// هەموو شتێک تەنها لەسەر ئەم ئامێرە پاشەکەوت دەکرێت.
//   • کۆمپیوتەر: لیستی بەشەکان لە لای ڕاست، تەنها بەشی هەڵبژێردراو لە تەنیشتی.
//   • مۆبایل: هەموو بەشەکان لە یەک پەڕەی خشۆکدا.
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
import '../widgets/pro_frame.dart';
import '../widgets/pro_ui.dart';
import 'admin/alert_switches.dart';
import 'admin/auto_notices_view.dart';
import 'admin/excel_lists_panel.dart';
import 'attendance_widgets.dart';
import 'help_screen.dart';
import 'tracking_screen.dart' show MapStyle, mapStyle, loadMapStyle, setMapStyle;

enum SettingsRole { worker, supervisor, admin }

/// بەشەکان
enum _Sec {
  look(Icons.palette_rounded, 'ڕووکار', 'ڕەنگ، فۆنت و قەبارەی نووسین'),
  map(Icons.map_rounded, 'نەخشە', 'شێوەی نەخشە لە هەموو شاشەکاندا'),
  notify(Icons.notifications_rounded, 'ئاگادارکردنەوە', 'تەنها بۆ ئەم ئامێرە'),
  staffNotices(Icons.campaign_rounded, 'ئاگاداری بۆ کارمەندان', 'ئەوانەی خۆیان دەنێردرێن بۆ ئەپی کارمەندان (بۆ هەمووان)'),
  data(Icons.cloud_sync_rounded, 'داتا و ئۆفلاین', 'ئەوەی لەسەر ئەم ئامێرە هەڵگیراوە'),
  lists(Icons.table_view_rounded, 'لیستەکان بە Excel', 'کارمەندان، ئۆتۆمبێل، مەخزەن: دابەزاندن و نوێکردنەوە'),
  about(Icons.info_rounded, 'دەربارە و یارمەتی', 'وەشان، یارمەتی و گەڕانەوە بۆ بنەڕەت');

  const _Sec(this.icon, this.title, this.hint);
  final IconData icon;
  final String title, hint;
}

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
  _Sec _sec = _Sec.look;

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

  int get _waiting => Outbox.pending.value + OfflineQueue.pending.value;

  /// «لیستەکان بە Excel» و «ئاگاداری بۆ کارمەندان» تەنها بۆ ئەدمین
  List<_Sec> get _secs => [
        for (final s in _Sec.values)
          if ((s != _Sec.lists && s != _Sec.staffNotices) || widget.role == SettingsRole.admin) s,
      ];

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: ProBar(title: const ProBarTitle('ڕێکخستنی ئەپ')),
          body: ListenableBuilder(
            listenable: Listenable.merge([
              AppSettings.look,
              AppSettings.supervisorReminders,
              AppSettings.workerNotices,
              mapStyle,
              Outbox.pending,
              OfflineQueue.pending,
            ]),
            builder: (context, _) => LayoutBuilder(
              builder: (context, c) => c.maxWidth >= 1000 ? _wide() : _narrow(),
            ),
          ),
        ),
      );

  /// مۆبایل: هەموو بەشەکان بەدوای یەکدا
  Widget _narrow() => ProPage(
        maxWidth: 720,
        children: [
          for (final s in _secs) ...[
            if (s != _Sec.look) const SizedBox(height: 26),
            ProHeading(s.title, icon: s.icon, hint: s.hint),
            const SizedBox(height: 12),
            ..._body(s),
          ],
        ],
      );

  /// کۆمپیوتەر: لیستی بەشەکان + بەشی هەڵبژێردراو
  Widget _wide() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: ProWidth.page + 48),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 312,
              child: ListView(
                padding: const EdgeInsetsDirectional.fromSTEB(24, 20, 0, 24),
                children: [
                  ProCard(
                    padding: const EdgeInsets.all(8),
                    child: Column(children: [for (final s in _secs) _navItem(s)]),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                key: ValueKey('settings-${_sec.name}'),
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
                children: [
                  ProHeading(_sec.title, icon: _sec.icon, hint: _sec.hint),
                  const SizedBox(height: 16),
                  ..._body(_sec),
                ],
              ),
            ),
          ]),
        ),
      );

  String _navNote(_Sec s) => switch (s) {
        _Sec.look => '${AppSettings.themeMode.value.label} • ${AppSettings.font.value.label} • ${AppSettings.textSize.value.label}',
        _Sec.map => _maps.firstWhere((m) => m.$1 == mapStyle.value).$2,
        _Sec.notify => switch (widget.role) {
            SettingsRole.admin when _adminOff != null =>
              '${AdminAlerts.groups.length - _adminOff!.length} لە ${AdminAlerts.groups.length} چالاکە',
            SettingsRole.admin => '…',
            _ => AppSettings.workerNotices.value ? 'چالاکە' : 'کوژاوەیە',
          },
        _Sec.staffNotices => 'غیاب، لێبڕین، مووچە، مۆڵەت …',
        _Sec.data => _waiting == 0 ? 'هەموو شتێک نێردراوە' : '$_waiting کار چاوەڕێیە',
        _Sec.lists => '${excelLists.length} لیست',
        _Sec.about => appBuild > 0 ? 'وەشانی $appBuild' : 'ژینگەپارێزی کەلار',
      };

  Widget _navItem(_Sec s) {
    final on = _sec == s;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Semantics(
        selected: on,
        button: true,
        child: Material(
          color: on ? AppColors.fill(AppColors.brand) : Colors.transparent,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            key: Key('settings-nav-${s.name}'),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => setState(() => _sec = s),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(children: [
                Icon(s.icon, size: 22, color: on ? AppColors.goldOnBrand : AppColors.muted),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(s.title,
                        style: TextStyle(fontWeight: FontWeight.w800, height: 1.4, color: on ? Colors.white : AppColors.ink)),
                    Text(_navNote(s),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.xs, height: 1.45, color: on ? Colors.white : AppColors.muted)),
                  ]),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _body(_Sec s) => switch (s) {
        _Sec.look => _look(),
        _Sec.map => [_mapGrid()],
        _Sec.notify => _notifications(),
        _Sec.data => [_data()],
        _Sec.lists => const [ExcelListsPanel()],
        _Sec.staffNotices => const [AutoNoticesView(embedded: true)],
        _Sec.about => _about(),
      };

  Widget _label(String t) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 20, 4, 8),
        child: Text(t, style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800, color: AppColors.ink)),
      );

  // ── ڕووکار ──

  List<Widget> _look() => [
        _preview(),
        _label('ڕەنگی ئەپ'),
        _themeGrid(),
        _label('جۆری فۆنت'),
        _fontGrid(),
        _label('قەبارەی نووسین'),
        _sizeGrid(),
      ];

  /// پێشبینین: پارچەیەکی ڕاستەقینەی ئەپەکە. هەر گۆڕانکارییەک یەکسەر لێرە دەردەکەوێت
  Widget _preview() {
    final intro = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.visibility_rounded, color: AppColors.gold, size: 18),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            'پێشبینین • ${AppSettings.font.value.label} • ${AppSettings.textSize.value.label}',
            style: const TextStyle(color: AppColors.goldSoft, fontSize: AppText.sm, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
      const SizedBox(height: 8),
      Text(
        'ژینگەپارێزی کەلار',
        style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h2, fontWeight: FontWeight.w800, color: Colors.white),
      ),
      const SizedBox(height: 4),
      const Text(
        'ئەمڕۆ 42 لە 48 کرێکار ئامادەن. لیستی تیمی ڕزگاری نێردرا.',
        style: TextStyle(color: Colors.white, fontSize: AppText.md, height: 1.6),
      ),
      const SizedBox(height: 6),
      const Text('1234567890  •  ١٢٣٤٥٦٧٨٩٠', style: TextStyle(color: AppColors.goldSoft, fontSize: AppText.sm)),
    ]);
    final sample = Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const ProIcon(Icons.groups_rounded, size: 38),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('کرێکارانی سەر جادە', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.ink)),
              Text('شەفتی بەیانیان', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
          ProTag('نێردراوە', color: AppColors.present, icon: Icons.check_rounded),
        ]),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: ProMeter(42 / 48, height: 8, color: AppColors.present)),
          const SizedBox(width: 10),
          Text('42 / 48', textDirection: TextDirection.ltr, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.ink)),
        ]),
      ]),
    );
    return ProHero(
      key: const Key('settings-preview'),
      padding: const EdgeInsets.all(18),
      child: LayoutBuilder(
        builder: (context, c) => c.maxWidth >= 620
            ? Row(children: [
                Expanded(child: intro),
                const SizedBox(width: 20),
                Expanded(child: sample),
              ])
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [intro, const SizedBox(height: 14), sample]),
      ),
    );
  }

  /// هەڵبژاردنێک: نموونەیەک لە سەرەوە، ناو لە ژێری؛ هەڵبژێردراو نیشانەی ✓ ی هەیە
  Widget _choice({
    required Key key,
    required bool on,
    required VoidCallback onTap,
    required Widget sample,
    required String title,
    required String subtitle,
    TextStyle? titleStyle,
    double height = 84,
  }) =>
      Semantics(
        selected: on,
        button: true,
        child: ProCard(
          inkKey: key,
          selected: on,
          onTap: onTap,
          radius: AppRadius.lg,
          padding: const EdgeInsets.all(8),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Stack(children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.md),
                child: SizedBox(height: height, width: double.infinity, child: sample),
              ),
              if (on)
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: AppColors.fill(AppColors.brand),
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 1.6),
                    ),
                    child: const Icon(Icons.check_rounded, size: 15, color: Colors.white),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: (titleStyle ?? const TextStyle())
                        .copyWith(fontWeight: FontWeight.w800, height: 1.4, color: on ? AppColors.fg(AppColors.brand) : AppColors.ink)),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.xs, height: 1.5, color: AppColors.muted)),
              ]),
            ),
          ]),
        ),
      );

  Widget _themeGrid() => ProGrid(minWidth: 200, maxCols: 3, minCols: 3, children: [
        for (final m in AppThemeMode.values)
          _choice(
            key: Key('theme-${m.name}'),
            on: AppSettings.themeMode.value == m,
            onTap: () => AppSettings.setThemeMode(m),
            title: m.label,
            subtitle: m.latin,
            sample: CustomPaint(painter: _ThemeThumb(m)),
          ),
      ]);

  Widget _specimen(Widget child) => ColoredBox(color: AppColors.wash, child: Center(child: child));

  Widget _fontGrid() => ProGrid(minWidth: 190, maxCols: 4, minCols: 2, children: [
        for (final f in AppFont.values)
          _choice(
            key: Key('font-${f.name}'),
            on: AppSettings.font.value == f,
            onTap: () => AppSettings.setFont(f),
            title: f.label,
            subtitle: f.latin,
            titleStyle: TextStyle(fontFamily: f.family, fontFamilyFallback: AppSettings.fallbackFor(f.family)),
            sample: _specimen(
              Text(
                'کەلار',
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  fontFamily: f.family,
                  fontFamilyFallback: AppSettings.fallbackFor(f.family),
                  fontSize: 32,
                  height: 1.4,
                  fontWeight: FontWeight.w700,
                  color: AppColors.ink,
                ),
              ),
            ),
          ),
      ]);

  Widget _sizeGrid() => ProGrid(minWidth: 190, maxCols: 4, minCols: 2, children: [
        for (final s in AppTextSize.values)
          _choice(
            key: Key('size-${s.name}'),
            on: AppSettings.textSize.value == s,
            onTap: () => AppSettings.setTextSize(s),
            title: s.label,
            subtitle: '${(s.factor * 100).round()}٪',
            sample: _specimen(
              Text(
                'نووسین',
                textScaler: TextScaler.noScaling,
                style: TextStyle(fontSize: 22 * s.factor, height: 1.4, fontWeight: FontWeight.w800, color: AppColors.ink),
              ),
            ),
          ),
      ]);

  // ── نەخشە ──

  static const _maps = [
    (MapStyle.dark, 'تاریک', 'وەک نەخشەی ڕێبەری کەلار'),
    (MapStyle.normal, 'ئاسایی', 'نەخشەی ڕووناک'),
    (MapStyle.satellite, 'وێنەی ئاسمانی', 'Satellite'),
  ];

  Widget _mapGrid() => ProGrid(minWidth: 200, maxCols: 3, minCols: 3, children: [
        for (final (m, t, sub) in _maps)
          _choice(
            key: Key('map-${m.name}'),
            on: mapStyle.value == m,
            onTap: () => setMapStyle(m),
            title: t,
            subtitle: sub,
            height: MediaQuery.sizeOf(context).width >= 1000 ? 132 : 92,
            sample: CustomPaint(
              painter: _MapThumb(m),
              child: Center(child: Icon(Icons.location_on_rounded, size: 26, color: m == MapStyle.normal ? AppColors.brandDeep : AppColors.gold)),
            ),
          ),
      ]);

  // ── ئاگادارکردنەوە ──

  List<Widget> _notifications() {
    if (widget.role == SettingsRole.admin) {
      final off = _adminOff;
      if (off == null) {
        return const [Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))];
      }
      final total = AdminAlerts.groups.length;
      return [
        ProPanel(children: [
          ProSwitchTile(
            switchKey: const Key('notify-admin-all'),
            icon: Icons.notifications_active_rounded,
            title: 'هەموو ئاگادارکردنەوەکان',
            subtitle: '${total - off.length} لە $total چالاکە لەم ئامێرە',
            value: off.isEmpty,
            onChanged: (v) => _setAdmin(AdminAlerts.groups.keys, v),
          ),
        ]),
        const SizedBox(height: 12),
        AlertSwitches(off: off, onChanged: _setAdmin),
      ];
    }
    return [
      ProPanel(children: [
        if (widget.role == SettingsRole.supervisor)
          ProSwitchTile(
            switchKey: const Key('notify-supervisor'),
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
        ProSwitchTile(
          switchKey: const Key('notify-worker'),
          icon: Icons.campaign_rounded,
          color: AppColors.leave,
          title: 'ئاگادارییەکانی خۆم',
          subtitle: 'لێبڕین، ئیزافی، کەرەستە و وەڵامی داواکارییەکانم',
          value: AppSettings.workerNotices.value,
          onChanged: AppSettings.setWorkerNotices,
        ),
      ]),
    ];
  }

  Future<void> _setAdmin(Iterable<String> groups, bool on) async {
    for (final g in groups.toList()) {
      await AdminAlerts.setGroup(g, on);
    }
    final o = await AdminAlerts.offGroups();
    if (mounted) setState(() => _adminOff = o);
    await PushService.syncSettings();
  }

  // ── داتا ──

  Widget _data() {
    final waiting = _waiting;
    return ProPanel(children: [
      ProLinkTile(
        icon: waiting == 0 ? Icons.cloud_done_rounded : Icons.cloud_upload_rounded,
        color: waiting == 0 ? AppColors.present : AppColors.hiVisText,
        title: waiting == 0 ? 'هەموو شتێک نێردراوە' : '$waiting کار چاوەڕێی ئینتەرنێتە',
        subtitle: waiting == 0
            ? 'هیچ کارێک لەسەر ئەم ئامێرە نەماوە کە نەنێردرابێت'
            : 'کاتێک ئینتەرنێت گەڕایەوە خۆکار دەنێردرێن. ئەپەکە دامەخە.',
      ),
      ProLinkTile(
        key: const Key('settings-clear-cache'),
        icon: Icons.cleaning_services_rounded,
        title: 'سڕینەوەی داتای هەڵگیراو',
        subtitle: 'ئەو لاپەڕانەی بۆ کاتی بێ ئینتەرنێت هەڵگیراون. کارە نەنێردراوەکان نەسڕدرێنەوە.',
        onTap: _clearCache,
      ),
    ]);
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

  // ── دەربارە ──

  bool get _isDefaultLook =>
      AppSettings.font.value == AppFont.goran &&
      AppSettings.textSize.value == AppTextSize.normal &&
      AppSettings.themeMode.value == AppThemeMode.light;

  List<Widget> _about() => [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
          child: Row(children: [
            const AppLogo(size: 64),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('ژینگەپارێزی کەلار',
                    style: TextStyle(
                        fontFamily: AppTheme.display, fontSize: AppText.xl, fontWeight: FontWeight.w800, color: Colors.white)),
                const Text('ئامادەبوون، مووچە، مەخزەن و وەرشە', style: TextStyle(fontSize: AppText.sm, color: Colors.white70)),
              ]),
            ),
            if (appBuild > 0) Text('وەشانی $appBuild', style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w800)),
          ]),
        ),
        const SizedBox(height: 12),
        ProPanel(children: [
          if (widget.helpRoles.isNotEmpty)
            ProLinkTile(
              key: const Key('settings-help'),
              icon: Icons.help_rounded,
              color: AppColors.leave,
              title: 'یارمەتی',
              subtitle: 'چۆن ئەپەکە بەکاربهێنم',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => HelpScreen(role: widget.helpRoles.first, roles: widget.helpRoles)),
              ),
            ),
          ProLinkTile(
            key: const Key('settings-reset'),
            icon: Icons.restart_alt_rounded,
            color: _isDefaultLook ? AppColors.muted : AppColors.brand,
            title: 'گەڕانەوەی ڕووکار بۆ بنەڕەت',
            subtitle: _isDefaultLook ? 'ڕووکارەکە ئێستا لەسەر بنەڕەتە' : 'ڕەنگی ڕووناک، فۆنتی گۆران و قەبارەی ئاسایی',
            onTap: _isDefaultLook ? null : AppSettings.resetLook,
          ),
        ]),
      ];
}

/// 🖼️ بچووککراوەی ڕووکار: سەری سەوز، لیستی لا و دوو کارت (وەک ئامێرەکە = نیوە بە نیوە)
class _ThemeThumb extends CustomPainter {
  const _ThemeThumb(this.mode);
  final AppThemeMode mode;

  void _draw(Canvas c, Size s, {required bool dark}) {
    Paint p(int light, int dark_) => Paint()..color = Color(dark ? dark_ : light);
    RRect box(double x, double y, double w, double h, [double r = 4]) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(x, y, w, h), Radius.circular(r));
    final side = s.width * .2;
    c.drawRect(Offset.zero & s, p(0xFFF2F7F4, 0xFF0E1613));
    c.drawRect(Rect.fromLTWH(s.width - side, 0, side, s.height), p(0xFF0B3326, 0xFF0B1511));
    for (var i = 0; i < 4; i++) {
      c.drawRRect(box(s.width - side + 8, 14 + i * 14.0, side - 16, 5, 3), Paint()..color = Color(i == 1 ? 0xFFD9B45A : 0x40FFFFFF));
    }
    final w = s.width - side;
    c.drawRRect(box(10, 10, w - 20, 24), p(0xFF14563C, 0xFF2F8F63));
    c.drawRRect(box(w * .5, 18, w * .5 - 20, 7, 3), Paint()..color = const Color(0xD9FFFFFF));
    final cw = (w - 28) / 2;
    for (var i = 0; i < 2; i++) {
      final x = 10 + i * (cw + 8);
      c.drawRRect(box(x, 42, cw, s.height - 52), p(0xFFFFFFFF, 0xFF1F2D26));
      c.drawRRect(box(x + cw * .4, 49, cw * .6 - 8, 5, 3), p(0xFF9DB0A6, 0xFF7F9488));
      c.drawRRect(box(x + cw * .55, 59, cw * .45 - 8, 5, 3), p(0xFFD5DFD9, 0xFF3B4E45));
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (mode != AppThemeMode.system) return _draw(canvas, size, dark: mode == AppThemeMode.dark);
    _draw(canvas, size, dark: false);
    canvas.save();
    canvas.clipPath(Path()
      ..moveTo(0, 0)
      ..lineTo(size.width * .62, 0)
      ..lineTo(size.width * .38, size.height)
      ..lineTo(0, size.height)
      ..close());
    _draw(canvas, size, dark: true);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_ThemeThumb old) => old.mode != mode;
}

/// 🗺️ بچووککراوەی نەخشە بە ڕەنگی هەر جۆرێک
class _MapThumb extends CustomPainter {
  const _MapThumb(this.style);
  final MapStyle style;

  @override
  void paint(Canvas canvas, Size s) {
    final (bg, road, park, block) = switch (style) {
      MapStyle.dark => (const Color(0xFF1C2333), const Color(0xFF3C4763), const Color(0xFF23383A), const Color(0xFF252E42)),
      MapStyle.normal => (const Color(0xFFF1EDE3), const Color(0xFFFFFFFF), const Color(0xFFCBE3BF), const Color(0xFFE4DECF)),
      MapStyle.satellite => (const Color(0xFF7E7358), const Color(0xFFB9B09B), const Color(0xFF51663A), const Color(0xFF97896A)),
    };
    canvas.clipRect(Offset.zero & s);
    canvas.drawRect(Offset.zero & s, Paint()..color = bg);
    final w = s.width, h = s.height;
    canvas.drawPath(
        Path()
          ..moveTo(0, h * .62)
          ..lineTo(w * .3, h * .5)
          ..lineTo(w * .36, h)
          ..lineTo(0, h)
          ..close(),
        Paint()..color = park);
    for (final (x, y, bw, bh) in const [(.44, .12, .1, .2), (.57, .1, .13, .18), (.76, .16, .14, .22), (.46, .66, .12, .2), (.64, .68, .16, .2)]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(w * x, h * y, w * bw, h * bh), const Radius.circular(3)), Paint()..color = block);
    }
    final r = Paint()
      ..color = road
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    canvas.drawPath(
        Path()
          ..moveTo(-4, h * .3)
          ..quadraticBezierTo(w * .4, h * .42, w + 4, h * .52),
        r..strokeWidth = 7);
    canvas.drawLine(Offset(w * .34, -4), Offset(w * .4, h + 4), r..strokeWidth = 5);
    canvas.drawLine(Offset(w * .73, -4), Offset(w * .62, h + 4), r..strokeWidth = 4);
    canvas.drawLine(Offset(0, h * .84), Offset(w * .38, h * .74), r..strokeWidth = 3);
  }

  @override
  bool shouldRepaint(_MapThumb old) => old.style != style;
}

/// کردنەوەی ڕێکخستنەکان
Future<void> openSettings(BuildContext context, SettingsRole role, {List<HelpRole> help = const []}) =>
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => SettingsScreen(role: role, helpRoles: help),
      ),
    );
