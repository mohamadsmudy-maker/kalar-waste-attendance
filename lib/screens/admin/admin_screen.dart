// lib/screens/admin/admin_screen.dart
//
// 🧹 سەرپەرشتیار: ئامادەبوونی کرێکارانی ژینگەپارێزی کەلار.
//   • داواکاری: پەسەندکردنی زیادکردن/لابردنی کرێکار (مووچە لێرە دادەنرێت)
//   • کرێکاران: لیست، شەفت و مووچەی هەر شەفتێک، زیادکردنی ڕاستەوخۆ
//   • ڕۆژانە: کام تیم ناردوویەتی، کێ ئامادەنەبوون بووە، ڕاستکردنەوەی هەر ڕۆژێک
//   • ڕاپۆرت: ڕاپۆرتی مانگانە + لێبڕین و ئیزافی + PDF
//   • بەکارهێنەران: کێ چاودێری کام تیمە، کێ سەرپەرشتیارە
//   • ڕێکخستن: کاتی کاری هەر تیم و شەفتێک، دوایین کاتی ئامادەنەبوون، ناوی تیمەکان
//   • کۆنترۆڵ: هەڵکردن/کوژاندنەوەی هەموو تایبەتمەندییەک

import '../help_screen.dart';
import '../settings_screen.dart';
import 'dart:math';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../places/place_editor.dart';
import '../places/work_places_screen.dart';
import 'announcements_screen.dart';
import 'shift_work_screen.dart';
import '../../services/announcement_service.dart';
import '../../services/payout_service.dart';
import '../payout_screen.dart';
import '../../services/attendance_pdf_service.dart';
import '../doc_print.dart';
import '../../services/attendance_sheet_excel.dart';
import '../../services/payroll_excel.dart';
import '../../services/staff_list_excel.dart';
import '../../services/push_service.dart';
import '../../services/admin_tools.dart';
import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/fine_doc_pdf.dart';
import '../../services/auth_service.dart';
import '../../services/duty_service.dart';
import '../../services/ops_service.dart';
import '../../services/badge_pdf.dart';
import 'home_dashboard.dart';
import 'staff_reports.dart';
import '../../widgets/app_drawer.dart';
import '../attendance_screen.dart';
import 'dashboard_screen.dart';
import 'reports_hub_screen.dart';
import '../face_review_screen.dart';
import '../tracking_screen.dart';
import 'account_requests_screen.dart';
import 'admin_profile_screen.dart';
import '../action_sheet.dart';
import 'control_tab.dart';
import 'exchange_rate_card.dart';
import 'fine_reasons_card.dart';
import 'holidays_card.dart';
import 'leaves_tab.dart';
import 'payroll_import_screen.dart';
import 'quick_search.dart';
import 'stats_tab.dart';
import '../reports/people_report_screens.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan;
import 'summary_tab.dart';
import '../../widgets/identity_qr.dart';
import '../../widgets/fine_evidence.dart';
import '../store/store_report_screen.dart';
import '../store/store_screen.dart';
import '../store/store_lots_screen.dart';
import '../vehicle_swap_screen.dart';
import '../workshop/workshop_screen.dart';
import 'admin_security.dart';
import 'vehicles_tab.dart';
import '../../theme.dart';
import '../../widgets/pro_bottom_nav.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import '../attendance_widgets.dart';
import '../worker_month_screen.dart';
import '../worker_profile_screen.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/even_grid.dart';

part 'admin_requests_tab.dart';
part 'admin_workers_tab.dart';
part 'admin_daily_tab.dart';
part 'admin_report_tab.dart';
part 'admin_settings_tab.dart';
part 'admin_users_tab.dart';

class AdminAttendanceScreen extends StatefulWidget {
  const AdminAttendanceScreen({super.key, this.me, this.preview, this.initialTab = 0});

  /// کێ چووەتە ژوورەوە (ناوی لە ☰ دا)
  final AppUser? me;

  /// بۆ تاقیکردنەوە/وێنە: تیم و شەفت لەبری Supabase
  final (List<AttTeam>, List<AttShift>)? preview;
  final int initialTab;

  @override
  State<AdminAttendanceScreen> createState() => _AdminAttendanceScreenState();
}

class _AdminAttendanceScreenState extends State<AdminAttendanceScreen> {
  List<AttTeam>? _teams;
  List<AttShift> _shifts = const [];
  bool _error = false;
  int _pending = 0;
  int _pendingLeaves = 0;
  AdminAlerts? _alerts;
  TabController? _tabs;

