// lib/screens/admin/vehicles_tab.dart
//
// 🚛 سەیارەکان: کۆی مانگانەی گەشت، سووتەمەنی و چاککردنەوەی هەر سەیارەیەک.
//   ئەدمین: زیادکردن/گۆڕینی سەیارە و شۆفێر، تەواوکردنی چاککردنەوە و تێچوو.
//   چاودێر: تۆماری ڕۆژانە بۆ هەموو سەیارەکان. شۆفێر: تەنها سەیارەکەی خۆی.
import '../vehicle_swap_screen.dart';
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/ops_service.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import '../store/store_screen.dart';
import '../workshop/vehicle_stats_screen.dart' show vehicleCode;
import '../workshop/workshop_screen.dart';
import 'vehicle_profile_screen.dart';
import 'vehicle_zones_screen.dart';
import 'missing_streets_screen.dart';
import 'vehicle_coverage_screen.dart';
import '../../services/neighborhood_service.dart';
import '../../services/vehicle_zones.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/app_sheet.dart';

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
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: AppColors.line),
              ),
              child: Row(children: [
                IconButton(tooltip: 'پێشوو', onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
                Expanded(
                  child: Center(
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.calendar_month_rounded, size: 18, color: AppColors.brand),
                      const SizedBox(width: 6),
                      Text('مانگی $ym', style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                    ]),
                  ),
                ),
                IconButton(tooltip: 'دواتر', onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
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
                    fillColor: AppColors.surface,
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'گەڕان: ناو، تابلۆ، کۆد، شۆفێر…',
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      borderSide: BorderSide(color: AppColors.line),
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
                    style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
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
      (Icons.map_rounded, const Color(0xFF232838), 'گەڕەکی سەیارەکان', 'کام سەیارە لە کوێ کار دەکات',
          () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VehicleZonesScreen()))),
      (Icons.wrong_location_rounded, const Color(0xFF5A2430), 'کۆڵانە هەڵنەگیراوەکان', 'گەڕەک بە گەڕەک، بۆ ئەمڕۆ',
          () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MissingStreetsScreen()))),
      (Icons.car_crash_rounded, const Color(0xFF4B3F8F), 'گۆڕینی سەیارە', 'شۆفێر سەیارەیەکی تر بەکاردێنێت',
          () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VehicleSwapsScreen()))),
    ];
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1150 ? 5 : (c.maxWidth >= 900 ? 3 : (c.maxWidth >= 420 ? 2 : 1));
      final w = (c.maxWidth - 10 * (cols - 1)) / cols;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, color, title, sub, onTap) in items)
          SizedBox(
            width: w,
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: InkWell(
                key: Key('vsec-$title'),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  child: Row(children: [
                    Icon(icon, color: AppColors.gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                        Text(sub, style: const TextStyle(color: Colors.white70, fontSize: AppText.sm)),
                      ]),
                    ),
                    const Icon(Icons.chevron_right_rounded, color: Colors.white70),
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
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(icon, size: 19, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value, style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
              ),
            ]),
          ),
        ]),
      );

  Widget _card(VehicleMonth r) {
    final i = _info[r.vehicleId];
    Widget stat(String text) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Text(text, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
        );
    final sub = [
      vehicleKinds[r.kind] ?? r.kind,
      if (i?.model != null) i!.model!,
      if (i?.year != null) '${i!.year}',
    ].join(' • ');
    return Material(
      key: ValueKey('vehicle-${r.vehicleId}'),
      color: i != null && !i.active ? AppColors.wash : AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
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
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(r.kind == 'loader' ? Icons.agriculture_rounded : Icons.local_shipping_rounded,
                    color: Colors.white, size: 22),
              ),
              const SizedBox(height: 4),
              Text(vehicleCode(r.vehicleId),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(fontSize: AppText.tiny, fontWeight: FontWeight.w800, color: AppColors.muted)),
            ]),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(child: Text(r.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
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
                          style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, letterSpacing: 1)),
                    ),
                  ],
                ]),
                Text(sub, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                Row(children: [
                  Icon(Icons.person_rounded, size: 15, color: r.driver == null ? AppColors.hiVis : AppColors.muted),
                  const SizedBox(width: 3),
                  Flexible(
                    child: Text(r.driver ?? 'بێ شۆفێر',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.sm, color: r.driver == null ? AppColors.hiVis : AppColors.ink)),
                  ),
                ]),
                if (i != null) ...[
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    Text('ساڵانە:', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
                    expiryBadge(i.annualUntil, empty: 'تۆمار نەکراوە', dense: true),
                    if (i.driverId != null) ...[
                      Text('مۆڵەت:', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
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
                          style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.hiVis)),
                    ]),
                  ),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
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

  /// گازی ئەم مانگە لە مەخزەن (ڕاستەقینە)؛ تۆماری ڕۆژانە بەتەنها بەس نییە
  num _storeFuel = 0;
  bool _error = false;
  List<VehicleZone> _zones = const [];
  List<AttShift> _zShifts = const [];

  Future<void> _loadZones() async {
    try {
      final shifts = widget.shifts.isNotEmpty ? widget.shifts : await AttendanceService.shifts();
      final all = await VehicleZoneService.all();
      if (mounted) {
        setState(() {
          _zShifts = shifts;
          _zones = [for (final z in all) if (z.vehicleId == widget.vehicle.id) z];
        });
      }
    } catch (_) {}
  }

  Future<void> _editZones() async {
    final hoods = await NeighborhoodService.load();
    if (!mounted) return;
    final res = await showVehicleZoneEditor(context, vehicle: widget.vehicle, shifts: _zShifts, hoods: hoods, zones: _zones);
    if (res == null) return;
    try {
      for (final e in res.entries) {
        await VehicleZoneService.setVehicleShift(widget.vehicle.id, e.key, e.value);
      }
      if (mounted) attSnack(context, 'گەڕەکەکان پاشەکەوت کران');
    } catch (_) {
      if (mounted) attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
    }
    await _loadZones();
  }

  Widget _zonesCard() {
    final c = Color(vehicleZoneColor(widget.vehicle.id));
    String sn(AttShift s) => s.name.replaceFirst('شەفتی ', '');
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: const Color(0xFF232838),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 10, offset: Offset(0, 4))],
      ),
      child: InkWell(
        key: const Key('vzones-open'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(
            builder: (_) => VehicleZonesScreen(isAdmin: widget.isAdmin, focusVehicleId: widget.vehicle.id))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: const Icon(Icons.map_rounded, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('گەڕەکی کار', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                const SizedBox(height: 4),
                if (_zones.isEmpty)
                  Text(widget.isAdmin ? 'دیاری نەکراوە — ✎ دابگرە بۆ دیاریکردن' : 'دیاری نەکراوە',
                      style: const TextStyle(color: Color(0xFFFFB74D), fontSize: AppText.sm))
                else
                  for (final s in _zShifts)
                    if (_zones.any((z) => z.shift == s.key))
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text.rich(
                          TextSpan(children: [
                            TextSpan(text: '${sn(s)}: ', style: TextStyle(color: c, fontWeight: FontWeight.w900)),
                            TextSpan(text: [for (final z in _zones) if (z.shift == s.key) z.hood].join('، ')),
                          ]),
                          style: const TextStyle(color: Color(0xFFB9C0D4), fontSize: AppText.sm, height: 1.4),
                        ),
                      ),
              ]),
            ),
            IconButton(
              key: const Key('vzones-route'),
              tooltip: 'ڕێڕەوی کۆڵانەکان',
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => VehicleCoverageScreen(vehicle: widget.vehicle))),
              icon: const Icon(Icons.alt_route_rounded, color: Color(0xFF9DB4FF)),
            ),
            if (widget.isAdmin)
              IconButton(
                key: const Key('vzones-edit'),
                tooltip: 'دیاریکردنی گەڕەک',
                onPressed: _editZones,
                icon: const Icon(Icons.edit_location_alt_rounded, color: Color(0xFF7FD8B0)),
              ),
            const Padding(
              padding: EdgeInsets.only(top: 10),
              child: Icon(Icons.chevron_right_rounded, color: Color(0xFFB9C0D4)),
            ),
          ]),
        ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _load();
    _loadZones();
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
      final f = await VehicleService.storeFuelMonth(widget.vehicle.id).catchError((Object _) => 0 as num);
      if (mounted) setState(() => _storeFuel = f);
    } catch (e) {
      debugPrint('⚠️ vehicle: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _addLog() async {
    final ok = await showAttSheet<bool>(context, (_) => _LogDialog(vehicle: widget.vehicle, shifts: widget.shifts));
    if (ok == true) await _load();
  }

  Future<void> _addRepair() async {
    final r = await showAttSheet<(String, num?)>(context, (_) => _RepairSheet(vehicle: widget.vehicle));
    if (r == null) return;
    await _run(
      () => VehicleService.addRepair(vehicleId: widget.vehicle.id, description: r.$1, cost: r.$2),
      'تۆمار کرا ✅',
    );
  }

  Future<void> _closeRepair(VehicleRepair r) async {
    final cost = await showAttSheet<num?>(context, (_) => _CloseRepairSheet(repair: r));
    if (cost == null) return;
    await _run(() => VehicleService.closeRepair(r.id, cost: cost < 0 ? null : cost), 'تەواو ✅');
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

  Widget _repairCard(VehicleRepair r) {
    final col = r.done ? AppColors.present : AppColors.hiVis;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: r.done ? AppColors.line : col.withValues(alpha: .45)),
      ),
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 5,
            decoration: BoxDecoration(
              color: col,
              borderRadius: const BorderRadiusDirectional.horizontal(start: Radius.circular(AppRadius.lg)),
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Expanded(
                    child: Text(r.description, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                  ),
                  _Pill(r.done ? 'چاککراوە' : 'کراوە', col),
                ]),
                const SizedBox(height: 6),
                Wrap(spacing: 12, runSpacing: 4, children: [
                  _Meta(Icons.event_rounded, '${r.date.day}/${r.date.month}/${r.date.year}'),
                  if (r.by.isNotEmpty) _Meta(Icons.person_outline_rounded, r.by),
                  if (r.cost != null) _Meta(Icons.payments_outlined, '${_money(r.cost!)} د.'),
                ]),
                if (!r.done && widget.isAdmin) ...[
                  const SizedBox(height: 8),
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: FilledButton.tonalIcon(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.present.withValues(alpha: .12),
                        foregroundColor: AppColors.present,
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => _closeRepair(r),
                      icon: const Icon(Icons.check_rounded, size: 18),
                      label: const Text('چاککرایەوە', style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ),
                ],
              ]),
            ),
          ),
        ]),
      ),
    );
  }

  Widget _logCard(VehicleLog l) {
    const days = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 6, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(children: [
        Container(
          width: 52,
          padding: const EdgeInsets.symmetric(vertical: 6),
          decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Column(children: [
            Text('${l.date.day}',
                style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.brand, height: 1.1)),
            Text('${l.date.month}/${l.date.year % 100}', style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
          ]),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(days[l.date.weekday - 1], style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            const SizedBox(height: 4),
            Wrap(spacing: 6, runSpacing: 6, children: [
              _Stat(Icons.alt_route_rounded, '${l.trips} گەشت', AppColors.brand),
              _Stat(Icons.local_gas_station_rounded, '${_num(l.fuelLiters)} لیتر', AppColors.fuel),
              if (l.fuelCost > 0) _Stat(Icons.payments_outlined, '${_money(l.fuelCost)} د.', const Color(0xFF6A5ACD)),
              if (l.odometer != null) _Stat(Icons.speed_rounded, '${l.odometer} کم', attBlue),
            ]),
            if (l.note.isNotEmpty || l.by.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text([if (l.by.isNotEmpty) l.by, if (l.note.isNotEmpty) l.note].join(' • '),
                  style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            ],
          ]),
        ),
        IconButton(
          tooltip: 'سڕینەوە',
          icon: Icon(Icons.delete_outline_rounded, color: AppColors.muted),
          onPressed: () async {
            final yes = await showDialog<bool>(
              context: context,
              builder: (c) => AttAlert(
                title: const Text('سڕینەوەی تۆمار'),
                content: Text('تۆماری ${l.date.day}/${l.date.month} بسڕدرێتەوە؟'),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
                  FilledButton(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
                    onPressed: () => Navigator.pop(c, true),
                    child: const Text('سڕینەوە'),
                  ),
                ],
              ),
            );
            if (yes == true) await _run(() => VehicleService.deleteLog(l.id), 'سڕایەوە');
          },
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final v = widget.vehicle;
    final logs = _logs;
    final now = DateTime.now();
    final month = (logs ?? const <VehicleLog>[]).where((l) => l.date.year == now.year && l.date.month == now.month);
    final mTrips = month.fold<int>(0, (a, l) => a + l.trips);
    final logLiters = month.fold<num>(0, (a, l) => a + l.fuelLiters);
    final mLiters = _storeFuel > logLiters ? _storeFuel : logLiters;
    final open = _repairs.where((r) => !r.done).length;
    final body = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 40),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _VehicleHero(
                  vehicle: v,
                  stats: [
                    ('$mTrips', 'گەشتی ئەم مانگە', Icons.alt_route_rounded),
                    ('${_num(mLiters)} ل', 'سووتەمەنی ئەم مانگە', Icons.local_gas_station_rounded),
                    ('$open', 'چاککردنەوەی کراوە', Icons.build_circle_rounded),
                  ],
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: _ActionTile(
                      key: const Key('vlog-add'),
                      icon: Icons.local_gas_station_rounded,
                      title: 'تۆماری ئەمڕۆ',
                      sub: 'گەشت، سووتەمەنی، عەداد',
                      color: AppColors.brand,
                      filled: true,
                      onTap: _addLog,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ActionTile(
                      key: const Key('vrepair-add'),
                      icon: Icons.build_rounded,
                      title: 'کێشە / چاککردنەوە',
                      sub: 'چی خراپ بووە و تێچوو',
                      color: AppColors.hiVis,
                      onTap: _addRepair,
                    ),
                  ),
                ]),
                const SizedBox(height: 12),
                if (!widget.isAdmin) MySwapCard(vehicleId: widget.vehicle.id),
                _zonesCard(),
                if (!widget.isAdmin && _zones.isNotEmpty) ...[
                  FilledButton.icon(
                    key: const Key('vzones-mine'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFD64550),
                      minimumSize: const Size.fromHeight(56),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => VehicleCoverageScreen(vehicle: widget.vehicle, isAdmin: false))),
                    icon: const Icon(Icons.wrong_location_rounded),
                    label: const Text('کۆڵانە ماوەکانی ئەمڕۆ', style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                  ),
                  const SizedBox(height: 16),
                ],
                if (_error) attErrorView('بار نەکرا', _load),
                if (_repairs.isNotEmpty) ...[
                  _VTitle(Icons.build_circle_rounded, 'چاککردنەوەکان', '${_repairs.length}'),
                  for (final r in _repairs) _repairCard(r),
                  const SizedBox(height: 14),
                ],
                _VTitle(Icons.receipt_long_rounded, 'تۆماری ڕۆژانە', logs == null ? null : '${logs.length}'),
                if (logs == null && !_error)
                  const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                else if (logs != null && logs.isEmpty)
                  _EmptyCard(
                    icon: Icons.local_gas_station_outlined,
                    text: 'هێشتا هیچ تۆمارێک نییە',
                    sub: '«تۆماری ئەمڕۆ» دابگرە بۆ نووسینی گەشت و سووتەمەنی.',
                  )
                else
                  for (final l in logs ?? const <VehicleLog>[]) _logCard(l),
              ]),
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
    bool sameDay(DateTime d) => d.year == _date.year && d.month == _date.month && d.day == _date.day;
    return AttSheetFrame(
      title: 'تۆماری ${widget.vehicle.name}',
      subtitle: 'گەشت، سووتەمەنی و عەدادی ڕۆژێک',
      accent: AppColors.brand,
      icon: Icons.local_gas_station_rounded,
      button: attSheetButton(
        key: const Key('vlog-save'),
        label: 'تۆمارکردن',
        icon: Icons.check_rounded,
        color: AppColors.brand,
        onPressed: _saving ? null : _save,
      ),
      children: [
        AttSheetFrame.label('ڕۆژ'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (var d = 0; d <= 3; d++)
            ChoiceChip(
              label: Text(d == 0 ? 'ئەمڕۆ' : d == 1 ? 'دوێنێ' : '$d ڕۆژ پێش'),
              selected: sameDay(today.subtract(Duration(days: d))),
              onSelected: (_) => setState(() => _date = today.subtract(Duration(days: d))),
            ),
        ]),
        if (widget.shifts.isNotEmpty) ...[
          AttSheetFrame.label('شەفت', trailing: Text('ئارەزوومەندانە', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted))),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final sh in widget.shifts)
              ChoiceChip(
                label: Text(sh.name),
                selected: _shift == sh.key,
                onSelected: (on) => setState(() => _shift = on ? sh.key : null),
              ),
          ]),
        ],
        AttSheetFrame.label('کار'),
        VNumField(controller: _trips, label: 'ژمارەی گەشت', hint: 'چوون بۆ زبڵدان', icon: Icons.alt_route_rounded, suffix: 'گەشت',
            decimal: false, quick: const [1, 2, 3, 4]),
        AttSheetFrame.label('سووتەمەنی'),
        Row(children: [
          Expanded(
            child: VNumField(
                controller: _liters, label: 'لیتر', icon: Icons.local_gas_station_rounded, suffix: 'ل', color: AppColors.fuel),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: VNumField(controller: _cost, label: 'نرخ', icon: Icons.payments_outlined, suffix: 'د.', color: const Color(0xFF6A5ACD)),
          ),
        ]),
        const SizedBox(height: 10),
        VNumField(controller: _odo, label: 'عەداد (کیلۆمەتر)', hint: 'ئارەزوومەندانە', icon: Icons.speed_rounded, suffix: 'کم',
            decimal: false, color: attBlue),
        AttSheetFrame.label('تێبینی'),
        TextField(
          controller: _note,
          maxLength: 300,
          minLines: 1,
          maxLines: 3,
          decoration: InputDecoration(
            hintText: 'هەر شتێکی تر…',
            filled: true,
            fillColor: AttSheetFrame.soft,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
          ),
        ),
      ],
    );
  }
}

