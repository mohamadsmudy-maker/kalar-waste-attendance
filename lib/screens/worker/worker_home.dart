// lib/screens/worker/worker_home.dart
//
// 👷 شاشەی کرێکار:
//   • کار: دوگمەیەکی گەورەی سوور ← دادەگرێت ← سەوز دەبێت و شوێنەکەی
//     دەنێردرێت؛ هەر ٢٠ خولەک جارێک دووبارە (بێ ئینتەرنێتیش هەڵدەگیرێت).
//   • پشکنینی لەناکاو: ئاگادارییەک دێت و دەبێت لە ماوەیەکی دیاریکراودا سێلفی بگرێت.
//   • ئەم مانگە: مووچە و ڕۆژەکان لەسەر پەڕەی یەکەم (month_card.dart).
//   • ئەکاونتەکەم: مووچە، ڕۆژانی ئامادەنەبوون، لێبڕین و ئیزافی هەر مانگێک.
// هەموو بەشێک بەپێی سویچەکانی سەرپەرشتیار (FeatureService) پیشان دەدرێت.
import '../../services/receipt_service.dart';
import '../../services/payout_service.dart';
import '../payout_screen.dart';
import '../receipts_screen.dart';
import '../settings_screen.dart';
import '../help_screen.dart';
import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart';
import '../../services/auth_service.dart';
import '../../services/duty_service.dart';
import '../../services/face_match.dart';
import '../../services/features.dart';
import '../../services/my_month.dart';
import '../../services/my_starts.dart';
import '../../services/offline_cache.dart';
import '../../services/precise_location.dart';
import '../../services/push_service.dart';
import '../../services/server_clock.dart';
import '../../services/start_for.dart';
import '../../services/start_ready.dart';
import '../../services/start_reminders.dart';
import '../../services/staff_tools.dart';
import '../../services/worker_notices.dart';
import '../../widgets/announcement_bar.dart';
import '../../widgets/app_drawer.dart';
import '../action_sheet.dart' show SheetAction, SheetSection;
import '../../widgets/push_off_hint.dart';
import '../../widgets/refresh_bus.dart';
import '../admin/vehicles_tab.dart' show showVehicleQr;
import '../vehicle_swap_screen.dart' show SwapApi;
import '../../services/battery_guard.dart';
import '../../services/ops_service.dart';
import '../attendance_points_screen.dart' show ensureAtEndPlace, ensureInsideAttendancePoint;
import '../attendance_widgets.dart';
import '../../theme.dart';
import '../../widgets/identity_qr.dart';
import '../face_capture_screen.dart';
import '../start_flow.dart';
import '../store/store_screen.dart';
import '../workshop/workshop_screen.dart';
import '../../services/workshop_service.dart';
import '../../services/store_service.dart';
import '../worker_profile_screen.dart';
import 'my_fines_screen.dart';
import 'month_card.dart';
import 'my_items_screen.dart';
import 'my_places.dart';
import 'team_starts.dart';
import 'my_vehicles_tab.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';
import '../../widgets/app_window.dart';
import '../../widgets/min_box.dart';
import '../staff_complaint_screen.dart';

class WorkerHome extends StatefulWidget {
  const WorkerHome({super.key, required this.me, this.onRefresh, this.onRenew});

  final AppUser me;

  /// بارکردنەوەی زانیارییەکان (بۆ نموونە دوای ناردنی وێنەی سەرەکی)
  final Future<void> Function()? onRefresh;

  /// هەمان شت بەبێ سپلاش: کاتی کار و سویچەکان لە شوێنی خۆیان نوێ دەبنەوە
  final Future<void> Function()? onRenew;

  /// بۆ تاقیکردنەوە: کەرەستەکانی «ئەکاونتەکەم»
  @visibleForTesting
  static Future<List<Equipment>> Function()? itemsLoader;

  /// بۆ تاقیکردنەوە: ئایا بەرپرسی مەخزەنە؟
  @visibleForTesting
  static Future<bool> Function()? storeKeeperCheck;

  /// بۆ تاقیکردنەوە: ئایا بەرپرسی وەرشەیە؟
  static Future<bool> Function()? workshopCheck;
  @visibleForTesting
  static Future<bool> Function()? payerCheck;

  /// بۆ تاقیکردنەوە: ئۆتۆمبێلەکانی شۆفێر
  @visibleForTesting
  static Future<List<Vehicle>> Function()? vehicleLoader;

  @override
  State<WorkerHome> createState() => _WorkerHomeState();
}

class _WorkerHomeState extends State<WorkerHome> with RefreshOn {
  /// شۆفێر: ئەو ئۆتۆمبێلانەی سەرپەرشتیار پێی داون (تابی «ئۆتۆمبێلەکەم»)، و ئەوەی لەوێ هەڵبژێردراوە
  List<Vehicle> _vehicles = const [];
  int? _vehicleId;

  /// ئەوەی ئەمڕۆ لەجیاتی هی خۆی بەکاریدەهێنێت (ئاڵوگۆڕی پەسەندکراو): گازی ئەمڕۆ لەسەر ئەوە تۆمار دەکرێت
  Vehicle? _todayVehicle;

  bool get _drives => _vehicles.isNotEmpty || _todayVehicle != null;
  late final AppLifecycleListener _life;

  /// ستافی ئیدارە کە سەرپەرشتیار کردوویەتی بە بەرپرسی مەخزەن
  bool _storeKeeper = false;
  bool _workshop = false;
  bool _payer = false;

  @override
  void onRefreshAll() {
    _loadVehicle();
    _loadStoreKeeper();
    _loadWorkshop();
    _loadPayer();
    _loadStarts();
  }

  /// ئەپەکە بە پرۆفایلی هەڵگیراو دەکرێتەوە و کەمێک دواتر هی سێرڤەر دێت
  @override
  void didUpdateWidget(WorkerHome old) {
    super.didUpdateWidget(old);
    if (old.me != widget.me) {
      _useProfile();
      _remind(); // لەوانەیە وێنەکەی پەسەند کرابێت
    }
  }

  void _useProfile() {
    final me = widget.me;
    DutyService.instance.stillExempt = me.noStillCheck;
    DutyService.instance.detailed = me.detailed;
    DutyService.lateFaceScore =
        (path) => FaceMatch.compare(workerId: me.workerId, refPath: me.workerFaceRef, selfiePath: path);
    unawaited(FaceMatch.warmUp(me.workerId, me.workerFaceRef));
  }

  @override
  void initState() {
    super.initState();
    // 📴 ئامادەکاری بۆ کاتی بێ ئینتەرنێت: پەنجەمۆری وێنەی سەرەکی و شوێنی ناردنی ئامادەبوون پێشوەختە لەسەر مۆبایلن
    _useProfile();
    // 🏁 شوێنی کۆتایی کار: بێ ئینتەرنێتیش دەزانرێت
    unawaited(AttendancePointService.myEnd().then((_) {}, onError: (Object _) {}));
    if (FeatureService.current.value.attendancePoint) {
      unawaited(AttendancePointService.mine().then((_) {}, onError: (Object _) {}));
    }
    DutyService.instance.addListener(_onDuty);
    DutyService.instance.restore();
    _loadVehicle();
    // ئاڵوگۆڕەکە کاتێک پەسەند دەکرێت کە ئەپەکە لە پشتەوەیە
    _life = AppLifecycleListener(onResume: () {
      if (_drives || widget.me.workerJob == 'driver') unawaited(_loadVehicle());
      unawaited(_loadStarts());
    });
    FeatureService.current.addListener(_remind);
    unawaited(_loadStarts());
    _loadStoreKeeper();
    _loadWorkshop();
    _loadPayer();
    // 🔔 ئامادەنەبوون و لێبڕینی نوێ ← ئاگادارکردنەوە
    WorkerNotices.start();
    // 📦 ئاگادارکردنەوەی Firebase (کەرەستەی مەخزەن) تەنانەت کاتێک ئەپەکە داخراوە.
    // مۆڵەتەکە لێرە ناپرسرێت: لە پەنجەرەی پێش دەستپێکردنی کاردا (StartReady) لەگەڵ ڕوونکردنەوە
    unawaited(PushService.start(askPermission: false));
  }

  @override
  void dispose() {
    DutyService.instance.removeListener(_onDuty);
    FeatureService.current.removeListener(_remind);
    _life.dispose();
    WorkerNotices.stop();
    super.dispose();
  }

  /// 🚫 سێرڤەر دەستپێکردنێکی تۆمار نەکرد: لەوانەیە کاتی کار یان قۆناغەکە لەو کاتەوە گۆڕابێت
  DutyRefusal? _seenRefusal;
  bool _wasOn = false;
  void _onDuty() {
    final r = DutyService.instance.refusal, on = DutyService.instance.active;
    if (on != _wasOn) {
      _wasOn = on;
      _remind(); // دەستی پێکرد: بیرخستنەوەکانی ئەم شەفتە لادەبرێن
    }
    if (identical(r, _seenRefusal)) return;
    _seenRefusal = r;
    if (r == null) return;
    unawaited(widget.onRenew?.call());
    unawaited(_loadStarts());
  }

  /// ⏰ کاتەکانی دەستپێکردنی هەفتەی داهاتوو: داخستنی دوگمەکە و بیرخستنەوەکان
  Future<void> _loadStarts() async {
    if (widget.me.isOffice) return;
    await MyStarts.load();
    if (mounted) _remind();
  }

  void _remind() {
    if (widget.me.isOffice) return;
    unawaited(StartReminders.refresh(
        ready: !FeatureService.current.value.faceReference || widget.me.workerFaceStatus == 'approved'));
  }

  Future<void> _loadStoreKeeper() async {
    final v = await (WorkerHome.storeKeeperCheck ?? StoreService.canUse)();
    if (mounted && v) setState(() => _storeKeeper = true);
  }

  Future<void> _loadWorkshop() async {
    final v = await (WorkerHome.workshopCheck ?? WorkshopService.canUse)();
    if (mounted && v) setState(() => _workshop = true);
  }

  Future<void> _loadPayer() async {
    final v = await (WorkerHome.payerCheck ?? PayoutService.canUse)();
    if (mounted && v) setState(() => _payer = true);
  }

  Future<void> _loadVehicle() async {
    try {
      final v = await (WorkerHome.vehicleLoader ?? () => VehicleService.vehicles(activeOnly: true))();
      if (mounted) setState(() => _vehicles = v);
    } catch (_) {
      // بێ ئینتەرنێت: ئەوەی پێشوو دەمێنێتەوە
    }
    if (_vehicles.isEmpty && widget.me.workerJob != 'driver') return;
    try {
      final day = SwapApi.today();
      final s = (await SwapApi.list()).where((s) => s.mine && s.approved && s.workDate == day).firstOrNull;
      if (mounted) setState(() => _todayVehicle = s == null ? null : Vehicle(id: s.toVehicle, name: s.toName));
    } catch (_) {
      // بێ ئینتەرنێت: ئەوەی پێشوو دەمێنێتەوە
    }
  }

  /// ⛽ QR ـی ئۆتۆمبێل بۆ گاز و وەرشە؛ ئەگەر زیاتر لە یەک هەبێت دەپرسێت کامیان
  Future<void> _showVehicleQr(BuildContext context) async {
    final day = _todayVehicle;
    final all = [?day, ..._vehicles.where((v) => v.id != day?.id)];
    final v = all.length == 1
        ? all.first
        : await attPickSheet<Vehicle>(context,
            title: 'QR ـی کام ئۆتۆمبێل؟',
            icon: Icons.local_shipping_rounded,
            options: [for (final x in all) (x, x.label, x.id == day?.id ? 'ئەمڕۆ ئەمە بەکاردێنیت' : null)]);
    if (v != null && context.mounted) await showVehicleQr(context, v);
  }

  /// 🪪 بێ ئینتەرنێتیش کار دەکات: کۆدەکە لەسەر مۆبایلەکە دروست دەکرێت
  Future<void> _showQr(BuildContext context) {
    final me = widget.me;
    return showIdentityQr(context,
        workerId: me.workerId!,
        name: me.workerName.isNotEmpty ? me.workerName : me.label,
        sub: me.workerPlace,
        onVehicle: _drives ? () => _showVehicleQr(context) : null);
  }

  Future<void> _open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  /// ئەرکەکانی ئەم کەسە جگە لە پیشەکەی
  List<String> get _duties => [
        if (_storeKeeper) 'بەرپرسی مەخزەن',
        if (_workshop) 'بەرپرسی وەرشە',
      ];

