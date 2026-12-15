// lib/screens/admin/admin_screen.dart
//
// 🧹 ئەدمین: ئامادەبوونی کرێکارانی ژینگەپارێزی کەلار.
//   • داواکاری: پەسەندکردنی زیادکردن/لابردنی کرێکار (مووچە لێرە دادەنرێت)
//   • کرێکاران: لیست، شەفت و مووچەی هەر شەفتێک، زیادکردنی ڕاستەوخۆ
//   • ڕۆژانە: کام تیم ناردوویەتی، کێ ئامادەنەبوون بووە، ڕاستکردنەوەی هەر ڕۆژێک
//   • ڕاپۆرت: ڕاپۆرتی مانگانە + لێبڕین و ئیزافی + PDF
//   • بەکارهێنەران: کێ چاودێری کام تیمە، کێ ئەدمینە
//   • ڕێکخستن: کاتی کاری هەر تیم و شەفتێک، دوایین کاتی ئامادەنەبوون، ناوی تیمەکان
//   • کۆنترۆڵ: هەڵکردن/کوژاندنەوەی هەموو تایبەتمەندییەک

import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../attendance_points_screen.dart';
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
import 'staff_reports.dart';
import '../attendance_screen.dart';
import '../face_review_screen.dart';
import '../tracking_screen.dart';
import 'account_requests_screen.dart';
import '../action_sheet.dart';
import 'complaints_tab.dart';
import 'control_tab.dart';
import 'exchange_rate_card.dart';
import 'fine_reasons_card.dart';
import 'holidays_card.dart';
import 'leaves_tab.dart';
import 'payroll_import_screen.dart';
import 'stats_tab.dart';
import 'summary_tab.dart';
import '../../widgets/identity_qr.dart';
import '../../widgets/fine_evidence.dart';
import '../store/store_screen.dart';
import '../store/store_lots_screen.dart';
import '../vehicle_swap_screen.dart';
import '../workshop/workshop_screen.dart';
import 'admin_security.dart';
import 'vehicles_tab.dart';
import '../../theme.dart';
import '../../widgets/pro_bottom_nav.dart';
import '../attendance_widgets.dart';
import '../worker_month_screen.dart';
import '../worker_profile_screen.dart';
import '../../widgets/att_alert.dart';

class AdminAttendanceScreen extends StatefulWidget {
  const AdminAttendanceScreen({super.key, this.preview, this.initialTab = 0});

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
  int _openComplaints = 0;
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
        _tabs?.animateTo(1);
      case 'leaves':
        _tabs?.animateTo(2);
      case 'not_submitted':
        _tabs?.animateTo(4);
      case 'complaints':
        _tabs?.animateTo(6);
      case 'repairs':
        _tabs?.animateTo(7);
      case 'faces':
        _openFaces();
      case 'accounts' || 'devices':
        Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => AccountRequestsScreen(teams: _teams ?? const [])))
            .then((_) async {
          final a = await AdminAlerts.load();
          if (mounted && a != null) setState(() => _alerts = a);
        });
      case 'weekly':
        _tabs?.animateTo(_summary);
      case 'tab_workers':
        _tabs?.animateTo(3);
      case 'tab_vehicles':
        _tabs?.animateTo(7);
      case 'tab_accounts':
        _tabs?.animateTo(8);
      case 'store':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreScreen(admin: true)));
      case 'mfa':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MfaSettingsScreen()));
      case 'lots':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreLotsScreen(keeper: true)));
      case 'swaps':
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VehicleSwapsScreen()));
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
      _openComplaints = 2;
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
    super.dispose();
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
        _openComplaints = r[4] as int;
      });
    } catch (e) {
      debugPrint('⚠️ admin attendance: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// بەشەکانی پانێڵ: ئایکۆن، ناو، ژمارەی چاوەڕوان
  List<(IconData, String, int)> get _sections => [
    (Icons.insights_rounded, 'ئامار', 0),
    (Icons.inbox_rounded, 'داواکاری', _pending),
    (Icons.event_busy_rounded, 'مۆڵەت', _pendingLeaves),
    (Icons.groups_rounded, 'کارمەندان', 0),
    (Icons.today_rounded, 'ڕۆژانە', 0),
    (Icons.payments_rounded, 'ڕاپۆرتی مانگ', 0),
    (Icons.campaign_rounded, 'سکاڵاکان', _openComplaints),
    (Icons.local_shipping_rounded, 'سەیارەکان', 0),
    (Icons.manage_accounts_rounded, 'ئەکاونتەکان', 0),
    (Icons.tune_rounded, 'ڕێکخستن', 0),
    (Icons.toggle_on_rounded, 'کۆنترۆڵ', 0),
    (Icons.wb_sunny_rounded, 'کورتەی ئەمڕۆ', _alerts?.total ?? 0),
  ];

  /// ژمارەی «کورتەی ئەمڕۆ» لە لیستی بەشەکان
  static const _summary = 11;

  /// بەشەکانی دەرەوەی تابەکان (پەڕەی جیا دەکەنەوە)
  static const _store = -1, _workshop = -2;

  /// گرووپی بەشەکان، بۆ ئەوەی هەر شتێک بە ئاسانی بدۆزرێتەوە و تێکەڵ نەبن
  static const _groups = <(String, List<int>)>[
    ('کارمەندان', [3, 8, 1, 2]),
    ('ئامادەبوون و مووچە', [4, 5]),
    ('ئۆتۆمبێل و مەخزەن', [7, _store, _workshop]),
    ('گشتی', [6, 9, 10]),
  ];

  /// بەشەکانی دەرەوەی تابەکان
  static const _extras = <(IconData, String, int, int)>[
    (Icons.warehouse_rounded, 'مەخزەن', 0, _store),
    (Icons.car_repair_rounded, 'وەرشە', 0, _workshop),
  ];

  void _openExtra(int i) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => i == _store ? const StoreScreen(admin: true) : const WorkshopScreen(admin: true)));

  void _openFaces() => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => FaceReviewScreen(teams: _teams ?? const [], isAdmin: true)));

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
          alerts: _alerts?.lines ?? const [],
          // کۆمپیوتەر: لیستی لای ڕاست هەموو بەشەکانی تێدایە، دووبارەکردنەوەی کارتەکان پێویست نییە
          menuGrid: MediaQuery.sizeOf(context).width < 1000,
          groups: _groups,
          onOpen: _openExtra,
          menu: [
        for (final (i, (icon, label, n)) in _sections.indexed)
          if (i != 0 && i != _summary) (icon, label, n, i),
        ..._extras,
      ]),
      _RequestsTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
      LeavesTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
      _WorkersTab(teams: teams, shifts: _shifts),
      _DailyTab(teams: teams, shifts: _shifts),
      _ReportTab(teams: teams, shifts: _shifts),
      ComplaintsTab(teams: teams, onChanged: _loadBase),
      VehiclesTab(shifts: _shifts),
      _UsersTab(teams: teams, shifts: _shifts),
      _SettingsTab(teams: teams, shifts: _shifts, onChanged: _loadBase),
      const ControlTab(),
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
          _tabs = DefaultTabController.of(context);
          return LayoutBuilder(
            builder: (context, c) => c.maxWidth >= 1000 ? _wide() : _narrow(),
          );
        }),
      ),
    );
  }

  /// مۆبایل: بەشە سەرەکییەکان لە خوارەوە (ئامار، ڕۆژانە، کرێکاران، ڕاپۆرت، کورتەی ئەمڕۆ).
  /// بەشەکانی تر لە «ئامار» ەوە دەکرێنەوە و دوگمەی گەڕانەوەیان هەیە.
  static const _primary = [0, 4, 3, 5, _summary];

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
              if (!didPop) tabs.index = 0;
            },
            child: Scaffold(
            appBar: AppBar(
              centerTitle: false,
              toolbarHeight: 66,
              titleSpacing: home ? 16 : 0,
              leading: home
                  ? null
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
                        Text(sections[tabs.index].$2, style: const TextStyle(fontSize: 18, height: 1.3)),
                        const Text(
                          'ژینگەپارێزی کەلار',
                          style: TextStyle(
                            fontFamily: AppTheme.body,
                            fontSize: 11.5,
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
                  tooltip: 'پەسەندکردنی وێنەی سەرەکی',
                  icon: const Icon(Icons.face_retouching_natural_rounded),
                  onPressed: _openFaces,
                ),
                if (_teams?.isNotEmpty ?? false)
                  IconButton(tooltip: 'شوێنی کرێکاران', icon: const Icon(Icons.map_rounded), onPressed: _openMap),
                const SizedBox(width: 4),
              ],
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
                      'ڕاپۆرتی مانگ' => 'مووچە',
                      'کورتەی ئەمڕۆ' => 'ئەمڕۆ',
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

  /// کۆمپیوتەر: لیستی ئاسفاڵتی لای ڕاست + ناوەڕۆک
  Widget _wide() => Scaffold(
    body: Row(children: [
      _AdminSidebar(
        sections: _sections,
        groups: _groups,
        extras: _extras,
        onExtra: _openExtra,
        onFaces: _openFaces,
        onMap: (_teams?.isNotEmpty ?? false) ? _openMap : null,
        onSignOut: () => confirmSignOut(context),
      ),
      Expanded(
        child: Column(children: [
          _AdminHeader(sections: _sections, onRefresh: _loadBase),
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 1180), child: _content()),
            ),
          ),
        ]),
      ),
    ]),
  );
}