  /// دەستلێدانی ئاگادارکردنەوە: بەشی پەیوەندیدار دەکرێتەوە
  void _onAlertTap() {
    final key = AdminAlerts.tapped.value;
    if (key == null || !mounted) return;
    AdminAlerts.tapped.value = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      // هەر پەڕە یان پەنجەرەیەک لەسەر ئەم شاشەیە کراوە بێت دادەخرێت
      final me = ModalRoute.of(context);
      if (me != null && !me.isCurrent) Navigator.of(context).popUntil((r) => r == me);
      _openKey(key);
      _loadBase();
    });
  }

  /// بەشی پەیوەندیدار بە ئاگادارییەک دەکاتەوە
  void _openKey(String key) {
    switch (key) {
      case 'requests' || 'overtime':
        _goTab(1);
      case 'leaves':
        _goTab(2);
      case 'not_submitted':
        _tabs?.animateTo(4);
      case 'complaints':
        _goTab(6);
      case 'repairs':
        _tabs?.animateTo(7);
      case 'faces':
        _goTab(_faces);
      case 'accounts' || 'devices':
        _goTab(_accountRequests);
      case 'weekly':
        _tabs?.animateTo(_summary);
      case 'monthly':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StatsDashboardScreen()));
      case 'tab_workers':
        _tabs?.animateTo(3);
      case 'tab_vehicles':
        _tabs?.animateTo(7);
      case 'tab_accounts':
        _goTab(8);
      case 'store':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreScreen(admin: true)));
      case 'mfa':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MfaSettingsScreen()));
      case 'lots':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreLotsScreen(keeper: true)));
      case 'swaps':
        _goTab(_swaps);
      case 'expiring':
        Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => ExpiringDocsScreen(teams: _teams ?? const [], shifts: _shifts)));
      default:
        _openMap();
    }
  }

  @override
  void initState() {
    super.initState();
    final p = widget.preview;
    if (p != null) {
      _teams = p.$1;
      _shifts = p.$2;
      _pending = 3;
      _pendingLeaves = 1;
    } else {
      _loadBase();
      // سێلفییە کۆنەکان ڕۆژی جارێک دەسڕدرێنەوە (Supabase بێبەرامبەر ١ گیگابایتە)
      SelfieCleanup.daily();
      // ئاگادارییەکان: هەر ٥ خولەک جارێک؛ شتی نوێ ← ئاگادارکردنەوەی مۆبایل
      AdminAlerts.startPolling((a) {
        if (mounted) setState(() => _alerts = a);
      });
      AdminAlerts.tapped.addListener(_onAlertTap);
      _onAlertTap();
      // Firebase: ئاگادارکردنەوە تەنانەت کاتێک ئەپەکە داخراوە (ئەگەر ڕێکخرابێت)
      PushService.startForAdmin();
    }
  }

  @override
  void dispose() {
    AdminAlerts.tapped.removeListener(_onAlertTap);
    AdminAlerts.stopPolling();
    for (final n in _subs.values) {
      n.dispose();
    }
    _tabs?.removeListener(_onTabChange);
    super.dispose();
  }

  /// ئاگادارییەکان دووبارە (دوای وەڵامدانەوەی داواکاری ئەکاونت)
  Future<void> _reloadAlerts() async {
    if (widget.preview != null) return;
    final a = await AdminAlerts.load();
    if (mounted && a != null) setState(() => _alerts = a);
  }

  bool _refreshing = false;

  /// دوگمەی نوێکردنەوەی سەرەوە: ژمارەکان، ئاگادارییەکان و ناوەڕۆکی هەر بەشێک کە کراوەتەوە
  Future<void> _refreshAll() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    RefreshBus.fire();
    try {
      await (_loadBase(), _reloadAlerts()).wait;
    } catch (e) {
      debugPrint('⚠️ refresh: $e');
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  Future<void> _loadBase() async {
    if (widget.preview != null) return;
    setState(() => _error = false);
    try {
      final r = await Future.wait<Object>([
        AttendanceService.teams(),
        AttendanceService.shifts(),
        AttendanceService.pendingCount(),
        AttendanceService.leaves(pendingOnly: true).then((l) => l.length).catchError((Object _) => 0),
        ComplaintService.openCount().catchError((Object _) => 0),
      ]);
      if (!mounted) return;
      setState(() {
        _teams = r[0] as List<AttTeam>;
        _shifts = r[1] as List<AttShift>;
        _pending = r[2] as int;
        _pendingLeaves = r[3] as int;
      });
    } catch (e) {
      debugPrint('⚠️ admin attendance: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// هەندێک بەش لە ناو بەشێکی گەورەتردان (دوگمەی سەرەوە):
  /// داواکاری = داواکاری + مۆڵەت + ئەکاونت + وێنە + گۆڕینی ئۆتۆمبێل، کارمەندان = کارمەندان + ئەکاونت + داواکاری ئەکاونت،
  /// ڕاپۆرت = مووچەی مانگ + ڕاپۆرتەکان، ڕێکخستن = ڕێکخستنی کار + کۆنترۆڵ
  static const _accountRequests = -4, _faces = -5, _swaps = -6;
  static const _inside = <int, (int, int)>{
    1: (1, 0), 2: (1, 1), 6: (1, 0), _accountRequests: (1, 2), _faces: (1, 3), _swaps: (1, 4),
    3: (3, 0), 8: (3, 1),
    5: (5, 0), _reports: (5, 1),
    9: (9, 0), 10: (9, 1),
  };

  /// تابە شاراوەکان (لە ناو بەشێکی تردان)
  static const _hidden = {2, 6, 8, 10};
  final _subs = {for (final h in [1, 3, 5, 9]) h: ValueNotifier<int>(0)};

  /// تابێک دەکاتەوە؛ ئەگەر لە ناو بەشێکی تر بێت، ئەو بەشە و دوگمەکەی دەکاتەوە
  void _goTab(int t) {
    final at = _inside[t];
    if (at != null) {
      _subs[at.$1]!.value = at.$2;
      t = at.$1;
    }
    if (t >= 0) _tabs?.animateTo(t);
  }

  /// تابێکی شاراوە ڕاستەوخۆ کرایەوە (بۆ نموونە `index = 8`): دەگوازرێتەوە بۆ بەشە گەورەکە
  /// کۆمپیوتەر: بەشەکانی پێشوو بۆ دوگمەی گەڕانەوە (وەک وێبگەڕ)
  final _backStack = <int>[];
  int _lastTab = 0;
  bool _goingBack = false;

  void _onTabChange() {
    final i = _tabs?.index;
    if (i == null) return;
    if (_hidden.contains(i)) {
      _goTab(i);
      return;
    }
    if (i == _lastTab) return;
    if (i == 0) {
      // ئامار بنەڕەتە: لەوێوە هیچ گەڕانەوەیەک نییە
      _backStack.clear();
    } else if (!_goingBack) {
      _backStack.add(_lastTab);
      if (_backStack.length > 20) _backStack.removeAt(0);
    }
    _goingBack = false;
    _lastTab = i;
    if (mounted) setState(() {});
  }

  void _back() {
    if (_backStack.isEmpty) return;
    _goingBack = true;
    _tabs?.animateTo(_backStack.removeLast());
  }

  /// بەشەکانی پانێڵ: ئایکۆن، ناو، ژمارەی چاوەڕوان
  List<(IconData, String, int)> get _sections => [
    (Icons.insights_rounded, 'ئامار', 0),
    (Icons.inbox_rounded, 'داواکاری', _pending + _pendingLeaves + _accountAsks + _facesWaiting + _swapsWaiting),
    (Icons.event_busy_rounded, 'مۆڵەت', _pendingLeaves),
    (Icons.groups_rounded, 'کارمەندان', 0),
    (Icons.today_rounded, 'ڕۆژانە', 0),
    (Icons.payments_rounded, 'ڕاپۆرت', 0),
    (Icons.campaign_rounded, 'سکاڵاکان', 0), // شاراوە: سکاڵا لابراوە
    (Icons.local_shipping_rounded, 'ئۆتۆمبێلەکان', 0),
    (Icons.manage_accounts_rounded, 'ئەکاونتەکان', 0),
    (Icons.tune_rounded, 'ڕێکخستن', 0),
    (Icons.toggle_on_rounded, 'کۆنترۆڵ', 0),
    (Icons.wb_sunny_rounded, 'کورتەی ئەمڕۆ', _alerts?.total ?? 0),
  ];

  /// داواکاری ئەکاونت و مۆبایلی نوێ
  int get _accountAsks => (_alerts?.counts['accounts'] ?? 0) + (_alerts?.counts['devices'] ?? 0);
  int get _facesWaiting => _alerts?.counts['faces'] ?? 0;
  int get _swapsWaiting => _alerts?.counts['swaps'] ?? 0;

  /// ژمارەی «کورتەی ئەمڕۆ» لە لیستی بەشەکان
  static const _summary = 11;

  /// بەشەکانی دەرەوەی تابەکان (پەڕەی جیا دەکەنەوە)
  static const _store = -1, _workshop = -2, _reports = -3, _gas = -4, _places = -5, _shiftWork = -6, _announce = -7;

  /// گرووپی بەشەکان، بۆ ئەوەی هەر شتێک بە ئاسانی بدۆزرێتەوە و تێکەڵ نەبن
  /// ڕیز: کاری ڕۆژانە ← کارمەندان ← مووچە ← ئۆتۆمبێل ← ڕێکخستنی سیستەم
  static const _groups = <(String, List<int>)>[
    ('کاری ڕۆژانە', [4, 1, 3, _announce, _places, _shiftWork, 5]),
    ('ئۆتۆمبێل و مەخزەن', [7, _store, _gas, _workshop]),
    ('سیستەم', [9]),
  ];

  /// بەشەکانی دەرەوەی تابەکان
  static const _extras = <(IconData, String, int, int)>[
    (Icons.warehouse_rounded, 'مەخزەن', 0, _store),
    (Icons.local_gas_station_rounded, 'گاز', 0, _gas),
    (Icons.car_repair_rounded, 'وەرشە', 0, _workshop),
    (Icons.campaign_rounded, 'ئاگاداری', 0, _announce),
    (Icons.share_location_rounded, 'شوێنی کارکردن', 0, _places),
    (Icons.more_time_rounded, 'کۆنترۆڵی شەفت', 0, _shiftWork),
  ];

  void _openExtra(int i) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => switch (i) {
            _store => const StoreScreen(admin: true),
            _gas => const StoreScreen(admin: true, fuelOnly: true),
            _announce => AnnouncementsScreen(teams: _teams ?? const []),
            _places => const WorkPlacesScreen(),
            _shiftWork => const ShiftWorkScreen(),
            _ => const WorkshopScreen(admin: true),
          }));

  /// 🔎 گەڕانی خێرا: کارمەند، ئۆتۆمبێل و هەموو بەشەکان
  void _search() => QuickSearch.show(
        context,
        teams: _teams ?? const [],
        shifts: _shifts,
        sections: [
          // ٦ = سکاڵا (شاراوە)
          for (final (i, (icon, label, _)) in _sections.indexed)
            if (i != 6) (icon: icon, label: label, open: () => _goTab(i)),
          (icon: Icons.assessment_rounded, label: 'ڕاپۆرتەکان', open: () => _goTab(_reports)),
          (icon: Icons.how_to_reg_rounded, label: 'داواکاری ئەکاونت', open: () => _goTab(_accountRequests)),
          (icon: Icons.face_retouching_natural_rounded, label: 'وێنەی سەرەکی', open: () => _goTab(_faces)),
          (icon: Icons.swap_horiz_rounded, label: 'گۆڕینی ئۆتۆمبێل', open: () => _goTab(_swaps)),
          for (final (icon, label, _, i) in _extras) (icon: icon, label: label, open: () => _openExtra(i)),
        ],
      );

  /// کلیک لەسەر کارتێکی داشبۆرد
  void _openDash(String key) {
    final nav = Navigator.of(context);
    switch (key) {
      case 'pay':
        _goTab(5);
      case 'store':
        nav.push(MaterialPageRoute(builder: (_) => const StoreScreen(admin: true)));
      case 'fuel':
        nav.push(MaterialPageRoute(builder: (_) => const StoreReportScreen()));
      case 'workshop':
        nav.push(MaterialPageRoute(builder: (_) => const WorkshopScreen(admin: true)));
      case 'vehicles':
        _goTab(7);
      case 'docs':
        nav.push(MaterialPageRoute(builder: (_) => ExpiringDocsScreen(teams: _teams ?? const [], shifts: _shifts)));
    }
  }

  /// وێنەی سەرەکی لە ناو «داواکاری» دایە
  void _openFaces() => _goTab(_faces);

  void _openMap() =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => TrackingScreen(teams: _teams ?? const [], isAdmin: true)));

  Widget _content() {
    final teams = _teams;
    if (_error) return attErrorView('نەتوانرا بار بکرێت. ئایا فایلی SQL لە Supabase جێبەجێ کراوە؟', _loadBase);
    if (teams == null) return const Center(child: CircularProgressIndicator());
    return TabBarView(physics: const NeverScrollableScrollPhysics(), children: [
      StatsTab(
          teams: teams,
          shifts: _shifts,
          // پێشبینین (وێنە/تاقیکردنەوە): بێ Supabase
          preview: widget.preview == null ? null : const MonthStats(teams: [], topAbsent: [], days: [], pending: {}, closed: false),
          notSubmitted: _alerts?.notSubmitted.length,
          adminAlerts: _alerts,
          onAlert: _openKey,
          // کۆمپیوتەر: لیستی لای ڕاست هەموو بەشەکانی تێدایە، دووبارەکردنەوەی کارتەکان پێویست نییە
          menuGrid: MediaQuery.sizeOf(context).width < 1000,
          groups: _groups,
          onOpen: _openExtra,
          onRefresh: _reloadAlerts,
          dashboard: (m, tick, beside, below) => HomeDashboard(
            month: m,
            refresh: tick,
            beside: beside,
            below: below,
            loaders: widget.preview == null ? const HomeDashLoaders() : HomeDashLoaders.empty(),
            openRepairs: _alerts?.counts['repairs'] ?? 0,
            onOpen: _openDash,
          ),
          menu: [
        for (final (i, (icon, label, n)) in _sections.indexed)
          if (i != 0 && i != _summary && !_hidden.contains(i)) (icon, label, n, i),
        ..._extras,
      ]),
      _SubTabs(
        sub: _subs[1]!,
        parts: [
          (Icons.inbox_rounded, 'داواکاری', _pending),
          (Icons.event_busy_rounded, 'مۆڵەت', _pendingLeaves),
          (Icons.how_to_reg_rounded, 'ئەکاونت', _accountAsks),
          (Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی', _facesWaiting),
          (Icons.swap_horiz_rounded, 'گۆڕینی ئۆتۆمبێل', _swapsWaiting),
        ],
        children: [
          _RequestsTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
          LeavesTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
          AccountRequestsScreen(teams: teams, embedded: true, onChanged: _reloadAlerts),
          FaceReviewScreen(teams: teams, isAdmin: true, embedded: true),
          const VehicleSwapsScreen(embedded: true),
        ],
      ),
      // مۆڵەت و سکاڵا لە ناو «داواکاری» ن (_goTab)
      const SizedBox.shrink(),
      _SubTabs(
        sub: _subs[3]!,
        parts: [
          (Icons.groups_rounded, 'کارمەندان', 0),
          (Icons.manage_accounts_rounded, 'ئەکاونتەکان', 0),
        ],
        children: [
          _WorkersTab(teams: teams, shifts: _shifts),
          _UsersTab(teams: teams, shifts: _shifts),
        ],
      ),
      _DailyTab(teams: teams, shifts: _shifts),
      _SubTabs(
        sub: _subs[5]!,
        parts: const [
          (Icons.payments_rounded, 'مووچەی مانگ', 0),
          (Icons.query_stats_rounded, 'ڕاپۆرتەکان', 0),
        ],
        children: [
          _ReportTab(teams: teams, shifts: _shifts),
          ReportsHubScreen(teams: teams, shifts: _shifts, onTab: _goTab, embedded: true),
        ],
      ),
      const SizedBox.shrink(),
      VehiclesTab(shifts: _shifts),
      const SizedBox.shrink(),
      _SubTabs(
        sub: _subs[9]!,
        parts: const [
          (Icons.tune_rounded, 'ڕێکخستنی کار', 0),
          (Icons.toggle_on_rounded, 'کۆنترۆڵ', 0),
        ],
        children: [
          _SettingsTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
          const ControlTab(),
        ],
      ),
      const SizedBox.shrink(),
      SummaryTab(
        shifts: _shifts,
        teams: teams,
        weeklyLoader: widget.preview == null ? null : () async => null,
        alerts: _alerts ?? (widget.preview != null ? const AdminAlerts({}, []) : null),
        loader: widget.preview == null ? null : () async => ('', const <AttSubmission>[]),
        onOpen: _openKey,
        onFaces: _openFaces,
        onMap: (_teams?.isNotEmpty ?? false) ? _openMap : null,
        onSignOut: () => confirmSignOut(context),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 12,
        initialIndex: widget.initialTab,
        child: Builder(builder: (context) {
          final tabs = DefaultTabController.of(context);
          if (_tabs != tabs) {
            _tabs?.removeListener(_onTabChange);
            _tabs = tabs..addListener(_onTabChange);
          }
          return LayoutBuilder(
            builder: (context, c) => c.maxWidth >= 1000 ? _wide() : _narrow(),
          );
        }),
      ),
    );
  }

  /// مۆبایل: بەشە سەرەکییەکان لە خوارەوە (ئامار، ڕۆژانە، داواکاری، کارمەندان، کورتەی ئەمڕۆ).
  /// بەشەکانی تر لە «ئامار» ەوە دەکرێنەوە و دوگمەی گەڕانەوەیان هەیە.
  static const _primary = [0, 4, 1, 3, _summary];

  final _shell = GlobalKey<ScaffoldState>();

  Widget _narrow() => Builder(
    builder: (context) {
      final tabs = DefaultTabController.of(context);
      return AnimatedBuilder(
        animation: tabs,
        builder: (context, _) {
          final sections = _sections;
          final nav = _primary.indexOf(tabs.index);
          final home = tabs.index == 0;
          // دوگمەی گەڕانەوەی مۆبایل: هەر بەشێک ← ئامار (نەک داخستنی ئەپ)
          return PopScope(
            canPop: home,
            onPopInvokedWithResult: (didPop, _) {
              if (!didPop && !closeAppMenu(_shell)) tabs.index = 0;
            },
            child: Scaffold(
            key: _shell,
            appBar: AppBar(
              toolbarHeight: 66,
              titleSpacing: 0,
              // ☰ لە پەڕەی سەرەکی؛ لە بەشەکانی تر گەڕانەوە
              leading: home
                  ? const AppMenuButton()
                  : IconButton(
                      tooltip: 'گەڕانەوە',
                      icon: const Icon(Icons.arrow_back_rounded),
                      onPressed: () => tabs.index = 0,
                    ),
              title: Row(
                children: [
                  if (home) ...[
                    const AppLogo(size: 54),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(sections[tabs.index].$2, style: const TextStyle(fontSize: AppText.xl, height: 1.3)),
                        Text(
                          'ژینگەپارێزی کەلار',
                          style: TextStyle(
                            fontFamily: AppTheme.body,
                            fontSize: AppText.xs,
                            fontWeight: FontWeight.w500,
                            color: Color(0xB3FFFFFF),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                IconButton(
                  key: const Key('admin-search'),
                  tooltip: 'گەڕانی خێرا',
                  icon: const Icon(Icons.search_rounded),
                  onPressed: _search,
                ),
                const SizedBox(width: 4),
              ],
            ),
            drawer: AppDrawer(
              name: widget.me?.name ?? '',
              role: 'سەرپەرشتیار',
              sections: [
                SheetSection('کرێکاران', [
                  if (_teams?.isNotEmpty ?? false)
                    const SheetAction('map', Icons.map_rounded, 'نەخشەی کرێکاران', color: Color(0xFF2B6CB0)),
                  const SheetAction('faces', Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی',
                      color: Color(0xFFB7791F)),
                ]),
              ],
              counts: () => {'faces': _facesWaiting},
              onSelect: (v) => v == 'map' ? _openMap() : _openFaces(),
              onAccount: _openMyProfile,
              settings: SettingsRole.admin,
              help: const [HelpRole.admin],
            ),
            body: _content(),
            bottomNavigationBar: ProBottomNav(
              // بەشێک لە «ئامار» ەوە کرایەوە: «ئامار» دیار دەمێنێت
              currentIndex: nav < 0 ? 0 : nav,
              onTap: (n) => tabs.index = _primary[n],
              items: [
                for (final i in _primary)
                  ProNavItem(
                    label: switch (sections[i].$2) {
                      // هەمان ناوی بەشەکە لە هەموو شوێنێک
                      final l => l,
                    },
                    icon: sections[i].$1,
                    activeIcon: sections[i].$1,
                    badge: sections[i].$3,
                  ),
              ],
            ),
            ),
          );
        },
      );
    },
  );

  /// کۆمپیوتەر: پرۆفایل، پاسۆرد و وەشان (لە لیستی لای ڕاست)
  Future<void> _openMyProfile() async {
    final me = await AttendanceService.me().catchError((Object _) => null);
    if (!mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AdminProfileScreen(
        name: me?.name ?? '',
        phone: me?.phone ?? '',
        appBuild: appBuild,
        onSignOut: () => confirmSignOut(context),
      ),
    ));
  }

  /// پانیی ناوەڕۆک لە کۆمپیوتەر (بۆشایی ناوەوەی هەر پەڕەیەک ١٤ لە هەر لایەک)
  static const _contentWidth = 1268.0;

  /// کۆمپیوتەر: لیستی ئاسفاڵتی لای ڕاست + ناوەڕۆک
  Widget _wide() => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): _search,
      // Alt+← : گەڕانەوە بۆ بەشی پێشوو
      const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _back,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _search,
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
    body: Row(children: [
      _AdminSidebar(
        sections: _sections,
        groups: _groups,
        extras: _extras,
        onExtra: _openExtra,
        onFaces: _openFaces,
        onMap: (_teams?.isNotEmpty ?? false) ? _openMap : null,
        onProfile: _openMyProfile,
        onSignOut: () => confirmSignOut(context),
      ),
      Expanded(
        child: Column(children: [
          _AdminHeader(
              sections: _sections,
              onRefresh: _refreshAll,
              busy: _refreshing,
              onSearch: _search,
              onBack: _backStack.isEmpty ? null : _back),
          // ناوەڕۆک لە ناوەڕاست: بۆشایی هەردوو لا یەکسانە
          Expanded(
            child: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: _contentWidth), child: _content()),
            ),
          ),
        ]),
      ),
    ]),
  )));
}

