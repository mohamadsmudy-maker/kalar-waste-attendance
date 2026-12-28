// lib/screens/admin/home_dashboard.dart
//
// 📊 بەشی مانگ لە شاشەی سەرەتا: مووچە، مەخزەن، گاز، وەرشە، ئۆتۆمبێل و بەڵگەنامە بە یەک نیگا.
// هەر کارتێک بە کلیک وردەکارییەکەی دەکاتەوە.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../services/staff_tools.dart';
import '../../services/store_report.dart';
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';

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
    this.openRepairs = 0,
    this.refresh = 0,
    this.beside,
    this.below,
  });

  final DateTime month;

  /// کلیک لەسەر کارتێک: pay، store، fuel، workshop، vehicles، docs
  final void Function(String key) onOpen;
  final HomeDashLoaders loaders;
  final int openRepairs;

  /// کە دەگۆڕێت، هەموو سەرچاوەکان دووبارە بار دەکرێنەوە
  final int refresh;

  /// ئامادەنەبوونی مانگ: لە شاشەی پاندا لە تەنیشت مووچە
  final Widget? beside;

  /// تیمەکان و ڕاپۆرتەکان: لە نێوان مووچە و ئۆتۆمبێلەکان
  final Widget? below;

  @override
  State<HomeDashboard> createState() => _HomeDashboardState();
}

class _HomeDashboardState extends State<HomeDashboard> {
  var _pay = _Slot<List<AttReportRow>>();
  var _store = _Slot<StoreReport>();
  var _ws = _Slot<List<VehicleCost>>();
  var _cars = _Slot<List<VehicleInfo>>();
  var _docs = _Slot<List<ExpiringDoc>>();

  @override
  void initState() {
    super.initState();
    _loadFixed();
    _loadMonth();
  }

  @override
  void didUpdateWidget(HomeDashboard old) {
    super.didUpdateWidget(old);
    if (old.refresh != widget.refresh) _loadFixed();
    if (old.month != widget.month || old.refresh != widget.refresh) _loadMonth(keep: old.month == widget.month);
  }

  /// ئەوانەی پەیوەندییان بە مانگەوە نییە
  void _loadFixed() {
    final l = widget.loaders;
    _run(_cars = _Slot()..data = _cars.data, () => (l.vehicles ?? VehicleService.overview)());
    _run(_docs = _Slot()..data = _docs.data, () => (l.docs ?? () => ExpiringDoc.load(days: 30))());
  }

