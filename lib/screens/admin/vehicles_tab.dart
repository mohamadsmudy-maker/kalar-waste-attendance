// lib/screens/admin/vehicles_tab.dart
//
// 🚛 سەیارەکان: کۆی مانگانەی گەشت، سووتەمەنی و چاککردنەوەی هەر سەیارەیەک.
//   ئەدمین: زیادکردن/گۆڕینی سەیارە و شۆفێر، تەواوکردنی چاککردنەوە و تێچوو.
//   چاودێر: تۆماری ڕۆژانە بۆ هەموو سەیارەکان. شۆفێر: تەنها سەیارەکەی خۆی.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../store/store_screen.dart';
import '../workshop/vehicle_stats_screen.dart' show vehicleCode;
import '../workshop/workshop_screen.dart';
import 'vehicle_profile_screen.dart';

String _money(num v) => AttendanceService.money(v);
String _num(num v) => v == v.roundToDouble() ? '${v.toInt()}' : v.toStringAsFixed(1);

class VehiclesTab extends StatefulWidget {
  const VehiclesTab({super.key, this.isAdmin = true, this.shifts = const [], this.preview, this.previewInfo});

  final bool isAdmin;
  final List<AttShift> shifts;
  final List<VehicleMonth>? preview;
  final List<VehicleInfo>? previewInfo;

  @override
  State<VehiclesTab> createState() => _VehiclesTabState();
}

class _VehiclesTabState extends State<VehiclesTab> with AutomaticKeepAliveClientMixin {
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  List<VehicleMonth>? _rows;
  Map<int, VehicleInfo> _info = const {};
  bool _error = false;
  String _q = '';
  String? _kind;

