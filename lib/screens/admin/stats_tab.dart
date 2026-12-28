// lib/screens/admin/stats_tab.dart
//
// 🏠 شاشەی سەرەتای سەرپەرشتیار:
//   ١) ئەمڕۆ (کێ لیستی ناردووە) و ئەوەی پێویستی بە کارە
//   ٢) مانگ: مووچە، ئامادەنەبوونی ڕۆژانە، بەراوردی تیمەکان و ڕاپۆرتەکان
//   ٣) ئۆتۆمبێل و مەخزەن
// لیستی ناوەکان لێرە نین: هەر کارتێک پەڕەی خۆی دەکاتەوە.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../worker_month_screen.dart';
import 'dashboard_screen.dart';
import 'staff_reports.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan, kuMonths;
import '../reports/people_report_screens.dart';
import '../../services/admin_tools.dart' show AdminAlerts;
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import 'admin_alerts_page.dart';

/// بەشی مانگ (مووچە و ئۆتۆمبێل)، کە [beside] دەخاتە تەنیشت مووچە و [below] دەخاتە ژێری
typedef HomeDashBuilder = Widget Function(DateTime month, int refresh, Widget beside, Widget below);

class StatsTab extends StatefulWidget {
  const StatsTab({
    super.key,
    required this.teams,
    required this.shifts,
    this.preview,
    this.menu = const [],
    this.menuGrid = true,
    this.groups = const [],
    this.onOpen,
    this.notSubmitted,
    this.todayLoader,
    this.dashboard,
    this.adminAlerts,
    this.onAlert,
    this.onRefresh,
    this.onWeekly,
    this.notice,
  });

  /// 📊 پەڕەی هەفتەی ڕابردوو
  final VoidCallback? onWeekly;

  /// شتێک لە ژێر «پێویستی بە کارە» (بۆ نموونە «ئامادەبوونی خستنەکار»)
  final Widget? notice;

  /// 🔔 ئاگادارییەکان: چوار دێڕی جێگیر، هەر یەکێک پەیجەکەی دەکاتەوە
  final AdminAlerts? adminAlerts;
  final void Function(String key)? onAlert;

  /// false = کارتەکانی مینیو پیشان مەدە (کۆمپیوتەر: لیستی لای ڕاست هەیە)
  final bool menuGrid;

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
  final HomeDashBuilder? dashboard;

  /// ڕاکێشان بۆ خوارەوە (مۆبایل): ئاگادارییەکانیش نوێ بکەرەوە
  final Future<void> Function()? onRefresh;

  @override
  State<StatsTab> createState() => _StatsTabState();
}

