// lib/screens/admin/summary_tab.dart
//
// ☀️ کورتەی ئەمڕۆ (ئەدمین، مۆبایل): ئامادەبوونی ئەمڕۆ، ئەو شتانەی پێویستیان بە کارە،
// کورتەڕێکان و هەژمار (چوونەدەرەوە). لە جیاتی پەنجەرەی «زیاتر»، کە هەمان لیستی بەشەکانی سەرەکی بوو.
import '../help_screen.dart';
import '../settings_screen.dart';
import 'package:flutter/material.dart';

import '../../services/admin_tools.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'audit_screen.dart';
import 'admin_profile_screen.dart';
import 'dashboard_screen.dart';
import 'readiness_screen.dart';
import '../store/store_screen.dart';
import '../workshop/workshop_screen.dart';
import '../worker_profile_screen.dart';
import '../../widgets/app_sheet.dart';

class SummaryTab extends StatefulWidget {
  const SummaryTab({
    super.key,
    required this.shifts,
    this.teams = const [],
    required this.alerts,
    required this.onOpen,
    required this.onFaces,
    required this.onSignOut,
    this.onMap,
    this.loader,
    this.weeklyLoader,
  });

  final List<AttShift> shifts;
  final List<AttTeam> teams;

  /// بۆ تاقیکردنەوە: کورتەی هەفتە
  final Future<WeeklyReport?> Function()? weeklyLoader;
  final AdminAlerts? alerts;

  /// بەشی پەیوەندیدار دەکاتەوە (هەمان کلیلەکانی AdminAlerts)
  final ValueChanged<String> onOpen;
  final VoidCallback onFaces;
  final VoidCallback? onMap;
  final VoidCallback onSignOut;

  /// بۆ تاقیکردنەوە: ناوی ئەدمین و لیستە نێردراوەکانی ئەمڕۆ
  final Future<(String, List<AttSubmission>)> Function()? loader;

  @override
  State<SummaryTab> createState() => _SummaryTabState();
}

class _SummaryTabState extends State<SummaryTab> with AutomaticKeepAliveClientMixin {
  String _name = '';
  String _phone = '';
  List<AttSubmission>? _subs;
  bool _error = false;
  WeeklyReport? _week;
  bool _weekLoaded = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _loadWeek() async {
    try {
      final w = await (widget.weeklyLoader ?? WeeklyReport.load)();
      if (mounted) setState(() => _week = w);
    } catch (e) {
      debugPrint('⚠️ weekly: $e');
    } finally {
      if (mounted) setState(() => _weekLoaded = true);
    }
  }

