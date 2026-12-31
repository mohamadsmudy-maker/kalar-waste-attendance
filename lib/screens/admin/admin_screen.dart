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
import '../places/places_screen.dart';
import 'announcements_screen.dart';
import 'shift_work_screen.dart';
import '../../services/announcement_service.dart';
import '../../services/payout_service.dart';
import '../payout_screen.dart';
import '../../services/attendance_pdf_service.dart';
import '../doc_print.dart';
import '../../services/attendance_sheet_excel.dart';
import '../../services/payroll_excel.dart';
import '../../services/payroll_order.dart';
import '../../services/staff_list_excel.dart';
import '../../services/push_service.dart';
import '../../services/server_clock.dart';
import '../../services/features.dart';
import '../../services/month_lists.dart';
import '../../services/app_settings.dart';
import '../../services/admin_tools.dart';
import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/fine_doc_pdf.dart';
import '../../services/auth_service.dart';
import '../../services/duty_service.dart';
import '../../services/ops_service.dart';
import '../../services/backup_service.dart';
import '../../services/badge_pdf.dart';
import 'home_dashboard.dart';
import 'staff_reports.dart';
import 'staff_complaints_tab.dart';
import '../../widgets/app_drawer.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_screen.dart';
import 'dashboard_screen.dart';
import 'reports_hub_screen.dart';
import '../face_review_screen.dart';
import '../tracking_screen.dart';
import 'account_requests_screen.dart';
import 'admin_profile_screen.dart';
import '../action_sheet.dart';
import 'backup_screen.dart';
import 'vehicle_profile_screen.dart';
import 'vehicle_zones_screen.dart';
import 'control_tab.dart';
import 'duty_review_screen.dart';
import 'exchange_rate_card.dart';
import 'fine_reasons_card.dart';
import 'holidays_card.dart';
import 'leaves_tab.dart';
import 'payroll_export_sheet.dart';
import 'payroll_import_screen.dart';
import 'quick_search.dart';
import 'excel_import_screen.dart';
import 'excel_lists_panel.dart';
import 'staff_import_screen.dart';
import '../../services/import_lists.dart';
import 'stats_tab.dart';
import '../reports/people_report_screens.dart';
import '../../services/store_report.dart' show ReportRange, ReportSpan;
import 'readiness_screen.dart';
import 'weekly_screen.dart';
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
      _openFromPage(key);
      _loadBase();
    });
  }

  // ═══ کۆمپیوتەر: پەڕەکان لە تەنیشت لیستی لای ڕاستەوە دەکرێنەوە ═══
  // مەخزەن، وەرشە، نەخشە، پرۆفایل… هەموویان لە ناوچەی ناوەڕۆکدان، بۆیە لیستەکە هەمیشە دیارە.
  final _pages = GlobalKey<NavigatorState>();
  final _watch = _PageWatch();

  /// مۆبایل: هەموو شاشەکە؛ کۆمپیوتەر: ناوچەی ناوەڕۆک
  NavigatorState get _nav => _pages.currentState ?? Navigator.of(context);
  bool get _pageOpen => _pages.currentState != null && _watch.stack.length > 1;

  Future<T?> _push<T>(Widget page, {String? name}) =>
      _nav.push<T>(MaterialPageRoute(settings: RouteSettings(name: name), builder: (_) => page));

  /// پەڕە کراوەکان دادەخات، تا [keep]. false = پەڕەیەک ڕێگەی نەدا (گۆڕانکاریی پاشەکەوت نەکراو)
  Future<bool> _closePages({String? keep}) async {
    while (_pageOpen) {
      final top = _watch.stack.last;
      if (keep != null && top.settings.name == keep) return true;
      await _pages.currentState!.maybePop();
      if (!mounted || (_watch.stack.isNotEmpty && identical(_watch.stack.last, top))) return false;
    }
    return true;
  }

  /// بەشێک لە ناو پەڕەیەکی کراوەوە: سەرەتا پەڕەکان دادەخرێن
  Future<void> _openFromPage(String key) async {
    final me = ModalRoute.of(context);
    if (me != null && !me.isCurrent) Navigator.of(context).popUntil((r) => r == me);
    if (await _closePages()) _openKey(key);
  }

  /// بەشی پەیوەندیدار بە ئاگادارییەک دەکاتەوە
  void _openKey(String key) {
    // چاودێرێک ئاگادارییەکی بڵاو کردەوە
    if (key.startsWith('ann-sup-')) {
      _openExtra(_announce);
      return;
    }
    // 🚀 ئامادەبوونی خستنەکار: کلیک لەسەر ناوێک
    if (key.startsWith('ready:')) {
      _openReady(key);
      return;
    }
    // 🛟 شەفتێک ڕاگیرا: سێرڤەر خۆی ئاگاداریی ناردووە
    if (key.startsWith('nt-hold-')) {
      _openExtra(_review);
      return;
    }
    switch (key) {
      case 'requests' || 'overtime':
        _goTab(1);
      case 'leaves':
        _goTab(2);
      case 'not_submitted':
        _goTab(4);
      case 'complaints':
        _goTab(6);
      case 'repairs':
        _goTab(7);
      case 'faces':
        _goTab(_faces);
      case 'accounts' || 'devices':
        _goTab(_accountRequests);
      case 'weekly':
        _push(WeeklyScreen(teams: _teams ?? const [], shifts: _shifts));
      case 'monthly':
        _push(const StatsDashboardScreen());
      case 'tab_workers':
        _goTab(3);
      case 'tab_vehicles':
        _goTab(7);
      case 'tab_accounts':
        _goTab(8);
      case 'store':
        _openExtra(_store);
      case 'backup':
        _push(const BackupScreen());
      case 'mfa':
        _push(const MfaSettingsScreen());
      case 'lots':
        _push(const StoreLotsScreen(keeper: true));
      case 'swaps':
        _goTab(_swaps);
      case 'staff_complaints':
        _goTab(_staffComplaints);
      case 'expiring':
        _push(ExpiringDocsScreen(teams: _teams ?? const [], shifts: _shifts));
      case 'review' || 'holds':
        _openExtra(_review);
      case 'hours':
        _goTab(9);
      case 'places':
        _openExtra(_places);
      default:
        _openMap();
    }
  }

  /// «ready:جۆر:کلیل» ← کەسەکە، ئۆتۆمبێلەکە، یان بەشەکە
  Future<void> _openReady(String key) async {
    final [_, kind, id] = key.split(':');
    final person = int.tryParse(id);
    switch (kind) {
      case 'workers_no_account' || 'supervisors_no_account' || 'staff_no_account' || 'workers_no_login' || 'workers_no_photo'
          when person != null:
        // ئەکاونت و QR، کە وێنەی سەرەکییش لەوێیە
        _push(WorkerProfileScreen(
            workerId: person, initialTab: 3, mode: ProfileMode.admin, teams: _teams ?? const [], shifts: _shifts));
      case 'bad_phone' when person != null:
        _push(WorkerProfileScreen(
            workerId: person, initialTab: 1, mode: ProfileMode.admin, teams: _teams ?? const [], shifts: _shifts));
      case 'vehicles_no_zone' when person != null:
        _push(VehicleZonesScreen(focusVehicleId: person));
      case 'vehicles_no_driver' when person != null:
        try {
          final v = (await VehicleService.overview()).where((v) => v.id == person).firstOrNull;
          if (!mounted) return;
          if (v == null) {
            _goTab(7);
          } else {
            _push(VehicleProfileScreen(info: v, shifts: _shifts));
          }
        } catch (e) {
          if (mounted) attSnack(context, friendlyError(e), ok: false);
        }
      case 'shifts_no_hours' || 'shifts_long':
        _goTab(9);
      case 'teams_no_area':
        _openExtra(_places);
      default:
        _goTab(3);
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
      // 💾 کۆمپیوتەر: ڕۆژی جارێک یەدەگی تەواو
      AutoBackup.start();
      // ئاگادارییەکان: هەر ٥ خولەک جارێک؛ شتی نوێ ← ئاگادارکردنەوەی مۆبایل
      AdminAlerts.startPolling((a) {
        if (mounted) setState(() => _alerts = a);
      });
      AdminAlerts.tapped.addListener(_onAlertTap);
      AdminAlerts.decided.addListener(_reloadAlerts);
      _onAlertTap();
      // Firebase: ئاگادارکردنەوە تەنانەت کاتێک ئەپەکە داخراوە (ئەگەر ڕێکخرابێت)
      PushService.startForAdmin();
    }
  }

  @override
  void dispose() {
    AdminAlerts.tapped.removeListener(_onAlertTap);
    AdminAlerts.decided.removeListener(_reloadAlerts);
    AdminAlerts.stopPolling();
    AutoBackup.stop();
    for (final n in _subs.values) {
      n.dispose();
    }
    _tabs?.removeListener(_onTabChange);
    super.dispose();
  }

  int _alertsAsk = 0;

  /// ئاگادارییەکان دووبارە (دوای هەر بڕیارێک: AdminAlerts.recount)
  Future<void> _reloadAlerts() async {
    if (widget.preview != null) return;
    final ask = ++_alertsAsk;
    try {
      final a = await AdminAlerts.load();
      // دوو بڕیار بەدوای یەکدا: وەڵامی کۆن کە درەنگ دێت ژمارەکە بەرز ناکاتەوە
      if (mounted && a != null && ask == _alertsAsk) setState(() => _alerts = a);
    } catch (e) {
      debugPrint('⚠️ admin alerts: $e');
    }
  }

  /// داواکاری و مۆڵەت: ژمارەی بەشەکە و کۆی «ئامار» پێکەوە
  void _onDecided() {
    _loadBase();
    _reloadAlerts();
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
  static const _accountRequests = -4, _faces = -5, _swaps = -6, _staffComplaints = -7;
  static const _inside = <int, (int, int)>{
    1: (1, 0), 2: (1, 1), 6: (1, 0), _accountRequests: (1, 2), _faces: (1, 3), _swaps: (1, 4), _staffComplaints: (1, 5),
    3: (3, 0), 8: (3, 1),
    5: (5, 0), _reports: (5, 1),
    9: (9, 0), 10: (9, 1),
  };

  /// تابە شاراوەکان (لە ناو بەشێکی تردان)
  static const _hidden = {2, 6, 8, 10};
  final _subs = {for (final h in [1, 3, 5, 9]) h: ValueNotifier<int>(0)};

  /// تابێک دەکاتەوە؛ ئەگەر لە ناو بەشێکی تر بێت، ئەو بەشە و دوگمەکەی دەکاتەوە
  void _goTab(int t) {
    // کۆمپیوتەر: پەڕەیەک لەسەر بەشەکەیە، یەکەم جار دادەخرێت
    if (_pageOpen) {
      _closePages().then((ok) {
        if (ok) _goTab(t);
      });
      return;
    }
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
    if (_pageOpen) {
      _pages.currentState!.maybePop();
      return;
    }
    if (_backStack.isEmpty) return;
    _goingBack = true;
    _tabs?.animateTo(_backStack.removeLast());
  }

  /// بەشەکانی پانێڵ: ئایکۆن، ناو، ژمارەی چاوەڕوان
  List<(IconData, String, int)> get _sections => [
    (Icons.insights_rounded, 'ئامار', _alerts?.total ?? 0),
    (Icons.inbox_rounded, 'داواکاری', _pending + _pendingLeaves + _accountAsks + _facesWaiting + _swapsWaiting + _staffAsks),
    (Icons.event_busy_rounded, 'مۆڵەت', _pendingLeaves),
    (Icons.groups_rounded, 'کارمەندان', 0),
    (Icons.today_rounded, 'ڕۆژانە', 0),
    (Icons.payments_rounded, 'ڕاپۆرت', 0),
    (Icons.campaign_rounded, 'سکاڵاکان', 0), // شاراوە: سکاڵا لابراوە
    (Icons.local_shipping_rounded, 'ئۆتۆمبێلەکان', 0),
    (Icons.manage_accounts_rounded, 'ئەکاونتەکان', 0),
    (Icons.tune_rounded, 'ڕێکخستن', 0),
    (Icons.toggle_on_rounded, 'کۆنترۆڵ', 0),
  ];

  /// داواکاری ئەکاونت و مۆبایلی نوێ
  int get _accountAsks => (_alerts?.counts['accounts'] ?? 0) + (_alerts?.counts['devices'] ?? 0);
  int get _facesWaiting => _alerts?.counts['faces'] ?? 0;
  int get _swapsWaiting => _alerts?.counts['swaps'] ?? 0;
  int get _staffAsks => _alerts?.counts['staff_complaints'] ?? 0;
  int get _reviewWaiting => (_alerts?.counts['review'] ?? 0) + (_alerts?.counts['holds'] ?? 0);

  /// بەشەکانی دەرەوەی تابەکان (پەڕەی جیا دەکەنەوە)
  static const _store = -1, _workshop = -2, _reports = -3, _gas = -4, _places = -5, _shiftWork = -6, _announce = -7, _map = -8;

  /// کورتەڕێکانی «سیستەم»: بۆ بەشێکی ناوەوە دەچن (ئەکاونت، وێنەی سەرەکی) یان پەڕەیەک (Excel)
  static const _accountsLink = -9, _facesLink = -10, _excelLists = -11;

  /// 👁 هاتنی نائاسایی کە چاوەڕێی بڕیارە. کۆمپیوتەر: لیستی لای ڕاست؛ مۆبایل: ☰ و «ئاگادارییەکان»
  /// (خشتەی ماڵەوە 4 بە 4 پڕە و نەخشە لە کۆتاییەکەیەتی)
  static const _review = -12;

  /// گرووپی بەشەکان، بۆ ئەوەی هەر شتێک بە ئاسانی بدۆزرێتەوە و تێکەڵ نەبن
  /// ڕیز: کاری ڕۆژانە ← کارمەندان ← مووچە ← ئۆتۆمبێل ← ڕێکخستنی سیستەم
  static const _groups = <(String, List<int>)>[
    ('کاری ڕۆژانە', [4, 1, 3, _announce, _places, _shiftWork, 5, _map]),
    ('ئۆتۆمبێل و مەخزەن', [7, _store, _gas, _workshop]),
    ('سیستەم', [9, _accountsLink, _facesLink, _excelLists]),
  ];

  /// بەشەکانی دەرەوەی تابەکان
  List<(IconData, String, int, int)> get _extras => [
    (Icons.warehouse_rounded, 'مەخزەن', 0, _store),
    (Icons.local_gas_station_rounded, 'گاز', 0, _gas),
    (Icons.car_repair_rounded, 'وەرشە', 0, _workshop),
    (Icons.rule_rounded, 'پێداچوونەوەی هاتن', _reviewWaiting, _review),
    (Icons.campaign_rounded, 'ئاگاداری', 0, _announce),
    (Icons.share_location_rounded, 'شوێنی ناردن و کار', 0, _places),
    (Icons.more_time_rounded, 'کۆنترۆڵی شەفت', 0, _shiftWork),
    // بێ تیم، نەخشەکە هیچی بۆ پیشاندان نییە
    if (_teams?.isNotEmpty ?? false) (Icons.map_rounded, 'نەخشەی کرێکاران', 0, _map),
    (Icons.manage_accounts_rounded, 'ئەکاونتەکان', _accountAsks, _accountsLink),
    (Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی', _facesWaiting, _facesLink),
    (Icons.table_view_rounded, 'لیستەکان بە Excel', 0, _excelLists),
  ];

  Future<void> _openExtra(int i) async {
    if (i == _accountsLink) return _goTab(8);
    if (i == _facesLink) return _goTab(_faces);
    final name = '${_PageWatch.section}$i';
    // هەمان بەش کراوەیە: تەنها پەڕەکانی ناوەوەی دادەخرێن
    if (_pageOpen && (!await _closePages(keep: name) || _watch.open == i)) return;
    await _push(
      switch (i) {
        _store => const StoreScreen(admin: true),
        _gas => const StoreScreen(admin: true, fuelOnly: true),
        _announce => AnnouncementsScreen(teams: _teams ?? const []),
        _places => const PlacesScreen(),
        _shiftWork => const ShiftWorkScreen(),
        _review => DutyReviewScreen(teams: _teams ?? const [], shifts: _shifts),
        _map => TrackingScreen(teams: _teams ?? const [], isAdmin: true),
        _excelLists => const ExcelListsScreen(),
        _ => const WorkshopScreen(admin: true),
      },
      name: name,
    );
    // ژمارەی چاوەڕوانەکان دوای بڕیارەکان
    if (i == _review && mounted) await _reloadAlerts();
  }

  /// لیستی لای ڕاست: پەڕەیەکی هەژمار یان ڕێکخستن
  Future<void> _fromSide(void Function() open) async {
    if (await _closePages()) open();
  }

  /// 🔎 گەڕانی خێرا: کارمەند، ئۆتۆمبێل و هەموو بەشەکان
  void _search() => QuickSearch.show(
        // ئەنجامەکە (پرۆفایلی کارمەند، ئۆتۆمبێل) لە تەنیشت لیستی لای ڕاستەوە دەکرێتەوە
        _nav.context,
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
          (icon: Icons.record_voice_over_rounded, label: 'سکاڵای کارمەندان', open: () => _goTab(_staffComplaints)),
          for (final (icon, label, _, i) in _extras)
            // ئەکاونت و وێنەی سەرەکی لە سەرەوە هەن
            if (i != _accountsLink && i != _facesLink) (icon: icon, label: label, open: () => _openExtra(i)),
        ],
      );

  /// کلیک لەسەر کارتێکی داشبۆرد
  void _openDash(String key) {
    switch (key) {
      case 'pay':
        _goTab(5);
      case 'store':
        _openExtra(_store);
      case 'fuel':
        _push(const StoreReportScreen());
      case 'workshop':
        _openExtra(_workshop);
      case 'vehicles':
        _goTab(7);
      case 'docs':
        _push(ExpiringDocsScreen(teams: _teams ?? const [], shifts: _shifts));
    }
  }

  /// وێنەی سەرەکی لە ناو «داواکاری» دایە
  void _openFaces() => _goTab(_faces);

  void _openMap() => _openExtra(_map);

  Widget _content() {
    final teams = _teams;
    if (_error) return attErrorView('نەتوانرا بار بکرێت. ئایا فایلی SQL لە Supabase جێبەجێ کراوە؟', _loadBase);
    if (teams == null) return const Center(child: CircularProgressIndicator());
    return TabBarView(physics: const NeverScrollableScrollPhysics(), children: [
      ProLane(
          child: StatsTab(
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
          onWeekly: () => _openKey('weekly'),
          // تەنها تا هەموو خاڵەکان تەواو دەبن
          notice: widget.preview == null ? ReadinessCard(onOpen: _openKey) : null,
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
          if (i != 0 && !_hidden.contains(i)) (icon, label, n, i),
        for (final e in _extras) if (e.$4 != _review) e,
      ])),
      _SubTabs(
        sub: _subs[1]!,
        parts: [
          (Icons.inbox_rounded, 'داواکاری', _pending),
          (Icons.event_busy_rounded, 'مۆڵەت', _pendingLeaves),
          (Icons.how_to_reg_rounded, 'ئەکاونت', _accountAsks),
          (Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی', _facesWaiting),
          (Icons.swap_horiz_rounded, 'گۆڕینی ئۆتۆمبێل', _swapsWaiting),
          (Icons.record_voice_over_rounded, 'سکاڵای کارمەندان', _staffAsks),
        ],
        children: [
          _RequestsTab(teams: teams, shifts: _shifts, onChanged: _onDecided),
          LeavesTab(teams: teams, shifts: _shifts, onChanged: _onDecided),
          AccountRequestsScreen(teams: teams, embedded: true, onChanged: _reloadAlerts),
          FaceReviewScreen(teams: teams, isAdmin: true, embedded: true),
          const VehicleSwapsScreen(embedded: true),
          StaffComplaintsTab(onChanged: _reloadAlerts),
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
      ProLane(child: _DailyTab(teams: teams, shifts: _shifts)),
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
      ProLane(child: VehiclesTab(shifts: _shifts)),
      const SizedBox.shrink(),
      _SubTabs(
        sub: _subs[9]!,
        parts: const [
          (Icons.tune_rounded, 'ڕێکخستنی کار', 0),
          (Icons.toggle_on_rounded, 'کۆنترۆڵ', 0),
        ],
        children: [
          _SettingsTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
          ControlTab(onOpen: _openFromPage),
        ],
      ),
      const SizedBox.shrink(),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 11,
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

  /// مۆبایل: بەشە سەرەکییەکان لە خوارەوە (ئامار، ڕۆژانە، داواکاری، کارمەندان، ڕاپۆرت).
  /// بەشەکانی تر لە «ئامار» ەوە دەکرێنەوە و دوگمەی گەڕانەوەیان هەیە.
  static const _primary = [0, 4, 1, 3, 5];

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
                  const SheetAction('review', Icons.rule_rounded, 'پێداچوونەوەی هاتن', color: Color(0xFFC25E00)),
                  const SheetAction('faces', Icons.face_retouching_natural_rounded, 'وێنەی سەرەکی',
                      color: Color(0xFFB7791F)),
                ]),
              ],
              counts: () => {'faces': _facesWaiting, 'review': _reviewWaiting},
              onSelect: (v) => switch (v) {
                'map' => _openMap(),
                'review' => _openExtra(_review),
                _ => _openFaces(),
              },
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
    await _push(AdminProfileScreen(
      name: me?.name ?? '',
      phone: me?.phone ?? '',
      appBuild: appBuild,
      onSignOut: () => confirmSignOut(context),
    ));
  }

  /// کۆمپیوتەر: لیستی ئاسفاڵتی لای ڕاست + ناوەڕۆک
  Widget _wide() => CallbackShortcuts(
    bindings: {
      const SingleActivator(LogicalKeyboardKey.keyK, control: true): _search,
      // Alt+← : گەڕانەوە بۆ بەشی پێشوو
      const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): _back,
      const SingleActivator(LogicalKeyboardKey.keyK, meta: true): _search,
      // Ctrl+B : داخستن/کردنەوەی لیستی لای ڕاست
      const SingleActivator(LogicalKeyboardKey.keyB, control: true): () =>
          AppSettings.setSideCollapsed(!AppSettings.sideCollapsed.value),
    },
    child: Focus(
      autofocus: true,
      child: Scaffold(
    body: Row(children: [
      _AdminSidebar(
        sections: _sections,
        // ئەکاونت لە ناو «کارمەندان» ی هەمان لیستە؛ لێرە جێی نییە
        groups: [
          for (final (t, ids) in _groups)
            (t, [for (final i in ids) if (i != _accountsLink) ...[i, if (i == 1) _review]]),
        ],
        extras: _extras,
        watch: _watch,
        onTab: _goTab,
        onExtra: _openExtra,
        onProfile: () => _fromSide(_openMyProfile),
        onSettings: () => _fromSide(() => openSettings(_nav.context, SettingsRole.admin, help: const [HelpRole.admin])),
        onSignOut: () => confirmSignOut(context),
        name: widget.me?.name ?? '',
      ),
      Expanded(
        child: LayoutBuilder(builder: (context, area) {
          final mq = MediaQuery.of(context);
          return MediaQuery(
            // پەڕەکان پانیی ناوچەی خۆیان دەبینن، نەک هی هەموو پەنجەرەکە
            data: mq.copyWith(size: Size(area.maxWidth, mq.size.height)),
            // سەرپەڕەی ڕووناک بۆ هەموو پەڕەکانی ئەم ناوچەیە (ProBar)
            child: Theme(
              data: ProDesk.theme(Theme.of(context)),
              child: NavigatorPopHandler(
              onPopWithResult: (_) => _pages.currentState?.maybePop(),
              child: Navigator(
                key: _pages,
                observers: [_watch],
                onDidRemovePage: (_) {},
                pages: [
                  MaterialPage<void>(
                    key: const ValueKey('sections'),
                    child: Column(children: [
                      _AdminHeader(
                          sections: _sections,
                          withTabs: _subs.keys.toSet(),
                          onRefresh: _refreshAll,
                          busy: _refreshing,
                          onSearch: _search,
                          onBack: _backStack.isEmpty ? null : _back),
                      Expanded(child: _content()),
                    ]),
                  ),
                ],
              ),
            ),
            ),
          );
        }),
      ),
    ]),
  )));
}