/// لیستی لای سەرپەرشتیار: ئاسفاڵتی تاریک، بەشی هەڵبژێردراو هێڵێکی پرتەقاڵی وەک هێڵی شەقامی هەیە
class _AdminSidebar extends StatelessWidget {
  /// بەشەکان بە گرووپ: سەرەکی (ئامار، ئەمڕۆ) لە سەرەوە، پاشان هەر گرووپێک بە ناونیشانەوە
  List<Widget> _items(TabController tabs) {
    Widget tab(int i) => _SideItem(
        icon: sections[i].$1,
        label: sections[i].$2,
        badge: sections[i].$3,
        active: tabs.index == i,
        onTap: () => tabs.index = i);
    if (groups.isEmpty) return [for (var i = 0; i < sections.length; i++) tab(i)];
    final used = {for (final (_, ids) in groups) ...ids};
    return [
      for (var i = 0; i < sections.length; i++)
        // ٢ و ٦ (مۆڵەت، سکاڵا) لە ناو «داواکاری» ن
        if (!used.contains(i) && !_AdminAttendanceScreenState._hidden.contains(i)) tab(i),
      for (final (title, ids) in groups) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 10, 22, 2),
          child: Text(title,
              style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: Color(0xC7FFFFFF))),
        ),
        for (final i in ids)
          if (i >= 0)
            tab(i)
          else
            for (final e in extras)
              if (e.$4 == i) _SideItem(icon: e.$1, label: e.$2, onTap: () => onExtra?.call(i)),
      ],
    ];
  }

  const _AdminSidebar({
    required this.sections,
    required this.onFaces,
    required this.onSignOut,
    this.onMap,
    this.onProfile,
    this.groups = const [],
    this.extras = const [],
    this.onExtra,
  });

  final List<(IconData, String, int)> sections;

  /// گرووپەکان: (ناونیشان، ژمارەی بەشەکان)؛ ژمارەی نێگەتیڤ = [extras]
  final List<(String, List<int>)> groups;
  final List<(IconData, String, int, int)> extras;
  final void Function(int)? onExtra;
  final VoidCallback onFaces;
  final VoidCallback? onMap;
  final VoidCallback? onProfile;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return Container(
      width: 252,
      color: AppColors.asphalt,
      child: SafeArea(
        child: AnimatedBuilder(
          animation: tabs,
          builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Row(children: [
                const AppLogo(size: 48),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ژینگەپارێزی کەلار',
                        style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.lg, fontWeight: FontWeight.w800,
                            color: Colors.white, height: 1.3)),
                    Text('پانێڵی بەڕێوەبەر',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.sm, color: Color(0xB3FFFFFF))),
                  ]),
                ),
              ]),
            ),
            const Divider(color: AppColors.asphaltLine, height: 1),
            // هەموو لیستەکە دەخشێت، بۆ ئەوەی لە پەنجەرەی کورتدا هیچ بەشێک نەبڕدرێت
            Expanded(
              child: ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: [
                ..._items(tabs),
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 6),
                  child: Divider(color: AppColors.asphaltLine, height: 1),
                ),
                _SideItem(icon: Icons.face_retouching_natural_rounded, label: 'وێنەی سەرەکی', onTap: onFaces),
                if (onMap != null) _SideItem(icon: Icons.map_rounded, label: 'نەخشەی کرێکاران', onTap: onMap!),
                if (onProfile != null)
                  _SideItem(icon: Icons.account_circle_rounded, label: 'هەژمارەکەم', onTap: onProfile!),
                _SideItem(
                    icon: Icons.settings_rounded,
                    label: 'ڕێکخستنی ئەپ',
                    onTap: () => openSettings(context, SettingsRole.admin, help: const [HelpRole.admin])),
                _SideItem(icon: Icons.logout_rounded, label: 'چوونەدەرەوە', onTap: onSignOut),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// کارتی کەسێک: وێنە، ناو، چیپەکان (پیشە/تیم/شەفت)، ژمارەکان، بڕی پارە، مینیو