  Future<void> _load() async {
    setState(() => _error = false);
    _loadWeek();
    try {
      final dbg = widget.loader;
      final (String name, List<AttSubmission> subs) = dbg != null
          ? await dbg()
          : await (
              AttendanceService.me().then((u) {
                _phone = u?.phone ?? '';
                return u?.name ?? '';
              }).catchError((Object _) => ''),
              AttendanceService.submissions(DateTime.now()),
            ).wait;
      if (!mounted) return;
      setState(() {
        _name = name;
        _subs = subs;
      });
    } catch (e) {
      debugPrint('⚠️ summary: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  static const _alertIcons = {
    'expiring': Icons.event_busy_rounded,
    'accounts': Icons.person_add_alt_1_rounded,
    'devices': Icons.phonelink_setup_rounded,
    'requests': Icons.inbox_rounded,
    'leaves': Icons.event_busy_rounded,
    'overtime': Icons.more_time_rounded,
    'faces': Icons.face_retouching_natural_rounded,
    'complaints': Icons.campaign_rounded,
    'repairs': Icons.build_rounded,
    'swaps': Icons.swap_horiz_rounded,
    'lots': Icons.inventory_2_rounded,
    'mocked': Icons.gps_off_rounded,
    'missed_checks': Icons.notifications_off_rounded,
    'gps_off': Icons.location_disabled_rounded,
    'together': Icons.phonelink_rounded,
    'silent': Icons.signal_cellular_off_rounded,
    'outside': Icons.wrong_location_rounded,
  };

  String _shiftName(String k) => widget.shifts.where((s) => s.key == k).firstOrNull?.name ?? k;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final now = DateTime.now();
    final greet = kuGreeting(now);
    // کۆمپیوتەر: هەژمار لە لیستی لای ڕاستە
    final desktop = MediaQuery.sizeOf(context).width >= 1000;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          // ── سەرەوە: سڵاو و ڕێکەوت ──
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name.isEmpty ? greet : '$greet، $_name',
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  kuLongDate(now),
                  style: TextStyle(
                    fontFamily: AppTheme.display,
                    color: Colors.white,
                    fontSize: AppText.h2,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                _today(),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ── 👤 داواکاریی ئەکاونت: کارتی جیا و دیار ──
          if ((widget.alerts?.counts['accounts'] ?? 0) + (widget.alerts?.counts['devices'] ?? 0) > 0) ...[
            _accountsCard(widget.alerts!.counts['accounts'] ?? 0, widget.alerts!.counts['devices'] ?? 0),
            const SizedBox(height: 18),
          ],

          // ── 🚀 ئامادەبوونی خستنەکار ──
          if (widget.loader == null) ReadinessCard(onOpen: widget.onOpen),

          // ── پێویستی بە کارە ──
          _heading('پێویستی بە کارە'),
          _todo(),
          const SizedBox(height: 18),

          // ── کورتەڕێ ──
          if (_week != null || !_weekLoaded) ...[
            _heading('هەفتەی ڕابردوو'),
            _weekly(),
            const SizedBox(height: 18),
          ],
          _heading('کورتەڕێ'),
          LayoutBuilder(builder: (ctx, bc) {
            final cols = bc.maxWidth >= 900 ? 3 : 2;
            final w = (bc.maxWidth - (cols - 1) * 10) / cols;
            return Wrap(spacing: 10, runSpacing: 10, children: [
              for (final c in <Widget>[
              _shortcut(
                Icons.insights_rounded,
                'داشبۆردی ئامار',
                AppColors.brand,
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsDashboardScreen())),
              ),
              if (widget.onMap != null) _shortcut(Icons.map_rounded, 'شوێنی کرێکاران', AppColors.brand, widget.onMap!),
              _shortcut(Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی', AppColors.brand, widget.onFaces),
              _shortcut(
                Icons.history_rounded,
                'تۆماری گۆڕانکاری',
                AppColors.brand,
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuditScreen())),
              ),
              _shortcut(
                Icons.warehouse_rounded,
                'مەخزەن',
                AppColors.brand,
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreScreen(admin: true))),
              ),
              _shortcut(
                Icons.car_repair_rounded,
                'وەرشە',
                AppColors.brand,
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkshopScreen(admin: true))),
              ),
              ])
                SizedBox(width: w, height: 68, child: c),
            ]);
          }),
          if (!desktop) ...[
          const SizedBox(height: 18),

          // ── هەژمار ──
          _heading('هەژمار'),
          Container(
            decoration: _card,
            clipBehavior: Clip.antiAlias,
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                children: [
                  ListTile(
                    key: const Key('my-profile'),
                    onTap: () => _openProfile(),
                    leading: CircleAvatar(
                      backgroundColor: AppColors.mint,
                      child: Icon(Icons.admin_panel_settings_rounded, color: AppColors.brand),
                    ),
                    title: Text(_name.isEmpty ? 'ئەدمین' : _name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('پرۆفایلەکەم${appBuild > 0 ? ' • وەشانی $appBuild' : ''}'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    key: const Key('my-settings'),
                    onTap: () => openSettings(context, SettingsRole.admin, help: const [HelpRole.admin]),
                    leading: Icon(Icons.settings_rounded, color: AppColors.brand),
                    title: const Text('ڕێکخستنەکان', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('فۆنت، قەبارەی نووسین، نەخشە، ئاگادارکردنەوە'),
                    trailing: const Icon(Icons.chevron_right_rounded),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    key: const Key('my-password'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const ChangePasswordScreen()),
                    ),
                    leading: Icon(Icons.lock_reset_rounded, color: AppColors.brand),
                    title: const Text('گۆڕینی پاسۆرد', style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    onTap: widget.onSignOut,
                    leading: Icon(Icons.logout_rounded, color: AppColors.absent),
                    title: Text(
                      'چوونەدەرەوە',
                      style: TextStyle(color: AppColors.absent, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
          ],
        ],
      ),
    );
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => AdminProfileScreen(name: _name, phone: _phone, appBuild: appBuild, onSignOut: widget.onSignOut),
      ),
    );
    if (mounted) _load();
  }

  static BoxDecoration get _card => BoxDecoration(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(AppRadius.xl),
    boxShadow: AppColors.softShadow,
  );

  Widget _heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
  );

  /// ئامادەبوونی ئەمڕۆ: لیستە نێردراوەکان، ئامادە و ئامادەنەبوو
  Widget _today() {
    final subs = _subs;
    if (_error) {
      return TextButton.icon(
        onPressed: _load,
        style: TextButton.styleFrom(foregroundColor: Colors.white),
        icon: const Icon(Icons.refresh_rounded),
        label: const Text('ئامادەبوونی ئەمڕۆ بار نەکرا، دووبارە هەوڵ بدە'),
      );
    }
    if (subs == null) {
      return const SizedBox(
        height: 70,
        child: Center(child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)),
      );
    }
    final missing = widget.alerts?.notSubmitted.length;
    final total = subs.fold<int>(0, (a, s) => a + s.totalCount);
    final absent = subs.fold<int>(0, (a, s) => a + s.absentCount);
    Widget stat(String value, String label) => Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Column(
          children: [
            FittedBox(
              child: Text(
                value,
                style: TextStyle(
                  fontFamily: AppTheme.display,
                  color: Colors.white,
                  fontSize: AppText.h2,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm),
            ),
          ],
        ),
      ),
    );
    final byShift = <String, (int, int)>{};
    for (final s in subs) {
      final o = byShift[s.shift] ?? (0, 0);
      byShift[s.shift] = (o.$1 + s.totalCount - s.absentCount, o.$2 + s.totalCount);
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            stat('${total - absent}', 'ئامادە'),
            const SizedBox(width: 8),
            stat('$absent', 'ئامادەنەبوو'),
            const SizedBox(width: 8),
            stat('${subs.length}${missing == null ? '' : ' / ${subs.length + missing}'}', 'لیستی نێردراو'),
          ],
        ),
        if (byShift.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 14,
            runSpacing: 4,
            children: [
              for (final e in byShift.entries)
                Text(
                  '${_shiftName(e.key)}: ${e.value.$1} لە ${e.value.$2}',
                  style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'هێشتا هیچ چاودێرێک ئامادەبوونی ئەمڕۆی نەناردووە',
              style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm),
            ),
          ),
      ],
    );
  }

  /// لیستی ئەو شتانەی پێویستیان بە کارە؛ دەستلێدان بەشەکە دەکاتەوە
  Widget _accountsCard(int n, int devices) => Material(
        key: const ValueKey('accounts-card'),
        color: AppColors.soft(Color(0xFFFFF4EA)),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: () => widget.onOpen('accounts'),
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: attOrange.withValues(alpha: 0.45), width: 1.4),
            ),
            child: Row(children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: attOrange, borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white, size: 26),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                      [
                        if (n > 0) n == 1 ? 'داواکارییەکی ئەکاونتی نوێ' : '$n داواکاریی ئەکاونتی نوێ',
                        if (devices > 0) devices == 1 ? 'داوای مۆبایلی نوێ' : '$devices داوای مۆبایلی نوێ',
                      ].join(' • '),
                      style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, color: AppColors.fg(Color(0xFF8A3A0C)))),
                  const SizedBox(height: 2),
                  Text(n > 0 ? 'کرێکار ئەکاونتی دروست کردووە و چاوەڕێی پەسەندکردنی تۆیە' : 'کرێکار مۆبایلەکەی گۆڕیوە و چاوەڕێی ڕێگەپێدانی تۆیە',
                      style: TextStyle(fontSize: AppText.sm, color: AppColors.fg(Color(0xFF8A5A3C)))),
                ]),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(color: attOrange, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: const Text('بینین', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
      );

  Widget _todo() {
    final a = widget.alerts;
    final items = <(IconData, String, String, String)>[
      if (a != null) ...[
        for (final e in AdminAlerts.labels.entries)
          if ((a.counts[e.key] ?? 0) > 0 && e.key != 'accounts' && e.key != 'devices')
            (_alertIcons[e.key] ?? Icons.info_rounded, e.value, '${a.counts[e.key]}', e.key),
        for (final t in a.notSubmitted)
          (Icons.assignment_late_rounded, 'ئامادەبوونی نەنێردراوە: $t', '', 'not_submitted'),
      ],
    ];
    if (a == null) {
      return Container(
        decoration: _card,
        padding: const EdgeInsets.all(18),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (items.isEmpty) {
      return Container(
        decoration: _card,
        padding: const EdgeInsets.all(16),
        child: const Row(
          children: [
            Icon(Icons.check_circle_rounded, color: attGreen, size: 28),
            SizedBox(width: 12),
            Expanded(
              child: Text('هیچ شتێک چاوەڕوانت نییە', style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
            ),
          ],
        ),
      );
    }
    // هەموو لیستە نەنێردراوەکان یەک کارتن؛ دەستلێدان لیستی تیمەکان دەکاتەوە
    final tiles = <(IconData, String, String, VoidCallback, Key)>[
      if (a.notSubmitted.isNotEmpty)
        (
          Icons.assignment_late_rounded,
          'لیستی نەنێردراو',
          '${a.notSubmitted.length}',
          () => _notSubmittedSheet(a.notSubmitted),
          const Key('todo-not_submitted'),
        ),
      for (final (icon, label, count, key) in items)
        if (key != 'not_submitted') (icon, label, count, () => widget.onOpen(key), Key('todo-$key')),
    ];
    return LayoutBuilder(builder: (ctx, bc) {
      final cols = bc.maxWidth >= 900 ? 4 : bc.maxWidth >= 560 ? 3 : 2;
      final w = (bc.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, label, count, tap, key) in tiles)
          SizedBox(
            width: w,
            child: Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                side: BorderSide(color: attOrange.withValues(alpha: .25)),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                key: key,
                onTap: tap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 104),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: attOrange.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Icon(icon, color: attOrange, size: 21),
                        ),
                        const Spacer(),
                        Text(
                          count,
                          style: const TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: attOrange, height: 1),
                        ),
                      ]),
                      const SizedBox(height: 10),
                      Text(
                        label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, height: 1.35),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  /// لیستی ئەو تیم و شەفتانەی ئامادەبوونیان نەناردووە
  void _notSubmittedSheet(List<String> teams) {
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * .75),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
                child: Row(children: [
                  const Icon(Icons.assignment_late_rounded, color: attOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'ئامادەبوونی ئەمڕۆ نەنێردراوە (${teams.length})',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                    ),
                  ),
                ]),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(20, 0, 20, 10),
                child: Text('دەستی لێبدە بۆ کردنەوەی لیستی ئەو تیمە',
                    style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    for (final t in teams)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: AppColors.soft(Color(0xFFFDF5EF)),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(AppRadius.lg),
                            onTap: () {
                              Navigator.pop(ctx);
                              widget.onOpen('not_submitted');
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                              child: Row(children: [
                                const Icon(Icons.groups_rounded, color: attOrange, size: 20),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.md)),
                                ),
                                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
                              ]),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  /// 📊 کورتەی ٧ ڕۆژی ڕابردوو
  Widget _weekly() {
    final w = _week;
    if (w == null) {
      return Container(
        decoration: _card,
        padding: const EdgeInsets.all(18),
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    final rate = w.rate;
    Widget fact(IconData icon, String text, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: color.withValues(alpha: .09), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color)),
          ]),
        );
    void openWorker(int id) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) =>
            WorkerProfileScreen(workerId: id, mode: ProfileMode.admin, teams: widget.teams, shifts: widget.shifts)));
    Widget absentRow(int rank, (int, String, int) a, {VoidCallback? before}) => InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: () {
            before?.call();
            openWorker(a.$1);
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(color: attRed.withValues(alpha: .1), shape: BoxShape.circle),
                child: Text('$rank', style: const TextStyle(color: attRed, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(a.$2,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.md)),
              ),
              Text('${a.$3} ڕۆژ', style: const TextStyle(color: attRed, fontWeight: FontWeight.w900)),
            ]),
          ),
        );
    final facts = [
      if (w.deductionCount > 0)
        fact(Icons.remove_circle_outline_rounded,
            '${w.deductionCount} لێبڕین • ${AttendanceService.money(w.deductions)}', attRed),
      if (w.overtimeCount > 0) fact(Icons.add_circle_outline_rounded, '${w.overtimeCount} ئیزافی', attGreen),
      if (w.leaves > 0) fact(Icons.event_busy_rounded, '${w.leaves} مۆڵەت', attBlue),
      if (w.complaints > 0) fact(Icons.campaign_rounded, '${w.complaints} سکاڵا', attOrange),
    ];
    return Container(
      decoration: _card,
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('${w.from.day}/${w.from.month} – ${w.to.day}/${w.to.month}',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if (rate == null)
              const Text('لەم هەفتەیەدا هیچ ئامادەبوونێک تۆمار نەکراوە', style: TextStyle(fontWeight: FontWeight.w700))
            else ...[
              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Text('${(rate * 100).round()}٪',
                    style: TextStyle(
                        fontFamily: AppTheme.display, fontSize: 32, fontWeight: FontWeight.w800, color: AppColors.brand)),
                const SizedBox(width: 8),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text('ئامادەبوون • ${AttendanceService.money(w.present)} ئامادە، '
                        '${AttendanceService.money(w.absent)} ئامادەنەبوو',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ),
                ),
              ]),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: rate,
                  minHeight: 8,
                  backgroundColor: attRed.withValues(alpha: .15),
                  valueColor: AlwaysStoppedAnimation(AppColors.brand),
                ),
              ),
            ],
            if (facts.isNotEmpty) ...[
              const SizedBox(height: 12),
              Wrap(spacing: 6, runSpacing: 6, children: facts),
            ],
            if (w.topAbsent.isNotEmpty) ...[
              const SizedBox(height: 12),
              Row(children: [
                const Expanded(
                  child: Text('زۆرترین ئامادەنەبوون', style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                ),
                if (w.topAbsent.length > 3)
                  TextButton(
                    key: const ValueKey('week-absent-all'),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => showAppSheet<void>(
                      context: context,
                      showDragHandle: true,
                      isScrollControlled: true,
                      builder: (ctx) => SafeArea(
                        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(18, 0, 18, 16), children: [
                          const Text('زۆرترین ئامادەنەبوونی هەفتە',
                              style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                          const SizedBox(height: 6),
                          for (var i = 0; i < w.topAbsent.length; i++)
                            absentRow(i + 1, w.topAbsent[i], before: () => Navigator.of(ctx).pop()),
                        ]),
                      ),
                    ),
                    child: Text('هەمووی (${w.topAbsent.length})'),
                  ),
              ]),
              for (var i = 0; i < w.topAbsent.length && i < 3; i++) absentRow(i + 1, w.topAbsent[i]),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _shortcut(IconData icon, String label, Color color, VoidCallback onTap) => Material(
    color: AppColors.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