  @override
  Widget build(BuildContext context) {
    final me = widget.me;
    final office = me.isOffice;
    final name = me.workerName.isNotEmpty ? me.workerName : me.label;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: _drives ? 3 : 2,
        child: Scaffold(
          appBar: AppBar(
            leading: const AppMenuButton(),
            title: Text(name, style: const TextStyle(fontWeight: FontWeight.w900)),
            actions: [
              // ستافی ئیدارە: ئەم بەشانە لە پەڕەی یەکەم و لە مێنیودان
              if (_payer && !office)
                IconButton(
                  key: const Key('worker-pay'),
                  tooltip: 'دانی مووچە',
                  icon: const Icon(Icons.payments_rounded),
                  onPressed: () => _open(const PayoutScreen()),
                ),
              if (_workshop && !office)
                IconButton(
                  key: const Key('worker-workshop'),
                  tooltip: 'وەرشە',
                  icon: const Icon(Icons.car_repair_rounded),
                  onPressed: () => _open(const WorkshopScreen()),
                ),
              if (_storeKeeper && !office)
                IconButton(
                  key: const Key('worker-store'),
                  tooltip: 'مەخزەن',
                  icon: const Icon(Icons.inventory_2_rounded),
                  onPressed: () => _open(const StoreScreen()),
                ),
              if (me.workerId != null)
                IconButton(
                  key: const Key('worker-qr'),
                  tooltip: 'QR ـی ناسنامەکەم',
                  icon: const Icon(Icons.qr_code_2_rounded),
                  onPressed: () => _showQr(context),
                ),
              // ستافی ئیدارە چاودێری نییە
              if (!office)
                IconButton(
                  tooltip: 'پەیوەندی بە چاودێرەکەم',
                  icon: const Icon(Icons.support_agent_rounded),
                  onPressed: () => showSupervisorContacts(context),
                ),
            ],
            bottom: TabBar(
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white70,
              indicatorColor: AppColors.gold,
              tabs: [
                Tab(icon: Icon(office ? Icons.business_center_rounded : Icons.touch_app_rounded), text: 'کار'),
                if (_drives)
                  Tab(
                      icon: const Icon(Icons.local_shipping_rounded),
                      text: _vehicles.length > 1 ? 'ئۆتۆمبێلەکانم' : 'ئۆتۆمبێلەکەم'),
                const Tab(icon: Icon(Icons.account_balance_wallet_rounded), text: 'ئەکاونتەکەم'),
              ],
            ),
          ),
          // Builder: «مووچە و لێبڕینەکانم» تابی ئەکاونت دەکاتەوە
          drawer: Builder(builder: (ctx) => AppDrawer(
            name: name,
            role: me.workerRole,
            place: office && _duties.isNotEmpty ? _duties.join('، ') : me.workerTeamName,
            sections: [
              SheetSection('هەژمارەکەم', [
                if (me.workerId != null) ...[
                  SheetAction('myqr', Icons.qr_code_2_rounded, 'QR ـی ناسنامەکەم', color: AppColors.fuel),
                  const SheetAction('profile', Icons.account_circle_rounded, 'پرۆفایلەکەم'),
                ],
                const SheetAction('myaccount', Icons.receipt_long_rounded, 'مووچە و لێبڕینەکانم', color: Color(0xFF2B6CB0)),
                if (FeatureService.current.value.leaveRequests)
                  const SheetAction('leave', Icons.beach_access_rounded, 'داوای مۆڵەت', color: Color(0xFF0E7C86)),
              ]),
              SheetSection('بەشەکانم', [
                if (_storeKeeper) SheetAction('store', Icons.warehouse_rounded, 'مەخزەن', color: AppColors.fuel),
                if (_workshop)
                  const SheetAction('workshop', Icons.car_repair_rounded, 'وەرشە', color: Color(0xFF2F4A5C)),
                if (_payer) const SheetAction('pay', Icons.payments_rounded, 'دانی مووچە', color: Color(0xFF0F6A44)),
              ]),
              SheetSection('کارەکەم', [
                if (!office)
                  const SheetAction('boss', Icons.support_agent_rounded, 'پەیوەندی بە چاودێرەکەم', color: Color(0xFFB84A0E)),
                const SheetAction('receipts', Icons.move_to_inbox_rounded, 'وەرگرتنەکانم', color: Color(0xFFB7791F)),
                if (FeatureService.current.value.staffComplaints)
                  const SheetAction('complain', Icons.record_voice_over_rounded, 'سکاڵا بۆ سەرپەرشتیار', color: Color(0xFFB3261E)),
              ]),
            ],
            counts: () => {'receipts': ReceiptService.pending.value},
            stayOpen: const {'receipts', 'profile', 'store', 'workshop', 'pay', 'complain'},
            onSelect: (v) async {
              switch (v) {
                case 'myqr':
                  await _showQr(context);
                case 'profile':
                  await openMyProfile(context, me);
                case 'myaccount':
                  openMyAccount(ctx);
                case 'leave':
                  if (await requestMyLeave(context)) RefreshBus.fire();
                case 'store':
                  await _open(const StoreScreen());
                case 'workshop':
                  await _open(const WorkshopScreen());
                case 'pay':
                  await _open(const PayoutScreen());
                case 'complain':
                  await openStaffComplaint(context);
                case 'boss':
                  await showSupervisorContacts(context);
                case 'receipts':
                  await _open(const ReceiptsScreen());
                  ReceiptService.refresh();
              }
            },
            settings: SettingsRole.worker,
            help: [
              if (!office) ...[HelpRole.worker, HelpRole.driver],
              if (_storeKeeper) HelpRole.store,
              if (_workshop) HelpRole.workshop,
              if (office && _duties.isEmpty) HelpRole.worker,
            ],
          )),
          body: WideBody(maxWidth: 760, child: Column(children: [
            const AnnouncementBar(),
            const PushOffHint(),
            const ReceiptsBanner(),
            Expanded(child: TabBarView(children: [
            // قۆناغی ١: تەنها چاودێر ئامادەنەبوون دەنێرێت — کرێکار دوگمەی کاری نییە
            // (ئەگەر دەوامێکی کراوەی پێشووی هەبێت، هێشتا دەتوانێت کۆتایی پێبهێنێت)
            ListenableBuilder(
              listenable: Listenable.merge([FeatureService.current, DutyService.instance]),
              builder: (context, _) => DutyRefusalNote(child: () {
                final f = FeatureService.current.value;
                if (!f.selfAttendance && !widget.me.selfAttendance && !DutyService.instance.active) {
                  if (office) {
                    return OfficePanel(
                      me: me,
                      duties: _duties,
                      onStore: _storeKeeper ? () => _open(const StoreScreen()) : null,
                      onWorkshop: _workshop ? () => _open(const WorkshopScreen()) : null,
                      onPay: _payer ? () => _open(const PayoutScreen()) : null,
                    );
                  }
                  return Phase1Panel(shifts: widget.me.workerShifts, workerId: widget.me.workerId);
                }
                return f.faceReference && widget.me.workerFaceStatus != 'approved'
                    ? FaceRefGate(me: widget.me, onRefresh: widget.onRefresh)
                    : DutyPanel(me: widget.me);
              }()),
            ),
            if (_drives)
              MyVehiclesTab(
                vehicles: _vehicles,
                selected: _vehicleId,
                today: _todayVehicle,
                onPick: (id) => setState(() => _vehicleId = id),
                onRefresh: _loadVehicle,
              ),
            _AccountTab(me: me, duties: _duties, onQr: () => _showQr(context)),
          ])),
          ])),
        ),
      ),
    );
  }
}

/// تابی «ئەکاونتەکەم» (هەمیشە دوایینە)
void openMyAccount(BuildContext context) {
  final tabs = DefaultTabController.maybeOf(context);
  tabs?.animateTo(tabs.length - 1);
}

/// 👤 پرۆفایلی خۆم: زانیاری، بەڵگەنامەکان و QR
Future<void> openMyProfile(BuildContext context, AppUser me) => Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WorkerProfileScreen(
        workerId: me.workerId!,
        mode: ProfileMode.self,
        shifts: [for (final s in me.workerShifts) AttShift(key: s.key, name: s.name)],
        shiftHours: {
          // کاتەکان هی تیمەکەن؛ ستافی ئیدارە تیمی نییە
          for (final s in me.isOffice ? const <WorkerShift>[] : me.workerShifts)
            if (attShiftHours(s).isNotEmpty) s.key: attShiftHours(s),
        },
      ),
    ));

/// 🏖 داوای مۆڵەت → true ئەگەر نێردرا (یان بێ ئینتەرنێت هەڵگیرا)
Future<bool> requestMyLeave(BuildContext context) async {
  final f = await showLeaveForm(context, title: 'داوای مۆڵەت', today: ServerClock.now());
  if (f == null) return false;
  try {
    final r = await AttendanceService.requestLeave(from: f.from, to: f.to, kind: f.kind, note: f.note, shift: f.shift);
    final sent = r == 'ok' || r == 'queued';
    if (context.mounted) {
      attSnack(context, r == 'ok' ? 'داواکاری نێردرا؛ چاوەڕێی بڕیاری چاودێر و سەرپەرشتیار بە' : AttendanceService.message(r),
          ok: sent);
    }
    return sent;
  } catch (e) {
    if (context.mounted) attSnack(context, 'نەنێردرا — ئینتەرنێت پێویستە', ok: false);
    return false;
  }
}

/// 📞 لیستی چاودێرەکانی تیمەکەم بە دوگمەی پەیوەندی
Future<void> showSupervisorContacts(BuildContext context) => showAppWindow<void>(
      context,
      (ctx) => AppWindow(
        title: 'پەیوەندی بە چاودێرەکەم',
        subtitle: 'ئەگەر ئامادەنەبوونێکی هەڵە یان کێشەیەکت هەیە',
        icon: Icons.support_agent_rounded,
        accent: attGreen,
        children: [
          FutureBuilder<List<(String, String)>>(
            future: TodayCard.supervisorsLoader(),
            builder: (ctx, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()));
              }
              final list = snap.data ?? const [];
              if (snap.hasError || list.isEmpty) {
                return AppWindowNote('ژمارەی چاودێرەکەت تۆمار نەکراوە — لە بەڕێوەبەرایەتی بپرسە',
                    icon: Icons.phone_disabled_rounded, color: attOrange);
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (name, phone) in list)
                  Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: AppColors.line),
                      boxShadow: AppColors.softShadow,
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(children: [
                        Container(
                          width: 48,
                          height: 48,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(color: AppColors.mint, shape: BoxShape.circle),
                          child: Text(name.trim().isEmpty ? '?' : name.trim().characters.first,
                              style: TextStyle(
                                  fontSize: AppText.h2, fontWeight: FontWeight.w900, color: AppColors.deepText)),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                            // ژمارە هەمیشە لە یەک دێڕدا و چەپ بۆ ڕاست
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(phone,
                                  textDirection: TextDirection.ltr,
                                  style: TextStyle(
                                      fontSize: AppText.xl,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 1,
                                      color: AppColors.muted)),
                            ),
                          ]),
                        ),
                      ]),
                      const SizedBox(height: 12),
                      appWindowButton(
                        label: 'پەیوەندی بکە',
                        icon: Icons.call_rounded,
                        color: attGreen,
                        onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                      ),
                    ]),
                  ),
              ]);
            },
          ),
        ],
      ),
    );

/// 📋 ئەمڕۆ چاودێر چی بۆ نووسیوم: ئامادە / ئامادەنەبوون / مۆڵەت / هێشتا نەینێردووە
class TodayCard extends StatefulWidget {
  const TodayCard({super.key});

  /// بۆ تاقیکردنەوە
  static Future<List<TodayStatus>> Function() loader = AttendanceService.myToday;
  static Future<List<(String, String)>> Function() supervisorsLoader = AttendanceService.mySupervisors;

  @override
  State<TodayCard> createState() => _TodayCardState();
}

class _TodayCardState extends State<TodayCard> with RefreshOn {
  List<TodayStatus>? _items;
  Timer? _timer;

  @override
  void onRefreshAll() => _load();

  @override
  void initState() {
    super.initState();
    _load();
    // چاودێر لەوانەیە دواتر بینێرێت
    _timer = Timer.periodic(const Duration(minutes: 15), (_) => _load());
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await TodayCard.loader();
      if (mounted) setState(() => _items = r);
    } catch (e) {
      debugPrint('⚠️ my today: $e');
      if (mounted) setState(() => _items ??= const []);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    return Column(children: [
      for (final t in items)
        Builder(builder: (context) {
          final (color, icon, text) = switch (t.status) {
            'present' => (attGreen, Icons.check_circle_rounded, 'ئامادە'),
            'absent' => (attRed, Icons.cancel_rounded, 'ئامادەنەبوون'),
            'leave' => (attBlue, Icons.event_available_rounded, 'مۆڵەت'),
            _ => (AppColors.muted, Icons.hourglass_top_rounded, 'هێشتا نەنێردراوە'),
          };
          return Card(
            elevation: 0,
            color: Color.alphaBlend(color.withValues(alpha: 0.10), AppColors.surface),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              side: BorderSide(color: color.withValues(alpha: 0.6), width: 1.5),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Icon(icon, color: AppColors.fg(color), size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('ئەمڕۆ — ${t.shiftName}', style: TextStyle(fontSize: AppText.md, color: AppColors.ink)),
                    Text(text, style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: AppColors.fg(color))),
                    if (t.note != null && t.note!.isNotEmpty)
                      Text(t.note!, style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700, color: AppColors.fg(color))),
                    if (t.status == 'absent')
                      Text('ئەگەر هەڵەیە، پەیوەندی بە چاودێرەکەت بکە',
                          style: TextStyle(fontSize: AppText.md, color: AppColors.ink)),
                  ]),
                ),
              ]),
            ),
          );
        }),
      const SizedBox(height: 6),
    ]);
  }
}

/// 🔔 ئەو ڕۆژانەی ئامادەنەبوون دراوە یان لێبڕین کراوە (دوایین ٣٠ ڕۆژ)
class NoticesCard extends StatelessWidget {
  const NoticesCard({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<List<WorkerNotice>?>(
        valueListenable: WorkerNotices.current,
        builder: (context, list, _) {
          list = list?.where((n) => !n.isItem).toList();
          if (list == null || list.isEmpty) return const SizedBox.shrink();
          return Card(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  Icon(Icons.notifications_active_rounded, color: attOrange),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text('ئامادەنەبوون و لێبڕینەکانت (30 ڕۆژی ڕابردوو)',
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  ),
                ]),
                const SizedBox(height: 6),
                for (final n in list.take(10))
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(n.isFine ? Icons.receipt_long_rounded : Icons.event_busy_rounded,
                        color: n.isFine ? attOrange : attRed, size: 28),
                    title: Text(n.isFine ? 'لێبڕین: ${n.title}' : (n.title == 'ئامادەنەبوون' ? 'ئامادەنەبوون' : 'ئامادەنەبوون: ${n.title}'),
                        style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg, color: AppColors.ink)),
                    subtitle: Text(
                      [
                        AttendanceService.dmy(n.date),
                        if (n.shiftName != null) n.shiftName!,
                      ].join(' — '),
                      style: TextStyle(fontSize: AppText.md, color: AppColors.ink),
                    ),
                    trailing: n.amount == null
                        ? null
                        : Text('${AttendanceService.money(n.amount!)}\u00A0د.',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.fg(attRed))),
                  ),
              ]),
            ),
          );
        },
      );
}

/// 👔 پەڕەی یەکەمی ستافی ئیدارە: پیشەی خۆی، ئەو بەشانەی بەرپرسیانە، و مانگەکەی.
/// هیچ شتێکی کرێکاری تێدا نییە (چاودێر، لیستی ئامادەبوون، دوگمەی کار).
class OfficePanel extends StatelessWidget {
  const OfficePanel({super.key, required this.me, this.duties = const [], this.onStore, this.onWorkshop, this.onPay});

  final AppUser me;
  final List<String> duties;
  final VoidCallback? onStore, onWorkshop, onPay;

  Widget _part(Key key, IconData icon, Color color, String title, String sub, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(top: 12),
        child: Material(
          color: AppColors.surface,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.xl), side: BorderSide(color: AppColors.line)),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            key: key,
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                      color: AppColors.fg(color).withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: Icon(icon, color: AppColors.fg(color), size: 28),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                    Text(sub, style: TextStyle(fontSize: AppText.md, color: AppColors.muted)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ]),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => ListView(
        key: const Key('office-panel'),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: Row(children: [
              Icon(Icons.business_center_rounded, color: AppColors.brand, size: 26),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(me.workerRole,
                      style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: AppColors.deepText)),
                  Text(duties.isEmpty ? me.workerTeamName : duties.join('، '),
                      style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.deepText)),
                ]),
              ),
            ]),
          ),
          if (onStore case final f?)
            _part(const Key('office-store'), Icons.inventory_2_rounded, AppColors.warn, 'مەخزەن',
                'وەرگرتن، دان و گەڕاندنەوەی کەرەستە', f),
          if (onWorkshop case final f?)
            _part(const Key('office-workshop'), Icons.car_repair_rounded, attBlue, 'وەرشە',
                'چاککردنەوەی ئۆتۆمبێلەکان', f),
          if (onPay case final f?)
            _part(const Key('office-pay'), Icons.payments_rounded, attGreen, 'دانی مووچە',
                'سکانی باج و دانی مووچەی کارمەندان', f),
          HomeMonthCard(workerId: me.workerId, onTap: () => openMyAccount(context), office: true),
          const SizedBox(height: 12),
          const NoticesCard(),
        ],
      );
}

/// قۆناغی ١: ئامادەبوون تەنها لەلایەن چاودێرەوە تۆمار دەکرێت
/// ڕیزبەندی: ① ئەمڕۆ ② ئەم مانگە (مووچە و ڕۆژەکان) ③ کاتی کار ④ ئاگادارییەکان ⑤ پەیوەندی ⑥ دوگمەی کار (بەم زووانە)
class Phase1Panel extends StatelessWidget {
  const Phase1Panel({super.key, this.shifts = const [], this.workerId});