/// لیستی لای ئەدمین: ئاسفاڵتی تاریک، بەشی هەڵبژێردراو هێڵێکی پرتەقاڵی وەک هێڵی شەقامی هەیە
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
        if (!used.contains(i)) tab(i),
      for (final (title, ids) in groups) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(22, 14, 22, 4),
          child: Text(title,
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0x80FFFFFF))),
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
              padding: const EdgeInsets.fromLTRB(18, 22, 18, 18),
              child: Row(children: [
                const AppLogo(size: 60),
                const SizedBox(width: 12),
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ژینگەپارێزی کەلار',
                        style: TextStyle(fontFamily: AppTheme.display, fontSize: 16, fontWeight: FontWeight.w800,
                            color: Colors.white, height: 1.3)),
                    Text('سیستەمی بەڕێوەبردن و چاودێریکردنی پرۆژەی ژینگەپارێزانی کەلار', style: TextStyle(fontSize: 12.5, color: Color(0xB3FFFFFF))),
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
          borderRadius: BorderRadius.circular(14),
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
                              fontSize: 15.5,
                              height: 1.35,
                              decoration: struck ? TextDecoration.lineThrough : null,
                              color: struck ? AppColors.muted : AppColors.ink)),
                    ),
                    if (amount != null)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(start: 8, end: 6),
                        child: Text(amount!,
                            style: const TextStyle(
                                fontFamily: AppTheme.display, fontWeight: FontWeight.w800, fontSize: 15, color: AppColors.brand)),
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
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(text,
                              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: color.withValues(alpha: 0.9))),
                        ),
                    ]),
                  ],
                  if (stats.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Row(children: [
                      for (final (label, value, color) in stats) ...[
                        Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: color)),
                        const SizedBox(width: 4),
                        Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                        const SizedBox(width: 14),
                      ],
                    ]),
                  ],
                  if (footer != null && footer!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(footer!, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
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
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: onTap,
          child: SizedBox(
            height: 46,
            child: Row(children: [
              // هێڵی ئاڵتوونی — هاوڕەنگی ئەڵقەی لۆگۆکە
              AnimatedContainer(
                duration: const Duration(milliseconds: 180),
                width: 4,
                height: active ? 26 : 0,
                decoration: BoxDecoration(color: AppColors.gold, borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(width: 12),
              Icon(icon, size: 21, color: active ? AppColors.gold : fg),
              const SizedBox(width: 12),
              Expanded(
                child: Text(label,
                    style: TextStyle(fontSize: 14.5, fontWeight: active ? FontWeight.w800 : FontWeight.w600, color: fg)),
              ),
              if (badge > 0)
                Container(
                  margin: const EdgeInsetsDirectional.only(end: 10),
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                  decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(20)),
                  child: Text('$badge',
                      style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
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
  const _AdminHeader({required this.sections, required this.onRefresh});

  final List<(IconData, String, int)> sections;
  final VoidCallback onRefresh;

  static const _days = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];

  @override
  Widget build(BuildContext context) {
    final tabs = DefaultTabController.of(context);
    final now = DateTime.now();
    return AnimatedBuilder(
      animation: tabs,
      builder: (context, _) => Container(
        padding: const EdgeInsets.fromLTRB(28, 22, 20, 16),
        decoration: const BoxDecoration(
          color: AppColors.paper,
          border: Border(bottom: BorderSide(color: AppColors.line)),
        ),
        child: Row(children: [
          Expanded(
            child: Text(sections[tabs.index].$2, style: Theme.of(context).textTheme.headlineSmall),
          ),
          Text('${_days[now.weekday - 1]}  ${now.day}/${now.month}/${now.year}',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(color: AppColors.muted)),
          const SizedBox(width: 8),
          IconButton(tooltip: 'نوێکردنەوە', onPressed: onRefresh, icon: const Icon(Icons.refresh_rounded)),
        ]),
      ),
    );
  }
}

String _teamName(List<AttTeam> teams, String key) =>
    teams.firstWhere((t) => t.key == key, orElse: () => AttTeam(key: key, name: key)).name;

String _shiftName(List<AttShift> shifts, String key) =>
    shifts.firstWhere((s) => s.key == key, orElse: () => AttShift(key: key, name: key)).name;

// ═══════════════════════════════════════════════════════════════════
// داواکارییەکان
// ═══════════════════════════════════════════════════════════════════
class _RequestsTab extends StatefulWidget {
  const _RequestsTab({required this.teams, required this.shifts, required this.onChanged});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback onChanged;

  @override
  State<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<_RequestsTab> with AutomaticKeepAliveClientMixin {
  List<AttRequest>? _items;

  /// ئیزافییە پێشنیارکراوەکانی چاودێران
  List<AttAdjustment> _overtime = const [];

  /// داواکانی چاککردنی ئامادەبوون
  List<AttCorrection> _fixes = const [];
  bool _history = false;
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
      final items = await AttendanceService.requests(pendingOnly: !_history);
      final ot = await AttendanceService.pendingOvertime().catchError((Object _) => const <AttAdjustment>[]);
      final fx = await AttendanceService.corrections(status: _history ? null : 'pending')
          .catchError((Object _) => const <AttCorrection>[]);
      if (mounted) {
        setState(() {
          _items = items;
          _overtime = ot;
          _fixes = fx;
        });
      }
    } catch (e) {
      debugPrint('⚠️ att requests: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _decideOvertime(AttAdjustment a, bool approve) async {
    String note = '';
    if (!approve) {
      final t = await promptText(context,
          title: 'ڕەتکردنەوەی ئیزافیی ${a.workerName}', hint: 'هۆکار (ئارەزوومەندانە)', action: 'ڕەتکردنەوە');
      if (t == null) return;
      note = t;
    }
    try {
      final r = await AttendanceService.reviewAdjustment(a.id, approve, note: note);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? (approve ? 'ئیزافی پەسەندکرا ✅' : 'ڕەتکرایەوە') : AttendanceService.message(r),
          ok: r == 'ok');
      _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  Widget _overtimeCard(AttAdjustment a) => Card(
    color: attGreen.withValues(alpha: 0.05),
    margin: const EdgeInsets.symmetric(vertical: 4),
    child: Padding(
      padding: const EdgeInsets.all(10),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'ئیزافی: ${a.workerName} — ${a.days != null ? '${a.days} ڕۆژ = ' : ''}${AttendanceService.money(a.amount)}\u00A0د.',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        Text('${AttendanceService.dmy(a.date)}'
            '${a.shift == null ? '' : ' • ${_shiftName(widget.shifts, a.shift!)}'}'
            '${a.createdBy.isEmpty ? '' : ' • پێشنیاری ${a.createdBy}'}'),
        if (a.why.isNotEmpty) Text('هۆکار: ${a.why}', style: const TextStyle(fontSize: 13)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: attRed),
            onPressed: () => _decideOvertime(a, false),
            child: const Text('ڕەتکردنەوە'),
          ),
          const SizedBox(width: 6),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: attGreen),
            onPressed: () => _decideOvertime(a, true),
            child: const Text('پەسەندکردن'),
          ),
        ]),
      ]),
    ),
  );

  Future<void> _decideFix(AttCorrection c, bool approve) async {
    final t = await promptText(
      context,
      title: approve
          ? '${c.name}: بیکە بە «${c.present ? 'هاتوو' : 'نەهاتوو'}»؟'
          : 'ڕەتکردنەوەی داوای چاککردن',
      hint: 'تێبینی بۆ چاودێر (ئارەزوومەندانە)',
      action: approve ? 'پەسەندکردن' : 'ڕەتکردنەوە',
    );
    if (t == null) return;
    try {
      final r = await AttendanceService.reviewCorrection(c.id, approve, note: t);
      if (!mounted) return;
      attSnack(
        context,
        r == 'ok'
            ? (approve ? 'ئامادەبوون چاک کرا ✅' : 'ڕەتکرایەوە')
            : r == 'closed'
            ? 'ئەم مانگە داخراوە؛ سەرەتا بیکەرەوە'
            : AttendanceService.message(r),
        ok: r == 'ok',
      );
      _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  Widget _fixCard(AttCorrection c) {
    final to = c.present ? attGreen : attRed;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: to.withValues(alpha: 0.05),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.edit_calendar_rounded, color: to),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${c.name}  ', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                TextSpan(
                  text: '${(c.currentPresent ?? true) ? 'هاتوو' : 'نەهاتوو'} ← ',
                  style: const TextStyle(color: Colors.black45, decoration: TextDecoration.lineThrough),
                ),
                TextSpan(
                  text: c.present ? 'هاتوو' : 'نەهاتوو',
                  style: TextStyle(color: to, fontWeight: FontWeight.w900),
                ),
              ])),
            ),
            if (c.status != 'pending') attRequestStatusChip(c.status),
          ]),
          const SizedBox(height: 4),
          Text('${AttendanceService.dmy(c.date)} • ${c.shiftName} • ${c.teamName}'
              '${c.requestedByName.isEmpty ? '' : ' • چاودێر: ${c.requestedByName}'}',
              style: const TextStyle(fontSize: 12.5)),
          Text('هۆکار: ${c.reason}', style: const TextStyle(fontSize: 13)),
          if (c.reviewNote.isNotEmpty) Text('وەڵام: ${c.reviewNote}', style: const TextStyle(fontSize: 12.5)),
          if (c.status == 'pending')
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: attRed),
                onPressed: () => _decideFix(c, false),
                child: const Text('ڕەتکردنەوە'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: attGreen),
                onPressed: () => _decideFix(c, true),
                child: const Text('پەسەندکردن'),
              ),
            ]),
        ]),
      ),
    );
  }

  Future<void> _decide(AttRequest r, bool approve) async {
    List<AttShiftSalary>? shifts;
    String note = '';
    if (approve && r.isAdd) {
      final f = await showWorkerForm(
        context,
        title: 'پەسەندکردنی ${r.name}',
        shifts: widget.shifts,
        withSalary: true,
        editableName: false,
        noteLabel: 'تێبینی بۆ چاودێر',
        initial: AttWorkerForm(name: r.name, phone: r.phone, shifts: r.shifts),
        action: 'پەسەندکردن',
      );
      if (f == null) return;
      shifts = f.shifts;
      note = f.note;
    } else {
      final t = await promptText(
        context,
        title: approve ? 'لابردنی ${r.displayName} پەسەند دەکەیت؟' : 'ڕەتکردنەوەی داواکاری',
        hint: 'تێبینی (ئارەزوومەندانە)',
        action: approve ? 'پەسەندکردن' : 'ڕەتکردنەوە',
      );
      if (t == null) return;
      note = t;
    }
    try {
      final res = await AttendanceService.review(r.id, approve, note: note, shifts: shifts);
      if (!mounted) return;
      attSnack(context, res == 'ok' ? (approve ? 'پەسەندکرا ✅' : 'ڕەتکرایەوە') : AttendanceService.message(res),
          ok: res == 'ok');
      _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  /// سەری هەر کۆمەڵێک: ئایکۆن، ناو، ژمارەی چاوەڕوان و ڕوونکردنەوەیەکی کورت
  Widget _groupHeader(IconData icon, Color color, String title, int pending, String hint) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 16, 2, 6),
        child: Row(children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, color: color, size: 19),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Flexible(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5))),
                if (pending > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
                    decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(20)),
                    child: Text('$pending',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ),
                ],
              ]),
              Text(hint, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
            ]),
          ),
        ]),
      );

  /// جۆری پیشاندراو: یەکەم جۆر کە شتی چاوەڕوانی تێدایە
  String? _cat;
  String get cat {
    if (_cat != null) return _cat!;
    if (_fixes.any((c) => c.status == 'pending')) return 'fix';
    if (_overtime.isNotEmpty) return 'ot';
    return 'req';
  }

  Widget _reqCard(AttRequest r) => Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(r.isAdd ? Icons.person_add_rounded : Icons.person_remove_rounded,
                    color: r.isAdd ? attGreen : attRed),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${r.isAdd ? 'زیادکردن' : 'لابردن'}: ${r.displayName}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                ),
                attRequestStatusChip(r.status),
              ]),
              const SizedBox(height: 6),
              Text('تیم: ${_teamName(widget.teams, r.team)}'),
              if (r.isAdd && r.phone.isNotEmpty) Text('مۆبایل: ${r.phone}'),
              if (r.isAdd && r.shifts.isNotEmpty)
                Text('شەفت: ${r.shifts.map((s) => _shiftName(widget.shifts, s.shift)).join(' + ')}'),
              if (r.reason.isNotEmpty) Text('هۆکار: ${r.reason}'),
              Text('لەلایەن: ${r.requestedByName}'
                  '${r.createdAt == null ? '' : '  •  ${AttendanceService.dmy(r.createdAt!)} ${attTime(r.createdAt!)}'}',
                  style: const TextStyle(fontSize: 12)),
              if (r.reviewNote.isNotEmpty) Text('تێبینی: ${r.reviewNote}', style: const TextStyle(fontSize: 12)),
              if (r.status == 'pending')
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(
                    onPressed: () => _decide(r, false),
                    style: TextButton.styleFrom(foregroundColor: attRed),
                    child: const Text('ڕەتکردنەوە'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _decide(r, true),
                    style: FilledButton.styleFrom(backgroundColor: attGreen),
                    child: const Text('پەسەندکردن'),
                  ),
                ]),
            ],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    final cat = this.cat;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          // 🔢 جۆرەکانی داواکاری: هەر کارتێک ژمارەی چاوەڕوانەکانی هەیە و فلتەرە
          Row(children: [
            for (final (k, icon, color, label, n) in [
              ('fix', Icons.edit_note_rounded, attBlue, 'چاککردن', _fixes.where((c) => c.status == 'pending').length),
              ('ot', Icons.more_time_rounded, attGreen, 'ئیزافی', _overtime.length),
              ('req', Icons.manage_accounts_rounded, attOrange, 'کرێکار', items?.where((r) => r.status == 'pending').length ?? 0),
            ]) ...[
              Expanded(
                child: AttKpiTile(
                  key: ValueKey('req-cat-$k'),
                  icon: icon,
                  label: label,
                  count: items == null ? null : n,
                  color: color,
                  selected: cat == k,
                  onTap: () => setState(() => _cat = k),
                ),
              ),
              const SizedBox(width: 8),
            ],
            IconButton.filledTonal(
              tooltip: _history ? 'تەنها چاوەڕوانەکان' : 'هەموو (کۆنیش)',
              isSelected: _history,
              icon: const Icon(Icons.history_rounded),
              onPressed: () {
                setState(() => _history = !_history);
                _load();
              },
            ),
          ]),
          const SizedBox(height: 10),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (items == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (cat == 'fix') ...[
            _groupHeader(Icons.edit_note_rounded, attBlue, 'چاککردنی ئامادەبوون',
                _fixes.where((c) => c.status == 'pending').length,
                'چاودێر بە هەڵە هاتوو/نەهاتووی کردووە؛ بە پەسەندکردن لیستەکە خۆکار چاک دەبێت.'),
            if (_fixes.isEmpty) attEmptyView(Icons.task_alt_rounded, 'هیچ داوای چاککردنێک نییە'),
            attCardGrid([for (final c in _fixes) _fixCard(c)]),
          ] else if (cat == 'ot') ...[
            _groupHeader(Icons.more_time_rounded, attGreen, 'ئیزافیی پێشنیارکراو', _overtime.length,
                'تا پەسەندی نەکەیت لە مووچەدا هەژمار ناکرێت.'),
            if (_overtime.isEmpty) attEmptyView(Icons.task_alt_rounded, 'هیچ ئیزافییەکی چاوەڕوان نییە'),
            attCardGrid([for (final a in _overtime) _overtimeCard(a)]),
          ] else ...[
            _groupHeader(Icons.manage_accounts_rounded, attOrange, 'زیادکردن و لابردنی کرێکار',
                items.where((r) => r.status == 'pending').length, 'داواکاری چاودێران بۆ گۆڕینی لیستی تیمەکانیان.'),
            if (items.isEmpty) attEmptyView(Icons.task_alt_rounded, 'هیچ داواکارییەکی چاوەڕوان نییە'),
            attCardGrid([for (final r in items) _reqCard(r)]),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// کرێکاران
// ═══════════════════════════════════════════════════════════════════
class _WorkersTab extends StatefulWidget {
  const _WorkersTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_WorkersTab> createState() => _WorkersTabState();
}

/// فلتەری تایبەت لە پاڵ تیمەکان
const _allKey = '__all', _staffKey = '__staff';

/// تەنها بۆ تاقیکردنەوە
@visibleForTesting
Future<List<AttWorker>> Function()? debugWorkersLoader;

/// تەنها بۆ تاقیکردنەوە: تابی کارمەندان
@visibleForTesting
Widget debugWorkersTab(List<AttTeam> teams, List<AttShift> shifts) => _WorkersTab(teams: teams, shifts: shifts);

class _WorkersTabState extends State<_WorkersTab> with AutomaticKeepAliveClientMixin {
  /// هەموو کەسەکان (یەکجار بار دەکرێن؛ فلتەر لێرەدا دەکرێت بۆ ئەوەی ژمارەی هەر تیمێک دیار بێت)
  List<AttWorker>? _all;
  late String _team = widget.teams.isEmpty ? _allKey : widget.teams.first.key;
  String _job = ''; // '' = هەموو پیشەکان
  bool _inactive = false;
  bool _error = false;
  bool _exporting = false;
  String _q = '';

  /// ئەکاونتی ئەپ: ژمارەی کارمەند ← ڕۆڵ (null = هێشتا بار نەکراوە)
  Map<int, String>? _acc;

  Future<void> _exportStaff() async {
    setState(() => _exporting = true);
    try {
      final saved = await StaffListExcel.share(teams: widget.teams, shifts: widget.shifts);
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ staff list: $e');
      if (mounted) attSnack(context, friendlyError(e, 'Excel دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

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
      final items = await (debugWorkersLoader ?? () => AttendanceService.workers(includeInactive: _inactive))();
      if (mounted) setState(() => _all = items);
      if (debugWorkersLoader == null) {
        // ئەکاونتەکان: بۆ ئەوەی لەسەر هەر کارتێک دیار بێت ئەکاونتی هەیە یان نا
        final users = await AttendanceService.users().catchError((Object _) => <AppUser>[]);
        if (mounted && users.isNotEmpty) {
          setState(() => _acc = {for (final u in users) if (u.workerId != null) u.workerId!: u.role});
        }
      }
    } catch (e) {
      debugPrint('⚠️ att workers: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  bool _inTeam(AttWorker w, String key) => switch (key) {
        _allKey => true,
        _staffKey => w.job == 'staff',
        _ => w.team == key,
      };

  /// تیمی کرێکاری نوێ: تیمی هەڵبژێردراو، یان یەکەم تیم
  String get _targetTeam {
    if (_team != _allKey && _team != _staffKey) return _team;
    if (_team == _staffKey) {
      final t = _all?.where((w) => w.job == 'staff').map((w) => w.team).firstOrNull;
      if (t != null) return t;
    }
    return widget.teams.isEmpty ? '' : widget.teams.first.key;
  }

  Future<void> _edit([AttWorker? w]) async {
    final team = w?.team ?? _targetTeam;
    final f = await showWorkerForm(
      context,
      title: w == null ? 'کەسی نوێ — ${_teamName(widget.teams, team)}' : 'دەستکاری ${w.name}',
      shifts: widget.shifts,
      withSalary: true,
      initial: w == null ? null : AttWorkerForm(name: w.name, phone: w.phone, note: w.note, shifts: w.shifts, job: w.job),
    );
    if (f == null) return;
    try {
      final id = await AttendanceService.saveWorker(
          id: w?.id, team: team, name: f.name, phone: f.phone, note: f.note, job: f.job, shifts: f.shifts);
      if (!mounted) return;
      if (w == null) {
        // کەسی نوێ: پرۆفایلەکەی لە بەشی «ئەکاونت و QR» دەکرێتەوە
        attSnack(context, 'زیاد کرا ✅ — ئێستا «دروستکردنی ئەکاونت» دابگرە بۆ ئەوەی بچێتە ناو ئەپەکە');
        await _openProfile(id, tab: 3);
      } else {
        attSnack(context, 'پاشەکەوت کرا ✅');
        _load();
      }
    } catch (e) {
      debugPrint('⚠️ save worker: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
  }

  Future<void> _calendar(AttWorker w) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WorkerMonthScreen(
          workerId: w.id,
          name: w.name,
          teamName: _teamName(widget.teams, w.team),
          shifts: widget.shifts,
        ),
      ));

  Future<void> _profile(AttWorker w) => _openProfile(w.id);

  /// مەنیوی کردارەکانی کەسێک (لە خوارەوە)
  /// دوای گەڕانەوە لە پرۆفایل/ڕۆژژمێر/ئەکاونت، مەنیوەکە لە هەمان شوێن دووبارە دەکرێتەوە
  Future<void> _actions(AttWorker w) async {
    final key = 'staff-${w.id}';
    resetActionSheetScroll(key);
    while (mounted) {
      final a = await _actionsOnce(w, key);
      if (a == null || !mounted) return;
      await _runAction(w, a);
      if (!const {'profile', 'calendar', 'account', 'qr', 'point'}.contains(a)) return;
    }
  }

  Future<String?> _actionsOnce(AttWorker w, String key) {
    final color = _WorkerCard.jobColor(w.job);
    return showActionSheet(
      context,
      memoryKey: key,
      header: SheetPersonHeader(
        name: w.name,
        pills: [
          (w.jobName, color),
          (_teamName(widget.teams, w.team), AppColors.muted),
          for (final s in w.shifts) (_shiftName(widget.shifts, s.shift), attOrange),
          if (!w.active) ('لابراوە', attRed),
        ],
      ),
      sections: [
        SheetSection(null, grid: true, [
          const SheetAction('profile', Icons.account_circle_rounded, 'پرۆفایل', subtitle: 'زانیاری و بەڵگەنامە'),
          const SheetAction('calendar', Icons.calendar_month_rounded, 'ڕۆژژمێر',
              subtitle: 'ئامادەبوونی مانگ', color: attBlue),
          if (w.phone.isNotEmpty)
            const SheetAction('call', Icons.call_rounded, 'پەیوەندی', subtitle: 'تەلەفۆن', color: attGreen),
        ]),
        SheetSection('ئەکاونت و ناسنامە', [
          SheetAction('account', Icons.key_rounded, 'ئەکاونتی ئەپ',
              subtitle: switch (_acc?[w.id]) {
                null when _acc == null => 'چوونەژوورەوە: دروستکردن، پاسۆرد و کارتی QR',
                null => 'هێشتا ئەکاونتی نییە: دروستکردنی ئەکاونت',
                'pending' => 'داوای ئەکاونتی ناردووە: پەسەندکردن',
                _ => 'هەیەتی: پاسۆردی نوێ، کارتی QR، مۆبایلی نوێ',
              },
              color: attBlue),
          const SheetAction('qr', Icons.qr_code_2_rounded, 'QR ـی ناسنامە',
              subtitle: 'بۆ مەخزەن: پیشاندان یان چاپکردنی باج', color: Color(0xFFB7791F)),
          const SheetAction('point', Icons.share_location_rounded, 'شوێنی ناردنی ئامادەبوون',
              subtitle: 'لەسەر نەخشە: تەنها لەو شوێنەوە دەتوانێت بنێرێت', color: Color(0xFF1565C0)),
        ]),
        SheetSection('دەستکاری', [
          const SheetAction('edit', Icons.edit_note_rounded, 'دەستکاری / مووچە',
              subtitle: 'ناو، تیم، شەفت، مووچە و ژمارەی مۆبایل', color: Color(0xFF8A5A00)),
          if (w.active)
            const SheetAction('deactivate', Icons.person_off_rounded, 'لابردن',
                subtitle: 'لە لیست و مووچە دەردەچێت؛ مێژووەکەی دەمێنێت', color: attRed)
          else
            const SheetAction('activate', Icons.settings_backup_restore_rounded, 'گەڕاندنەوە',
                subtitle: 'دووبارە دەبێتەوە بە کارمەندی چالاک', color: attGreen),
        ]),
      ],
    );
  }

  Future<void> _runAction(AttWorker w, String a) async {
    switch (a) {
      case 'edit':
        _edit(w);
      case 'profile':
        await _profile(w);
      case 'calendar':
        await _calendar(w);
      case 'deactivate':
        if (await _confirmRemove(w)) _setActive(w, false);
      case 'activate':
        _setActive(w, true);
      case 'call':
        launchUrl(Uri.parse('tel:${w.phone}'));
      case 'account':
        await _openProfile(w.id, tab: 3);
      case 'qr':
        await showIdentityQr(context, workerId: w.id, name: w.name, sub: w.jobName);
      case 'point':
        await AttendancePointPicker.open(context, workerId: w.id, name: w.name, job: w.job);
    }
  }

  Future<void> _openProfile(int id, {int tab = 0}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WorkerProfileScreen(
        workerId: id,
        initialTab: tab,
        mode: ProfileMode.admin,
        teams: widget.teams,
        shifts: widget.shifts,
      ),
    ));
    _load();
  }

  /// پێش لابردن: پرسیار بە ناوی کەسەکە؛ بۆ چاودێر و خاوەن ئەکاونت ئاگادارکردنەوەی زیاتر
  Future<bool> _confirmRemove(AttWorker w) {
    final acc = _acc?[w.id];
    final sup = w.job == 'supervisor';
    return attConfirm(
      context,
      title: 'لابردنی ${w.name}؟',
      message: [
        'لە لیستی ئامادەبوون و مووچە دەردەچێت. مێژووەکەی دەمێنێت و دەتوانیت لە «لابراوەکانیش» بیگەڕێنیتەوە.',
        if (sup) '⚠ ئەمە چاودێرە: تیمەکەی بێ چاودێر دەمێنێت و ئیتر ناتوانێت ئامادەبوون بنێرێت.',
        if (acc != null && acc != 'pending') '⚠ ئەکاونتی ئەپی هەیە.',
      ].join('\n\n'),
      action: 'بەڵێ، لای ببە',
    );
  }

  Future<void> _setActive(AttWorker w, bool active) async {
    try {
      await AttendanceService.setWorkerActive(w.id, active);
      if (mounted) attSnack(context, active ? '${w.name} گەڕایەوە' : '${w.name} لابرا');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final all = _all;
    final inTeam = all?.where((w) => _inTeam(w, _team)).toList();
    final items = inTeam
        ?.where((w) => (_job.isEmpty || w.job == _job) && (_q.isEmpty || w.name.contains(_q) || w.phone.contains(_q)))
        .toList();
    final total = <String, num>{};
    for (final w in items ?? const <AttWorker>[]) {
      if (!w.active) continue;
      for (final s in w.shifts) {
        total[s.shift] = (total[s.shift] ?? 0) + s.salary;
      }
    }
    final active = items?.where((w) => w.active).length ?? 0;
    int count(String key) => all?.where((w) => w.active && _inTeam(w, key)).length ?? 0;
    int jobCount(String j) => inTeam?.where((w) => w.active && (j.isEmpty || w.job == j)).length ?? 0;
    final teamName = switch (_team) {
      _allKey => 'هەموو کارمەندان',
      _staffKey => 'ئیدارە',
      _ => _teamName(widget.teams, _team),
    };

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 760;
        final cols = c.maxWidth >= 1250 ? 3 : (wide ? 2 : 1);
        return attStickyList(
          side: wide ? 22 : 12,
          top: [
            // ── سەرپەڕە ──
            _WorkersHero(
              title: teamName,
              active: active,
              total: items?.length ?? 0,
              salaries: [
                for (final e in total.entries)
                  ('مووچەی ${_shiftName(widget.shifts, e.key)}', '${AttendanceService.money(e.value)} د.'),
              ],
              onAdd: () => _edit(),
              onExport: _exporting ? null : _exportStaff,
              exporting: _exporting,
              noAccount: _acc == null ? null : items?.where((w) => w.active && !_acc!.containsKey(w.id)).length,
              onAccounts: () => DefaultTabController.maybeOf(context)?.index = 8,
              onDocs: () => runBulkDocsPdf(context, widget.teams),
            ),
          ],
          sticky: [
            // ── تیمەکان ──
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _TeamPill(
                  label: 'هەموو',
                  icon: Icons.apps_rounded,
                  count: count(_allKey),
                  selected: _team == _allKey,
                  onTap: () => setState(() => _team = _allKey),
                ),
                for (final t in widget.teams)
                  _TeamPill(
                    label: t.name,
                    icon: switch (t.key) {
                      'supervisors' => Icons.badge_rounded,
                      'compactor' => Icons.local_shipping_rounded,
                      'market' => Icons.storefront_rounded,
                      _ => Icons.cleaning_services_rounded,
                    },
                    count: count(t.key),
                    selected: _team == t.key,
                    onTap: () => setState(() => _team = t.key),
                  ),
                _TeamPill(
                  label: 'ئیدارە',
                  icon: Icons.business_center_rounded,
                  count: count(_staffKey),
                  selected: _team == _staffKey,
                  onTap: () => setState(() {
                    _team = _staffKey;
                    _job = '';
                  }),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            // ── گەڕان ──
            TextField(
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: Colors.white,
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'گەڕان بە ناو یان ژمارە…',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: Color(0xFFE3E9E5)),
                ),
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 8),
            // ── پیشە + لابراوەکان (یەک ڕیزی خشۆک) ──
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                if (_team != _staffKey)
                  for (final (j, label) in const [
                    ('', 'هەموو'),
                    ('worker', 'کرێکار'),
                    ('driver', 'شۆفێر'),
                    ('supervisor', 'چاودێر'),
                    ('staff', 'ستاف'),
                  ])
                    if (j.isEmpty || jobCount(j) > 0)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: _JobFilter(
                          label: '$label ${jobCount(j)}',
                          selected: _job == j,
                          onTap: () => setState(() => _job = j),
                        ),
                      ),
                FilterChip(
                  avatar: Icon(_inactive ? Icons.visibility_rounded : Icons.visibility_off_rounded, size: 18),
                  label: const Text('لابراوەکانیش'),
                  selected: _inactive,
                  showCheckmark: false,
                  onSelected: (v) {
                    setState(() {
                      _inactive = v;
                      _all = null;
                    });
                    _load();
                  },
                ),
              ]),
            ),
          ],
          body: [
            if (_error)
              attErrorView('نەتوانرا بار بکرێت', _load)
            else if (items == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (items.isEmpty)
              attEmptyView(Icons.groups_rounded, _q.isEmpty ? 'هیچ کەسێک لێرە نییە' : 'هیچ ئەنجامێک بۆ «$_q» نییە')
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 118,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final w = items[i];
                  return _WorkerCard(
                    w: w,
                    account: _acc == null ? null : (_acc![w.id] ?? ''),
                    teamName: _team == _allKey || _team == _staffKey ? _teamName(widget.teams, w.team) : null,
                    shiftName: (k) => _shiftName(widget.shifts, k),
                    onTap: () => _profile(w),
                    menu: IconButton(
                      key: ValueKey('worker-menu-${w.id}'),
                      tooltip: 'کردارەکان',
                      icon: const Icon(Icons.more_horiz_rounded, color: Colors.black45),
                      onPressed: () => _actions(w),
                    ),
                  );
                },
              ),
          ],
        );
      }),
    );
  }
}

