import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/dashboard_data.dart';
import '../../services/file_export.dart';
import '../../services/hub_pdf.dart';
import '../../services/missing_streets.dart';
import '../../services/ops_service.dart';
import '../../services/payout_service.dart';
import '../../services/people_reports.dart' hide jobNames;
import '../../services/payroll_excel.dart';
import '../../services/staff_list_excel.dart';
import '../../services/staff_tools.dart';
import '../../services/store_report.dart';
import '../../services/store_service.dart';
import '../../services/workshop_service.dart';
import '../../services/xlsx_writer.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../payout_screen.dart';
import '../reports/fuel_report_screen.dart';
import '../reports/people_report_screens.dart';
import '../store/store_lots_screen.dart';
import '../workshop/workshop_screen.dart' show WorkshopReportScreen;
import '../store/store_report_screen.dart';
import '../vehicle_swap_screen.dart';
import 'audit_screen.dart';
import 'dashboard_screen.dart';
import 'missing_streets_screen.dart';
import 'person_report_screen.dart';
import 'staff_reports.dart';
import '../../widgets/even_grid.dart';

/// بەشەکانی پەیجی ڕاپۆرتەکان
enum HubSection {
  overview,
  people,
  teams,
  store,
  vehicles,
  complaints,
  coverage,
  cards,
}

/// ئەو بەشانەی نیشان دەدرێن (سکاڵای هاووڵاتیان لابراوە)
final hubSections = [for (final s in HubSection.values) if (s != HubSection.complaints) s];

/// 📊 ڕاپۆرتەکان: یەک شوێن بۆ هەموو ڕاپۆرت، چارت، لیست، باج، QR و بەڵگەنامەکان.
/// ژمارە و چارتەکان لێرەن؛ ڕاپۆرتە وردەکان بە یەک کلیک دەکرێنەوە.
class ReportsHubScreen extends StatefulWidget {
  const ReportsHubScreen({
    super.key,
    this.teams = const [],
    this.shifts = const [],
    this.onTab,
    this.embedded = false,
    this.initial = HubSection.overview,
    this.month,
    this.payroll,
    this.store,
    this.expiring,
    this.vehicles,
    this.complaints,
    this.coverage,
    this.paid,
    this.workshop,
    this.repeats,
    this.attendance,
  });

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// کردنەوەی بەشێکی پانێڵی سەرپەرشتیار (بۆ نموونە ئەکاونتەکان بۆ باج و کارتی QR)
  final void Function(int tab)? onTab;

  /// لە ناو بەشی «ڕاپۆرت» ی پانێڵ: بێ دوگمەی گەڕانەوە و بێ ناونیشانی دووبارە
  final bool embedded;
  final HubSection initial;
  final DateTime? month;

  /// بۆ تاقیکردنەوە
  final Future<List<PayrollRow>> Function(DateTime month)? payroll;
  final Future<StoreReport> Function(ReportRange r)? store;
  final Future<List<ExpiringDoc>> Function()? expiring;
  final Future<List<VehicleInfo>> Function()? vehicles;
  final Future<List<Complaint>> Function()? complaints;
  final Future<CoverageHistory> Function(ReportRange r)? coverage;
  final Future<Set<int>> Function(DateTime month)? paid;
  final Future<List<VehicleCost>> Function(ReportRange r)? workshop;
  final Future<List<RepeatRepair>> Function()? repeats;
  final Future<AttendanceReport> Function(ReportRange r)? attendance;

  /// ژمارەی تابەکانی پانێڵی سەرپەرشتیار
  static const tabWorkers = 3,
      tabReport = 5,
      tabComplaints = 6,
      tabVehicles = 7,
      tabAccounts = 8;

  @override
  State<ReportsHubScreen> createState() => _ReportsHubScreenState();
}

/// باری بارکردنی یەک سەرچاوە
class _Load<T> {
  T? data;
  Object? error;
  bool get busy => data == null && error == null;
}

/// ڕیزێکی لیست بۆ Excel: سەرەکان و ڕیزەکان
typedef _Sheet = (List<String>, List<List<Object?>>);

class _ReportsHubScreenState extends State<ReportsHubScreen> {
  late HubSection _sec = widget.initial;
  late DateTime _month =
      widget.month ?? DateTime(DateTime.now().year, DateTime.now().month);

  /// ماوەی دڵخواز (مەخزەن، گاز، سکاڵا، کۆڵان و وەرشە). null ← مانگی هەڵبژێردراو
  ReportRange? _custom;

  /// بەراورد لەگەڵ هەمان مانگی پار (نەک مانگی پێشوو)
  bool _yoy = false;

  final Map<DateTime, _Load<MonthSummary>> _pay = {};
  final Map<DateTime, List<PayrollRow>> _rows = {};

  /// ئامادەبوونی ڕاستەقینە (لە تۆمارەکانەوە). لیستی مووچە «٣٠ − غیاب»ە، بۆ مانگی ناتەواو ڕاست نییە
  final Map<DateTime, _Load<AttendanceReport>> _att = {};
  _Load<StoreReport> _store = _Load();
  _Load<List<ExpiringDoc>> _docs = _Load();
  _Load<List<VehicleInfo>> _cars = _Load();
  _Load<List<Complaint>> _comp = _Load();
  _Load<CoverageHistory> _cov = _Load();
  _Load<Set<int>> _paid = _Load();
  _Load<List<VehicleCost>> _ws = _Load();
  _Load<List<RepeatRepair>> _rep = _Load();
  bool _busy = false;

  Color get _deep => AppColors.brandDeep;

  ReportRange get _range => _custom ?? ReportRange.of(ReportSpan.month, _month);
  DateTime get _cmp => _add(_month, _yoy ? -12 : -1);
  String get _cmpLabel => _yoy ? 'لە هەمان مانگی پار' : 'لە مانگی پێشوو';
  String _mName(DateTime m) => '${kuMonths[m.month - 1]} ${m.year}';
  String get _period => _custom == null
      ? _mName(_month)
      : '${_custom!.from.day}/${_custom!.from.month}/${_custom!.from.year} – '
            '${_custom!.to.day}/${_custom!.to.month}/${_custom!.to.year}';

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  Future<void> _run<T>(_Load<T> l, Future<T> Function() f) async {
    try {
      final v = await f();
      if (mounted) setState(() => l.data = v);
    } catch (e) {
      debugPrint('⚠️ hub: $e');
      if (mounted) setState(() => l.error = e);
    }
  }

  DateTime _add(DateTime m, int n) => DateTime(m.year, m.month + n);

  void _loadAll() {
    _docs = _Load();
    _cars = _Load();
    _comp = _Load();
    _rep = _Load();
    _run(_docs, () => (widget.expiring ?? () => ExpiringDoc.load(days: 30))());
    _run(_cars, () => (widget.vehicles ?? VehicleService.overview)());
    _run(
      _comp,
      () => (widget.complaints ?? () => ComplaintService.list(limit: 2000))(),
    );
    _run(_rep, () => (widget.repeats ?? WorkshopService.repeats)());
    _loadMonth();
  }

  /// مانگ و ماوە: مووچە (ئێستا + بەراورد)، مەخزەن، کۆڵان، وەرشە و دانی مووچە
  void _loadMonth() {
    _payFor(_month);
    _payFor(_cmp);
    _attFor(_month);
    _attFor(_cmp);
    final r = _range;
    _store = _Load();
    _cov = _Load();
    _ws = _Load();
    _paid = _Load();
    _run(_store, () => (widget.store ?? StoreReportService.load)(r));
    _run(_cov, () => (widget.coverage ?? _coverage)(r));
    _run(
      _ws,
      () =>
          (widget.workshop ?? (x) => WorkshopService.summary(x.from, x.to))(r),
    );
    _run(_paid, () => (widget.paid ?? PayoutService.paidIds)(_month));
  }

  /// هەموو شەفتەکان پێکەوە
  Future<CoverageHistory> _coverage(ReportRange r) async {
    final keys = widget.shifts.isEmpty
        ? const ['morning']
        : [for (final s in widget.shifts) s.key];
    final all = await Future.wait([
      for (final k in keys) CoverageHistoryService.range(r.from, r.to, k),
    ]);
    return CoverageHistory([for (final h in all) ...h.days]);
  }

  Future<List<PayrollRow>> _payRows(DateTime m) async {
    final have = _rows[m];
    if (have != null) return have;
    return _rows[m] = await (widget.payroll ?? AttendanceService.payroll)(m);
  }

  _Load<MonthSummary> _payFor(DateTime m) {
    final have = _pay[m];
    if (have != null) return have;
    final l = _pay[m] = _Load<MonthSummary>();
    _run(l, () async => MonthSummary(m, await _payRows(m)));
    return l;
  }

  void _attFor(DateTime m) {
    if (_att.containsKey(m)) return;
    final l = _att[m] = _Load<AttendanceReport>();
    _run(l, () => (widget.attendance ?? AttendanceReport.loader)(ReportRange.of(ReportSpan.month, m)));
  }

  /// ڕێژەی ئامادەبوونی پیشەیەک؛ ئەگەر تۆماری ڕۆژانە نەبوو، لە لیستی مووچەوە
  double? _rate(DateTime m, String job) {
    final a = _att[m];
    if (a?.busy ?? false) return null;
    return a?.data?.jobRate(job) ?? _pay[m]?.data?.job(job).rate;
  }