class _StatsTabState extends State<StatsTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  static DateTime _nowMonth() => DateTime(DateTime.now().year, DateTime.now().month);

  DateTime _month = _nowMonth();

  /// مانگی ئێستا لە دوایین نوێکردنەوەدا: ئەگەر مانگێکی نوێ دەستی پێکرد، پەڕە کراوەکە دەچێتە سەری
  DateTime _current = _nowMonth();
  MonthStats? _s;
  bool _error = false;

  /// ژمارەی نوێکردنەوەکان (داشبۆردەکەش پێی نوێ دەبێتەوە)
  int _tick = 0;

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

  @override
  void onRefreshAll() {
    final now = _nowMonth();
    if (_month == _current && now != _current) {
      _month = now;
      _s = null;
    }
    _current = now;
    _refresh();
  }

  Future<void> _refresh() async {
    setState(() => _tick++);
    await (_load(keep: true), _loadToday()).wait;
  }

  /// [keep]: ژمارە کۆنەکان دەمێننەوە تا نوێیەکان دێن (پەڕەکە ناپەڕێت)
  Future<void> _load({bool keep = false}) async {
    if (widget.preview != null) return;
    final month = _month;
    setState(() {
      _error = false;
      if (!keep) _s = null;
    });
    try {
      final s = await MonthStats.load(month);
      if (mounted && month == _month) {
        setState(() => _s = s ?? const MonthStats(teams: [], topAbsent: [], days: [], pending: {}, closed: false));
      }
    } catch (e) {
      debugPrint('⚠️ stats: $e');
      if (mounted && month == _month) setState(() => _error = true);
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
    return RefreshIndicator(
      onRefresh: () async => (_refresh(), widget.onRefresh?.call() ?? Future<void>.value()).wait,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 1000;
        final gap = SizedBox(height: wide ? 16 : 12);
        final absence = _absenceCard(), below = _below(wide);
        final side = ProPage.side(c.maxWidth);
        return ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 20 : 14, side, 40),
          children: [
            if (widget.menu.isNotEmpty) ...[
              if (wide)
                IntrinsicHeight(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Expanded(flex: 7, child: _todayCard(true)),
                    const SizedBox(width: 16),
                    Expanded(flex: 5, child: _attention(true)),
                  ]),
                )
              else ...[_todayCard(false), gap, _attention(false)],
              ?widget.notice,
              if (widget.menuGrid) ...[gap, _menuGrid()],
              SizedBox(height: wide ? 26 : 22),
            ],
            _monthHead(wide),
            gap,
            if (widget.dashboard case final d?)
              d(_month, _tick, absence, below)
            else ...[absence, gap, below],
          ],
        );
      }),
    );
  }

  // ═══════════════════════ ئەمڕۆ ═══════════════════════

  Widget _todayCard(bool wide) {
    final daily = widget.menu.where((m) => m.$2 == 'ڕۆژانە').firstOrNull;
    return _TodayCard(
      teams: widget.teams,
      today: _today,
      error: _todayError,
      late: widget.adminAlerts?.notSubmitted ?? const [],
      notSubmitted: widget.notSubmitted,
      wide: wide,
      onRetry: _loadToday,
      onOpen: daily == null ? null : () => _openMenu(context, daily.$4),
    );
  }

  /// ✅ پێویستی بە کارە: چوار دێڕی جێگیر (کۆمپیوتەر)، یان تەنها ئەوانەی شتیان تێدایە (مۆبایل)
  Widget _attention(bool wide) {
    final a = widget.adminAlerts;
    final onAlert = widget.onAlert;
    final rows = <Widget>[];
    var total = 0;
    if (a != null && onAlert != null) {
      total = a.total;
      for (final b in adminAlertBoard(a)) {
        if (b.n == 0 && !wide) continue;
        rows.add(_AttentionRow(
          key: ValueKey('todo-${b.title}'),
          icon: b.icon,
          color: b.color,
          title: b.title,
          about: b.about,
          n: b.n,
          // یەک جۆر: ڕاستەوخۆ بەشەکەی؛ چەند جۆر: پەیجی ئاگادارییەکان
          onTap: b.keys.length == 1 ? () => onAlert(b.keys.first) : () => showAdminAlerts(context, a, onAlert, only: b.keys),
        ));
      }
    } else {
      for (final (icon, label, n, index) in widget.menu.where((m) => m.$3 > 0)) {
        total += n;
        rows.add(_AttentionRow(
          key: ValueKey('todo-$label'),
          icon: icon,
          color: AppColors.brand,
          title: label,
          about: '',
          n: n,
          onTap: () => _openMenu(context, index),
        ));
      }
    }
    return ProCard(
      key: const ValueKey('home-todo'),
      padding: const EdgeInsets.fromLTRB(10, 14, 10, 10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ProHeading('پێویستی بە کارە',
            icon: Icons.notifications_active_rounded,
            boxed: false,
            color: total > 0 ? attRed : AppColors.brand,
            count: total > 0 ? total : null,
            hint: wide && total == 0 && rows.isNotEmpty ? 'هیچ شتێک چاوەڕوانت نییە' : null,
            padding: const EdgeInsets.symmetric(horizontal: 8),
            trailing: total > 0 && a != null && onAlert != null
                ? TextButton(
                    key: const ValueKey('admin-alerts'),
                    style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                    onPressed: () => showAdminAlerts(context, a, onAlert),
                    child: const Text('هەمووی'),
                  )
                : null),
        const SizedBox(height: 6),
        if (a == null && onAlert != null && widget.preview == null)
          const ProLoading()
        else if (total == 0 && (!wide || rows.isEmpty))
          _allClear()
        else if (wide)
          Expanded(child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: rows))
        else
          ...rows,
      ]),
    );
  }

  Widget _allClear() => Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 6),
        child: Row(children: [
          ProIcon(Icons.check_rounded, color: AppColors.present),
          const SizedBox(width: 12),
          const Expanded(child: Text('هیچ شتێک چاوەڕوانت نییە', style: TextStyle(fontWeight: FontWeight.w800))),
        ]),
      );

  // ═══════════════════════ مانگ ═══════════════════════

  Widget _monthHead(bool wide) {
    final now = DateTime.now();
    final running = _month.year == now.year && _month.month == now.month;
    final closed = _s?.closed ?? false;
    final head = ProHeading(running ? 'ئەم مانگە' : '${kuMonths[_month.month - 1]} ${_month.year}',
        hint: 'مووچە، ئامادەبوون و خەرجی${closed ? ' • مانگەکە داخراوە' : (running ? ' تا ئێستا' : '')}');
    final bar = ProMonthBar(month: _month, onShift: _shiftMonth, locked: closed);
    return wide
        ? Row(children: [Expanded(child: head), SizedBox(width: 300, child: bar)])
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [head, const SizedBox(height: 10), bar]);
  }

  /// ئامادەنەبوونی مانگ: ڕێژە، بەراورد بە مانگی پێشوو و ستوونی ڕۆژانە
  Widget _absenceCard() {
    final s = _s;
    if (_error) return ProCard(child: attErrorView('ئامار بار نەکرا', _load));
    const icon = Icons.event_busy_rounded;
    if (s == null) {
      return ProCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading('ئامادەنەبوون', icon: icon, color: AppColors.absent),
          const ProLoading(height: 170),
        ]),
      );
    }
    if (s.present + s.absent == 0) {
      return ProCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading('ئامادەنەبوون', icon: icon, color: AppColors.absent),
          attEmptyView(Icons.hourglass_empty_rounded, 'هێشتا هیچ لیستێک بۆ ئەم مانگە نەنێردراوە'),
        ]),
      );
    }
    final r = s.rate, p = s.prevRate;
    final diff = r == null || p == null ? null : r - p;
    final same = diff != null && diff.abs() < 0.0005;
    final better = diff != null && diff < 0;
    final peak = s.days.isEmpty ? null : s.days.reduce((a, b) => b.$2 > a.$2 ? b : a);
    return ProCard(
      key: const ValueKey('stat-days'),
      accent: AppColors.absent,
      onTap: () => _openPage('ئامادەنەبوونی ڕۆژانە • ${_month.month}/${_month.year}', (s) => [_daysCard(s)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        ProHeading('ئامادەنەبوون',
            icon: icon,
            color: AppColors.absent,
            hint: '${s.absent} لە ${s.present + s.absent} شەفتی نێردراو',
            trailing: Icon(Icons.chevron_right_rounded, color: AppColors.muted)),
        const SizedBox(height: 10),
        Wrap(spacing: 14, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text(pct(r),
              textDirection: TextDirection.ltr,
              style: TextStyle(fontFamily: AppTheme.display, fontSize: 34, height: 1.2, fontWeight: FontWeight.w800, color: AppColors.ink)),
          if (diff != null)
            ProTag(same ? 'وەک مانگی پێشوو' : 'مانگی پێشوو ${pct(p)}',
                color: same ? AppColors.muted : (better ? AppColors.present : AppColors.absent),
                icon: same
                    ? Icons.trending_flat_rounded
                    : better
                        ? Icons.trending_down_rounded
                        : Icons.trending_up_rounded),
          if (peak != null && peak.$2 > 0)
            Text('زۆرترین ڕۆژ: ${peak.$1.day}/${peak.$1.month}', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        ]),
        const SizedBox(height: 10),
        _DayBars(month: _month, days: s.days, height: 118),
      ]),
    );
  }

  /// بەراوردی تیمەکان و دەروازەی ڕاپۆرتەکان
  Widget _below(bool wide) {
    final s = _s;
    final reports = _reportsPanel(s);
    if (s == null || s.present + s.absent == 0) return reports;
    final teams = _teamsPreview(s, wide);
    return wide
        ? IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Expanded(flex: 7, child: teams),
              const SizedBox(width: 16),
              Expanded(flex: 5, child: reports),
            ]),
          )
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [teams, const SizedBox(height: 12), reports]);
  }

  Widget _teamsPreview(MonthStats s, bool wide) {
    final teams = s.teams.where((t) => t.present + t.absent > 0).toList();
    final max = teams.fold<double>(0.10, (a, t) => (t.rate ?? 0) * 1.1 > a ? t.rate! * 1.1 : a);
    final flags = s.teams.fold<int>(0, (a, t) => a + t.missedChecks + t.mockDays);
    return ProCard(
      key: const ValueKey('stat-teams'),
      onTap: () => _openPage('تیمەکان و چاودێرەکانیان • ${_month.month}/${_month.year}', (s) => [_teamsCard(s)]),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        ProHeading('بەراوردی تیمەکان',
            icon: Icons.groups_rounded,
            hint: 'ڕێژەی ئامادەنەبوونی هەر تیمێک',
            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
              if (flags > 0) ProTag('$flags ئاگاداری', color: AppColors.hiVisText, icon: Icons.flag_rounded),
              const SizedBox(width: 6),
              Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ])),
        const SizedBox(height: 8),
        if (wide)
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (final (i, t) in teams.indexed) ...[
                if (i > 0) Divider(height: 1, color: AppColors.line),
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8), child: _RateBar(t: t, max: max, wide: true)),
              ],
            ]),
          )
        else
          for (final t in teams)
            Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: _RateBar(t: t, max: max, wide: false)),
      ]),
    );
  }

  Widget _reportsPanel(MonthStats? s) {
    final data = s != null && s.present + s.absent > 0;
    final top = data && s.topAbsent.isNotEmpty ? s.topAbsent.length : 0;
    return ProPanel(title: 'ڕاپۆرت و وردەکاری', icon: Icons.query_stats_rounded, children: [
      if (data)
        _ReportRow(
          key: const ValueKey('stat-top'),
          icon: Icons.person_off_rounded,
          color: AppColors.hiVisText,
          title: 'زۆرترین ئامادەنەبوون',
          value: top == 0 ? '—' : '$top کەس',
          onTap: () => _openPage('زۆرترین ئامادەنەبوون • ${_month.month}/${_month.year}', (s) => [_topCard(s)]),
        ),
      _ReportRow(
        key: const ValueKey('stat-report'),
        icon: Icons.how_to_reg_rounded,
        color: AppColors.present,
        title: 'ڕاپۆرتی ئامادەبوون',
        value: data && s.rate != null ? pct(1 - s.rate!) : '',
        onTap: _openAttendance,
      ),
      if (s != null && s.noData > 0)
        _ReportRow(
          key: const ValueKey('stat-nodata'),
          icon: Icons.help_outline_rounded,
          color: AppColors.muted,
          title: 'شەفتی بێ لیست',
          about: 'لە ڕێژەکەدا هەژمار نەکراون',
          value: '${s.noData}',
          onTap: _openAttendance,
        ),
      if (widget.onWeekly case final open?)
        _ReportRow(
          key: const ValueKey('stat-week'),
          icon: Icons.date_range_rounded,
          color: AppColors.brand,
          title: 'هەفتەی ڕابردوو',
          value: '',
          onTap: open,
        ),
      _ReportRow(
        key: const ValueKey('stat-dashboard'),
        icon: Icons.insights_rounded,
        color: const Color(0xFF2F6FB0),
        title: 'داشبۆردی ئامار',
        value: 'چارت',
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsDashboardScreen())),
      ),
    ]);
  }

  void _openAttendance() => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => AttendanceReportScreen(
          initial: ReportRange.of(ReportSpan.month, _month),
          onSupervisors: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => SupervisorReportScreen(initialMonth: _month))),
        ),
      ));

  /// پەڕەیەکی تەواو بۆ بەشێکی ئامار (بە هەمان زانیاریی مانگ)
  void _openPage(String title, List<Widget> Function(MonthStats s) body) {
    final s = _s;
    if (s == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          appBar: ProBar(title: ProBarTitle(title)),
          body: ProPage(maxWidth: ProWidth.form, children: body(s)),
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
    'نەخشەی کرێکاران': 'ئێستا کێ لەکوێیە',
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
          // گرووپی یەک بەشی: ناونیشانەکە لە ستوونەکەی خۆی درێژترە و لە ناوەڕاستی وشەدا ناشکێت
          child: Text(t,
              softWrap: false,
              overflow: TextOverflow.visible,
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
          return ProCard(
            key: const ValueKey('home-grid'),
            padding: const EdgeInsets.fromLTRB(6, 12, 6, 4),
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
                                // ژمارەکان لە «پێویستی بە کارە» دیارن؛ لێرە دووبارە ناکرێنەوە
                                child: _MenuIcon(icon: icon, label: label, onTap: () => _openMenu(context, index)),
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

  // ═══════════════════════ پەڕەکانی وردەکاری ═══════════════════════

  /// هەر تیمێک: ڕێژەی ئامادەنەبوون (هێڵی ئاسۆیی)، چاودێر، ئاگادارییەکان
  Widget _teamsCard(MonthStats s) {
    final teams = s.teams.where((t) => t.present + t.absent > 0).toList();
    // پێوەر: لانیکەم ١٠٪، بۆ ئەوەی ڕێژەیەکی بچووک وەک پڕ دەرنەکەوێت
    final maxRate = teams.fold<double>(0.10, (a, t) => (t.rate ?? 0) * 1.25 > a ? t.rate! * 1.25 : a);
    return ProCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const ProHeading('تیمەکان و چاودێرەکانیان',
            icon: Icons.groups_rounded, hint: 'ڕێژەی ئامادەنەبوون، بەراورد بە مانگی پێشوو'),
        const SizedBox(height: 8),
        if (teams.isEmpty) attEmptyView(Icons.bar_chart_rounded, 'هیچ ئامادەنەبوونێک بۆ ئەم مانگە نەنێردراوە'),
        for (final t in teams) _teamRow(t, maxRate),
      ]),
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

  /// ئامادەنەبوونی هەر ڕۆژێک: چارت، ئینجا هەمان ژمارەکان بە لیست
  Widget _daysCard(MonthStats s) {
    if (s.days.isEmpty) return attEmptyView(Icons.bar_chart_rounded, 'هیچ ڕۆژێک نییە');
    final peak = s.days.reduce((a, b) => b.$2 > a.$2 ? b : a);
    final list = s.days.where((d) => d.$3 > 0).toList()..sort((a, b) => b.$1.compareTo(a.$1));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      ProCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading('ئامادەنەبوونی ڕۆژانە',
              icon: Icons.bar_chart_rounded,
              color: AppColors.absent,
              hint: 'زۆرترین: ${peak.$1.day}/${peak.$1.month} — ${peak.$2} ئامادەنەبوون'),
          const SizedBox(height: 14),
          _DayBars(month: _month, days: s.days, height: 190),
        ]),
      ),
      const SizedBox(height: 12),
      ProPanel(children: [
        for (final (day, absent, total) in list)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 9),
            child: Row(children: [
              Expanded(
                child: Text('${kuDayNames[day.weekday - 1]}، ${day.day}/${day.month}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ),
              Text('$absent', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              Text('  لە $total', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ]),
          ),
      ]),
    ]);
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

  Widget _topCard(MonthStats s) {
    if (s.topAbsent.isEmpty) return attEmptyView(Icons.verified_rounded, 'هیچ ئامادەنەبوونێک نییە');
    return ProPanel(children: [
      for (final (i, (id, name, team, absent)) in s.topAbsent.indexed)
        ListTile(
          onTap: () => _openWorker(id, name, team),
          contentPadding: const EdgeInsets.symmetric(horizontal: 8),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
          leading: Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: AppColors.absent.withValues(alpha: i == 0 ? .18 : .09), shape: BoxShape.circle),
            child: Text('${i + 1}',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.onTint(AppColors.absent))),
          ),
          title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(_teamName(team), style: const TextStyle(fontSize: AppText.sm)),
          trailing: Text.rich(TextSpan(children: [
            TextSpan(text: '$absent', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
            TextSpan(text: ' شەفت', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ])),
        ),
    ]);
  }
}