/// سەرپەڕەی کارمەندان: ناوی تیم، ژمارەکان، مووچە، دوگمەکان
class _WorkersHero extends StatelessWidget {
  const _WorkersHero({
    required this.title,
    required this.active,
    required this.total,
    required this.salaries,
    required this.onAdd,
    required this.onExport,
    required this.exporting,
    this.noAccount,
    this.onAccounts,
    this.onDocs,
  });

  final String title;
  final int active, total;
  final List<(String, String)> salaries;
  final VoidCallback onAdd;
  final VoidCallback? onExport;
  final bool exporting;

  /// ژمارەی کارمەندە چالاکەکانی بێ ئەکاونتی ئەپ (null = نەزانراو)
  final int? noAccount;
  final VoidCallback? onAccounts;

  /// PDF ـی بەڵگەنامەکان بە کۆمەڵ (کارتی نیشتمانی…)
  final VoidCallback? onDocs;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 22),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
            Text(value,
                style: const TextStyle(
                    fontFamily: AppTheme.display, color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800, height: 1.35)),
          ]),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('کارمەندان', style: TextStyle(color: Colors.white70, fontSize: 12.5)),
              // ناوی درێژ بچووک دەبێتەوە، نابڕدرێت
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(title,
                    maxLines: 1,
                    style: const TextStyle(
                        fontFamily: AppTheme.display, color: Colors.white, fontSize: 22, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
          IconButton.filledTonal(
            tooltip: 'لیستی کارمەندان (Excel)',
            style: IconButton.styleFrom(backgroundColor: Colors.white24, foregroundColor: Colors.white),
            onPressed: onExport,
            icon: exporting
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.table_view_rounded),
          ),
        ]),
        const SizedBox(height: 12),
        Wrap(runSpacing: 10, children: [
          stat('کەسی چالاک', '$active'),
          if (total != active) stat('لابراو', '${total - active}'),
          for (final (l, v) in salaries) stat(l, v),
        ]),
        const SizedBox(height: 14),
        // ── کردارە سەرەکییەکان: کارمەندی نوێ + ئەکاونتی ئەپ ──
        Row(children: [
          Expanded(
            child: FilledButton.icon(
              key: const ValueKey('workers-add'),
              style: FilledButton.styleFrom(
                backgroundColor: Colors.white,
                foregroundColor: AppColors.brand,
                minimumSize: const Size(0, 46),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onAdd,
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
              label: const FittedBox(
                  fit: BoxFit.scaleDown, child: Text('کارمەندی نوێ', style: TextStyle(fontWeight: FontWeight.w800))),
            ),
          ),
          if (onAccounts != null) ...[
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                key: const ValueKey('workers-accounts'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  minimumSize: const Size(0, 46),
                  side: const BorderSide(color: Colors.white54),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onPressed: onAccounts,
                icon: const Icon(Icons.key_rounded, size: 19),
                label: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    (noAccount ?? 0) > 0 ? 'ئەکاونتەکان • $noAccount بێ ئەکاونت' : 'ئەکاونتەکان',
                    style: const TextStyle(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ],
        ]),
        if (onDocs != null) ...[
          const SizedBox(height: 10),
          Material(
            color: const Color(0x1FFFFFFF),
            borderRadius: BorderRadius.circular(14),
            child: InkWell(
              key: const ValueKey('workers-docs'),
              borderRadius: BorderRadius.circular(14),
              onTap: onDocs,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14, vertical: 11),
                child: Row(children: [
                  Icon(Icons.folder_copy_rounded, color: Colors.white, size: 20),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text('PDF ـی بەڵگەنامەکان (کارتی نیشتمانی، دەنگدان…) بە کۆمەڵ',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 13)),
                  ),
                  Icon(Icons.chevron_left_rounded, color: Colors.white70),
                ]),
              ),
            ),
          ),
        ],
      ]),
    );
  }
}

/// دوگمەی تیم لەگەڵ ژمارە
class _TeamPill extends StatelessWidget {
  const _TeamPill({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dot,
  });

