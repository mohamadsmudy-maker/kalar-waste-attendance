// lib/screens/admin/vehicle_coverage_screen.dart
//
// 🛣️ ڕێڕەوی سەیارە کۆڵان بە کۆڵان: لە گەڕەکەکانی خۆیدا بە کام کۆڵاندا ڕۆیشتووە (سەوز)
// و بە کامدا نەڕۆیشتووە (سوور). ڕێڕەوەکە لە GPS ـی مۆبایلی شۆفێرەکەوە دێت.
import '../../theme.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/street_coverage.dart';
import '../../services/vehicle_zones.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show kalarCenter, mapWithNotice, osmTiles, pickMapStyle, mapStyle, mapStyleIcon, MapStyle;
import '../../widgets/app_sheet.dart';

Color get _ink => AppColors.fg(Color(0xFF1B2030));
const _panel = Color(0xFF232838);
const _card = Color(0xFF2A3042);
const _soft = Color(0xFFB9C0D4);
const _green = Color(0xFF34D399);
const _red = Color(0xFFFF5A5F);
const _mint = Color(0xFFA7F3D0);
const _grey = Color(0xFF8A91A8);

class VehicleCoverageScreen extends StatefulWidget {
  const VehicleCoverageScreen({
    super.key,
    required this.vehicle,
    this.date,
    this.shift,
    this.shifts,
    this.zones,
    this.hoods,
    this.streets,
    this.track,
    this.rules,
    this.marks,
    this.isAdmin = true,
  });

  final Vehicle vehicle;
  final DateTime? date;
  final String? shift;

  /// بۆ تاقیکردنەوە: لەبری Supabase / OpenStreetMap
  final List<AttShift>? shifts;
  final List<VehicleZone>? zones;
  final List<Neighborhood>? hoods;
  final List<Street>? streets;
  final List<LatLng>? track;
  final Map<int, String>? rules;
  final Set<int>? marks;

  /// تەنها ئەدمین دەستکاری دەکات
  final bool isAdmin;

  @override
  State<VehicleCoverageScreen> createState() => _VehicleCoverageScreenState();
}

class _VehicleCoverageScreenState extends State<VehicleCoverageScreen> {
  late DateTime _date = widget.date ?? DateTime.now();
  String? _shift;
  List<AttShift> _shifts = const [];
  List<VehicleZone> _zones = const [];
  List<Neighborhood> _hoods = const [];
  List<Street>? _streets;
  List<LatLng> _track = const [];
  CoverageResult? _res;
  Map<int, String> _rules = {};
  Set<int> _marks = {};

  /// فڵچەی دەستکاری: null = تەنها پیشاندان؛ 'done' | narrow | foot | closed | other | 'clear'
  String? _brush;
  bool _editing = false;
  final _hit = LayerHitNotifier<int>(null);
  String? _status;
  String? _error;
  bool _busy = true;
  final _ctrl = MapController();

  bool get _preview => widget.streets != null;

  Timer? _auto;

  @override
  void initState() {
    super.initState();
    _shift = widget.shift;
    _loadAll();
    // ئەمڕۆ: هەر ٢ خولەک ڕێڕەوەکە نوێ دەبێتەوە (شۆفێر لە کاتی کاردا دەیبینێت)
    if (!_preview) _auto = Timer.periodic(const Duration(minutes: 2), (_) => _silentRefresh());
  }

  @override
  void dispose() {
    _auto?.cancel();
    super.dispose();
  }

  bool get _isToday {
    final n = DateTime.now();
    return _date.year == n.year && _date.month == n.month && _date.day == n.day;
  }

  Future<void> _silentRefresh() async {
    if (_busy || !_isToday || !mounted || _streets == null) return;
    try {
      await _loadTrack(fit: false);
      if (mounted) setState(() {});
    } catch (_) {}
  }