  /// all | docs | license | stopped | inactive
  String _status = 'all';

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _rows = widget.preview;
    if (widget.previewInfo != null) _info = {for (final x in widget.previewInfo!) x.id: x};
    if (_rows == null) _load();
  }

  Future<void> _load() async {
    if (widget.preview != null) return;
    setState(() {
      _error = false;
      _rows = null;
    });
    try {
      final r = await Future.wait<Object>([
        VehicleService.month(_month),
        widget.isAdmin ? VehicleService.overview().catchError((Object _) => <VehicleInfo>[]) : Future.value(<VehicleInfo>[]),
      ]);
      if (mounted) {
        setState(() {
          _rows = r[0] as List<VehicleMonth>;
          _info = {for (final x in r[1] as List<VehicleInfo>) x.id: x};
        });
      }
    } catch (e) {
      debugPrint('⚠️ vehicles: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  void _shiftMonth(int d) {
    setState(() => _month = DateTime(_month.year, _month.month + d));
    _load();
  }

  Future<void> _edit([Vehicle? v]) async {
    if (await showVehicleEditor(context, v)) await _load();
  }

  Future<void> _bulk() async {
    final ok = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const VehicleBulkAddScreen()));
    if (ok == true) await _load();
  }

  Future<void> _open(VehicleMonth m) async {
    final info = _info[m.vehicleId];
    if (widget.isAdmin && info != null) {
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => VehicleProfileScreen(info: info, shifts: widget.shifts),
      ));
      await _load();
      return;
    }
    final all = await VehicleService.vehicles().catchError((Object _) => <Vehicle>[]);
    final v = all.where((x) => x.id == m.vehicleId).firstOrNull;
    if (v == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VehicleScreen(vehicle: v, isAdmin: widget.isAdmin, shifts: widget.shifts, onEdit: widget.isAdmin ? () => _edit(v) : null),
    ));
    await _load();
  }

  bool _match(VehicleMonth r) {
    final i = _info[r.vehicleId];
    if (_kind != null && r.kind != _kind) return false;
    if (_q.isNotEmpty) {
      final hay = '${r.name} ${r.plate ?? ''} ${r.driver ?? ''} ${vehicleCode(r.vehicleId)} ${i?.model ?? ''}'.toLowerCase();
      if (!hay.contains(_q.toLowerCase())) return false;
    }
    return switch (_status) {
      'docs' => i?.docsWarning ?? false,
      'license' => i?.licenseWarning ?? false,
      'stopped' => i?.stopped ?? false,
      'inactive' => i != null && !i.active,
      _ => true,
    };
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rows = _rows;
    final ym = '${_month.month}/${_month.year}';
    num total(num Function(VehicleMonth) f) => rows == null ? 0 : rows.fold<num>(0, (a, r) => a + f(r));
    final infos = _info.values;
    final shown = rows?.where(_match).toList();
    final kinds = {for (final r in rows ?? const <VehicleMonth>[]) r.kind};
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: widget.isAdmin
          ? FloatingActionButton.extended(
              heroTag: 'vehicle-add',
              onPressed: () => _edit(),
              icon: const Icon(Icons.local_shipping_rounded),
              label: const Text('سەیارەی نوێ'),
            )
          : null,
      body: RefreshIndicator(
        onRefresh: _load,
        child: attStickyList(
          side: 14,
          topPad: 10,
          bottomPad: 96,
          top: [
            if (widget.isAdmin && widget.preview == null) ...[
              _sections(),
              const SizedBox(height: 12),
            ],
            // مانگ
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
                      const Icon(Icons.calendar_month_rounded, size: 18, color: AppColors.brand),
                      const SizedBox(width: 6),
                      Text('مانگی $ym', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                    ]),
                  ),
                ),
                IconButton(onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_left_rounded)),
              ]),
            ),
            const SizedBox(height: 10),
            if (rows != null && rows.isNotEmpty) ...[
              // کورتەی مانگ: ٤ خانە
              LayoutBuilder(builder: (context, c) {
                final cols = c.maxWidth >= 700 ? 4 : 2;
                final w = (c.maxWidth - 8 * (cols - 1)) / cols;
                final kpis = [
                  _kpi(Icons.route_rounded, AppColors.brand, 'گەشت', '${total((r) => r.trips)}'),
                  _kpi(Icons.local_gas_station_rounded, attBlue, 'سووتەمەنی', '${_num(total((r) => r.fuelLiters))} لیتر'),
                  _kpi(Icons.payments_rounded, attOrange, 'تێچووی سووتەمەنی', '${_money(total((r) => r.fuelCost))} د.'),
                  _kpi(Icons.build_rounded, AppColors.absent, 'تێچووی چاککردنەوە', '${_money(total((r) => r.repairCost))} د.'),
                ];
                return Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final k in kpis) SizedBox(width: w, height: 68, child: k),
                ]);
              }),
              if (widget.isAdmin && infos.isNotEmpty) ...[
                const SizedBox(height: 10),
                // 🚦 دۆخ: هەر کارتێک فلتەرە
                LayoutBuilder(builder: (context, c) {
                  final cols = c.maxWidth >= 700 ? 4 : 2;
                  final w = (c.maxWidth - 8 * (cols - 1)) / cols;
                  Widget tile(String key, IconData icon, String label, int n, Color color) => SizedBox(
                        width: w,
                        child: AttKpiTile(
                          key: Key('vstat-$key'),
                          icon: icon,
                          label: label,
                          count: n,
                          color: color,
                          selected: _status == key,
                          onTap: () => setState(() => _status = _status == key ? 'all' : key),
                        ),
                      );
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    tile('all', Icons.local_shipping_rounded, 'هەموو سەیارەکان', infos.where((x) => x.active).length, AppColors.brand),
                    tile('docs', Icons.event_busy_rounded, 'ساڵانە / بەڵگەنامە', infos.where((x) => x.docsWarning).length, AppColors.hiVis),
                    tile('license', Icons.badge_rounded, 'شۆفێر / مۆڵەت', infos.where((x) => x.licenseWarning).length, attBlue),
                    tile('stopped', Icons.car_repair_rounded, 'وەستاو', infos.where((x) => x.stopped).length, AppColors.absent),
                  ]);
                }),
              ],
            ],
          ],
          sticky: [
            Row(children: [
              Expanded(
                child: TextField(
                  key: const Key('vehicle-search'),
                  onChanged: (v) => setState(() => _q = v.trim()),
                  decoration: InputDecoration(
                    isDense: true,
                    filled: true,
                    fillColor: Colors.white,
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'گەڕان: ناو، تابلۆ، کۆد، شۆفێر…',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: const BorderSide(color: AppColors.line),
                    ),
                  ),
                ),
              ),
            ]),
            if (kinds.length > 1) ...[
              const SizedBox(height: 8),
              SizedBox(
                height: 38,
                child: ListView(scrollDirection: Axis.horizontal, children: [
                  for (final k in [null, ...kinds])
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 6),
                      child: ChoiceChip(
                        label: Text(k == null ? 'هەموو جۆرەکان' : (vehicleKinds[k] ?? k)),
                        selected: _kind == k,
                        onSelected: (_) => setState(() => _kind = k),
                      ),
                    ),
                ]),
              ),
            ],
          ],
          body: [
            if (_error)
              attErrorView('سەیارەکان بار نەکران', _load)
            else if (rows == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (rows.isEmpty)
              attEmptyView(Icons.local_shipping_outlined,
                  widget.isAdmin ? 'هیچ سەیارەیەک زیاد نەکراوە — «سەیارەی نوێ» یان «زیادکردن بە لیست»' : 'هیچ سەیارەیەک نییە')
            else ...[
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(4, 2, 4, 6),
                child: Text('${shown!.length} سەیارە',
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: AppColors.muted)),
              ),
              if (shown.isEmpty)
                attEmptyView(Icons.search_off_rounded, 'بەم فلتەرە هیچ سەیارەیەک نییە')
              else
                attCardGrid([for (final r in shown) _card(r)], minWidth: 440),
            ],
          ],
        ),
      ),
    );
  }

  /// مەخزەن، وەرشە و زیادکردن بە لیست — کارتی بچووک لە جیاتی ڕیزی گەورە
  Widget _sections() {
    final items = [
      (Icons.warehouse_rounded, AppColors.brandDeep, 'مەخزەن', 'گاز و کەرەستە',
          () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const StoreScreen(admin: true)))),
      (Icons.car_repair_rounded, const Color(0xFF2F4A5C), 'وەرشە', 'چاکردنەوەی ئۆتۆمبێل',
          () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const WorkshopScreen(admin: true)))),
      (Icons.playlist_add_rounded, const Color(0xFF6B4E16), 'زیادکردن بە لیست', 'کۆپی لە Excel', _bulk),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 600 ? 3 : 1;
      final w = (c.maxWidth - 10 * (cols - 1)) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, color, title, sub, onTap) in items)
          SizedBox(
            width: w,
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                key: Key('vsec-$title'),
                borderRadius: BorderRadius.circular(16),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(icon, color: AppColors.gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                        Text(sub, style: const TextStyle(color: Colors.white70, fontSize: 12)),
                      ]),
                    ),
                    const Icon(Icons.chevron_left_rounded, color: Colors.white70),
                  ]),
                ),
              ),
            ),
          ),
      ]);
    });
  }

  Widget _kpi(IconData icon, Color color, String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(11)),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value, style: const TextStyle(fontFamily: AppTheme.display, fontSize: 17, fontWeight: FontWeight.w900)),
              ),
            ]),
          ),
        ]),
      );

  Widget _card(VehicleMonth r) {
    final i = _info[r.vehicleId];
    Widget stat(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(8)),
          child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
        );
    final sub = [
      vehicleKinds[r.kind] ?? r.kind,
      if (i?.model != null) i!.model!,
      if (i?.year != null) '${i!.year}',
    ].join(' • ');
    return Material(
      key: ValueKey('vehicle-${r.vehicleId}'),
      color: i != null && !i.active ? const Color(0xFFF4F6F5) : Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.line)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _open(r),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Column(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: i?.stopped == true ? AppColors.absent : AppColors.asphalt,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(r.kind == 'loader' ? Icons.agriculture_rounded : Icons.local_shipping_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(height: 4),
              Text(vehicleCode(r.vehicleId),
                  textDirection: TextDirection.ltr,
                  style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: AppColors.muted)),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5))),
                  if (r.plate != null && r.plate!.isNotEmpty) ...[
                    const SizedBox(width: 8),
                    // ژمارەی ئۆتۆمبێل وەک تابلۆ
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: AppColors.ink.withValues(alpha: 0.5)),
                      ),
                      child: Text(r.plate!,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ),
                  ],
                ]),
                Text(sub, style: const TextStyle(fontSize: 12.5, color: AppColors.muted)),
                Row(children: [
                  Icon(Icons.person_rounded, size: 15, color: r.driver == null ? AppColors.hiVis : AppColors.muted),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(r.driver ?? 'بێ شۆفێر',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12.5, color: r.driver == null ? AppColors.hiVis : AppColors.ink)),
                  ),
                ]),
                if (i != null) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    const Text('ساڵانە:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    expiryBadge(i.annualUntil, empty: 'تۆمار نەکراوە', dense: true),
                    if (i.driverId != null) ...[
                      const Text('مۆڵەت:', style: TextStyle(fontSize: 11.5, color: AppColors.muted)),
                      expiryBadge(i.licenseDocs == 0 ? null : i.licenseUntil,
                          empty: i.licenseDocs == 0 ? 'تۆمار نەکراوە' : 'بێ کات', dense: true),
                    ],
                  ]),
                ],
                const SizedBox(height: 8),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  stat('${r.days} ڕۆژ'),
                  stat('${r.trips} گەشت'),
                  stat('${_num(r.fuelLiters)} لیتر • ${_money(r.fuelCost)} د.'),
                  if (r.repairCost > 0) stat('چاککردنەوە ${_money(r.repairCost)} د.'),
                ]),
                if (r.openRepairs > 0 || i?.stopped == true)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Row(children: [
                      const Icon(Icons.build_circle_rounded, size: 17, color: AppColors.hiVis),
                      const SizedBox(width: 4),
                      Text(
                          [
                            if (i?.stopped == true) 'وەستاوە لە وەرشە',
                            if (r.openRepairs > 0) '${r.openRepairs} چاککردنەوەی کراوە',
                          ].join(' • '),
                          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: AppColors.hiVis)),
                    ]),
                  ),
              ]),
            ),
            const Icon(Icons.chevron_left_rounded, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }
}