  /// خاڵی دۆخ (بۆ نموونە پرتەقاڵی = لیستی نەنێردراو)
  final Color? dot;

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: selected ? AppColors.brand : Colors.white,
          borderRadius: BorderRadius.circular(14),
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: selected ? AppColors.brand : const Color(0xFFE3E9E5)),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 18, color: selected ? Colors.white : AppColors.brand),
                if (dot != null)
                  Container(
                    margin: const EdgeInsetsDirectional.only(start: 4),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 1.2),
                    ),
                  ),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(fontWeight: FontWeight.w800, color: selected ? Colors.white : Colors.black87)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white24 : AppColors.brand.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text('$count',
                      style: TextStyle(
                          fontSize: 12, fontWeight: FontWeight.w800, color: selected ? Colors.white : AppColors.brand)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// فلتەری پیشە (بچووک)
class _JobFilter extends StatelessWidget {
  const _JobFilter({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : Colors.black87),
        selectedColor: AppColors.ink,
        backgroundColor: Colors.white,
        side: BorderSide(color: selected ? AppColors.ink : const Color(0xFFE3E9E5)),
      );
}

/// کارتی کەسێک: ڕەنگی پیشە لە لای ڕاست، وێنە، ناو، شەفت و مووچە
class _WorkerCard extends StatelessWidget {
  const _WorkerCard(
      {required this.w, required this.shiftName, required this.onTap, required this.menu, this.teamName, this.account});

  final AttWorker w;

  /// ئەکاونتی ئەپ: null = نەزانراو، '' = نییە، 'pending' = چاوەڕوان، هی تر = ڕۆڵ
  final String? account;
  final String? teamName;
  final String Function(String) shiftName;
  final VoidCallback onTap;
  final Widget menu;

  static Color jobColor(String job) => switch (job) {
        'driver' => attBlue,
        'supervisor' => const Color(0xFF7B3FB5),
        'staff' => const Color(0xFF8A5A00),
        _ => AppColors.brand,
      };

  static IconData jobIcon(String job) => switch (job) {
        'driver' => Icons.local_shipping_rounded,
        'supervisor' => Icons.badge_rounded,
        'staff' => Icons.business_center_rounded,
        _ => Icons.cleaning_services_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final color = jobColor(w.job);
    return Opacity(
      opacity: w.active ? 1 : .55,
      child: Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            decoration: BoxDecoration(
              border: BorderDirectional(start: BorderSide(color: color, width: 4)),
            ),
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 2, 10),
            child: Row(children: [
              Stack(clipBehavior: Clip.none, children: [
                DocImage(path: w.photo, title: w.name, radius: 27),
                PositionedDirectional(
                  bottom: -2,
                  end: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(jobIcon(w.job), size: 12, color: Colors.white),
                  ),
                ),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(
                    w.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15.5,
                      decoration: w.active ? null : TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [w.title.isNotEmpty ? w.title : w.jobName, ?teamName].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12.5),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    if (account != null) ...[
                      Tooltip(
                        message: switch (account) {
                          '' => 'هێشتا ئەکاونتی ئەپی نییە',
                          'pending' => 'داوای ئەکاونتی ناردووە',
                          _ => 'ئەکاونتی ئەپی هەیە',
                        },
                        child: Icon(
                          switch (account) {
                            '' => Icons.key_off_rounded,
                            'pending' => Icons.hourglass_top_rounded,
                            _ => Icons.key_rounded,
                          },
                          size: 15,
                          color: switch (account) {
                            '' => Colors.black26,
                            'pending' => attOrange,
                            _ => attGreen,
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    for (final s in w.shifts.take(2)) ...[
                      Icon(s.shift == 'evening' ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                          size: 14, color: s.shift == 'evening' ? attBlue : attOrange),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(s.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (w.phone.isNotEmpty && (w.shifts.length < 2 || MediaQuery.sizeOf(context).width >= 760)) ...[
                      const Icon(Icons.phone_rounded, size: 13, color: Colors.black38),
                      const SizedBox(width: 3),
                      Text(w.phone,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 12, color: Colors.black54)),
                    ],
                  ]),
                ]),
              ),
              menu,
            ]),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ڕۆژانە
// ═══════════════════════════════════════════════════════════════════
/// بۆ تاقیکردنەوە/وێنە: داتای ڕۆژانە لەبری Supabase (ناردنەکان + لیستی هەر «تیم/شەفت»)
@visibleForTesting
Future<(List<AttSubmission>, Map<String, List<AttRosterEntry>>)> Function(DateTime day)? debugDailyLoader;

class _DailyTab extends StatefulWidget {
  const _DailyTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_DailyTab> createState() => _DailyTabState();
}

class _DailyTabState extends State<_DailyTab> with AutomaticKeepAliveClientMixin {
  DateTime _date = DateTime.now();
  List<AttSubmission>? _subs;
  /// "team/shift" ← لیستی تەواو (بۆ ڕەنگەکان)
  final Map<String, List<AttRosterEntry>> _rosters = {};
  bool _error = false;

  /// فلتەری تیم (null = هەموو)
  String? _teamFilter;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _isToday => AttendanceService.ymd(_date) == AttendanceService.ymd(DateTime.now());

  Future<void> _load() async {
    setState(() {
      _error = false;
      _subs = null;
      _rosters.clear();
    });
    try {
      if (debugDailyLoader case final load?) {
        final (subs, rosters) = await load(_date);
        if (!mounted) return;
        setState(() {
          _subs = subs;
          _rosters.addAll(rosters);
        });
        return;
      }
      final subs = await AttendanceService.submissions(_date);
      final rosters = <String, List<AttRosterEntry>>{};
      await Future.wait([
        for (final t in widget.teams)
          for (final s in widget.shifts)
            AttendanceService.roster(t.key, s.key, date: _date).then((r) {
              if (r.isNotEmpty) rosters['${t.key}/${s.key}'] = r;
            }),
      ]);
      if (!mounted) return;
      setState(() {
        _subs = subs;
        _rosters.addAll(rosters);
      });
    } catch (e) {
      debugPrint('⚠️ att daily: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _open(AttTeam t, AttShift s) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AttendanceScreen(team: t, shift: s.key, adminMode: true, date: _isToday ? null : _date),
    ));
    _load();
  }

  static const _wd = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];

  void _shiftDay(int d) {
    setState(() => _date = _date.add(Duration(days: d)));
    _load();
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
    if (d != null) {
      setState(() => _date = d);
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final subs = _subs;
    // هەموو لیستەکانی ئەم ڕۆژە (تیم × شەفت)
    final lists = <(AttTeam, AttShift, AttSubmission?)>[
      if (subs != null)
        for (final t in widget.teams)
          for (final s in widget.shifts)
            if (_rosters.containsKey('${t.key}/${s.key}') || subs.any((x) => x.team == t.key && x.shift == s.key))
              (t, s, subs.where((x) => x.team == t.key && x.shift == s.key).firstOrNull),
    ];
    // نەنێردراوەکان سەرەتا
    lists.sort((x, y) => (x.$3 == null ? 0 : 1).compareTo(y.$3 == null ? 0 : 1));
    var present = 0, absent = 0, leave = 0, people = 0;
    for (final (t, s, sub) in lists) {
      final r = _rosters['${t.key}/${s.key}'] ?? const <AttRosterEntry>[];
      people += r.length;
      if (sub == null) continue;
      final a = r.where((e) => e.present == false && !e.onLeave).length;
      final l = r.where((e) => e.onLeave).length;
      absent += a;
      leave += l;
      present += r.length - a - l;
    }
    final sent = lists.where((x) => x.$3 != null).length;
    // کۆکردنەوە بەپێی تیم (بە ڕیزی تیمەکان، بەیانیان پێش ئێواران)
    final allTeams = <(AttTeam, List<(AttShift, AttSubmission?)>)>[
      for (final t in widget.teams)
        if (lists.any((x) => x.$1.key == t.key))
          (t, [for (final s in widget.shifts) for (final x in lists) if (x.$1.key == t.key && x.$2.key == s.key) (s, x.$3)]),
    ];
    final byTeam = [for (final g in allTeams) if (_teamFilter == null || g.$1.key == _teamFilter) g];
    int teamPeople(String key) => [
          for (final e in _rosters.entries)
            if (e.key.startsWith('$key/')) e.value.length,
        ].fold(0, (a, b) => a + b);

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 760;
        final cols = c.maxWidth >= 1250 ? 3 : (wide ? 2 : 1);
        return ListView(
          padding: EdgeInsets.fromLTRB(wide ? 22 : 12, 12, wide ? 22 : 12, 28),
          children: [
            _DailyHero(
              date: _date,
              weekday: _wd[_date.weekday - 1],
              isToday: _isToday,
              sent: sent,
              total: lists.length,
              present: present,
              absent: absent,
              leave: leave,
              people: people,
              loading: subs == null,
              onPrev: () => _shiftDay(-1),
              onNext: _isToday ? null : () => _shiftDay(1),
              onPick: _pickDay,
            ),
            const SizedBox(height: 14),
            if (allTeams.length > 1) ...[
              // ── تیمەکان (وەک لاپەڕەی کارمەندان) ──
              SizedBox(
                height: 44,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  _TeamPill(
                    label: 'هەموو',
                    icon: Icons.apps_rounded,
                    count: people,
                    selected: _teamFilter == null,
                    dot: sent == lists.length ? attGreen : attOrange,
                    onTap: () => setState(() => _teamFilter = null),
                  ),
                  for (final (t, sh) in allTeams)
                    _TeamPill(
                      label: t.name,
                      icon: switch (t.key) {
                        'supervisors' => Icons.badge_rounded,
                        'compactor' => Icons.local_shipping_rounded,
                        'market' => Icons.storefront_rounded,
                        _ => Icons.cleaning_services_rounded,
                      },
                      count: teamPeople(t.key),
                      selected: _teamFilter == t.key,
                      dot: sh.every((x) => x.$2 != null) ? attGreen : attOrange,
                      onTap: () => setState(() => _teamFilter = _teamFilter == t.key ? null : t.key),
                    ),
                ]),
              ),
              const SizedBox(height: 12),
            ],
            if (_error)
              attErrorView('نەتوانرا بار بکرێت', _load)
            else if (subs == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (lists.isEmpty)
              attEmptyView(Icons.event_busy_rounded, 'هیچ لیستێک بۆ ئەم ڕۆژە نییە')
            else ...[
              // هەر تیمێک یەک کارت؛ هەر شەفتێک یەک ڕیزی کورت
              if (byTeam.any((g) => g.$2.any((x) => x.$2 == null)))
                _sectionLabel('چاوەڕێی ناردن', [for (final g in byTeam) ...g.$2].where((x) => x.$2 == null).length, attOrange),
              Wrap(spacing: 12, runSpacing: 10, children: [
                for (final g in byTeam)
                  if (g.$2.any((x) => x.$2 == null))
                    SizedBox(width: (c.maxWidth - (wide ? 44 : 24) - 12 * (cols - 1)) / cols, child: _teamCard(g.$1, g.$2)),
              ]),
              if (byTeam.any((g) => g.$2.every((x) => x.$2 != null))) ...[
                const SizedBox(height: 14),
                _sectionLabel('هەمووی نێردراوە', byTeam.where((g) => g.$2.every((x) => x.$2 != null)).length, attGreen,
                    unit: 'تیم'),
                Wrap(spacing: 12, runSpacing: 10, children: [
                  for (final g in byTeam)
                    if (g.$2.every((x) => x.$2 != null))
                      SizedBox(width: (c.maxWidth - (wide ? 44 : 24) - 12 * (cols - 1)) / cols, child: _teamCard(g.$1, g.$2)),
                ]),
              ],
            ],
          ],
        );
      }),
    );
  }

  Widget _sectionLabel(String title, int n, Color c, {String unit = 'لیست'}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          const SizedBox(width: 6),
          Text('$n $unit', style: const TextStyle(color: Colors.black54, fontSize: 12.5, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _teamCard(AttTeam t, List<(AttShift, AttSubmission?)> shifts) {
    final rows = <_ShiftRow>[];
    var people = 0;
    for (final (s, sub) in shifts) {
      final roster = _rosters['${t.key}/${s.key}'] ?? const <AttRosterEntry>[];
      people += roster.length;
      rows.add(_ShiftRow(
        shift: s.name,
        evening: s.key == 'evening',
        sub: sub,
        total: roster.length,
        absent: [for (final e in roster) if (e.present == false && !e.onLeave) e.name],
        leave: roster.where((e) => e.onLeave).length,
        started: roster.where((e) => e.startedAt != null).length,
        mismatch: sub == null
            ? 0
            : roster
                .where((w) =>
                    !w.onLeave &&
                    ((w.startedAt != null && w.present == false) || (w.hasPhone && w.startedAt == null && w.present == true)))
                .length,
        onTap: () => _open(t, s),
        onMap: sub?.hasLocation == true
            ? () => launchUrl(Uri.parse(sub!.mapUrl), mode: LaunchMode.externalApplication)
            : null,
      ));
    }
    return _DailyTeamCard(team: t.name, people: people, rows: rows);
  }
}

/// سەرپەڕەی ڕۆژانە: بەروار + پوختەی ئەمڕۆ
class _DailyHero extends StatelessWidget {
  const _DailyHero({
    required this.date,
    required this.weekday,
    required this.isToday,
    required this.sent,
    required this.total,
    required this.present,
    required this.absent,
    required this.leave,
    required this.people,
    required this.loading,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
  });

  final DateTime date;
  final String weekday;
  final bool isToday, loading;
  final int sent, total, present, absent, leave, people;
  final VoidCallback onPrev, onPick;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0.0 : sent / total;
    Widget nav(IconData icon, VoidCallback? onTap) => IconButton.filledTonal(
          style: IconButton.styleFrom(
            backgroundColor: Colors.white.withValues(alpha: .16),
            foregroundColor: Colors.white,
            disabledBackgroundColor: Colors.white.withValues(alpha: .06),
            disabledForegroundColor: Colors.white30,
          ),
          onPressed: onTap,
          icon: Icon(icon),
        );
    Widget stat(String label, int v, Color dot) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(width: 8, height: 8, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                const SizedBox(width: 5),
                Flexible(
                  child: Text(label,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: 11.5)),
                ),
              ]),
              Text(loading ? '—' : '$v',
                  style: const TextStyle(
                      fontFamily: AppTheme.display, color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800, height: 1.3)),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 14, 14, 14),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: const LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
        ),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          nav(Icons.chevron_right_rounded, onPrev),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(14),
              onTap: onPick,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Column(children: [
                  Text(isToday ? 'ئەمڕۆ • $weekday' : weekday,
                      style: const TextStyle(color: Colors.white70, fontSize: 12.5, fontWeight: FontWeight.w700)),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.calendar_month_rounded, color: Colors.white, size: 18),
                      const SizedBox(width: 6),
                      Text(AttendanceService.dmy(date),
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              fontFamily: AppTheme.display, color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
          nav(Icons.chevron_left_rounded, onNext),
        ]),
        const SizedBox(height: 14),
        // پێشکەوتنی ناردنی لیستەکان
        Row(children: [
          Expanded(
            child: Text(
              loading
                  ? 'بار دەبێت…'
                  : sent == total
                      ? 'هەموو لیستەکان نێردراون ✓'
                      : '$sent لە $total لیست نێردراوە',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            ),
          ),
          Text('$people کەس', style: const TextStyle(color: Colors.white70, fontSize: 12.5)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: LinearProgressIndicator(
            value: loading ? null : pct,
            minHeight: 8,
            backgroundColor: Colors.white24,
            valueColor: const AlwaysStoppedAnimation(Colors.white),
          ),
        ),
        const SizedBox(height: 12),
        Row(children: [
          stat('ئامادە', present, const Color(0xFF7CE0A3)),
          const SizedBox(width: 8),
          stat('ئامادەنەبوو', absent, const Color(0xFFFF9C8F)),
          const SizedBox(width: 8),
          stat('مۆڵەت', leave, const Color(0xFF9CC3FF)),
        ]),
      ]),
    );
  }
}

/// یەک ڕیزی شەفت لە کارتی تیمدا
class _ShiftRow {
  const _ShiftRow({
    required this.shift,
    required this.evening,
    required this.sub,
    required this.total,
    required this.absent,
    required this.leave,
    required this.started,
    required this.mismatch,
    required this.onTap,
    this.onMap,
  });
  final String shift;
  final bool evening;
  final AttSubmission? sub;
  final int total, leave, started, mismatch;
  final List<String> absent;
  final VoidCallback onTap;
  final VoidCallback? onMap;
}

/// کارتی تیمێک: هەموو شەفتەکانی بە ڕیزی کورت
class _DailyTeamCard extends StatelessWidget {
  const _DailyTeamCard({required this.team, required this.people, required this.rows});

  final String team;
  final int people;
  final List<_ShiftRow> rows;