  final List<WorkerShift> shifts;
  final int? workerId;

  void _soon(BuildContext context) => showDialog<void>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            icon: Icon(Icons.hourglass_top_rounded, color: AppColors.hiVisText, size: 40),
            title: const Text('بەم زووانە بەکار دەکەوێت'),
            content: const Text(
              'ئەم دوگمەیە بەم زووانە چالاک دەکرێت. ئەو کاتە لە سەرەتای کار دایدەگریت و پرتەقاڵی دەبێت، '
              'لە کاتی کارکردنیش سەوز دەبێت.\n\nئێستا پێویست ناکات هیچ بکەیت — چاودێرەکەت ئامادەبوونت تۆمار دەکات.',
              style: TextStyle(fontSize: AppText.lg, height: 1.6),
            ),
            actions: [FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('باشە'))],
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final timed = [for (final s in shifts) if (s.start.isNotEmpty || s.end.isNotEmpty) s];
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      children: [
        // ① ئەمڕۆ: چاودێر چی تۆمار کردووە
        const TodayCard(),
        Container(
          padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
          decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Row(children: [
            Icon(Icons.verified_user_rounded, color: AppColors.brand, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Text('ئامادەبوونت لەلایەن چاودێرەکەتەوە تۆمار دەکرێت. پێویست ناکات هیچ دوگمەیەک دابگریت.',
                  style: TextStyle(fontSize: AppText.md, height: 1.5, fontWeight: FontWeight.w700, color: AppColors.deepText)),
            ),
          ]),
        ),
        // ② ئەم مانگە
        HomeMonthCard(workerId: workerId, onTap: () => openMyAccount(context)),
        // ③ کاتی کار
        if (timed.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.schedule_rounded, color: AppColors.brand, size: 20),
                SizedBox(width: 8),
                Expanded(child: Text('کاتی کارکردنت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
              ]),
              for (final s in timed) ...[
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text(s.name, style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.muted))),
                  const SizedBox(width: 8),
                  Flexible(
                    flex: 3,
                    child: Text('${attPretty(s.start)}  تا  ${attPretty(s.end)}',
                        textAlign: TextAlign.end,
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  ),
                ]),
              ],
            ]),
          ),
        ],
        MyPlacesCard(shifts: shifts),
        // ④ ئاگادارییەکان
        const SizedBox(height: 12),
        const NoticesCard(),
        // ⑤ پەیوەندی و ئەکاونت
        const SizedBox(height: 4),
        FilledButton.tonalIcon(
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: () => showSupervisorContacts(context),
          icon: const Icon(Icons.support_agent_rounded),
          label: const Text('پەیوەندی بە چاودێرەکەم', style: TextStyle(fontSize: AppText.lg)),
        ),
        // ⑥ دوگمەی کار: بچووک و ئارام لە خوارەوە (هێشتا ناچالاکە)
        const SizedBox(height: 18),
        Semantics(
          button: true,
          label: 'دەستپێکردنی کار — بەم زووانە',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: () => _soon(context),
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: AppColors.wash,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(children: [
                const Icon(Icons.power_settings_new_rounded, color: Color(0xFF9AA5A0), size: 26),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('دەستپێکردنی کار',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg, color: AppColors.muted)),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                  decoration: BoxDecoration(color: AppColors.soft(Color(0xFFFFE9DA)), borderRadius: BorderRadius.circular(AppRadius.xl)),
                  child: Text('بەم زووانە',
                      style: TextStyle(color: AppColors.hiVisText, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          ),
        ),
      ],
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// وێنەی سەرەکی: پێش یەکەم دەستپێکردنی کار
// ═══════════════════════════════════════════════════════════════════
class FaceRefGate extends StatefulWidget {
  const FaceRefGate({super.key, required this.me, this.onRefresh});

  final AppUser me;
  final Future<void> Function()? onRefresh;

  @override
  State<FaceRefGate> createState() => FaceRefGateState();
}

class FaceRefGateState extends State<FaceRefGate> {
  bool _busy = false;

  Future<void> _take() async {
    final id = widget.me.workerId;
    if (id == null) return;
    final photo = await captureFace(context,
        liveness: FeatureService.current.value.liveness, title: 'وێنەی سەرەکی: سەیری کامێرا بکە');
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await AttendanceService.submitFaceRef(id, await File(photo.path).readAsBytes(),
          // 🤖 پەنجەمۆری ڕووخسار بۆ بەراوردی خۆکاری سێلفییەکانی داهاتوو
          onPath: (ref) => unawaited(FaceMatch.rememberRef(id, ref, photo.path)));
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'نێردرا ✅ چاوەڕێی پەسەندکردن بە' : AttendanceService.message(r), ok: r == 'ok');
      await widget.onRefresh?.call();
    } catch (e) {
      debugPrint('⚠️ face ref: $e');
      // تەنها هەڵەی ئینتەرنێت وەک «ئینتەرنێت» پیشان بدە؛ هەڵەی تر بە ڕوونی
      if (mounted) {
        attSnack(context, isNetworkError(e) ? 'نەنێردرا — ئینتەرنێت پێویستە' : 'نەنێردرا — ${friendlyError(e)}',
            ok: false);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.me.workerFaceStatus;
    final (icon, color, title, text) = switch (status) {
      'pending' => (
          Icons.hourglass_top_rounded,
          attOrange,
          'چاوەڕێی پەسەندکردن',
          'وێنەکەت نێردرا. کاتێک بەڕێوەبەر یان چاودێرەکەت پەسەندی کرد، دەتوانیت دەست بە کار بکەیت.',
        ),
      'rejected' => (
          Icons.refresh_rounded,
          attRed,
          'وێنەکە ڕەتکرایەوە',
          'وێنەکە ڕوون نەبوو. لە شوێنێکی ڕووناک، بێ عەینەک و کڵاو، دووبارە وێنە بگرە.',
        ),
      _ => (
          Icons.face_retouching_natural_rounded,
          attBlue,
          'وێنەی سەرەکی',
          'پێش دەستپێکردنی کار، وێنەیەکی ڕوونی ڕووخسارت بگرە. لە هەر جارێک کە دەست بە کار دەکەیت، '
              'ڕووخسارت لەگەڵ ئەم وێنەیە بەراورد دەکرێت.\n\n'
              '• لە شوێنێکی ڕووناک بە\n• عەینەکی ڕەش و کڵاو لابە\n• ڕاستەوخۆ سەیری کامێرا بکە',
        ),
    };
    return RefreshIndicator(
      onRefresh: () async => widget.onRefresh?.call(),
      child: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          const SizedBox(height: 20),
          Icon(icon, size: 80, color: AppColors.fg(color)),
          const SizedBox(height: 12),
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900)),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(fontSize: AppText.lg, height: 1.6)),
          const SizedBox(height: 24),
          if (status != 'pending')
            MinBox(
              height: 54,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                onPressed: _busy ? null : _take,
                icon: _busy
                    ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.camera_front_rounded),
                label: const Text('وێنە بگرە', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
              ),
            )
          else
            OutlinedButton.icon(
              onPressed: () => widget.onRefresh?.call(),
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('نوێکردنەوە'),
            ),
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// دەستپێکردنی تۆمارنەکراو
// ═══════════════════════════════════════════════════════════════════
/// 🚫 بۆچی دەستپێکردنەکە تۆمار نەکرا، و کرێکار چی بکات
String refusalText(DutyRefusal r) => switch (r.reason) {
      'late' => 'زیاتر لە ${FeatureService.current.value.lateMinutes} خولەک دوای سەرەتای کار بوو، بۆیە بە ئامادەنەبوو '
          'دەژمێردرێیت. ئەگەر هەڵەیە، پەیوەندی بە چاودێرەکەتەوە بکە.',
      'hours' => 'لە دەرەوەی کاتی کار بوو. کاتی کارەکەت لەم پەڕەیەدا ببینە و لە کاتی خۆیدا دووبارە دەست پێ بکە.',
      'no_hours' => 'کاتی کاری ئەم شەفتە دیاری نەکراوە. پەیوەندی بە بەڕێوەبەرەوە بکە.',
      'too_old' => 'زیاتر لە 7 ڕۆژ بێ ئینتەرنێت مایەوە. پەیوەندی بە چاودێرەکەتەوە بکە.',
      'phase1' => 'ئێستا چاودێرەکەت ئامادەبوون تۆمار دەکات؛ پێویست ناکات دەست پێ بکەیت.',
      _ => 'هەڵەیەک ڕوویدا. دووبارە دەست پێ بکە.',
    };

String refusalTitle(DutyRefusal r, [DateTime? today]) {
  final now = today ?? ServerClock.now();
  final same = r.at.year == now.year && r.at.month == now.month && r.at.day == now.day;
  return 'دەستپێکردنی ${same ? '' : '${AttendanceService.dmy(r.at)}، '}${attClock(r.at)} تۆمار نەکرا';
}

/// سێرڤەر هیچ لەم مۆبایلە وەرناگرێت ([DutyService.blocked])
String blockedText(int code) => switch (code) {
      -2 => 'ئەم مۆبایلە هی ئەکاونتەکەت نییە، بۆیە کارەکەت تۆمار نابێت. پەیوەندی بە بەڕێوەبەرەوە بکە.',
      -3 => 'وێنەی سەرەکیت هێشتا پەسەند نەکراوە. کە پەسەند کرا، کارەکەت خۆکار دەنێردرێت.',
      _ => 'ئەم ئەکاونتە هی کارمەند نییە، بۆیە کارەکەت تۆمار نابێت. پەیوەندی بە بەڕێوەبەرەوە بکە.',
    };

/// پەیامەکە لەسەر هەر شاشەیەکی «کار» دەمێنێتەوە تا کرێکار دەیخوێنێتەوە
/// (لەوانەیە وەڵامی سێرڤەر کاتژمێرێک دواتر بێت، کە ئینتەرنێت گەڕایەوە)
class DutyRefusalNote extends StatelessWidget {
  const DutyRefusalNote({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: DutyService.instance,
        builder: (context, _) {
          final r = DutyService.instance.refusal;
          return Column(children: [
            if (r != null && !DutyService.instance.active)
              Container(
                key: const Key('duty-refused'),
                margin: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
                decoration: BoxDecoration(
                  color: attRed.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: attRed.withValues(alpha: 0.45)),
                ),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.error_outline_rounded, color: AppColors.fg(attRed)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(refusalTitle(r), style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(attRed))),
                      const SizedBox(height: 2),
                      Text(refusalText(r), style: const TextStyle(fontSize: AppText.sm)),
                    ]),
                  ),
                  TextButton(
                    key: const Key('duty-refused-ok'),
                    onPressed: DutyService.instance.dismissRefusal,
                    child: const Text('باشە'),
                  ),
                ]),
              ),
            Expanded(child: child),
          ]);
        },
      );
}

// ═══════════════════════════════════════════════════════════════════
// دوگمەی کار
// ═══════════════════════════════════════════════════════════════════
/// دوگمەی کار و زانیارییەکانی (بۆ کرێکار و چاودێر)
class DutyPanel extends StatefulWidget {
  const DutyPanel({super.key, required this.me});

  final AppUser me;

  @override
  State<DutyPanel> createState() => DutyPanelState();
}

class DutyPanelState extends State<DutyPanel> with RefreshOn {
  bool _busy = false;

  /// هەر خولەکێک کاتی ماوە نوێ دەکاتەوە
  Timer? _clock;
  int _ticks = 0;

  /// ئەمڕۆ لە سێرڤەر: ئامادەنەبوون، مۆڵەت، یان کەسێکی تر بۆی دەستی پێکردووە
  List<TodayStatus> _today = const [];

  @override
  void onRefreshAll() => _loadToday();

  Future<void> _loadToday() async {
    try {
      final r = await TodayCard.loader();
      if (mounted) setState(() => _today = r);
    } catch (e) {
      debugPrint('⚠️ duty today: $e');
    }
  }

  /// «دووبارە بپشکنە»: لەوانەیە سەرپەرشتیار کاتەکەی گۆڕیبێت یان بە ئامادە نووسیبێتی
  Future<void> _recheck() async {
    setState(() => _busy = true);
    await Future.wait([MyStarts.load(), _loadToday()]);
    if (mounted) setState(() => _busy = false);
  }