  /// [keep]: هەمان مانگ؛ ژمارە کۆنەکان دەمێننەوە تا نوێیەکان دێن
  void _loadMonth({bool keep = false}) {
    final l = widget.loaders;
    final m = widget.month;
    final r = ReportRange.of(ReportSpan.month, m);
    _pay = _Slot()..data = keep ? _pay.data : null;
    _store = _Slot()..data = keep ? _store.data : null;
    _ws = _Slot()..data = keep ? _ws.data : null;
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

  /// ڕێژەی گۆڕان بە بەراورد بە مانگی پێشوو؛ بۆ تێچوو، زیادبوون سوورە
  static (String, Color)? _delta(num? now, num? before) {
    if (now == null || before == null || before == 0) return null;
    final p = ((now - before) / before * 100).round();
    if (p == 0) return null;
    return ('${p > 0 ? '+' : ''}$p٪', p > 0 ? AppColors.danger : AppColors.present);
  }

  bool get _running {
    final now = DateTime.now();
    return widget.month.year == now.year && widget.month.month == now.month;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 1000;
        final gap = SizedBox(height: wide ? 16 : 12);
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (wide && widget.beside != null)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(flex: 7, child: _payCard(true)),
                const SizedBox(width: 16),
                Expanded(flex: 5, child: widget.beside!),
              ]),
            )
          else ...[
            _payCard(c.maxWidth >= 620),
            if (widget.beside != null) ...[gap, widget.beside!],
          ],
          if (widget.below != null) ...[gap, widget.below!],
          SizedBox(height: wide ? 26 : 22),
          const ProHeading('ئۆتۆمبێل و مەخزەن', icon: Icons.local_shipping_rounded, boxed: false),
          const SizedBox(height: 10),
          if (c.maxWidth >= 620)
            ProGrid(minWidth: 215, maxCols: 5, minCols: 2, gap: 12, even: true, children: [for (final t in _tiles()) t.card()])
          else
            // مۆبایل: ڕیزی تەواو پان، بۆ ئەوەی هیچ ژمارە و ناوێک نەبڕدرێت
            ProPanel(children: [for (final t in _tiles()) t.row()]),
        ]);
      });

  // ─── مووچە ──────────────────────────────────────────────────

  Widget _payCard(bool wide) {
    final rows = _pay.data;
    num sum(num Function(AttReportRow) f) => rows == null ? 0 : rows.fold<num>(0, (a, r) => a + f(r));
    final people = rows == null ? 0 : {for (final r in rows) r.workerId}.length;
    final net = sum((r) => r.net), unpaid = sum((r) => r.absenceDeduction), fines = sum((r) => r.deductions);
    final stats = <(String, num, String, Color?)>[
      ('کۆی مووچە', sum((r) => r.salary), '', null),
      ('ڕۆژی بێ پارە', unpaid, '−', ProPay.unpaid()),
      ('لێبڕین', fines, '−', ProPay.fine()),
      ('ئیزافی', sum((r) => r.overtime), '+', null),
    ];
    Widget stat((String, num, String, Color?) x) {
      final (label, value, sign, color) = x;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          if (color != null) ...[ProSwatch(color), const SizedBox(width: 6)],
          Flexible(
            child: Text(label,
                maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ),
        ]),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text('${value > 0 ? sign : ''}${_money(value)}',
              textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg, height: 1.45)),
        ),
      ]);
    }

    return ProCard(
      key: const ValueKey('dash-pay'),
      onTap: () => widget.onOpen('pay'),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
        ProHeading('مووچەی مانگ',
            icon: Icons.payments_rounded,
            hint: _pay.data == null ? null : (people == 0 ? 'هێشتا هیچ ڕیزێکی مووچە نییە' : '$people کەس لە لیستی مووچە'),
            trailing: Icon(Icons.chevron_right_rounded, color: AppColors.muted)),
        if (_pay.busy)
          const ProLoading()
        else if (rows == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 18),
            child: Text('بار نەکرا. دوگمەی نوێکردنەوە دابگرە.',
                style: TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700)),
          )
        else if (people > 0) ...[
          const SizedBox(height: 14),
          Row(children: [
            ProSwatch(ProPay.paid()),
            const SizedBox(width: 6),
            Flexible(
              child: Text(_running ? 'کۆی پارەی دەدرێت تا ئێستا' : 'کۆی پارەی دەدرێت',
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ),
          ]),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text.rich(
              TextSpan(children: [
                TextSpan(
                    text: _money(net),
                    style: TextStyle(fontFamily: AppTheme.display, fontSize: 34, fontWeight: FontWeight.w800, color: AppColors.ink)),
                TextSpan(
                    text: '  دینار', style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted)),
              ]),
              maxLines: 1,
              style: const TextStyle(height: 1.35),
            ),
          ),
          const SizedBox(height: 10),
          ProSplitBar([
            ('دەدرێت: ${_money(net)} دینار', net, ProPay.paid()),
            ('ڕۆژی بێ پارە: ${_money(unpaid)} دینار', unpaid, ProPay.unpaid()),
            ('لێبڕین: ${_money(fines)} دینار', fines, ProPay.fine()),
          ]),
          const SizedBox(height: 14),
          if (wide)
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              for (final (i, x) in stats.indexed) ...[if (i > 0) const SizedBox(width: 12), Expanded(child: stat(x))],
            ])
          else
            for (var i = 0; i < stats.length; i += 2) ...[
              if (i > 0) const SizedBox(height: 10),
              Row(children: [Expanded(child: stat(stats[i])), const SizedBox(width: 12), Expanded(child: stat(stats[i + 1]))]),
            ],
        ],
      ]),
    );
  }

  // ─── ئۆتۆمبێل و مەخزەن ──────────────────────────────────────

  List<_Tile> _tiles() {
    final st = _store.data;
    final ws = _ws.data;
    final cars = _cars.data;
    final docs = _docs.data;
    final repairs = ws?.fold<int>(0, (a, v) => a + v.repairs) ?? 0;
    final down = ws?.fold<int>(0, (a, v) => a + v.downDays) ?? 0;
    final active = cars?.where((v) => v.active).length ?? 0;
    final carWarn = cars?.where((v) => v.active && (v.docsWarning || v.licenseWarning)).length ?? 0;
    final expired = docs?.where((d) => d.expired).length ?? 0;
    final soon = (docs?.length ?? 0) - expired;
    String v<T>(_Slot<T> s, String Function() f) => s.busy ? '…' : (s.data == null ? '—' : f());
    return [
      _Tile(
        id: 'store',
        icon: Icons.warehouse_rounded,
        color: AppColors.brand,
        label: 'دانی مەخزەن',
        value: v(_store, () => _money(st!.value)),
        unit: st == null ? null : 'د.',
        note: v(_store, () => '${st!.moves} جار • ${st.people} کەس'),
        delta: _delta(st?.value, st?.prevValue),
        onTap: () => widget.onOpen('store'),
      ),
      _Tile(
        id: 'fuel',
        icon: Icons.local_gas_station_rounded,
        color: AppColors.fuel,
        label: 'گاز',
        value: v(_store, () => _money(st!.fuel)),
        unit: st == null ? null : 'لیتر',
        note: v(_store, () => '${st!.vehicleCount} ئۆتۆمبێل'),
        delta: _delta(st?.fuel, st?.prevFuel),
        onTap: () => widget.onOpen('fuel'),
      ),
      _Tile(
        id: 'workshop',
        icon: Icons.car_repair_rounded,
        color: const Color(0xFF7B3FB5),
        label: 'وەرشە',
        value: v(_ws, () => _money(ws!.fold<num>(0, (a, x) => a + x.total))),
        unit: ws == null ? null : 'د.',
        note: v(_ws, () => '$repairs چاککردنەوە • $down ڕۆژ وەستان'),
        delta: widget.openRepairs > 0 ? ('${widget.openRepairs} کراوە', AppColors.hiVisText) : null,
        onTap: () => widget.onOpen('workshop'),
      ),
      _Tile(
        id: 'vehicles',
        icon: Icons.local_shipping_rounded,
        color: carWarn > 0 ? AppColors.hiVisText : AppColors.brand,
        label: 'ئۆتۆمبێلەکان',
        value: v(_cars, () => '$active'),
        unit: cars == null ? null : 'چالاک',
        note: v(_cars, () => carWarn == 0 ? 'بەڵگەنامەکان باشن' : '$carWarn کێشەی بەڵگەنامە'),
        onTap: () => widget.onOpen('vehicles'),
      ),
      _Tile(
        id: 'docs',
        icon: Icons.badge_rounded,
        color: expired > 0 ? AppColors.danger : AppColors.present,
        label: 'بەڵگەنامەی کارمەندان',
        value: v(_docs, () => expired == 0 ? 'باشە' : '$expired'),
        unit: docs == null || expired == 0 ? null : 'بەسەرچووە',
        note: v(_docs, () => soon == 0 ? 'هیچ شتێک نزیک نییە' : '$soon لە 30 ڕۆژدا بەسەردەچێت'),
        onTap: () => widget.onOpen('docs'),
      ),
    ];
  }
}