  @override
  Widget build(BuildContext context) {
    final allSent = rows.every((r) => r.sub != null);
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
          child: Row(children: [
            Expanded(
              child: Text(team,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
            ),
            Text('$people کەس', style: const TextStyle(color: Colors.black54, fontSize: 12.5, fontWeight: FontWeight.w700)),
            if (allSent) ...[
              const SizedBox(width: 6),
              const Icon(Icons.check_circle_rounded, size: 18, color: attGreen),
            ],
          ]),
        ),
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) const Divider(height: 1, indent: 14, endIndent: 14, color: Color(0xFFEEF2EF)),
          _row(r),
        ],
        const SizedBox(height: 4),
      ]),
    );
  }

  Widget _row(_ShiftRow r) {
    final sent = r.sub != null;
    final accent = sent ? attGreen : attOrange;
    final present = r.total - r.absent.length - r.leave;
    final shiftColor = r.evening ? attBlue : attOrange;
    Widget chip(IconData icon, String text, Color c, {VoidCallback? onTap}) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 13, color: c),
                const SizedBox(width: 3),
                Text(text, style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: 11.5)),
              ]),
            ),
          ),
        );
    final sentAt = r.sub?.submittedAt;
    return InkWell(
      onTap: r.onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 9, 10, 9),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: shiftColor.withValues(alpha: .12), borderRadius: BorderRadius.circular(10)),
              child: Icon(r.evening ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded, size: 17, color: shiftColor),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.shift} • ${r.total} کەس',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                Text(
                  sent
                      ? [
                          '$present ئامادە',
                          if (r.absent.isNotEmpty) '${r.absent.length} ئامادەنەبوو',
                          if (r.leave > 0) '${r.leave} مۆڵەت',
                        ].join('  •  ')
                      : r.started > 0
                          ? 'نەنێردراوە • ${r.started} لە ئەپ دەستیان پێکردووە'
                          : 'لیست نەنێردراوە',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: sent ? Colors.black54 : attOrange, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ]),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(20)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(sent ? Icons.check_rounded : Icons.hourglass_top_rounded, size: 14, color: accent),
                const SizedBox(width: 3),
                Text(sent ? (sentAt != null ? attClock(sentAt) : 'نێردرا') : 'چاوەڕێ',
                    style: TextStyle(color: accent, fontWeight: FontWeight.w800, fontSize: 12)),
              ]),
            ),
            const Icon(Icons.chevron_left_rounded, size: 20, color: Colors.black26),
          ]),
          if (sent && r.total > 0) ...[
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42, end: 20),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 5,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (present > 0) Expanded(flex: present, child: const ColoredBox(color: attGreen)),
                    if (r.absent.isNotEmpty) Expanded(flex: r.absent.length, child: const ColoredBox(color: attRed)),
                    if (r.leave > 0) Expanded(flex: r.leave, child: const ColoredBox(color: attBlue)),
                  ]),
                ),
              ),
            ),
          ],
          if (sent && r.absent.isNotEmpty) ...[
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42),
              child: Text('ئامادەنەبوو: ${r.absent.join('، ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: attRed, fontSize: 12, fontWeight: FontWeight.w700)),
            ),
          ],
          if (sent && (r.sub!.submittedBy.isNotEmpty || r.onMap != null || r.mismatch > 0))
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42, top: 5),
              child: Row(children: [
                Expanded(
                  child: Text(r.sub!.submittedBy.isEmpty ? '' : 'ناردنی ${r.sub!.submittedBy}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.black45, fontSize: 11.5)),
                ),
                if (r.mismatch > 0) chip(Icons.warning_amber_rounded, '${r.mismatch} جیاوازی', attOrange),
                if (r.onMap != null) chip(Icons.location_on_rounded, 'شوێن', attBlue, onTap: r.onMap),
              ]),
            ),
        ]),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ڕاپۆرتی مانگانە
// ═══════════════════════════════════════════════════════════════════
/// بۆ تاقیکردنەوە/وێنە: داتای ڕاپۆرتی مانگ لەبری Supabase
@visibleForTesting
Future<List<AttReportRow>> Function(DateTime month)? debugReportLoader;
@visibleForTesting
List<AttAdjustment> debugReportAdjustments = const [];

class _ReportTab extends StatefulWidget {
  const _ReportTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> with AutomaticKeepAliveClientMixin {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _team;
  List<AttReportRow>? _rows;
  List<AttAdjustment> _adj = const [];
  bool _error = false;
  bool _pdf = false;

  /// ئەگەر ئەم مانگە داخراوە: کەی و کێ
  ClosedMonth? _closed;
  bool _locking = false;
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = false;
      _rows = null;
    });
    try {
      final dbg = debugReportLoader;
      final r = dbg != null
          ? <Object>[await dbg(_month), debugReportAdjustments, <ClosedMonth>[]]
          : await Future.wait<Object>([
              AttendanceService.monthReport(_month),
              AttendanceService.adjustments(_month),
              MonthLock.list().catchError((Object _) => <ClosedMonth>[]),
            ]);
      if (!mounted) return;
      setState(() {
        _rows = r[0] as List<AttReportRow>;
        _adj = r[1] as List<AttAdjustment>;
        _closed = (r[2] as List<ClosedMonth>)
            .where((c) => c.month.year == _month.year && c.month.month == _month.month)
            .firstOrNull;
      });
    } catch (e) {
      debugPrint('⚠️ att report: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _toggleLock() async {
    final ym = '${_month.month}/${_month.year}';
    final closing = _closed == null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AttAlert(
        icon: Icon(closing ? Icons.lock_rounded : Icons.lock_open_rounded, size: 36),
        title: Text(closing ? 'داخستنی مانگی $ym' : 'کردنەوەی مانگی $ym'),
        content: Text(closing
            ? 'دوای داخستن هیچ کەسێک (تەنانەت ئەدمینیش) ناتوانێت ئامادەنەبوون، لێبڕین، ئیزافی، مۆڵەت یان گواستنەوەی ئەم مانگە بگۆڕێت.\n\n'
                'لیستی مووچەکە وەک ئێستا هەڵدەگیرێت و Excelـەکەی هەمیشە هەمان دەبێت، تەنانەت ئەگەر دواتر مووچەی کەسێک بگۆڕیت.\n\n'
                'ئەمە دوای دانی مووچە بکە.'
            : 'ئەگەر بیکەیتەوە گۆڕانکاری دەکرێت و لیستی مووچە دووبارە دەژمێردرێتەوە (بە مووچەی ئێستا). '
                'ئەمە لە تۆماری گۆڕانکارییەکان دەنووسرێت.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
          FilledButton(
            style: closing ? null : FilledButton.styleFrom(backgroundColor: attRed),
            onPressed: () => Navigator.pop(c, true),
            child: Text(closing ? 'دایبخە' : 'بیکەرەوە'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _locking = true);
    try {
      final r = closing ? await MonthLock.close(_month) : await MonthLock.reopen(_month);
      if (!mounted) return;
      attSnack(
          context,
          switch (r) {
            'ok' => closing ? 'مانگی $ym داخرا 🔒' : 'مانگی $ym کرایەوە',
            'future' => 'مانگی داهاتوو داناخرێت',
            'already' => 'پێشتر داخراوە',
            _ => 'تەنها ئەدمین دەتوانێت',
          },
          ok: r == 'ok');
      await _load();
    } catch (e) {
      debugPrint('⚠️ month lock: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _locking = false);
    }
  }

  Widget _lockCard() {
    final c = _closed;
    final now = DateTime.now();
    final future = DateTime(_month.year, _month.month).isAfter(DateTime(now.year, now.month));
    if (future) return const SizedBox.shrink();
    final open = c == null;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: open ? Colors.white : AppColors.asphalt,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: open ? AppColors.line : AppColors.asphalt),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: open ? AppColors.muted.withValues(alpha: 0.10) : const Color(0x26FFFFFF),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(open ? Icons.lock_open_rounded : Icons.lock_rounded,
              size: 21, color: open ? AppColors.muted : AppColors.hiVis),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(open ? 'مانگەکە کراوەیە' : 'مانگەکە داخراوە',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14.5, color: open ? null : Colors.white)),
            Text(
              open
                  ? 'دوای دانی مووچە دایبخە'
                  : [
                      if (c.closedBy.isNotEmpty) c.closedBy,
                      if (c.closedAt != null) '${c.closedAt!.day}/${c.closedAt!.month}/${c.closedAt!.year}',
                    ].join(' • '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12, color: open ? AppColors.muted : const Color(0xB3FFFFFF)),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        if (_locking)
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
        else if (open)
          FilledButton.icon(
            onPressed: _toggleLock,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            icon: const Icon(Icons.lock_rounded, size: 18),
            label: const Text('داخستن'),
          )
        else
          TextButton(
            onPressed: _toggleLock,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('کردنەوە'),
          ),
      ]),
    );
  }

  void _shiftMonth(int d) {
    setState(() => _month = DateTime(_month.year, _month.month + d));
    _load();
  }

  /// بەڵگەنامەی لێبڕین/ئیزافی (PDF) بۆ چاپ
  Future<void> _printAdj(AttAdjustment a) async {
    try {
      await FineDocPdf.share(
        a,
        teamName: _teamName(widget.teams, a.team),
        shiftName: a.shift == null ? '' : _shiftName(widget.shifts, a.shift!),
      );
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  }

  Future<void> _deleteAdj(AttAdjustment a) async {
    final yes = await attConfirm(context,
        title: 'سڕینەوەی ${a.isOvertime ? 'ئیزافی' : 'لێبڕین'}ی ${a.workerName}؟',
        message: '${AttendanceService.money(a.amount)}\u00A0د. • ${AttendanceService.dmy(a.date)}\n'
            'دوای سڕینەوە لە مووچەی ئەم مانگە دەردەچێت.');
    if (!yes) return;
    try {
      await AttendanceService.deleteAdjustment(a.id);
      if (mounted) attSnack(context, 'سڕایەوە');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, 'نەسڕایەوە', ok: false);
    }
  }

  /// خشتەی ئامادەنەبوونی هەموو کرێکاران (A4 ی ئاسۆیی، ڕەنگاوڕەنگ) — هەر شەفتێک فایلێکی جیا
  Future<void> _exportGrid() async {
    // کام شەفت؟
    String? shift = widget.shifts.length == 1 ? widget.shifts.first.key : null;
    if (shift == null) {
      shift = await attPickSheet<String>(context,
          title: 'کام شەفت؟', icon: Icons.schedule_rounded, options: [for (final s in widget.shifts) (s.key, s.name, null)]);
      if (shift == null) return;
    }
    setState(() => _pdf = true);
    try {
      final rows = (await AttendanceService.monthGrid(_month, team: _team)).where((r) => r.shift == shift).toList();
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کرێکارێک لەم شەفتەدا نییە', ok: false);
        return;
      }
      final team = _team == null ? 'هەموو تیمەکان' : _teamName(widget.teams, _team!);
      await AttendancePdfService.shareMonthGrid(
        month: _month,
        rows: rows,
        shiftName: (k) => _shiftName(widget.shifts, k),
        title: '$team — ${_shiftName(widget.shifts, shift)}',
        fileSuffix: '${_team ?? 'all'}_$shift',
      );
    } catch (e) {
      debugPrint('⚠️ grid pdf: $e');
      if (mounted) attSnack(context, 'PDF دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 💰 لیستی مووچەی Excel (هەمان شێوەی لیستی کۆمپانیا) — هەموو تیمەکان پێکەوە
  Future<void> _exportPayslips() async {
    setState(() => _pdf = true);
    try {
      final rows = (await AttendanceService.payroll(_month)).where((r) => _team == null || r.team == _team).toList();
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      final saved = await PayslipPdf.share(rows, _month,
          teamName: (k) => _teamName(widget.teams, k), shiftName: (k) => _shiftName(widget.shifts, k));
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ payslips: $e');
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  Future<void> _exportPayroll() async {
    setState(() => _pdf = true);
    try {
      final rows = await AttendanceService.payroll(_month);
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک لەم مانگەدا نییە', ok: false);
        return;
      }
      final saved = await PayrollExcel.share(rows, _month, shiftName: (k) => _shiftName(widget.shifts, k));
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ payroll excel: $e');
      if (mounted) attSnack(context, 'Excel دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 📋 لیستی ئامادەبوونی مانگ (Excel) — هەمان شێوەی لیستی چاودێرەکان؛ هەر تیمێک پەڕەیەک
  Future<void> _exportAttendanceSheet() async {
    setState(() => _pdf = true);
    try {
      final rows = await AttendanceService.monthGrid(_month, team: _team, supervisors: true);
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      final saved = await AttendanceSheetExcel.share(
        month: _month,
        rows: rows,
        teamName: (k) => _teamName(widget.teams, k),
        shiftName: (k) => _shiftName(widget.shifts, k),
        shiftOrder: [for (final s in widget.shifts) s.key],
        teamOrder: [for (final t in widget.teams) t.key],
        fileSuffix: _team ?? 'all',
      );
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ attendance excel: $e');
      if (mounted) attSnack(context, 'Excel دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  Future<void> _exportPdf(List<AttReportRow> rows) async {
    setState(() => _pdf = true);
    try {
      await AttendancePdfService.share(
        month: _month,
        rows: rows,
        teamName: (k) => _teamName(widget.teams, k),
        shiftName: (k) => _shiftName(widget.shifts, k),
        title: _team == null ? 'هەموو تیمەکان' : _teamName(widget.teams, _team!),
      );
    } catch (e) {
      debugPrint('⚠️ att pdf: $e');
      if (mounted) attSnack(context, 'PDF دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 🔍 بەراوردی Excel ـی مووچە لەگەڵ ژماردنی سیستەم (هیچ ناگۆڕێت)
  void _comparePayroll() => Navigator.push(context,
      MaterialPageRoute(builder: (_) => const PayrollImportScreen(compareOnly: true)));

  /// 📥 زیادکردنی لیستی مووچەی مانگێک لە Excel ـی کۆمپانیا
  Future<void> _importPayroll() async {
    final m = await Navigator.push<DateTime>(
        context, MaterialPageRoute(builder: (_) => const PayrollImportScreen()));
    if (m == null || !mounted) return;
    _month = DateTime(m.year, m.month);
    await _load();
  }

  /// لێبڕین و ئیزافییەکانی مانگ (بەپێی تیمی هەڵبژێردراو)
  List<AttAdjustment> get _adjShown {
    final rows = _rows?.where((r) => _team == null || r.team == _team).toList();
    return _adj.where((a) => _team == null || rows?.any((r) => r.workerId == a.workerId) == true).toList();
  }

  void _openAdjPage() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) {
            final adj = _adjShown;
            final fines = adj.where((a) => !a.isOvertime).length;
            return Scaffold(
              key: const Key('report-adj-page'),
              appBar: AppBar(
                title: Text('لێبڕین و ئیزافییەکان • ${_month.month}/${_month.year}',
                    style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
              body: adj.isEmpty
                  ? attEmptyView(Icons.check_circle_outline_rounded, 'هیچ لێبڕین یان ئیزافییەک نییە')
                  : ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Text('$fines لێبڕین • ${adj.length - fines} ئیزافی',
                            style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted)),
                      ),
                      _adjGrid(adj),
                    ]),
            );
          },
        ),
      ),
    ));
  }

  Widget _adjGrid(List<AttAdjustment> adj) =>
LayoutBuilder(builder: (context, c) {
                final cols = c.maxWidth >= 1050 ? 3 : c.maxWidth >= 680 ? 2 : 1;
                if (cols == 1) {
                  return Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      for (final (i, a) in adj.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 72),
                        _adjTile(a),
                      ],
                    ]),
                  );
                }
                const gap = 12.0;
                final w = (c.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final a in adj)
                    SizedBox(
                      key: ValueKey('adj-card-${a.id}'),
                      width: w,
                      child: Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: _adjTile(a)),
                    ),
                ]);
              });

  Widget _fileTile(String key, IconData icon, Color color, String title, String sub, VoidCallback? onTap,
          {bool busy = false, IconData trailing = Icons.download_rounded, String? badge}) =>
      InkWell(
        key: Key('report-tile-$key'),
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null && !busy ? 0.45 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
                child: busy
                    ? Padding(padding: const EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2, color: color))
                    : Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11.5, color: AppColors.muted, fontWeight: FontWeight.w600)),
                ]),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: (badge == 'PDF' ? const Color(0xFFC62828) : const Color(0xFF1D6F42)).withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(badge,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w900,
                        color: badge == 'PDF' ? const Color(0xFFC62828) : const Color(0xFF1D6F42),
                      )),
                ),
              ],
              const SizedBox(width: 6),
              Icon(trailing, size: 20, color: AppColors.muted),
            ]),
          ),
        ),
      );

  /// گرووپێکی فایل: کارتی سپی بە ناونیشان و دێڕەکان
  Widget _fileGroup(IconData icon, String title, List<Widget> rows) => Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Row(children: [
                Icon(icon, size: 17, color: AppColors.brand),
                const SizedBox(width: 6),
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, color: AppColors.brand)),
              ]),
            ),
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 64, endIndent: 12),
              r,
            ],
            const SizedBox(height: 4),
          ]),
        ),
      );

  Widget _adjTile(AttAdjustment a) {
    final color = a.isOvertime ? attGreen : attRed;
    final meta = [
      AttendanceService.dmy(a.date),
      if (a.shift != null) _shiftName(widget.shifts, a.shift!),
      if (a.createdBy.isNotEmpty) a.createdBy,
    ].join(' • ');
    final (String? stLabel, Color stColor) = a.isPending
        ? ('چاوەڕوانی پەسەندکردن', const Color(0xFFB26A00))
        : a.isRejected
            ? ('ڕەتکراوە', AppColors.muted)
            : (null, color);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(14)),
          child: Icon(a.isOvertime ? Icons.add_rounded : Icons.remove_rounded, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.workerName,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            const SizedBox(height: 3),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
                child: Text(
                    '${a.isOvertime ? 'ئیزافی' : 'لێبڕین'} ${AttendanceService.money(a.amount)}\u00A0د.',
                    style: TextStyle(color: color, fontWeight: FontWeight.w900, fontSize: 12.5)),
              ),
              if (stLabel != null)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(a.isPending ? Icons.schedule_rounded : Icons.block_rounded, size: 14, color: stColor),
                  const SizedBox(width: 4),
                  Text(stLabel, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: stColor)),
                ]),
              if (a.hasEvidence)
                const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.photo_camera_rounded, size: 14, color: AppColors.muted),
                  SizedBox(width: 4),
                  Text('بەڵگەی هەیە', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ]),
            ]),
            const SizedBox(height: 3),
            Text(meta, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            if (a.why.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(a.why, style: const TextStyle(fontSize: 13)),
              ),
            // 📷📍 وێنە و شوێنی بەڵگە
            FineEvidence(photo: a.photo, lat: a.lat, lng: a.lng),
          ]),
        ),
        PopupMenuButton<int>(
          tooltip: 'زیاتر',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) => v == 0 ? _printAdj(a) : _deleteAdj(a),
          itemBuilder: (_) => const [
            PopupMenuItem(
                value: 0,
                child: ListTile(leading: Icon(Icons.picture_as_pdf_rounded), title: Text('بەڵگەنامە (PDF)'))),
            PopupMenuItem(
                value: 1,
                child: ListTile(
                    leading: Icon(Icons.delete_outline_rounded, color: attRed),
                    title: Text('سڕینەوە', style: TextStyle(color: attRed)))),
          ],
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rows = _rows?.where((r) => _team == null || r.team == _team).toList();
    final adj = _adj.where((a) => _team == null || rows?.any((r) => r.workerId == a.workerId) == true).toList();
    num sum(num Function(AttReportRow) f) => rows == null ? 0 : rows.fold<num>(0, (a, r) => a + f(r));
    final ym = '${_month.month}/${_month.year}';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(children: [
              IconButton(onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_right_rounded)),
              Expanded(
                child: Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_closed == null ? Icons.calendar_month_rounded : Icons.lock_rounded,
                        size: 18, color: _closed == null ? AppColors.brand : AppColors.asphalt),
                    const SizedBox(width: 6),
                    Text('مانگی $ym', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
              IconButton(onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_left_rounded)),
            ]),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (k, n) in [(null, 'هەموو تیمەکان'), for (final t in widget.teams) (t.key, t.name)])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(n),
                    selected: _team == k,
                    onSelected: (_) => setState(() => _team = k),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (rows == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else ...[
            // 💵 کورتەی مانگ: کۆی پارەی دەدرێت بە گەورەیی، وردەکارییەکان لە خوارەوە
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                gradient: const LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('کۆی پارەی دەدرێت', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: 14)),
                Text('${AttendanceService.money(sum((r) => r.net))}\u00A0د.',
                    style: const TextStyle(
                        fontFamily: AppTheme.display, color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.3)),
                Text('${rows.length} کرێکار • مووچەی ڕۆژێک = مووچەی مانگانە ÷ ٣٠',
                    style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 12)),
                const SizedBox(height: 14),
                LayoutBuilder(builder: (ctx, bc) {
                  final cols = bc.maxWidth >= 520 ? 4 : 2;
                  final w = (bc.maxWidth - (cols - 1) * 8) / cols;
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (label, value, minus, icon) in [
                      ('کۆی مووچە', sum((r) => r.salary), false, Icons.account_balance_wallet_rounded),
                      ('ئامادەنەبوون', sum((r) => r.absenceDeduction), true, Icons.event_busy_rounded),
                      ('لێبڕین', sum((r) => r.deductions), true, Icons.remove_circle_outline_rounded),
                      ('ئیزافی', sum((r) => r.overtime), false, Icons.add_circle_outline_rounded),
                    ])
                      Container(
                        width: w,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        decoration: BoxDecoration(
                          color: const Color(0x1AFFFFFF),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: const Color(0x29FFFFFF)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Icon(icon, size: 15, color: minus && value > 0 ? const Color(0xFFFFB4A8) : AppColors.hiVis),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: 12)),
                            ),
                          ]),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              '${minus && value > 0 ? '−' : ''}${AttendanceService.money(value)}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                color: minus && value > 0 ? const Color(0xFFFFB4A8) : Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: 17,
                              ),
                            ),
                          ),
                        ]),
                      ),
                  ]);
                }),
              ]),
            ),
            const SizedBox(height: 10),
            _lockCard(),
            const SizedBox(height: 14),
            // 📁 فایل و ڕاپۆرتەکان: سێ گرووپ (مووچە، ئامادەبوون، پەڕەکان)
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 1050 ? 3 : c.maxWidth >= 700 ? 2 : 1;
              const gap = 12.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              final pending = adj.where((a) => a.isPending).length;
              final groups = <Widget>[
                _fileGroup(Icons.payments_rounded, 'مووچە', [
                  _fileTile('payroll', Icons.table_view_rounded, const Color(0xFF1D6F42), 'لیستی مووچەی مانگ',
                      'شێوەی لیستی کۆمپانیا', _pdf ? null : _exportPayroll,
                      badge: 'Excel'),
                  _fileTile(
                      'payslips',
                      Icons.receipt_long_rounded,
                      AppColors.brandDeep,
                      _team == null ? 'پسوولەی مووچەی هەمووان' : 'پسوولەی مووچەی ئەم تیمە',
                      'یەکێک بۆ هەر کرێکارێک',
                      _pdf ? null : _exportPayslips,
                      badge: 'PDF'),
                  _fileTile('pdf', Icons.picture_as_pdf_rounded, attBlue, 'ڕاپۆرتی مووچە', 'کورتەی هەمووان',
                      rows.isEmpty || _pdf ? null : () => _exportPdf(rows),
                      busy: _pdf, badge: 'PDF'),
                  _fileTile('compare', Icons.compare_arrows_rounded, const Color(0xFF6A5ACD), 'بەراوردی مووچە',
                      'Excel ـی خۆتان لەگەڵ سیستەم • هیچ ناگۆڕێت', _comparePayroll,
                      trailing: Icons.upload_rounded),
                  _fileTile('import', Icons.upload_file_rounded, const Color(0xFF1D6F42), 'زیادکردنی لیستی مووچە',
                      'Excel ـی کۆمپانیا • مانگ دادەخات', _importPayroll,
                      trailing: Icons.upload_rounded),
                ]),
                _fileGroup(Icons.fact_check_rounded, 'ئامادەبوون', [
                  _fileTile(
                      'sheet',
                      Icons.fact_check_rounded,
                      const Color(0xFF2F5597),
                      _team == null ? 'لیستی ئامادەبوونی مانگ' : 'لیستی ئامادەبوونی ئەم تیمە',
                      'ڕۆژ بە ڕۆژ',
                      _pdf ? null : _exportAttendanceSheet,
                      badge: 'Excel'),
                  _fileTile('grid', Icons.grid_on_rounded, attGreen, 'خشتەی ئامادەنەبوون', 'ڕەنگاوڕەنگ، بۆ چاپ',
                      _pdf ? null : _exportGrid,
                      badge: 'PDF'),
                ]),
                _fileGroup(Icons.folder_open_rounded, 'پەڕەکان', [
                  if (adj.isNotEmpty)
                    _fileTile('adj', Icons.gavel_rounded, attRed, 'لێبڕین و ئیزافییەکان',
                        '${adj.length} تۆمار${pending > 0 ? ' • $pending چاوەڕوان' : ''}', _openAdjPage,
                        trailing: Icons.chevron_left_rounded),
                  _fileTile('supervisors', Icons.assignment_ind_rounded, AppColors.brandDeep, 'ڕاپۆرتی چاودێران',
                      'ناردنی لیست، ئامادەنەبوون و لێبڕین', () {
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => SupervisorReportScreen(initialMonth: _month)));
                  }, trailing: Icons.chevron_left_rounded),
                  _fileTile('docs', Icons.folder_copy_rounded, attBlue, 'بەڵگەنامەی کارمەندان',
                      'کارتی نیشتمانی، دەنگدان… بە کۆمەڵ', () => runBulkDocsPdf(context, widget.teams), badge: 'PDF'),
                  _fileTile('expiry', Icons.event_busy_rounded, attOrange, 'بەسەرچوونی بەڵگەنامە',
                      'ئەوانەی بەسەرچوون یان نزیکن', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts)));
                  }, trailing: Icons.chevron_left_rounded),
                ]),
              ];
              return Wrap(spacing: gap, runSpacing: gap, children: [
                for (final g in groups) SizedBox(width: w, child: g),
              ]);
            }),
            const SizedBox(height: 8),
            if (rows.isEmpty) attEmptyView(Icons.bar_chart_rounded, 'هیچ داتایەک بۆ ئەم مانگە نییە'),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ڕێکخستن: ناوی تیمەکان و کاتی ناردن
