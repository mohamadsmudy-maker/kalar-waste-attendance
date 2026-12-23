// lib/screens/admin/stats_tab.dart
//
// 📊 ئاماری مانگ: ڕێژەی ئامادەنەبوونی هەر تیمێک (بەراورد بە مانگی پێشوو)، چاودێرەکان،
// پشکنینی لەناکاوی وەڵامنەدراو، GPSی ساختە، ئامادەنەبوونی ڕۆژانە و زۆرترین ئامادەنەبوون.
// تیمێک کە هەرگیز ئامادەنەبوونی نییە نیشانە دەکرێت — لەوانەیە چاودێرەکەی ڕاستگۆ نەبێت.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../worker_month_screen.dart';
import 'dashboard_screen.dart';
import '../../widgets/app_window.dart';
import 'staff_reports.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan;
import '../reports/people_report_screens.dart';
import '../../widgets/even_grid.dart';
import '../../services/admin_tools.dart' show AdminAlerts;
import 'admin_alerts_page.dart';

class StatsTab extends StatefulWidget {
  const StatsTab({super.key, required this.teams, required this.shifts, this.preview, this.menu = const [], this.alerts = const [], this.menuGrid = true, this.groups = const [], this.onOpen, this.notSubmitted, this.todayLoader, this.dashboard, this.adminAlerts, this.onAlert});

  /// 🔔 ئاگادارییەکان وەک یەک دوگمە ← پەیج (null = کارتی کۆنی دێڕەکان)
  final AdminAlerts? adminAlerts;
  final void Function(String key)? onAlert;

  /// false = کارتەکانی مینیو پیشان مەدە (کۆمپیوتەر: لیستی لای ڕاست هەیە)
  final bool menuGrid;

  /// ئاگادارییەکانی ئەمڕۆ (دێڕی کوردی)
  final List<String> alerts;

  /// کارتەکانی مینیو: (ئایکۆن، ناو، ژمارەی چاوەڕوان، ژمارەی بەش)
  final List<(IconData, String, int, int)> menu;

  /// گرووپی بەشەکان: (ناونیشان، ژمارەی بەشەکان بە ڕیز). بەتاڵ = هەمووی پێکەوە
  final List<(String, List<int>)> groups;

  /// بەشێک کە تاب نییە (ژمارەی نێگەتیڤ: مەخزەن، وەرشە…)
  final void Function(int index)? onOpen;

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە/وێنە
  final MonthStats? preview;

  /// ژمارەی ئەو چاودێرانەی هێشتا لیستی ئەمڕۆیان نەناردووە (null = نازانرێت)
  final int? notSubmitted;

  /// بۆ تاقیکردنەوە: لیستە نێردراوەکانی ئەمڕۆ
  final Future<List<AttSubmission>> Function()? todayLoader;

