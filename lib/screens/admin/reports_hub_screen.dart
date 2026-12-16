import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/dashboard_data.dart';
import '../../services/file_export.dart';
import '../../services/ops_service.dart';
import '../../services/payroll_excel.dart';
import '../../services/staff_list_excel.dart';
import '../../services/staff_tools.dart';
import '../../services/store_report.dart';
import '../../services/store_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../payout_screen.dart';
import '../store/store_lots_screen.dart';
import '../store/store_report_screen.dart';
import '../vehicle_swap_screen.dart';
import 'audit_screen.dart';
import 'dashboard_screen.dart';
import 'staff_reports.dart';

/// بەشەکانی پەیجی ڕاپۆرتەکان
enum HubSection { overview, people, store, vehicles, cards }

/// 📊 ڕاپۆرتەکان: یەک شوێن بۆ هەموو ڕاپۆرت، چارت، لیست، باج، QR و بەڵگەنامەکان.
/// ژمارە و چارتەکان لێرەن؛ ڕاپۆرتە وردەکان بە یەک کلیک دەکرێنەوە.
class ReportsHubScreen extends StatefulWidget {
  const ReportsHubScreen({
    super.key,
    this.teams = const [],
    this.shifts = const [],
    this.onTab,
    this.initial = HubSection.overview,
    this.month,
    this.payroll,
    this.store,
    this.expiring,
    this.vehicles,
  });

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// کردنەوەی بەشێکی پانێڵی ئەدمین (بۆ نموونە ئەکاونتەکان بۆ باج و کارتی QR)
  final void Function(int tab)? onTab;
  final HubSection initial;
  final DateTime? month;

  /// بۆ تاقیکردنەوە
  final Future<List<PayrollRow>> Function(DateTime month)? payroll;
  final Future<StoreReport> Function(ReportRange r)? store;
  final Future<List<ExpiringDoc>> Function()? expiring;
  final Future<List<VehicleInfo>> Function()? vehicles;

  /// ژمارەی تابەکانی پانێڵی ئەدمین
  static const tabReport = 5, tabVehicles = 7, tabAccounts = 8, tabWorkers = 3;

  @override
  State<ReportsHubScreen> createState() => _ReportsHubScreenState();
}

/// باری بارکردنی یەک سەرچاوە
class _Load<T> {
  T? data;
  Object? error;
  bool get busy => data == null && error == null;
}

class _ReportsHubScreenState extends State<ReportsHubScreen> {
  late HubSection _sec = widget.initial;
  late DateTime _month =
      widget.month ?? DateTime(DateTime.now().year, DateTime.now().month);

  final Map<DateTime, _Load<MonthSummary>> _pay = {};
  _Load<StoreReport> _store = _Load();
  final _docs = _Load<List<ExpiringDoc>>();
  final _cars = _Load<List<VehicleInfo>>();
  bool _busy = false;

  Color get _deep => AppColors.brandDeep;