/// وردەکاری سەیارەیەک: تۆماری ڕۆژانە و چاککردنەوەکان
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key, required this.vehicle, this.isAdmin = false, this.shifts = const [], this.onEdit, this.embedded = false});

  final Vehicle vehicle;
  final bool isAdmin;
  final List<AttShift> shifts;
  final VoidCallback? onEdit;

  /// لەناو تابی کرێکار (بێ AppBar)
  final bool embedded;

  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  List<VehicleLog>? _logs;
  List<VehicleRepair> _repairs = const [];
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = await Future.wait<Object>([
        VehicleService.logs(widget.vehicle.id),
        VehicleService.repairs(vehicleId: widget.vehicle.id),
      ]);
      if (mounted) {
        setState(() {
          _logs = r[0] as List<VehicleLog>;
          _repairs = r[1] as List<VehicleRepair>;
        });
      }
    } catch (e) {
      debugPrint('⚠️ vehicle: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _addLog() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _LogDialog(vehicle: widget.vehicle, shifts: widget.shifts),
    );
    if (ok == true) await _load();
  }

  Future<void> _addRepair() async {
    final desc = TextEditingController();
    final cost = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('چاککردنەوە / کێشە'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: desc,
            maxLength: 500,
            maxLines: 3,
            minLines: 1,
            decoration: const InputDecoration(labelText: 'چی خراپ بووە؟ *'),
          ),
          TextField(
            controller: cost,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: 'تێچوو (دینار) — ئەگەر دەزانرێت'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تۆمارکردن')),
        ],
      ),
    );
    if (ok != true || desc.text.trim().length < 2) return;
    await _run(
      () => VehicleService.addRepair(
          vehicleId: widget.vehicle.id, description: desc.text, cost: num.tryParse(cost.text.replaceAll(',', ''))),
      'تۆمار کرا ✅',
    );
  }

  Future<void> _closeRepair(VehicleRepair r) async {
    final cost = TextEditingController(text: r.cost == null ? '' : '${r.cost!.toInt()}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('چاککرایەوە'),
        content: TextField(
          controller: cost,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(labelText: 'تێچووی کۆتایی (دینار)'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('پاشگەزبوونەوە')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('تەواو')),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() => VehicleService.closeRepair(r.id, cost: num.tryParse(cost.text.replaceAll(',', ''))), 'تەواو ✅');
  }

  Future<void> _run(Future<void> Function() f, String done) async {
    try {
      await f();
      if (mounted) attSnack(context, done);
      await _load();
    } catch (e) {
      debugPrint('⚠️ vehicle action: $e');
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    final logs = _logs;
    final body = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
        children: [
          Card(
            color: AppColors.asphalt,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: AppColors.hiVis, borderRadius: BorderRadius.circular(11)),
                  child: const Icon(Icons.local_shipping_rounded, color: Colors.white),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(v.name,
                        style: const TextStyle(
                            fontFamily: AppTheme.display, color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    Text(
                      [vehicleKinds[v.kind] ?? v.kind, if (v.plate?.isNotEmpty ?? false) v.plate!, if (v.driverName != null) v.driverName!]
                          .join(' • '),
                      style: const TextStyle(color: Color(0xB3FFFFFF)),
                    ),
                  ]),
                ),
              ]),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _addLog,
                icon: const Icon(Icons.local_gas_station_rounded),
                label: const Text('تۆماری ئەمڕۆ'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _addRepair,
                icon: const Icon(Icons.build_rounded),
                label: const Text('کێشە / چاککردنەوە'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          if (_error) attErrorView('بار نەکرا', _load),
          if (_repairs.isNotEmpty) ...[
            Text('چاککردنەوەکان', style: Theme.of(context).textTheme.titleMedium),
            for (final r in _repairs)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 3),
                child: ListTile(
                  leading: Icon(r.done ? Icons.check_circle_rounded : Icons.build_circle_rounded,
                      color: r.done ? AppColors.present : AppColors.hiVis),
                  title: Text(r.description),
                  subtitle: Text('${r.date.day}/${r.date.month}${r.by.isEmpty ? '' : ' • ${r.by}'}'
                      '${r.cost == null ? '' : ' • ${_money(r.cost!)}\u00A0د.'}'),
                  trailing: !r.done && widget.isAdmin
                      ? TextButton(onPressed: () => _closeRepair(r), child: const Text('چاککرایەوە'))
                      : Text(r.done ? 'چاککراوە' : 'کراوە',
                          style: TextStyle(
                              fontWeight: FontWeight.w700, color: r.done ? AppColors.present : AppColors.hiVis)),
                ),
              ),
            const SizedBox(height: 12),
          ],
          Text('تۆماری ڕۆژانە', style: Theme.of(context).textTheme.titleMedium),
          if (logs == null && !_error)
            const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
          else if (logs != null && logs.isEmpty)
            attEmptyView(Icons.local_gas_station_outlined, 'هێشتا هیچ تۆمارێک نییە')
          else
            for (final l in logs ?? const <VehicleLog>[])
              Card(
                margin: const EdgeInsets.symmetric(vertical: 3),
                child: ListTile(
                  title: Text('${l.date.day}/${l.date.month} — ${l.trips} گەشت',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text('${_num(l.fuelLiters)} لیتر • ${_money(l.fuelCost)}\u00A0د.'
                      '${l.odometer == null ? '' : ' • ${l.odometer} کم'}'
                      '${l.by.isEmpty ? '' : ' • ${l.by}'}'
                      '${l.note.isEmpty ? '' : '\n${l.note}'}'),
                  trailing: IconButton(
                    tooltip: 'سڕینەوە',
                    icon: const Icon(Icons.delete_outline_rounded),
                    onPressed: () => _run(() => VehicleService.deleteLog(l.id), 'سڕایەوە'),
                  ),
                ),
              ),
        ],
      ),
    );
    if (widget.embedded) return body;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(v.name),
          actions: [
            if (widget.onEdit != null)
              IconButton(
                tooltip: 'گۆڕین',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () async {
                  widget.onEdit!();
                },
              ),
          ],
        ),
        body: body,
      ),
    );
  }
}