// ═══════════════════════════════════════════════════════════════════
class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.teams, required this.shifts, required this.onChanged});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback onChanged;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late final Map<String, TextEditingController> _teamName = {
    for (final t in widget.teams) t.key: TextEditingController(text: t.name),
  };
  late final Map<String, TextEditingController> _shiftName = {
    for (final s in widget.shifts) s.key: TextEditingController(text: s.name),
  };
  /// "team/shift" ← کاتەکان
  Map<String, TeamHours>? _hours;

  /// تیمەکانی کە کرێکارەکانی بەیەکەوە کار دەکەن
  late final Map<String, bool> _worksTogether = {for (final t in widget.teams) t.key: t.worksTogether};
  late final Map<String, bool> _detailed = {for (final t in widget.teams) t.key: t.detailedTracking};
  bool _saving = false;
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void initState() {
    super.initState();
    AttendanceService.teamHours().then((h) {
      if (mounted) setState(() => _hours = h);
    }).catchError((Object e) {
      debugPrint('⚠️ team hours: $e');
      if (mounted) setState(() => _hours = {});
    });
  }

  @override
  void dispose() {
    for (final c in [..._teamName.values, ..._shiftName.values]) {
      c.dispose();
    }
    _tick.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      for (final t in widget.teams) {
        await AttendanceService.saveTeam(t.key, _teamName[t.key]!.text,
            worksTogether: _worksTogether[t.key], detailedTracking: _detailed[t.key]);
      }
      for (final s in widget.shifts) {
        await AttendanceService.saveShift(s.key, _shiftName[s.key]!.text);
      }
      for (final e in (_hours ?? const <String, TeamHours>{}).entries) {
        final [team, shift] = e.key.split('/');
        await AttendanceService.saveTeamHours(team, shift, e.value);
      }
      if (mounted) attSnack(context, 'پاشەکەوت کرا ✅');
      widget.onChanged();
    } catch (e) {
      debugPrint('⚠️ att settings: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// "13:30" ← کاتژمێر؛ null = پاشگەزبوونەوە، '' = سڕینەوە
  Future<String?> _pick(String current, String label) async {
    final p = current.split(':');
    final initial = p.length == 2
        ? TimeOfDay(hour: int.tryParse(p[0]) ?? 6, minute: int.tryParse(p[1]) ?? 0)
        : const TimeOfDay(hour: 6, minute: 0);
    final t = await showTimePicker(
      context: context,
      initialTime: initial,
      // 🕐 ١٢ کاتژمێری (ب.ن / د.ن)، هەرچەندە ڕێکخستنی مۆبایل ٢٤ کاتژمێری بێت
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: child!,
      ),
      helpText: label,
      cancelText: 'پاشگەزبوونەوە',
      confirmText: 'باشە',
    );
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  Widget _timeButton(String value, String label, ValueChanged<String> onChanged, {Color? color}) => Expanded(
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
            foregroundColor: color,
            side: color == null ? null : BorderSide(color: color.withValues(alpha: 0.6)),
          ),
          onPressed: () async {
            final v = await _pick(value, label);
            if (v != null) setState(() => onChanged(v));
          },
          onLongPress: () => setState(() => onChanged('')),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(fontSize: 11)),
            Text(attPretty(value), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          ]),
        ),
      );

  /// سەری بەشێک: ئایکۆن + ناونیشان + ڕوونکردنەوەی کورت
  Widget _head(IconData icon, Color color, String title, [String? hint]) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 6, 2, 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              if (hint != null) Text(hint, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
            ]),
          ),
        ]),
      );

  Widget _box({required Widget child}) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(padding: const EdgeInsets.all(12), child: child),
      );

  List<Widget> _hoursChildren() {
    final hours = _hours;
    return [
                // ── ١. کاتی کار ──
                _head(Icons.schedule_rounded, AppColors.brand, 'کاتی کار',
                    'دەست لە کاتەکە بدە بۆ گۆڕین، پەنجەی لەسەر ڕابگرە بۆ سڕینەوە. کاتی عێراقە.'),
                Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.brand.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('• دەستپێک و کۆتایی: کاتی کار. دوای کۆتایی، ناردنی شوێنی کرێکار ڕادەوەستێت.',
                        style: TextStyle(fontSize: 12.5)),
                    Text('• کۆتا کاتی ئامادەنەبوون: دوای ئەم کاتە چاودێر ناتوانێت ئامادەنەبوون بنێرێت یان بیگۆڕێت. '
                        'بەتاڵ (—) واتە تا کۆتایی ڕۆژ.',
                        style: TextStyle(fontSize: 12.5, color: attRed)),
                  ]),
                ),
                if (hours == null)
                  const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
                else
                  for (final t in widget.teams)
                    _box(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          const Icon(Icons.groups_rounded, size: 18, color: AppColors.muted),
                          const SizedBox(width: 6),
                          Text(t.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
                        ]),
                        for (final s in widget.shifts) ...[
                          const SizedBox(height: 8),
                          if (widget.shifts.length > 1)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(s.name, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
                            ),
                          Builder(builder: (_) {
                            final k = '${t.key}/${s.key}';
                            final h = hours[k] ?? const TeamHours();
                            return Row(children: [
                              _timeButton(h.start, 'دەستپێک', (v) => hours[k] = h.copyWith(start: v)),
                              const SizedBox(width: 6),
                              _timeButton(h.end, 'کۆتایی', (v) => hours[k] = h.copyWith(end: v)),
                              const SizedBox(width: 6),
                              _timeButton(h.deadline, 'کۆتا کاتی ئامادەنەبوون',
                                  (v) => hours[k] = h.copyWith(deadline: v),
                                  color: attRed),
                            ]);
                          }),
                        ],
                      ]),
                    ),
    ];
  }

  List<Widget> _teamChildren() => [
                // ── ٢. تیم و شەفت ──
                _head(Icons.groups_rounded, const Color(0xFF2F5597), 'تیم و شەفتەکان',
                    '«بەیەکەوە کار دەکەن» بۆ تیمێکی وەک کابیسەیە کە کرێکارەکانی لە یەک ئۆتۆمبێلدان. '
                    'ئەو تیمانە ئاگاداریی «دوو مۆبایل پێکەوە» یان بۆ نایەت.'),
                for (final t in widget.teams)
                  _box(
                    child: Column(children: [
                      TextField(
                        controller: _teamName[t.key],
                        decoration: const InputDecoration(
                            labelText: 'ناوی تیم',
                            prefixIcon: Icon(Icons.badge_outlined),
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                      const SizedBox(height: 4),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        secondary: const Icon(Icons.airport_shuttle_rounded),
                        title: const Text('کرێکارەکانی بەیەکەوە کار دەکەن'),
                        value: _worksTogether[t.key] ?? false,
                        onChanged: (v) => setState(() => _worksTogether[t.key] = v),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        secondary: const Icon(Icons.route_rounded),
                        title: const Text('ڕێڕەوی ورد بەسەر کۆڵانەکاندا'),
                        subtitle: const Text('کرێکار و چاودێر؛ شۆفێر هەرگیز (ئامێری GPS ـی سەیارە هەیە)'),
                        value: _detailed[t.key] ?? true,
                        onChanged: (v) => setState(() => _detailed[t.key] = v),
                      ),
                    ]),
                  ),
                _box(
                  child: Column(children: [
                    for (final (i, s) in widget.shifts.indexed) ...[
                      if (i > 0) const SizedBox(height: 8),
                      TextField(
                        controller: _shiftName[s.key],
                        decoration: const InputDecoration(
                            labelText: 'ناوی شەفت',
                            prefixIcon: Icon(Icons.wb_twilight_rounded),
                            isDense: true,
                            border: OutlineInputBorder()),
                      ),
                    ],
                  ]),
                ),
      ];

  Widget _saveBar() => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: FilledButton.icon(
                key: const Key('settings-save'),
                style: FilledButton.styleFrom(backgroundColor: attGreen, minimumSize: const Size.fromHeight(48)),
                onPressed: _saving || _hours == null ? null : _save,
                icon: _saving
                    ? const SizedBox(
                        width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded),
                label: const Text('پاشەکەوتکردنی کات، تیم و شەفتەکان'),
              ),
            ),
          ),
        ),
      );

  /// پەڕەیەکی جیا بۆ هەر بەشێک؛ بە گۆڕانی داتا نوێ دەبێتەوە
  void _openPage(String key, String title, List<Widget> Function() body, {bool save = false}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) => Scaffold(
            key: Key('settings-page-$key'),
            appBar: AppBar(title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900))),
            body: Align(
              alignment: Alignment.topCenter,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 880),
                child: ListView(padding: const EdgeInsets.fromLTRB(14, 10, 14, 20), children: body()),
              ),
            ),
            bottomNavigationBar: save ? _saveBar() : null,
          ),
        ),
      ),
    ));
  }

  Widget _tile(String key, IconData icon, Color color, String title, String sub, VoidCallback onTap) => Material(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          key: Key('settings-tile-$key'),
          borderRadius: BorderRadius.circular(20),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 128),
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration:
                      BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, size: 21, color: color),
                ),
                const Spacer(),
                const Icon(Icons.chevron_left_rounded, size: 20, color: AppColors.muted),
              ]),
              const SizedBox(height: 16),
              Text(title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 14, height: 1.3)),
              const SizedBox(height: 3),
              Text(sub,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final hours = _hours;
    final first = widget.teams.isEmpty || widget.shifts.isEmpty || hours == null
        ? null
        : hours['${widget.teams.first.key}/${widget.shifts.first.key}'];
    final hoursSub = hours == null
        ? 'بار دەبێت…'
        : first == null || first.start.isEmpty
            ? '${widget.teams.length} تیم'
            : '${widget.teams.first.name}: ${attPretty(first.start)} – ${attPretty(first.end)}';
    final together = _worksTogether.values.where((v) => v).length;
    final tiles = [
      _tile('hours', Icons.schedule_rounded, AppColors.brand, 'کاتی کار', hoursSub,
          () => _openPage('hours', 'کاتی کار', _hoursChildren, save: true)),
      _tile(
          'teams',
          Icons.groups_rounded,
          const Color(0xFF2F5597),
          'تیم و شەفتەکان',
          '${widget.teams.length} تیم • ${widget.shifts.length} شەفت'
              '${together > 0 ? ' • $together بەیەکەوە' : ''}',
          () => _openPage('teams', 'تیم و شەفتەکان', _teamChildren, save: true)),
      _tile('fines', Icons.gavel_rounded, attRed, 'هۆکارەکانی لێبڕین', 'هۆکار و بڕی ئامادە',
          () => _openPage('fines', 'هۆکارەکانی لێبڕین', () => const [FineReasonsCard()])),
      _tile('holidays', Icons.event_available_rounded, attGreen, 'پشووە فەرمییەکان', 'ڕۆژانی پشوو بە پارە',
          () => _openPage('holidays', 'پشووە فەرمییەکان', () => const [HolidaysCard()])),
      _tile('rate', Icons.currency_exchange_rounded, const Color(0xFFB26A00), 'نرخی دۆلار', 'بۆ مووچەی بە دۆلار',
          () => _openPage('rate', 'نرخی دۆلار', () => const [ExchangeRateCard()])),
    ];
    return LayoutBuilder(builder: (context, box) {
      final w = box.maxWidth.clamp(0, 880).toDouble() - 28;
      final cols = w >= 700 ? 3 : 2;
      final tw = (w - (cols - 1) * 10) / cols;
      return Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 20),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: AppColors.brand.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(children: [
                  Icon(Icons.tune_rounded, color: AppColors.brand, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('دەست لە بەشێک بدە بۆ کردنەوەی. کات و تیمەکان بە دوگمەی پاشەکەوت پاشەکەوت دەبن؛ '
                        'ئەوانی تر یەکسەر.',
                        style: TextStyle(fontSize: 12.5)),
                  ),
                ]),
              ),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final t in tiles) SizedBox(width: tw, child: t),
              ]),
            ],
          ),
        ),
      );
    });
  }
}