  /// 📊 داشبۆردی مانگ (مووچە، مەخزەن، گاز، وەرشە…) بۆ مانگی هەڵبژێردراو
  final Widget Function(DateTime month)? dashboard;

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> with AutomaticKeepAliveClientMixin {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  MonthStats? _s;
  bool _error = false;

  /// لیستە نێردراوەکانی ئەمڕۆ (بۆ کارتی سەرەوە)
  List<AttSubmission>? _today;
  bool _todayError = false;

  Future<void> _loadToday() async {
    if (widget.menu.isEmpty) return;
    final dbg = widget.todayLoader ?? (widget.preview != null ? () async => <AttSubmission>[] : null);
    try {
      final t = await (dbg ?? () => AttendanceService.submissions(DateTime.now()))();
      if (mounted) {
        setState(() {
          _today = t;
          _todayError = false;
        });
      }
    } catch (e) {
      debugPrint('⚠️ today: $e');
      if (mounted) setState(() => _todayError = true);
    }
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _s = widget.preview;
    if (_s == null) _load();
    _loadToday();
  }

  Future<void> _load() async {
    if (widget.preview != null) return;
    setState(() {
      _error = false;
      _s = null;
    });
    try {
      final s = await MonthStats.load(_month);
      if (mounted) setState(() => _s = s ?? const MonthStats(teams: [], topAbsent: [], days: [], pending: {}, closed: false));
    } catch (e) {
      debugPrint('⚠️ stats: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  void _shiftMonth(int d) {
    setState(() => _month = DateTime(_month.year, _month.month + d));
    _load();
  }

  String _teamName(String key) =>
      widget.teams.firstWhere((t) => t.key == key, orElse: () => AttTeam(key: key, name: key)).name;

  static String pct(double? r) => r == null ? '—' : '${(r * 100).toStringAsFixed(r < 0.1 ? 1 : 0)}٪';

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = _s;
    final ym = '${_month.month}/${_month.year}';
    return RefreshIndicator(
      onRefresh: () async {
        await (_load(), _loadToday()).wait;
      },
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 40),
        children: [
          if (widget.menu.isNotEmpty) ...[
            _HeroBanner(
              today: _today,
              error: _todayError,
              notSubmitted: widget.notSubmitted,
              onRetry: _loadToday,
            ),
            const SizedBox(height: 12),
            _todo(),
            const SizedBox(height: 12),
          ],
          if (widget.adminAlerts != null && widget.onAlert != null) ...[
            if (widget.adminAlerts!.total > 0) ...[
              AdminAlertsTile(alerts: widget.adminAlerts!, onOpen: widget.onAlert!),
              const SizedBox(height: 12),
            ],
          ] else if (widget.alerts.isNotEmpty) ...[
            _alertsCard(),
            const SizedBox(height: 12),
          ],
          if (widget.menu.isNotEmpty && widget.menuGrid) ...[
            _menuGrid(),
            const SizedBox(height: 10),
          ],
          Row(children: [
            IconButton(tooltip: 'پێشوو', onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
            Expanded(
              child: Center(
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text('مانگی $ym', style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                  if (s?.closed ?? false) ...[
                    const SizedBox(width: 6),
                    Icon(Icons.lock_rounded, size: 18, color: AppColors.muted),
                  ],
                ]),
              ),
            ),
            IconButton(tooltip: 'دواتر', onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          if (widget.dashboard != null) ...[
            widget.dashboard!(_month),
            const SizedBox(height: 14),
          ],
          if (_error)
            attErrorView('ئامار بار نەکرا. ئایا فایلی SQL ـی نوێ لە Supabase جێبەجێ کراوە؟', _load)
          else if (s == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else ...[
            _headline(s),
            const SizedBox(height: 10),
            if (s.noData > 0) ...[_noDataCard(s.noData), const SizedBox(height: 10)],
            if (widget.menu.isEmpty) ...[_pending(s), const SizedBox(height: 10)],
            // 🧭 ئاماری وردتر: هەر بەشێک پەڕەیەکی جیا (لیستی درێژ لێرە نییە)
            // مانگی بەتاڵ: کارتەکانی «—» هیچ ناڵێن، تەنها پەیامەکە بەسە
            if (s.present + s.absent > 0) _statTiles(s),
          ],
        ],
      ),
    );
  }

  /// ✅ پێویستی بە کارە: هەر بەشێک کە شتی چاوەڕوانی تێدایە، بە یەک دەستلێدان
  Widget _todo() {
    final items = [for (final m in widget.menu) if (m.$3 > 0) m];
    return Container(
      key: const ValueKey('home-todo'),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppColors.softShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(
              items.isEmpty ? 'پێویستی بە کارە' : 'پێویستی بە کارە (${items.fold(0, (a, m) => a + m.$3)})',
              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
            ),
          ),
          if (items.isEmpty)
            ListTile(
              leading: Icon(Icons.check_circle_rounded, color: AppColors.present),
              title: Text('هیچ شتێک چاوەڕوانت نییە', style: TextStyle(fontWeight: FontWeight.w700)),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
              child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final (icon, label, n, index) in items)
                  Material(
                    color: AppColors.wash,
                    borderRadius: BorderRadius.circular(AppRadius.xl),
                    child: InkWell(
                      key: ValueKey('todo-$label'),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      onTap: () => _openMenu(context, index),
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(minHeight: 44),
                        child: Padding(
                          padding: const EdgeInsetsDirectional.fromSTEB(12, 6, 8, 6),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Icon(icon, color: AppColors.deepText, size: 19),
                            const SizedBox(width: 7),
                            Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                              decoration: BoxDecoration(
                                  color: AppColors.fill(AppColors.hiVis), borderRadius: BorderRadius.circular(AppRadius.xl)),
                              child: Text('$n',
                                  style: const TextStyle(
                                      color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                            ),
                          ]),
                        ),
                      ),
                    ),
                  ),
              ]),
            ),
          const SizedBox(height: 6),
        ]),
      ),
    );
  }

  /// ئاگادارییەکان بە کورتی: دێڕە هاوشێوەکان (وەک «ئامادەنەبوون نەنێردراوە: …») دەبنە یەک دێڕ بە ژمارە
  List<(String, List<String>)> get _alertGroups {
    final out = <String, List<String>>{};
    for (final l in widget.alerts) {
      final i = l.indexOf(':');
      final key = i > 0 ? l.substring(0, i).trim() : l;
      final rest = i > 0 ? l.substring(i + 1).trim() : '';
      (out[key] ??= []).add(rest);
    }
    return [for (final e in out.entries) (e.key, e.value)];
  }

  Widget _alertsCard() {
    final groups = _alertGroups;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
      decoration: BoxDecoration(
        color: AppColors.soft(Color(0xFFFFF4EC)),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: Border.all(color: const Color(0xFFF7C9A6)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Icon(Icons.notifications_active_rounded, color: AppColors.hiVisText, size: 20),
          const SizedBox(width: 8),
          const Expanded(child: Text('ئاگادارییەکان', style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg))),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
            decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(AppRadius.xl)),
            child: Text('${widget.alerts.length}',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
          ),
        ]),
        const SizedBox(height: 4),
        for (final (title, items) in groups)
          InkWell(
            key: ValueKey('alert-group-$title'),
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: items.length == 1 && items.first.isEmpty ? null : () => _alertSheet(title, items),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 2),
              child: Row(children: [
                const CircleAvatar(radius: 3, backgroundColor: AppColors.hiVis),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    items.length == 1 && items.first.isNotEmpty ? '$title: ${items.first}' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700),
                  ),
                ),
                if (items.length > 1)
                  Text('${items.length}',
                      style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.hiVisText, fontSize: AppText.lg)),
                if (!(items.length == 1 && items.first.isEmpty))
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
              ]),
            ),
          ),
      ]),
    );
  }

  void _alertSheet(String title, List<String> items) => showAppPage<void>(
        context,
        (ctx) => AppWindow(
          title: title,
          subtitle: '${items.length} دانە',
          icon: Icons.notifications_active_rounded,
          accent: AppColors.hiVisText,
          children: [
            for (final t in items)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.hiVis.withValues(alpha: .07),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Row(children: [
                  Icon(Icons.groups_rounded, size: 20, color: AppColors.hiVisText),
                  const SizedBox(width: 10),
                  Expanded(child: Text(t, style: const TextStyle(fontWeight: FontWeight.w700))),
                ]),
              ),
          ],
        ),
      );

  /// دوگمەی داشبۆردی ئامار (چارتی مانگانە)
  /// کارتە ئاڕاستەکراوەکانی ئامار: هەر یەکێک پەڕەیەکی تەواو دەکاتەوە
  Widget _statTiles(MonthStats s) {
    final teams = s.teams.where((t) => t.present + t.absent > 0).toList()
      ..sort((a, b) => (b.rate ?? 0).compareTo(a.rate ?? 0));
    final flags = s.teams.fold<int>(0, (a, t) => a + t.missedChecks + t.mockDays);
    final peak = s.days.isEmpty ? null : s.days.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final top = s.topAbsent.isEmpty ? null : s.topAbsent.first;
    final ym = '${_month.month}/${_month.year}';
    final tiles = [
      _StatTile(
        key: const ValueKey('stat-teams'),
        icon: Icons.groups_rounded,
        color: AppColors.brand,
        title: 'تیمەکان',
        value: teams.isEmpty ? '—' : '${teams.length} تیم',
        sub: teams.isEmpty ? 'هێشتا هیچ نەنێردراوە' : 'زۆرترین: ${teams.first.name} ${pct(teams.first.rate)}',
        badge: flags,
        onTap: () => _openPage('تیمەکان و چاودێرەکانیان • $ym', (s) => [_teamsCard(s)]),
      ),
      _StatTile(
        key: const ValueKey('stat-days'),
        icon: Icons.bar_chart_rounded,
        color: AppColors.absent,
        title: 'ڕۆژەکانی مانگ',
        value: peak == null ? '—' : '${peak.$2}',
        sub: peak == null ? 'هیچ ڕۆژێک نییە' : 'زۆرترین ڕۆژ: ${peak.$1.day}/${peak.$1.month}',
        onTap: () => _openPage('ئامادەنەبوونی ڕۆژانە • $ym', (s) => [_daysCard(s)]),
      ),
      _StatTile(
        key: const ValueKey('stat-top'),
        icon: Icons.person_off_rounded,
        color: AppColors.hiVisText,
        title: 'زۆرترین ئامادەنەبوون',
        value: top == null ? '—' : '${s.topAbsent.length} کەس',
        sub: top == null ? 'هیچ کەس' : 'یەکەم: ${top.$2} (${top.$4})',
        onTap: () => _openPage('زۆرترین ئامادەنەبوون • $ym', (s) => [_topCard(s, all: true)]),
      ),
      _StatTile(
        key: const ValueKey('stat-report'),
        icon: Icons.how_to_reg_rounded,
        color: AppColors.present,
        title: 'ڕاپۆرتی ئامادەبوون',
        value: s.rate == null ? '—' : pct(1 - s.rate!),
        sub: 'هەفتە، مانگ، ساڵ • PDF و Excel',
        onTap: _openAttendance,
      ),
      _StatTile(
        key: const ValueKey('stat-dashboard'),
        icon: Icons.insights_rounded,
        color: const Color(0xFF2F6FB0),
        title: 'داشبۆردی ئامار',
        value: 'چارت',
        sub: 'کرێکار، شۆفێر، ئامادەبوون و مووچە',
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsDashboardScreen())),
      ),
    ];
    return EvenGrid(cols: (w) => w >= 900 ? 5 : 2, children: tiles);
  }

  /// پەڕەیەکی تەواو بۆ بەشێکی ئامار (بە هەمان زانیاریی مانگ)
  void _openPage(String title, List<Widget> Function(MonthStats s) body) {
    final s = _s;
    if (s == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg))),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 40), children: body(s)),
            ),
          ),
        ),
      ),
    ));
  }

  /// ڕوونکردنەوەی کورتی هەر بەشێک (بۆ کارتەکانی مینیو)
  static const _about = {
    'داواکاری': 'کرێکار، مۆڵەت، سکاڵا، ئەکاونت و زیاتر',
    'مۆڵەت': 'داواکانی مۆڵەت',
    'کارمەندان': 'لیست، ئەکاونت، پرۆفایل و QR',
    'ڕۆژانە': 'ئامادەنەبوونی ئەمڕۆ',
    'ڕاپۆرت': 'مووچەی مانگ، چارت، Excel و PDF',
    'سکاڵاکان': 'شوێنی پاکنەکراوە',
    'ئۆتۆمبێلەکان': 'گەشت و سووتەمەنی',
    'ئەکاونتەکان': 'ئەکاونتی ئەپ، پاسۆرد، کارت و باج',
    'مەخزەن': 'گاز، جل و کەرەستە',
    'وەرشە': 'چاککردنەوەی ئۆتۆمبێل',
    'ڕێکخستن': 'کاتی کار، تیم، پشوو و سویچەکان',
    'ڕاپۆرتەکان': 'چارت، لیست، PDF و Excel',
    'کۆنترۆڵ': 'سویچ و پشتگیری',
  };

  /// کارتەکانی مینیو: هەموو بەشەکان بە یەک دەستلێدان (شێوازی ڕێبەری کەلار)
  void _openMenu(BuildContext context, int index) {
    if (index < 0) {
      widget.onOpen?.call(index);
    } else {
      DefaultTabController.maybeOf(context)?.index = index;
    }
  }

  /// گرووپەکان: هەر گرووپێک ناونیشانێکی هەیە تا بەشەکان تێکەڵ نەبن
  List<(String?, List<(IconData, String, int, int)>)> get _grouped {
    if (widget.groups.isEmpty) return [(null, widget.menu)];
    final byIndex = {for (final m in widget.menu) m.$4: m};
    final used = <int>{};
    final out = <(String?, List<(IconData, String, int, int)>)>[];
    for (final (title, ids) in widget.groups) {
      final items = [for (final i in ids) if (byIndex[i] != null) byIndex[i]!];
      used.addAll(ids);
      if (items.isNotEmpty) out.add((title, items));
    }
    final rest = [for (final m in widget.menu) if (!used.contains(m.$4)) m];
    if (rest.isNotEmpty) out.add(('هی تر', rest));
    return out;
  }

  Widget _groupTitle(String? t) => t == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
          child: Text(t,
              style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w900, color: AppColors.muted)),
        );

  /// گرووپە بچووکەکان لە یەک ڕیز: هەر ڕیزێک تا [cols] بەش (گرووپی گەورە بە چەند ڕیز دابەش دەکرێت)
  static List<List<(String?, List<(IconData, String, int, int)>)>> _packRows(
      List<(String?, List<(IconData, String, int, int)>)> groups, int cols) {
    final rows = <List<(String?, List<(IconData, String, int, int)>)>>[];
    var used = cols;
    for (final (title, items) in groups) {
      for (var i = 0; i < items.length; i += cols) {
        final part = items.sublist(i, (i + cols).clamp(0, items.length));
        if (used + part.length > cols) {
          rows.add([]);
          used = 0;
        }
        rows.last.add((i == 0 ? title : null, part));
        used += part.length;
      }
    }
    return rows;
  }

  /// کارتەکانی مینیو: هەموو بەشەکان بە یەک دەستلێدان، بە گرووپ
  Widget _menuGrid() => LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 1100 ? 5 : c.maxWidth >= 900 ? 4 : c.maxWidth >= 600 ? 3 : 2;
        final wide = c.maxWidth >= 600;
        final groups = _grouped;
        // مۆبایل: هەر گرووپێک کارتێکی سپی بە ئایکۆنی ٤ ستوونی
        if (!wide) {
          // هەموو بەشەکان لە یەک کارت؛ گرووپەکان بە ناونیشانێکی بچووک جیا دەکرێنەوە
          return Container(
            key: const ValueKey('home-grid'),
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              boxShadow: AppColors.softShadow,
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (ri, row) in _packRows(groups, 4).indexed) ...[
                if (ri > 0) Divider(height: 14, indent: 8, endIndent: 8, color: AppColors.line),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (gi, (title, items)) in row.indexed) ...[
                    if (gi > 0)
                      Container(width: 1, height: 96, margin: const EdgeInsets.only(top: 6), color: AppColors.line),
                    Expanded(
                      flex: items.length,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _groupTitle(title),
                        Row(children: [
                          for (final (icon, label, _, index) in items)
                            Expanded(
                              child: SizedBox(
                                // دوو دێڕی ناو لە نووسینی گەورەشدا جێی دەبێتەوە
                                height: 58 + MediaQuery.textScalerOf(context).scale(30),
                                child: _MenuIcon(
                                  icon: icon,
                                  label: label,
                                  // ژمارەکان لە «پێویستی بە کارە» دیارن؛ لێرە دووبارە ناکرێنەوە
                                  badge: 0,
                                  onTap: () => _openMenu(context, index),
                                ),
                              ),
                            ),
                        ]),
                      ]),
                    ),
                  ],
                  if (4 - row.fold(0, (a, g) => a + g.$2.length) > 0)
                    Spacer(flex: 4 - row.fold(0, (a, g) => a + g.$2.length)),
                ]),
              ],
            ]),
          );
        }
        var n = 0;
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          for (final (title, items) in groups) ...[
            _groupTitle(title),
            GridView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols, mainAxisSpacing: 12, crossAxisSpacing: 12, mainAxisExtent: 150),
              children: [
                for (final (icon, label, badge, index) in items)
                  _MenuCard(
                    icon: icon,
                    label: label,
                    about: _about[label] ?? '',
                    tint: _MenuCard.tints[n++ % _MenuCard.tints.length],
                    badge: badge,
                    onTap: () => _openMenu(context, index),
                  ),
              ],
            ),
            const SizedBox(height: 14),
          ],
        ]);
      });

  /// ژمارەی سەرەکی: ڕێژەی ئامادەنەبوونی هەموو تیمەکان
  Widget _headline(MonthStats s) {
    if (s.present + s.absent == 0) {
      return Card(
        child: ListTile(
          leading: Icon(Icons.hourglass_empty_rounded, color: AppColors.muted),
          title: const Text('هێشتا هیچ ئامادەنەبوونێک بۆ ئەم مانگە نەنێردراوە', style: TextStyle(fontWeight: FontWeight.w700)),
          subtitle: const Text('کاتێک چاودێران ئامادەنەبوون دەنێرن، ڕێژە و ئامارەکان لێرە دەردەکەون.'),
        ),
      );
    }
    final r = s.rate, p = s.prevRate;
    final diff = r == null || p == null ? null : r - p;
    final better = diff != null && diff < 0;
    final same = diff != null && diff.abs() < 0.0005;
    final c = same ? AppColors.muted : (better ? AppColors.present : AppColors.absent);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ئامادەنەبوونی ئەم مانگە',
                  maxLines: 1, style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
              Text('${s.absent} لە ${s.present + s.absent} شەفت',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
              if (diff != null) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: c.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(same ? Icons.trending_flat_rounded : better ? Icons.trending_down_rounded : Icons.trending_up_rounded,
                        size: 16, color: AppColors.fg(c)),
                    const SizedBox(width: 4),
                    Text(same ? 'وەک مانگی پێشوو' : 'مانگی پێشوو ${pct(p)}',
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.fg(c))),
                  ]),
                ),
              ],
            ]),
          ),
          const SizedBox(width: 12),
          Text(pct(r),
              textDirection: TextDirection.ltr,
              style: TextStyle(
                  fontFamily: AppTheme.display, fontSize: 40, fontWeight: FontWeight.w800, height: 1.1)),
        ]),
      ),
    );
  }

  void _openAttendance() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AttendanceReportScreen(
          initial: ReportRange.of(ReportSpan.month, _month),
          onSupervisors: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => SupervisorReportScreen(initialMonth: _month))),
        ),
      ));

  /// شەفتەکان کە هیچ داتایەکیان نییە: لە ڕێژەکەدا نین
  Widget _noDataCard(int n) => Card(
        child: ListTile(
          key: const ValueKey('stat-nodata'),
          leading: const Icon(Icons.help_outline_rounded, color: AppColors.hiVis),
          title: Text('$n شەفت بێ داتایە', style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: const Text('لیست نەنێردراوە و کەس ئەپی بەکارنەهێناوە. لە ڕێژەکەدا هەژمار نەکراون.'),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: _openAttendance,
        ),
      );

  Widget _pending(MonthStats s) {
    final items = [
      (Icons.inbox_rounded, 'داواکاری', s.pending['requests'] ?? 0),
      (Icons.event_busy_rounded, 'مۆڵەت', s.pending['leaves'] ?? 0),
      (Icons.more_time_rounded, 'ئیزافیی چاوەڕوان', s.pending['overtime'] ?? 0),
      (Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی', s.pending['faces'] ?? 0),
    ].where((e) => e.$3 > 0).toList();
    if (items.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 8, runSpacing: 6, children: [
      for (final (icon, label, n) in items)
        Chip(
          avatar: Icon(icon, size: 18, color: AppColors.hiVisText),
          label: Text('$label: $n چاوەڕوانی بڕیارن', style: const TextStyle(fontWeight: FontWeight.w700)),
        ),
    ]);
  }

  /// هەر تیمێک: ڕێژەی ئامادەنەبوون (هێڵی ئاسۆیی)، چاودێر، ئاگادارییەکان
  Widget _teamsCard(MonthStats s) {
    final teams = s.teams.where((t) => t.present + t.absent > 0).toList();
    // پێوەر: لانیکەم ١٠٪، بۆ ئەوەی ڕێژەیەکی بچووک وەک پڕ دەرنەکەوێت
    final maxRate = teams.fold<double>(0.10, (a, t) => (t.rate ?? 0) * 1.25 > a ? t.rate! * 1.25 : a);
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('تیمەکان و چاودێرەکانیان', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 2),
          Text('ڕێژەی ئامادەنەبوون، بەراورد بە مانگی پێشوو',
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          const SizedBox(height: 8),
          if (teams.isEmpty) attEmptyView(Icons.bar_chart_rounded, 'هیچ ئامادەنەبوونێک بۆ ئەم مانگە نەنێردراوە'),
          for (final t in teams) _teamRow(t, maxRate),
        ]),
      ),
    );
  }

  Widget _teamRow(TeamStat t, double maxRate) {
    final r = t.rate ?? 0;
    final suspicious = t.absent == 0 && t.present >= 60;
    final flags = [
      if (suspicious) (Icons.help_outline_rounded, 'هیچ ئامادەنەبوونێک نییە — پشکنینی بکە'),
      if (t.missedChecks > 0) (Icons.no_photography_rounded, '${t.missedChecks} پشکنینی لەناکاو وەڵام نەدراوەتەوە'),
      if (t.mockDays > 0) (Icons.gps_off_rounded, '${t.mockDays} جار GPSی ساختە'),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text.rich(TextSpan(children: [
              TextSpan(text: t.name, style: const TextStyle(fontWeight: FontWeight.w800)),
              if (t.supervisors.isNotEmpty)
                TextSpan(text: '  •  ${t.supervisors}', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            ])),
          ),
          Text(pct(t.rate), style: const TextStyle(fontWeight: FontWeight.w900)),
          const SizedBox(width: 6),
          SizedBox(
            width: 92,
            child: Text('پێشوو ${pct(t.prevRate)}',
                textAlign: TextAlign.end, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ),
        ]),
        const SizedBox(height: 6),
        Tooltip(
          message: '${t.absent} ئامادەنەبوون • ${t.present} ئامادە • ${t.workers} کەس',
          child: LayoutBuilder(
            builder: (context, c) => Stack(children: [
              Container(
                height: 8,
                decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(4)),
              ),
              Container(
                height: 8,
                width: r <= 0 ? 0 : (c.maxWidth * (r / maxRate)).clamp(4.0, c.maxWidth),
                decoration: BoxDecoration(color: AppColors.absent, borderRadius: BorderRadius.circular(4)),
              ),
            ]),
          ),
        ),
        for (final (icon, text) in flags)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(children: [
              Icon(icon, size: 16, color: AppColors.hiVisText),
              const SizedBox(width: 6),
              Expanded(child: Text(text, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w600))),
            ]),
          ),
      ]),
    );
  }

  /// ئامادەنەبوونی هەر ڕۆژێک (ستوونی تەنک)
  Widget _daysCard(MonthStats s) {
    if (s.days.isEmpty) return const SizedBox.shrink();
    final maxA = s.days.fold<int>(1, (a, d) => d.$2 > a ? d.$2 : a);
    final peak = s.days.reduce((a, b) => b.$2 > a.$2 ? b : a);
    // هەموو ڕۆژەکانی مانگ، بۆ ئەوەی ستوونەکان تەنک بن و ڕۆژی بەتاڵیش دەربکەوێت
    final byDay = {for (final d in s.days) d.$1.day: d};
    final last = DateUtils.getDaysInMonth(_month.year, _month.month);
    final allDays = [
      for (var d = 1; d <= last; d++)
        byDay[d] ?? (DateTime(_month.year, _month.month, d), 0, 0),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('ئامادەنەبوونی ڕۆژانە', style: Theme.of(context).textTheme.titleMedium),
          Text('زۆرترین: ${peak.$1.day}/${peak.$1.month} — ${peak.$2} ئامادەنەبوون',
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          const SizedBox(height: 12),
          SizedBox(
            height: 96,
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final (day, absent, total) in allDays)
                Expanded(
                  child: Tooltip(
                    message: '${day.day}/${day.month}: $absent ئامادەنەبوون لە $total',
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 1),
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        Container(
                          height: absent == 0 ? 2 : 4 + 70 * absent / maxA,
                          decoration: BoxDecoration(
                            color: absent == 0 ? AppColors.line : AppColors.absent,
                            borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(day.day % 5 == 0 || day.day == 1 ? '${day.day}' : '',
                            style: TextStyle(fontSize: AppText.tiny, color: AppColors.muted)),
                      ]),
                    ),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }

  void _openWorker(int id, String name, String team) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WorkerMonthScreen(
          workerId: id,
          name: name,
          teamName: _teamName(team),
          shifts: widget.shifts,
          initialMonth: _month,
        ),
      ));

  Widget _topRow(int rank, (int, String, String, int) w, {VoidCallback? after}) {
    final (id, name, team, absent) = w;
    return InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: () {
        after?.call();
        _openWorker(id, name, team);
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        child: Row(children: [
          Container(
            width: 28,
            height: 28,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppColors.absent.withValues(alpha: rank == 1 ? .18 : .09),
              shape: BoxShape.circle,
            ),
            child: Text('$rank',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.absent, fontSize: AppText.sm)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(_teamName(team),
                  maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
          Text('$absent', style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.absent, fontSize: AppText.xl)),
          const SizedBox(width: 4),
          Text('شەفت', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        ]),
      ),
    );
  }

  Widget _topCard(MonthStats s, {bool all = false}) {
    if (s.topAbsent.isEmpty) return attEmptyView(Icons.verified_rounded, 'هیچ ئامادەنەبوونێک نییە');
    if (all) {
      return Card(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
          child: Column(children: [
            for (var i = 0; i < s.topAbsent.length; i++) _topRow(i + 1, s.topAbsent[i]),
          ]),
        ),
      );
    }
    final list = s.topAbsent;
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text('زۆرترین ئامادەنەبوون', style: Theme.of(context).textTheme.titleMedium)),
            if (list.length > 3)
              TextButton(
                key: const ValueKey('top-absent-all'),
                onPressed: () => showAppPage<void>(
                  context,
                  (ctx) => AppWindow(
                    title: 'زۆرترین ئامادەنەبوون',
                    subtitle: '${list.length} کەس لەم مانگەدا',
                    icon: Icons.person_off_rounded,
                    accent: AppColors.absent,
                    children: [
                      for (var i = 0; i < list.length; i++)
                        _topRow(i + 1, list[i], after: () => Navigator.of(ctx).pop()),
                    ],
                  ),
                ),
                child: Text('هەمووی (${list.length})'),
              ),
          ]),
          for (var i = 0; i < list.length && i < 3; i++) _topRow(i + 1, list[i]),
        ]),
      ),
    );
  }
}