class _LogDialog extends StatefulWidget {
  const _LogDialog({required this.vehicle, required this.shifts});

  final Vehicle vehicle;
  final List<AttShift> shifts;

  @override
  State<_LogDialog> createState() => _LogDialogState();
}

class _LogDialogState extends State<_LogDialog> {
  final _trips = TextEditingController();
  final _liters = TextEditingController();
  final _cost = TextEditingController();
  final _odo = TextEditingController();
  final _note = TextEditingController();
  DateTime _date = DateTime.now();
  String? _shift;
  bool _saving = false;

  num _p(TextEditingController c) => num.tryParse(c.text.replaceAll(',', '').trim()) ?? 0;

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await VehicleService.addLog(
        vehicleId: widget.vehicle.id,
        date: _date,
        shift: _shift,
        trips: _p(_trips).toInt(),
        fuelLiters: _p(_liters),
        fuelCost: _p(_cost),
        odometer: _odo.text.trim().isEmpty ? null : _p(_odo).toInt(),
        note: _note.text,
      );
      if (mounted) {
        attSnack(context, 'تۆمار کرا ✅');
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('⚠️ vehicle log: $e');
      if (mounted) attSnack(context, friendlyError(e, 'تۆمار نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final today = DateTime.now();
    Widget numField(TextEditingController c, String label) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label),
        );
    return AlertDialog(
      title: Text('تۆماری ${widget.vehicle.name}'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Wrap(spacing: 6, children: [
              for (var d = 0; d <= 3; d++)
                ChoiceChip(
                  label: Text(d == 0 ? 'ئەمڕۆ' : d == 1 ? 'دوێنێ' : '$d ڕۆژ پێش'),
                  selected: _date.day == today.subtract(Duration(days: d)).day,
                  onSelected: (_) => setState(() => _date = today.subtract(Duration(days: d))),
                ),
            ]),
            if (widget.shifts.isNotEmpty) ...[
              const SizedBox(height: 8),
              DropdownButtonFormField<String?>(
                initialValue: _shift,
                decoration: const InputDecoration(labelText: 'شەفت'),
                items: [
                  const DropdownMenuItem(value: null, child: Text('—')),
                  for (final s in widget.shifts) DropdownMenuItem(value: s.key, child: Text(s.name)),
                ],
                onChanged: (v) => setState(() => _shift = v),
              ),
            ],
            const SizedBox(height: 4),
            numField(_trips, 'ژمارەی گەشت (چوون بۆ زبڵدان)'),
            Row(children: [
              Expanded(child: numField(_liters, 'سووتەمەنی (لیتر)')),
              const SizedBox(width: 8),
              Expanded(child: numField(_cost, 'نرخی سووتەمەنی (دینار)')),
            ]),
            numField(_odo, 'عەداد (کم) — ئارەزوومەندانە'),
            TextField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'تێبینی')),
          ]),
        ),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('پاشگەزبوونەوە')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('تۆمارکردن')),
      ],
    );
  }
}