/// 🔧 کێشە / چاککردنەوەی نوێ → (وەسف، تێچوو)
class _RepairSheet extends StatefulWidget {
  const _RepairSheet({required this.vehicle});

  final Vehicle vehicle;

  @override
  State<_RepairSheet> createState() => _RepairSheetState();
}

class _RepairSheetState extends State<_RepairSheet> {
  final _desc = TextEditingController();
  final _cost = TextEditingController();
  static const _quick = [
    ('تایە', Icons.tire_repair_rounded),
    ('بریک', Icons.do_not_step_rounded),
    ('ماتۆڕ', Icons.settings_rounded),
    ('کارەبا', Icons.electrical_services_rounded),
    ('پاتری', Icons.battery_alert_rounded),
    ('هایدرۆلیک', Icons.water_drop_rounded),
    ('زەیت', Icons.oil_barrel_rounded),
  ];

  @override
  void dispose() {
    _desc.dispose();
    _cost.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ok = _desc.text.trim().length >= 2;
    return AttSheetFrame(
      title: 'کێشە / چاککردنەوە',
      subtitle: widget.vehicle.name,
      accent: AppColors.hiVis,
      icon: Icons.build_rounded,
      button: attSheetButton(
        key: const Key('vrepair-save'),
        label: ok ? 'تۆمارکردن' : 'بنووسە چی خراپ بووە',
        icon: Icons.check_rounded,
        color: AppColors.hiVis,
        onPressed: ok
            ? () => Navigator.pop(context, (_desc.text.trim(), num.tryParse(_cost.text.replaceAll(',', '').trim())))
            : null,
      ),
      children: [
        AttSheetFrame.label('چی خراپ بووە؟'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final q in _quick)
            ActionChip(
              avatar: Icon(q.$2, size: 18, color: AppColors.hiVis),
              label: Text(q.$1),
              onPressed: () => setState(() {
                final t = _desc.text.trim();
                _desc.text = t.isEmpty ? q.$1 : (t.contains(q.$1) ? t : '$t، ${q.$1}');
              }),
            ),
        ]),
        const SizedBox(height: 10),
        TextField(
          key: const Key('vrepair-desc'),
          controller: _desc,
          maxLength: 500,
          minLines: 2,
          maxLines: 4,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            hintText: 'بۆ نموونە: تایەی پێشەوەی لای ڕاست تەقیوە',
            filled: true,
            fillColor: AttSheetFrame.soft,
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
          ),
        ),
        AttSheetFrame.label('تێچوو', trailing: Text('ئەگەر دەزانرێت', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted))),
        VNumField(controller: _cost, label: 'دینار', icon: Icons.payments_outlined, suffix: 'د.', color: const Color(0xFF6A5ACD)),
        const SizedBox(height: 12),
        AttSheetFrame.info('دواتر لە وەرشە کاتێک چاک کرایەوە، تێچووی کۆتایی دەنووسرێت.'),
      ],
    );
  }
}

