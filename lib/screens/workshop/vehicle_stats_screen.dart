// 📊 ئامار و بەراوردی ئۆتۆمبێلێک
//   خەرجی چاکردنەوە بەپێی جۆر (تایە، پاتری، زەیت…)، گاز، کیلۆمەتر،
//   مانگ بە مانگ، بەراورد لەگەڵ ماوەی پێشوو و ساڵی پار و ئۆتۆمبێلەکانی تر

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../services/store_report.dart' show kuMonths;
import '../../services/store_service.dart' show storeQty;
import '../../services/workshop_service.dart';
import '../../theme.dart';
import '../../widgets/identity_qr.dart' show QrImage;
import '../attendance_widgets.dart';
import 'workshop_screen.dart' show money, kindIcon, kindColor;
import '../../widgets/att_alert.dart';

Color get _deep => AppColors.brandDeep;
Color get _bg => AppColors.wash;
Color get _line => AppColors.line;
Color get _muted => AppColors.muted;
Color get _gold => AppColors.gold;
const _fuel = Color(0xFFC9962B);
const _repair = Color(0xFF1F6B4E);

/// کۆدی ستیکەری ئۆتۆمبێل
String vehicleCode(int id) => 'KV-${id.toString().padLeft(4, '0')}';

class VehicleStatsScreen extends StatefulWidget {
  const VehicleStatsScreen({super.key, required this.vehicle, this.preview, this.previewFleet, this.today});

  final WorkshopVehicle vehicle;

  /// بۆ تاقیکردنەوە و وێنە: ساڵ ← ١٢ مانگ
  final Map<int, List<VehicleMonth>>? preview;
  final List<VehicleCost>? previewFleet;
  final DateTime? today;

  @override
  State<VehicleStatsScreen> createState() => _VehicleStatsScreenState();
}

class _VehicleStatsScreenState extends State<VehicleStatsScreen> {
  late final DateTime _now = widget.today ?? DateTime.now();
  late int _year = _now.year;
  late int _month = _now.month;
  bool _yearMode = false;
  String _metric = 'all';

  final Map<int, List<VehicleMonth>> _years = {};
  final Map<String, List<VehicleCost>> _fleet = {};
  bool _error = false;