/// پەڕە کراوەکانی ناوچەی ناوەڕۆک (کۆمپیوتەر)، بۆ ئەوەی لیستی لای ڕاست بزانێت لە کوێین
class _PageWatch extends NavigatorObserver {
  static const section = 'section:';

  final stack = <Route<dynamic>>[];
  final changes = ValueNotifier<int>(0);

  /// بەشی دەرەوەی تابەکان کە ئێستا کراوەیە (مەخزەن، وەرشە…)
  int? get open {
    for (final r in stack) {
      final n = r.settings.name;
      if (n != null && n.startsWith(section)) return int.tryParse(n.substring(section.length));
    }
    return null;
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    if (previousRoute == null) {
      // پەڕەی بنەڕەت: لە کاتی دروستکردنی ڕووکارەکەدایە، هێشتا هیچ شتێک نەگۆڕاوە
      stack
        ..clear()
        ..add(route);
      return;
    }
    stack.add(route);
    changes.value++;
  }

  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) => _gone(route);

  @override
  void didRemove(Route<dynamic> route, Route<dynamic>? previousRoute) => _gone(route);

  @override
  void didReplace({Route<dynamic>? newRoute, Route<dynamic>? oldRoute}) {
    final i = oldRoute == null ? -1 : stack.indexOf(oldRoute);
    if (i < 0 || newRoute == null) return;
    stack[i] = newRoute;
    changes.value++;
  }

  void _gone(Route<dynamic> route) {
    if (stack.remove(route)) changes.value++;
  }
}