/// خانەی بچووکی مینیو بۆ مۆبایل
class _MenuIcon extends StatelessWidget {
  const _MenuIcon({required this.icon, required this.label, required this.onTap, this.badge = 0});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
          Badge(
            isLabelVisible: badge > 0,
            label: Text('$badge'),
            backgroundColor: AppColors.hiVis,
            child: Container(
              width: 50,
              height: 50,
              decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Icon(icon, color: AppColors.deepText, size: 25),
            ),
          ),
          const SizedBox(height: 6),
          Text(label,
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppText.sm, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.ink)),
        ]),
      );
}

class _MenuCard extends StatefulWidget {
  const _MenuCard({
    required this.icon,
    required this.label,
    required this.onTap,
    required this.tint,
    this.about = '',
    this.badge = 0,
  });

  /// ڕەنگەکان هەموو سەوزن (ئاڵای سەوز)، بە جیاوازییەکی کەم بۆ جیاکردنەوە
  static List<Color> get tints => [
    AppColors.brand,
    Color(0xFF00897B),
    Color(0xFF2E7D32),
    Color(0xFF0B6E5A),
    Color(0xFF558B2F),
    Color(0xFF00796B),
  ];

  final IconData icon;
  final String label;
  final String about;
  final Color tint;
  final int badge;
  final VoidCallback onTap;