/// ✏️ زیادکردن/گۆڕینی سەیارە؛ true ئەگەر پاشەکەوت کرا
Future<bool> showVehicleEditor(BuildContext context, [Vehicle? v]) async =>
    await showDialog<bool>(context: context, builder: (_) => _VehicleDialog(vehicle: v)) == true;

class _VehicleDialog extends StatefulWidget {
  const _VehicleDialog({this.vehicle});

  final Vehicle? vehicle;

  @override
  State<_VehicleDialog> createState() => _VehicleDialogState();
}

class _VehicleDialogState extends State<_VehicleDialog> {
  late final _name = TextEditingController(text: widget.vehicle?.name ?? '');
  late final _plate = TextEditingController(text: widget.vehicle?.plate ?? '');
  late String _kind = widget.vehicle?.kind ?? 'compactor';
  late int? _driver = widget.vehicle?.driverId;
  late bool _active = widget.vehicle?.active ?? true;
  late final _model = TextEditingController(text: widget.vehicle?.model ?? '');
  late final _year = TextEditingController(text: widget.vehicle?.year?.toString() ?? '');
  late final _color = TextEditingController(text: widget.vehicle?.color ?? '');
  late final _chassis = TextEditingController(text: widget.vehicle?.chassis ?? '');
  late final _note = TextEditingController(text: widget.vehicle?.note ?? '');
  List<AttWorker> _drivers = const [];
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    AttendanceService.workers().then((w) {
      if (mounted) setState(() => _drivers = w.where((x) => x.job == 'driver' || x.id == _driver).toList());
    }).catchError((Object e) => debugPrint('⚠️ drivers: $e'));
  }

  Future<void> _save() async {
    if (_name.text.trim().isEmpty) {
      attSnack(context, 'ناوی سەیارە بنووسە', ok: false);
      return;
    }
    final y = int.tryParse(_year.text.trim());
    if (_year.text.trim().isNotEmpty && (y == null || y < 1950 || y > 2100)) {
      attSnack(context, 'ساڵی دروستکردن هەڵەیە', ok: false);
      return;
    }
    setState(() => _saving = true);
    try {
      await VehicleService.saveVehicle(
        id: widget.vehicle?.id,
        name: _name.text,
        plate: _plate.text,
        kind: _kind,
        driverId: _driver,
        active: _active,
        model: _model.text,
        year: int.tryParse(_year.text.trim()),
        color: _color.text,
        chassis: _chassis.text,
        note: _note.text,
      );
      if (mounted) {
        attSnack(context, 'پاشەکەوت کرا ✅');
        Navigator.pop(context, true);
      }
    } catch (e) {
      debugPrint('⚠️ save vehicle: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.vehicle == null ? 'سەیارەی نوێ' : 'گۆڕینی سەیارە'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: _name, decoration: const InputDecoration(labelText: 'ناو (بۆ نموونە کابیسە ٣) *')),
          const SizedBox(height: 8),
          TextField(controller: _plate, decoration: const InputDecoration(labelText: 'ژمارەی تابلۆ')),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(flex: 3, child: TextField(controller: _model, decoration: const InputDecoration(labelText: 'مۆدێل / کۆمپانیا'))),
            const SizedBox(width: 8),
            Expanded(
              flex: 2,
              child: TextField(
                controller: _year,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'ساڵی دروستکردن'),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _color, decoration: const InputDecoration(labelText: 'ڕەنگ'))),
            const SizedBox(width: 8),
            Expanded(child: TextField(controller: _chassis, decoration: const InputDecoration(labelText: 'ژمارەی شاسی'))),
          ]),
          const SizedBox(height: 8),
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'جۆر'),
            items: [for (final e in vehicleKinds.entries) DropdownMenuItem(value: e.key, child: Text(e.value))],
            onChanged: (v) => setState(() => _kind = v ?? 'compactor'),
          ),
          const SizedBox(height: 8),
          DropdownButtonFormField<int?>(
            key: ValueKey(_drivers.length),
            initialValue: _drivers.any((d) => d.id == _driver) ? _driver : null,
            decoration: const InputDecoration(labelText: 'شۆفێر (لە ئەپەکەی خۆیەوە تۆمار دەنووسێت)'),
            items: [
              const DropdownMenuItem(value: null, child: Text('—')),
              for (final d in _drivers) DropdownMenuItem(value: d.id, child: Text(d.name)),
            ],
            onChanged: (v) => setState(() => _driver = v),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('چالاکە'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
          TextField(controller: _note, maxLength: 300, decoration: const InputDecoration(labelText: 'تێبینی')),
        ])),
      ),
      actions: [
        TextButton(onPressed: _saving ? null : () => Navigator.pop(context, false), child: const Text('پاشگەزبوونەوە')),
        FilledButton(onPressed: _saving ? null : _save, child: const Text('پاشەکەوتکردن')),
      ],
    );
  }
}