/// ✅ چاککرایەوە → تێچووی کۆتایی (−1 = نەزانراو)
class _CloseRepairSheet extends StatefulWidget {
  const _CloseRepairSheet({required this.repair});

  final VehicleRepair repair;

  @override
  State<_CloseRepairSheet> createState() => _CloseRepairSheetState();
}

class _CloseRepairSheetState extends State<_CloseRepairSheet> {
  late final _cost = TextEditingController(text: widget.repair.cost == null ? '' : '${widget.repair.cost!.toInt()}');

  @override
  void dispose() {
    _cost.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AttSheetFrame(
        title: 'چاککرایەوە',
        subtitle: widget.repair.description,
        accent: AppColors.present,
        icon: Icons.check_circle_rounded,
        button: attSheetButton(
          key: const Key('vrepair-close'),
          label: 'تەواو بوو',
          icon: Icons.check_rounded,
          color: AppColors.present,
          onPressed: () => Navigator.pop(context, num.tryParse(_cost.text.replaceAll(',', '').trim()) ?? -1),
        ),
        children: [
          AttSheetFrame.label('تێچووی کۆتایی'),
          VNumField(controller: _cost, label: 'دینار', icon: Icons.payments_outlined, suffix: 'د.', color: AppColors.present),
          const SizedBox(height: 12),
          AttSheetFrame.info('ئەگەر تێچوو نازانرێت بەتاڵی بهێڵەوە.', color: AppColors.present),
        ],
      );
}

/// خانەی ژمارە بە ئایکۆن، یەکە و دوگمەی خێرا
class VNumField extends StatelessWidget {
  const VNumField({
    super.key,
    required this.controller,
    required this.label,
    required this.icon,
    this.suffix,
    this.hint,
    this._color,
    this.decimal = true,
    this.quick = const [],
  });