  /// لە ڕێکخستنی مۆبایل گەڕایەوە: دۆخی لۆکەیشن یەکسەر نوێ دەبێتەوە
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    unawaited(_loadToday());
    _clock = Timer.periodic(const Duration(seconds: 30), (_) {
      if (!mounted) return;
      setState(() {});
      // هەر ١٠ خولەک: ئەوەی چاودێر یان سەرپەرشتیار گۆڕیویەتی
      if (++_ticks % 20 == 0 && !_duty.active) {
        unawaited(MyStarts.load());
        unawaited(_loadToday());
      }
    });
    _life = AppLifecycleListener(onResume: () {
      unawaited(_duty.recheckLocation());
      unawaited(_loadToday());
    });
  }

  @override
  void dispose() {
    _life.dispose();
    _clock?.cancel();
    super.dispose();
  }

  DutyService get _duty => DutyService.instance;

  /// ئەو شەفتانەی خۆی دەستیان پێ دەکات (تیمی شەفتێکی لەوانەیە هێشتا لە قۆناغی ١ ـدا بێت)
  List<WorkerShift> get _mine {
    final all = widget.me.workerShifts, self = [for (final s in all) if (s.self) s];
    return self.isEmpty ? all : self;
  }

  /// ⏰ سنووری دەستپێکردنی ئەم شەفتە لە ئێستادا (null = سنووری نییە)
  StartWindow? _window(WorkerShift s) => MyStarts.window(s, job: widget.me.workerJob);
  bool _late(WorkerShift s) => _window(s)?.closed(ServerClock.now()) ?? false;

  /// ئەو شەفتانەی ئێستا کاتیانە؛ یان تاکە شەفتەکەی.
  /// ئەوەی کاتی دەستپێکردنی بەسەرچووە تەنها دەمێنێتەوە ئەگەر هیچی تر نەبێت (دوگمەکە داخراوە).
  List<WorkerShift> _shiftsNow() {
    final shifts = _mine;
    final open = _duty.openShifts(shifts);
    final left = [for (final s in open) if (!_late(s)) s];
    if (left.isNotEmpty) return left;
    return open.isEmpty && shifts.length == 1 ? shifts : open;
  }

  /// شەفتی داخراو (کاتی دەستپێکردنی بەسەرچووە و هیچ شەفتێکی تری کراوە نییە)، یان null
  WorkerShift? get _closedShift {
    if (_duty.active) return null;
    final now = _shiftsNow();
    return now.isNotEmpty && now.every(_late) ? now.last : null;
  }

  void _tooLate(WorkerShift shift) {
    final w = _window(shift);
    setState(() {});
    attSnack(context, w == null ? 'کاتی دەستپێکردن بەسەرچوو' : 'کاتی دەستپێکردن تا ${attClock(w.until)} بوو', ok: false);
  }

  Future<void> _start() async {
    final shifts = _mine;
    if (_closedShift case final s?) {
      _tooLate(s);
      return;
    }
    final open = _shiftsNow();
    var shift = open.length == 1 ? open.first : null;
    if (shift == null && shifts.length > 1) {
      // دوو شەفت پێکەوە کراوەن (یان هیچیان): خۆکار یەکێک هەڵنابژێردرێت
      shift = await attPickSheet<WorkerShift>(context,
          title: 'کام شەفت؟',
          icon: Icons.schedule_rounded,
          options: [for (final s in open.isEmpty ? shifts : open) (s, s.name, attShiftHours(s))]);
    }
    shift ??= shifts.isEmpty ? const WorkerShift(key: '', name: 'کار') : null;
    if (shift == null || !mounted) return;

    // پێش کامێرا: ئایا ئێستا کاتی کارە، و کاتی دەستپێکردن ماوە؟
    final hours = DutyService.checkHours(shift, ServerClock.now());
    if (hours != null) {
      _hoursMessage(hours, shift);
      return;
    }
    final window = _window(shift);
    if (window != null && window.closed(ServerClock.now())) {
      _tooLate(shift);
      return;
    }

    // 🧭 یەکەم: شوێن (و ئاگادارکردنەوە)، پێش سێلفی — ڕەتکردنەوە سێلفی بەفیڕۆ نادات
    final ready = await StartReady.ensure(context);
    if (!mounted) return;
    if (ready != null) {
      await _startProblem(ready, shift);
      return;
    }

    // 📍 شوێنی ناردنی ئامادەبوون (نەک شوێنی کارکردن): هی ئەم شەفتە
    if (FeatureService.current.value.attendancePoint) {
      setState(() => _busy = true);
      final pos = await AttendancePointService.here();
      if (!mounted) return;
      setState(() => _busy = false);
      if (!await ensureInsideAttendancePoint(context, pos, shift: shift.key) || !mounted) return;
    }

    // سێلفی (ئەگەر سەرپەرشتیار چالاکی کردبێت): تەنها کامێرای ڕاستەوخۆ، نەک گەلەری
    FaceCapture? photo;
    if (FeatureService.current.value.checkinSelfie) {
      photo = await _takeSelfie();
      if (!mounted) return;
      if (photo == null) {
        attSnack(context, 'بۆ دەستپێکردنی کار دەبێت ڕووخسارت نیشانی کامێرا بدەیت', ok: false);
        return;
      }
    }

    setState(() => _busy = true);
    final face = photo == null ? null : await _faceScore(photo.path);
    if (!mounted) return;
    final r = await _duty.start(shift,
        photoPath: photo?.path,
        workerId: widget.me.workerId,
        liveness: photo?.liveness,
        faceScore: face,
        until: window?.until);
    if (!mounted) return;
    setState(() => _busy = false);
    switch (r) {
      case DutyStartResult.ok:
        // چەند چرکەیەک چاوەڕێی گەیشتن؛ بێ ئینتەرنێت ڕاستییەکەی پێ بڵێ
        for (var i = 0; i < 12 && _duty.pending > 0; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 250));
        }
        if (!mounted) return;
        // سێرڤەر تۆماری نەکرد: دوگمەکە گەڕاوەتەوە و هۆکارەکە دەوترێت
        if (_duty.refusal case final no? when !_duty.active) {
          await showDialog<void>(
            context: context,
            builder: (c) => AttAlert(
              icon: Icon(Icons.error_outline_rounded, color: AppColors.fg(attRed), size: 40),
              title: Text(refusalTitle(no)),
              content: Text(refusalText(no)),
              actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('باشە'))],
            ),
          );
          return;
        }
        if (_duty.blocked != 0) {
          attSnack(context, blockedText(_duty.blocked), ok: false);
          return;
        }
        attSnack(
          context,
          _duty.pending > 0
              ? 'دەستت بە کار کرد ✅ ئینتەرنێت نییە: هەموو شتێک لە مۆبایلەکەت هەڵدەگیرێت و کە ئینتەرنێت هات خۆکار دەنێردرێت'
              : _duty.searching
                  ? 'دەستت بە کار کرد ✅ GPS هێشتا شوێنەکەتی نەدۆزیوەتەوە؛ بڕۆ شوێنێکی کراوە'
                  : 'دەستت بە کار کرد ✅ شوێنەکەت نێردرا',
        );
        // 🔋 با مۆبایلەکە ئەپەکە لە پشتەوە نەکوژێنێت
        unawaited(BatteryGuard.askIfNeeded(context));
      case DutyStartResult.gpsOff:
      case DutyStartResult.denied:
      case DutyStartResult.deniedForever:
      case DutyStartResult.noHours:
      case DutyStartResult.outsideHours:
      case DutyStartResult.tooLate:
        await _startProblem(r, shift);
      case DutyStartResult.mockLocation:
        await showMockLocation(context, reported: true);
    }
  }

  /// گیروگرفتی پێش دەستپێکردن (لە پێش سێلفی یان دوای ناردن)
  Future<void> _startProblem(DutyStartResult r, WorkerShift shift) async {
    switch (r) {
      case DutyStartResult.gpsOff:
      case DutyStartResult.denied:
      case DutyStartResult.deniedForever:
        await startPhoneProblem(context, r);
      case DutyStartResult.noHours:
      case DutyStartResult.outsideHours:
        _hoursMessage(r, shift);
      case DutyStartResult.tooLate:
        _tooLate(shift);
      case DutyStartResult.ok:
      case DutyStartResult.mockLocation:
        break;
    }
  }

  /// 🤖 بەراوردی خۆکار بە وێنەی سەرەکی (تەنها بۆ سەرپەرشتیار دەردەکەوێت؛ هیچ ڕێگرییەک ناکات)
  Future<double?> _faceScore(String path) =>
      FaceMatch.compare(workerId: widget.me.workerId, refPath: widget.me.workerFaceRef, selfiePath: path);

  /// کامێرای پێشەوە بە پشکنینی زیندوویی (ئەگەر چالاک بێت)
  Future<FaceCapture?> _takeSelfie() =>
      captureFace(context, liveness: FeatureService.current.value.liveness, title: 'ڕووخسارت نیشانی کامێرا بدە');

  void _hoursMessage(DutyStartResult r, WorkerShift shift) {
    attSnack(
      context,
      r == DutyStartResult.noHours
          ? 'کاتی کاری ${shift.name} دیاری نەکراوە؛ پەیوەندی بە بەڕێوەبەرەوە بکە'
          : 'ئێستا کاتی کار نییە. دەتوانیت تەنها لە کاتی کاردا دەست پێ بکەیت (${attShiftHours(shift)})',
      ok: false,
    );
  }

  Future<void> _answerCheck() async {
    final photo = await _takeSelfie();
    if (photo == null || !mounted) return;
    setState(() => _busy = true);
    final face = await _faceScore(photo.path);
    if (!mounted) return;
    final ok = await _duty.answerCheck(photo.path, liveness: photo.liveness, faceScore: face);
    if (!mounted) return;
    setState(() => _busy = false);
    attSnack(context, ok ? 'سوپاس ✅ وێنەکەت نێردرا' : 'کاتی وەڵامدانەوە تەواو بووە', ok: ok);
  }

  /// کارتی سووری پشکنینی لەناکاو
  Widget _checkBanner() {
    final deadline = _duty.activeCheckDeadline;
    if (deadline == null) return const SizedBox.shrink();
    final left = deadline.difference(ServerClock.now());
    return Card(
      color: attRed,
      margin: const EdgeInsets.only(bottom: 16),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(children: [
          const Row(children: [
            Icon(Icons.notifications_active_rounded, color: Colors.white),
            SizedBox(width: 8),
            Expanded(
              child: Text('پشکنینی لەناکاو',
                  style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.xl)),
            ),
          ]),
          const SizedBox(height: 6),
          Text('وێنەیەکی ڕووخساری خۆت بگرە. ماوە: ${attDuration(left.isNegative ? Duration.zero : left)}',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
          const SizedBox(height: 10),
          MinBox(
            width: double.infinity,
            height: 48,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.surface, foregroundColor: attRed),
              onPressed: _busy ? null : _answerCheck,
              icon: const Icon(Icons.camera_front_rounded),
              label: const Text('وێنە بگرە', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
          ),
        ]),
      ),
    );
  }

  /// 🎯 تەنها «شوێنی نزیکەیی»: ڕێگری ناکات، بەڵام تا چاک نەکرێت لێرە دەمێنێتەوە
  Widget _approximateCard() => Card(
        key: const Key('approximate-card'),
        elevation: 0,
        color: attOrange.withValues(alpha: 0.12),
        margin: const EdgeInsets.only(bottom: 12),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Icon(Icons.gps_not_fixed_rounded, color: AppColors.fg(attOrange)),
              const SizedBox(width: 10),
              Expanded(
                child: Text('شوێنەکەت نزیکەییە، نەک ورد',
                    style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(attOrange))),
              ),
            ]),
            const SizedBox(height: 4),
            const Text('لەسەر نەخشەی بەڕێوەبەر لەوانەیە کیلۆمەترێک دوور لە شوێنی کارەکەت دەربکەویت. ئەمە هەڵبکە:',
                style: TextStyle(fontSize: AppText.sm)),
            const SizedBox(height: 2),
            const Text(PreciseLocation.settingsPath,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.right,
                style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            FilledButton.icon(
              style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attOrange)),
              onPressed: () async {
                await PreciseLocation.fix();
                await _duty.recheckLocation();
              },
              icon: const Icon(Icons.gps_fixed_rounded),
              label: const Text('هەڵکردنی شوێنی ورد'),
            ),
          ]),
        ),
      );

  Future<void> _stop() async {
    final end = _duty.autoEndAt;
    // ١٠ خولەک پێش کۆتایی بە دواوە: کۆتایی ئاسایی
    final early = end != null && ServerClock.now().isBefore(end.subtract(const Duration(minutes: 10)));
    if (!early) {
      final yes = await showDialog<bool>(
        context: context,
        builder: (ctx) => Directionality(
          textDirection: TextDirection.rtl,
          child: AttAlert(
            title: const Text('کۆتایی کار؟'),
            content: const Text('دوای ئەمە شوێنەکەت نانێردرێت.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('بەڵێ، کۆتایی'),
              ),
            ],
          ),
        ),
      );
      if (yes != true || !mounted) return;
      // 🏁 ئەگەر شوێنی کۆتایی کاری بۆ دانراوە، تەنها لەوێوە
      setState(() => _busy = true);
      final here = await ensureAtEndPlace(context);
      if (!mounted) return;
      if (!here) {
        setState(() => _busy = false);
        return;
      }
      await _duty.stop();
      if (mounted) setState(() => _busy = false);
      return;
    }

    // جێهێشتنی کار پێش کات: هۆکار + پاسۆرد
    final leave = await showAppSheet<(String, String)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => EarlyLeaveSheet(
        endsAt: end,
        startedAt: _duty.startedAt,
        askPassword: FeatureService.current.value.leavePassword,
      ),
    );
    if (leave == null || !mounted) return;
    setState(() => _busy = true);
    await _duty.stop(reason: leave.$1, note: leave.$2);
    if (!mounted) return;
    setState(() => _busy = false);
    attSnack(context, 'کار جێهێڵرا (${endReasons[leave.$1]}). بەڕێوەبەر ئاگادار دەکرێتەوە.');
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([_duty, MyStarts.current]),
      builder: (context, _) {
        final on = _duty.active;
        final f = FeatureService.current.value;
        final closed = _closedShift;
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            if (ServerClock.phoneClockWrong)
              Card(
                color: attOrange.withValues(alpha: 0.15),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: EdgeInsets.all(12),
                  child: Row(children: [
                    Icon(Icons.schedule_rounded, color: attOrange),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'کاتی مۆبایلەکەت ڕاست نییە. ئەپەکە کاتی سێرڤەر بەکاردێنێت و جیاوازییەکە بۆ بەڕێوەبەر دیارە.\n'
                        'Settings ← Date & time ← Automatic هەڵبکە.',
                        style: TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ]),
                ),
              ),
            if (on && _duty.blocked != 0)
              Card(
                key: const Key('duty-blocked'),
                elevation: 0,
                color: attRed.withValues(alpha: 0.1),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(children: [
                    Icon(Icons.phonelink_lock_rounded, color: AppColors.fg(attRed)),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(blockedText(_duty.blocked),
                          style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.fg(attRed))),
                    ),
                  ]),
                ),
              ),
            if (on && _duty.gpsOffSince != null)
              Card(
                elevation: 0,
                color: attRed.withValues(alpha: 0.1),
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    Row(children: [
                      Icon(Icons.location_off_rounded, color: AppColors.fg(attRed)),
                      SizedBox(width: 10),
                      Expanded(
                        child: Text('لۆکەیشن کوژاوەیە — تۆ لە کاتی کاردایت',
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.fg(attRed))),
                      ),
                    ]),
                    const SizedBox(height: 4),
                    Text('لە ${attClock(_duty.gpsOffSince!)} ـەوە کوژاوەیە و بۆ بەڕێوەبەر دەردەکەوێت. هەڵیبکەرەوە.',
                        style: const TextStyle(fontSize: AppText.sm)),
                    const SizedBox(height: 8),
                    FilledButton.icon(
                      style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
                      onPressed: () => Geolocator.openLocationSettings(),
                      icon: const Icon(Icons.my_location_rounded),
                      label: const Text('هەڵکردنی لۆکەیشن'),
                    ),
                  ]),
                ),
              ),
            if (on && _duty.gpsOffSince == null && _duty.approximate) _approximateCard(),
            if (on) _checkBanner(),
            const SizedBox(height: 12),
            Center(
              child: _BigButton(
                on: on,
                busy: _busy,
                closed: closed != null,
                onTap: _busy ? null : (on ? _stop : _start),
              ),
            ),
            const SizedBox(height: 20),
            if (closed != null) _closedCard(closed) else if (!on) ?_limitNote(),
            if (!on) ..._todayNotes(closed),
            if (on && widget.me.workerJob == 'driver' && f.startByDriver && StartFor.mobile) const TeamStartsCard(),
            _hoursCard(on),
            MyPlacesCard(shifts: [
              for (final s in widget.me.workerShifts)
                if (!on || s.key == _duty.shift) s,
            ]),
            const SizedBox(height: 10),
            // ئاگاداریی شوێن ناخرێتە بەردەم کرێکار؛ تەنها ئەگەر وێنەکەی هێشتا نەنێردرابێت
            if (_duty.pendingPhotos > 0)
              _info(Icons.cloud_off_rounded, attOrange,
                  'وێنەکەت لە مۆبایلەکەت هەڵگیراوە؛ کە ئینتەرنێت هات دەنێردرێت'),
            const SizedBox(height: 16),
            if (on) ...[_stayWarning(), const SizedBox(height: 10)],
            Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: AppColors.brand.withValues(alpha: .06),
                borderRadius: BorderRadius.circular(AppRadius.md),
              ),
              child: Column(children: [
                if (on) ...[
                  _info(Icons.lock_outline_rounded, AppColors.brand, 'دەتوانیت مۆبایلەکە قفڵ بکەیت، ئەمە کێشە نییە.'),
                ] else if (closed != null)
                  _info(Icons.alarm_rounded, AppColors.brand,
                      'جاری داهاتوو لە کاتی خۆیدا دەست پێ بکە: تا ${f.lateMinutes} خولەک دوای سەرەتای کار.')
                else ...[
                  _info(Icons.place_outlined, AppColors.brand, 'کە گەیشتیتە شوێنی ئامادەبوون، دوگمە پرتەقاڵییەکە دابگرە.'),
                  if (f.checkinSelfie) _info(Icons.photo_camera_outlined, AppColors.brand, 'پاشان وێنەیەکی ڕووخسارت بگرە.'),
                ],
              ]),
            ),
          ],
        );
      },
    );
  }

  /// ⚠️ لە کاتی دەوامدا: داخستنی ئەپ، کوژاندنەوەی GPS یان دەرچوون = نەهاتوو بۆ ئەو ڕۆژە
  Widget _stayWarning() => Container(
    key: const Key('duty-stay-warning'),
    padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
    decoration: BoxDecoration(
      color: attRed.withValues(alpha: 0.07),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: attRed.withValues(alpha: 0.35)),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(Icons.warning_amber_rounded, color: AppColors.fg(attRed)),
        const SizedBox(width: 8),
        Expanded(
          child: Text('تا کۆتایی دەوام ئاگادار بە',
              style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: AppColors.fg(attRed))),
        ),
      ]),
      const SizedBox(height: 6),
      _info(Icons.close_rounded, attRed, 'ئەپەکە دامەخە.'),
      _info(Icons.location_off_rounded, attRed, 'GPS مەکوژێنەوە.'),
      _info(Icons.logout_rounded, attRed, 'لە ئەپەکە دەرمەچۆ.'),
      const SizedBox(height: 4),
      Text('ئەگەر یەکێک لەمانە بکەیت، بۆ ئەو ڕۆژە بە نەهاتوو هەژمار دەکرێیت.',
          style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800, height: 1.5, color: AppColors.fg(attRed))),
    ]),
  );

  /// دۆخی ئەمڕۆی شەفتێک لە سێرڤەر
  TodayStatus? _statusOf(String shift) => _today.where((t) => t.shift == shift).firstOrNull;

  /// 🔒 کاتی دەستپێکردن بەسەرچوو: کەی بوو، چی ڕوو دەدات و چی بکات
  Widget _closedCard(WorkerShift s) {
    final w = _window(s)!;
    // لیستی چاودێر لەوانەیە وەک ئامادە تۆماری کردبێت؛ ئەوکات ناڵێین ئامادەنەبوو
    final present = _statusOf(s.key)?.status == 'present';
    return Container(
      key: const Key('duty-closed'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: attRed.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: attRed.withValues(alpha: 0.4)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(present ? 'کاتی دەستپێکردن تەواو بوو' : 'ئەمڕۆ بە ئامادەنەبوو دەژمێردرێیت',
            style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.fg(attRed))),
        const SizedBox(height: 4),
        Text(
          '${s.name}: کار ${attClock(w.at)} دەستی پێکرد، و تا ${attClock(w.until)} دەتوانرا دەست پێ بکرێت.'
          '${present ? '\nچاودێرەکەت ئەمڕۆ وەک ئامادە تۆماری کردوویت.' : ''}',
          style: const TextStyle(fontSize: AppText.md, height: 1.6, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: 10),
        FilledButton.icon(
          style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed), minimumSize: const Size.fromHeight(50)),
          onPressed: () => showSupervisorContacts(context),
          icon: const Icon(Icons.support_agent_rounded),
          label: const Text('پەیوەندی بە چاودێرەکەم', style: TextStyle(fontSize: AppText.lg)),
        ),
        TextButton.icon(
          key: const Key('duty-recheck'),
          onPressed: _busy ? null : _recheck,
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('دووبارە بپشکنە'),
        ),
      ]),
    );
  }

  /// ⏳ تا کەی دەتوانێت دەست پێ بکات (پێش داخستنی دوگمەکە)
  Widget? _limitNote() {
    final now = ServerClock.now();
    final open = [for (final s in _shiftsNow()) ?_window(s)]..sort((a, b) => a.until.compareTo(b.until));
    if (open.isEmpty) return null;
    final w = open.first, begun = !now.isBefore(w.at), color = begun ? attOrange : AppColors.brand;
    // خولەکێکی ناتەواو بە تەواو دەژمێردرێت: «0 خولەک ماوە» نانووسرێت
    final left = Duration(minutes: (w.until.difference(now).inSeconds / 60).ceil());
    return Container(
      key: const Key('duty-limit'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(children: [
        Icon(begun ? Icons.timer_rounded : Icons.schedule_rounded, color: AppColors.fg(color)),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            begun
                ? '${attDuration(left)} ماوە: تا ${attClock(w.until)} دەست پێ بکە. دوای ئەوە بە ئامادەنەبوو دەژمێردرێیت.'
                : 'تا ${attClock(w.until)} دەتوانیت دەست پێ بکەیت. دوای ئەوە بە ئامادەنەبوو دەژمێردرێیت.',
            style: TextStyle(fontWeight: FontWeight.w800, height: 1.5, color: AppColors.fg(color)),
          ),
        ),
      ]),
    );
  }

  /// ئەوەی ئەمڕۆ لە سێرڤەر تۆمار کراوە و کرێکارەکە دەبێت بیزانێت
  List<Widget> _todayNotes(WorkerShift? closed) => [
        for (final t in _today)
          if (t.startedBy.isNotEmpty && t.startedAt != null)
            _todayNote(Icons.how_to_reg_rounded, attGreen,
                '${t.shiftName}: ${t.startedBy} کاتژمێر ${attClock(t.startedAt!)} دەستپێکردنی کاری بۆ تۆ تۆمار کرد.')
          else if (t.status == 'leave')
            _todayNote(Icons.event_available_rounded, attBlue, '${t.shiftName}: ئەمڕۆ مۆڵەتت هەیە.')
          else if (t.status == 'absent' && t.shift != closed?.key)
            _todayNote(Icons.event_busy_rounded, attRed,
                '${t.shiftName}: ئەمڕۆ بە ئامادەنەبوو تۆمار کراویت. ئەگەر هەڵەیە، پەیوەندی بە چاودێرەکەتەوە بکە.'),
      ];

  Widget _todayNote(IconData icon, Color color, String text) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(children: [
          Icon(icon, color: AppColors.fg(color)),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text, style: TextStyle(fontWeight: FontWeight.w700, height: 1.5, color: AppColors.fg(color)))),
        ]),
      );

  static int? _mins(String hhmm) {
    final p = hhmm.split(':');
    if (p.length != 2) return null;
    final h = int.tryParse(p[0]), m = int.tryParse(p[1]);
    return h == null || m == null ? null : h * 60 + m;
  }

  /// کارتی کاتی کار: دەستپێک و کۆتایی هەر شەفتێک، شەفتی ئێستا دیارە،
  /// و چەند ماوە بۆ دەستپێک یان کۆتایی.
  Widget _hoursCard(bool on) {
    final shifts = widget.me.workerShifts;
    if (shifts.isEmpty) return const SizedBox.shrink();
    final current = on ? {?_duty.shift} : {for (final s in _shiftsNow()) s.key};
    final now = ServerClock.now();
    final nowMin = now.hour * 60 + now.minute;

    String? note(WorkerShift s) {
      final a = _mins(s.start), b = _mins(s.end);
      if (on && s.key == _duty.shift && _duty.autoEndAt != null) {
        final left = _duty.autoEndAt!.difference(now);
        return left.isNegative ? 'کاتی کار تەواو بوو' : 'ماوە بۆ تەواوبوون: ${attDuration(left)}';
      }
      if (!s.self) return 'چاودێرەکەت تۆماری دەکات';
      if (on || a == null || b == null) return null;
      if (_duty.doneToday(s.key)) return 'ئەمڕۆ تەواو بوو';
      if (_late(s)) return 'کاتی دەستپێکردن تەواو بوو';
      if (nowMin < a) return 'دەست پێدەکات دوای ${attDuration(Duration(minutes: a - nowMin))}';
      if (a <= b && nowMin > b) return 'ئەمڕۆ تەواو بوو';
      if (current.contains(s.key)) return 'ئێستا کاتی کارە';
      return null;
    }

    /// چەندی شەفتەکە تێپەڕیوە (0..1)، یان null ئەگەر ئێستا لە ناو شەفتەکەدا نییە
    double? progress(WorkerShift s) {
      final a = _mins(s.start), b = _mins(s.end);
      if (a == null || b == null) return null;
      final len = b > a ? b - a : b + 1440 - a;
      var pos = nowMin - a;
      if (pos < 0) pos += 1440;
      if (len <= 0 || pos > len) return null;
      return pos / len;
    }

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.schedule_rounded, color: AppColors.brand, size: 20),
            SizedBox(width: 8),
            Expanded(child: Text('کاتی کارکردنت', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
          ]),
          for (var i = 0; i < shifts.length; i++) ...[
            if (i > 0) Divider(height: 22, color: AppColors.line) else const SizedBox(height: 12),
            Row(children: [
              if (current.contains(shifts[i].key) && (on || !_late(shifts[i])))
                Container(
                  width: 8,
                  height: 8,
                  margin: const EdgeInsetsDirectional.only(end: 6),
                  decoration: BoxDecoration(color: AppColors.present, shape: BoxShape.circle),
                ),
              Expanded(flex: 2, child: Text(shifts[i].name, style: const TextStyle(fontWeight: FontWeight.w800))),
              const SizedBox(width: 8),
              if (note(shifts[i]) case final n?)
                Flexible(
                  flex: 3,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                        color: (!on && _late(shifts[i]) ? attRed : AppColors.brand).withValues(alpha: .08),
                        borderRadius: BorderRadius.circular(99)),
                    child: Text(n,
                        maxLines: 2,
                        textAlign: TextAlign.center,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: !on && _late(shifts[i]) ? AppColors.fg(attRed) : AppColors.brand,
                            fontSize: AppText.sm)),
                  ),
                ),
            ]),
            const SizedBox(height: 8),
            if (shifts[i].start.isEmpty && shifts[i].end.isEmpty)
              Text('کات دیاری نەکراوە', style: TextStyle(color: AppColors.muted))
            else
              Row(children: [
                Flexible(child: _timeBox('دەستپێکردن', shifts[i].start)),
                const SizedBox(width: 12),
                Expanded(child: _ShiftTrack(progress: progress(shifts[i]), active: current.contains(shifts[i].key))),
                const SizedBox(width: 12),
                Flexible(child: _timeBox('تەواوبوون', shifts[i].end)),
              ]),
          ],
        ]),
      ),
    );
  }

  Widget _timeBox(String label, String hhmm) => FittedBox(
      fit: BoxFit.scaleDown,
      child: Column(children: [
        Text(label, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
        Text(attPretty(hhmm), style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: AppColors.ink)),
      ]));

  Widget _info(IconData icon, Color color, String text) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, color: AppColors.fg(color)),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}