/// 🌿 ئەمڕۆ: سڵاو و ڕێکەوت، چەند کەس ئامادەن، و هەر تیمێک لیستەکەی ناردووە یان نا
class _TodayCard extends StatelessWidget {
  const _TodayCard({
    required this.teams,
    required this.today,
    required this.error,
    required this.late,
    required this.notSubmitted,
    required this.wide,
    required this.onRetry,
    this.onOpen,
  });

  final List<AttTeam> teams;
  final List<AttSubmission>? today;
  final bool error, wide;

  /// «تیم — شەفت» ئەوانەی کۆتا کاتی ناردنیان تێپەڕیوە
  final List<String> late;
  final int? notSubmitted;
  final VoidCallback onRetry;
  final VoidCallback? onOpen;

  static const _soft = Color(0xCCFFFFFF);

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final subs = today;
    final total = subs?.fold<int>(0, (a, s) => a + s.totalCount) ?? 0;
    final absent = subs?.fold<int>(0, (a, s) => a + s.absentCount) ?? 0;
    final sent = subs?.length ?? 0;
    final missing = notSubmitted ?? 0;
    final has = subs != null && sent > 0 && total > 0;
    final ratio = has ? (total - absent) / total : 0.0;
    final headline = subs == null
        ? (error ? 'ئامادەبوونی ئەمڕۆ بار نەکرا' : 'ئامادەبوونی ئەمڕۆ بار دەکرێت')
        : has
            ? '${total - absent} لە $total ئامادەن'
            : 'هێشتا هیچ لیستێک نەنێردراوە';
    final note = subs == null
        ? null
        : missing > 0
            ? '$missing لیست لە کاتی خۆیدا نەنێردراوە'
            : has
                ? (absent == 0 ? 'هیچ کەس ئامادەنەبوو نییە' : '$absent کەس ئامادەنەبوون')
                : 'کە چاودێران لیست بنێرن، ژمارەکان لێرە دەردەکەون';
    final tiles = [for (final t in teams) _team(t, subs)];
    return ClipRRect(
      key: const ValueKey('home-hero'),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Material(
        color: AppColors.brandDeep,
        child: Ink(
          decoration: const BoxDecoration(gradient: AppColors.emblemGradient),
          child: InkWell(
            onTap: onOpen,
            child: Stack(children: [
              // لۆگۆی کاڵ وەک نیشانەی ئاوی
              PositionedDirectional(
                end: wide ? -18 : -34,
                top: wide ? -46 : -40,
                child: Opacity(opacity: .08, child: AppEmblem(white: true, size: wide ? 210 : 150)),
              ),
              Padding(
                padding: EdgeInsets.all(wide ? 20 : 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                  // کۆمپیوتەر: ڕێکەوت لە سەرپەڕەدایە
                  Text('${kuGreeting(now)} • ${wide ? 'ئامادەبوونی ئەمڕۆ' : kuLongDate(now, year: true)}',
                      style: const TextStyle(color: _soft, fontSize: AppText.sm)),
                  SizedBox(height: wide ? 14 : 12),
                  Row(children: [
                    _ring(ratio, has),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(headline,
                            style: TextStyle(
                                fontFamily: AppTheme.display,
                                color: Colors.white,
                                fontSize: wide ? AppText.h1 : AppText.h2,
                                fontWeight: FontWeight.w800,
                                height: 1.3)),
                        if (note != null)
                          Text(note,
                              style: TextStyle(
                                  color: missing > 0 ? AppColors.goldSoft : _soft,
                                  height: 1.5,
                                  fontWeight: missing > 0 ? FontWeight.w800 : FontWeight.w600)),
                        if (error && subs == null)
                          TextButton.icon(
                            onPressed: onRetry,
                            style: TextButton.styleFrom(foregroundColor: Colors.white, padding: EdgeInsets.zero),
                            icon: const Icon(Icons.refresh_rounded),
                            label: const Text('دووبارە هەوڵ بدە'),
                          ),
                      ]),
                    ),
                  ]),
                  if (tiles.isNotEmpty) ...[
                    SizedBox(height: wide ? 18 : 12),
                    if (wide)
                      for (var i = 0; i < tiles.length; i += 2) ...[
                        if (i > 0) const SizedBox(height: 10),
                        IntrinsicHeight(
                          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                            Expanded(child: tiles[i]),
                            const SizedBox(width: 10),
                            Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox.shrink()),
                          ]),
                        ),
                      ]
                    else
                      for (final (i, t) in tiles.indexed) ...[
                        if (i > 0) const Divider(height: 1, color: Color(0x1FFFFFFF)),
                        t,
                      ],
                  ],
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _ring(double ratio, bool has) => SizedBox(
        width: wide ? 76 : 62,
        height: wide ? 76 : 62,
        child: Stack(alignment: Alignment.center, children: [
          SizedBox.expand(
            child: CircularProgressIndicator(
              value: ratio,
              strokeWidth: wide ? 8 : 7,
              strokeCap: StrokeCap.round,
              backgroundColor: const Color(0x24FFFFFF),
              color: const Color(0xFF7FE0A8),
            ),
          ),
          if (has)
            Text('${(ratio * 100).round()}٪',
                textScaler: TextScaler.noScaling,
                style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w800))
          else
            const Icon(Icons.hourglass_empty_rounded, color: _soft, size: 24),
        ]),
      );

  /// یەک تیم: نێردراوە (ژمارە و کات)، درەنگە، یان هێشتا کاتی ماوە
  Widget _team(AttTeam t, List<AttSubmission>? subs) {
    final mine = [for (final s in subs ?? const <AttSubmission>[]) if (s.team == t.key) s];
    final total = mine.fold<int>(0, (a, s) => a + s.totalCount), absent = mine.fold<int>(0, (a, s) => a + s.absentCount);
    final overdue = [for (final l in late) if (l.split(' — ').first == t.name) l.split(' — ').last];
    final sent = mine.isNotEmpty;
    final times = [for (final s in mine) if (s.submittedAt != null) s.submittedAt!]..sort();
    final (IconData icon, String status, Color bg, Color fg) = overdue.isNotEmpty
        ? (Icons.priority_high_rounded, 'درەنگە', const Color(0xFFFFD7A1), const Color(0xFF4A2600))
        : sent
            ? (Icons.check_rounded, times.isEmpty ? 'نێردراوە' : attTime(times.last), const Color(0x2E7FE0A8), const Color(0xFFC9F5DC))
            : (Icons.hourglass_empty_rounded, 'چاوەڕێ', const Color(0x1AFFFFFF), _soft);
    final chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.sm)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: fg),
        const SizedBox(width: 4),
        Text(status, style: TextStyle(color: fg, fontSize: AppText.sm, fontWeight: FontWeight.w800, height: 1.4)),
      ]),
    );
    final name = Text(t.name,
        maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800));
    final count = sent ? '${total - absent} لە $total' : null;
    if (!wide) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 7),
        child: Row(children: [
          Expanded(child: name),
          if (count != null) ...[
            Text(count, style: const TextStyle(color: _soft, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            const SizedBox(width: 10),
          ],
          chip,
        ]),
      );
    }
    final sub = overdue.isNotEmpty
        ? 'کاتی ناردن تێپەڕی: ${overdue.join('، ')}'
        : sent
            ? (absent == 0 ? 'هەموویان ئامادەن' : '$absent ئامادەنەبوو')
            : 'لیست هێشتا نەنێردراوە';
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 12, 10),
      decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.center, children: [
        Row(children: [Expanded(child: name), const SizedBox(width: 8), chip]),
        const SizedBox(height: 8),
        ProMeter(total == 0 ? 0 : (total - absent) / total, color: const Color(0xFF7FE0A8), track: const Color(0x24FFFFFF), height: 5),
        const SizedBox(height: 5),
        Row(children: [
          Expanded(
            child: Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: _soft, fontSize: AppText.sm)),
          ),
          if (count != null)
            Text(count, style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
        ]),
      ]),
    );
  }
}

