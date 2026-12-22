// lib/screens/admin/home_dashboard.dart
//
// 📊 داشبۆردی شاشەی سەرەکی: مووچەی مانگ، مەخزەن، گاز، وەرشە، ئۆتۆمبێل، بەڵگەنامە و سکاڵا
// بە یەک نیگا. هەر کارتێک بە کلیک وردەکارییەکەی دەکاتەوە.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../services/staff_tools.dart';
import '../../services/store_report.dart';
import '../../services/workshop_service.dart';
import '../../theme.dart';

/// سەرچاوەکانی داتا (بۆ تاقیکردنەوە و پێشبینین دەگۆڕدرێن)
class HomeDashLoaders {
  const HomeDashLoaders({
    this.pay,
    this.store,
    this.workshop,
    this.vehicles,
    this.docs,
  });

  final Future<List<AttReportRow>> Function(DateTime month)? pay;
  final Future<StoreReport> Function(ReportRange r)? store;
  final Future<List<VehicleCost>> Function(DateTime from, DateTime to)?
  workshop;
  final Future<List<VehicleInfo>> Function()? vehicles;
  final Future<List<ExpiringDoc>> Function()? docs;

  /// پێشبینین: هیچ داوایەک بۆ سێرڤەر نانێرێت
  static HomeDashLoaders empty() => HomeDashLoaders(
    pay: (_) async => const [],
    store: (r) async => StoreReport(from: r.from, to: r.to),
    workshop: (_, _) async => const [],
    vehicles: () async => const [],
    docs: () async => const [],
  );
}

/// باری بارکردنی یەک سەرچاوە
class _Slot<T> {
  T? data;
  bool failed = false;
  bool get busy => data == null && !failed;
}

class HomeDashboard extends StatefulWidget {
  const HomeDashboard({
    super.key,
    required this.month,
    required this.onOpen,
    this.loaders = const HomeDashLoaders(),
    this.openComplaints = 0,
    this.openRepairs = 0,
  });

  final DateTime month;

  /// کلیک لەسەر کارتێک: pay، store، fuel، workshop، vehicles، docs، complaints
  final void Function(String key) onOpen;
  final HomeDashLoaders loaders;
  final int openComplaints, openRepairs;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  var _pay = _Slot<List<AttReportRow>>();
  var _store = _Slot<StoreReport>();
  var _ws = _Slot<List<VehicleCost>>();
  final _cars = _Slot<List<VehicleInfo>>();
  final _docs = _Slot<List<ExpiringDoc>>();

  @override
  void initState() {
    super.initState();
    final l = widget.loaders;
    _run(_cars, () => (l.vehicles ?? VehicleService.overview)());
    _run(_docs, () => (l.docs ?? () => ExpiringDoc.load(days: 30))());
    _loadMonth();
  }

  @override
  void didUpdateWidget(HomeDashboard old) {
    super.didUpdateWidget(old);
    if (old.month != widget.month) _loadMonth();
  }

  void _loadMonth() {
    final l = widget.loaders;
    final m = widget.month;
    final r = ReportRange.of(ReportSpan.month, m);
    _pay = _Slot();
    _store = _Slot();
    _ws = _Slot();
    _run(_pay, () => (l.pay ?? AttendanceService.monthReport)(m));
    _run(_store, () => (l.store ?? StoreReportService.load)(r));
    _run(_ws, () => (l.workshop ?? WorkshopService.summary)(r.from, r.to));
  }

  Future<void> _run<T>(_Slot<T> s, Future<T> Function() f) async {
    try {
      final v = await f();
      if (mounted) setState(() => s.data = v);
    } catch (e) {
      debugPrint('⚠️ home dashboard: $e');
      if (mounted) setState(() => s.failed = true);
    }
  }

  static String _money(num v) => AttendanceService.money(v);