  @override
  void initState() {
    super.initState();
    _loadMonth();
    _run(_docs, () => (widget.expiring ?? () => ExpiringDoc.load(days: 30))());
    _run(_cars, () => (widget.vehicles ?? VehicleService.overview)());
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

  /// مانگی هەڵبژێردراو + مانگی پێشوو (بۆ بەراورد)
  void _loadMonth() {
    _payFor(_month);
    _payFor(_add(_month, -1));
    _store = _Load();
    _run(
      _store,
      () => (widget.store ?? StoreReportService.load)(
        ReportRange.of(ReportSpan.month, _month),
      ),
    );
  }

  _Load<MonthSummary> _payFor(DateTime m) {
    final have = _pay[m];
    if (have != null) return have;
    final l = _pay[m] = _Load<MonthSummary>();
    _run(
      l,
      () async => MonthSummary(
        m,
        await (widget.payroll ?? AttendanceService.payroll)(m),
      ),
    );
    return l;
  }

  void _setMonth(int step) {
    final next = _add(_month, step);
    final now = DateTime.now();
    if (next.isAfter(DateTime(now.year, now.month))) return;
    setState(() {
      _month = next;
      _loadMonth();
    });
  }

  void _refresh() => setState(() {
    _pay.clear();
    _loadMonth();
    _docs
      ..data = null
      ..error = null;
    _cars
      ..data = null
      ..error = null;
    _run(_docs, () => (widget.expiring ?? () => ExpiringDoc.load(days: 30))());
    _run(_cars, () => (widget.vehicles ?? VehicleService.overview)());
  });

  // ─── کارەکان ────────────────────────────────────────────────

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _tab(int i) {
    final f = widget.onTab;
    if (f == null) return;
    Navigator.of(context).pop();
    f(i);
  }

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
      'کارمەندان، ڕۆژی کار و مووچە',
    ),
    HubSection.store: (
      Icons.warehouse_rounded,
      'مەخزەن و گاز',
      'دان، هاتن، بەها و گاز',
    ),
    HubSection.vehicles: (
      Icons.local_shipping_rounded,
      'ئۆتۆمبێل و وەرشە',
      'گاز، بەڵگەنامە و شۆفێر',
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.wash,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          titleSpacing: 0,
          title: const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ڕاپۆرتەکان', style: TextStyle(fontWeight: FontWeight.w900)),
              Text(
                'چارت، لیست، باج، QR و بەڵگەنامە',
                style: TextStyle(fontSize: AppText.xs, color: Colors.white70),
              ),
            ],
          ),
          actions: [
            if (_busy)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                ),
              ),
            IconButton(
              tooltip: 'نوێکردنەوە',
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
            ),
          ],
          bottom: PreferredSize(
            preferredSize: Size.fromHeight(wide ? 56 : 108),
            child: Column(children: [_monthBar(), if (!wide) _chips()]),
          ),
        ),
        body: wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _rail(),
                  Expanded(child: _page(wide)),
                ],
              )
            : _page(wide),
      ),
    );
  }

  Widget _monthBar() {
    final now = DateTime.now();
    final last = _month.year == now.year && _month.month == now.month;
    return SizedBox(
      height: 52,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          IconButton(
            key: const Key('hub-prev'),
            tooltip: 'مانگی پێشوو',
            color: Colors.white,
            onPressed: () => _setMonth(-1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 6),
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
                  '${kuMonths[_month.month - 1]} ${_month.year}',
                  key: const Key('hub-month'),
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w900,
                    fontSize: AppText.md,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            key: const Key('hub-next'),
            tooltip: 'مانگی دواتر',
            color: Colors.white,
            disabledColor: Colors.white24,
            onPressed: last ? null : () => _setMonth(1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
        ],
      ),
    );
  }

  Widget _chips() => SizedBox(
    height: 52,
    child: ListView(
      key: const Key('hub-chips'),
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
      children: [
        for (final s in HubSection.values)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: Material(
              color: _sec == s ? AppColors.gold : Colors.white.withValues(alpha: .1),
              shape: StadiumBorder(side: BorderSide(color: _sec == s ? AppColors.gold : Colors.white24)),
              child: InkWell(
                key: Key('hub-sec-${s.name}'),
                customBorder: const StadiumBorder(),
                onTap: () => setState(() => _sec = s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_meta[s]!.$1, size: 18, color: _sec == s ? _deep : Colors.white),
                    const SizedBox(width: 6),
                    Text(
                      _meta[s]!.$2,
                      style: TextStyle(fontWeight: FontWeight.w800, color: _sec == s ? _deep : Colors.white),
                    ),
                  ]),
                ),
              ),
            ),
          ),
      ],
    ),
  );

  Widget _rail() => Container(
    width: 260,
    margin: const EdgeInsets.fromLTRB(0, 20, 20, 20),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final s in HubSection.values)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Material(
              color: _sec == s ? _deep : Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InkWell(
                key: Key('hub-sec-${s.name}'),
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: () => setState(() => _sec = s),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 12,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _meta[s]!.$1,
                        color: _sec == s ? AppColors.gold : _deep,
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
      HubSection.store => _storeSec(),
      HubSection.vehicles => _vehiclesSec(),
      HubSection.cards => _cardsSec(),
    };
    return RefreshIndicator(
      onRefresh: () async => _refresh(),
      child: ListView(
        key: Key('hub-page-${_sec.name}'),
        padding: EdgeInsets.fromLTRB(
          wide ? 20 : 14,
          wide ? 20 : 14,
          wide ? 4 : 14,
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

  // ─── بەشەکان ────────────────────────────────────────────────

  List<Widget> _overview() {
    final pay = _pay[_month];
    final prev = _pay[_add(_month, -1)]?.data;
    final w = pay?.data?.job('worker');
    final st = _store.data;
    final docs = _docs.data;
    final cars = _cars.data;
    final expired = docs?.where((d) => d.expired).length ?? 0;
    final soon = (docs?.length ?? 0) - expired;
    final carDocs = cars?.where((c) => c.docsWarning).length ?? 0;
    final carLic = cars?.where((c) => c.licenseWarning).length ?? 0;
    return [
      _kpis([
        _Kpi(
          key: const Key('hub-kpi-rate'),
          icon: Icons.how_to_reg_rounded,
          color: AppColors.present,
          label: 'ئامادەبوونی کرێکاران',
          value: _l(pay, () => _pct(w?.rate)),
          sub: _l(pay, () => '${w?.count ?? 0} کرێکار'),
          delta: _delta(w?.rate, prev?.job('worker').rate),
          onTap: () => setState(() => _sec = HubSection.people),
        ),
        _Kpi(
          key: const Key('hub-kpi-salary'),
          icon: Icons.payments_rounded,
          color: const Color(0xFF7B3FB5),
          label: 'کۆی مووچە',
          value: _l(pay, () => _money(pay!.data!.salary)),
          sub: _l(pay, () => '${pay!.data!.people} کەس'),
          delta: _delta(pay?.data?.salary, prev?.salary),
          onTap: () => setState(() => _sec = HubSection.people),
        ),
        _Kpi(
          key: const Key('hub-kpi-fuel'),
          icon: Icons.local_gas_station_rounded,
          color: AppColors.warn,
          label: 'گازی ئەم مانگە',
          value: _l(_store, () => '${_num(st!.fuel)} لیتر'),
          sub: _l(_store, () => '${st!.vehicleCount} ئۆتۆمبێل'),
          delta: _delta(st?.fuel, st?.prevFuel, upIsBad: true),
          onTap: () => setState(() => _sec = HubSection.store),
        ),
        _Kpi(
          key: const Key('hub-kpi-store'),
          icon: Icons.outbox_rounded,
          color: AppColors.brand,
          label: 'بەهای دانی مەخزەن',
          value: _l(_store, () => _money(st!.value)),
          sub: _l(_store, () => '${st!.moves} جار • ${st.people} کەس'),
          delta: _delta(st?.value, st?.prevValue, upIsBad: true),
          onTap: () => setState(() => _sec = HubSection.store),
        ),
      ]),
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
              () => setState(() => _sec = HubSection.vehicles),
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
              () => setState(() => _sec = HubSection.vehicles),
            ),
          ],
        ),
      ),
      _card(
        title: 'مووچە لە ٦ مانگی ڕابردوودا',
        icon: Icons.bar_chart_rounded,
        child: _salaryTrend(),
      ),
      _sectionTitle('ڕاپۆرتە سەرەکییەکان'),
      _tiles([
        _tile(
          Icons.insights_rounded,
          'داشبۆردی ئامار',
          'چارتی مووچە و ئامادەبوون، PDF',
          () => _push(const StatsDashboardScreen()),
          key: const Key('hub-open-dashboard'),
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

  List<Widget> _people() {
    final pay = _pay[_month];
    final m = pay?.data;
    final prev = _pay[_add(_month, -1)]?.data;
    final jobs = [
      ('worker', 'کرێکار', Icons.cleaning_services_rounded, AppColors.present),
      ('driver', 'شۆفێر', Icons.local_shipping_rounded, Color(0xFF2D6BCF)),
      ('supervisor', 'چاودێر', Icons.verified_user_rounded, AppColors.warn),
      ('staff', 'ئیدارە', Icons.badge_rounded, Color(0xFF7B3FB5)),
    ];
    return [
      _kpis([
        for (final (k, label, icon, color) in jobs)
          _Kpi(
            key: Key('hub-job-$k'),
            icon: icon,
            color: color,
            label: label,
            value: _l(pay, () => '${m!.job(k).count}'),
            sub: _l(pay, () => 'ئامادەبوون ${_pct(m!.job(k).rate)}'),
            delta: _delta(m?.job(k).rate, prev?.job(k).rate),
          ),
      ]),
      _card(
        title: 'مووچە بەپێی کار',
        icon: Icons.payments_rounded,
        child: pay == null || pay.busy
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
      _card(
        title: 'مووچە لە ٦ مانگی ڕابردوودا',
        icon: Icons.show_chart_rounded,
        child: _salaryTrend(),
      ),
      _sectionTitle('ڕاپۆرت و فایل'),
      _tiles([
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

  List<Widget> _storeSec() {
    final st = _store.data;
    final byBucket = <DateTime, num>{};
    for (final p in st?.series ?? const <RPoint>[]) {
      byBucket[p.b] = (byBucket[p.b] ?? 0) + p.value;
    }
    final items = [...?st?.items.where((i) => !i.fuel && i.given > 0)]
      ..sort((a, b) => b.given.compareTo(a.given));
    final workers = [...?st?.workers];
    return [
      _kpis([
        _Kpi(
          icon: Icons.outbox_rounded,
          color: AppColors.brand,
          label: 'بەهای دراو',
          value: _l(_store, () => _money(st!.value)),
          sub: _l(_store, () => '${st!.moves} جار'),
          delta: _delta(st?.value, st?.prevValue, upIsBad: true),
        ),
        _Kpi(
          icon: Icons.local_gas_station_rounded,
          color: AppColors.warn,
          label: 'گاز',
          value: _l(_store, () => '${_num(st!.fuel)} لیتر'),
          sub: _l(_store, () => '${st!.vehicleCount} ئۆتۆمبێل'),
          delta: _delta(st?.fuel, st?.prevFuel, upIsBad: true),
        ),
        _Kpi(
          icon: Icons.inventory_2_rounded,
          color: const Color(0xFF2D6BCF),
          label: 'کەرەستەی دراو',
          value: _l(_store, () => _num(st!.itemsQty)),
          sub: _l(_store, () => '${st!.people} کەس'),
          delta: _delta(st?.itemsQty, st?.prevItems, upIsBad: true),
        ),
        _Kpi(
          icon: Icons.move_to_inbox_rounded,
          color: AppColors.present,
          label: 'هاتنی مەخزەن',
          value: _l(_store, () => _num(st!.received)),
          sub: _l(_store, () => 'گەڕاوە ${_num(st!.returned)}'),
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
          child: _store.busy
              ? _loading()
              : _rank([
                  for (final w in workers.take(8))
                    (w.name, w.value, _money(w.value)),
                ]),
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
          icon: Icons.description_rounded,
          color: docs.isEmpty ? AppColors.present : AppColors.warn,
          label: 'کێشەی بەڵگەنامە',
          value: _l(_cars, () => '${docs.length}'),
          sub: _l(
            _cars,
            () => docs.isEmpty ? 'هەمووی باشە' : 'ساڵانە یان بەڵگەنامەی تر',
          ),
        ),
        _Kpi(
          icon: Icons.card_membership_rounded,
          color: lic.isEmpty ? AppColors.present : AppColors.warn,
          label: 'کێشەی شۆفێر',
          value: _l(_cars, () => '${lic.length}'),
          sub: _l(_cars, () => lic.isEmpty ? 'هەمووی باشە' : 'شۆفێر یان مۆڵەت'),
        ),
        _Kpi(
          icon: Icons.build_rounded,
          color: const Color(0xFF7B3FB5),
          label: 'پارچەی وەرشە',
          value: _l(_store, () => _money(_store.data!.workshopValue)),
          sub: const Text('لە مەخزەنەوە'),
        ),
      ]),
      _card(
        title: 'گاز بەپێی ئۆتۆمبێل',
        icon: Icons.local_gas_station_rounded,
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
      _two(
        _card(
          title: 'لیتر بۆ هەر ١٠٠ کم',
          icon: Icons.speed_rounded,
          child: _store.busy
              ? _loading()
              : _rank([
                  for (final v in per.take(8))
                    (v.name, v.per100!, '${v.per100!.toStringAsFixed(1)} ل'),
                ], empty: 'کیلۆمەتر تۆمار نەکراوە'),
        ),
        _card(
          title: 'بەڵگەنامە و شۆفێر',
          icon: Icons.warning_amber_rounded,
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
          'سەیارەکان',
          'پڕۆفایل، بەڵگەنامە، تێچوو و بەراورد',
          () => _tab(ReportsHubScreen.tabVehicles),
        ),
        _tile(
          Icons.swap_horiz_rounded,
          'گۆڕینی ئۆتۆمبێل',
          'کێ ئۆتۆمبێلی گۆڕیوە و بۆچی',
          () => _push(const VehicleSwapsScreen()),
        ),
        _tile(
          Icons.insights_rounded,
          'گاز و وەرشە بە چارت',
          'ڕاپۆرتی ئەمساڵ',
          () => _push(const StoreReportScreen(initial: ReportSpan.year)),
        ),
      ]),
    ];
  }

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
          label: 'لە ٣٠ ڕۆژدا',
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
          onTap: () => setState(() => _sec = HubSection.vehicles),
        ),
      ]),
      _sectionTitle('باج و QR'),
      _tiles([
        _tile(
          Icons.badge_rounded,
          'باجی کرێکاران',
          '٩ باج لە پەڕەیەکی A4، بە وێنە و QR',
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
                    _line(
                      Icons.description_rounded,
                      d.name,
                      '${d.title}${d.owner.isEmpty || d.owner == 'خۆی' ? '' : ' (${d.owner})'} • ${ExpiringDoc.label(d.daysLeft)}',
                      d.expired ? attRed : AppColors.warn,
                    ),
                ],
              ),
      ),
    ];
  }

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
            i == months.length - 1 ? _deep : AppColors.brand,
          ),
      ],
      format: _money,
    );
  }

  Widget _kpis(List<Widget> k) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpace.md),
    child: LayoutBuilder(
      builder: (_, box) {
        final cols = box.maxWidth >= 820 ? 4 : 2;
        final w = (box.maxWidth - (cols - 1) * 12) / cols;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [for (final x in k) SizedBox(width: w, child: x)],
        );
      },
    ),
  );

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
    required String title,
    required IconData icon,
    required Widget child,
    Widget? trailing,
  }) => Container(
    margin: const EdgeInsets.only(bottom: AppSpace.md),
    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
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
            Icon(icon, color: _deep, size: 20),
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
          ],
        ),
        const SizedBox(height: 12),
        child,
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
    child: LayoutBuilder(
      builder: (_, box) {
        final cols = box.maxWidth >= 820
            ? 3
            : box.maxWidth >= 520
            ? 2
            : 1;
        final w = (box.maxWidth - (cols - 1) * 10) / cols;
        return Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [for (final x in t) SizedBox(width: w, child: x)],
        );
      },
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
              child: Icon(icon, color: _deep),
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
            Icon(Icons.chevron_left_rounded, color: AppColors.muted),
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
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  status,
                  style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm),
                ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          Icon(Icons.chevron_left_rounded, color: AppColors.muted),
        ],
      ),
    ),
  );

  Widget _line(IconData icon, String title, String sub, Color color) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Row(
      children: [
        Icon(icon, color: color, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(
                sub,
                style: TextStyle(color: color, fontSize: AppText.sm),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _rank(
    List<(String, num, String)> rows, {
    String empty = 'هیچ شتێک لەم مانگەدا نییە',
  }) {
    if (rows.isEmpty) {
      return Text(empty, style: TextStyle(color: AppColors.muted));
    }
    final top = rows.map((r) => r.$2).fold<num>(0, (a, b) => b > a ? b : a);
    return Column(
      children: [
        for (final (i, r) in rows.indexed)
          Padding(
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
      ],
    );
  }

  Widget _loading() => const Padding(
    padding: EdgeInsets.all(18),
    child: Center(child: CircularProgressIndicator(strokeWidth: 2.5)),
  );

  Widget _err(Object e) => Row(
    children: [
      Icon(Icons.cloud_off_rounded, color: attRed),
      const SizedBox(width: 8),
      Expanded(
        child: Text(
          friendlyError(e, 'نەتوانرا بار بکرێت'),
          style: TextStyle(color: attRed),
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

  /// بەراورد لەگەڵ مانگی پێشوو
  (String, Color)? _delta(num? now, num? before, {bool upIsBad = false}) {
    if (now == null || before == null || before == 0) return null;
    final p = (now - before) / before * 100;
    if (p.abs() < 1) return ('وەک مانگی پێشوو', AppColors.muted);
    final up = p > 0;
    final good = up != upIsBad;
    return (
      '${up ? '+' : '−'}${p.abs().round()}٪',
      good ? AppColors.present : attRed,
    );
  }

  static String _pct(double? r) => r == null ? '—' : '${(r * 100).round()}٪';
  static String _num(num v) => AttendanceService.money(v);
  static String _money(num v) => v.abs() >= 1e6
      ? '${(v / 1e6).toStringAsFixed(v.abs() >= 1e8 ? 0 : 1)} ملیۆن'
      : '${AttendanceService.money(v)} د';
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
  final (String, Color)? delta;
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
                  child: Icon(icon, color: color, size: 20),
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
              child: value,
            ),
            const SizedBox(height: 2),
            DefaultTextStyle.merge(
              style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              child: sub,
            ),
            if (delta != null) ...[
              const SizedBox(height: 4),
              Row(children: [
                if (delta!.$1.startsWith('+') || delta!.$1.startsWith('−'))
                  Icon(
                    delta!.$1.startsWith('+') ? Icons.trending_up_rounded : Icons.trending_down_rounded,
                    size: 16,
                    color: delta!.$2,
                  ),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    delta!.$1.startsWith('+') || delta!.$1.startsWith('−')
                        ? '${delta!.$1.substring(1)} ${delta!.$1.startsWith('+') ? 'زیاتر' : 'کەمتر'} لە مانگی پێشوو'
                        : delta!.$1,
                    style: TextStyle(color: delta!.$2, fontWeight: FontWeight.w800, fontSize: AppText.xs),
                  ),
                ),
              ]),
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