  Future<void> _loadAll() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_preview) {
        _shifts = widget.shifts ?? const [];
        _zones = widget.zones ?? const [];
        _hoods = widget.hoods ?? await NeighborhoodService.load();
        _streets = widget.streets;
        _rules = {...?widget.rules};
      } else {
        setState(() => _status = 'گەڕەکەکان بار دەکرێن…');
        final r = await Future.wait([AttendanceService.shifts(), VehicleZoneService.all(), NeighborhoodService.load()]);
        _shifts = r[0] as List<AttShift>;
        _zones = [for (final z in r[1] as List<VehicleZone>) if (z.vehicleId == widget.vehicle.id) z];
        _hoods = r[2] as List<Neighborhood>;
        if (!StreetService.loaded && mounted) setState(() => _status = 'نەخشەی کۆڵانەکان دادەبەزێت (تەنها جاری یەکەم)…');
        _streets = await StreetService.load();
        try {
          _rules = await StreetRuleService.rules();
        } catch (_) {}
      }
      _shift ??= _shifts.where((s) => _zones.any((z) => z.shift == s.key)).map((s) => s.key).firstOrNull ??
          (_shifts.isEmpty ? null : _shifts.first.key);
      await _loadTrack();
    } catch (e) {
      _error = _streets == null
          ? 'نەخشەی کۆڵانەکان دانەبەزی — ئینتەرنێت بپشکنە و دووبارە هەوڵ بدەوە'
          : 'بار نەکرا — ئینتەرنێت بپشکنە';
      debugPrint('⚠️ coverage: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _loadTrack({bool fit = true}) async {
    if (_preview) {
      _marks = {...?widget.marks};
    } else {
      try {
        _marks = await StreetRuleService.marks(widget.vehicle.id, _date);
      } catch (_) {
        _marks = {};
      }
    }
    if (_preview) {
      _track = widget.track ?? const [];
    } else if (widget.vehicle.driverId == null) {
      _track = const [];
    } else {
      if (mounted) setState(() => _status = 'ڕێڕەوی ڕۆژەکە بار دەکرێت…');
      final pts = await AttendanceService.workerTrack(widget.vehicle.driverId!, _date);
      _track = [for (final p in pts) if ((p.accuracy ?? 0) <= 60) LatLng(p.lat, p.lng)];
    }
    _compute(fit: fit);
  }

  List<Neighborhood> get _myHoods {
    final names = {for (final z in _zones) if (z.shift == _shift) z.hood};
    return [for (final h in _hoods) if (names.contains(h.name)) h];
  }

  void _compute({bool fit = true}) {
    final hoods = _myHoods;
    _res = _streets == null
        ? null
        : computeCoverage(streets: _streets!, track: _track, hoods: hoods, rules: _rules, manual: _marks);
    if (fit) WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  // ── دەستکاری ──
  Street? _street(int si) => _streets == null || si < 0 || si >= _streets!.length ? null : _streets![si];

  String _streetName(int si) => _street(si)?.name ?? 'کۆڵانی بێ ناو';

  double _streetLen(int si) {
    final st = _street(si);
    if (st == null) return 0;
    var m = 0.0;
    for (var i = 1; i < st.points.length; i++) {
      m += meters(st.points[i - 1], st.points[i]);
    }
    return m;
  }

  void _onMapTap() {
    final hits = _hit.value?.hitValues;
    if (hits == null || hits.isEmpty) return;
    final si = hits.first;
    if (!widget.isAdmin) {
      _streetSheet(si);
    } else if (_brush != null) {
      _apply(si, _brush!);
    } else {
      _streetSheet(si);
    }
  }

  /// [action]: done | undone | narrow | foot | closed | other | clear
  Future<void> _apply(int si, String action) async {
    final st = _street(si);
    if (st == null) return;
    final id = st.id;
    if (id == 0) {
      attSnack(context, 'ئەم کۆڵانە ژمارەی نییە، دەستکاری ناکرێت', ok: false);
      return;
    }
    final beforeRule = _rules[id];
    final beforeMark = _marks.contains(id);
    final markOn = switch (action) { 'done' => true, 'undone' || 'clear' => false, _ => beforeMark };
    final rule = streetRuleKinds.containsKey(action) ? action : (action == 'clear' ? null : beforeRule);
    if (rule == beforeRule && markOn == beforeMark) return;
    final ok = await _set(id, rule, markOn);
    if (!mounted || !ok) return;
    final msg = switch (action) {
      'done' => '«${_streetName(si)}» وەک ڕۆیشتووە دیاری کرا',
      'undone' => 'دیاریکردنی دەستی لابرا',
      'clear' => '«${_streetName(si)}» گەڕایەوە بۆ ئاسایی',
      _ => '«${_streetName(si)}»: ${streetRuleKinds[action]}',
    };
    final m = ScaffoldMessenger.of(context);
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      behavior: SnackBarBehavior.floating,
      backgroundColor: const Color(0xFF16231D),
      duration: const Duration(seconds: 4),
      content: Text(msg, style: const TextStyle(fontWeight: FontWeight.w700)),
      action: SnackBarAction(
        label: 'گەڕانەوە',
        textColor: _green,
        onPressed: () => _set(id, beforeRule, beforeMark),
      ),
    ));
  }

  /// دانانی دۆخی کۆڵانێک (هەمیشەیی + ئەمڕۆ)؛ ئەگەر پاشەکەوت نەبوو دەگەڕێتەوە
  Future<bool> _set(int id, String? rule, bool mark) async {
    final beforeRule = _rules[id];
    final beforeMark = _marks.contains(id);
    void put(String? r, bool k) => setState(() {
          r == null ? _rules.remove(id) : _rules[id] = r;
          k ? _marks.add(id) : _marks.remove(id);
          _compute(fit: false);
        });
    put(rule, mark);
    if (_preview) return true;
    try {
      if (rule != beforeRule) await StreetRuleService.setRule(id, rule);
      if (mark != beforeMark) await StreetRuleService.setMark(widget.vehicle.id, _date, id, mark);
      return true;
    } catch (_) {
      if (mounted) {
        put(beforeRule, beforeMark);
        attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
      }
      return false;
    }
  }

  Future<void> _streetSheet(int si) async {
    final st = _street(si);
    if (st == null) return;
    final id = st.id;
    final rule = _rules[id];
    final mark = _marks.contains(id);
    final pieces = _res?.pieces.where((p) => p.street == si).toList() ?? const <StreetPiece>[];
    final gps = pieces.any((p) => p.covered && !p.manual);
    final hood = (pieces.isNotEmpty ? pieces.first.hood : null) ??
        (_res?.skipped.where((p) => p.street == si).map((p) => p.hood).firstOrNull);
    if (pieces.isNotEmpty) _ctrl.move(pieces.first.a, 18);
    final (statusText, statusColor) = rule != null
        ? ('سەیارە ناچێت • ${streetRuleKinds[rule]}', _grey)
        : gps
            ? ('بە GPS ڕۆیشتووە', _green)
            : mark
                ? ('بە دەست دیاری کراوە کە ڕۆیشتووە', _mint)
                : ('نەڕۆیشتووە', _red);
    final action = await showAppSheet<String>(
      context: context,
      backgroundColor: _panel,
      showDragHandle: true,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: statusColor.withValues(alpha: .18), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Icon(Icons.signpost_rounded, color: statusColor),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_streetName(si), style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                  Text([?hood, _km(_streetLen(si))].join(' • '),
                      style: const TextStyle(color: _soft, fontSize: AppText.sm)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: statusColor.withValues(alpha: .12),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: statusColor.withValues(alpha: .45)),
              ),
              child: Row(children: [
                Icon(Icons.circle, size: 10, color: statusColor),
                const SizedBox(width: 8),
                Expanded(child: Text(statusText, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              ]),
            ),
            if (widget.isAdmin) ...[
              const SizedBox(height: 16),
              Text('ئەمڕۆ (${AttendanceService.dmy(_date)})',
                  style: const TextStyle(color: _soft, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              const SizedBox(height: 8),
              _sheetAction(ctx, mark ? 'undone' : 'done', mark ? Icons.remove_done_rounded : Icons.task_alt_rounded,
                  mark ? 'لابردنی «ڕۆیشتووە»ی دەستی' : 'ئەمڕۆ ڕۆیشتووە (بە دەست)', _mint,
                  enabled: rule == null && !gps, key: 'street-done'),
              const SizedBox(height: 14),
              const Text('هەمیشە (بۆ هەموو ڕۆژەکان)',
                  style: TextStyle(color: _soft, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final e in streetRuleKinds.entries)
                  ChoiceChip(
                    key: Key('street-rule-${e.key}'),
                    avatar: Icon(_ruleIcon(e.key), size: 18, color: rule == e.key ? Colors.white : _soft),
                    label: Text(e.value),
                    selected: rule == e.key,
                    showCheckmark: false,
                    labelStyle: TextStyle(color: rule == e.key ? Colors.white : _soft, fontWeight: FontWeight.w800),
                    backgroundColor: _card,
                    selectedColor: const Color(0xFF5B6478),
                    side: BorderSide(color: rule == e.key ? Colors.white54 : Colors.transparent),
                    onSelected: (_) => Navigator.pop(ctx, e.key),
                  ),
              ]),
              if (rule != null || mark) ...[
                const SizedBox(height: 14),
                _sheetAction(ctx, 'clear', Icons.restart_alt_rounded, 'گەڕانەوە بۆ ئاسایی', _red, key: 'street-clear'),
              ],
            ],
          ]),
        ),
      ),
    );
    if (action != null && mounted) await _apply(si, action);
  }

  Widget _sheetAction(BuildContext ctx, String action, IconData icon, String label, Color c,
          {bool enabled = true, String? key}) =>
      Opacity(
        opacity: enabled ? 1 : .4,
        child: Material(
          color: c.withValues(alpha: .14),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            key: key == null ? null : Key(key),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: enabled ? () => Navigator.pop(ctx, action) : null,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(children: [
                Icon(icon, color: c),
                const SizedBox(width: 10),
                Expanded(child: Text(label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              ]),
            ),
          ),
        ),
      );

  IconData _ruleIcon(String k) => switch (k) {
        'narrow' => Icons.compress_rounded,
        'foot' => Icons.directions_walk_rounded,
        'closed' => Icons.block_rounded,
        _ => Icons.more_horiz_rounded,
      };

  void _fit() {
    final pts = <LatLng>[for (final h in _myHoods) ...h.points];
    if (pts.length < 3) pts.addAll(_track);
    if (pts.length < 2) return;
    try {
      _ctrl.fitCamera(CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.fromLTRB(30, 150, 30, 300), maxZoom: 17));
    } catch (_) {}
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
    if (d == null) return;
    setState(() {
      _date = d;
      _busy = true;
    });
    try {
      await _loadTrack();
    } catch (_) {
      _error = 'ڕێڕەو بار نەکرا';
    }
    if (mounted) setState(() => _busy = false);
  }

  String _km(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} م';

  // ── نەخشە ──
  Widget _map() {
    final r = _res;
    return FlutterMap(
      mapController: _ctrl,
      options: MapOptions(initialCenter: kalarCenter, initialZoom: 15, backgroundColor: _ink),
      children: [
        osmTiles(),
        PolygonLayer(polygons: [
          for (final h in _myHoods)
            Polygon(
              points: h.points,
              color: const Color(0x0FFFFFFF),
              borderColor: const Color(0xAAFFFFFF),
              borderStrokeWidth: 1.6,
            ),
        ]),
        if (r != null)
          PolylineLayer(polylines: [
            for (final p in r.outside)
              Polyline(points: [p.a, p.b], color: const Color(0x8860A5FA), strokeWidth: 3),
          ]),
        if (r != null)
          GestureDetector(
            onTap: _onMapTap,
            child: PolylineLayer<int>(
              hitNotifier: _hit,
              minimumHitbox: 16,
              polylines: [
                for (final p in r.skipped)
                  Polyline<int>(
                    points: [p.a, p.b],
                    color: _grey,
                    strokeWidth: 4,
                    pattern: StrokePattern.dashed(segments: const [8, 6]),
                    hitValue: p.street,
                  ),
                for (final p in r.pieces)
                  Polyline<int>(
                    points: [p.a, p.b],
                    color: p.manual ? _mint : (p.covered ? _green : _red),
                    strokeWidth: 5,
                    strokeCap: StrokeCap.round,
                    hitValue: p.street,
                  ),
              ],
            ),
          ),
        if (_track.length > 1)
          PolylineLayer(polylines: [
            Polyline(points: _track, color: const Color(0x55FFFFFF), strokeWidth: 1.6),
          ]),
        MarkerLayer(markers: [
          for (final h in _myHoods)
            Marker(
              point: h.center,
              width: 130,
              height: 28,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                    decoration: BoxDecoration(
                      color: _panel.withValues(alpha: .9),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: Colors.white70),
                    ),
                    child: Text(h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
                  ),
                ),
              ),
            ),
        ]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final c = Color(vehicleZoneColor(widget.vehicle.id));
    return Scaffold(
      backgroundColor: _ink,
      body: Stack(children: [
        Positioned.fill(child: mapWithNotice(styleButton: false, _map())),

        // ── سەرەوە ──
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(
                  height: 56,
                  decoration: BoxDecoration(
                    color: _panel,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4))],
                  ),
                  child: Row(children: [
                    IconButton(tooltip: 'گەڕانەوە', 
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: Text(widget.vehicle.name,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('ڕێڕەوی کۆڵانەکان',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                    ),
                    InkWell(
                      key: const Key('cov-date'),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      onTap: _busy ? null : _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(AppRadius.md)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.calendar_month_rounded, size: 16, color: _soft),
                          const SizedBox(width: 4),
                          Text(AttendanceService.dmy(_date),
                              style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                        ]),
                      ),
                    ),
                    ValueListenableBuilder<MapStyle>(
                      valueListenable: mapStyle,
                      builder: (_, st, _) => IconButton(
                        visualDensity: VisualDensity.compact,
                        tooltip: 'جۆری نەخشە',
                        onPressed: () => pickMapStyle(context),
                        icon: Icon(mapStyleIcon(st), color: _soft),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  height: 36,
                  child: ListView(scrollDirection: Axis.horizontal, children: [
                    for (final s in _shifts)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 7),
                        child: Material(
                          color: _shift == s.key ? c : _panel,
                          borderRadius: BorderRadius.circular(AppRadius.xl),
                          child: InkWell(
                            key: Key('cov-shift-${s.key}'),
                            borderRadius: BorderRadius.circular(AppRadius.xl),
                            onTap: () => setState(() {
                              _shift = s.key;
                              _compute();
                            }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              child: Text(
                                '${s.name} (${_zones.where((z) => z.shift == s.key).length})',
                                style: TextStyle(
                                    color: _shift == s.key ? Colors.white : _soft, fontWeight: FontWeight.w800, fontSize: AppText.sm),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
                if (widget.isAdmin && !_busy && _error == null) ...[
                  const SizedBox(height: 8),
                  _brushBar(),
                ],
              ]),
            ),
          ),
        ),

        // ── کورتە ──
        DraggableScrollableSheet(
          initialChildSize: .34,
          minChildSize: .14,
          maxChildSize: .85,
          snap: true,
          snapSizes: const [.34, .6],
          builder: (ctx, sc) => Container(
            decoration: const BoxDecoration(
              color: _panel,
              borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              boxShadow: [BoxShadow(color: Color(0x80000000), blurRadius: 16)],
            ),
            child: ListView(controller: sc, padding: const EdgeInsets.fromLTRB(16, 8, 16, 30), children: [
              Center(
                child: Container(
                  width: 42,
                  height: 5,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(color: const Color(0xFF4A5068), borderRadius: BorderRadius.circular(4)),
                ),
              ),
              ..._summary(),
            ]),
          ),
        ),
      ]),
    );
  }

  Widget _brushBar() {
    if (!_editing) {
      return Align(
        alignment: AlignmentDirectional.centerStart,
        child: Material(
          color: _panel,
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: InkWell(
            key: const Key('cov-edit'),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            onTap: () => setState(() => _editing = true),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.brush_rounded, size: 18, color: _mint),
                SizedBox(width: 6),
                Text('دەستکاریی کۆڵانەکان', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ]),
            ),
          ),
        ),
      );
    }
    final tools = <(String?, IconData, String, Color)>[
      (null, Icons.touch_app_rounded, 'پیشاندان', _soft),
      ('done', Icons.task_alt_rounded, 'ڕۆیشتووە', _mint),
      ('narrow', Icons.compress_rounded, 'تەسکە', _grey),
      ('foot', Icons.directions_walk_rounded, 'بە پێ', _grey),
      ('closed', Icons.block_rounded, 'داخراوە', _grey),
      ('clear', Icons.restart_alt_rounded, 'ئاسایی', _red),
    ];
    return Container(
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4))],
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          for (final (k, icon, label, c) in tools)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: Material(
                  color: _brush == k ? c.withValues(alpha: .25) : Colors.transparent,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: InkWell(
                    key: Key('brush-${k ?? 'none'}'),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    onTap: () => setState(() => _brush = k),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 6),
                      child: Column(children: [
                        Icon(icon, size: 20, color: _brush == k ? Colors.white : c),
                        const SizedBox(height: 2),
                        Text(label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                                color: _brush == k ? Colors.white : _soft, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            key: const Key('cov-edit-close'),
            visualDensity: VisualDensity.compact,
            tooltip: 'داخستن',
            onPressed: () => setState(() {
              _editing = false;
              _brush = null;
            }),
            icon: const Icon(Icons.close_rounded, color: _soft),
          ),
        ]),
        Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 6, 2),
          child: Text(
            switch (_brush) {
              null => 'دەست لە کۆڵانێک بدە بۆ بینین و دەستکاری',
              'done' => 'دەست لە هەر کۆڵانێک بدە: ئەمڕۆ وەک «ڕۆیشتووە» دادەنرێت',
              'clear' => 'دەست لە هەر کۆڵانێک بدە: دەگەڕێتەوە بۆ ئاسایی',
              final k => 'دەست لە هەر کۆڵانێک بدە: هەمیشە: ${streetRuleKinds[k]} (ناژمێردرێت)',
            },
            style: const TextStyle(color: _mint, fontSize: AppText.xs, fontWeight: FontWeight.w700),
          ),
        ),
      ]),
    );
  }

  List<Widget> _summary() {
    if (_busy) {
      return [
        const SizedBox(height: 10),
        const Center(child: CircularProgressIndicator(color: _green)),
        const SizedBox(height: 12),
        Text(_status ?? '', textAlign: TextAlign.center, style: const TextStyle(color: _soft)),
      ];
    }
    if (_error != null) {
      return [
        _note(Icons.wifi_off_rounded, _error!, _red),
        const SizedBox(height: 10),
        Center(
          child: FilledButton.icon(
              onPressed: _loadAll, icon: const Icon(Icons.refresh_rounded), label: const Text('دووبارە هەوڵ بدەوە')),
        ),
      ];
    }
    final r = _res;
    final out = <Widget>[];
    if (_myHoods.isEmpty) {
      out.add(_note(Icons.map_outlined, 'بۆ ئەم شەفتە هیچ گەڕەکێک بۆ ئەم سەیارەیە دیاری نەکراوە — لە «گەڕەکی سەیارەکان» دیاری بکە.',
          const Color(0xFFFFB74D)));
      return out;
    }
    if (widget.vehicle.driverId == null && !_preview) {
      out.add(_note(Icons.person_off_rounded, 'ئەم سەیارەیە شۆفێری بۆ دیاری نەکراوە، بۆیە ڕێڕەوی نییە.', const Color(0xFFFFB74D)));
    } else if (_track.length < 2) {
      out.add(_note(Icons.gps_off_rounded,
          'لەم ڕۆژەدا ڕێڕەوی GPS نییە — شۆفێرەکە دەبێت لە ئەپەکە «دەستپێکردنی کار» بکات.', const Color(0xFFFFB74D)));
      out.add(const SizedBox(height: 12));
    }
    if (r == null) return out;
    final pct = r.percent;
    final pc = pct >= 80 ? _green : (pct >= 50 ? const Color(0xFFFFB74D) : _red);
    out.addAll([
      Row(children: [
        SizedBox(
          width: 92,
          height: 92,
          child: Stack(fit: StackFit.expand, children: [
            CircularProgressIndicator(
              value: pct / 100,
              strokeWidth: 9,
              strokeCap: StrokeCap.round,
              backgroundColor: _red.withValues(alpha: .25),
              color: pc,
            ),
            Center(
              child: Text('${pct.round()}%',
                  key: const Key('cov-percent'),
                  style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('کۆڵانەکانی گەڕەکەکانی', style: TextStyle(color: _soft, fontSize: AppText.sm)),
            const SizedBox(height: 4),
            _legend(_green, 'ڕۆیشتووە', _km(r.coveredM)),
            const SizedBox(height: 4),
            _legend(_red, 'نەڕۆیشتووە', _km(r.totalM - r.coveredM)),
            const SizedBox(height: 4),
            if (r.manualM > 0) ...[
              _legend(_mint, 'بە دەست', _km(r.manualM)),
              const SizedBox(height: 4),
            ],
            if (r.skippedM > 0) ...[
              _legend(_grey, 'سەیارە ناچێت (ناژمێردرێت)', _km(r.skippedM)),
              const SizedBox(height: 4),
            ],
            _legend(const Color(0xFF60A5FA), 'دەرەوەی گەڕەکەکانی', _km(r.outside.fold(0.0, (a, p) => a + p.meters))),
          ]),
        ),
      ]),
      const SizedBox(height: 16),
      // هەر گەڕەکێک
      for (final e in r.byHood.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                  child: Text(e.key, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
              Text('${(e.value.$2 == 0 ? 0 : e.value.$1 / e.value.$2 * 100).round()}%',
                  style: const TextStyle(color: _soft, fontWeight: FontWeight.w800)),
            ]),
            const SizedBox(height: 5),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: e.value.$2 == 0 ? 0 : e.value.$1 / e.value.$2,
                minHeight: 8,
                backgroundColor: _red.withValues(alpha: .35),
                color: _green,
              ),
            ),
          ]),
        ),
      if (r.missingStreets.isNotEmpty) ...[
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.wrong_location_rounded, color: _red, size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: Text('کۆڵانە نەڕۆیشتووەکان (${r.missingStreets.length})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
          ),
        ]),
        const SizedBox(height: 8),
        for (final (:street, wayId: _, :name, :hood, :meters, :at) in r.missingStreets.take(60))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: _card,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: InkWell(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                onTap: () {
                  _ctrl.move(at, 18);
                  _streetSheet(street);
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    Container(width: 4, height: 30, decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        if (hood != null) Text(hood, style: const TextStyle(color: _soft, fontSize: AppText.sm)),
                      ]),
                    ),
                    Text(_km(meters), style: const TextStyle(color: _red, fontWeight: FontWeight.w900)),
                    const SizedBox(width: 4),
                    const Icon(Icons.my_location_rounded, color: _soft, size: 18),
                  ]),
                ),
              ),
            ),
          ),
      ],
      const SizedBox(height: 10),
      const Text(
        'تێبینی: ڕێڕەوەکە لە GPS ـی مۆبایلی شۆفێرەکەوەیە؛ کۆڵانێک بە «ڕۆیشتووە» دادەنرێت ئەگەر ڕێڕەوەکە لە ٢٥ مەتری ئەودا تێپەڕیبێت.',
        style: TextStyle(color: Color(0xFF8A91A8), fontSize: AppText.xs, height: 1.5),
      ),
    ]);
    return out;
  }

  Widget _legend(Color c, String label, String value) => Row(children: [
        Container(width: 18, height: 5, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: const TextStyle(color: _soft, fontSize: AppText.sm))),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
      ]);

  Widget _note(IconData icon, String text, Color c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: c.withValues(alpha: .4)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: c),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, height: 1.5))),
        ]),
      );
}