  /// ڕێژەی گۆڕان بە بەراورد بە پێشوو؛ بۆ تێچوو، زیادبوون سوورە
  static (String, Color)? _delta(num? now, num? before, {bool upIsBad = true}) {
    if (now == null || before == null || before == 0) return null;
    final p = ((now - before) / before * 100).round();
    if (p == 0) return ('وەک مانگی پێشوو', AppColors.muted);
    final bad = upIsBad ? p > 0 : p < 0;
    return (
      '${p > 0 ? '+' : ''}$p٪',
      bad ? AppColors.danger : AppColors.present,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      final cols = c.maxWidth >= 900 ? 3 : 2;
      final gap = 10.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      final cards = _cards();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _payHero(c.maxWidth),
          const SizedBox(height: 10),
          Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final card in cards) SizedBox(width: w, child: card),
            ],
          ),
        ],
      );
    },
  );

  // ─── مووچە ──────────────────────────────────────────────────

  Widget _payHero(double width) {
    final rows = _pay.data;
    num sum(num Function(AttReportRow) f) =>
        rows == null ? 0 : rows.fold<num>(0, (a, r) => a + f(r));
    final people = rows == null ? 0 : {for (final r in rows) r.workerId}.length;
    final stats = [
      (
        'کۆی مووچە',
        sum((r) => r.salary),
        false,
        Icons.account_balance_wallet_rounded,
      ),
      (
        'ئامادەنەبوون',
        sum((r) => r.absenceDeduction),
        true,
        Icons.event_busy_rounded,
      ),
      (
        'لێبڕین',
        sum((r) => r.deductions),
        true,
        Icons.remove_circle_outline_rounded,
      ),
      (
        'ئیزافی',
        sum((r) => r.overtime),
        false,
        Icons.add_circle_outline_rounded,
      ),
    ];
    final cols = width >= 620 ? 4 : 2;
    return Material(
      key: const ValueKey('dash-pay'),
      borderRadius: BorderRadius.circular(AppRadius.xl),
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: AlignmentDirectional.topStart,
            end: AlignmentDirectional.bottomEnd,
            colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
          ),
        ),
        child: InkWell(
          onTap: () => widget.onOpen('pay'),
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.payments_rounded,
                      color: AppColors.hiVis,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'مووچەی ئەم مانگە • کۆی پارەی دەدرێت',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Color(0xCCFFFFFF),
                          fontSize: AppText.md,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.fromLTRB(10, 4, 6, 4),
                      decoration: BoxDecoration(
                        color: const Color(0x1FFFFFFF),
                        borderRadius: BorderRadius.circular(AppRadius.xl),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'وردەکاری',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: AppText.sm,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Icon(
                            Icons.chevron_right_rounded,
                            color: Colors.white,
                            size: 18,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (_pay.busy)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 10),
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    ),
                  )
                else if (_pay.failed)
                  const Text(
                    'بار نەکرا • بۆ هەوڵدانەوە ڕاکێشە بۆ خوارەوە',
                    style: TextStyle(
                      color: Color(0xFFFFB4A8),
                      fontWeight: FontWeight.w700,
                    ),
                  )
                else ...[
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      '${_money(sum((r) => r.net))}\u00A0د.',
                      style: TextStyle(
                        fontFamily: AppTheme.display,
                        color: Colors.white,
                        fontSize: 34,
                        fontWeight: FontWeight.w800,
                        height: 1.25,
                      ),
                    ),
                  ),
                  Text(
                    people == 0
                        ? 'هێشتا هیچ ڕیزێکی مووچە نییە'
                        : '$people کەس لە لیستی مووچە',
                    style: const TextStyle(
                      color: Color(0xB3FFFFFF),
                      fontSize: AppText.sm,
                    ),
                  ),
                  const SizedBox(height: 14),
                  LayoutBuilder(
                    builder: (ctx, bc) {
                      final w = (bc.maxWidth - (cols - 1) * 8) / cols;
                      return Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final (label, value, minus, icon) in stats)
                            Container(
                              width: w,
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                10,
                                12,
                                10,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0x1AFFFFFF),
                                borderRadius: BorderRadius.circular(
                                  AppRadius.lg,
                                ),
                                border: Border.all(
                                  color: const Color(0x29FFFFFF),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Icon(
                                        icon,
                                        size: 15,
                                        color: minus && value > 0
                                            ? const Color(0xFFFFB4A8)
                                            : AppColors.hiVis,
                                      ),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            color: Color(0xCCFFFFFF),
                                            fontSize: AppText.sm,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text(
                                      '${minus && value > 0 ? '−' : ''}${_money(value)}',
                                      textDirection: TextDirection.ltr,
                                      style: TextStyle(
                                        color: minus && value > 0
                                            ? const Color(0xFFFFB4A8)
                                            : Colors.white,
                                        fontWeight: FontWeight.w900,
                                        fontSize: AppText.xl,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─── کارتەکان ───────────────────────────────────────────────

  List<Widget> _cards() {
    final st = _store.data;
    final ws = _ws.data;
    final cars = _cars.data;
    final docs = _docs.data;
    final wsTotal = ws?.fold<num>(0, (a, v) => a + v.total);
    final repairs = ws?.fold<int>(0, (a, v) => a + v.repairs) ?? 0;
    final down = ws?.fold<int>(0, (a, v) => a + v.downDays) ?? 0;
    final activeCars = cars?.where((v) => v.active).length ?? 0;
    final carWarn =
        cars
            ?.where((v) => v.active && (v.docsWarning || v.licenseWarning))
            .length ??
        0;
    final expired = docs?.where((d) => d.expired).length ?? 0;
    final soon = (docs?.length ?? 0) - expired;
    String v<T>(_Slot<T> s, String Function() f) => s.busy
        ? '…'
        : s.failed
        ? '—'
        : f();
    return [
      _DashCard(
        key: const ValueKey('dash-store'),
        icon: Icons.warehouse_rounded,
        color: AppColors.brand,
        label: 'دانی مەخزەن',
        value: v(_store, () => '${_money(st!.value)} د.'),
        sub: v(_store, () => '${st!.moves} جار • ${st.people} کەس'),
        delta: _delta(st?.value, st?.prevValue),
        onTap: () => widget.onOpen('store'),
      ),
      _DashCard(
        key: const ValueKey('dash-fuel'),
        icon: Icons.local_gas_station_rounded,
        color: AppColors.warn,
        label: 'گاز',
        value: v(_store, () => '${_money(st!.fuel)} لیتر'),
        sub: v(_store, () => '${st!.vehicleCount} ئۆتۆمبێل'),
        delta: _delta(st?.fuel, st?.prevFuel),
        onTap: () => widget.onOpen('fuel'),
      ),
      _DashCard(
        key: const ValueKey('dash-workshop'),
        icon: Icons.car_repair_rounded,
        color: const Color(0xFF7B3FB5),
        label: 'وەرشە',
        value: v(_ws, () => '${_money(wsTotal!)} د.'),
        sub: v(_ws, () => '$repairs چاککردنەوە • $down ڕۆژ وەستان'),
        badge: widget.openRepairs,
        onTap: () => widget.onOpen('workshop'),
      ),
      _DashCard(
        key: const ValueKey('dash-vehicles'),
        icon: Icons.local_shipping_rounded,
        color: AppColors.brandDeep,
        label: 'ئۆتۆمبێلەکان',
        value: v(_cars, () => '$activeCars چالاک'),
        sub: v(
          _cars,
          () => carWarn == 0
              ? 'بەڵگەنامەکان باشن'
              : '$carWarn کێشەی بەڵگەنامە یان مۆڵەت',
        ),
        alert: carWarn > 0,
        onTap: () => widget.onOpen('vehicles'),
      ),
      _DashCard(
        key: const ValueKey('dash-docs'),
        icon: Icons.badge_rounded,
        color: expired > 0 ? AppColors.danger : AppColors.present,
        label: 'بەڵگەنامەی کارمەندان',
        value: v(
          _docs,
          () => expired == 0 ? 'هەمووی باشە' : '$expired بەسەرچووە',
        ),
        sub: v(
          _docs,
          () =>
              soon == 0 ? 'هیچ شتێک نزیک نییە' : '$soon لە 30 ڕۆژدا بەسەردەچێت',
        ),
        alert: expired > 0,
        onTap: () => widget.onOpen('docs'),
      ),
      _DashCard(
        key: const ValueKey('dash-complaints'),
        icon: Icons.campaign_rounded,
        color: widget.openComplaints > 0 ? AppColors.danger : AppColors.present,
        label: 'سکاڵا',
        value: widget.openComplaints == 0
            ? 'هیچ نییە'
            : '${widget.openComplaints} کراوە',
        sub: widget.openComplaints == 0
            ? 'هەموو سکاڵاکان چارەسەر کراون'
            : 'چاوەڕێی چارەسەرن',
        alert: widget.openComplaints > 0,
        onTap: () => widget.onOpen('complaints'),
      ),
    ];
  }
}

/// کارتێکی داشبۆرد: ئایکۆن، ناو، ژمارەی گەورە، ڕوونکردنەوە و گۆڕان
class _DashCard extends StatelessWidget {
  const _DashCard({
    super.key,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
    required this.onTap,
    this.delta,
    this.badge = 0,
    this.alert = false,
  });

  final IconData icon;
  final Color color;
  final String label, value, sub;
  final VoidCallback onTap;
  final (String, Color)? delta;
  final int badge;
  final bool alert;

  @override
  Widget build(BuildContext context) => Material(
    color: AppColors.surface,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      side: BorderSide(
        color: alert ? AppColors.danger.withValues(alpha: .45) : AppColors.line,
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 10, 12),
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
                if (badge > 0)
                  Container(
                    margin: const EdgeInsetsDirectional.only(end: 4),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.fill(AppColors.hiVis),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                    ),
                    child: Text(
                      '$badge',
                      style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w800,
                        fontSize: AppText.sm,
                      ),
                    ),
                  ),
                Icon(
                  Icons.chevron_right_rounded,
                  color: AppColors.muted,
                  size: 20,
                ),
              ],
            ),
            const SizedBox(height: 10),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerStart,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: AppText.xl,
                  fontWeight: FontWeight.w900,
                  color: AppColors.ink,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                Expanded(
                  child: Text(
                    sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: AppText.sm,
                    ),
                  ),
                ),
                if (delta != null)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: delta!.$2.withValues(alpha: .1),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                    ),
                    child: Text(
                      delta!.$1,
                      textDirection: TextDirection.ltr,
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
        ),
      ),
    ),
  );
}