/// دێڕێک لە «پێویستی بە کارە»
class _AttentionRow extends StatelessWidget {
  const _AttentionRow(
      {super.key, required this.icon, required this.color, required this.title, required this.about, required this.n, required this.onTap});

  final IconData icon;
  final Color color;
  final String title, about;
  final int n;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final calm = n == 0;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: calm ? null : onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
          child: Row(children: [
            ProIcon(icon, color: calm ? AppColors.muted : color),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontWeight: FontWeight.w800, height: 1.4, color: calm ? AppColors.muted : null)),
                if (!calm && about.isNotEmpty)
                  Text(about,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.sm, height: 1.4, color: AppColors.muted)),
              ]),
            ),
            const SizedBox(width: 8),
            if (calm)
              Icon(Icons.check_circle_rounded, size: 20, color: AppColors.present, semanticLabel: 'باشە')
            else ...[
              ProTag('$n', color: color, solid: true),
              const SizedBox(width: 2),
              Icon(Icons.chevron_right_rounded, color: AppColors.muted),
            ],
          ]),
        ),
      ),
    );
  }
}

/// دەروازەی ڕاپۆرتێک: ناو و یەک ژمارە
class _ReportRow extends StatelessWidget {
  const _ReportRow(
      {super.key, required this.icon, required this.color, required this.title, required this.value, required this.onTap, this.about});