  WorkshopVehicle get _v => widget.vehicle;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null) _years.addAll(widget.preview!);
    _load();
  }

  (DateTime, DateTime) get _range => _yearMode
      ? (DateTime(_year), DateTime(_year, 12, 31))
      : (DateTime(_year, _month), DateTime(_year, _month + 1, 0));

  String get _key => _yearMode ? 'y$_year' : 'm$_year-$_month';

  Future<void> _load() async {
    if (widget.preview != null) {
      _fleet[_key] = widget.previewFleet ?? const [];
      setState(() {});
      return;
    }
    try {
      final need = [_year, _year - 1].where((y) => !_years.containsKey(y)).toList();
      final key = _key;
      final (from, to) = _range;
      final r = await Future.wait([
        for (final y in need) WorkshopService.stats(_v.id, y),
        if (!_fleet.containsKey(key)) WorkshopService.summary(from, to),
      ]);
      if (!mounted) return;
      setState(() {
        for (var i = 0; i < need.length; i++) {
          _years[need[i]] = r[i] as List<VehicleMonth>;
        }
        if (r.length > need.length) _fleet[key] = r.last as List<VehicleCost>;
        _error = false;
      });
    } catch (_) {
      if (mounted) setState(() => _error = true);
    }
  }

  bool get _canNext => _yearMode ? _year < _now.year : (_year < _now.year || _month < _now.month);

  void _step(int d) {
    setState(() {
      if (_yearMode) {
        _year += d;
      } else {
        final x = DateTime(_year, _month + d);
        _year = x.year;
        _month = x.month;
      }
    });
    _load();
  }

  void _pickMonth(int m) {
    setState(() {
      _yearMode = false;
      _month = m;
    });
    _load();
  }

  // ───────────────────────── ژماردن ─────────────────────────

  VehicleMonth? _period(int year, {int? month}) {
    final ys = _years[year];
    if (ys == null) return null;
    if (month != null) return ys[month - 1];
    final last = year == _now.year ? _now.month : 12;
    return VehicleMonth.sum(ys.take(last));
  }

  VehicleMonth? get _cur => _yearMode ? _period(_year) : _period(_year, month: _month);

  /// ماوەی پێشوو: مانگی پێشوو یان ساڵی پێشوو
  VehicleMonth? get _prev {
    if (_yearMode) return _period(_year - 1);
    final x = DateTime(_year, _month - 1);
    return _period(x.year, month: x.month);
  }

  /// هەمان مانگی ساڵی پار
  VehicleMonth? get _lastYear => _yearMode ? null : _period(_year - 1, month: _month);

  String get _periodName => _yearMode ? 'ساڵی $_year' : '${kuMonths[_month - 1]} $_year';
  String get _prevName => _yearMode ? 'ساڵی ${_year - 1}' : 'مانگی پێشوو';

  static String _pct(num cur, num prev) {
    if (prev <= 0) return cur > 0 ? 'نوێ' : '-';
    final p = ((cur - prev) / prev * 100).round();
    if (p == 0) return 'وەک خۆی';
    return p > 0 ? '$p٪ زیاتر' : '${-p}٪ کەمتر';
  }

  static String _num1(num? v) => v == null ? '-' : v.toStringAsFixed(1);

  // ───────────────────────── پێکهاتەکان ─────────────────────────

  Widget _card({required Widget child, String? title, Widget? trailing, Key? key, EdgeInsets? pad}) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: 14),
    padding: pad ?? const EdgeInsets.fromLTRB(16, 14, 16, 16),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: _line),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (title != null) ...[
          Row(
            children: [
              Expanded(
                child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              ?trailing,
            ],
          ),
          const SizedBox(height: 12),
        ],
        child,
      ],
    ),
  );

  void _showQr() {
    final code = vehicleCode(_v.id);
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text(_v.label, textAlign: TextAlign.center),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              QrImage(code, size: 200),
              const SizedBox(height: 10),
              Text(code, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.h2, letterSpacing: 1.5)),
              const SizedBox(height: 4),
              Text('ئەمە هەمان QR ـی ستیکەری ئۆتۆمبێلەکەیە', style: TextStyle(color: _muted, fontSize: AppText.sm)),
            ],
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('داخستن'))],
        ),
      ),
    );
  }

  Widget _head() {
    Widget chip(IconData i, String t, {VoidCallback? onTap, Key? key}) => InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(30),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: .1),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(color: Colors.white.withValues(alpha: .16)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(i, size: 17, color: _gold),
            const SizedBox(width: 6),
            Text(
              t,
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm),
            ),
          ],
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(
          colors: [Color(0xFF0E3B2C), Color(0xFF16261F)],
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(color: _gold.withValues(alpha: .18), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Icon(Icons.local_shipping_rounded, color: _gold, size: 27),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _v.name,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.xl),
                    ),
                    if ((_v.plate ?? '').isNotEmpty)
                      Text('ژمارە: ${_v.plate}', style: TextStyle(color: Colors.white.withValues(alpha: .7))),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              chip(Icons.qr_code_2_rounded, vehicleCode(_v.id), onTap: _showQr, key: const Key('vs-qr')),
              if (_v.odometer != null) chip(Icons.speed_rounded, '${storeQty(_v.odometer!)} کم'),
              if ((_v.driver ?? '').isNotEmpty) chip(Icons.person_rounded, _v.driver!),
            ],
          ),
        ],
      ),
    );
  }

  Widget _periodBar() {
    Widget seg(String t, bool on, VoidCallback f, Key key) => Expanded(
      child: GestureDetector(
        key: key,
        onTap: f,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 9),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: on ? _deep : Colors.transparent, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Text(
            t,
            style: TextStyle(color: on ? Colors.white : AppColors.deepText, fontWeight: FontWeight.w800, fontSize: AppText.md),
          ),
        ),
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: _line),
      ),
      child: Column(
        children: [
          Row(
            children: [
              seg('مانگ', !_yearMode, () {
                setState(() {
                  _yearMode = false;
                  if (_year == _now.year && _month > _now.month) _month = _now.month;
                });
                _load();
              }, const Key('vs-month')),
              seg('ساڵ', _yearMode, () {
                setState(() => _yearMode = true);
                _load();
              }, const Key('vs-year')),
            ],
          ),
          Row(
            children: [
              IconButton(tooltip: 'پێشوو', onPressed: () => _step(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Expanded(
                child: Text(
                  _periodName,
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                ),
              ),
              IconButton(
                tooltip: 'دواتر',
                onPressed: _canNext ? () => _step(1) : null,
                icon: const Icon(Icons.chevron_right_rounded),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _summary(VehicleMonth c, VehicleMonth? p) {
    Widget tile(IconData i, Color col, String label, String value, String? sub) => Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: col.withValues(alpha: .07), borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(i, size: 17, color: col),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _muted, fontSize: AppText.sm),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: col),
          ),
          if (sub != null) Text(sub, style: TextStyle(color: _muted, fontSize: AppText.xs)),
        ],
      ),
    );
    final up = p != null && c.all > p.all;
    return _card(
      key: const Key('vs-summary'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('کۆی خەرجی (چاکردنەوە + گاز)', style: TextStyle(color: _muted, fontSize: AppText.sm)),
          const SizedBox(height: 2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(money(c.all), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 32, height: 1.1)),
              const SizedBox(width: 6),
              Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text('دینار', style: TextStyle(color: _muted)),
              ),
            ],
          ),
          if (p != null && (c.all > 0 || p.all > 0)) ...[
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: (up ? attRed : AppColors.present).withValues(alpha: .1),
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
              child: Text(
                '${_pct(c.all, p.all)} لە $_prevName (${money(p.all)})',
                style: TextStyle(color: up ? attRed : AppColors.present, fontWeight: FontWeight.w800, fontSize: AppText.sm),
              ),
            ),
          ],
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (ctx, bc) {
              final cols = bc.maxWidth > 560 ? 3 : 2;
              final w = (bc.maxWidth - (cols - 1) * 10) / cols;
              final tiles = [
                tile(Icons.build_rounded, _repair, 'چاکردنەوە', money(c.total), '${c.repairs} جار'),
                tile(
                  Icons.local_gas_station_rounded,
                  _fuel,
                  'گاز',
                  '${storeQty(c.fuelLiters)} لیتر',
                  '${money(c.fuelCost)} دینار',
                ),
                tile(Icons.route_rounded, attBlue, 'کیلۆمەتر', '${storeQty(c.km)} کم', null),
                tile(
                  Icons.opacity_rounded,
                  const Color(0xFF8E4B9E),
                  'لیتر بۆ ١٠٠ کم',
                  _num1(c.per100),
                  c.per100 == null ? 'کیلۆمەتر تۆمار نەکراوە' : null,
                ),
                tile(
                  Icons.payments_rounded,
                  _deep,
                  'دینار بۆ هەر کم',
                  c.perKm == null ? '-' : money(c.perKm!.round()),
                  null,
                ),
                tile(Icons.car_repair_rounded, attRed, 'ڕۆژی وەستان', '${c.downDays}', 'لە وەرشە'),
              ];
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [for (final t in tiles) SizedBox(width: w, child: t)],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _byKind(VehicleMonth c) {
    final rows = <(IconData, Color, String, num)>[
      if (c.fuelCost > 0) (Icons.local_gas_station_rounded, _fuel, 'گاز (${storeQty(c.fuelLiters)} لیتر)', c.fuelCost),
      for (final e in c.kinds.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
        (kindIcon(e.key), kindColor(e.key), repairKinds[e.key] ?? e.key, e.value),
    ];
    final max = rows.fold<num>(0, (a, r) => math.max(a, r.$4));
    final all = rows.fold<num>(0, (a, r) => a + r.$4);
    return _card(
      key: const Key('vs-kinds'),
      title: 'خەرجی بەپێی جۆر',
      trailing: Text(_periodName, style: TextStyle(color: _muted, fontSize: AppText.sm)),
      child: rows.isEmpty
          ? Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Text(
                'لەم ماوەیەدا هیچ خەرجییەک تۆمار نەکراوە',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted),
              ),
            )
          : Column(
              children: [
                for (final r in rows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: r.$2.withValues(alpha: .12),
                            borderRadius: BorderRadius.circular(AppRadius.md),
                          ),
                          child: Icon(r.$1, color: r.$2, size: 20),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      r.$3,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md),
                                    ),
                                  ),
                                  Text(
                                    '${money(r.$4)} د',
                                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: [
                                  Expanded(
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: max <= 0 ? 0 : (r.$4 / max).toDouble(),
                                        minHeight: 7,
                                        color: r.$2,
                                        backgroundColor: AppColors.line,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  SizedBox(
                                    width: 38,
                                    child: Text(
                                      '${all <= 0 ? 0 : (r.$4 / all * 100).round()}٪',
                                      textAlign: TextAlign.end,
                                      style: TextStyle(color: _muted, fontSize: AppText.sm),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
    );
  }

  Widget _chart(List<VehicleMonth> ys) {
    final last = _year == _now.year ? _now.month : 12;
    final maxV = ys.fold<num>(0, (a, m) => math.max(a, m.all));
    Widget legend(Color c, String t) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 10,
          height: 10,
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3)),
        ),
        const SizedBox(width: 5),
        Text(t, style: TextStyle(color: _muted, fontSize: AppText.sm)),
      ],
    );
    return _card(
      key: const Key('vs-chart'),
      title: 'مانگ بە مانگ • $_year',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [legend(_repair, 'چاکردنەوە'), const SizedBox(width: 10), legend(_fuel, 'گاز')],
      ),
      child: maxV <= 0
          ? Container(
              height: 120,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Text('ئەمساڵ هیچ خەرجییەک نییە', style: TextStyle(color: _muted)),
            )
          : Column(
              children: [
                SizedBox(
                  height: 170,
                  child: Directionality(
                    textDirection: TextDirection.ltr,
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        for (final m in ys)
                          Expanded(
                            child: GestureDetector(
                              key: Key('vs-bar-${m.month}'),
                              behavior: HitTestBehavior.opaque,
                              onTap: m.month > last ? null : () => _pickMonth(m.month),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  Expanded(
                                    child: Align(
                                      alignment: Alignment.bottomCenter,
                                      child: FractionallySizedBox(
                                        widthFactor: .62,
                                        heightFactor: m.all <= 0 ? .015 : math.max(.03, m.all / maxV).toDouble(),
                                        child: Opacity(
                                          opacity: !_yearMode && m.month != _month ? .38 : 1,
                                          child: ClipRRect(
                                            borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                                            child: Column(
                                              children: [
                                                if (m.fuelCost > 0)
                                                  Expanded(
                                                    flex: math.max(1, (m.fuelCost / math.max(1, m.all) * 100).round()),
                                                    child: Container(color: _fuel),
                                                  ),
                                                if (m.total > 0 || m.all <= 0)
                                                  Expanded(
                                                    flex: math.max(1, (m.total / math.max(1, m.all) * 100).round()),
                                                    child: Container(color: m.all <= 0 ? _line : _repair),
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${m.month}',
                                    style: TextStyle(
                                      fontSize: AppText.xs,
                                      color: !_yearMode && m.month == _month ? AppColors.deepText : _muted,
                                      fontWeight: !_yearMode && m.month == _month ? FontWeight.w800 : FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Text('دەست لە ستوونێک بدە بۆ بینینی ئەو مانگە', style: TextStyle(color: _muted, fontSize: AppText.xs)),
              ],
            ),
    );
  }

  Widget _compare(VehicleMonth c, VehicleMonth? p, VehicleMonth? ly) {
    final cols = <(String, VehicleMonth?)>[
      ('ئێستا', c),
      (_yearMode ? 'ساڵی پار' : 'مانگی پێشوو', p),
      if (!_yearMode) ('هەمان مانگی پار', ly),
    ];
    final rows = <(String, num? Function(VehicleMonth), String Function(num), bool)>[
      ('کۆی خەرجی', (m) => m.all, money, true),
      ('چاکردنەوە', (m) => m.total, money, true),
      ('گاز (لیتر)', (m) => m.fuelLiters, storeQty, true),
      ('کیلۆمەتر', (m) => m.km, storeQty, false),
      ('لیتر/١٠٠کم', (m) => m.per100, (v) => v.toStringAsFixed(1), true),
      ('ڕۆژی وەستان', (m) => m.downDays, (v) => '$v', true),
    ];
    Widget cell(String t, {bool head = false, Color? color, TextAlign align = TextAlign.center}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Text(
        t,
        textAlign: align,
        style: TextStyle(
          fontWeight: head ? FontWeight.w800 : FontWeight.w700,
          fontSize: head ? 12 : 13.5,
          color: color ?? (head ? _muted : null),
        ),
      ),
    );
    return _card(
      key: const Key('vs-compare'),
      title: 'بەراورد لەگەڵ پێشوو',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Table(
            columnWidths: const {0: FlexColumnWidth(1.3)},
            border: TableBorder(horizontalInside: BorderSide(color: _line)),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            children: [
              TableRow(children: [cell('', head: true), for (final x in cols) cell(x.$1, head: true)]),
              for (final r in rows)
                TableRow(
                  children: [
                    cell(r.$1, align: TextAlign.start),
                    for (var i = 0; i < cols.length; i++)
                      () {
                        final m = cols[i].$2;
                        final v = m == null ? null : r.$2(m);
                        if (v == null) return cell('-', color: _muted);
                        // ئێستا بەراورد بە پێشوو: سوور = زیاتر خەرج، سەوز = کەمتر
                        if (i > 0) return cell(r.$3(v), color: _muted);
                        final pm = cols[1].$2;
                        final pv = pm == null ? null : r.$2(pm);
                        var col = _deep;
                        if (r.$4 && pv != null && pv > 0 && pv != v) {
                          col = v > pv ? attRed : AppColors.present;
                        }
                        return cell(r.$3(v), color: col);
                      }(),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'سوور: زیاتر لە ${_yearMode ? 'ساڵی پار' : 'مانگی پێشوو'} • سەوز: کەمتر',
            style: TextStyle(color: _muted, fontSize: AppText.xs),
          ),
        ],
      ),
    );
  }

  Widget _fleetCard(List<VehicleCost> fleet) {
    num? value(VehicleCost x) => switch (_metric) {
      'repairs' => x.total,
      'fuel' => x.km >= 20 && x.fuelLiters > 0 ? x.fuelLiters / x.km * 100 : null,
      'perKm' => x.perKm,
      _ => x.all,
    };
    String fmt(num v) => _metric == 'fuel' ? '${v.toStringAsFixed(1)} ل' : '${money(v.round())} د';
    final list = [
      for (final x in fleet)
        if (value(x) != null) (x, value(x)!),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    final max = list.fold<num>(0, (a, r) => math.max(a, r.$2));
    final avg = list.isEmpty ? null : list.fold<num>(0, (a, r) => a + r.$2) / list.length;
    final rank = list.indexWhere((r) => r.$1.vehicleId == _v.id);
    Widget chip(String k, String t) => Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
        key: Key('vs-metric-$k'),
        label: Text(t),
        selected: _metric == k,
        onSelected: (_) => setState(() => _metric = k),
        selectedColor: _deep,
        labelStyle: TextStyle(color: _metric == k ? Colors.white : AppColors.deepText, fontWeight: FontWeight.w700),
        showCheckmark: false,
      ),
    );
    return _card(
      key: const Key('vs-fleet'),
      title: 'بەراورد لەگەڵ ئۆتۆمبێلەکانی تر',
      trailing: Text(_periodName, style: TextStyle(color: _muted, fontSize: AppText.sm)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                chip('all', 'کۆی خەرجی'),
                chip('repairs', 'چاکردنەوە'),
                chip('fuel', 'گاز بۆ ١٠٠ کم'),
                chip('perKm', 'دینار بۆ کم'),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (list.isEmpty)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 10),
              child: Text(
                'بۆ ئەم پێوەرە زانیاری نییە (بۆ گاز و کم دەبێت کیلۆمەتر تۆمار کرابێت)',
                textAlign: TextAlign.center,
                style: TextStyle(color: _muted),
              ),
            )
          else ...[
            Text(
              [
                if (rank >= 0)
                  'پلەی ${rank + 1} لە ${list.length} (یەکەم = زۆرترین)'
                else
                  'ئەم ئۆتۆمبێلە لەم پێوەرەدا نییە',
                if (avg != null) 'ناوەند: ${fmt(avg)}',
              ].join('  •  '),
              style: TextStyle(color: _muted, fontSize: AppText.sm),
            ),
            const SizedBox(height: 10),
            for (final (x, v) in list)
              Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
                decoration: BoxDecoration(
                  color: x.vehicleId == _v.id ? _gold.withValues(alpha: .14) : AppColors.wash,
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  border: x.vehicleId == _v.id ? Border.all(color: _gold, width: 1.4) : null,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            x.vehicleId == _v.id ? '${x.vehicle}  (ئەم ئۆتۆمبێلە)' : x.vehicle,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: x.vehicleId == _v.id ? FontWeight.w900 : FontWeight.w700,
                              fontSize: AppText.md,
                            ),
                          ),
                        ),
                        Text(fmt(v), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
                      ],
                    ),
                    const SizedBox(height: 5),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: max <= 0 ? 0 : (v / max).toDouble(),
                        minHeight: 6,
                        color: x.vehicleId == _v.id ? _gold : _repair.withValues(alpha: .55),
                        backgroundColor: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _monthTable(List<VehicleMonth> ys) {
    final last = _year == _now.year ? _now.month : 12;
    final rows = ys.take(last).toList().reversed.toList();
    if (rows.every((m) => m.total <= 0 && m.fuelLiters <= 0 && m.km <= 0)) {
      return _card(
        key: const Key('vs-months'),
        title: 'خشتەی مانگەکانی $_year',
        child: Padding(
          padding: EdgeInsets.symmetric(vertical: 18),
          child: Center(child: Text('ئەمساڵ هیچ مانگێک داتای نییە', style: TextStyle(color: _muted))),
        ),
      );
    }
    Widget cell(String t, {bool head = false, TextAlign a = TextAlign.center, Color? c}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 3),
      child: Text(
        t,
        textAlign: a,
        style: TextStyle(
          fontSize: head ? 11.5 : 13,
          color: c ?? (head ? _muted : null),
          fontWeight: head ? FontWeight.w800 : FontWeight.w600,
        ),
      ),
    );
    return _card(
      key: const Key('vs-months'),
      title: 'خشتەی مانگەکانی $_year',
      child: Table(
        columnWidths: const {0: FlexColumnWidth(1.5)},
        border: TableBorder(horizontalInside: BorderSide(color: _line)),
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        children: [
          TableRow(
            children: [
              cell('مانگ', head: true, a: TextAlign.start),
              cell('چاکردنەوە', head: true),
              cell('گاز (ل)', head: true),
              cell('کم', head: true),
              cell('ل/١٠٠', head: true),
            ],
          ),
          for (final m in rows)
            TableRow(
              decoration: BoxDecoration(color: !_yearMode && m.month == _month ? _gold.withValues(alpha: .12) : null),
              children: [
                for (final (i, t) in [
                  kuMonths[m.month - 1],
                  m.total > 0 ? money(m.total) : '-',
                  m.fuelLiters > 0 ? storeQty(m.fuelLiters) : '-',
                  m.km > 0 ? storeQty(m.km) : '-',
                  _num1(m.per100),
                ].indexed)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => _pickMonth(m.month),
                    child: cell(t, a: i == 0 ? TextAlign.start : TextAlign.center, c: i == 0 ? _deep : null),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ys = _years[_year];
    final c = _cur;
    final fleet = _fleet[_key];
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: _bg,
        appBar: AppBar(
          backgroundColor: _deep,
          foregroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          title: const Text('ئامار و بەراورد', style: TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: _error && c == null
            ? Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('نەتوانرا بار بکرێت', style: TextStyle(color: _muted)),
                    TextButton(onPressed: _load, child: const Text('دووبارە')),
                  ],
                ),
              )
            : ys == null || c == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: () async {
                  _years.clear();
                  _fleet.clear();
                  await _load();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _head(),
                            _periodBar(),
                            _summary(c, _prev),
                            _byKind(c),
                            _chart(ys),
                            _compare(c, _prev, _lastYear),
                            if (fleet != null) _fleetCard(fleet),
                            _monthTable(ys),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
      ),
    );
  }
}