/// «ئایا دڵنیایت کە کار بەجێدێڵیت؟» + هۆکار + پاسۆرد (پەنجەرەی خوارەوە)
class EarlyLeaveSheet extends StatefulWidget {
  const EarlyLeaveSheet({super.key, required this.endsAt, this.startedAt, required this.askPassword});

  final DateTime endsAt;
  final DateTime? startedAt;
  final bool askPassword;

  @override
  State<EarlyLeaveSheet> createState() => EarlyLeaveSheetState();
}

class EarlyLeaveSheetState extends State<EarlyLeaveSheet> {
  static Color get _ink => AppColors.fg(Color(0xFF14231E));
  static const _reasonIcons = {
    'sick': Icons.local_hospital_rounded,
    'personal': Icons.home_work_rounded,
    'other': Icons.more_horiz_rounded,
  };
  String? _reason;
  final _note = TextEditingController();
  final _password = TextEditingController();
  bool _checking = false;
  bool _showPass = false;
  String? _error;
  Timer? _tick;

  @override
  void initState() {
    super.initState();
    // کاتی ماوە زیندوو دەمێنێت
    _tick = Timer.periodic(const Duration(seconds: 20), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tick?.cancel();
    _note.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _confirm() async {
    if (_reason == null) {
      setState(() => _error = 'هۆکارەکە هەڵبژێرە');
      return;
    }
    if (widget.askPassword) {
      if (_password.text.isEmpty) {
        setState(() => _error = 'پاسۆردەکەت بنووسە');
        return;
      }
      setState(() {
        _checking = true;
        _error = null;
      });
      try {
        final ok = await AuthService.verifyPassword(_password.text);
        if (!mounted) return;
        if (!ok) {
          setState(() {
            _checking = false;
            _error = 'پاسۆرد هەڵەیە';
          });
          return;
        }
      } catch (e) {
        // بێ ئینتەرنێت پاسۆرد ناپشکنرێت؛ جێهێشتنی کار هەر تۆمار دەکرێت
        debugPrint('⚠️ verify password offline: $e');
      }
    }
    if (mounted) Navigator.pop(context, (_reason!, _note.text));
  }

  @override
  Widget build(BuildContext context) {
    final now = ServerClock.now();
    final left = widget.endsAt.difference(now);
    final safeLeft = left.isNegative ? Duration.zero : left;
    final start = widget.startedAt;
    final total = start == null ? null : widget.endsAt.difference(start);
    final done = (total == null || total.inSeconds <= 0)
        ? null
        : (now.difference(start!).inSeconds / total.inSeconds).clamp(0.0, 1.0);
    final hh = safeLeft.inHours;
    final mm = safeLeft.inMinutes % 60;
    final bottom = MediaQuery.viewInsetsOf(context).bottom;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Container(
          key: const Key('early-leave-sheet'),
          decoration: BoxDecoration(
            color: AppColors.wash,
            borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              AttSheetHeader(
                title: 'کار بەجێدێڵیت؟',
                subtitle: 'کاتی کارەکەت هێشتا تەواو نەبووە',
                accent: attOrange,
                icon: Icons.logout_rounded,
              ),
              Flexible(
                child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── کاتی ماوە ──
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      gradient: const LinearGradient(
                        begin: AlignmentDirectional.topStart,
                        end: AlignmentDirectional.bottomEnd,
                        colors: [Color(0xFF06221A), AppColors.brandDeep, Color(0xFF1A6046)],
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        const Text('ماوە بۆ کۆتایی کار', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
                        const SizedBox(height: 2),
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: AlignmentDirectional.centerStart,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.baseline,
                            textBaseline: TextBaseline.alphabetic,
                            children: [
                              if (hh > 0) ...[
                                Text(
                                  '$hh',
                                  key: const Key('early-left-h'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w900,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                const Text('کاتژمێر', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
                                const SizedBox(width: 10),
                              ],
                              Text(
                                '$mm',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 34,
                                  fontWeight: FontWeight.w900,
                                  height: 1.1,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Text('خولەک', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
                            ],
                          ),
                        ),
                        if (done != null) ...[
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(6),
                            child: LinearProgressIndicator(
                              value: done,
                              minHeight: 9,
                              backgroundColor: const Color(0x26FFFFFF),
                              valueColor: const AlwaysStoppedAnimation(Color(0xFFE8C766)),
                            ),
                          ),
                          const SizedBox(height: 6),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              children: [
                                Text(
                                  'دەستپێک ${attClock(start!)}',
                                  style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm),
                                ),
                                const SizedBox(width: 14),
                                Text(
                                  '${(done * 100).round()}٪ تەواو بووە',
                                  style: const TextStyle(
                                    color: Color(0xFFE8C766),
                                    fontSize: AppText.sm,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(width: 14),
                                Text(
                                  'کۆتایی ${attClock(widget.endsAt)}',
                                  style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm),
                                ),
                              ],
                            ),
                          ),
                        ] else
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text(
                              'کۆتایی کار: ${attClock(widget.endsAt)}',
                              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(color: AppColors.soft(Color(0xFFFEF6EA)), borderRadius: BorderRadius.circular(AppRadius.lg)),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(Icons.info_outline_rounded, size: 18, color: AppColors.fg(Color(0xFF8A4B06))),
                        SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'جێهێشتنەکە و هۆکارەکەی بۆ بەڕێوەبەر تۆمار دەکرێت، و دوای ئەمە شوێنەکەت نانێردرێت.',
                            style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.fg(Color(0xFF8A4B06))),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  // ── هۆکار ──
                  Text(
                    'بۆچی دەڕۆیت؟',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      for (final (i, e) in endReasons.entries.indexed) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(child: _reasonCard(e.key, e.value)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _note,
                    maxLength: 300,
                    minLines: 1,
                    maxLines: 3,
                    decoration: _input('تێبینی (ئارەزوومەندانە)', Icons.edit_note_rounded),
                  ),
                  if (widget.askPassword) ...[
                    const SizedBox(height: 4),
                    TextField(
                      key: const Key('early-pass'),
                      controller: _password,
                      obscureText: !_showPass,
                      textDirection: TextDirection.ltr,
                      onSubmitted: (_) => _confirm(),
                      decoration: _input('پاسۆردەکەت بۆ دڵنیابوونەوە', Icons.lock_rounded).copyWith(
                        suffixIcon: IconButton(
                          tooltip: _showPass ? 'شاردنەوە' : 'پیشاندان',
                          onPressed: () => setState(() => _showPass = !_showPass),
                          icon: Icon(_showPass ? Icons.visibility_off_rounded : Icons.visibility_rounded),
                        ),
                      ),
                    ),
                  ],
                  if (_error != null)
                    Container(
                      margin: const EdgeInsets.only(top: 10),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppColors.soft(Color(0xFFFDECEA)),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.error_outline_rounded, color: AppColors.fg(attRed), size: 19),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _error!,
                              style: TextStyle(color: AppColors.fg(attRed), fontWeight: FontWeight.w800),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 18),
                  // ── دوگمەکان ──
                  MinBox(
                    height: 54,
                    child: FilledButton.icon(
                      key: const Key('early-stay'),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.fill(AppColors.brand),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _checking ? null : () => Navigator.pop(context),
                      icon: const Icon(Icons.work_history_rounded),
                      label: const FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'نەخێر، بەردەوام دەبم',
                          style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  MinBox(
                    height: 50,
                    child: OutlinedButton.icon(
                      key: const Key('early-leave'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: attRed,
                        side: BorderSide(color: attRed.withValues(alpha: _reason == null ? .35 : .9), width: 1.5),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                      ),
                      onPressed: _checking ? null : _confirm,
                      icon: _checking
                          ? SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: attRed),
                            )
                          : const Icon(Icons.logout_rounded),
                      label: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _reason == null ? 'بەڵێ، دەڕۆم' : 'بەڵێ، دەڕۆم • ${endReasons[_reason]}',
                          style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
                ),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _reasonCard(String key, String label) {
    final on = _reason == key;
    return Material(
      color: on ? attOrange.withValues(alpha: .1) : AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: on ? attOrange : AppColors.line, width: on ? 2 : 1),
      ),
      child: InkWell(
        key: Key('early-reason-$key'),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: () => setState(() {
          _reason = key;
          if (_error == 'هۆکارەکە هەڵبژێرە') _error = null;
        }),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          child: Column(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    _reasonIcons[key] ?? Icons.help_outline_rounded,
                    size: 28,
                    color: on ? attOrange : AppColors.muted,
                  ),
                  if (on)
                    PositionedDirectional(
                      top: -6,
                      end: -10,
                      child: Icon(Icons.check_circle_rounded, size: 16, color: attOrange),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: on ? _ink : AppColors.muted),
              ),
            ],
          ),
        ),
      ),
    );
  }

  InputDecoration _input(String label, IconData icon) => InputDecoration(
    labelText: label,
    prefixIcon: Icon(icon),
    filled: true,
    fillColor: AppColors.surface,
    counterText: '',
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      borderSide: BorderSide(color: AppColors.line),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      borderSide: BorderSide(color: AppColors.line),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      borderSide: BorderSide(color: AppColors.brand, width: 1.6),
    ),
  );
}

class _BigButton extends StatelessWidget {
  const _BigButton({required this.on, required this.busy, required this.onTap, this.closed = false});

  final bool on;
  final bool busy;

  /// 🔒 کاتی دەستپێکردن بەسەرچووە: خۆڵەمێشی و قفڵکراو
  final bool closed;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = closed ? const Color(0xFF7C8783) : (on ? AppColors.present : AppColors.hiVis);
    // 🏅 لە کاردایە: لۆگۆ لە ناو بازنەکە، ✓ لە گۆشەکەی، نووسین لە ژێریدا
    final badge = on && !busy && !closed;
    final circle = AnimatedContainer(
      duration: const Duration(milliseconds: 350),
      width: 230,
      height: 230,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: badge ? const Color(0xFF0E3B23) : color,
        boxShadow: [
          if (!closed) BoxShadow(color: color.withValues(alpha: 0.45), blurRadius: 36, spreadRadius: 6),
        ],
        border: Border.all(color: badge ? color : Colors.white, width: 6),
      ),
      child: Center(
        child: busy
            ? const CircularProgressIndicator(color: Colors.white)
            : badge
                ? ClipOval(
                    child: Image.asset('assets/images/splash_emblem.webp',
                        key: const Key('duty-badge'), width: 218, height: 218, fit: BoxFit.cover, filterQuality: FilterQuality.medium),
                  )
                : Padding(
                    padding: const EdgeInsets.all(14),
                    child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(closed ? Icons.lock_clock_rounded : Icons.power_settings_new_rounded,
                              color: Colors.white, size: 72),
                          const SizedBox(height: 6),
                          Text(closed ? 'کاتەکە تەواو بوو' : 'دەستپێکردنی کار',
                              style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
                        ]))),
      ),
    );
    return Semantics(
      button: true,
      enabled: !closed,
      label: closed ? 'کاتی دەستپێکردن تەواو بوو' : (on ? 'لە کاردام — کۆتایی کار' : 'دەستپێکردنی کار'),
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Stack(clipBehavior: Clip.none, children: [
            circle,
            if (badge)
              // سەرەوە، لەسەر لێوارەکە: نووسینی لۆگۆکە (خوارەوە) دانەپۆشێت
              PositionedDirectional(
                top: 4,
                start: 4,
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    border: Border.all(color: Colors.white, width: 4),
                    boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 8, offset: Offset(0, 2))],
                  ),
                  child: const Icon(Icons.check_rounded, color: Colors.white, size: 30),
                ),
              ),
          ]),
          if (on && !closed) ...[
            const SizedBox(height: 14),
            Text('لە کاردام',
                style: TextStyle(color: AppColors.fg(color), fontSize: AppText.h2, fontWeight: FontWeight.w900)),
            Text('بۆ کۆتایی دایبگرە', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
          ],
        ]),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// ئەکاونتەکەم