  final TextEditingController controller;
  final String label;
  final IconData icon;
  final String? suffix;
  final String? hint;
  final Color? _color;
  Color get color => _color ?? AppColors.brand;
  final bool decimal;
  final List<int> quick;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TextField(
          controller: controller,
          keyboardType: TextInputType.numberWithOptions(decimal: decimal),
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          style: const TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w800),
          decoration: InputDecoration(
            labelText: label,
            hintText: hint,
            prefixIcon: Icon(icon, color: color),
            suffixText: suffix,
            filled: true,
            fillColor: color.withValues(alpha: .06),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
            focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: color, width: 1.6)),
          ),
        ),
        if (quick.isNotEmpty) ...[
          const SizedBox(height: 8),
          Wrap(spacing: 6, children: [
            for (final q in quick)
              ActionChip(
                label: Text('$q', style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                onPressed: () => controller.text = '$q',
              ),
          ]),
        ],
      ]);
}

class _VehicleHero extends StatelessWidget {
  const _VehicleHero({required this.vehicle, required this.stats});

  final Vehicle vehicle;
  final List<(String, String, IconData)> stats;

  @override
  Widget build(BuildContext context) {
    final v = vehicle;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
            colors: [AppColors.brandDeep, AppColors.emblemMid], begin: Alignment.topRight, end: Alignment.bottomLeft),
        borderRadius: BorderRadius.circular(AppRadius.xl),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.lg)),
            child: const Icon(Icons.local_shipping_rounded, color: AppColors.gold, size: 28),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(v.name, style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
              Text(
                [vehicleKinds[v.kind] ?? v.kind, if (v.plate?.isNotEmpty ?? false) v.plate!].join(' • '),
                style: const TextStyle(color: Colors.white70, fontSize: AppText.sm),
              ),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.xl)),
            child: Text(vehicleCode(v.id),
                style: const TextStyle(color: AppColors.gold, fontWeight: FontWeight.w900, letterSpacing: .5)),
          ),
        ]),
        if (v.driverName != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            const Icon(Icons.person_rounded, color: Colors.white60, size: 18),
            const SizedBox(width: 6),
            Text(v.driverName!, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ]),
        ],
        const SizedBox(height: 14),
        Row(children: [
          for (var k = 0; k < stats.length; k++) ...[
            if (k > 0) const SizedBox(width: 8),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(stats[k].$3, color: AppColors.gold, size: 18),
                  const SizedBox(height: 4),
                  Text(stats[k].$1, style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                  Text(stats[k].$2,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white60, fontSize: AppText.xs)),
                ]),
              ),
            ),
          ],
        ]),
      ]),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
    super.key,
    required this.icon,
    required this.title,
    required this.sub,
    required this.color,
    required this.onTap,
    this.filled = false,
  });

  final IconData icon;
  final String title;
  final String sub;
  final Color color;
  final VoidCallback onTap;
  final bool filled;

  @override
  Widget build(BuildContext context) => Material(
        color: filled ? color : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: filled ? null : Border.all(color: color.withValues(alpha: .5)),
            ),
            child: Row(children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: filled ? Colors.white.withValues(alpha: .16) : color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(icon, color: filled ? Colors.white : color),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w900, color: filled ? Colors.white : AppColors.ink)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.xs, color: filled ? Colors.white70 : AppColors.muted)),
                ]),
              ),
            ]),
          ),
        ),
      );
}