  final IconData icon;
  final Color color;
  final String title, value;
  final String? about;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ProLinkTile(
        icon: icon,
        color: color,
        title: title,
        subtitle: about,
        onTap: onTap,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          if (value.isNotEmpty) Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.ink)),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
        ]),
      );
}

/// ڕێژەی ئامادەنەبوونی یەک تیم، بە هێڵ
class _RateBar extends StatelessWidget {
  const _RateBar({required this.t, required this.max, required this.wide});
  final TeamStat t;
  final double max;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final r = t.rate ?? 0;
    final name = Text(t.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700));
    final value = Text(_StatsTabState.pct(t.rate), textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w900));
    // مانگی پێشوو هیچ لیستێکی نەبووە: هیچ شتێک نانووسرێت
    final before = t.prevRate == null
        ? null
        : Text('پێشوو ${_StatsTabState.pct(t.prevRate)}', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted));
    final bar = Tooltip(
      message: '${t.name}: ${t.absent} ئامادەنەبوون لە ${t.absent + t.present}',
      child: ProMeter((r / max).clamp(0, 1).toDouble(), color: AppColors.absent, height: 8),
    );
    if (wide) {
      return Row(children: [
        SizedBox(
          width: 190,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            name,
            Text('${t.absent} لە ${t.absent + t.present} شەفت',
                style: TextStyle(fontSize: AppText.sm, height: 1.4, color: AppColors.muted)),
          ]),
        ),
        Expanded(child: bar),
        const SizedBox(width: 14),
        SizedBox(
          width: 86,
          child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [value, ?before]),
        ),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [Expanded(child: name), if (before != null) ...[before, const SizedBox(width: 10)], value]),
      const SizedBox(height: 5),
      bar,
    ]);
  }
}