/// ژمارەیەکی ئۆتۆمبێل و مەخزەن: کۆمپیوتەر کارت، مۆبایل ڕیز
class _Tile {
  const _Tile({
    required this.id,
    required this.icon,
    required this.color,
    required this.label,
    required this.value,
    required this.note,
    required this.onTap,
    this.unit,
    this.delta,
  });

  final String id;
  final IconData icon;
  final Color color;
  final String label, value, note;
  final String? unit;
  final (String, Color)? delta;
  final VoidCallback onTap;

  Key get _key => ValueKey('dash-$id');
  /// «+20٪» لە چەپەوە دەخوێندرێتەوە؛ «2 کراوە» وەک کوردی
  bool get _ltr => delta!.$1.endsWith('٪');
  Widget? get _tag => delta == null ? null : ProTag(delta!.$1, color: delta!.$2, ltr: _ltr);

  Widget card() => ProStat(
      key: _key, icon: icon, color: color, label: label, value: value, unit: unit, note: note, onTap: onTap, trailing: _tag);

  Widget row() => ProLinkTile(
        key: _key,
        icon: icon,
        color: color,
        title: label,
        subtitle: note,
        onTap: onTap,
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(unit == null ? value : '$value $unit',
                style: TextStyle(fontWeight: FontWeight.w900, height: 1.35, color: AppColors.ink)),
            if (delta != null)
              Text(delta!.$1,
                  textDirection: _ltr ? TextDirection.ltr : null,
                  style:
                      TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, height: 1.35, color: AppColors.onTint(delta!.$2))),
          ]),
          Icon(Icons.chevron_right_rounded, color: AppColors.muted, size: 20),
        ]),
      );
}