class _VTitle extends StatelessWidget {
  const _VTitle(this.icon, this.text, this.count);

  final IconData icon;
  final String text;
  final String? count;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(4, 0, 4, 8),
        child: Row(children: [
          Icon(icon, size: 19, color: AppColors.brand),
          const SizedBox(width: 6),
          Text(text, style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
          if (count != null) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 1),
              decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text(count!, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.brand)),
            ),
          ],
        ]),
      );
}

class _EmptyCard extends StatelessWidget {
  const _EmptyCard({required this.icon, required this.text, required this.sub});

  final IconData icon;
  final String text;
  final String sub;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        child: Column(children: [
          Icon(icon, size: 44, color: AppColors.outlineStrong),
          const SizedBox(height: 8),
          Text(text, style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(height: 2),
          Text(sub, textAlign: TextAlign.center, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        ]),
      );
}

class _Pill extends StatelessWidget {
  const _Pill(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color)),
      );
}

class _Meta extends StatelessWidget {
  const _Meta(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: AppColors.muted),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
      ]);
}

class _Stat extends StatelessWidget {
  const _Stat(this.icon, this.text, this.color);

  final IconData icon;
  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: .08), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color)),
        ]),
      );
}

/// ✏️ زیادکردن/گۆڕینی سەیارە؛ true ئەگەر پاشەکەوت کرا
Future<bool> showVehicleEditor(BuildContext context, [Vehicle? v]) async =>
    await showAttSheet<bool>(context, (_) => _VehicleDialog(vehicle: v)) == true;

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

  InputDecoration _dec(String label, IconData icon, {String? hint}) => InputDecoration(
        labelText: label,
        hintText: hint,
        prefixIcon: Icon(icon, color: AppColors.brand),
        filled: true,
        fillColor: AttSheetFrame.soft,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
        focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide(color: AppColors.brand, width: 1.6)),
      );

  static const _kindIcons = {
    'compactor': Icons.local_shipping_rounded,
    'truck': Icons.fire_truck_rounded,
    'loader': Icons.agriculture_rounded,
    'tanker': Icons.water_drop_rounded,
    'other': Icons.directions_car_rounded,
  };

  Future<void> _pickDriver() async {
    final r = await showAppSheet<int>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => _DriverPicker(drivers: _drivers, selected: _driver),
    );
    if (r != null) setState(() => _driver = r == 0 ? null : r);
  }

  @override
  Widget build(BuildContext context) {
    final d = _drivers.where((x) => x.id == _driver).firstOrNull;
    return AttSheetFrame(
      title: widget.vehicle == null ? 'سەیارەی نوێ' : 'گۆڕینی ${widget.vehicle!.name}',
      subtitle: widget.vehicle == null ? 'زانیاری سەیارە و شۆفێرەکەی' : '${vehicleCode(widget.vehicle!.id)} • ${vehicleKinds[_kind] ?? _kind}',
      accent: AppColors.brand,
      icon: _kindIcons[_kind] ?? Icons.local_shipping_rounded,
      button: attSheetButton(
        key: const Key('vehicle-save'),
        label: widget.vehicle == null ? 'زیادکردنی سەیارە' : 'پاشەکەوتکردن',
        icon: Icons.check_rounded,
        color: AppColors.brand,
        onPressed: _saving ? null : _save,
      ),
      children: [
        AttSheetFrame.label('جۆر'),
        LayoutBuilder(builder: (context, cs) {
          final w = (cs.maxWidth - 16) / 3;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in vehicleKinds.entries)
              SizedBox(
                width: w,
                child: _KindTile(
                  icon: _kindIcons[e.key] ?? Icons.local_shipping_rounded,
                  label: e.value,
                  selected: _kind == e.key,
                  onTap: () => setState(() => _kind = e.key),
                ),
              ),
          ]);
        }),
        AttSheetFrame.label('ناسنامە'),
        TextField(controller: _name, decoration: _dec('ناو / کۆد *', Icons.tag_rounded, hint: 'بۆ نموونە 225 یان کابیسە ٣')),
        const SizedBox(height: 10),
        TextField(
          controller: _plate,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.right,
          decoration: _dec('ژمارەی تابلۆ', Icons.pin_rounded, hint: '12345 کەلار'),
        ),
        AttSheetFrame.label('تایبەتمەندی'),
        Row(children: [
          Expanded(flex: 3, child: TextField(controller: _model, decoration: _dec('مۆدێل / کۆمپانیا', Icons.factory_rounded))),
          const SizedBox(width: 10),
          Expanded(
            flex: 2,
            child: TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              decoration: _dec('ساڵ', Icons.calendar_today_rounded),
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: TextField(controller: _color, decoration: _dec('ڕەنگ', Icons.palette_outlined))),
          const SizedBox(width: 10),
          Expanded(child: TextField(controller: _chassis, decoration: _dec('ژمارەی شاسی', Icons.qr_code_rounded))),
        ]),
        AttSheetFrame.label('شۆفێر'),
        Material(
          color: AttSheetFrame.soft,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            key: const Key('vehicle-driver'),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: _pickDriver,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                CircleAvatar(
                  backgroundColor: d == null ? Colors.black12 : AppColors.mint,
                  child: d == null
                      ? Icon(Icons.person_add_alt_1_rounded, color: AppColors.muted)
                      : Text(d.name.characters.first,
                          style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(d?.name ?? 'شۆفێر هەڵبژێرە', style: const TextStyle(fontWeight: FontWeight.w800)),
                    Text(d == null ? 'شۆفێر لە ئەپەکەی خۆیەوە تۆماری ڕۆژانە دەنووسێت' : (d.phone.isEmpty ? 'شۆفێر' : d.phone),
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                  ]),
                ),
                Icon(Icons.chevron_right_rounded, color: AppColors.muted),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          decoration: BoxDecoration(
            color: (_active ? AppColors.present : AppColors.absent).withValues(alpha: .07),
            borderRadius: BorderRadius.circular(AppRadius.lg),
          ),
          child: SwitchListTile(
            secondary: Icon(_active ? Icons.check_circle_rounded : Icons.pause_circle_rounded,
                color: _active ? AppColors.present : AppColors.absent),
            title: Text(_active ? 'چالاکە' : 'ناچالاکە', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: const Text('سەیارەی ناچالاک لە لیست و ڕاپۆرتەکاندا ناژمێردرێت', style: TextStyle(fontSize: AppText.sm)),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
        ),
        AttSheetFrame.label('تێبینی'),
        TextField(controller: _note, maxLength: 300, minLines: 1, maxLines: 3, decoration: _dec('تێبینی', Icons.notes_rounded)),
      ],
    );
  }
}