// ═══════════════════════════════════════════════════════════════════
/// «مووچە و لێبڕینەکانم» بۆ چاودێر (هەمان بەشی ئەکاونتی کرێکار، لە پەڕەیەکی جیادا)
class MyAccountScreen extends StatelessWidget {
  const MyAccountScreen({super.key, required this.me});

  final AppUser me;

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.wash,
          appBar: AppBar(title: const Text('مووچە و لێبڕینەکانم')),
          body: WideBody(maxWidth: 760, child: _AccountTab(me: me)),
        ),
      );
}

class _AccountTab extends StatefulWidget {
  const _AccountTab({required this.me, this.duties = const [], this.onQr});

  final AppUser me;

  /// QR ـی ناسنامە؛ هی شۆفێر ڕێگای QR ـی ئۆتۆمبێلیشی تێدایە
  final VoidCallback? onQr;

  /// ئەرکەکانی جگە لە پیشەکەی (بەرپرسی مەخزەن، وەرشە)
  final List<String> duties;

  @override
  State<_AccountTab> createState() => _AccountTabState();
}

class _AccountTabState extends State<_AccountTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  static const _weekDays = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];
  static const _months = [
    'کانوونی دووەم', 'شوبات', 'ئازار', 'نیسان', 'ئایار', 'حوزەیران', //
    'تەممووز', 'ئاب', 'ئەیلوول', 'تشرینی یەکەم', 'تشرینی دووەم', 'کانوونی یەکەم',
  ];
  static Color get _ink => AppColors.fg(Color(0xFF14231E));

  DateTime _month = DateTime(ServerClock.now().year, ServerClock.now().month);
  MyMonth? _data;
  List<Equipment> _items = const [];
  bool _error = false;
  // 🔔 پەڕە جیاکان (ڕۆژژمێر، مووچە، مۆڵەت…) کاتێک داتا گۆڕا نوێ دەبنەوە
  final _tick = ValueNotifier<int>(0);

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    // کارتی پەڕەی یەکەم ئەم مانگەی پێشتر هێناوە: چاوەڕێی ناوێت
    _data = MyMonth.latestOf(widget.me.workerId, _month);
    _load(quiet: _data != null);
    _loadItems();
  }

  Future<void> _loadItems() async {
    try {
      final list = await (WorkerHome.itemsLoader ?? Equipment.mine)();
      if (mounted) setState(() => _items = list);
    } catch (e) {
      debugPrint('⚠️ my items: $e'); // سێرڤەری کۆن یان بێ ئینتەرنێت
    }
  }

  @override
  void onRefreshAll() {
    _load(quiet: true);
    _loadItems();
  }

  /// [quiet]: ئەوەی لەسەر شاشەیە دەمێنێتەوە تا زانیاریی نوێ دێت
  Future<void> _load({bool quiet = false}) async {
    final month = _month;
    setState(() {
      _error = false;
      if (!quiet) _data = null;
    });
    try {
      final m = await MyMonth.load(month, workerId: widget.me.workerId);
      // لەم ماوەیەدا مانگێکی تری هەڵبژارد
      if (mounted && month == _month) setState(() => _data = m);
    } catch (e) {
      debugPrint('⚠️ my account: $e');
      if (mounted && month == _month) setState(() => _error = _data == null);
    }
  }

  Future<void> _refresh() async {
    await Future.wait([_load(), _loadItems()]);
  }

  String _shiftName(String key) =>
      widget.me.workerShifts.where((s) => s.key == key).map((s) => s.name).firstOrNull ??
      // شەفتێک کە لە لیستی خۆیدا نییە (ئیشی چەند ڕۆژێک، یان شەفتێکی لابراو)
      switch (key) { 'morning' => 'بەیانیان', 'evening' => 'ئێواران', _ => key };

  Future<void> _requestLeave() async {
    if (await requestMyLeave(context) && mounted) _load();
  }

  Future<void> _cancelLeave(Leave l) async {
    final yes = await attConfirm(context, title: 'هەڵوەشاندنەوەی داوای مۆڵەت؟', action: 'هەڵوەشاندنەوە');
    if (!yes) return;
    try {
      await AttendanceService.cancelLeave(l.id);
      if (mounted) attSnack(context, 'داواکە هەڵوەشێنرایەوە');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵنەوەشێنرایەوە'), ok: false);
    }
  }

  void _openProfile() {
    if (widget.me.workerId != null) openMyProfile(context, widget.me);
  }

  // ── ڕۆژژمێر ──────────────────────────────────────────────────────
  /// مانگی هەڵبژێردراو (بەتاڵ تا بار دەبێت)
  MyMonth get _m => _data ?? MyMonth(_month, workerId: widget.me.workerId);
  bool get _isCurrent => _m.isCurrent;

  static (Color bg, Color fg, String label) _look(MonthDay s) => switch (s) {
        MonthDay.paid => (AppColors.soft(const Color(0xFFDDF1E6)), AppColors.fg(const Color(0xFF0F6A44)), 'بە پارە'),
        MonthDay.friday => (AppColors.wash, AppColors.muted, 'هەینی'),
        MonthDay.leave => (AppColors.soft(const Color(0xFFDDE8FA)), AppColors.fg(const Color(0xFF2B57A8)), 'مۆڵەت'),
        MonthDay.absent => (AppColors.soft(const Color(0xFFFBE0DC)), AppColors.fg(const Color(0xFFB3261E)), 'ئامادەنەبوو'),
        MonthDay.missing => (AppColors.soft(const Color(0xFFFCEBD6)), AppColors.fg(const Color(0xFFB4630A)), 'تۆمار نەکراوە'),
        MonthDay.today => (AppColors.surface, AppColors.brand, 'ئەمڕۆ'),
        MonthDay.future => (Colors.transparent, const Color(0xFFA9B6B1), 'هێشتا نەهاتووە'),
      };

  void _dayInfo(int d, MonthDay s) {
    final date = DateTime(_month.year, _month.month, d);
    final un = _m.unpaidOn(date);
    final reason = switch (s) {
      MonthDay.absent => un.map((u) => u.note.isNotEmpty ? 'هۆکار: ${u.note}' : 'چاودێر وەک ئامادەنەبوو تۆماری کردوویت').join('\n'),
      MonthDay.missing => 'لیستی ئەو ڕۆژە نەنێردراوە یان ناوت تێدا نەبوو',
      MonthDay.paid => 'ئەم ڕۆژە پارەی پێدەدرێت',
      MonthDay.friday => 'هەینی: پارەی پێدەدرێت (ئەگەر شەممەی دوای نەهاتیت، ئەمیش دەبڕدرێت)',
      MonthDay.leave => 'مۆڵەتی پەسەندکراو: نابڕدرێت',
      MonthDay.today => 'ئەمڕۆ دوای تەواوبوون دەژمێردرێت',
      MonthDay.future => 'ئەم ڕۆژە هێشتا نەهاتووە',
    };
    final (_, _, label) = _look(s);
    attSnack(context, '${_weekDays[date.weekday - 1]} ${AttendanceService.dmy(date)} — $label\n$reason', kind: AttToast.info);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final data = _data;
    final isCurrent = _isCurrent;
    final money = FeatureService.current.value.workerSeesMoney;

    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 14, 14, 32),
        children: [
          _hero(),
          const SizedBox(height: 12),
          _monthBar(isCurrent),
          const SizedBox(height: 12),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (data == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else ...[
            MonthCard(data: data, money: money, office: widget.me.isOffice),
            if (!money)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('پیشاندانی مووچە لەلایەن بەڕێوەبەرایەتییەوە ناچالاک کراوە.',
                    textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.sm, color: Theme.of(context).hintColor)),
              ),
            const SizedBox(height: 12),
            _hubGrid(data, money),
            MyFinesTile(
              month: _month,
              items: data.adjustments,
              money: money,
              loader: MyMonth.loader == null ? null : (m) async => (await MyMonth.load(m)).adjustments,
            ),
          ],
          if (_items.isNotEmpty)
            MyItemsTile(items: _items, onRefresh: WorkerHome.itemsLoader ?? Equipment.mine),
          const SizedBox(height: 10),
          Card(
            margin: EdgeInsets.zero,
            child: ListTile(
              key: const Key('my-receipts'),
              leading: Icon(Icons.inventory_2_rounded, color: AppColors.warn),
              title: const Text('وەرگرتنەکانم', style: TextStyle(fontWeight: FontWeight.w900)),
              subtitle: const Text('کەرەستە، گاز و چاککردنەوە کە بە ناوی تۆوە تۆمار کراون'),
              trailing: ValueListenableBuilder<int>(
                valueListenable: ReceiptService.pending,
                builder: (_, n, _) => n == 0
                    ? const Icon(Icons.chevron_right_rounded)
                    : CircleAvatar(radius: 13, backgroundColor: AppColors.fill(attRed),
                        child: Text('$n', style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800))),
              ),
              onTap: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ReceiptsScreen()));
                ReceiptService.refresh();
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── ② کارتە بچووکەکان: هەر یەکە پەڕەیەکی جیا دەکاتەوە ──────────────
  Widget _hubGrid(MyMonth data, bool money) {
    final m = AttendanceService.money;
    final states = data.days;
    final paid = states.values.where(const {MonthDay.paid, MonthDay.friday, MonthDay.leave}.contains).length;
    final unpaid = data.unpaid.length;
    final pendingLeaves = data.leaves.where((l) => l.status == 'pending').length;
    final tiles = <Widget>[
      _hubTile(
        key: const Key('hub-calendar'),
        icon: Icons.calendar_month_rounded,
        color: AppColors.brand,
        title: 'ڕۆژەکانی مانگ',
        value: '$paid',
        unit: 'ڕۆژی بە پارە',
        foot: data.isCurrent ? 'لە ${data.span} ڕۆژی تێپەڕیو' : 'لە ${states.length} ڕۆژ',
        onTap: () => _openPage(
          key: const Key('page-calendar'),
          title: 'ڕۆژەکانی مانگ',
          body: () => [_calendarPage(_m.days)],
        ),
      ),
      _hubTile(
        key: const Key('hub-unpaid'),
        icon: Icons.event_busy_rounded,
        color: unpaid > 0 ? attRed : attGreen,
        title: 'ڕۆژانی بێ پارە',
        value: '$unpaid',
        unit: 'ڕۆژ',
        foot: unpaid == 0
            ? 'هیچ ڕۆژێک نەبڕدراوە'
            : [
                if (data.unpaid.any((u) => u.absent)) '${data.unpaid.where((u) => u.absent).length} ئامادەنەبوو',
                if (data.unpaid.any((u) => !u.absent)) '${data.unpaid.where((u) => !u.absent).length} تۆمار نەکراو',
              ].join(' • '),
        onTap: () => _openPage(
          key: const Key('page-unpaid'),
          title: 'ڕۆژانی بێ پارە',
          body: () => [
            if (_m.unpaid.isEmpty)
              _emptyNote(Icons.verified_rounded, attGreen, 'هیچ ڕۆژێکی بێ پارەت نییە لەم مانگەدا')
            else
              _unpaidCard(_isCurrent),
          ],
        ),
      ),
      if (money)
        _hubTile(
          key: const Key('hub-salary'),
          icon: Icons.receipt_long_rounded,
          color: const Color(0xFF8A6A12),
          title: 'وردەکاری مووچە',
          value: m(data.total),
          unit: 'دینار',
          foot: [_isCurrent ? 'کۆ تا ئەمڕۆ' : 'کۆتایی مانگ', if (data.split) '${data.rows.length} بەش'].join(' • '),
          onTap: () => _openPage(
            key: const Key('page-salary'),
            title: 'وردەکاری مووچە',
            body: () => [if (_m.split) _splitCard(), for (final r in _m.rows) _salaryCard(r)],
          ),
        ),
      _hubTile(
        key: const Key('hub-leaves'),
        icon: Icons.beach_access_rounded,
        color: attBlue,
        title: 'مۆڵەتەکانم',
        value: '${data.leaves.length}',
        unit: 'داواکاری',
        foot: pendingLeaves > 0
            ? '$pendingLeaves چاوەڕوان'
            : FeatureService.current.value.leaveRequests
                ? 'داوای مۆڵەتی نوێ'
                : 'مێژووی مۆڵەتەکان',
        onTap: () => _openPage(key: const Key('page-leaves'), title: 'مۆڵەتەکانم', body: () => [_leavesCard()]),
      ),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 720 ? 4 : 2;
      final w = (c.maxWidth - (cols - 1) * 10) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [for (final t in tiles) SizedBox(width: w, child: t)]);
    });
  }

  Widget _hubTile({
    required Key key,
    required IconData icon,
    required Color color,
    required String title,
    required String value,
    required String unit,
    required String foot,
    required VoidCallback onTap,
  }) =>
      Material(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        child: InkWell(
          key: key,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 132),
            padding: const EdgeInsets.fromLTRB(13, 12, 13, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: AppColors.line),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
                  child: Icon(icon, size: 20, color: AppColors.fg(color)),
                ),
                const Spacer(),
                Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
              ]),
              const SizedBox(height: 14),
              Text(title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: _ink)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, color: AppColors.fg(color), height: 1.15)),
                  const SizedBox(width: 5),
                  Text(unit, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
                ]),
              ),
              Text(foot,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
            ]),
          ),
        ),
      );

  Widget _emptyNote(IconData icon, Color color, String text) => Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(children: [
          Icon(icon, size: 44, color: AppColors.fg(color)),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.md, color: _ink, fontWeight: FontWeight.w700)),
        ]),
      );

  /// پەڕەیەکی جیا: مانگ لە سەرەوە (دەگۆڕدرێت) و ناوەڕۆک لە خوارەوە؛ کاتێک داتا نوێ بوو خۆی نوێ دەبێتەوە
  void _openPage({required Key key, required String title, required List<Widget> Function() body}) {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          key: key,
          backgroundColor: AppColors.wash,
          appBar: AppBar(
            title: Text(title, style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          body: WideBody(maxWidth: 760, child: ValueListenableBuilder<int>(
            valueListenable: _tick,
            builder: (context, _, _) => RefreshIndicator(
              onRefresh: _refresh,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
                children: [
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        _monthBar(_isCurrent),
                        if (_error)
                          Padding(padding: const EdgeInsets.only(top: 12), child: attErrorView('نەتوانرا بار بکرێت', _load))
                        else if (_data == null)
                          const Padding(
                              padding: EdgeInsets.symmetric(vertical: 60), child: Center(child: CircularProgressIndicator()))
                        else
                          ...body(),
                      ]),
                    ),
                  ),
                ],
              ),
            ),
          )),
        ),
      ),
    ));
  }

  // ── پەڕەی ڕۆژژمێر: کورتەی دۆخەکان + ڕۆژژمێر ─────────────────────────
  Widget _calendarPage(Map<int, MonthDay> states) {
    final counts = <MonthDay, int>{};
    for (final v in states.values) {
      counts[v] = (counts[v] ?? 0) + 1;
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final d in [MonthDay.paid, MonthDay.friday, MonthDay.leave, MonthDay.missing, MonthDay.absent])
          if ((counts[d] ?? 0) > 0)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
              decoration: BoxDecoration(color: _look(d).$1, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Text('${counts[d]}', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _look(d).$2)),
                const SizedBox(width: 6),
                Text(_look(d).$3, style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm, color: _look(d).$2)),
              ]),
            ),
      ]),
      _calendar(states),
    ]);
  }

  /// ناوی ئەو کارەی ئەم ڕیزەیە: ئیشی شەفت، تۆمارەکەی ترم، یان تیمەکەم
  String _place(AttReportRow r) {
    final name = r.workTitle ?? _m.places[r.workerId] ?? '';
    return name.isNotEmpty ? name : widget.me.workerTeamName;
  }

  /// 👥 دوو مووچە (جادە و کابیسە، بەیانیان و ئێواران): هەر بەشێک و کۆی هەموویان
  Widget _splitCard() {
    final m = AttendanceService.money;
    final data = _m;
    return KeyedSubtree(
      key: const Key('salary-split'),
      child: _section(
        icon: Icons.call_split_rounded,
        color: attBlue,
        title: 'مووچەکەت لە ${data.rows.length} بەش پێکدێت',
        children: [
          for (final r in data.rows)
            _line(_place(r).isEmpty ? _shiftName(r.shift) : _place(r), '${m(data.isCurrent ? data.earned(r) : r.net)} د.',
                hint: '${_shiftName(r.shift)} • ${data.paidDays(r)} ڕۆژ'),
          _total2(data.isCurrent ? 'کۆ تا ئەمڕۆ' : 'کۆی گشتی', '${m(data.total)} د.'),
          _foot('هەموویان پێکەوە دەدرێن: تەنها یەک جار باجەکەت سکان دەکرێت.'),
        ],
      ),
    );
  }

  /// ڕێسای ژماردن. مووچەی دۆلاری خڕ ناکرێتەوە، بۆیە ئەو ڕستەیەی بۆ نانووسرێت.
  String _payRule(AttReportRow r) => 'مووچەی ڕۆژێک = مووچەی مانگانە ÷ 30.'
      '${!r.inDollars && r.net % 250 == 0 ? ' کۆی کۆتایی بۆ نزیکترین 250 دینار خڕ دەکرێتەوە.' : ''}';

  Widget _salaryCard(AttReportRow r) {
    final m = AttendanceService.money;
    final data = _m;
    return _section(
      icon: Icons.receipt_long_rounded,
      color: AppColors.brand,
      title: data.isStint(r)
          ? '${_shiftName(r.shift)} — ${r.workTitle ?? 'ئەم شەفتەت نەماوە'}'
          : !data.split
          ? 'وردەکاری مووچە'
          : '${_shiftName(r.shift)} — ${_place(r).isEmpty ? 'وردەکاری' : _place(r)}',
      // ئیشی شەفت یان شەفتێکی لابراو: تەنها ڕۆژەکانی خۆی
      children: data.isStint(r)
          ? [
              _line('مووچەی مانگانەی ئەم کارە', '${m(r.monthlyRate)} د.'),
              _line('ڕۆژانی کار', '${data.paidDays(r)}'),
              if (r.overtime > 0) _line('ئیزافی کار', '+${m(r.overtime)} د.', color: attGreen),
              if (r.deductions > 0) _line('لێبڕین', '−${m(r.deductions)} د.', color: attRed),
              _total2('کۆ', '${m(r.net)} د.'),
              _foot(_payRule(r)),
            ]
          : _isCurrent
          ? [
              _line('مووچەی مانگانە', '${m(r.monthlyRate)} د.'),
              _line('مووچەی ڕۆژێک', '${m(data.dayPay(r).round())} د.'),
              if (!widget.me.isOffice) _line('ڕۆژانی ئامادەبوون', '${r.daysPresent}'),
              _line('ڕۆژانی بە پارە تا ئەمڕۆ', '${data.paidDays(r)} لە ${data.span}',
                  hint: 'ئامادەبوون + هەینی و پشووی فەرمی + مۆڵەت'),
              _line('پارەی ئەو ڕۆژانە', '${m(data.basePay(r))} د.'),
              if (r.daysAbsent > 0) _line('ڕۆژانی بێ پارە', '${r.daysAbsent}', color: attRed),
              if (r.movedDays > 0) _line('ڕۆژانی شوێنی تر (بە جیا)', '${r.movedDays}'),
              if (r.overtime > 0)
                _line('ئیزافی کار', '+${m(r.overtime)} د.',
                    color: attGreen,
                    hint: r.restDaysWorked > 0 ? '${r.restDaysWorked} هەینی کارت کردووە: هەر یەکەیان یەک ڕۆژی ئیزافی' : null),
              if (r.deductions > 0) _line('لێبڕین', '−${m(r.deductions)} د.', color: attRed),
              if (data.extra(r) != 0) _line('خەرجیی تر', '${data.extra(r) > 0 ? '+' : '−'}${m(data.extra(r).abs())} د.'),
              _total2('کۆ تا ئەمڕۆ', '${m(data.earned(r))} د.'),
              _foot('${_payRule(r)} ڕۆژەکانی داهاتوو دوای تێپەڕبوونیان زیاد دەبن.'),
            ]
          : [
              _line('مووچەی مانگانە', '${m(r.monthlyRate)} د.'),
              if (!widget.me.isOffice) _line('ڕۆژانی ئامادەبوون', '${r.daysPresent}'),
              _line('ڕۆژانی بێ پارە', '${r.daysAbsent}', color: r.daysAbsent > 0 ? attRed : null),
              if (r.daysLeave > 0) _line('ڕۆژانی مۆڵەت (نابڕدرێت)', '${r.daysLeave}', color: attBlue),
              if (r.movedDays > 0) _line('ڕۆژانی شوێنی تر (بە جیا)', '${r.movedDays}'),
              if (r.absenceDeduction > 0 && !r.onlyRounding)
                _line('لێبڕینی ڕۆژانی بێ پارە', '−${m(r.absenceDeduction)} د.', color: attRed),
              if (r.deductions > 0) _line('لێبڕین', '−${m(r.deductions)} د.', color: attRed),
              if (r.overtime > 0)
                _line('ئیزافی کار', '+${m(r.overtime)} د.',
                    color: attGreen,
                    hint: r.restDaysWorked > 0 ? '${r.restDaysWorked} هەینی کارت کردووە: هەر یەکەیان یەک ڕۆژی ئیزافی' : null),
              if (r.onlyRounding)
                _line('خڕکردنەوە', '${r.absenceDeduction > 0 ? '−' : '+'}${m(r.absenceDeduction.abs())} د.'),
              _total2('کۆتایی', '${m(r.net)} د.'),
              _foot(_payRule(r)),
            ],
    );
  }

  // ── ① خۆم: ناو، تیم، مۆبایل، QR ───────────────────────────────────
  Widget _hero() {
    final me = widget.me;
    final phone = me.workerPhone.isNotEmpty ? me.workerPhone : me.phone;
    final name = me.workerName.isNotEmpty ? me.workerName : me.label;
    final id = me.workerId;
    final place = me.workerPlace;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
            begin: AlignmentDirectional.topStart, end: AlignmentDirectional.bottomEnd, colors: workerDeep),
        boxShadow: const [BoxShadow(color: Color(0x2606221A), blurRadius: 18, offset: Offset(0, 8))],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(children: [
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
            onTap: id == null ? null : _openProfile,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 14),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(2.5),
                  decoration: const BoxDecoration(shape: BoxShape.circle, color: AppColors.gold),
                  child: me.workerPhoto == null
                      ? CircleAvatar(
                          radius: 27,
                          backgroundColor: const Color(0xFF1A6046),
                          child: Icon(me.isOffice ? Icons.business_center_rounded : Icons.engineering_rounded,
                              color: Colors.white, size: 30))
                      : DocImage(path: me.workerPhoto, title: name, radius: 27),
                ),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.xl)),
                    const SizedBox(height: 5),
                    Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                      for (final tag in [if (place.isNotEmpty) place, ...widget.duties])
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppColors.gold.withValues(alpha: .18),
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            border: Border.all(color: AppColors.gold.withValues(alpha: .45)),
                          ),
                          child: Text(tag,
                              style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: Color(0xFFF2D27A))),
                        ),
                      if (phone.isNotEmpty)
                        Text(phone,
                            textDirection: TextDirection.ltr,
                            style: const TextStyle(fontSize: AppText.sm, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600)),
                    ]),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: Color(0x99FFFFFF)),
              ]),
            ),
          ),
          if (id != null) ...[
            Container(height: 1, margin: const EdgeInsets.symmetric(horizontal: 16), color: const Color(0x1FFFFFFF)),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
              child: Row(children: [
                Expanded(
                  child: _heroAction(
                    icon: Icons.qr_code_2_rounded,
                    title: 'QR ی ناسنامە',
                    sub: identityNumber(id),
                    onTap: widget.onQr ?? () => showIdentityQr(context, workerId: id, name: name, sub: place),
                  ),
                ),
                Container(width: 1, height: 34, color: const Color(0x1FFFFFFF)),
                Expanded(
                  child: _heroAction(
                    icon: Icons.badge_rounded,
                    title: 'پرۆفایلەکەم',
                    sub: 'زانیاری و بەڵگەنامەکان',
                    onTap: _openProfile,
                  ),
                ),
              ]),
            ),
          ],
        ]),
      ),
    );
  }

  Widget _heroAction({required IconData icon, required String title, required String sub, required VoidCallback onTap}) =>
      InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(color: const Color(0x1FFFFFFF), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(icon, color: const Color(0xFFF2D27A), size: 21),
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.md)),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.xs)),
              ]),
            ),
          ]),
        ),
      );

  // ── ③ مانگ ──────────────────────────────────────────────────────
  Widget _monthBar(bool isCurrent) => Row(children: [
        _roundBtn(Icons.chevron_left_rounded, 'مانگی پێشوو', () {
          setState(() => _month = DateTime(_month.year, _month.month - 1));
          _load();
        }),
        Expanded(
          child: Column(children: [
            Text('${_months[_month.month - 1]} ${_month.year}',
                style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: _ink)),
            Text(isCurrent ? 'ئەم مانگە' : 'مانگی ${_month.month}/${_month.year}',
                style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ]),
        ),
        _roundBtn(Icons.chevron_right_rounded, 'مانگی دواتر', isCurrent
            ? null
            : () {
                setState(() => _month = DateTime(_month.year, _month.month + 1));
                _load();
              }),
      ]);

  Widget _roundBtn(IconData icon, String tip, VoidCallback? onTap) => Material(
        color: AppColors.surface,
        shape: CircleBorder(side: BorderSide(color: AppColors.line)),
        child: IconButton(
          tooltip: tip,
          onPressed: onTap,
          icon: Icon(icon, color: onTap == null ? AppColors.line : AppColors.brand),
        ),
      );

  // ── ⑤ ڕۆژژمێری مانگ ────────────────────────────────────────────
  Widget _calendar(Map<int, MonthDay> states) {
    if (states.isEmpty) return const SizedBox.shrink();
    // هەفتە لە شەممەوە دەست پێدەکات (ڕاست بۆ چەپ)
    final lead = (DateTime(_month.year, _month.month).weekday + 1) % 7;
    final cells = <Widget>[
      for (final h in ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ه'])
        Center(child: Text(h, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted))),
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (final MapEntry(key: d, value: s) in states.entries) _dayCell(d, s),
    ];
    final used = {...states.values};
    return _section(
      icon: Icons.calendar_month_rounded,
      color: AppColors.brand,
      title: 'ڕۆژەکانی مانگ',
      children: [
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 5,
          crossAxisSpacing: 5,
          children: cells,
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 12, runSpacing: 6, children: [
          for (final s in MonthDay.values)
            if (used.contains(s) && s != MonthDay.today)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 11,
                  height: 11,
                  decoration: BoxDecoration(
                    color: _look(s).$1,
                    borderRadius: BorderRadius.circular(3),
                    border: s == MonthDay.future ? Border.all(color: AppColors.line) : null,
                  ),
                ),
                const SizedBox(width: 5),
                Text(_look(s).$3, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
              ]),
        ]),
        const SizedBox(height: 4),
        Text('دەست لە هەر ڕۆژێک بدە بۆ بینینی هۆکارەکەی.', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
      ],
    );
  }

  Widget _dayCell(int d, MonthDay s) {
    final (bg, fg, _) = _look(s);
    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: switch (s) {
          MonthDay.today => const BorderSide(color: AppColors.gold, width: 2),
          MonthDay.future => BorderSide(color: AppColors.line),
          _ => BorderSide.none,
        },
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.md),
        onTap: () => _dayInfo(d, s),
        child: Stack(alignment: Alignment.center, children: [
          Text('$d',
              style: TextStyle(
                  fontSize: AppText.md,
                  fontWeight: s == MonthDay.future ? FontWeight.w600 : FontWeight.w900,
                  color: fg)),
          if (s == MonthDay.absent || s == MonthDay.missing)
            PositionedDirectional(
              top: 4,
              end: 4,
              child: Container(width: 6, height: 6, decoration: BoxDecoration(color: fg, shape: BoxShape.circle)),
            ),
        ]),
      ),
    );
  }

  /// ڕۆژە یەک لە دوای یەکەکان (هەمان شەفت) ← (یەکەم، کۆتایی، شەفت)، نوێترین سەرەتا
  static List<(DateTime, DateTime, String)> _runs(List<UnpaidDay> days) {
    final l = [...days]..sort((a, b) => a.shift == b.shift ? a.day.compareTo(b.day) : a.shift.compareTo(b.shift));
    final out = <(DateTime, DateTime, String)>[];
    for (final u in l) {
      final d = DateTime(u.day.year, u.day.month, u.day.day);
      if (out.isNotEmpty && out.last.$3 == u.shift && d.difference(out.last.$2).inDays == 1) {
        out.last = (out.last.$1, d, u.shift);
      } else {
        out.add((d, d, u.shift));
      }
    }
    return out..sort((a, b) => b.$1.compareTo(a.$1));
  }

  // ── ⑥ ڕۆژانی بێ پارە: هۆکاری هەر ڕۆژێک ─────────────────────────
  Widget _unpaidCard(bool isCurrent) {
    final absent = _m.unpaid.where((u) => u.absent).toList();
    final missing = _m.unpaid.where((u) => !u.absent).toList();
    String day(UnpaidDay u) => '${_weekDays[u.day.weekday - 1]} ${AttendanceService.dmy(u.day)}'
        '${widget.me.workerShifts.length > 1 ? ' • ${_shiftName(u.shift)}' : ''}';
    return _section(
      icon: Icons.event_busy_rounded,
      color: attRed,
      title: 'ڕۆژانی بێ پارە (${_m.unpaid.length})',
      children: [
        Text(
          isCurrent
              ? 'تەنها ڕۆژە تێپەڕیوەکان. پشووی فەرمی و مۆڵەتی پەسەندکراو تێیدا نین؛ '
                  'هەینی تەنها ئەگەر شەممەی دوای نەهاتبیت یان هێشتا دەستت پێ نەکردبوو.'
              : 'پشووی فەرمی و مۆڵەتی پەسەندکراو تێیدا نین؛ '
                  'هەینی تەنها ئەگەر شەممەی دوای نەهاتبیت یان هێشتا دەستت پێ نەکردبوو.',
          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
        ),
        const SizedBox(height: 8),
        for (final u in absent)
          Container(
            margin: const EdgeInsets.only(bottom: 7),
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.soft(Color(0xFFFDF1EF)),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: BorderDirectional(start: BorderSide(color: attRed, width: 3.5)),
            ),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.person_off_rounded, size: 20, color: AppColors.fg(attRed)),
              const SizedBox(width: 9),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(day(u), style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: _ink)),
                  Text(u.note.isNotEmpty ? 'هۆکار: ${u.note}' : 'چاودێر وەک ئامادەنەبوو تۆماری کردوویت',
                      style: TextStyle(fontSize: AppText.sm, color: AppColors.fg(attRed), height: 1.45)),
                ]),
              ),
            ]),
          ),
        if (missing.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(11),
            decoration: BoxDecoration(
              color: AppColors.soft(Color(0xFFFEF6EA)),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: BorderDirectional(start: BorderSide(color: attOrange, width: 3.5)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Icon(Icons.help_outline_rounded, size: 20, color: attOrange),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${missing.length} ڕۆژ: ئامادەبوون تۆمار نەکراوە',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: _ink)),
                ),
              ]),
              const SizedBox(height: 3),
              Text('لیستی ئەو ڕۆژانە نەنێردراوە، ناوت تێدا نەبوو، یان هێشتا دەستت پێ نەکردبوو',
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              const SizedBox(height: 8),
              Container(
                key: const Key('missing-runs'),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  border: Border.all(color: attOrange.withValues(alpha: .25)),
                ),
                child: Column(children: [
                  for (final (i, r) in _runs(missing).indexed) ...[
                    if (i > 0) Divider(height: 1, color: attOrange.withValues(alpha: .18)),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r.$1.day == r.$2.day ? '${r.$1.day} ${_months[r.$1.month - 1]}'
                                    : '${r.$1.day} – ${r.$2.day} ${_months[r.$1.month - 1]}',
                                style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: _ink)),
                            Text(
                                '${r.$1.day == r.$2.day ? _weekDays[r.$1.weekday - 1] : '${_weekDays[r.$1.weekday - 1]} تا ${_weekDays[r.$2.weekday - 1]}'}'
                                '${widget.me.workerShifts.length > 1 ? ' • ${_shiftName(r.$3)}' : ''}',
                                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                          ]),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(
                            color: attOrange.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Text('${r.$2.difference(r.$1).inDays + 1} ڕۆژ',
                              style: TextStyle(
                                  fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.fg(Color(0xFF8A4B06)))),
                        ),
                      ]),
                    ),
                  ],
                ]),
              ),
              const SizedBox(height: 9),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.lightbulb_outline_rounded, size: 16, color: AppColors.fg(Color(0xFF8A4B06))),
                SizedBox(width: 5),
                Expanded(
                  child: Text('ئەگەر لەو ڕۆژانەدا هاتبوویت، بە چاودێرەکەت بڵێ لیستی ئەو ڕۆژە بنێرێت.',
                      style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.fg(Color(0xFF8A4B06)))),
                ),
              ]),
            ]),
          ),
      ],
    );
  }


  // ── ⑧ مۆڵەت ─────────────────────────────────────────────────────
  Widget _leavesCard() => _section(
        icon: Icons.beach_access_rounded,
        color: attBlue,
        title: 'مۆڵەتەکانم',
        children: [
          if (_m.leaves.isEmpty)
            Text('هیچ مۆڵەتێک نییە', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          for (final (i, l) in _m.leaves.indexed) ...[
            if (i > 0) const Divider(height: 14),
            InkWell(
              onLongPress: l.status == 'pending' ? () => _cancelLeave(l) : null,
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${l.kindName} — ${l.days} ڕۆژ', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(
                        '${AttendanceService.dmy(l.from)}${l.days > 1 ? ' تا ${AttendanceService.dmy(l.to)}' : ''}'
                        '${l.reviewNote.isEmpty ? '' : '\n${l.reviewNote}'}',
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ]),
                ),
                leaveStatusChip(l.status),
              ]),
            ),
          ],
          if (FeatureService.current.value.leaveRequests) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                backgroundColor: AppColors.fill(AppColors.brand),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
              ),
              onPressed: _requestLeave,
              icon: const Icon(Icons.add_rounded),
              label: const Text('داوای مۆڵەت'),
            ),
          ],
        ],
      );

  /// بەشێک: ئایکۆن + ناونیشان + ناوەڕۆک لە کارتێکی سپیدا
  Widget _section({
    required IconData icon,
    required Color color,
    required String title,
    Widget? trailing,
    required List<Widget> children,
  }) =>
      Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.fromLTRB(14, 13, 14, 14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          border: Border.all(color: AppColors.line),
          boxShadow: const [BoxShadow(color: Color(0x0A06221A), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(icon, size: 19, color: AppColors.fg(color)),
            ),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: _ink))),
            ?trailing,
          ]),
          const SizedBox(height: 11),
          ...children,
        ]),
      );

  Widget _line(String a, String b, {Color? color, String? hint}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(a, style: TextStyle(fontSize: AppText.md, color: _ink)),
              if (hint != null) Text(hint, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
            ]),
          ),
          Text(b, style: TextStyle(color: color ?? _ink, fontWeight: FontWeight.w800, fontSize: AppText.md)),
        ]),
      );

  Widget _total2(String a, String b) => Container(
        margin: const EdgeInsets.only(top: 8),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: AppColors.brand))),
          Text(b, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: AppColors.brand)),
        ]),
      );

  Widget _foot(String t) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text(t, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, height: 1.45)),
      );
}