  void _setMonth(int step) {
    final next = _add(_month, step);
    final now = DateTime.now();
    if (next.isAfter(DateTime(now.year, now.month))) return;
    setState(() {
      _month = next;
      _custom = null;
      _loadMonth();
    });
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final r = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: now,
      initialDateRange: DateTimeRange(
        start: _range.from,
        end: _range.to.isAfter(now) ? now : _range.to,
      ),
      helpText: 'ماوەی ڕاپۆرت',
      saveText: 'باشە',
    );
    if (r == null || !mounted) return;
    setState(() {
      _custom = ReportRange(ReportSpan.custom, r.start, r.end);
      _loadMonth();
    });
  }

  void _clearRange() => setState(() {
    _custom = null;
    _loadMonth();
  });

  void _toggleYoy() => setState(() {
    _yoy = !_yoy;
    _payFor(_cmp);
    _attFor(_cmp);
  });

  void _refresh() => setState(() {
    _pay.clear();
    _att.clear();
    _rows.clear();
    _loadAll();
  });

  void _go(HubSection s) => setState(() => _sec = s);

  // ─── کارەکان ────────────────────────────────────────────────

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _tab(int i) {
    final f = widget.onTab;
    if (f == null) return;
    if (!widget.embedded) Navigator.of(context).pop();
    f(i);
  }

  void _person(int id, String name) => _push(
    PersonReportScreen(
      workerId: id,
      name: name,
      month: _month,
      payroll: _payRows,
      teams: widget.teams,
      shifts: widget.shifts,
    ),
  );

  Future<void> _work(String what, Future<String?> Function() f) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final saved = await f();
      if (saved != null && mounted) {
        attSnack(context, '$what پاشەکەوت کرا: $saved');
      }
    } catch (e) {
      debugPrint('⚠️ hub $what: $e');
      if (mounted) {
        attSnack(context, friendlyError(e, '$what دروست نەکرا'), ok: false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _attReport() => _push(
    AttendanceReportScreen(
      initial: _range,
      onPerson: _person,
      onSupervisors: () => _push(SupervisorReportScreen(initialMonth: _month)),
    ),
  );

  void _adjReport() => _push(AdjustReportScreen(initial: _range, onPerson: _person));

  /// تێبینی: شەفتی بێ داتا لەم مانگەدا
  Widget _noData() {
    final n = _att[_month]?.data?.noData ?? 0;
    if (n == 0) return const SizedBox.shrink();
    return _card(
      key: const Key('hub-nodata'),
      title: '$n شەفت بێ داتایە لەم مانگەدا',
      icon: Icons.help_outline_rounded,
      trailing: TextButton(onPressed: _attReport, child: const Text('ببینە')),
      child: Text(
        'لیست نەنێردراوە و کەس لە ئەپ دەستی بە کار نەکردووە. لە ڕێژەی ئامادەبوون هەژمار ناکرێن، '
        'بەڵام مووچەکە هێشتا وەک غیاب دەیانژمێرێت.',
        style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
      ),
    );
  }

  Future<void> _staffExcel() => _work(
    'لیستی کارمەندان',
    () => StaffListExcel.share(teams: widget.teams, shifts: widget.shifts),
  );

  Future<void> _stickers() => _work('ستیکەری ئۆتۆمبێل', () async {
    final list = await StoreService.vehicles();
    if (list.isEmpty) throw Exception('هیچ ئۆتۆمبێلێک نییە');
    final bytes = await VehicleStickerPdf.build(list);
    return exportFile(
      bytes,
      'vehicle_qr.pdf',
      mime: 'application/pdf',
      subject: 'ستیکەری ئۆتۆمبێل',
    );
  });

  /// هەر لیستێک ← Excel
  Future<void> _excel(String title, _Sheet s) => _work('Excel', () async {
    final sh = XSheet(title);
    sh.add([XCell('$title — $_period', XStyle.title)], height: 26);
    sh.merge(1, 0, s.$1.length - 1);
    sh.add([for (final h in s.$1) XCell(h, XStyle.header)]);
    for (final r in s.$2) {
      sh.add([
        for (final v in r) XCell(v, v is num ? XStyle.money : XStyle.name),
      ]);
    }
    for (var i = 0; i < s.$1.length; i++) {
      sh.widths[i] = i == 0 ? 30 : 16;
    }
    final name = title.replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ');
    return exportFile(buildXlsx([sh]), '$name.xlsx', subject: title);
  });

  // ─── داتای هاوبەش ───────────────────────────────────────────

  List<PayrollRow> get _now => _rows[_month] ?? const [];

  String _teamName(String key) =>
      widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ??
      (key.isEmpty ? 'بێ تیم' : key);

  List<Complaint> get _compIn {
    final r = _range;
    final to = DateTime(r.to.year, r.to.month, r.to.day + 1);
    return [
      for (final c in _comp.data ?? const <Complaint>[])
        if (!c.createdAt.isBefore(r.from) && c.createdAt.isBefore(to)) c,
    ];
  }

  /// کورتەی تیمێک
  List<_TeamRow> get _teamRows {
    final by = <String, _TeamRow>{};
    for (final r in _now) {
      final t = by.putIfAbsent(
        r.team,
        () => _TeamRow(r.team, _teamName(r.team)),
      );
      t.people.add(r.workerId);
      t.days += r.workDays;
      t.absent += r.daysAbsent;
      t.leave += r.daysLeave;
      t.deductions += r.deductions;
      t.overtime += r.overtime;
      t.salary += r.net;
    }
    for (final w in _store.data?.workers ?? const <RWorker>[]) {
      final t = by[w.team];
      if (t != null) t.store += w.value;
    }
    for (final c in _compIn) {
      final t = by[c.team ?? ''];
      if (t != null) t.complaints++;
    }
    final att = _att[_month]?.data;
    for (final t in by.values) {
      t.realRate = att?.teamRate(t.key);
    }
    final out = by.values.toList()
      ..sort((a, b) => (b.rate ?? 0).compareTo(a.rate ?? 0));
    return out;
  }

  // ─── شێوە ───────────────────────────────────────────────────

  static const _meta = {
    HubSection.overview: (
      Icons.dashboard_rounded,
      'گشتی',
      'کورتەی هەموو بەشەکان',
    ),
    HubSection.people: (
      Icons.groups_rounded,
      'ئامادەبوون و مووچە',
      'غیاب، مۆڵەت، لێبڕین، دانی مووچە',
    ),
    HubSection.teams: (
      Icons.compare_arrows_rounded,
      'بەراوردی تیمەکان',
      'کام تیم باشترە',
    ),
    HubSection.store: (
      Icons.warehouse_rounded,
      'مەخزەن و گاز',
      'دان، هاتن و گۆڕینی کەرەستە',
    ),
    HubSection.vehicles: (
      Icons.local_shipping_rounded,
      'ئۆتۆمبێل و وەرشە',
      'گاز، تێچوو، وەستان و بەڵگەنامە',
    ),
    HubSection.complaints: (
      Icons.campaign_rounded,
      'سکاڵاکان',
      'گەڕەک، چارەسەر و ماوە',
    ),
    HubSection.coverage: (
      Icons.route_rounded,
      'پاککردنەوەی کۆڵانەکان',
      'ڕێژە بەپێی گەڕەک',
    ),
    HubSection.cards: (
      Icons.badge_rounded,
      'باج، QR و بەڵگەنامە',
      'چاپکردن و بەسەرچوون',
    ),
  };

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final desk = ProDesk.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: desk ? AppColors.paper : AppColors.wash,
        appBar: desk
            ? (widget.embedded ? null : ProBar(title: const ProBarTitle('ڕاپۆرتەکان', subtitle: _about)))
            : AppBar(
          automaticallyImplyLeading: !widget.embedded,
          primary: !widget.embedded,
          toolbarHeight: widget.embedded ? 48 : null,
          title: widget.embedded
              ? const Text(_about,
                  style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: Colors.white70))
              : const ProBarTitle('ڕاپۆرتەکان', subtitle: _about),
          actions: [
            if (_busy)
              const Padding(padding: EdgeInsets.symmetric(horizontal: 14), child: ProBarBusy()),
            IconButton(
              key: const Key('hub-pdf'),
              tooltip: 'ڕاپۆرتی بەڕێوەبەر (PDF)',
              onPressed: _busy ? null : _pdf,
              icon: const Icon(Icons.picture_as_pdf_rounded),
            ),
            IconButton(
              tooltip: 'نوێکردنەوە',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: PreferredSize(
            // لە دەقی گەورەدا شریتەکان بەرزتر دەبن بۆ ئەوەی نووسین نەبڕدرێت
            preferredSize: Size.fromHeight((wide ? 56 : 108) + _extraBar(context) * (wide ? 1 : 2)),
            child: Column(children: [_monthBar(), if (!wide) _chips()]),
          ),
        ),
        body: !wide
            ? _page(wide)
            : Column(children: [
                if (desk) _deskBar(),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _rail(),
                      Expanded(child: _page(wide)),
                    ],
                  ),
                ),
              ]),
      ),
    );
  }

  static const _about = 'چارت، لیست، باج، QR و بەڵگەنامە';

  /// کۆمپیوتەر: مانگ، ماوە و بەراورد لە لایەک، PDF و نوێکردنەوە لە لاکەی تر
  Widget _deskBar() {
    final now = DateTime.now();
    final last = _month.year == now.year && _month.month == now.month;
    Widget step(Key key, String tip, IconData icon, VoidCallback? onTap) =>
        IconButton(key: key, tooltip: tip, onPressed: onTap, icon: Icon(icon, size: 22));
    return Padding(
      padding: const EdgeInsets.fromLTRB(ProDesk.side, 20, ProDesk.side, 0),
      child: Row(children: [
        Container(
          height: 44,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(color: AppColors.line),
          ),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            step(const Key('hub-prev'), 'مانگی پێشوو', Icons.chevron_left_rounded, () => _setMonth(-1)),
            Icon(Icons.calendar_month_rounded, size: 18, color: AppColors.fg(AppColors.brand)),
            const SizedBox(width: 8),
            Text(_period, key: const Key('hub-month'), style: const TextStyle(fontWeight: FontWeight.w800)),
            if (_custom != null)
              IconButton(
                key: const Key('hub-range-clear'),
                tooltip: 'گەڕانەوە بۆ مانگ',
                onPressed: _clearRange,
                icon: Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
              ),
            step(const Key('hub-next'), 'مانگی دواتر', Icons.chevron_right_rounded, last ? null : () => _setMonth(1)),
          ]),
        ),
        const SizedBox(width: 10),
        ProPill(
          inkKey: const Key('hub-range'),
          icon: Icons.date_range_rounded,
          label: 'ماوەی دڵخواز',
          selected: _custom != null,
          onTap: _pickRange,
        ),
        const SizedBox(width: 8),
        ProPill(
          inkKey: const Key('hub-yoy'),
          icon: Icons.compare_rounded,
          label: _yoy ? 'بەراورد: پار' : 'بەراورد: مانگی پێشوو',
          selected: _yoy,
          onTap: _toggleYoy,
        ),
        const Spacer(),
        OutlinedButton.icon(
          key: const Key('hub-pdf'),
          onPressed: _busy ? null : _pdf,
          style: OutlinedButton.styleFrom(
              backgroundColor: AppColors.surface, side: BorderSide(color: AppColors.line)),
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.picture_as_pdf_rounded, size: 19),
          label: const Text('ڕاپۆرتی بەڕێوەبەر'),
        ),
        const SizedBox(width: 6),
        IconButton(
            tooltip: 'نوێکردنەوە', style: ProBar.buttonStyle(), onPressed: _refresh, icon: const Icon(Icons.refresh_rounded)),
      ]),
    );
  }

  Widget _pill({
    required Key key,
    required IconData icon,
    required String text,
    required VoidCallback onTap,
    bool on = false,
  }) => Material(
    color: on ? AppColors.gold : Colors.white.withValues(alpha: .1),
    shape: StadiumBorder(
      side: BorderSide(color: on ? AppColors.gold : Colors.white24),
    ),
    child: InkWell(
      key: key,
      customBorder: const StadiumBorder(),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 17, color: on ? _deep : Colors.white),
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: on ? _deep : Colors.white,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  /// زیادەی بەرزیی شریتەکان لە دەقی گەورەدا
  double _extraBar(BuildContext context) => ((MediaQuery.textScalerOf(context).scale(1) - 1) * 20).clamp(0, 24).toDouble();

  Widget _monthBar() {
    final now = DateTime.now();
    final last = _month.year == now.year && _month.month == now.month;
    return SizedBox(
      height: 52 + _extraBar(context),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(
          children: [
            IconButton(
              key: const Key('hub-prev'),
              tooltip: 'مانگی پێشوو',
              color: Colors.white,
              onPressed: () => _setMonth(-1),
              icon: const Icon(Icons.chevron_left_rounded),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white12,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.calendar_month_rounded,
                    color: Colors.white70,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _period,
                    key: const Key('hub-month'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w900,
                      fontSize: AppText.md,
                    ),
                  ),
                  if (_custom != null) ...[
                    const SizedBox(width: 4),
                    InkWell(
                      key: const Key('hub-range-clear'),
                      onTap: _clearRange,
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white70,
                        size: 18,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            IconButton(
              key: const Key('hub-next'),
              tooltip: 'مانگی دواتر',
              color: Colors.white,
              disabledColor: Colors.white24,
              onPressed: last ? null : () => _setMonth(1),
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            const SizedBox(width: 4),
            _pill(
              key: const Key('hub-range'),
              icon: Icons.date_range_rounded,
              text: 'ماوەی دڵخواز',
              onTap: _pickRange,
              on: _custom != null,
            ),
            const SizedBox(width: 8),
            _pill(
              key: const Key('hub-yoy'),
              icon: Icons.compare_rounded,
              text: _yoy ? 'بەراورد: پار' : 'بەراورد: مانگی پێشوو',
              onTap: _toggleYoy,
              on: _yoy,
            ),
          ],
        ),
      ),
    );
  }

  Widget _chips() => SizedBox(
    height: 52 + _extraBar(context),
    child: ListView(
      key: const Key('hub-chips'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      children: [
        for (final s in hubSections)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: _pill(
              key: Key('hub-sec-${s.name}'),
              icon: _meta[s]!.$1,
              text: _meta[s]!.$2,
              onTap: () => _go(s),
              on: _sec == s,
            ),
          ),
      ],
    ),
  );

  Widget _rail() => Container(
    width: 270,
    margin: const EdgeInsetsDirectional.fromSTEB(ProDesk.side, 16, 0, 20),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in hubSections)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: _sec == s ? _deep : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InkWell(
                key: Key('hub-sec-${s.name}'),
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => _go(s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _meta[s]!.$1,
                        color: _sec == s ? AppColors.gold : AppColors.deepText,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _meta[s]!.$2,
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: _sec == s ? Colors.white : AppColors.ink,
                              ),
                            ),
                            Text(
                              _meta[s]!.$3,
                              style: TextStyle(
                                fontSize: AppText.xs,
                                color: _sec == s
                                    ? Colors.white70
                                    : AppColors.muted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _page(bool wide) {
    final body = switch (_sec) {
      HubSection.overview => _overview(),
      HubSection.people => _people(),
      HubSection.teams => _teams(),
      HubSection.store => _storeSec(),
      HubSection.vehicles => _vehiclesSec(),
      HubSection.complaints => _complaintsSec(),
      HubSection.coverage => _coverageSec(),
      HubSection.cards => _cardsSec(),
    };
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        key: Key('hub-page-${_sec.name}'),
        padding: EdgeInsets.fromLTRB(
          wide ? ProDesk.side : 14,
          wide ? 16 : 14,
          wide ? 16 : 14,
          28,
        ),
        children: [
          Align(
            alignment: AlignmentDirectional.topStart,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: body,
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// تێبینی: بەشی مووچە مانگانەیە، ماوەی دڵخواز تەنها کار لە بەشەکانی تر دەکات
  Widget _monthOnly() => _custom == null
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AttSheetFrame.info(
            'ئەم بەشە مانگانەیە: ${_mName(_month)}. ماوەی دڵخواز بۆ مەخزەن، گاز و کۆڵانە.',
            icon: Icons.info_outline_rounded,
          ),
        );

  // ─── گشتی ───────────────────────────────────────────────────

  List<String> get _attentionLines {
    final docs = _docs.data ?? const <ExpiringDoc>[];
    final expired = docs.where((d) => d.expired).length;
    final cars = _cars.data ?? const <VehicleInfo>[];
    final cov = _cov.data;
    return [
      if (expired > 0) '$expired بەڵگەنامەی کارمەندان بەسەرچووە',
      if (docs.length - expired > 0)
        '${docs.length - expired} بەڵگەنامە لە 30 ڕۆژدا بەسەردەچێت',
      if (cars.any((c) => c.docsWarning))
        '${cars.where((c) => c.docsWarning).length} ئۆتۆمبێل کێشەی بەڵگەنامەی هەیە',
      if (cars.any((c) => c.licenseWarning))
        '${cars.where((c) => c.licenseWarning).length} ئۆتۆمبێل شۆفێر یان مۆڵەتی نییە',
      if (cov != null && cov.days.isNotEmpty && cov.percent < 90)
        'پاککردنەوەی کۆڵانەکان ${cov.percent.round()}٪ ـە',
    ];
  }

  List<Widget> _overview() {
    final pay = _pay[_month];
    final prev = _pay[_cmp]?.data;
    final w = pay?.data?.job('worker');
    final st = _store.data;
    final docs = _docs.data;
    final cars = _cars.data;
    final expired = docs?.where((d) => d.expired).length ?? 0;
    final soon = (docs?.length ?? 0) - expired;
    final carDocs = cars?.where((c) => c.docsWarning).length ?? 0;
    final carLic = cars?.where((c) => c.licenseWarning).length ?? 0;
    final cov = _cov.data;
    return [
      _kpis([
        _Kpi(
          key: const Key('hub-kpi-rate'),
          icon: Icons.how_to_reg_rounded,
          color: AppColors.present,
          label: 'ئامادەبوونی کرێکاران',
          value: _l(pay, () => _pct(_rate(_month, 'worker'))),
          sub: _l(pay, () => '${w?.count ?? 0} کرێکار'),
          delta: _delta(_rate(_month, 'worker'), _rate(_cmp, 'worker')),
          onTap: () => _go(HubSection.people),
        ),
        _Kpi(
          key: const Key('hub-kpi-salary'),
          icon: Icons.payments_rounded,
          color: const Color(0xFF7B3FB5),
          label: 'کۆی مووچە',
          value: _l(pay, () => _money(pay!.data!.salary)),
          sub: _l(pay, () => '${pay!.data!.people} کەس'),
          delta: _delta(pay?.data?.salary, prev?.salary),
          onTap: () => _go(HubSection.people),
        ),
        _Kpi(
          key: const Key('hub-kpi-fuel'),
          icon: Icons.local_gas_station_rounded,
          color: AppColors.warn,
          label: 'گاز',
          value: _l(_store, () => '${_num(st!.fuel)} لیتر'),
          sub: _l(_store, () => '${st!.vehicleCount} ئۆتۆمبێل'),
          delta: _delta(
            st?.fuel,
            st?.prevFuel,
            upIsBad: true,
            label: 'لە ماوەی پێشوو',
          ),
          onTap: () => _go(HubSection.store),
        ),
        _Kpi(
          key: const Key('hub-kpi-store'),
          icon: Icons.outbox_rounded,
          color: AppColors.brand,
          label: 'بەهای دانی مەخزەن',
          value: _l(_store, () => _money(st!.value)),
          sub: _l(_store, () => '${st!.moves} جار • ${st.people} کەس'),
          delta: _delta(
            st?.value,
            st?.prevValue,
            upIsBad: true,
            label: 'لە ماوەی پێشوو',
          ),
          onTap: () => _go(HubSection.store),
        ),
        _Kpi(
          key: const Key('hub-kpi-coverage'),
          icon: Icons.route_rounded,
          color: AppColors.brand,
          label: 'پاککردنەوەی کۆڵان',
          value: _l(
            _cov,
            () => cov!.days.isEmpty ? '—' : '${cov.percent.round()}٪',
          ),
          sub: _l(_cov, () => '${cov!.hoods.length} گەڕەک'),
          onTap: () => _go(HubSection.coverage),
        ),
      ]),
      _noData(),
      _card(
        title: 'پێویستە ئاگادار بیت',
        icon: Icons.notifications_active_rounded,
        child: Column(
          children: [
            _attention(
              Icons.badge_rounded,
              'بەڵگەنامەی کارمەندان',
              _docs.busy
                  ? '…'
                  : expired == 0 && soon == 0
                  ? 'هەمووی باشە'
                  : '$expired بەسەرچووە • $soon نزیکە',
              expired > 0
                  ? attRed
                  : soon > 0
                  ? AppColors.warn
                  : AppColors.present,
              () => _push(
                ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts),
              ),
              key: const Key('hub-att-docs'),
            ),
            _attention(
              Icons.description_rounded,
              'بەڵگەنامەی ئۆتۆمبێلەکان',
              _cars.busy
                  ? '…'
                  : carDocs == 0
                  ? 'هەمووی باشە'
                  : '$carDocs ئۆتۆمبێل کێشەی هەیە',
              carDocs > 0 ? AppColors.warn : AppColors.present,
              () => _go(HubSection.vehicles),
            ),
            _attention(
              Icons.card_membership_rounded,
              'شۆفێر و مۆڵەتی شۆفێری',
              _cars.busy
                  ? '…'
                  : carLic == 0
                  ? 'هەمووی باشە'
                  : '$carLic ئۆتۆمبێل',
              carLic > 0 ? AppColors.warn : AppColors.present,
              () => _go(HubSection.vehicles),
            ),
          ],
        ),
      ),
      _card(
        title: 'مووچە لە 6 مانگی ڕابردوودا',
        icon: Icons.bar_chart_rounded,
        child: _salaryTrend(),
      ),
      _sectionTitle('ڕاپۆرتە سەرەکییەکان'),
      _tiles([
        _tile(
          Icons.picture_as_pdf_rounded,
          'ڕاپۆرتی بەڕێوەبەر (PDF)',
          'هەموو ئەم پەیجە لە یەک PDF دا',
          _pdf,
          key: const Key('hub-pdf-tile'),
        ),
        _tile(
          Icons.insights_rounded,
          'داشبۆردی ئامار',
          'چارتی مووچە و ئامادەبوون، PDF',
          () => _push(const StatsDashboardScreen()),
          key: const Key('hub-open-dashboard'),
        ),
        _tile(
          Icons.how_to_reg_rounded,
          'ڕاپۆرتی ئامادەبوون',
          'ڕۆژ، تیم، کەس و بەکارهێنانی ئەپ',
          _attReport,
          key: const Key('hub-open-attendance'),
        ),
        _tile(
          Icons.gavel_rounded,
          'لێبڕین و ئیزافی',
          'هۆکار، بڕ، کێ داویەتی',
          _adjReport,
        ),
        _tile(
          Icons.groups_rounded,
          'ڕاپۆرتی کارمەندان',
          'ژمارە، ئەکاونت و زانیاریی کەم',
          () => _push(StaffReportScreen(onPerson: _person)),
        ),
        _tile(
          Icons.compare_arrows_rounded,
          'بەراوردی تیمەکان',
          'ئامادەبوون، مووچە و کەرەستە',
          () => _go(HubSection.teams),
        ),
        _tile(
          Icons.inventory_2_rounded,
          'ڕاپۆرتی مەخزەن',
          'کێ چی بردووە، بە چارت',
          () => _push(const StoreReportScreen(initial: ReportSpan.month)),
        ),
        _tile(
          Icons.badge_rounded,
          'بەڵگەنامەی بەسەرچوو',
          'کارمەندان و منداڵەکانیان',
          () => _push(
            ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts),
          ),
        ),
        _tile(
          Icons.table_view_rounded,
          'لیستی کارمەندان (Excel)',
          'ناو، کار، شوێن و ژمارە',
          _staffExcel,
        ),
      ]),
    ];
  }

  // ─── ئامادەبوون، غیاب، مۆڵەت و مووچە ───────────────────────

  List<Widget> _people() {
    final pay = _pay[_month];
    final m = pay?.data;
    final rows = _now;
    final jobs = [
      ('worker', 'کرێکار', Icons.cleaning_services_rounded, AppColors.present),
      (
        'driver',
        'شۆفێر',
        Icons.local_shipping_rounded,
        const Color(0xFF2D6BCF),
      ),
      ('supervisor', 'چاودێر', Icons.verified_user_rounded, AppColors.warn),
      ('staff', 'ئیدارە', Icons.badge_rounded, const Color(0xFF7B3FB5)),
    ];
    final absent = [...rows.where((r) => r.daysAbsent > 0)]
      ..sort((a, b) => b.daysAbsent.compareTo(a.daysAbsent));
    final leave = [...rows.where((r) => r.daysLeave > 0)]
      ..sort((a, b) => b.daysLeave.compareTo(a.daysLeave));
    final ded = [...rows.where((r) => r.deductions > 0)]
      ..sort((a, b) => b.deductions.compareTo(a.deductions));
    final ot = [...rows.where((r) => r.overtime > 0)]
      ..sort((a, b) => b.overtime.compareTo(a.overtime));
    num sum(Iterable<PayrollRow> l, num Function(PayrollRow) f) =>
        l.fold<num>(0, (a, r) => a + f(r));
    final paid = _paid.data;
    final due = rows.where((r) => r.net > 0).toList();
    final unpaid = paid == null
        ? const <PayrollRow>[]
        : [
            for (final r in due)
              if (!paid.contains(r.workerId)) r,
          ];
    final busy = pay == null || pay.busy;

    Widget people(
      List<PayrollRow> l,
      String Function(PayrollRow) v,
      Color c,
      String empty,
    ) => busy
        ? _loading()
        : pay.error != null
        ? _err(pay.error!)
        : l.isEmpty
        ? _ok(empty)
        : Column(
            children: [
              for (final r in l.take(10))
                _personLine(
                  r.workerId,
                  r.name,
                  '${r.title.isEmpty ? jobNames[r.job] ?? r.job : r.title} • ${_teamName(r.team)}',
                  v(r),
                  c,
                ),
            ],
          );

    return [
      _monthOnly(),
      _kpis([
        for (final (k, label, icon, color) in jobs)
          _Kpi(
            key: Key('hub-job-$k'),
            icon: icon,
            color: color,
            label: label,
            value: _l(pay, () => '${m!.job(k).count}'),
            sub: _l(pay, () => 'ئامادەبوون ${_pct(_rate(_month, k))}'),
            delta: _delta(_rate(_month, k), _rate(_cmp, k)),
          ),
        _Kpi(
          icon: Icons.event_busy_rounded,
          color: attRed,
          label: 'کۆی غیاب',
          value: _l(pay, () => '${sum(rows, (r) => r.daysAbsent)} ڕۆژ'),
          sub: _l(pay, () => '${absent.length} کەس'),
        ),
        _Kpi(
          icon: Icons.beach_access_rounded,
          color: AppColors.warn,
          label: 'کۆی مۆڵەت',
          value: _l(pay, () => '${sum(rows, (r) => r.daysLeave)} ڕۆژ'),
          sub: _l(pay, () => '${leave.length} کەس'),
        ),
        _Kpi(
          icon: Icons.money_off_rounded,
          color: attRed,
          label: 'کۆی لێبڕین',
          value: _l(pay, () => _money(sum(rows, (r) => r.deductions))),
          sub: _l(pay, () => '${ded.length} کەس'),
        ),
        _Kpi(
          key: const Key('hub-kpi-paid'),
          icon: Icons.qr_code_scanner_rounded,
          color: AppColors.present,
          label: 'دانی مووچە',
          value: _l(
            _paid,
            () => '${due.length - unpaid.length} / ${due.length}',
          ),
          sub: _l(_paid, () => '${unpaid.length} ماوە'),
          onTap: () => _push(PayoutScreen(month: _month, admin: true)),
        ),
      ]),
      _card(
        title: 'مووچە بەپێی کار',
        icon: Icons.payments_rounded,
        child: busy
            ? _loading()
            : pay.error != null
            ? _err(pay.error!)
            : _Bars(
                key: const Key('hub-salary-by-job'),
                bars: [
                  for (final (k, label, _, color) in jobs)
                    (label, m!.job(k).salary, color),
                ],
                format: _money,
              ),
      ),
      _two(
        _card(
          key: const Key('hub-absent'),
          title: 'زۆرترین غیاب',
          icon: Icons.event_busy_rounded,
          excel: (
            'زۆرترین غیاب',
            ['ناو', 'تیم', 'غیاب', 'لێبڕین'],
            [
              for (final r in absent)
                [r.name, _teamName(r.team), r.daysAbsent, r.deductions],
            ],
          ),
          child: people(
            absent,
            (r) => '${r.daysAbsent} ڕۆژ',
            attRed,
            'هیچ کەسێک غیابی نییە',
          ),
        ),
        _card(
          title: 'زۆرترین مۆڵەت',
          icon: Icons.beach_access_rounded,
          excel: (
            'مۆڵەتەکان',
            ['ناو', 'تیم', 'ڕۆژی مۆڵەت'],
            [
              for (final r in leave) [r.name, _teamName(r.team), r.daysLeave],
            ],
          ),
          child: people(
            leave,
            (r) => '${r.daysLeave} ڕۆژ',
            AppColors.warn,
            'هیچ مۆڵەتێک نییە',
          ),
        ),
      ),
      _two(
        _card(
          title: 'زۆرترین لێبڕین',
          icon: Icons.money_off_rounded,
          excel: (
            'لێبڕینەکان',
            ['ناو', 'تیم', 'لێبڕین', 'تێبینی'],
            [
              for (final r in ded)
                [r.name, _teamName(r.team), r.deductions, r.notes],
            ],
          ),
          child: people(
            ded,
            (r) => _money(r.deductions),
            attRed,
            'هیچ لێبڕینێک نییە',
          ),
        ),
        _card(
          title: 'زۆرترین ئیزافی',
          icon: Icons.more_time_rounded,
          excel: (
            'ئیزافی',
            ['ناو', 'تیم', 'ڕۆژی ئیزافی', 'بڕ'],
            [
              for (final r in ot)
                [r.name, _teamName(r.team), r.overtimeDays, r.overtime],
            ],
          ),
          child: people(
            ot,
            (r) => _money(r.overtime),
            AppColors.brand,
            'هیچ ئیزافییەک نییە',
          ),
        ),
      ),
      _card(
        key: const Key('hub-unpaid'),
        title: 'مووچەیان وەرنەگرتووە',
        icon: Icons.hourglass_bottom_rounded,
        excel: (
          'مووچەی وەرنەگیراو',
          ['ناو', 'تیم', 'مووچە'],
          [
            for (final r in unpaid) [r.name, _teamName(r.team), r.net],
          ],
        ),
        trailing: TextButton(
          onPressed: () => _push(PayoutScreen(month: _month, admin: true)),
          child: const Text('دانی مووچە'),
        ),
        child: _paid.busy || busy
            ? _loading()
            : _paid.error != null
            ? _err(_paid.error!)
            : unpaid.isEmpty
            ? _ok(
                due.isEmpty
                    ? 'هێشتا مووچەی ئەم مانگە دیاری نەکراوە'
                    : 'هەموو کەس مووچەکەی وەرگرتووە',
              )
            : Column(
                children: [
                  Text(
                    'کۆی پارەی ماوە: ${_money(sum(unpaid, (r) => r.net))}',
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 6),
                  for (final r in unpaid.take(10))
                    _personLine(
                      r.workerId,
                      r.name,
                      _teamName(r.team),
                      _money(r.net),
                      AppColors.warn,
                    ),
                  if (unpaid.length > 10)
                    Text(
                      '+ ${unpaid.length - 10} کەسی تر (لە Excel دا)',
                      style: TextStyle(color: AppColors.muted),
                    ),
                ],
              ),
      ),
      _card(
        title: 'مووچە لە 6 مانگی ڕابردوودا',
        icon: Icons.show_chart_rounded,
        child: _salaryTrend(),
      ),
      _sectionTitle('ڕاپۆرت و فایل'),
      _tiles([
        _tile(
          Icons.how_to_reg_rounded,
          'ڕاپۆرتی ئامادەبوون',
          'هەفتە، مانگ، ساڵ یان ماوەی دڵخواز',
          _attReport,
          key: const Key('hub-people-attendance'),
        ),
        _tile(
          Icons.gavel_rounded,
          'لێبڕین و ئیزافی',
          'هۆکار، بڕ، کێ داویەتی',
          _adjReport,
          key: const Key('hub-people-adjust'),
        ),
        _tile(
          Icons.groups_rounded,
          'ڕاپۆرتی کارمەندان',
          'ژمارە، ئەکاونت و زانیاریی کەم',
          () => _push(StaffReportScreen(onPerson: _person)),
          key: const Key('hub-people-staff'),
        ),
        _tile(
          Icons.assignment_ind_rounded,
          'ڕاپۆرتی چاودێران',
          'ناردنی لیست لە کاتی خۆیدا',
          () => _push(SupervisorReportScreen(initialMonth: _month)),
        ),
        _tile(
          Icons.insights_rounded,
          'داشبۆردی ئامار',
          'بەراوردی مانگەکان، PDF',
          () => _push(const StatsDashboardScreen()),
        ),
        _tile(
          Icons.receipt_long_rounded,
          'ڕاپۆرتی مانگ',
          'لیستی مووچە، ئامادەبوون (Excel/PDF)',
          () => _tab(ReportsHubScreen.tabReport),
        ),
        _tile(
          Icons.qr_code_scanner_rounded,
          'دانی مووچە',
          'کێ وەریگرتووە، کێ ماوە',
          () => _push(PayoutScreen(month: _month, admin: true)),
        ),
        _tile(
          Icons.table_view_rounded,
          'لیستی کارمەندان (Excel)',
          'هەموو ستاف بە ڕیزبەندی',
          _staffExcel,
        ),
        _tile(
          Icons.history_rounded,
          'مێژووی گۆڕانکارییەکان',
          'کێ چی گۆڕیوە',
          () => _push(const AuditScreen()),
        ),
      ]),
    ];
  }

  // ─── بەراوردی تیمەکان ──────────────────────────────────────

  List<Widget> _teams() {
    final pay = _pay[_month];
    final rows = _teamRows;
    final busy = pay == null || pay.busy;
    const h = TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm);
    return [
      _monthOnly(),
      _card(
        title: 'ڕێژەی ئامادەبوون بەپێی تیم',
        icon: Icons.bar_chart_rounded,
        child: busy
            ? _loading()
            : _Bars(
                key: const Key('hub-team-chart'),
                bars: [
                  for (final t in rows)
                    (
                      t.name,
                      ((t.rate ?? 0) * 100).round(),
                      (t.rate ?? 0) >= .9
                          ? AppColors.present
                          : (t.rate ?? 0) >= .75
                          ? AppColors.warn
                          : attRed,
                    ),
                ],
                format: (n) => '$n٪',
              ),
      ),
      _card(
        key: const Key('hub-teams-table'),
        title: 'خشتەی بەراورد',
        icon: Icons.table_chart_rounded,
        excel: (
          'بەراوردی تیمەکان',
          [
            'تیم',
            'کەس',
            'ئامادەبوون٪',
            'غیاب',
            'مۆڵەت',
            'لێبڕین',
            'ئیزافی',
            'مووچە',
            'کەرەستە',
          ],
          [
            for (final t in rows)
              [
                t.name,
                t.people.length,
                ((t.rate ?? 0) * 100).round(),
                t.absent,
                t.leave,
                t.deductions,
                t.overtime,
                t.salary,
                t.store,
              ],
          ],
        ),
        child: busy
            ? _loading()
            : pay.error != null
            ? _err(pay.error!)
            : rows.isEmpty
            ? _ok('هیچ زانیارییەک بۆ ئەم مانگە نییە')
            : SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: DataTable(
                  headingRowHeight: 38,
                  columnSpacing: 20,
                  columns: const [
                    DataColumn(label: Text('تیم', style: h)),
                    DataColumn(label: Text('کەس', style: h), numeric: true),
                    DataColumn(
                      label: Text('ئامادەبوون', style: h),
                      numeric: true,
                    ),
                    DataColumn(label: Text('غیاب', style: h), numeric: true),
                    DataColumn(label: Text('مۆڵەت', style: h), numeric: true),
                    DataColumn(label: Text('لێبڕین', style: h), numeric: true),
                    DataColumn(label: Text('ئیزافی', style: h), numeric: true),
                    DataColumn(label: Text('کەرەستە', style: h), numeric: true),
                  ],
                  rows: [
                    for (final t in rows)
                      DataRow(
                        cells: [
                          DataCell(
                            Text(
                              t.name,
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          DataCell(Text('${t.people.length}')),
                          DataCell(
                            Text(
                              _pct(t.rate),
                              style: TextStyle(
                                fontWeight: FontWeight.w900,
                                color: (t.rate ?? 0) >= .9
                                    ? AppColors.present
                                    : (t.rate ?? 0) >= .75
                                    ? AppColors.warn
                                    : attRed,
                              ),
                            ),
                          ),
                          DataCell(Text('${t.absent}')),
                          DataCell(Text('${t.leave}')),
                          DataCell(Text(_money(t.deductions))),
                          DataCell(Text(_money(t.overtime))),
                          DataCell(Text(_money(t.store))),
                        ],
                      ),
                  ],
                ),
              ),
      ),
      if (rows.length >= 2 && !busy)
        _two(
          _card(
            title: 'باشترین تیم',
            icon: Icons.emoji_events_rounded,
            child: _line(
              Icons.emoji_events_rounded,
              rows.first.name,
              'ئامادەبوون ${_pct(rows.first.rate)} • غیاب ${rows.first.absent} ڕۆژ',
              AppColors.present,
            ),
          ),
          _card(
            title: 'پێویستی بە سەرنجە',
            icon: Icons.priority_high_rounded,
            child: _line(
              Icons.priority_high_rounded,
              rows.last.name,
              'ئامادەبوون ${_pct(rows.last.rate)} • غیاب ${rows.last.absent} ڕۆژ',
              attRed,
            ),
          ),
        ),
    ];
  }

  // ─── مەخزەن ──────────────────────────────────────────────────

  List<Widget> _storeSec() {
    final st = _store.data;
    final byBucket = <DateTime, num>{};
    for (final p in st?.series ?? const <RPoint>[]) {
      byBucket[p.b] = (byBucket[p.b] ?? 0) + p.value;
    }
    final items = [...?st?.items.where((i) => !i.fuel && i.given > 0)]
      ..sort((a, b) => b.given.compareTo(a.given));
    final workers = [...?st?.workers];
    // گۆڕینی کەرەستە پێش کاتی خۆی (شکاو/ون): کێ و چی
    final early = <(RWorker, RLine)>[
      for (final w in workers)
        for (final l in w.items)
          if (l.replaced > 0) (w, l),
    ]..sort((a, b) => b.$2.replaced.compareTo(a.$2.replaced));
    return [
      _kpis([
        _Kpi(
          icon: Icons.outbox_rounded,
          color: AppColors.brand,
          label: 'بەهای دراو',
          value: _l(_store, () => _money(st!.value)),
          sub: _l(_store, () => '${st!.moves} جار'),
          delta: _delta(
            st?.value,
            st?.prevValue,
            upIsBad: true,
            label: 'لە ماوەی پێشوو',
          ),
        ),
        _Kpi(
          icon: Icons.local_gas_station_rounded,
          color: AppColors.warn,
          label: 'گاز',
          value: _l(_store, () => '${_num(st!.fuel)} لیتر'),
          sub: _l(_store, () => '${st!.vehicleCount} ئۆتۆمبێل'),
          delta: _delta(
            st?.fuel,
            st?.prevFuel,
            upIsBad: true,
            label: 'لە ماوەی پێشوو',
          ),
        ),
        _Kpi(
          icon: Icons.inventory_2_rounded,
          color: const Color(0xFF2D6BCF),
          label: 'کەرەستەی دراو',
          value: _l(_store, () => _num(st!.itemsQty)),
          sub: _l(_store, () => '${st!.people} کەس'),
          delta: _delta(
            st?.itemsQty,
            st?.prevItems,
            upIsBad: true,
            label: 'لە ماوەی پێشوو',
          ),
        ),
        _Kpi(
          key: const Key('hub-kpi-replaced'),
          icon: Icons.autorenew_rounded,
          color: attRed,
          label: 'گۆڕینی پێش کات',
          value: _l(_store, () => '${st!.replaced}'),
          sub: const Text('شکاو یان ون'),
        ),
      ]),
      _card(
        title: 'بەهای دان بە ڕۆژ',
        icon: Icons.bar_chart_rounded,
        child: _store.busy
            ? _loading()
            : _store.error != null
            ? _err(_store.error!)
            : _Bars(
                key: const Key('hub-store-chart'),
                bars: [
                  for (final b in st!.buckets)
                    (st.bucketLabel(b), byBucket[b] ?? 0, AppColors.brand),
                ],
                format: _money,
                dense: true,
              ),
      ),
      _two(
        _card(
          title: 'زۆرترین کەرەستەی دراو',
          icon: Icons.leaderboard_rounded,
          excel: (
            'کەرەستەی دراو',
            ['کەرەستە', 'دراو', 'گەڕاوە', 'هاتوو', 'یەکە', 'بەها'],
            [
              for (final i in items)
                [i.name, i.given, i.returned, i.received, i.unit, i.value],
            ],
          ),
          child: _store.busy
              ? _loading()
              : _rank([
                  for (final i in items.take(8))
                    (i.name, i.given, '${_num(i.given)} ${i.unit}'),
                ]),
        ),
        _card(
          title: 'زۆرترین وەرگر',
          icon: Icons.person_search_rounded,
          excel: (
            'وەرگرەکان',
            ['ناو', 'تیم', 'جار', 'بەها'],
            [
              for (final w in workers)
                [w.name, _teamName(w.team), w.moves, w.value],
            ],
          ),
          child: _store.busy
              ? _loading()
              : _rank([
                  for (final w in workers.take(8))
                    (w.name, w.value, _money(w.value)),
                ], onTap: (i) => _person(workers[i].id, workers[i].name)),
        ),
      ),
      _card(
        key: const Key('hub-early'),
        title: 'گۆڕینی کەرەستە پێش کاتی خۆی',
        icon: Icons.autorenew_rounded,
        excel: (
          'گۆڕینی پێش کات',
          ['ناو', 'تیم', 'کەرەستە', 'ژمارە'],
          [
            for (final (w, l) in early)
              [w.name, _teamName(w.team), l.item, l.replaced],
          ],
        ),
        child: _store.busy
            ? _loading()
            : early.isEmpty
            ? _ok('کەس پێش کاتی خۆی داوای کەرەستەی نوێی نەکردووە')
            : Column(
                children: [
                  Text(
                    'ئەمانە پێش تەواوبوونی ماوەی بەکارهێنان کەرەستەی نوێیان وەرگرتووە (شکاو یان ون):',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: AppText.sm,
                    ),
                  ),
                  const SizedBox(height: 6),
                  for (final (w, l) in early.take(10))
                    _personLine(
                      w.id,
                      w.name,
                      '${_teamName(w.team)} • ${l.item}',
                      '${_num(l.replaced)} جار',
                      attRed,
                    ),
                ],
              ),
      ),
      _sectionTitle('ڕاپۆرتی ورد'),
      _tiles([
        for (final (s, t) in [
          (ReportSpan.week, 'ئەم هەفتەیە'),
          (ReportSpan.month, 'ئەم مانگە'),
          (ReportSpan.year, 'ئەمساڵ'),
        ])
          _tile(
            Icons.insights_rounded,
            'ڕاپۆرتی مەخزەن: $t',
            'چارت، کێ چی بردووە، ئۆتۆمبێل و شۆفێر',
            () => _push(StoreReportScreen(initial: s)),
          ),
        _tile(
          Icons.groups_rounded,
          'بە کۆمەڵ لای چاودێران',
          'چی دراوە، چی دابەش کراوە، چی ماوە',
          () => _push(const StoreLotsScreen(keeper: true)),
        ),
      ]),
    ];
  }

  // ─── ئۆتۆمبێل و وەرشە ───────────────────────────────────────

  List<Widget> _vehiclesSec() {
    final cars = _cars.data ?? const <VehicleInfo>[];
    final active = cars.where((c) => c.active).toList();
    final stopped = active.where((c) => c.stopped).length;
    final docs = active.where((c) => c.docsWarning).toList();
    final lic = active.where((c) => c.licenseWarning).toList();
    final fuel = [...?_store.data?.vehicles]
      ..sort((a, b) => b.fuel.compareTo(a.fuel));
    final per = [
      for (final v in fuel)
        if (v.per100 != null) v,
    ]..sort((a, b) => b.per100!.compareTo(a.per100!));
    final ws = [...?_ws.data]..sort((a, b) => b.all.compareTo(a.all));
    final costs = [for (final v in ws) v.all]..sort();
    final median = costs.isEmpty ? 0 : costs[costs.length ~/ 2];
    final down = ws.fold<int>(0, (a, v) => a + v.downDays);
    final rep = _rep.data ?? const <RepeatRepair>[];
    return [
      _kpis([
        _Kpi(
          icon: Icons.local_shipping_rounded,
          color: AppColors.brand,
          label: 'ئۆتۆمبێلی چالاک',
          value: _l(_cars, () => '${active.length}'),
          sub: _l(_cars, () => '$stopped وەستاوە'),
        ),
        _Kpi(
          icon: Icons.build_rounded,
          color: const Color(0xFF7B3FB5),
          label: 'تێچووی وەرشە',
          value: _l(_ws, () => _money(ws.fold<num>(0, (a, v) => a + v.total))),
          sub: _l(
            _ws,
            () => '${ws.fold<int>(0, (a, v) => a + v.repairs)} چاککردنەوە',
          ),
        ),
        _Kpi(
          key: const Key('hub-kpi-down'),
          icon: Icons.car_crash_rounded,
          color: attRed,
          label: 'ڕۆژی وەستان',
          value: _l(_ws, () => '$down ڕۆژ'),
          sub: _l(_rep, () => '${rep.length} چاککردنەوەی دووبارە'),
        ),
        _Kpi(
          icon: Icons.description_rounded,
          color: docs.isEmpty && lic.isEmpty
              ? AppColors.present
              : AppColors.warn,
          label: 'کێشەی بەڵگەنامە / شۆفێر',
          value: _l(_cars, () => '${docs.length} / ${lic.length}'),
          sub: _l(
            _cars,
            () =>
                docs.isEmpty && lic.isEmpty ? 'هەمووی باشە' : 'بڕوانە خوارەوە',
          ),
        ),
      ]),
      _card(
        title: 'گاز بەپێی ئۆتۆمبێل',
        icon: Icons.local_gas_station_rounded,
        excel: (
          'گازی ئۆتۆمبێلەکان',
          ['ئۆتۆمبێل', 'شۆفێر', 'لیتر', 'کم', 'لیتر/100کم', 'بەها'],
          [
            for (final v in fuel)
              [
                v.name,
                v.driver ?? '',
                v.fuel,
                v.km,
                v.per100?.toStringAsFixed(1) ?? '',
                v.fuelValue,
              ],
          ],
        ),
        child: _store.busy
            ? _loading()
            : _store.error != null
            ? _err(_store.error!)
            : _Bars(
                key: const Key('hub-fuel-chart'),
                bars: [
                  for (final v in fuel.take(12))
                    (v.name, v.fuel, AppColors.warn),
                ],
                format: (n) => '${_num(n)} ل',
              ),
      ),
      _card(
        key: const Key('hub-workshop'),
        title: 'تێچووی هەر ئۆتۆمبێلێک (وەرشە + گاز)',
        icon: Icons.car_repair_rounded,
        excel: (
          'تێچووی ئۆتۆمبێلەکان',
          [
            'ئۆتۆمبێل',
            'چاککردنەوە',
            'پارچە',
            'دەستکار',
            'گاز',
            'کۆ',
            'ڕۆژی وەستان',
            'دووبارە',
            'دینار/کم',
          ],
          [
            for (final v in ws)
              [
                v.vehicle,
                v.repairs,
                v.parts,
                v.labor,
                v.fuelCost,
                v.all,
                v.downDays,
                v.repeats,
                v.perKm ?? '',
              ],
          ],
        ),
        child: _ws.busy
            ? _loading()
            : _ws.error != null
            ? _err(_ws.error!)
            : ws.isEmpty
            ? _ok('هیچ تێچوویەک لەم ماوەیەدا نییە')
            : Column(
                children: [
                  for (final v in ws.take(12))
                    _line(
                      Icons.local_shipping_rounded,
                      '${v.vehicle} • ${_money(v.all)}',
                      [
                        '${v.repairs} چاککردنەوە',
                        if (v.downDays > 0) '${v.downDays} ڕۆژ وەستاو',
                        if (v.repeats > 0) '${v.repeats} دووبارە',
                        if (v.perKm != null) '${_num(v.perKm!)} د/کم',
                        if (median > 0 && v.all > median * 2)
                          '⚠ زۆر لە ئاسایی زیاترە',
                      ].join(' • '),
                      median > 0 && v.all > median * 2
                          ? attRed
                          : AppColors.brand,
                    ),
                ],
              ),
      ),
      _two(
        _card(
          title: 'لیتر بۆ هەر 100 کم',
          icon: Icons.speed_rounded,
          child: _store.busy
              ? _loading()
              : _rank([
                  for (final v in per.take(8))
                    (v.name, v.per100!, '${v.per100!.toStringAsFixed(1)} ل'),
                ], empty: 'کیلۆمەتر تۆمار نەکراوە'),
        ),
        _card(
          title: 'چاککردنەوەی دووبارە (90 ڕۆژ)',
          icon: Icons.replay_rounded,
          excel: (
            'چاککردنەوەی دووبارە',
            ['ئۆتۆمبێل', 'چاککردنەوە', 'بەروار', 'پێشووتر', 'ماوە (ڕۆژ)'],
            [
              for (final r in rep)
                [
                  r.vehicle,
                  r.title,
                  '${r.date.day}/${r.date.month}/${r.date.year}',
                  r.prevTitle,
                  r.gap,
                ],
            ],
          ),
          child: _rep.busy
              ? _loading()
              : rep.isEmpty
              ? _ok('هیچ چاککردنەوەیەکی دووبارە نییە')
              : Column(
                  children: [
                    for (final r in rep.take(8))
                      _line(
                        Icons.replay_rounded,
                        '${r.vehicle} • ${r.title}',
                        'دوای ${r.gap} ڕۆژ لە «${r.prevTitle}»',
                        AppColors.warn,
                      ),
                  ],
                ),
        ),
      ),
      _card(
        title: 'بەڵگەنامە و شۆفێر',
        icon: Icons.warning_amber_rounded,
        excel: (
          'کێشەی ئۆتۆمبێلەکان',
          ['ئۆتۆمبێل', 'ژمارە', 'بەڵگەنامە', 'شۆفێر'],
          [
            for (final c in {...docs, ...lic})
              [
                c.name,
                c.plate ?? '',
                c.docsWarning ? 'کێشەی هەیە' : '',
                c.licenseWarning
                    ? (c.driverId == null ? 'شۆفێری نییە' : 'مۆڵەت')
                    : '',
              ],
          ],
        ),
        child: _cars.busy
            ? _loading()
            : _cars.error != null
            ? _err(_cars.error!)
            : docs.isEmpty && lic.isEmpty
            ? _ok('هەموو ئۆتۆمبێلەکان بەڵگەنامە و شۆفێریان تەواوە')
            : Column(
                children: [
                  for (final c in {...docs, ...lic}.take(10))
                    _line(
                      Icons.local_shipping_rounded,
                      c.plate == null || c.plate!.isEmpty
                          ? c.name
                          : '${c.name} • ${c.plate}',
                      [
                        if (c.docsWarning) 'بەڵگەنامە',
                        if (c.licenseWarning)
                          c.driverId == null ? 'شۆفێری نییە' : 'مۆڵەتی شۆفێر',
                      ].join(' • '),
                      AppColors.warn,
                    ),
                ],
              ),
      ),
      _sectionTitle('ڕاپۆرت و چاپ'),
      _tiles([
        _tile(
          Icons.qr_code_2_rounded,
          'ستیکەری QR ـی ئۆتۆمبێلەکان',
          'PDF بۆ چاپ، بۆ سکانی گاز',
          _stickers,
          key: const Key('hub-stickers'),
        ),
        _tile(
          Icons.local_shipping_rounded,
          'ئۆتۆمبێلەکان',
          'پڕۆفایل، بەڵگەنامە، تێچوو و بەراورد',
          () => _tab(ReportsHubScreen.tabVehicles),
        ),
        _tile(
          Icons.route_rounded,
          'جووڵەی ئۆتۆمبێل',
          'کیلۆمەتر، ڕۆژی کار و وەستان',
          () => _push(FleetReportScreen(initial: _range)),
          key: const Key('hub-fleet'),
        ),
        _tile(
          Icons.swap_horiz_rounded,
          'گۆڕینی ئۆتۆمبێل',
          'کێ ئۆتۆمبێلی گۆڕیوە و بۆچی',
          () => _push(const VehicleSwapsScreen()),
        ),
        _tile(
          Icons.local_gas_station_rounded,
          'ڕاپۆرتی گاز',
          'هەر ئۆتۆمبێل و شۆفێرێک، گازی پێویست و بەراورد',
          () => _push(const FuelReportScreen()),
        ),
        _tile(
          Icons.build_circle_rounded,
          'ڕاپۆرتی وەرشە',
          'تێچوو، پارچە، وەستا و چاککردنەوەی کراوە',
          () => _push(const WorkshopReportScreen()),
        ),
      ]),
    ];
  }

  // ─── سکاڵاکان ───────────────────────────────────────────────

  List<Widget> _complaintsSec() {
    final l = _compIn;
    final open = l.where((c) => c.open).toList()
      ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
    final done = l.where((c) => !c.open && c.took != null).toList();
    final avgH = done.isEmpty
        ? null
        : done.fold<int>(0, (a, c) => a + c.took!.inMinutes) / done.length / 60;
    final byArea = <String, (int, int)>{};
    for (final c in l) {
      final a = c.area.trim().isEmpty ? 'نەزانراو' : c.area.trim();
      final o = byArea[a] ?? (0, 0);
      byArea[a] = (o.$1 + 1, o.$2 + (c.open ? 1 : 0));
    }
    final areas = byArea.entries.toList()
      ..sort((a, b) => b.value.$1.compareTo(a.value.$1));
    final r = _range;
    final perDay = <DateTime, int>{};
    for (final c in l) {
      final d = DateTime(c.createdAt.year, c.createdAt.month, c.createdAt.day);
      perDay[d] = (perDay[d] ?? 0) + 1;
    }
    final days = [
      for (
        var d = r.from;
        !d.isAfter(r.to);
        d = DateTime(d.year, d.month, d.day + 1)
      )
        d,
    ];
    String took(Duration d) =>
        d.inHours < 24 ? '${d.inHours} کاتژمێر' : '${d.inDays} ڕۆژ';
    return [
      _kpis([
        _Kpi(
          icon: Icons.campaign_rounded,
          color: AppColors.brand,
          label: 'کۆی سکاڵا',
          value: _l(_comp, () => '${l.length}'),
          sub: Text(_period),
        ),
        _Kpi(
          key: const Key('hub-kpi-open'),
          icon: Icons.pending_actions_rounded,
          color: open.isEmpty ? AppColors.present : attRed,
          label: 'چارەسەر نەکراو',
          value: _l(_comp, () => '${open.length}'),
          sub: _l(
            _comp,
            () => open.isEmpty
                ? 'هەمووی چارەسەر کراوە'
                : 'کۆنترین: ${took(DateTime.now().difference(open.first.createdAt))}',
          ),
        ),
        _Kpi(
          icon: Icons.task_alt_rounded,
          color: AppColors.present,
          label: 'چارەسەر کراو',
          value: _l(_comp, () => '${l.length - open.length}'),
          sub: _l(
            _comp,
            () => l.isEmpty
                ? '—'
                : '${((l.length - open.length) / l.length * 100).round()}٪',
          ),
        ),
        _Kpi(
          key: const Key('hub-kpi-took'),
          icon: Icons.timer_rounded,
          color: AppColors.warn,
          label: 'ناوەندی ماوەی چارەسەر',
          value: _l(
            _comp,
            () => avgH == null
                ? '—'
                : avgH < 24
                ? '${avgH.round()} کاتژمێر'
                : '${(avgH / 24).toStringAsFixed(1)} ڕۆژ',
          ),
          sub: const Text('لە سکاڵاوە تا چارەسەر'),
        ),
      ]),
      _card(
        title: 'سکاڵا بە ڕۆژ',
        icon: Icons.bar_chart_rounded,
        child: _comp.busy
            ? _loading()
            : _comp.error != null
            ? _err(_comp.error!)
            : _Bars(
                key: const Key('hub-complaints-chart'),
                bars: [
                  for (final d in days) ('${d.day}', perDay[d] ?? 0, attRed),
                ],
                format: (n) => '$n',
                dense: true,
              ),
      ),
      _two(
        _card(
          key: const Key('hub-areas'),
          title: 'سکاڵا بەپێی گەڕەک',
          icon: Icons.location_city_rounded,
          excel: (
            'سکاڵا بەپێی گەڕەک',
            ['گەڕەک', 'کۆ', 'چارەسەر نەکراو'],
            [
              for (final e in areas) [e.key, e.value.$1, e.value.$2],
            ],
          ),
          child: _comp.busy
              ? _loading()
              : _rank([
                  for (final e in areas.take(10))
                    (
                      e.key,
                      e.value.$1,
                      '${e.value.$1}${e.value.$2 > 0 ? ' (${e.value.$2} کراوە)' : ''}',
                    ),
                ], empty: 'هیچ سکاڵایەک نییە'),
        ),
        _card(
          title: 'چارەسەر نەکراوەکان',
          icon: Icons.pending_actions_rounded,
          excel: (
            'سکاڵای چارەسەرنەکراو',
            ['بەروار', 'گەڕەک', 'سکاڵا', 'تیم'],
            [
              for (final c in open)
                [
                  '${c.createdAt.year}/${c.createdAt.month}/${c.createdAt.day}',
                  c.area,
                  c.description,
                  _teamName(c.team ?? ''),
                ],
            ],
          ),
          trailing: TextButton(
            onPressed: () => _tab(ReportsHubScreen.tabComplaints),
            child: const Text('هەمووی'),
          ),
          child: _comp.busy
              ? _loading()
              : open.isEmpty
              ? _ok('هیچ سکاڵایەکی کراوە نییە')
              : Column(
                  children: [
                    for (final c in open.take(8))
                      _line(
                        Icons.campaign_rounded,
                        c.area,
                        '${c.description.isEmpty ? 'بێ وەسف' : c.description} • ${took(DateTime.now().difference(c.createdAt))}',
                        attRed,
                      ),
                  ],
                ),
        ),
      ),
    ];
  }

  // ─── پاککردنەوەی کۆڵانەکان ─────────────────────────────────

  List<Widget> _coverageSec() {
    final h = _cov.data;
    final hoods = h?.hoods ?? const <(String, double, int, List<int>)>[];
    final daily = h?.daily ?? const <(DateTime, double)>[];
    final repeat = h?.repeat ?? const <(int, String, int)>[];
    return [
      _kpis([
        _Kpi(
          key: const Key('hub-kpi-cov'),
          icon: Icons.route_rounded,
          color: AppColors.brand,
          label: 'ڕێژەی پاککردنەوە',
          value: _l(
            _cov,
            () => h!.days.isEmpty ? '—' : '${h.percent.round()}٪',
          ),
          sub: _l(_cov, () => '${daily.length} ڕۆژ'),
        ),
        _Kpi(
          icon: Icons.location_city_rounded,
          color: AppColors.warn,
          label: 'گەڕەکی خوار 90٪',
          value: _l(_cov, () => '${hoods.where((x) => x.$2 < 90).length}'),
          sub: _l(_cov, () => 'لە ${hoods.length} گەڕەک'),
        ),
        _Kpi(
          icon: Icons.wrong_location_rounded,
          color: attRed,
          label: 'کۆڵانی دووبارە هەڵنەگیراو',
          value: _l(_cov, () => '${repeat.where((x) => x.$3 >= 3).length}'),
          sub: const Text('3 جار یان زیاتر'),
        ),
      ]),
      _card(
        title: 'ڕێژەی هەر ڕۆژێک',
        icon: Icons.show_chart_rounded,
        child: _cov.busy
            ? _loading()
            : _cov.error != null
            ? _err(_cov.error!)
            : _Bars(
                key: const Key('hub-cov-chart'),
                bars: [
                  for (final (d, p) in daily)
                    (
                      '${d.day}',
                      p.round(),
                      p >= 90
                          ? AppColors.present
                          : p >= 75
                          ? AppColors.warn
                          : attRed,
                    ),
                ],
                format: (n) => '$n٪',
                dense: true,
              ),
      ),
      _card(
        key: const Key('hub-hoods'),
        title: 'گەڕەکەکان (خراپترین لە سەرەوە)',
        icon: Icons.location_city_rounded,
        excel: (
          'پاککردنەوەی گەڕەکەکان',
          ['گەڕەک', 'ڕێژە٪', 'ڕۆژ'],
          [
            for (final x in hoods) [x.$1, x.$2.round(), x.$3],
          ],
        ),
        child: _cov.busy
            ? _loading()
            : hoods.isEmpty
            ? _ok('هیچ زانیارییەکی کۆڵان بۆ ئەم ماوەیە نییە')
            : Column(
                children: [
                  for (final x in hoods.take(15))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  x.$1,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Text(
                                '${x.$2.round()}٪',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: x.$2 >= 90
                                      ? AppColors.present
                                      : x.$2 >= 75
                                      ? AppColors.warn
                                      : attRed,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(99),
                            child: LinearProgressIndicator(
                              value: x.$2 / 100,
                              minHeight: 7,
                              color: x.$2 >= 90
                                  ? AppColors.present
                                  : x.$2 >= 75
                                  ? AppColors.warn
                                  : attRed,
                              backgroundColor: AppColors.wash,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
      ),
      _sectionTitle('ڕاپۆرتی ورد'),
      _tiles([
        _tile(
          Icons.map_rounded,
          'کۆڵانە هەڵنەگیراوەکان',
          'لەسەر نەخشە، بەپێی ڕۆژ و شەفت',
          () => _push(const MissingStreetsScreen()),
        ),
      ]),
    ];
  }

  // ─── باج، QR و بەڵگەنامە ────────────────────────────────────

  List<Widget> _cardsSec() {
    final docs = _docs.data ?? const <ExpiringDoc>[];
    final expired = docs.where((d) => d.expired).toList();
    return [
      _kpis([
        _Kpi(
          icon: Icons.error_rounded,
          color: expired.isEmpty ? AppColors.present : attRed,
          label: 'بەڵگەنامەی بەسەرچوو',
          value: _l(_docs, () => '${expired.length}'),
          sub: const Text('کارمەندان'),
          onTap: () => _push(
            ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts),
          ),
        ),
        _Kpi(
          icon: Icons.schedule_rounded,
          color: AppColors.warn,
          label: 'لە 30 ڕۆژدا',
          value: _l(_docs, () => '${docs.length - expired.length}'),
          sub: const Text('بەسەردەچێت'),
          onTap: () => _push(
            ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts),
          ),
        ),
        _Kpi(
          icon: Icons.description_rounded,
          color: AppColors.brand,
          label: 'بەڵگەنامەی ئۆتۆمبێل',
          value: _l(
            _cars,
            () => '${_cars.data!.where((c) => c.docsWarning).length}',
          ),
          sub: const Text('کێشەی هەیە'),
          onTap: () => _go(HubSection.vehicles),
        ),
      ]),
      _sectionTitle('باج و QR'),
      _tiles([
        _tile(
          Icons.badge_rounded,
          'باجی کرێکاران',
          '9 باج لە پەڕەیەکی A4، بە وێنە و QR',
          () => _tab(ReportsHubScreen.tabAccounts),
          key: const Key('hub-badges'),
        ),
        _tile(
          Icons.qr_code_2_rounded,
          'کارتی QR ـی چوونەژوورەوە',
          'بۆ تیمێک یان ستافی ئیدارە',
          () => _tab(ReportsHubScreen.tabAccounts),
        ),
        _tile(
          Icons.qr_code_rounded,
          'ستیکەری QR ـی ئۆتۆمبێل',
          'PDF بۆ چاپ',
          _stickers,
        ),
        _tile(
          Icons.person_rounded,
          'باج و بەڵگەنامەی یەک کەس',
          'لە پڕۆفایلی کارمەندەکەوە',
          () => _tab(ReportsHubScreen.tabWorkers),
        ),
      ]),
      _card(
        title: 'بەڵگەنامەی بەسەرچوو و نزیک',
        icon: Icons.event_busy_rounded,
        excel: (
          'بەڵگەنامەی بەسەرچوو',
          ['ناو', 'تیم', 'بەڵگەنامە', 'خاوەن', 'بەسەرچوون', 'ڕۆژی ماوە'],
          [
            for (final d in docs)
              [
                d.name,
                _teamName(d.team),
                d.title,
                d.owner,
                '${d.expiresOn.year}/${d.expiresOn.month}/${d.expiresOn.day}',
                d.daysLeft,
              ],
          ],
        ),
        trailing: TextButton(
          onPressed: () => _push(
            ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts),
          ),
          child: const Text('هەمووی'),
        ),
        child: _docs.busy
            ? _loading()
            : _docs.error != null
            ? _err(_docs.error!)
            : docs.isEmpty
            ? _ok('هیچ بەڵگەنامەیەک بەسەرنەچووە و نزیکیش نییە')
            : Column(
                children: [
                  for (final d in docs.take(10))
                    _personLine(
                      d.workerId,
                      d.name,
                      '${d.title}${d.owner.isEmpty || d.owner == 'خۆی' ? '' : ' (${d.owner})'}',
                      ExpiringDoc.label(d.daysLeft),
                      d.expired ? attRed : AppColors.warn,
                    ),
                ],
              ),
      ),
    ];
  }

  // ─── PDF ی بەڕێوەبەر ───────────────────────────────────────

  Future<void> _pdf() => _work('ڕاپۆرتی بەڕێوەبەر', () async {
    // دڵنیابوون لەوەی داتاکان بار بوون (تا ٢٠ چرکە)
    for (
      var i = 0;
      i < 40 &&
          [
            _pay[_month],
            _att[_month],
            _store,
            _docs,
            _cars,
            _comp,
            _cov,
          ].any((l) => l?.busy ?? true);
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
    final m = _pay[_month]?.data;
    final w = m?.job('worker');
    final st = _store.data;
    final cov = _cov.data;
    final rows = _now;
    final absent = [...rows.where((r) => r.daysAbsent > 0)]
      ..sort((a, b) => b.daysAbsent.compareTo(a.daysAbsent));
    final teams = _teamRows;
    final fuel = [...?st?.vehicles]..sort((a, b) => b.fuel.compareTo(a.fuel));
    final ws = [...?_ws.data]..sort((a, b) => b.all.compareTo(a.all));
    final bytes = await HubPdf.build(
      period: _period,
      kpis: [
        HubPdfKpi(
          'ئامادەبوونی کرێکاران',
          _pct(_rate(_month, 'worker')),
          '${w?.count ?? 0} کرێکار',
        ),
        HubPdfKpi(
          'کۆی مووچە',
          m == null ? '—' : _money(m.salary),
          '${m?.people ?? 0} کەس',
        ),
        HubPdfKpi(
          'گاز',
          st == null ? '—' : '${_num(st.fuel)} لیتر',
          '${st?.vehicleCount ?? 0} ئۆتۆمبێل',
        ),
        HubPdfKpi(
          'بەهای دانی مەخزەن',
          st == null ? '—' : _money(st.value),
          '${st?.moves ?? 0} جار',
        ),
        HubPdfKpi(
          'پاککردنەوەی کۆڵان',
          cov == null || cov.days.isEmpty ? '—' : '${cov.percent.round()}٪',
        ),
        HubPdfKpi(
          'کۆی غیاب',
          '${rows.fold<int>(0, (a, r) => a + r.daysAbsent)} ڕۆژ',
        ),
        HubPdfKpi(
          'تێچووی وەرشە',
          _money(ws.fold<num>(0, (a, v) => a + v.total)),
        ),
      ],
      attention: _attentionLines,
      tables: [
        HubPdfTable(
          'بەراوردی تیمەکان',
          const [
            'تیم',
            'کەس',
            'ئامادەبوون',
            'غیاب',
            'مۆڵەت',
            'لێبڕین',
          ],
          [
            for (final t in teams)
              [
                t.name,
                '${t.people.length}',
                _pct(t.rate),
                '${t.absent}',
                '${t.leave}',
                _num(t.deductions),
              ],
          ],
        ),
        HubPdfTable(
          'زۆرترین غیاب',
          const ['ناو', 'تیم', 'غیاب', 'لێبڕین'],
          [
            for (final r in absent.take(15))
              [
                r.name,
                _teamName(r.team),
                '${r.daysAbsent}',
                _num(r.deductions),
              ],
          ],
        ),
        HubPdfTable(
          'گاز بەپێی ئۆتۆمبێل',
          const ['ئۆتۆمبێل', 'لیتر', 'کم', 'لیتر/100کم'],
          [
            for (final v in fuel.take(15))
              [
                v.name,
                _num(v.fuel),
                _num(v.km),
                v.per100?.toStringAsFixed(1) ?? '—',
              ],
          ],
        ),
        HubPdfTable(
          'تێچووی ئۆتۆمبێلەکان',
          const ['ئۆتۆمبێل', 'چاککردنەوە', 'کۆ', 'ڕۆژی وەستان'],
          [
            for (final v in ws.take(15))
              [v.vehicle, '${v.repairs}', _num(v.all), '${v.downDays}'],
          ],
        ),
        HubPdfTable(
          'پاککردنەوەی گەڕەکەکان',
          const ['گەڕەک', 'ڕێژە', 'ڕۆژ'],
          [
            for (final x
                in (cov?.hoods ?? const <(String, double, int, List<int>)>[])
                    .take(15))
              [x.$1, '${x.$2.round()}٪', '${x.$3}'],
          ],
        ),
      ],
    );
    return exportFile(
      bytes,
      'ڕاپۆرتی_بەڕێوەبەر_${_period.replaceAll('/', '-')}.pdf',
      mime: 'application/pdf',
      subject: 'ڕاپۆرتی بەڕێوەبەر',
    );
  });

  // ─── پارچەکان ───────────────────────────────────────────────

  Widget _salaryTrend() {
    final months = [for (var i = 5; i >= 0; i--) _add(_month, -i)];
    final loads = [for (final m in months) _payFor(m)];
    if (loads.any((l) => l.busy)) return _loading();
    return _Bars(
      key: const Key('hub-salary-trend'),
      bars: [
        for (final (i, m) in months.indexed)
          (
            kuMonths[m.month - 1],
            loads[i].data?.salary ?? 0,
            i == months.length - 1 ? AppColors.deepText : AppColors.brand,
          ),
      ],
      format: _money,
    );
  }

  Widget _kpis(List<Widget> k) {
    // دەقی زۆر گەورە: یەک کارت لە ڕیزێکدا، بۆ ئەوەی ژمارەکان نەبڕدرێن
    final big = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpace.md),
      child: EvenGrid(cols: (w) => w >= 820 ? 5 : (big ? 1 : 2), gap: 12, children: k),
    );
  }

  Widget _two(Widget a, Widget b) => LayoutBuilder(
    builder: (_, box) {
      if (box.maxWidth < 760) return Column(children: [a, b]);
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: a),
          const SizedBox(width: 12),
          Expanded(child: b),
        ],
      );
    },
  );

  Widget _card({
    Key? key,
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
    (String, List<String>, List<List<Object?>>)? excel,
  }) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: AppSpace.md),
    padding: const EdgeInsets.fromLTRB(16, 12, 10, 16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(icon, color: AppColors.fg(_deep), size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: AppText.md,
                ),
              ),
            ),
            ?trailing,
            if (excel != null && excel.$3.isNotEmpty)
              IconButton(
                tooltip: 'Excel',
                visualDensity: VisualDensity.compact,
                onPressed: _busy
                    ? null
                    : () => _excel(excel.$1, (excel.$2, excel.$3)),
                icon: const Icon(
                  Icons.table_view_rounded,
                  color: Color(0xFF1D6F42),
                ),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: child,
        ),
      ],
    ),
  );

  Widget _sectionTitle(String t) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
    child: Text(
      t,
      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
    ),
  );

  Widget _tiles(List<Widget> t) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.md),
    child: EvenGrid(
      cols: (w) => w >= 820
          ? 3
          : w >= 520
          ? 2
          : 1,
      children: t,
    ),
  );

  Widget _tile(
    IconData icon,
    String title,
    String desc,
    VoidCallback onTap, {
    Key? key,
  }) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(color: AppColors.line),
    ),
    child: InkWell(
      key: key,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: _busy ? null : onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: AppColors.mint,
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Icon(icon, color: AppColors.fg(_deep)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(fontWeight: FontWeight.w900),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    desc,
                    style: TextStyle(
                      fontSize: AppText.sm,
                      color: AppColors.muted,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    ),
  );

  Widget _attention(
    IconData icon,
    String title,
    String status,
    Color color,
    VoidCallback onTap, {
    Key? key,
  }) => InkWell(
    key: key,
    borderRadius: BorderRadius.circular(AppRadius.md),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Row(
        children: [
          CircleAvatar(
            radius: 18,
            backgroundColor: color.withValues(alpha: .14),
            child: Icon(icon, color: AppColors.fg(color), size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  status,
                  style: TextStyle(
                    color: AppColors.fg(color),
                    fontWeight: FontWeight.w800,
                    fontSize: AppText.sm,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        ],
      ),
    ),
  );

  Widget _line(IconData icon, String title, String sub, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icon, color: AppColors.fg(color), size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                sub,
                style: TextStyle(color: AppColors.fg(color), fontSize: AppText.sm),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  /// کەسێک: کلیک ← ڕاپۆرتی ١٢ مانگی ئەو کەسە
  Widget _personLine(
    int id,
    String name,
    String sub,
    String value,
    Color color,
  ) => InkWell(
    key: Key('hub-person-$id'),
    borderRadius: BorderRadius.circular(AppRadius.md),
    onTap: id <= 0 ? null : () => _person(id, name),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
      child: Row(
        children: [
          CircleAvatar(
            radius: 16,
            backgroundColor: AppColors.wash,
            child: Text(
              name.trim().isEmpty ? '?' : name.trim().characters.first,
              style: TextStyle(color: AppColors.fg(_deep), fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  sub,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: AppColors.muted,
                    fontSize: AppText.sm,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            value,
            style: TextStyle(color: AppColors.fg(color), fontWeight: FontWeight.w900),
          ),
        ],
      ),
    ),
  );

  Widget _rank(
    List<(String, num, String)> rows, {
    String empty = 'هیچ شتێک لەم ماوەیەدا نییە',
    void Function(int)? onTap,
  }) {
    if (rows.isEmpty) {
      return Text(empty, style: TextStyle(color: AppColors.muted));
    }
    final top = rows.map((r) => r.$2).fold<num>(0, (a, b) => b > a ? b : a);
    return Column(
      children: [
        for (final (i, r) in rows.indexed)
          InkWell(
            onTap: onTap == null ? null : () => onTap(i),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 22,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: AppColors.muted,
                            fontWeight: FontWeight.w800,
                            fontSize: AppText.sm,
                          ),
                        ),
                      ),
                      Expanded(
                        child: Text(
                          r.$1,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Text(
                        r.$3,
                        textDirection: TextDirection.rtl,
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(99),
                    child: LinearProgressIndicator(
                      value: top <= 0 ? 0 : (r.$2 / top).toDouble(),
                      minHeight: 6,
                      color: AppColors.brand,
                      backgroundColor: AppColors.wash,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _loading() => const Padding(
    padding: EdgeInsets.all(18),
    child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
  );

  Widget _err(Object e) => Row(
    children: [
      Icon(Icons.cloud_off_rounded, color: AppColors.fg(attRed)),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          friendlyError(e, 'نەتوانرا بار بکرێت'),
          style: TextStyle(color: AppColors.fg(attRed)),
        ),
      ),
    ],
  );

  Widget _ok(String t) => Row(
    children: [
      Icon(Icons.check_circle_rounded, color: AppColors.present),
      const SizedBox(width: 8),
      Expanded(
        child: Text(t, style: TextStyle(color: AppColors.muted)),
      ),
    ],
  );

  /// نرخێک بەپێی باری بارکردن: «…»، «—» یان دەقەکە
  Widget _l(_Load? l, String Function() v) => Text(
    l == null || l.busy
        ? '…'
        : l.error != null
        ? '—'
        : v(),
    maxLines: 1,
    overflow: TextOverflow.ellipsis,
  );

  /// بەراورد: دەق، ڕەنگ و ئاڕاستە (١ زیاد، -١ کەم، ٠ وەک خۆی)
  (String, Color, int)? _delta(
    num? now,
    num? before, {
    bool upIsBad = false,
    String? label,
  }) {
    if (now == null || before == null || before == 0) return null;
    final p = (now - before) / before * 100;
    final l = label ?? _cmpLabel;
    if (p.abs() < 1) return ('وەک خۆی $l', AppColors.muted, 0);
    final up = p > 0;
    return (
      '${p.abs().round()}٪ ${up ? 'زیاتر' : 'کەمتر'} $l',
      up != upIsBad ? AppColors.present : attRed,
      up ? 1 : -1,
    );
  }

  static String _pct(double? r) => r == null ? '—' : '${(r * 100).round()}٪';
  static String _num(num v) => AttendanceService.money(v);
  static String _money(num v) => v.abs() >= 1e6
      ? '${(v / 1e6).toStringAsFixed(v.abs() >= 1e8 ? 0 : 1)} ملیۆن'
      : '${AttendanceService.money(v)} د.';
}

/// کورتەی یەک تیم بۆ بەراورد
class _TeamRow {
  _TeamRow(this.key, this.name);
  final String key, name;
  final Set<int> people = {};
  num days = 0, deductions = 0, overtime = 0, salary = 0, store = 0;
  int absent = 0, leave = 0, complaints = 0;

  /// لە تۆماری ڕۆژانەوە (ئەگەر هەبێت)
  double? realRate;

  double? get rate => realRate != null
      ? realRate!
      : people.isEmpty
      ? null
      : (days / 30 / people.length).clamp(0, 1).toDouble();
}

/// کارتی ژمارەیەکی سەرەکی
class _Kpi extends StatelessWidget {
  const _Kpi({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
    this.delta,
    this.onTap,
  });

  final IconData icon;
  final Color color;
  final String label;
  final Widget value, sub;
  final (String, Color, int)? delta;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(color: AppColors.line),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: .13),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Icon(icon, color: AppColors.fg(color), size: 20),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    maxLines: 2,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontWeight: FontWeight.w700,
                      fontSize: AppText.sm,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            DefaultTextStyle.merge(
              style: TextStyle(
                fontSize: AppText.xl,
                fontWeight: FontWeight.w900,
                color: AppColors.ink,
              ),
              child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: value),
            ),
            const SizedBox(height: 2),
            DefaultTextStyle.merge(
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: sub),
            ),
            if (delta != null) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  if (delta!.$3 != 0)
                    Icon(
                      delta!.$3 > 0
                          ? Icons.trending_up_rounded
                          : Icons.trending_down_rounded,
                      size: 16,
                      color: delta!.$2,
                    ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      delta!.$1,
                      style: TextStyle(
                        color: delta!.$2,
                        fontWeight: FontWeight.w800,
                        fontSize: AppText.xs,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    ),
  );
}

/// چارتی ستوونی سادە: هەر ستوونێک ناو، بڕ و ڕەنگی خۆی هەیە
class _Bars extends StatelessWidget {
  const _Bars({
    super.key,
    required this.bars,
    required this.format,
    this.dense = false,
  });

  final List<(String, num, Color)> bars;
  final String Function(num) format;

  /// زۆر ستوون (ڕۆژەکانی مانگ): ناوی هەموویان نانووسرێت
  final bool dense;

  @override
  Widget build(BuildContext context) {
    if (bars.isEmpty || bars.every((b) => b.$2 == 0)) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 18),
        child: Center(
          child: Text(
            'هیچ زانیارییەک نییە',
            style: TextStyle(color: AppColors.muted),
          ),
        ),
      );
    }
    final top = bars.map((b) => b.$2).fold<num>(0, (a, b) => b > a ? b : a);
    final step = dense ? (bars.length / 10).ceil() : 1;
    return SizedBox(
      height: 190,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (final (i, b) in bars.indexed)
            Expanded(
              child: Tooltip(
                message: '${b.$1}: ${format(b.$2)}',
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: dense ? 1 : 4),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      if (!dense && b.$2 > 0)
                        FittedBox(
                          child: Text(
                            format(b.$2),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: AppText.xs,
                            ),
                          ),
                        ),
                      const SizedBox(height: 4),
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: top <= 0
                              ? 0
                              : (b.$2 / top).clamp(0.02, 1).toDouble(),
                          child: Container(
                            constraints: const BoxConstraints(maxWidth: 44),
                            decoration: BoxDecoration(
                              color: b.$3,
                              borderRadius: const BorderRadius.vertical(
                                top: Radius.circular(6),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 18,
                        child: i % step == 0
                            ? FittedBox(
                                child: Text(
                                  b.$1,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: AppText.xs,
                                    color: AppColors.muted,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