  @override
  State<_MenuCard> createState() => _MenuCardState();
}

class _MenuCardState extends State<_MenuCard> {
  /// 🖱 کۆمپیوتەر: کاتێک ماوس دەچێتە سەری، کارتەکە بەرز دەبێتەوە و ئایکۆنەکە ڕەنگی تەواو وەردەگرێت
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final tint = widget.tint;
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        transform: Matrix4.translationValues(0, _hover ? -3 : 0, 0),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: _hover ? tint.withValues(alpha: 0.45) : const Color(0x00FFFFFF), width: 1.5),
          boxShadow: _hover
              ? [BoxShadow(color: tint.withValues(alpha: 0.22), blurRadius: 26, offset: const Offset(0, 12))]
              : AppColors.softShadow,
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            onTap: widget.onTap,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: _hover ? tint : tint.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Icon(widget.icon, color: _hover ? Colors.white : tint, size: 26),
                  ),
                  const Spacer(),
                  if (widget.badge > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(AppRadius.xl)),
                      child: Text('${widget.badge}',
                          style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                    )
                  else
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 180),
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                          color: _hover ? tint.withValues(alpha: 0.12) : AppColors.wash, shape: BoxShape.circle),
                      child: Icon(Icons.arrow_forward_rounded, size: 17, color: AppColors.fg(_hover ? tint : AppColors.muted)),
                    ),
                ]),
                const Spacer(),
                Text(widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, color: AppColors.ink)),
                if (widget.about.isNotEmpty)
                  Text(widget.about,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// 🌿 بانەری سەرەوە: سڵاو، ڕێکەوتی ئەمڕۆ و ئامادەبوونی ئەمڕۆ (ئامادە، ئامادەنەبوو، لیستی نێردراو)
class _HeroBanner extends StatelessWidget {
  const _HeroBanner({required this.today, required this.error, required this.notSubmitted, required this.onRetry});

  final List<AttSubmission>? today;
  final bool error;
  final int? notSubmitted;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final subs = today;
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 760;
      // دەقی گەورە: دێڕی ڕوونکردنەوە لادەبرێت و ناونیشان بچووکتر، تا «پێویستی بە کارە» لە شاشەی یەکەمدا بمێنێت
      final big = MediaQuery.textScalerOf(context).scale(1) > 1.25;
      final total = subs?.fold<int>(0, (a, s) => a + s.totalCount) ?? 0;
      final absent = subs?.fold<int>(0, (a, s) => a + s.absentCount) ?? 0;
      final sent = subs?.length ?? 0;
      final missing = notSubmitted;
      final String headline;
      if (subs == null) {
        headline = error ? 'ئامادەبوونی ئەمڕۆ بار نەکرا' : 'ئامادەبوونی ئەمڕۆ بار دەکرێت';
      } else if (sent == 0) {
        headline = 'هێشتا هیچ لیستێک نەنێردراوە';
      } else {
        headline = '${total - absent} لە $total ئامادەن';
      }
      final String? note = subs == null || sent == 0
          ? (subs == null ? null : 'کاتێک چاودێران لیست دەنێرن، ژمارەکان لێرە دەردەکەون')
          : (missing != null && missing > 0
              ? '$missing چاودێر هێشتا لیستیان نەناردووە'
              : 'هەموو چاودێران لیستیان ناردووە');
      final kpis = [
        _Kpi('ئامادەی ئەمڕۆ', subs == null || sent == 0 ? '—' : '${total - absent}', Icons.how_to_reg_rounded,
            short: 'ئامادە'),
        _Kpi('ئامادەنەبووی ئەمڕۆ', subs == null || sent == 0 ? '—' : '$absent', Icons.person_off_rounded,
            short: 'ئامادەنەبوو'),
        _Kpi('لیستی نێردراو', subs == null ? '—' : (missing == null ? '$sent' : '$sent / ${sent + missing}'),
            Icons.fact_check_rounded,
            short: 'لیستی نێردراو'),
      ];
      return ClipRRect(
        key: const ValueKey('home-hero'),
        borderRadius: BorderRadius.circular(26),
        child: Container(
          padding: EdgeInsets.all(wide ? 26 : 18),
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: AlignmentDirectional.topStart,
              end: AlignmentDirectional.bottomEnd,
              colors: [Color(0xFF06221A), AppColors.brandDeep, Color(0xFF1A6046)],
            ),
          ),
          child: Stack(clipBehavior: Clip.none, children: [
            // لۆگۆی گەورە و کاڵ وەک نیشانەی ئاوی
            PositionedDirectional(
              end: wide ? 10 : -30,
              top: wide ? -95 : -70,
              child: Opacity(opacity: 0.12, child: AppEmblem(white: true, size: wide ? 230 : 160)),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${kuGreeting(now)} • ${kuLongDate(now, year: true)}',
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
              const SizedBox(height: 6),
              Text(headline,
                  style: TextStyle(
                      fontFamily: AppTheme.display,
                      color: Colors.white,
                      fontSize: wide ? 30 : (big ? 19 : 23),
                      fontWeight: FontWeight.w800,
                      height: 1.25)),
              if (note != null && !(big && !wide)) ...[
                const SizedBox(height: 4),
                Text(note, style: const TextStyle(color: AppColors.goldSoft, fontSize: AppText.md, fontWeight: FontWeight.w700)),
              ],
              if (error && subs == null)
                TextButton.icon(
                  onPressed: onRetry,
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('دووبارە هەوڵ بدە'),
                ),
              SizedBox(height: wide ? 20 : 14),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                for (final (i, k) in kpis.indexed) ...[
                  if (i > 0) SizedBox(width: wide ? 12 : 8),
                  Expanded(child: wide ? k : k.compact()),
                ],
              ]),
            ]),
          ]),
        ),
      );
    });
  }
}