/// 📊 ئامادەنەبوونی هەر ڕۆژێکی مانگ: ستوونی تەنک، هێڵی پێوەر و ژمارەی زۆرترین ڕۆژ
class _DayBars extends StatelessWidget {
  const _DayBars({required this.month, required this.days, required this.height});

  final DateTime month;
  final List<(DateTime, int, int)> days;
  final double height;

  /// سەری پێوەر: ژمارەیەکی ڕێک کە نیوەکەشی تەواوە
  static int _top(int max) {
    for (final n in const [2, 4, 6, 8, 10, 20, 30, 40, 60, 80, 100, 200, 400]) {
      if (n >= max) return n;
    }
    return max;
  }

  @override
  Widget build(BuildContext context) {
    final byDay = {for (final d in days) d.$1.day: d};
    final last = DateUtils.getDaysInMonth(month.year, month.month);
    final most = days.fold<int>(0, (a, d) => d.$2 > a ? d.$2 : a);
    final peak = most == 0 ? null : days.firstWhere((d) => d.$2 == most).$1.day;
    final top = _top(most);
    const labels = 18.0, cap = 14.0;
    final plot = height - labels - cap;
    final tiny = TextStyle(fontSize: AppText.tiny, height: 1.2, color: AppColors.muted);
    Text mark(String t, {TextStyle? style}) => Text(t, maxLines: 1, textScaler: TextScaler.noScaling, style: style ?? tiny);
    return SizedBox(
      height: height,
      child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // پێوەر
        SizedBox(
          width: 24,
          child: Stack(children: [
            for (final f in const [0.0, .5, 1.0])
              PositionedDirectional(start: 0, bottom: labels + plot * f - 6, child: mark('${(top * f).round()}')),
          ]),
        ),
        Expanded(
          child: Stack(children: [
            for (final f in const [0.0, .5, 1.0])
              Positioned(left: 0, right: 0, bottom: labels + plot * f, child: Container(height: 1, color: AppColors.line)),
            Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (var d = 1; d <= last; d++)
                Expanded(
                  child: Tooltip(
                    message: switch (byDay[d]) {
                      null => '$d/${month.month}: لیست نەنێردراوە',
                      final x => '$d/${month.month}: ${x.$2} ئامادەنەبوون لە ${x.$3}',
                    },
                    child: ColoredBox(
                      color: Colors.transparent,
                      child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                        if (d == peak)
                          SizedBox(
                            height: cap,
                            child: OverflowBox(
                              maxWidth: 40,
                              child: mark('$most', style: tiny.copyWith(fontSize: AppText.xs, fontWeight: FontWeight.w800, color: AppColors.ink)),
                            ),
                          ),
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 1.5),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 20),
                            child: Container(
                              // سفر: هێڵێکی کورتی خۆڵەمێشی (لیست هەبووە)؛ بێ لیست: هیچ
                              height: switch (byDay[d]) { null => 0, (_, 0, _) => 3, final x => plot * x.$2 / top },
                              decoration: BoxDecoration(
                                color: (byDay[d]?.$2 ?? 0) == 0 ? AppColors.outlineStrong : AppColors.absent,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                        SizedBox(
                          height: labels,
                          child: OverflowBox(
                            maxWidth: 40,
                            alignment: Alignment.bottomCenter,
                            child: d == 1 || d % 5 == 0 ? mark('$d') : null,
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
            ]),
          ]),
        ),
      ]),
    );
  }
}

/// خانەی بچووکی مینیو بۆ مۆبایل
class _MenuIcon extends StatelessWidget {
  const _MenuIcon({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        // لە سەرەوە: ئایکۆنەکان لە یەک هێڵدان، ناوەکە یەک دێڕ بێت یان دوو
        child: Column(children: [
          const SizedBox(height: 4),
          ProIcon(icon, size: 48),
          const SizedBox(height: 6),
          // یەک وشە بچووک دەبێتەوە، ناشکێت؛ دوو وشە لە دوو دێڕدا
          label.contains(' ') ? _name() : FittedBox(fit: BoxFit.scaleDown, child: _name()),
        ]),
      );

  Widget _name() => Text(label,
      textAlign: TextAlign.center,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: AppText.sm, height: 1.2, fontWeight: FontWeight.w700, color: AppColors.ink));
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