class _KindTile extends StatelessWidget {
  const _KindTile({required this.icon, required this.label, required this.selected, required this.onTap});

  final IconData icon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: selected ? AppColors.brand : AttSheetFrame.soft,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(children: [
              Icon(icon, color: selected ? AppColors.gold : AppColors.brand),
              const SizedBox(height: 4),
              Text(label,
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: selected ? Colors.white : AppColors.ink)),
            ]),
          ),
        ),
      );
}

/// هەڵبژاردنی شۆفێر بە گەڕان؛ 0 = بێ شۆفێر
class _DriverPicker extends StatefulWidget {
  const _DriverPicker({required this.drivers, this.selected});

  final List<AttWorker> drivers;
  final int? selected;

  @override
  State<_DriverPicker> createState() => _DriverPickerState();
}

class _DriverPickerState extends State<_DriverPicker> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final shown = widget.drivers.where((d) => q.isEmpty || d.name.contains(q) || d.phone.contains(q)).toList()
      ..sort((a, b) => a.name.compareTo(b.name));
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
        height: MediaQuery.sizeOf(context).height * .75,
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: true,
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                  hintText: 'گەڕان بە ناو یان ژمارە…', prefixIcon: Icon(Icons.search_rounded), isDense: true),
            ),
          ),
          ListTile(
            leading: CircleAvatar(backgroundColor: AppColors.line, child: Icon(Icons.person_off_rounded, color: AppColors.muted)),
            title: const Text('بێ شۆفێر', style: TextStyle(fontWeight: FontWeight.w800)),
            trailing: widget.selected == null ? Icon(Icons.check_rounded, color: AppColors.brand) : null,
            onTap: () => Navigator.pop(context, 0),
          ),
          const Divider(height: 1),
          Expanded(
            child: ListView.builder(
              itemCount: shown.length,
              itemBuilder: (_, i) {
                final d = shown[i];
                return ListTile(
                  leading: CircleAvatar(
                    backgroundColor: AppColors.mint,
                    child: Text(d.name.characters.first,
                        style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.brand)),
                  ),
                  title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800)),
                  subtitle: d.phone.isEmpty ? null : Text(d.phone, textDirection: TextDirection.ltr, textAlign: TextAlign.right),
                  trailing: widget.selected == d.id ? Icon(Icons.check_rounded, color: AppColors.brand) : null,
                  onTap: () => Navigator.pop(context, d.id),
                );
              },
            ),
          ),
        ]),
      ),
    );
  }
}