/// لیستی لای سەرپەرشتیار: ئاسفاڵتی تاریک، بەشی هەڵبژێردراو هێڵێکی ئاڵتوونی هەیە
class _AdminSidebar extends StatelessWidget {
  /// بەشەکان بە گرووپ: «ئامار» لە سەرەوە، پاشان هەر گرووپێک بە ناونیشانەوە
  List<Widget> _items(TabController tabs, double height, {bool mini = false}) {
    Widget tab(int i) => _SideItem(
        mini: mini,
        height: height,
        icon: sections[i].$1,
        label: sections[i].$2,
        badge: sections[i].$3,
        active: tabs.index == i && watch.open == null,
        onTap: () => onTab(i));
    if (groups.isEmpty) return [for (var i = 0; i < sections.length; i++) tab(i)];
    final used = {for (final (_, ids) in groups) ...ids};
    return [
      for (var i = 0; i < sections.length; i++)
        // ٢ و ٦ (مۆڵەت، سکاڵا) لە ناو «داواکاری» ن
        if (!used.contains(i) && !_AdminAttendanceScreenState._hidden.contains(i)) tab(i),
      for (final (title, ids) in groups) ...[
        if (mini)
          // داخراو: ناونیشانی گرووپ دەبێتە هێڵێکی کورت
          Container(
            height: _titleHeight,
            alignment: Alignment.center,
            child: Container(width: 28, height: 1, color: AppColors.asphaltLine),
          )
        else
        // ناونیشانی گرووپ: بچووک و کاڵ بە هێڵێکەوە، تا وەک بەشێک نەبینرێت
        Container(
          height: _titleHeight,
          padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 20, 4),
          alignment: AlignmentDirectional.bottomStart,
          child: Row(children: [
            Text(title,
                style: const TextStyle(
                    fontSize: AppText.xs, height: 1.4, fontWeight: FontWeight.w700, color: Color(0x99FFFFFF))),
            const SizedBox(width: 10),
            const Expanded(child: Divider(color: AppColors.asphaltLine, height: 1)),
          ]),
        ),
        for (final i in ids)
          if (i >= 0)
            tab(i)
          else
            for (final e in extras)
              if (e.$4 == i)
                _SideItem(
                    mini: mini,
                    height: height,
                    icon: e.$1,
                    label: e.$2,
                    // ئەوانی تر لە ژمارەی «داواکاری»دا هەن
                    badge: i == _AdminAttendanceScreenState._review ? e.$3 : 0,
                    active: watch.open == i,
                    onTap: () => onExtra?.call(i)),
      ],
    ];
  }

  const _AdminSidebar({
    required this.sections,
    required this.watch,
    required this.onTab,
    required this.onProfile,
    required this.onSettings,
    required this.onSignOut,
    this.name = '',
    this.groups = const [],
    this.extras = const [],
    this.onExtra,
  });

  final List<(IconData, String, int)> sections;

  /// گرووپەکان: (ناونیشان، ژمارەی بەشەکان)؛ ژمارەی نێگەتیڤ = [extras]
  final List<(String, List<int>)> groups;
  final List<(IconData, String, int, int)> extras;
  final void Function(int)? onExtra;
  static const _titleHeight = 28.0;

  final _PageWatch watch;
  final ValueChanged<int> onTab;
  final VoidCallback onProfile, onSettings, onSignOut;

  /// ناوی خاوەنی هەژمار، بۆ کارتی خوارەوە
  final String name;

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([tabs, watch.changes, AppSettings.sideCollapsed]),
      builder: (context, _) {
        final collapsed = AppSettings.sideCollapsed.value;
        final toggle = IconButton(
          key: const Key('side-toggle'),
          tooltip: collapsed ? 'کردنەوەی لیست (Ctrl+B)' : 'داخستنی لیست (Ctrl+B)',
          color: const Color(0xB3FFFFFF),
          visualDensity: VisualDensity.compact,
          constraints: const BoxConstraints.tightFor(width: 40, height: 40),
          padding: EdgeInsets.zero,
          onPressed: () => AppSettings.setSideCollapsed(!collapsed),
          icon: Icon(collapsed ? Icons.menu_open_rounded : Icons.menu_rounded, size: 22, textDirection: TextDirection.ltr),
        );
        return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      key: const Key('admin-side'),
      width: collapsed ? 76 : 252,
      clipBehavior: Clip.hardEdge,
      decoration: const BoxDecoration(color: AppColors.asphalt),
      // لە کاتی جووڵەدا: تا جێی ناوەکان نەبێتەوە هەر ئایکۆن پیشان دەدرێت
      child: LayoutBuilder(builder: (context, outer) {
        final mini = outer.maxWidth < 200;
        return SafeArea(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (mini)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 14, 0, 10),
                child: Column(children: [const AppLogo(size: 40), const SizedBox(height: 6), toggle]),
              )
            else
            // هەمان بەرزیی سەرپەڕەی پەڕەکان: هێڵەکانیان لە یەک ئاستدان
            Container(
              height: ProDesk.bar - 1,
              padding: const EdgeInsetsDirectional.fromSTEB(16, 0, 6, 0),
              child: Row(children: [
                const AppLogo(size: 46),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ژینگەپارێزی کەلار',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.fade,
                        style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.lg, fontWeight: FontWeight.w800,
                            color: Colors.white, height: 1.3)),
                    Text('پانێڵی بەڕێوەبەر',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.sm, height: 1.4, color: Color(0xB3FFFFFF))),
                  ]),
                ),
                toggle,
              ]),
            ),
            const Divider(color: AppColors.asphaltLine, height: 1),
            // پەنجەرەی کورت: ڕیزەکان کەمێک نزیکتر دەبنەوە تا هەموو بەشەکان پێکەوە دیار بن؛
            // ئەگەر هێشتا جێیان نەبێتەوە، لیستەکە دەخشێت
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final titles = groups.length * _titleHeight;
                final rows = _items(tabs, 0).whereType<_SideItem>().length;
                final height = ((box.maxHeight - 16 - titles) / rows - _SideItem.gap).clamp(32.0, 40.0);
                // وێنەی سەرەکی لە گرووپی «سیستەم» دایە
                return ListView(padding: const EdgeInsets.symmetric(vertical: 8), children: _items(tabs, height, mini: mini));
              }),
            ),
            // هەژمار هەمیشە لە خوارەوە دیارە، بێ ئەوەی لیستەکە بخشێنرێت
            const Divider(color: AppColors.asphaltLine, height: 1),
            if (mini)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(children: [
                  _SideItem(mini: true, icon: Icons.account_circle_rounded, label: 'هەژمارەکەم', onTap: onProfile),
                  _SideItem(mini: true, icon: Icons.settings_rounded, label: 'ڕێکخستنی ئەپ', onTap: onSettings),
                  _SideItem(mini: true, icon: Icons.logout_rounded, label: 'چوونەدەرەوە', onTap: onSignOut),
                ]),
              )
            else
            Padding(
              padding: const EdgeInsetsDirectional.fromSTEB(10, 8, 6, 8),
              child: Row(children: [
                Expanded(child: _account()),
                IconButton(
                  key: const Key('side-settings'),
                  tooltip: 'ڕێکخستنی ئەپ',
                  color: const Color(0xB3FFFFFF),
                  onPressed: onSettings,
                  icon: const Icon(Icons.settings_rounded, size: 21),
                ),
                IconButton(
                  key: const Key('side-out'),
                  tooltip: 'چوونەدەرەوە',
                  color: const Color(0xB3FFFFFF),
                  onPressed: onSignOut,
                  icon: const Icon(Icons.logout_rounded, size: 21),
                ),
              ]),
            ),
          ]),
      );
      }),
    );
      },
    );
  }

  /// کارتی خاوەنی هەژمار: پیتی یەکەم، ناو و ڕۆڵ
  Widget _account() {
    final known = name.trim().isNotEmpty;
    return Tooltip(
      message: 'هەژمارەکەم',
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: InkWell(
          key: const Key('side-account'),
          hoverColor: const Color(0x14FFFFFF),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onProfile,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
            child: Row(children: [
              Container(
                width: 36,
                height: 36,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0x1FD9B45A),
                  border: Border.all(color: AppColors.gold, width: 1.4),
                ),
                child: known
                    ? Text(name.trim().characters.first,
                        style: const TextStyle(color: AppColors.goldSoft, fontWeight: FontWeight.w800, height: 1.2))
                    : const Icon(Icons.person_rounded, size: 20, color: AppColors.goldSoft),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(known ? name.trim() : 'هەژمارەکەم',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          fontSize: AppText.sm, height: 1.4, fontWeight: FontWeight.w800, color: Colors.white)),
                  const Text('سەرپەرشتیار',
                      maxLines: 1, style: TextStyle(fontSize: AppText.xs, height: 1.4, color: Color(0xB3FFFFFF))),
                ]),
              ),
            ]),
          ),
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
  const _SideItem(
      {required this.icon,
      required this.label,
      required this.onTap,
      this.active = false,
      this.badge = 0,
      this.mini = false,
      this.height = 40});

  /// لیستی داخراو: تەنها ئایکۆن، ناوەکە لە Tooltip
  final bool mini;

  /// بۆشایی نێوان دوو ڕیز
  static const gap = 2.0;

  /// بەشی کراوە: زێڕینێکی کاڵ لە لای هێڵەکەوە
  static const _on = LinearGradient(
    begin: AlignmentDirectional.centerStart,
    end: AlignmentDirectional.centerEnd,
    colors: [Color(0x33D9B45A), Color(0x0FD9B45A)],
  );

  final double height;

  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool active;
  final int badge;

  @override
  Widget build(BuildContext context) {
    final fg = active ? Colors.white : const Color(0xB3FFFFFF);
    if (mini) return _mini(fg);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: gap / 2),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.md),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          hoverColor: const Color(0x12FFFFFF),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Ink(
            height: height,
            decoration: BoxDecoration(gradient: active ? _on : null),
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
                  decoration: BoxDecoration(color: AppColors.fill(AppColors.hiVis), borderRadius: BorderRadius.circular(AppRadius.xl)),
                  child: Text('$badge',
                      style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
        ),
      ),
    );
  }
  Widget _mini(Color fg) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: gap / 2),
        child: Tooltip(
          message: label,
          preferBelow: false,
          child: Semantics(
            button: true,
            selected: active,
            label: label,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(AppRadius.md),
              child: InkWell(
                hoverColor: const Color(0x12FFFFFF),
                borderRadius: BorderRadius.circular(AppRadius.md),
                onTap: onTap,
                child: Ink(
                  height: height,
                  decoration:
                      BoxDecoration(gradient: active ? _on : null, borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Stack(alignment: Alignment.center, clipBehavior: Clip.none, children: [
                    Icon(icon, size: 22, color: active ? AppColors.gold : fg),
                    // هێڵی ئاڵتوونی لە لای دەستپێک
                    PositionedDirectional(
                      start: 0,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 3,
                        height: active ? 20 : 0,
                        decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(2)),
                      ),
                    ),
                    if (badge > 0)
                      PositionedDirectional(
                        top: 2,
                        end: 6,
                        child: Container(
                          constraints: const BoxConstraints(minWidth: 18),
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          decoration:
                              BoxDecoration(color: AppColors.fill(AppColors.hiVis), borderRadius: BorderRadius.circular(AppRadius.xl)),
                          child: Text(badge > 99 ? '99+' : '$badge',
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w800, height: 1.5)),
                        ),
                      ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      );
}

/// سەرەوەی ناوەڕۆک لە کۆمپیوتەر: ناوی بەش + ڕۆژی ئەمڕۆ
class _AdminHeader extends StatelessWidget {
  const _AdminHeader(
      {required this.sections,
      required this.onRefresh,
      required this.onSearch,
      this.withTabs = const {},
      this.busy = false,
      this.onBack});

  /// null = هیچ بەشێکی پێشوو نییە
  final VoidCallback? onBack;

  /// نوێکردنەوە لە کاردایە
  final bool busy;
  final List<(IconData, String, int)> sections;

  /// ئەو بەشانەی تابی ناوەوەیان هەیە: هێڵی ژێر سەرپەڕەیان لە ژێری تابەکانەوە دێت
  final Set<int> withTabs;
  final VoidCallback onRefresh;
  final VoidCallback onSearch;

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    return AnimatedBuilder(
      animation: tabs,
      builder: (context, _) => ProBar(
        line: !withTabs.contains(tabs.index),
        leading: onBack == null
            ? null
            : IconButton(
                key: const Key('admin-back'),
                tooltip: 'گەڕانەوە (Alt+←)',
                onPressed: onBack,
                icon: const Icon(Icons.arrow_back_rounded),
              ),
        title: ProBarTitle(sections[tabs.index].$2, subtitle: kuLongDate(DateTime.now(), year: true)),
        actions: [
          // دوگمەیەک وەک خانەی گەڕان (Ctrl+K)
          OutlinedButton(
            key: const Key('admin-search'),
            onPressed: onSearch,
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.muted,
              backgroundColor: AppColors.paper,
              side: BorderSide(color: AppColors.line),
              fixedSize: const Size(280, 40),
              minimumSize: const Size(280, 40),
              padding: const EdgeInsetsDirectional.fromSTEB(12, 0, 8, 0),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
            ),
            child: Row(children: [
              const Icon(Icons.search_rounded, size: 19),
              const SizedBox(width: 8),
              const Expanded(
                  child: Text('گەڕان لە هەموو بەشەکان…',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w600))),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: AppColors.line),
                ),
                child: const Text('Ctrl+K',
                    textDirection: TextDirection.ltr, style: TextStyle(fontSize: AppText.xs, height: 1.3)),
              ),
            ]),
          ),
          const SizedBox(width: 6),
          IconButton(
            tooltip: 'نوێکردنەوە',
            onPressed: busy ? null : onRefresh,
            icon: busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.2))
                : const Icon(Icons.refresh_rounded),
          ),
        ],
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