class PersonCard extends StatelessWidget {
  const PersonCard({
    super.key,
    required this.avatar,
    required this.name,
    this.chips = const [],
    this.stats = const [],
    this.footer,
    this.amount,
    this.menu,
    this.onTap,
    this.struck = false,
  });

  final Widget avatar;
  final String name;
  final List<(String, Color)> chips;
  final List<(String, String, Color)> stats;
  final String? footer;
  final String? amount;
  final Widget? menu;
  final VoidCallback? onTap;
  final bool struck;

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.symmetric(vertical: 5),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 4, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              avatar,
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Expanded(
                      child: Text(name,
                          style: TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: AppText.lg,
                              height: 1.35,
                              decoration: struck ? TextDecoration.lineThrough : null,
                              color: struck ? AppColors.muted : AppColors.ink)),
                    ),
                    if (amount != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8, end: 6),
                        child: Text(amount!,
                            style: TextStyle(
                                fontFamily: AppTheme.display, fontWeight: FontWeight.w800, fontSize: AppText.lg, color: AppColors.brand)),
                      ),
                  ]),
                  if (chips.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final (text, color) in chips)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                          decoration: BoxDecoration(
                            color: color.withValues(alpha: 0.08),
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                          ),
                          child: Text(text,
                              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: color.withValues(alpha: 0.9))),
                        ),
                    ]),
                  ],
                  if (stats.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      for (final (label, value, color) in stats) ...[
                        Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color)),
                        const SizedBox(width: 4),
                        Text(label, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                        const SizedBox(width: 14),
                      ],
                    ]),
                  ],
                  if (footer != null && footer!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(footer!, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ],
                ]),
              ),
              ?menu,
            ]),
          ),
        ),
      );
}