/// ژمارەیەک لەسەر بانەرەکە (شووشەیی)
class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.value, this.icon, {this.short});

  /// ناوی کورت بۆ مۆبایل
  final String? short;

  /// مۆبایل: ژمارە لە سەرەوە و ناوێکی کورت (بێ ئایکۆن)
  Widget compact() => Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
        decoration: BoxDecoration(
          color: const Color(0x1FFFFFFF),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Column(children: [
          Icon(icon, color: const Color(0xCCFFFFFF), size: 20),
          const SizedBox(height: 4),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900, height: 1.2)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(short ?? label, maxLines: 1, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
          ),
        ]),
      );

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        decoration: BoxDecoration(
          color: const Color(0x1FFFFFFF),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: const Color(0x33FFFFFF)),
        ),
        child: Row(children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(icon, color: Colors.white, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(value,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900, height: 1.2)),
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
            ]),
          ),
        ]),
      );
}

/// کارتی ئاڕاستەکراوی ئامار: ئایکۆن، ناو، ژمارە، ڕوونکردنەوەی کورت
class _StatTile extends StatelessWidget {
  const _StatTile({
    super.key,
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.sub,
    required this.onTap,
    this.badge = 0,
  });

  final IconData icon;
  final Color color;
  final String title, value, sub;
  final VoidCallback onTap;
  final int badge;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(icon, color: AppColors.fg(color), size: 22),
                ),
                const Spacer(),
                if (badge > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                    decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(AppRadius.md)),
                    child: Text('$badge',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                  )
                else
                  Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ]),
              const SizedBox(height: 10),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
              Text(value,
                  maxLines: 1,
                  style: TextStyle(fontFamily: AppTheme.display, fontWeight: FontWeight.w800, fontSize: AppText.h2, color: AppColors.fg(color))),
              Text(sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.3)),
            ]),
          ),
        ),
      );
}
