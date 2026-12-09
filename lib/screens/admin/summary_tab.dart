// lib/screens/admin/summary_tab.dart
//
// ☀️ کورتەی ئەمڕۆ (ئەدمین، مۆبایل): ئامادەبوونی ئەمڕۆ، ئەو شتانەی پێویستیان بە کارە،
// کورتەڕێکان و هەژمار (چوونەدەرەوە). لە جیاتی پەنجەرەی «زیاتر»، کە هەمان لیستی بەشەکانی سەرەکی بوو.
import 'package:flutter/material.dart';

import '../../services/admin_tools.dart';
import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'audit_screen.dart';
import 'dashboard_screen.dart';

class SummaryTab extends StatefulWidget {
  const SummaryTab({
    super.key,
    required this.shifts,
    required this.alerts,
    required this.onOpen,
    required this.onFaces,
    required this.onSignOut,
    this.onMap,
    this.loader,
  });

  final List<AttShift> shifts;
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
  static const _days = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];
  static const _months = [
    'کانوونی ٢',
    'شوبات',
    'ئازار',
    'نیسان',
    'ئایار',
    'حوزەیران',
    'تەممووز',
    'ئاب',
    'ئەیلوول',
    'تشرینی ١',
    'تشرینی ٢',
    'کانوونی ١',
  ];

  String _name = '';
  List<AttSubmission>? _subs;
  bool _error = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final dbg = widget.loader;
      final (String name, List<AttSubmission> subs) = dbg != null
          ? await dbg()
          : await (
              AttendanceService.me().then((u) => u?.name ?? '').catchError((Object _) => ''),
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
    'requests': Icons.inbox_rounded,
    'leaves': Icons.event_busy_rounded,
    'overtime': Icons.more_time_rounded,
    'faces': Icons.face_retouching_natural_rounded,
    'complaints': Icons.campaign_rounded,
    'repairs': Icons.build_rounded,
    'mocked': Icons.gps_off_rounded,
    'missed_checks': Icons.notifications_off_rounded,
    'gps_off': Icons.location_disabled_rounded,
    'together': Icons.phonelink_rounded,
    'silent': Icons.signal_cellular_off_rounded,
  };

  String _shiftName(String k) => widget.shifts.where((s) => s.key == k).firstOrNull?.name ?? k;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final now = DateTime.now();
    final hour = now.hour;
    final greet = hour < 12 ? 'بەیانیت باش' : (hour < 17 ? 'ڕۆژت باش' : 'ئێوارەت باش');
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 28),
        children: [
          // ── سەرەوە: سڵاو و ڕێکەوت ──
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(24)),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _name.isEmpty ? greet : '$greet، $_name',
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 14, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 4),
                Text(
                  '${_days[now.weekday - 1]}، ${now.day}ی ${_months[now.month - 1]}',
                  style: const TextStyle(
                    fontFamily: AppTheme.display,
                    color: Colors.white,
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 14),
                _today(),
              ],
            ),
          ),
          const SizedBox(height: 18),

          // ── پێویستی بە کارە ──
          _heading('پێویستی بە کارە'),
          _todo(),
          const SizedBox(height: 18),

          // ── کورتەڕێ ──
          _heading('کورتەڕێ'),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 2.5,
            children: [
              _shortcut(
                Icons.insights_rounded,
                'داشبۆردی ئامار',
                const Color(0xFF7B3FB5),
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsDashboardScreen())),
              ),
              if (widget.onMap != null) _shortcut(Icons.map_rounded, 'شوێنی کرێکاران', attBlue, widget.onMap!),
              _shortcut(Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی', attOrange, widget.onFaces),
              _shortcut(
                Icons.history_rounded,
                'تۆماری گۆڕانکاری',
                AppColors.brand,
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuditScreen())),
              ),
            ],
          ),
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
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.mint,
                      child: Icon(Icons.admin_panel_settings_rounded, color: AppColors.brand),
                    ),
                    title: Text(_name.isEmpty ? 'ئەدمین' : _name, style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text('ئەدمین${appBuild > 0 ? ' • وەشانی $appBuild' : ''}'),
                  ),
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    onTap: widget.onSignOut,
                    leading: const Icon(Icons.logout_rounded, color: AppColors.absent),
                    title: const Text(
                      'چوونەدەرەوە',
                      style: TextStyle(color: AppColors.absent, fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static final _card = BoxDecoration(
    color: Colors.white,
    borderRadius: BorderRadius.circular(20),
    boxShadow: AppColors.softShadow,
  );

  Widget _heading(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
    child: Text(t, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16.5)),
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
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(16)),
        child: Column(
          children: [
            FittedBox(
              child: Text(
                value,
                style: const TextStyle(
                  fontFamily: AppTheme.display,
                  color: Colors.white,
                  fontSize: 24,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12),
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
                  style: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w700),
                ),
            ],
          ),
        ] else
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Text(
              'هێشتا هیچ چاودێرێک ئامادەبوونی ئەمڕۆی نەناردووە',
              style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 13),
            ),
          ),
      ],
    );
  }

  /// لیستی ئەو شتانەی پێویستیان بە کارە؛ دەستلێدان بەشەکە دەکاتەوە
  Widget _todo() {
    final a = widget.alerts;
    final items = <(IconData, String, String, String)>[
      if (a != null) ...[
        for (final e in AdminAlerts.labels.entries)
          if ((a.counts[e.key] ?? 0) > 0)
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
              child: Text('هیچ شتێک چاوەڕوانت نییە', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            ),
          ],
        ),
      );
    }
    return Container(
      decoration: _card,
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final (i, (icon, label, count, key)) in items.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 64),
              ListTile(
                onTap: () => widget.onOpen(key),
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: attOrange.withValues(alpha: .12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, color: attOrange, size: 22),
                ),
                title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (count.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                        decoration: BoxDecoration(color: attOrange, borderRadius: BorderRadius.circular(20)),
                        child: Text(
                          count,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900),
                        ),
                      ),
                    const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _shortcut(IconData icon, String label, Color color, VoidCallback onTap) => Material(
    color: Colors.white,
    borderRadius: BorderRadius.circular(18),
    child: InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
              child: Icon(icon, color: color, size: 21),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                maxLines: 2,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5, height: 1.3),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