/// 🛣️ شەفت وەک شەقامێک: لە دەستپێکەوە بۆ کۆتایی، و ئێستا لە کوێیت
class _ShiftTrack extends StatelessWidget {
  const _ShiftTrack({required this.progress, required this.active});
  final double? progress;
  final bool active;

  @override
  Widget build(BuildContext context) => Semantics(
        label: progress == null ? 'ئێستا کاتی ئەم شەفتە نییە' : '${(progress! * 100).round()}٪ ی شەفتەکە تێپەڕیوە',
        child: SizedBox(
          height: 22,
          child: CustomPaint(painter: _TrackPainter(progress, active, Directionality.of(context))),
        ),
      );
}

class _TrackPainter extends CustomPainter {
  _TrackPainter(this.progress, this.active, this.dir);
  final double? progress;
  final bool active;
  final TextDirection dir;

  @override
  void paint(Canvas canvas, Size size) {
    final y = size.height / 2;
    final road = Paint()
      ..color = AppColors.line
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(4, y), Offset(size.width - 4, y), road);
    final lane = Paint()
      ..color = Colors.white
      ..strokeWidth = 2;
    for (var x = 10.0; x + 6 < size.width - 8; x += 12) {
      canvas.drawLine(Offset(x, y), Offset(x + 6, y), lane);
    }
    final p = progress;
    if (p == null) return;
    // ڕاست بۆ چەپ: دەستپێک لە لای ڕاستە
    double at(double f) => dir == TextDirection.rtl ? size.width - 4 - f * (size.width - 8) : 4 + f * (size.width - 8);
    final done = Paint()
      ..color = active ? AppColors.present : AppColors.muted
      ..strokeWidth = 8
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(at(0), y), Offset(at(p), y), done);
    canvas.drawCircle(Offset(at(p), y), 9, Paint()..color = Colors.white);
    canvas.drawCircle(Offset(at(p), y), 6.5, Paint()..color = AppColors.hiVis);
  }

  @override
  bool shouldRepaint(_TrackPainter old) => old.progress != progress || old.active != active;
}