class _SideItem extends StatelessWidget {
  const _SideItem({required this.icon, required this.label, required this.onTap, this.active = false, this.badge = 0});

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : const Color(0xB3FFFFFF);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      child: Material(
        color: active ? const Color(0x14FFFFFF) : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: SizedBox(
            height: 40,
            child: Row(children: [
              // هێڵی ئاڵتوونی — هاوڕەنگی ئەڵقەی لۆگۆکە
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 4,
                height: active ? 22 : 0,
                decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 12),
              Icon(icon, size: 21, color: active ? AppColors.gold : fg),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(fontSize: AppText.md, fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: fg)),
              ),
              if (badge > 0)
                Container(
                  margin: const EdgeInsetsDirectional.only(end: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(AppRadius.xl)),
                  child: Text('$badge',
                      style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// سەرەوەی ناوەڕۆک لە کۆمپیوتەر: ناوی بەش + ڕۆژی ئەمڕۆ
class _AdminHeader extends StatelessWidget {
  const _AdminHeader({required this.sections, required this.onRefresh, required this.onSearch, this.busy = false, this.onBack});

  /// null = هیچ بەشێکی پێشوو نییە
  final VoidCallback? onBack;

  /// نوێکردنەوە لە کاردایە
  final bool busy;
  final List<(IconData, String, int)> sections;
  final VoidCallback onRefresh;
  final VoidCallback onSearch;


  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    final now = DateTime.now();
    return AnimatedBuilder(
      animation: tabs,
      builder: (context, _) => Container(
        padding: const EdgeInsets.symmetric(vertical: 16),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: AppColors.paper,
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        // هەمان پانیی ناوەڕۆک: ناونیشان و کارتەکان لە یەک هێڵدان
        child: Container(
          constraints: const BoxConstraints(maxWidth: _AdminAttendanceScreenState._contentWidth),
          padding: const EdgeInsets.symmetric(horizontal: 14),
          child: Row(children: [
          if (onBack != null) ...[
            IconButton.outlined(
              key: const Key('admin-back'),
              tooltip: 'گەڕانەوە (Alt+←)',
              style: IconButton.styleFrom(side: BorderSide(color: AppColors.line), backgroundColor: AppColors.surface),
              onPressed: onBack,
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Text(sections[tabs.index].$2, style: Theme.of(context).textTheme.headlineSmall),
          ),
          // دوگمەیەک وەک خانەی گەڕان (Ctrl+K)
          OutlinedButton(
            key: const Key('admin-search'),
            onPressed: onSearch,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.muted,
              backgroundColor: AppColors.surface,
              side: BorderSide(color: AppColors.line),
              minimumSize: const Size(260, 44),
              alignment: AlignmentDirectional.centerStart,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: const [
              Icon(Icons.search_rounded, size: 20),
              SizedBox(width: 8),
              Text('گەڕان…'),
              SizedBox(width: 60),
              Text('Ctrl+K', textDirection: TextDirection.ltr, style: TextStyle(fontSize: AppText.xs)),
            ]),
          ),
          const SizedBox(width: 16),
          Text(kuLongDate(now, year: true),
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: AppColors.muted)),
          const SizedBox(width: 8),
          IconButton(
            tooltip: 'نوێکردنەوە',
            onPressed: busy ? null : onRefresh,
            icon: busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.4))
                : const Icon(Icons.refresh_rounded),
          ),
        ]),
        ),
      ),
    );
  }
}

String _teamName(List<AttTeam> teams, String key) =>
    teams.firstWhere((t) => t.key == key, orElse: () => AttTeam(key: key, name: key)).name;

String _shiftName(List<AttShift> shifts, String key) =>
    shifts.firstWhere((s) => s.key == key, orElse: () => AttShift(key: key, name: key)).name;

/// پرسیار پێش چوونەدەرەوە
Future<void> confirmSignOut(BuildContext context) async {
  if (DutyService.instance.active) {
    attSnack(context, 'سەرەتا کۆتایی بە دەوامەکەت بهێنە', ok: false);
    return;
  }
  final yes = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AttAlert(
        title: const Text('چوونەدەرەوە؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('چوونەدەرەوە')),
        ],
      ),
    ),
  );
  if (yes == true) await AuthService.signOut();
}
