// lib/screens/admin/vehicle_coverage_screen.dart
//
// 🛣️ ڕێڕەوی ئۆتۆمبێل کۆڵان بە کۆڵان: لە گەڕەکەکانی خۆیدا بە کام کۆڵاندا ڕۆیشتووە (سەوز)
// و بە کامدا نەڕۆیشتووە (سوور). ڕێڕەوەکە لە GPS ـی مۆبایلی شۆفێرەکەوە دێت.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/street_coverage.dart';
import '../../services/vehicle_zones.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/app_window.dart';
import '../../widgets/pro_map.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show MapTilesNotice, kalarCenter, mapWithNotice, osmTiles, pickMapStyle, mapStyle, mapStyleIcon, MapStyle;
import 'coverage_style.dart';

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

  /// تەنها سەرپەرشتیار دەستکاری دەکات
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
  StreetNames? _names;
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
        _streets = await StreetService.load();
        try {
          _rules = await StreetRuleService.rules();
        } catch (_) {}
      }
      _names = _streets == null ? null : StreetNames(_streets!);
      _shift ??= _shifts.where((s) => _zones.any((z) => z.shift == s.key)).map((s) => s.key).firstOrNull ??
          (_shifts.isEmpty ? null : _shifts.first.key);
      await _loadTrack();
    } catch (e) {
      _error = 'بار نەکرا';
      debugPrint('⚠️ coverage: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  /// ژمارەی دوایین بارکردن: نوێکردنەوەی خۆکاری ئەمڕۆ نابێت بچێتە سەر ڕۆژێکی تر کە هەڵبژێردراوە
  int _req = 0;

  Future<void> _loadTrack({bool fit = true}) async {
    final req = ++_req, date = _date;
    var marks = <int>{};
    var track = const <LatLng>[];
    if (_preview) {
      marks = {...?widget.marks};
      track = widget.track ?? const [];
    } else {
      try {
        marks = await StreetRuleService.marks(widget.vehicle.id, date);
      } catch (_) {}
      if (widget.vehicle.driverId != null) {
        if (mounted && req == _req) setState(() => _status = 'ڕێڕەوی ڕۆژەکە بار دەکرێت…');
        final pts = await AttendanceService.workerTrack(widget.vehicle.driverId!, date);
        track = [for (final p in pts) if ((p.accuracy ?? 0) <= 60) LatLng(p.lat, p.lng)];
      }
      if (req != _req) return;
    }
    _marks = marks;
    _track = track;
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
    attSnack(context, msg, kind: AttToast.info, actionLabel: 'گەڕانەوە', onAction: () => _set(id, beforeRule, beforeMark));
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
        ? ('ئۆتۆمبێل ناچێت • ${streetRuleKinds[rule]}', AppColors.muted)
        : gps
            ? ('بە GPS ڕۆیشتووە', AppColors.present)
            : mark
                ? ('بە دەست دیاری کراوە کە ڕۆیشتووە', AppColors.present)
                : ('نەڕۆیشتووە', AppColors.danger);
    final action = await showAppWindow<String>(
      context,
      (ctx) => AppWindow(
        title: _streetName(si),
        subtitle: [?hood, covKm(_streetLen(si))].join(' • '),
        icon: Icons.signpost_rounded,
        children: [
          Align(alignment: AlignmentDirectional.centerStart, child: ProTag(statusText, color: statusColor)),
          if (widget.isAdmin) ...[
            const SizedBox(height: 16),
            ProHeading('ئەمڕۆ', hint: AttendanceService.dmy(_date)),
            const SizedBox(height: 8),
            FilledButton.icon(
              key: const Key('street-done'),
              onPressed: rule == null && !gps ? () => Navigator.pop(ctx, mark ? 'undone' : 'done') : null,
              icon: Icon(mark ? Icons.remove_done_rounded : Icons.task_alt_rounded),
              label: Text(mark ? 'لابردنی «ڕۆیشتووە»ی دەستی' : 'ئەمڕۆ ڕۆیشتووە (بە دەست)'),
            ),
            const SizedBox(height: 18),
            const ProHeading('هەمیشە', hint: 'بۆ هەموو ڕۆژەکان: ئەم کۆڵانە لە ڕێژەکەدا ناژمێردرێت'),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 4, children: [
              for (final e in streetRuleKinds.entries)
                ChoiceChip(
                  key: Key('street-rule-${e.key}'),
                  avatar: Icon(_ruleIcon(e.key), size: 18, color: rule == e.key ? Colors.white : AppColors.muted),
                  label: Text(e.value),
                  selected: rule == e.key,
                  showCheckmark: false,
                  onSelected: (_) => Navigator.pop(ctx, e.key),
                ),
            ]),
            if (rule != null || mark) ...[
              const SizedBox(height: 10),
              TextButton.icon(
                key: const Key('street-clear'),
                onPressed: () => Navigator.pop(ctx, 'clear'),
                icon: const Icon(Icons.restart_alt_rounded),
                label: const Text('گەڕانەوە بۆ ئاسایی'),
              ),
            ],
          ],
        ],
      ),
    );
    if (action != null && mounted) await _apply(si, action);
  }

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
      _ctrl.fitCamera(CameraFit.coordinates(
          coordinates: pts,
          padding: ProMapSplit.wide(context) ? const EdgeInsets.all(60) : const EdgeInsets.fromLTRB(30, 70, 30, 330),
          maxZoom: 17));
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

  // ── نەخشە ──
  Widget _map() {
    final r = _res;
    return FlutterMap(
      mapController: _ctrl,
      options: MapOptions(initialCenter: kalarCenter, initialZoom: 15, backgroundColor: AppColors.wash),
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
              Polyline(points: [p.a, p.b], color: covOutside.withValues(alpha: .55), strokeWidth: 3),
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
                    color: covSkip,
                    strokeWidth: 4,
                    pattern: StrokePattern.dashed(segments: const [8, 6]),
                    hitValue: p.street,
                  ),
                for (final p in r.pieces)
                  Polyline<int>(
                    points: [p.a, p.b],
                    color: p.manual ? covHand : (p.covered ? covDone : covMiss),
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
        ProLabelLayer([for (final h in _myHoods) ProLabel(h.center, h.name)]),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final wide = ProMapSplit.wide(context);
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: ProBar(title: ProBarTitle('ڕێڕەوی ئۆتۆمبێلی ${widget.vehicle.name}')),
      body: ProMapSplit(
        map: Stack(children: [
          Positioned.fill(child: mapWithNotice(controls: false, _map())),
          Positioned(
            top: 10,
            left: 12,
            right: 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              if (widget.isAdmin && !_busy && _error == null && _res != null) _brushBar(),
              const MapTilesNotice(),
            ]),
          ),
          PositionedDirectional(
            end: 12,
            top: wide ? null : 62,
            bottom: wide ? 26 : null,
            child: ValueListenableBuilder<MapStyle>(
              valueListenable: mapStyle,
              builder: (_, st, _) => ProMapTools([
                (const Key('cov-style'), mapStyleIcon(st), 'جۆری نەخشە', () => pickMapStyle(context)),
                (const Key('cov-fit'), Icons.center_focus_strong_rounded, 'هەموو گەڕەکەکانی', _fit),
              ]),
            ),
          ),
        ]),
        panel: (_, sc) => ListView(
          controller: sc,
          padding: const EdgeInsets.fromLTRB(14, 0, 14, 28),
          children: [const ProSheetHandle(), const SizedBox(height: 12), _head(), const SizedBox(height: 12), ..._summary()],
        ),
      ),
    );
  }

  /// ئۆتۆمبێل، ڕۆژ و شەفت
  Widget _head() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          ProVehicleBadge(widget.vehicle.name, color: Color(vehicleZoneColor(widget.vehicle.id)), width: 52, height: 42),
          const SizedBox(width: 10),
          Expanded(
            child: Text(widget.vehicle.driverName ?? 'ڕێڕەوی کۆڵانەکان',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
          OutlinedButton.icon(
            key: const Key('cov-date'),
            style: OutlinedButton.styleFrom(backgroundColor: AppColors.surface, padding: const EdgeInsets.symmetric(horizontal: 12)),
            onPressed: _busy ? null : _pickDate,
            icon: const Icon(Icons.calendar_month_rounded, size: 18),
            label: Text(AttendanceService.dmy(_date), maxLines: 1),
          ),
        ]),
        if (_shifts.length > 1) ...[
          const SizedBox(height: 10),
          SegmentedButton<String>(
            showSelectedIcon: false,
            emptySelectionAllowed: true,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: [
              for (final s in _shifts)
                ButtonSegment(
                    value: s.key,
                    label: Text('${s.name.replaceFirst('شەفتی ', '')} (${_zones.where((z) => z.shift == s.key).length})',
                        key: Key('cov-shift-${s.key}'), maxLines: 1)),
            ],
            selected: {?_shift},
            onSelectionChanged: (x) => setState(() {
              if (x.isEmpty) return;
              _shift = x.first;
              _compute();
            }),
          ),
        ],
      ]);

  /// دەستکاریی کۆڵانەکان لەسەر نەخشە (تەنها سەرپەرشتیار)
  Widget _brushBar() {
    if (!_editing) {
      return FilledButton.icon(
        key: const Key('cov-edit'),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 42)),
        onPressed: () => setState(() => _editing = true),
        icon: const Icon(Icons.brush_rounded, size: 18),
        label: const Text('دەستکاریی کۆڵانەکان'),
      );
    }
    const tools = <(String?, IconData, String)>[
      (null, Icons.touch_app_rounded, 'پیشاندان'),
      ('done', Icons.task_alt_rounded, 'ڕۆیشتووە'),
      ('narrow', Icons.compress_rounded, 'تەسکە'),
      ('foot', Icons.directions_walk_rounded, 'بە پێ'),
      ('closed', Icons.block_rounded, 'داخراوە'),
      ('clear', Icons.restart_alt_rounded, 'ئاسایی'),
    ];
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: Material(
        color: AppColors.surface,
        elevation: 4,
        shadowColor: const Color(0x44000000),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: Padding(
          padding: const EdgeInsets.all(6),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              for (final (k, icon, label) in tools)
                Expanded(
                  child: Material(
                    color: _brush == k ? AppColors.fill(AppColors.brand) : Colors.transparent,
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    child: InkWell(
                      key: Key('brush-${k ?? 'none'}'),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      onTap: () => setState(() => _brush = k),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
                        child: Column(children: [
                          Icon(icon, size: 20, color: _brush == k ? Colors.white : AppColors.muted),
                          const SizedBox(height: 2),
                          Text(label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: _brush == k ? Colors.white : AppColors.ink, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
                        ]),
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
                icon: const Icon(Icons.close_rounded),
              ),
            ]),
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 6, 6, 2),
              child: Text(
                switch (_brush) {
                  null => 'دەست لە کۆڵانێک بدە بۆ بینین و دەستکاری',
                  'done' => 'دەست لە هەر کۆڵانێک بدە: ئەمڕۆ وەک «ڕۆیشتووە» دادەنرێت',
                  'clear' => 'دەست لە هەر کۆڵانێک بدە: دەگەڕێتەوە بۆ ئاسایی',
                  final k => 'دەست لە هەر کۆڵانێک بدە: هەمیشە: ${streetRuleKinds[k]} (ناژمێردرێت)',
                },
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  List<Widget> _summary() {
    if (_busy) {
      return [const ProLoading(), Text(_status ?? '', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted))];
    }
    if (_error != null) return [attErrorView(_error!, _loadAll)];
    if (_myHoods.isEmpty) {
      return const [CovNote(Icons.map_outlined, 'بۆ ئەم شەفتە هیچ گەڕەکێک بۆ ئەم ئۆتۆمبێلە دیاری نەکراوە. لە «گەڕەکی ئۆتۆمبێلەکان» دیاری بکە.')];
    }
    final r = _res;
    final missing = r?.missingStreets ?? const [];
    return [
      if (widget.vehicle.driverId == null && !_preview) ...[
        const CovNote(Icons.person_off_rounded, 'ئەم ئۆتۆمبێلە شۆفێری بۆ دیاری نەکراوە، بۆیە ڕێڕەوی نییە.'),
        const SizedBox(height: 12),
      ] else if (_track.length < 2) ...[
        const CovNote(Icons.gps_off_rounded, 'لەم ڕۆژەدا ڕێڕەوی GPS نییە. شۆفێرەکە دەبێت لە ئەپەکە «دەستپێکردنی کار» بکات.'),
        const SizedBox(height: 12),
      ],
      if (r != null) ...[
        ProCard(
          child: Row(children: [
            SizedBox.square(
              dimension: 92,
              child: Stack(fit: StackFit.expand, children: [
                CircularProgressIndicator(
                  value: r.percent / 100,
                  strokeWidth: 9,
                  strokeCap: StrokeCap.round,
                  backgroundColor: AppColors.line,
                  color: covColor(r.percent),
                ),
                Center(
                  child: Text('${r.percent.round()}%',
                      key: const Key('cov-percent'), style: const TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900)),
                ),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(children: [
                CovLegend(covDone, 'ڕۆیشتووە', covKm(r.coveredM)),
                CovLegend(covMiss, 'نەڕۆیشتووە', covKm(r.totalM - r.coveredM)),
                if (r.manualM > 0) CovLegend(covHand, 'بە دەست', covKm(r.manualM)),
                if (r.skippedM > 0) CovLegend(covSkip, 'ئۆتۆمبێل ناچێت', covKm(r.skippedM)),
                CovLegend(covOutside, 'دەرەوەی گەڕەکەکانی', covKm(r.outside.fold(0.0, (a, p) => a + p.meters))),
              ]),
            ),
          ]),
        ),
        const SizedBox(height: 12),
        if (r.byHood.length > 1) ...[
          ProCard(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (i, e) in r.byHood.entries.indexed) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(children: [
                  Expanded(child: Text(e.key, style: const TextStyle(fontWeight: FontWeight.w800))),
                  Text('${(e.value.$2 == 0 ? 0 : e.value.$1 / e.value.$2 * 100).round()}%',
                      style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 5),
                ProMeter(e.value.$2 == 0 ? 0 : e.value.$1 / e.value.$2,
                    color: covColor(e.value.$2 == 0 ? 0 : e.value.$1 / e.value.$2 * 100)),
              ],
            ]),
          ),
          const SizedBox(height: 16),
        ],
        if (missing.isNotEmpty) ...[
          ProHeading('کۆڵانە نەڕۆیشتووەکان', count: missing.length, color: AppColors.danger),
          const SizedBox(height: 4),
          for (final (i, (:street, wayId: _, :name, :hood, :meters, :at)) in missing.take(60).indexed)
            CovStreetRow(
              n: i + 1,
              name: name,
              near: _street(street)?.name == null ? _names?.near(at) ?? hood : hood,
              meters: meters,
              onTap: () {
                _ctrl.move(at, 18);
                _streetSheet(street);
              },
            ),
          const SizedBox(height: 12),
        ],
        const ProHint('کۆڵانێک بە «ڕۆیشتووە» دادەنرێت ئەگەر ڕێڕەوی GPS ـی مۆبایلی شۆفێرەکە لە 25 مەتری ئەودا تێپەڕیبێت.'),
      ],
    ];
  }
}