// ═══════════════════════════════════════════════════════════════════
// بەکارهێنەران: ڕۆڵ و تیمی هەر کەسێک
// ═══════════════════════════════════════════════════════════════════
class _UsersTab extends StatefulWidget {
  const _UsersTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

/// تاقیکردنەوە/وێنە: بەکارهێنەران بێ Supabase
@visibleForTesting
Future<List<AppUser>> Function()? debugUsersLoader;

class _UsersTabState extends State<_UsersTab> with AutomaticKeepAliveClientMixin {
  List<AppUser>? _users;
  bool _error = false;
  bool _creating = false;
  String? _roleFilter;
  String _query = '';

  /// پەڕەی هەڵبژاردنی تیم بۆ کارە بە کۆمەڵەکان؛ null = پاشگەزبوونەوە
  Future<({String? team})?> _teamSheet({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required String body,
    required String button,
    String? warn,
    String? safe,
    bool allowAll = false,
  }) async {
    String? team = allowAll ? null : widget.teams.firstOrNull?.key;
    return showAttSheet<({String? team})>(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => AttSheetFrame(
          title: title,
          subtitle: subtitle,
          accent: accent,
          icon: icon,
          children: [
            Text(body, style: const TextStyle(fontSize: 13.5, height: 1.6)),
            if (warn != null) ...[
              const SizedBox(height: 10),
              AttSheetFrame.info(warn, color: attOrange, icon: Icons.warning_amber_rounded),
            ],
            if (safe != null) ...[
              const SizedBox(height: 10),
              AttSheetFrame.info(safe, color: AppColors.present, icon: Icons.verified_user_rounded),
            ],
            AttSheetFrame.label('تیم'),
            LayoutBuilder(builder: (context, cs) {
              final cols = cs.maxWidth > 460 ? 3 : 2;
              final w = (cs.maxWidth - 8 * (cols - 1)) / cols;
              Widget tile(String? key, String name, IconData ic) {
                final on = team == key;
                return SizedBox(
                  width: w,
                  child: Material(
                    color: on ? accent : AttSheetFrame.soft,
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(14),
                      onTap: () => set(() => team = key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        child: Row(children: [
                          Icon(on ? Icons.check_circle_rounded : ic, size: 20, color: on ? Colors.white : accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                );
              }

              return Wrap(spacing: 8, runSpacing: 8, children: [
                if (allowAll) tile(null, 'هەموو تیمەکان', Icons.groups_rounded),
                for (final t in widget.teams) tile(t.key, t.name, Icons.group_rounded),
              ]);
            }),
          ],
          button: attSheetButton(
            label: button,
            icon: Icons.picture_as_pdf_rounded,
            color: accent,
            onPressed: (team == null && !allowAll) ? null : () => Navigator.pop(c, (team: team)),
          ),
        ),
      ),
    );
  }

  /// 🔳 کارتی نوێ (پاسۆرد + QR) بۆ هەموو کرێکارانی تیمێک کە ئەکاونتیان هەیە
  Future<void> _newTeamCards() async {
    final pick = await _teamSheet(
      icon: Icons.qr_code_2_rounded,
      accent: attBlue,
      title: 'کارتی نوێ بە QR',
      subtitle: 'پاسۆرد و QR ی نوێ بۆ کرێکارانی تیمێک',
      body: 'بۆ هەر کرێکارێکی ئەم تیمە کە ئەکاونتی هەیە، پاسۆرد و QR ی نوێ دروست دەکرێت و کارتەکان (PDF) ئامادە دەکرێن.',
      warn: 'کارت و پاسۆردە کۆنەکان یەکسەر کار ناکەن. ئەوانەی ئێستا لە ژوورەوەن دەرناکرێن. کارتەکان تەنها ئەم جارە دەردەکەون، PDF ـەکە هەڵبگرە.',
      button: 'دروستکردنی کارتەکان',
    );
    if (pick == null || !mounted) return;
    final String? team = pick.team;
    if (team == null) return;
    setState(() => _creating = true);
    try {
      final cards = await AccountService.newCards(team: team);
      if (cards.isNotEmpty) {
        final pdf = await AccountService.slipsPdf(cards, (k) => _teamName(widget.teams, k));
        final now = DateTime.now();
        await exportFile(pdf, 'کارتی_QR_${_teamName(widget.teams, team)}_${now.year}-${now.month}-${now.day}.pdf',
            mime: 'application/pdf', subject: 'کارتی QR');
      }
      if (mounted) {
        attSnack(context, cards.isEmpty ? 'هیچ کرێکارێکی ئەم تیمە ئەکاونتی نییە' : '${cards.length} کارت دروست کرا (PDF)',
            ok: cards.isNotEmpty);
      }
    } catch (e) {
      debugPrint('⚠️ team cards: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  /// 🪪 باجی کرێکارانی تیمێک: ٩ باج لە هەر پەڕەیەکی A4
  Future<void> _teamBadges() async {
    final pick = await _teamSheet(
      icon: Icons.badge_rounded,
      accent: AppColors.gold,
      title: 'باجی کرێکاران',
      subtitle: '٩ باج لە هەر پەڕەیەکی A4',
      body: 'باج بۆ هەموو کرێکارە چالاکەکانی تیمەکە: وێنە، ناو، کار و تیم. پشتەوەی باجەکان لە پەڕەی دواتردایە بۆ چاپی دوو ڕوو.',
      safe: 'QR ـی چوونەژوورەوەی تێدا نییە، بۆیە ئەگەر ون بێت مەترسیی نییە. پاسۆرد ناگۆڕێت.',
      button: 'دروستکردنی باجەکان',
    );
    if (pick == null || !mounted) return;
    final String? team = pick.team;
    if (team == null) return;
    setState(() => _creating = true);
    try {
      final ws = (await AttendanceService.workers(team: team)).where((w) => w.active).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      final photos = await Future.wait([
        for (final w in ws)
          w.photo == null
              ? Future<Uint8List?>.value()
              : AttendanceService.docBytes(w.photo!).then<Uint8List?>((b) => b).catchError((Object _) => null),
      ]);
      if (ws.isNotEmpty) {
        final name = _teamName(widget.teams, team);
        final pdf = await BadgePdf.build([
          for (final (i, w) in ws.indexed)
            BadgeData(id: w.id, name: w.name, job: w.jobName, team: name, photo: photos[i]),
        ]);
        await exportFile(pdf, 'باج_$name.pdf', mime: 'application/pdf', subject: 'باجی کرێکاران');
      }
      if (mounted) {
        final noPhoto = photos.where((p) => p == null).length;
        attSnack(
            context,
            ws.isEmpty
                ? 'هیچ کرێکارێکی چالاک لەم تیمەدا نییە'
                : '${ws.length} باج دروست کرا${noPhoto > 0 ? ' ($noPhoto بێ وێنە)' : ''}',
            ok: ws.isNotEmpty);
      }
    } catch (e) {
      debugPrint('⚠️ badges: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  /// ئەکاونت بۆ هەموو کرێکاران (یان تیمێک) + کارتی چاپکراو
  Future<void> _revokeAllQr() async {
    final ok = await attConfirm(context,
        title: 'هەموو کارتەکانی QR هەڵبوەشێنرێتەوە؟',
        message: 'هیچ کەسێک ناتوانێت بە کارتی QR ـی ئێستا بچێتە ژوورەوە. پاسۆردەکان وەک خۆیان دەمێننەوە، '
            'و کەسانی ناو ئەپ دەرناکرێن. دواتر لە «کارتی QR ـی نوێ» کارتی نوێ دروست بکە.',
        action: 'هەڵوەشاندنەوە');
    if (!ok || !mounted) return;
    try {
      final n = await AccountService.revokeAllQr();
      if (!mounted) return;
      attSnack(context, n < 0 ? 'ڕێگەپێنەدراو' : n == 0 ? 'هیچ کارتێکی QR نەبوو' : '$n کارتی QR هەڵوەشێنرانەوە',
          ok: n >= 0);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  Future<void> _createAccounts({bool staff = false}) async {
    String? team;
    if (staff) {
      final ok = await attConfirm(context,
          title: 'ئەکاونت بۆ ستافی ئیدارە؟',
          message: 'بۆ هەموو ستافێکی چالاک کە ئەکاونتی نییە و ژمارەی مۆبایلی هەیە، ئەکاونتێک بە ژمارەکەی و پاسۆردێکی ٦ ژمارەیی دروست دەکرێت، '
              'و کارتەکانیان (PDF) بۆ چاپکردن ئامادە دەکرێن.\n\nپاسۆردەکان تەنها ئەم جارە دەردەکەون، PDF ـەکە هەڵبگرە.',
          action: 'دروستکردن',
          danger: false);
      if (!ok || !mounted) return;
    } else {
      final pick = await _teamSheet(
        icon: Icons.group_add_rounded,
        accent: AppColors.brand,
        title: 'ئەکاونت بۆ کرێکاران',
        subtitle: 'تەنها بۆ ئەوانەی هێشتا ئەکاونتیان نییە',
        body: 'بۆ هەر کرێکار و شۆفێرێک کە مۆبایلی زیرەکی هەیە، ئەکاونتێک بە ژمارە مۆبایلەکەی و پاسۆردێکی ٦ ژمارەیی دروست دەکرێت. '
            'کارتەکان (PDF) بۆ چاپکردن و دابەشکردن ئامادە دەکرێن.',
        warn: 'پاسۆردەکان تەنها ئەم جارە دەردەکەون، PDF ـەکە هەڵبگرە.',
        button: 'دروستکردنی ئەکاونتەکان',
        allowAll: true,
      );
      if (pick == null || !mounted) return;
      team = pick.team;
    }
    setState(() => _creating = true);
    try {
      final res = await AccountService.createAll(team: team, staff: staff);
      final created = await AccountService.withQr(res.where((a) => a.status == 'created').toList());
      int n(String s) => res.where((a) => a.status == s).length;
      if (created.isNotEmpty) {
        final pdf = await AccountService.slipsPdf(created, (k) => _teamName(widget.teams, k));
        final now = DateTime.now();
        await exportFile(pdf, 'کارتی_ئەکاونت_${now.year}-${now.month}-${now.day}.pdf', mime: 'application/pdf', subject: 'کارتی ئەکاونت');
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AttAlert(
          title: const Text('ئەنجام'),
          content: Text([
            '✅ ئەکاونتی نوێ: ${created.length}${created.isEmpty ? '' : ' (کارتەکان لە PDF دان)'}',
            if (n('linked') > 0) '🔗 پێشتر خۆیان دروستیان کردبوو، بەسترانەوە: ${n('linked')}',
            if (n('exists') > 0) '• پێشتر ئەکاونتیان هەبوو: ${n('exists')}',
            if (n('bad_phone') > 0)
              '⚠️ ژمارەی مۆبایل هەڵەیە یان نییە (${n('bad_phone')}): ${res.where((a) => a.status == 'bad_phone').map((a) => a.name).take(12).join('، ')}${n('bad_phone') > 12 ? '، ...' : ''}',
            if (n('taken') > 0) '⚠️ ژمارەکە بۆ ئەکاونتێکی تر بەکارهاتووە: ${n('taken')}',
          ].join('\n\n')),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('باشە'))],
        ),
      );
      await _load();
    } catch (e) {
      debugPrint('⚠️ create accounts: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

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
      final users = await (debugUsersLoader ?? AttendanceService.users)();
      if (mounted) setState(() => _users = users);
    } catch (e) {
      debugPrint('⚠️ users: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  static String _roleName(String r) => switch (r) {
        'admin' => 'ئەدمین',
        'supervisor' => 'چاودێر',
        'worker' => 'کرێکار',
        _ => 'چاوەڕوان (هیچ نابینێت)',
      };

  /// کرێکارێک کە ژمارە مۆبایلەکەی وەک ئەم ئەکاونتە بێت
  static AttWorker? _matchByPhone(List<AttWorker> workers, String phone) {
    String d(String p) {
      final x = p.replaceAll(RegExp(r'\D'), '');
      return x.length >= 10 ? x.substring(x.length - 10) : x;
    }

    final key = d(phone);
    if (key.length < 10) return null;
    return workers.where((w) => d(w.phone) == key).firstOrNull;
  }

  Future<void> _resetPhone(AppUser u) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('مۆبایلی نوێ بۆ ${u.label}'),
          content: const Text('مۆبایلی کۆن لادەبرێت. یەکەم مۆبایلێک کە ئەم ئەکاونتەی تێدا بکرێتەوە دەبێتە مۆبایلی نوێ.\n'
              'تەنها کاتێک ئەمە بکە کە دڵنیایت کرێکارەکە خۆی مۆبایلەکەی گۆڕیوە.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بەڵێ')),
          ],
        ),
      ),
    );
    if (yes != true) return;
    try {
      final r = await AttendanceService.resetDevice(u.id);
      if (mounted) attSnack(context, r == 'ok' ? 'ئێستا دەتوانێت لە مۆبایلە نوێیەکەی بچێتە ژوورەوە ✅' : 'تەنها ئەدمین', ok: r == 'ok');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  /// 🔑 پاسۆردی نوێ بۆ بەکارهێنەرێک کە بیری چووە
  Future<void> _newPassword(AppUser u) async {
    final c = TextEditingController(text: '${100000 + Random().nextInt(900000)}');
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('پاسۆردی نوێ بۆ ${u.label}'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: c,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'پاسۆرد (لانیکەم ٦ پیت)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text('پاسۆردەکە بە کرێکارەکە بڵێ؛ بە ژمارەی مۆبایلەکەی و ئەم پاسۆردە دەچێتە ژوورەوە.',
                style: TextStyle(fontSize: 12.5)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('گۆڕین')),
          ],
        ),
      ),
    );
    c.dispose();
    if (pw == null || !mounted) return;
    try {
      final r = await AttendanceService.setPassword(u.id, pw);
      if (!mounted) return;
      attSnack(
        context,
        switch (r) {
          'ok' => 'پاسۆرد گۆڕا ✅  پاسۆردی نوێ: $pw',
          'invalid' => 'پاسۆرد دەبێت لانیکەم ٦ پیت بێت',
          'forbidden' => 'تەنها ئەدمین',
          _ => 'نەدۆزرایەوە',
        },
        ok: r == 'ok',
      );
    } catch (e) {
      debugPrint('⚠️ set password: $e');
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  Future<void> _edit(AppUser u) async {
    var role = u.role;
    final teams = {...u.teams};
    List<AttWorker> workers = const [];
    try {
      workers = await AttendanceService.workers();
    } catch (_) {}
    if (!mounted) return;
    workers = workers.where((w) => w.active).toList();
    int? workerId = u.workerId ?? _matchByPhone(workers, u.phone)?.id;
    var query = '';
    var resetPhone = false;
    var newPassword = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AttAlert(
            title: Text(u.label),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (u.phone.isNotEmpty) Text(u.phone, textDirection: TextDirection.ltr),
                if (u.deviceBoundAt != null || u.deviceBlockedAt != null)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (u.deviceBlockedAt != null ? attRed : attBlue).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (u.deviceBoundAt != null)
                        Text('📱 بەستراوە بە مۆبایلێک لە ${AttendanceService.dmy(u.deviceBoundAt!)}'),
                      if (u.deviceBlockedAt != null)
                        Text('⚠️ هەوڵی کردنەوە لە مۆبایلێکی تر: '
                            '${AttendanceService.dmy(u.deviceBlockedAt!)} ${attClock(u.deviceBlockedAt!)}',
                            style: const TextStyle(color: attRed, fontWeight: FontWeight.w700)),
                      if (u.deviceBoundAt != null)
                        TextButton.icon(
                          onPressed: () {
                            resetPhone = true;
                            Navigator.pop(ctx, false);
                          },
                          icon: const Icon(Icons.phonelink_setup_rounded),
                          label: const Text('ڕێگە بە مۆبایلی نوێ بدە'),
                        ),
                    ]),
                  ),
                const SizedBox(height: 8),
                for (final r in const ['pending', 'worker', 'supervisor', 'admin'])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(role == r ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        color: role == r ? attGreen : null),
                    title: Text(_roleName(r)),
                    onTap: () => set(() => role = r),
                  ),
                if (role == 'worker' || role == 'supervisor') ...[
                  const Divider(),
                  Text(role == 'worker' ? 'کام کرێکارە؟' : 'پرۆفایلی چاودێر (ئارەزوومەندانە)',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextField(
                    decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان'),
                    onChanged: (v) => set(() => query = v.trim()),
                  ),
                  SizedBox(
                    height: 220,
                    width: 300,
                    child: ListView(children: [
                      if (role == 'supervisor')
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          selected: workerId == null,
                          leading: Icon(workerId == null ? Icons.check_circle_rounded : Icons.block_rounded),
                          title: const Text('بێ پرۆفایل'),
                          onTap: () => set(() => workerId = null),
                        ),
                      for (final w in workers.where((w) =>
                          (role == 'worker' ? !w.isSupervisor : w.isSupervisor) &&
                          (query.isEmpty || w.name.contains(query) || w.id == workerId)))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          selected: w.id == workerId,
                          leading: Icon(w.id == workerId ? Icons.check_circle_rounded : Icons.person_outline_rounded),
                          title: Text(w.name),
                          subtitle: Text('${w.jobName} • ${_teamName(widget.teams, w.team)}'),
                          onTap: () => set(() => workerId = w.id),
                        ),
                    ]),
                  ),
                ],
                if (role == 'supervisor') ...[
                  const Divider(),
                  const Text('چاودێری کام تیمە؟', style: TextStyle(fontWeight: FontWeight.w800)),
                  for (final t in widget.teams)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: teams.contains(t.key),
                      title: Text(t.name),
                      onChanged: (v) => set(() => v == true ? teams.add(t.key) : teams.remove(t.key)),
                    ),
                ],
                const Divider(),
                TextButton.icon(
                  onPressed: () {
                    newPassword = true;
                    Navigator.pop(ctx, false);
                  },
                  icon: const Icon(Icons.key_rounded),
                  label: const Text('پاسۆردی نوێ (ئەگەر بیری چووبێت)'),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('پاشەکەوت')),
            ],
          ),
        ),
      ),
    );
    if (resetPhone && mounted) {
      await _resetPhone(u);
      return;
    }
    if (newPassword && mounted) {
      await _newPassword(u);
      return;
    }
    if (ok != true || !mounted) return;
    if (role == 'supervisor' && teams.isEmpty) {
      attSnack(context, 'لانیکەم یەک تیم هەڵبژێرە', ok: false);
      return;
    }
    if (role == 'worker' && workerId == null) {
      attSnack(context, 'کرێکارەکە هەڵبژێرە', ok: false);
      return;
    }
    try {
      final r = await AttendanceService.setUserRole(u.id, role, teams.toList(),
          workerId: role == 'worker' || role == 'supervisor' ? workerId : null);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'پاشەکەوت کرا ✅' : (r == 'invalid' ? 'ناتوانیت ڕۆڵی خۆت بگۆڕیت' : AttendanceService.message(r)),
          ok: r == 'ok');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  static (IconData, Color) _roleLook(String r) => switch (r) {
        'admin' => (Icons.admin_panel_settings_rounded, attBlue),
        'supervisor' => (Icons.badge_rounded, AppColors.brand),
        'worker' => (Icons.engineering_rounded, const Color(0xFF6D4C9F)),
        _ => (Icons.hourglass_top_rounded, attOrange),
      };

  Widget _userCard(AppUser u) {
    final (icon, color) = _roleLook(u.role);
    final detail = [
      if (u.isSupervisor && u.teams.isNotEmpty) u.teams.map((k) => _teamName(widget.teams, k)).join('، '),
      if (u.role == 'worker' && u.workerName.isNotEmpty && u.workerName != u.label) u.workerName,
    ].join(' • ');
    Widget warn(IconData i, String t) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Icon(i, size: 15, color: attRed),
            const SizedBox(width: 4),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 12, color: attRed, fontWeight: FontWeight.w700))),
          ]),
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _edit(u),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(u.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(20)),
                    child: Text(u.role == 'pending' ? 'چاوەڕوان' : _roleName(u.role),
                        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
                  ),
                ]),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(detail, style: const TextStyle(fontSize: 12.5)),
                  ),
                if (u.name.isNotEmpty && u.phone.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(children: [
                      const Icon(Icons.phone_rounded, size: 13, color: AppColors.muted),
                      const SizedBox(width: 4),
                      Text(u.phone,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                    ]),
                  ),
                if (u.role == 'pending')
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('دەست لێی بدە بۆ دانی ڕۆڵ',
                        style: TextStyle(fontSize: 12, color: attOrange, fontWeight: FontWeight.w700)),
                  ),
                if (u.deviceBlockedAt != null) warn(Icons.phonelink_lock_rounded, 'هەوڵی کردنەوە لە مۆبایلێکی تر'),
                if (u.clockWrong)
                  warn(Icons.schedule_rounded,
                      'کاتی مۆبایلەکەی ${(u.clockSkew!.abs() / 60).round()} خولەک ${u.clockSkew! > 0 ? 'لە پێشە' : 'لە دواوەیە'}'),
              ]),
            ),
            const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }

  /// کارتی ڕێنمایی: ئایکۆن، ناونیشان، ڕوونکردنەوە، دوگمەکان
  Widget _actionCard(IconData icon, Color color, String title, String sub, VoidCallback onTap, {Key? key}) => Material(
        key: key,
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: _creating ? null : onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(14)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, color: AppColors.muted, height: 1.4)),
                ]),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final users = _users;
    int count(String? r) => users == null ? 0 : users.where((u) => r == null || u.role == r).length;
    final pending = count('pending');
    final q = _query;
    final shown = users
        ?.where((u) => _roleFilter == null || u.role == _roleFilter)
        .where((u) => q.isEmpty || u.label.contains(q) || u.phone.contains(q) || u.workerName.contains(q))
        .toList()
      ?..sort((a, b) => (a.role == 'pending' ? 0 : 1).compareTo(b.role == 'pending' ? 0 : 1));
    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: attStickyList(
            side: 14,
            topPad: 10,
            bottomPad: 24,
            top: [
              // ── ١. داواکارییە چاوەڕوانەکان (لە سەرەوە، بۆ ئەوەی ون نەبن) ──
              if (pending > 0) ...[
                Material(
                  color: attOrange.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => AccountRequestsScreen(teams: widget.teams)))
                        .then((_) => _load()),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        const Icon(Icons.hourglass_top_rounded, color: attOrange),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('$pending داواکاریی ئەکاونتی نوێ',
                              style: const TextStyle(color: attOrange, fontWeight: FontWeight.w800)),
                        ),
                        const Text('بینین و پەسەندکردن', style: TextStyle(color: attOrange, fontWeight: FontWeight.w700)),
                        const Icon(Icons.chevron_left_rounded, color: attOrange),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              // ── ٢. کارەکان: یەک کەس + بە کۆمەڵ ──
              attCardGrid([
                _actionCard(Icons.person_add_alt_1_rounded, attBlue, 'یەک کارمەند',
                    'لە کارمەندان: ... ← ئەکاونتی ئەپ', () => DefaultTabController.maybeOf(context)?.index = 3),
                _actionCard(Icons.group_add_rounded, AppColors.brand, 'ئەکاونت بۆ هەمووان',
                    'بۆ ئەوانەی ئەکاونتیان نییە + کارت', _createAccounts, key: const Key('acc-bulk-create')),
                _actionCard(Icons.business_center_rounded, const Color(0xFF00838F), 'ستافی ئیدارە',
                    'ئەکاونت بۆ هەموو ستافی بێ ئەکاونت + کارت', () => _createAccounts(staff: true),
                    key: const Key('acc-bulk-staff')),
                _actionCard(Icons.qr_code_2_rounded, const Color(0xFF6A5ACD), 'کارتی QR ـی نوێ',
                    'پاسۆردی نوێ بۆ تیمێک', _newTeamCards),
                _actionCard(Icons.badge_rounded, AppColors.gold, 'باجی کرێکاران',
                    'باجی ناسنامە بۆ تیمێک (PDF)', _teamBadges),
                _actionCard(Icons.qr_code_scanner_rounded, attRed, 'هەڵوەشاندنەوەی هەموو QR',
                    'ئەگەر کارتەکان ون یان دزران', _revokeAllQr, key: const Key('acc-revoke-all-qr')),
              ], gap: 8, minWidth: 300),
              const SizedBox(height: 4),
              // ── ٤. ڕۆڵەکان ──
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text('هەموو ئەکاونتەکان',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900)),
              ),
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 2, 4, 0),
                child: Text('دەست لە هەر کەسێک بدە بۆ گۆڕینی ڕۆڵ، تیم، پاسۆرد یان مۆبایل.',
                    style: TextStyle(fontSize: 12.5, color: AppColors.muted)),
              ),
            ],
            sticky: [
              TextField(
                decoration: InputDecoration(
                  hintText: 'گەڕان بە ناو یان ژمارە',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (r, label) in [
                  (null, 'هەموو'),
                  ('pending', 'چاوەڕوان'),
                  ('admin', 'ئەدمین'),
                  ('supervisor', 'چاودێر'),
                  ('worker', 'کرێکار'),
                ])
                  if (r == null || count(r) > 0)
                    ChoiceChip(
                      label: Text('$label (${count(r)})'),
                      selected: _roleFilter == r,
                      onSelected: (_) => setState(() => _roleFilter = r),
                    ),
              ]),
            ],
            body: [
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (shown == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (shown.isEmpty)
                attEmptyView(Icons.person_search_rounded, 'هیچ کەسێک نەدۆزرایەوە')
              else
                attCardGrid([for (final u in shown) _userCard(u)], gap: 8, minWidth: 380),
            ],
          ),
        ),
      ),
    );
  }
}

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
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('بەڵێ')),
        ],
      ),
    ),
  );
  if (yes == true) await AuthService.signOut();
}
