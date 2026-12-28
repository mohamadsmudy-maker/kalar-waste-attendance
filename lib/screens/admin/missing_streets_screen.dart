// lib/screens/admin/missing_streets_screen.dart
//
// 🧹 کۆڵانە هەڵنەگیراوەکان: بۆ ڕۆژ و شەفتێک، گەڕەک بە گەڕەک، لەگەڵ ئۆتۆمبێل و شۆفێری هەر گەڕەکێک.
// کۆمپیوتەر: لیست لە لای ڕاست و نەخشە لە تەنیشتی؛ گەڕەک و کۆڵان لە هەمان پەڕەدا دەکرێنەوە.
// مۆبایل: لیست ← گەڕەک ← نەخشە.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/missing_streets.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/street_coverage.dart';
import '../../services/vehicle_zones.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/app_window.dart';
import '../../widgets/map_pin.dart';
import '../../widgets/pro_map.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show MapTilesNotice, kalarCenter, mapWithNotice, osmTiles, pickMapStyle, mapStyle, mapStyleIcon, MapStyle;
import 'coverage_history_screen.dart';
import 'coverage_style.dart';
import 'vehicle_coverage_screen.dart';
import 'vehicle_zones_screen.dart';

class MissingStreetsScreen extends StatefulWidget {
  const MissingStreetsScreen({
    super.key,
    this.date,
    this.shift,
    this.isAdmin = true,
    this.vehicles,
    this.shifts,
    this.zones,
    this.hoods,
    this.streets,
    this.tracks,
    this.rules,
    this.marks,
  });

  final DateTime? date;
  final String? shift;
  final bool isAdmin;

  /// بۆ تاقیکردنەوە: لەبری Supabase / OpenStreetMap
  final List<Vehicle>? vehicles;
  final List<AttShift>? shifts;
  final List<VehicleZone>? zones;
  final List<Neighborhood>? hoods;
  final List<Street>? streets;
  final Map<int, List<LatLng>>? tracks;
  final Map<int, String>? rules;
  final Map<int, Set<int>>? marks;

  @override
  State<MissingStreetsScreen> createState() => _MissingStreetsScreenState();
}

class _MissingStreetsScreenState extends State<MissingStreetsScreen> {
  late DateTime _date = widget.date ?? DateTime.now();
  String? _shift;
  List<Vehicle> _vehicles = const [];
  List<AttShift> _shifts = const [];
  List<VehicleZone> _zones = const [];
  List<Neighborhood> _hoods = const [];
  List<Street>? _streets;
  Map<int, List<LatLng>> _tracks = {};
  Map<int, String> _rules = {};
  Map<int, Set<int>> _marks = {};

  /// هەموو ڕێڕەو و نیشانەکان بار کران؟ ژمارەی ناتەواو (ئینتەرنێتی لاواز) نابێت بچێتە مێژووەوە
  bool _complete = true;
  bool _rulesOk = true;
  MissingReport? _report;
  String _q = '';
  int? _vFilter;
  bool _busy = true;
  String? _status;
  String? _error;
  StreetNames? _names;

  /// کۆمپیوتەر: گەڕەکی کراوە و ئەو کۆڵانەی لەسەر نەخشەکە دیاری کراوە
  String? _open;
  int _cur = -1;
  final _ctrl = MapController();
  final _hoodHit = LayerHitNotifier<String>(null);
  final _streetHit = LayerHitNotifier<(String, int)>(null);

  bool get _preview => widget.streets != null;

  HoodMissing? get _openHood => _report?.hoods.where((h) => h.hood == _open).firstOrNull;

  @override
  void initState() {
    super.initState();
    _shift = widget.shift;
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_preview) {
        _vehicles = widget.vehicles ?? const [];
        _shifts = widget.shifts ?? const [];
        _zones = widget.zones ?? const [];
        _hoods = widget.hoods ?? const [];
        _streets = widget.streets;
        _rules = {...?widget.rules};
      } else {
        setState(() => _status = 'گەڕەک و ئۆتۆمبێلەکان بار دەکرێن');
        final r = await Future.wait([
          VehicleService.vehicles(activeOnly: true),
          AttendanceService.shifts(),
          VehicleZoneService.all(),
          NeighborhoodService.load(),
        ]);
        _vehicles = r[0] as List<Vehicle>;
        _shifts = r[1] as List<AttShift>;
        _zones = r[2] as List<VehicleZone>;
        _hoods = r[3] as List<Neighborhood>;
        _streets = await StreetService.load();
        // سێرڤەر نەخشەی کۆڵانەکانی پێویستە بۆ ژماردنی خۆکار (یەکجار، لە پشتەوە)
        if (widget.isAdmin) unawaited(StreetServerSync.ensure(_streets!));
        try {
          _rules = await StreetRuleService.rules();
          _rulesOk = true;
        } catch (_) {
          _rulesOk = false;
        }
      }
      _names = _streets == null ? null : StreetNames(_streets!);
      _shift ??= _shifts.where((s) => _zones.any((z) => z.shift == s.key)).map((s) => s.key).firstOrNull ??
          (_shifts.isEmpty ? null : _shifts.first.key);
      await _loadDay();
    } catch (e) {
      _error = 'بار نەکرا';
      debugPrint('⚠️ missing streets: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  Vehicle? _v(int id) {
    for (final v in _vehicles) {
      if (v.id == id) return v;
    }
    return null;
  }

  List<VehicleZone> get _shiftZones => [for (final z in _zones) if (z.shift == _shift && _v(z.vehicleId) != null) z];

  /// ڕێڕەوی شۆفێری هەموو ئۆتۆمبێلەکانی شەفتەکە
  Future<void> _loadDay() async {
    if (_preview) {
      _tracks = {...?widget.tracks};
      _marks = {for (final e in (widget.marks ?? const <int, Set<int>>{}).entries) e.key: {...e.value}};
    } else {
      if (mounted) setState(() => _status = 'ڕێڕەوی ئۆتۆمبێلەکان بار دەکرێت');
      final ids = {for (final z in _shiftZones) z.vehicleId};
      final tracks = <int, List<LatLng>>{};
      var failed = 0;
      await Future.wait([
        for (final id in ids)
          if (_v(id)?.driverId != null)
            AttendanceService.workerTrack(_v(id)!.driverId!, _date).then((pts) {
              tracks[id] = [for (final p in pts) if ((p.accuracy ?? 0) <= 60) LatLng(p.lat, p.lng)];
            }).catchError((Object _) {
              failed++;
            }),
      ]);
      _tracks = tracks;
      try {
        _marks = await StreetRuleService.marksForDate(_date);
      } catch (_) {
        _marks = {};
        failed++;
      }
      _complete = failed == 0 && _rulesOk;
      if (!_complete && mounted) {
        attSnack(context, 'هەندێک زانیاری بار نەکران، ژمارەکان ناتەواون. ئینتەرنێت بپشکنە و نوێی بکەرەوە', ok: false);
      }
    }
    if (mounted) setState(() => _status = 'کۆڵانەکان دەژمێردرێن');
    await Future<void>.delayed(Duration.zero);
    _compute();
    _saveHistory();
  }

  /// 📈 بۆ مێژوو: ڕۆژانی ڕابردوو هەمیشە؛ ئەمڕۆ تەنها کاتێک ڕێڕەو هەبێت
  void _saveHistory() {
    final r = _report, sh = _shift;
    if (_preview || !widget.isAdmin || !_complete || r == null || sh == null) return;
    final n = DateTime.now();
    final today = _date.year == n.year && _date.month == n.month && _date.day == n.day;
    if (today && !_tracks.values.any((t) => t.length > 1)) return;
    CoverageHistoryService.save(_date, sh, r).catchError((Object e) => debugPrint('⚠️ coverage history: $e'));
  }

  void _compute() {
    _report = _streets == null
        ? null
        : computeMissing(
            streets: _streets!, hoods: _hoods, zones: _shiftZones, tracks: _tracks, rules: _rules, marks: _marks);
  }

  Future<void> _reloadDay() async {
    setState(() => _busy = true);
    try {
      await _loadDay();
    } catch (_) {
      _error = 'ڕێڕەو بار نەکرا';
    }
    if (mounted) setState(() => _busy = false);
  }

  void _setShift(String s) {
    if (_shift == s || _busy) return;
    _shift = s;
    _vFilter = null;
    _open = null;
    _cur = -1;
    _reloadDay();
  }

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
    if (d == null) return;
    _date = d;
    _cur = -1;
    await _reloadDay();
  }

  String _vehicleLine(int id) {
    final v = _v(id);
    if (v == null) return '';
    return [v.name, if (v.driverName != null) 'شۆفێر: ${v.driverName}'].join(' • ');
  }

  String _streetName(int wayId) {
    for (final s in _streets ?? const <Street>[]) {
      if (s.id != wayId) continue;
      final near = s.name == null ? _names?.near(s.points[s.points.length ~/ 2]) : null;
      return s.name ?? (near == null ? 'کۆڵانی بێ ناو' : 'کۆڵانێک نزیک $near');
    }
    return 'کۆڵانی بێ ناو';
  }

  bool _noGps(int id) => (_tracks[id]?.length ?? 0) < 2;

  /// گەڕەکەکان بەپێی گەڕان و فلتەری ئۆتۆمبێل
  List<HoodMissing> get _shown {
    final r = _report;
    if (r == null) return const [];
    final q = _q.trim();
    return [
      for (final h in r.hoods)
        if (_vFilter == null || h.vehicleIds.contains(_vFilter))
          if (q.isEmpty ||
              h.hood.contains(q) ||
              h.vehicleIds.any((id) => _vehicleLine(id).contains(q)) ||
              h.streets.any((s) => s.label.contains(q)))
            h,
    ];
  }

  // ── دەستکاری لە نەخشەوە ──
  Future<bool> _act(MissingStreet s, String action, int vehicleId) async {
    if (s.wayId == 0) {
      attSnack(context, 'ئەم کۆڵانە ژمارەی نییە، دەستکاری ناکرێت', ok: false);
      return false;
    }
    try {
      if (!_preview) {
        if (action == 'done') {
          await StreetRuleService.setMark(vehicleId, _date, s.wayId, true);
        } else {
          await StreetRuleService.setRule(s.wayId, action);
        }
      }
      if (action == 'done') {
        (_marks[vehicleId] ??= {}).add(s.wayId);
      } else {
        _rules[s.wayId] = action;
      }
      setState(_compute);
      _saveHistory();
      return true;
    } catch (_) {
      if (mounted) attSnack(context, 'پاشەکەوت نەکرا — ئینتەرنێت بپشکنە', ok: false);
      return false;
    }
  }

  void _openMap(List<MissingStreet> streets, {int focus = 0, List<String>? hoodNames}) {
    final names = hoodNames ?? {for (final s in streets) s.hood}.toList();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => MissingStreetMap(
        streets: streets,
        focus: focus,
        hoods: [for (final h in _hoods) if (names.contains(h.name)) h],
        report: _report!,
        vehicle: _v,
        tracks: _tracks,
        isAdmin: widget.isAdmin,
        onAction: _act,
        onRoute: (id) => _openRoute(id),
      ),
    ));
  }

  void _openRoute(int vehicleId) {
    final v = _v(vehicleId);
    if (v == null) return;
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => VehicleCoverageScreen(vehicle: v, date: _date, shift: _shift, isAdmin: widget.isAdmin),
    ));
  }

  Future<void> _copy(HoodMissing h) async {
    final vs = h.vehicleIds.map(_vehicleLine).join('، ');
    await Clipboard.setData(ClipboardData(text: missingReportText(h, AttendanceService.dmy(_date), vs, near: _near)));
    if (mounted) attSnack(context, 'لیستی «${h.hood}» کۆپی کرا — لە WhatsApp دایبنێ');
  }

  String? _near(MissingStreet s) => s.name == null ? _names?.near(s.at) : null;

  // ── گەڕەکێک: بەرپرسەکان و کۆڵانە ماوەکانی ──
  List<Widget> _hoodBody(HoodMissing h, {required void Function(int i) onStreet, bool panel = false}) => [
        ProPanel(children: [for (final id in h.vehicleIds) if (_v(id) != null) _vehicleRow(id)]),
        const SizedBox(height: 14),
        if (h.streets.isEmpty)
          attEmptyView(Icons.task_alt_rounded, 'هەموو کۆڵانەکان هەڵگیراون')
        else ...[
          ProHeading('کۆڵانە هەڵنەگیراوەکان',
              count: h.streets.length,
              color: AppColors.danger,
              trailing: TextButton.icon(
                key: const Key('hood-copy'),
                onPressed: () => _copy(h),
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('کۆپی'),
              )),
          const SizedBox(height: 4),
          for (final (i, s) in h.streets.indexed) ...[
            CovStreetRow(
              key: Key('mstreet-${s.street}'),
              n: i + 1,
              name: s.label,
              near: _near(s),
              meters: s.meters,
              selected: panel && _cur == i,
              onTap: () => onStreet(i),
            ),
            if (panel && _cur == i && widget.isAdmin) _streetActions(h, i),
          ],
        ],
      ];

  Future<void> _hoodWindow(HoodMissing h) => showAppPage<void>(
        context,
        (ctx) => AppWindow(
          title: 'گەڕەکی ${h.hood}',
          subtitle: AttendanceService.dmy(_date),
          icon: Icons.holiday_village_rounded,
          body: ListView(key: const Key('hood-window'), padding: const EdgeInsets.fromLTRB(16, 14, 16, 24), children: [
            _hoodHead(h),
            const SizedBox(height: 12),
            ..._hoodBody(h, onStreet: (i) {
              Navigator.pop(ctx);
              _openMap(h.streets, focus: i, hoodNames: [h.hood]);
            }),
          ]),
          footer: h.streets.isEmpty
              ? null
              : appWindowButton(
                  key: const Key('hood-map'),
                  label: 'نەخشەی گەڕەک',
                  icon: Icons.map_rounded,
                  onPressed: () {
                    Navigator.pop(ctx);
                    _openMap(h.streets, hoodNames: [h.hood]);
                  }),
        ),
      );

  /// ڕێژە، ژمارەی کۆڵان و درێژی
  Widget _hoodHead(HoodMissing h) => ProCard(
        child: Row(children: [
          CovRing(h.percent, size: 68),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              CovLegend(covDone, 'هەڵگیراو', covKm(h.coveredM)),
              CovLegend(covMiss, '${h.streets.length} کۆڵان ماوە', covKm(h.missingM)),
              if (h.skippedM > 0) CovLegend(covSkip, 'ئۆتۆمبێل ناچێت', covKm(h.skippedM)),
            ]),
          ),
        ]),
      );

  Widget _vehicleRow(int id) {
    final v = _v(id)!;
    final number = ProVehicleBadge.isNumber(v.name);
    return Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(6, 7, 0, 7),
      child: Row(children: [
        ProVehicleBadge(v.name, color: Color(vehicleZoneColor(id)), width: 50, height: 38),
        const SizedBox(width: 11),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.driverName ?? (number ? 'شۆفێری بۆ دانەنراوە' : v.name),
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
            Text(_noGps(id) ? 'لەم ڕۆژەدا GPS ـی نییە' : 'شۆفێر',
                style: TextStyle(fontSize: AppText.sm, color: _noGps(id) ? AppColors.hiVisText : AppColors.muted)),
          ]),
        ),
        IconButton(
          tooltip: 'ڕێڕەوی ئۆتۆمبێل',
          icon: Icon(Icons.alt_route_rounded, color: AppColors.muted),
          onPressed: () => _openRoute(id),
        ),
      ]),
    );
  }

  Widget _streetActions(HoodMissing h, int i) {
    Future<void> go(String action) async {
      final s = h.streets[i];
      if (h.vehicleIds.isEmpty || !await _act(s, action, h.vehicleIds.first) || !mounted) return;
      attSnack(context, action == 'done' ? '«${s.label}» وەک ڕۆیشتووە دیاری کرا' : '«${s.label}»: ${streetRuleKinds[action]}');
      final left = _openHood?.streets.length ?? 0;
      if (left == 0) {
        setState(() => _cur = -1);
      } else {
        _selectStreet(i.clamp(0, left - 1));
      }
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 4, 8, 10),
      child: Row(children: [
        Expanded(
          child: FilledButton.icon(
            key: const Key('ms-done'),
            style: FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: () => go('done'),
            icon: const Icon(Icons.task_alt_rounded, size: 18),
            label: const Text('ڕۆیشتووە', maxLines: 1),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: OutlinedButton.icon(
            key: const Key('ms-narrow'),
            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 8)),
            onPressed: () => go('narrow'),
            icon: const Icon(Icons.compress_rounded, size: 18),
            label: const Text('تەسکە، ناچێت', maxLines: 1),
          ),
        ),
      ]),
    );
  }

  // ── شاشە ──
  void _tapHood(HoodMissing h) {
    if (!ProMapSplit.wide(context)) {
      _hoodWindow(h);
      return;
    }
    setState(() {
      _open = h.hood;
      _cur = -1;
    });
    final pts = _hoods.where((x) => x.name == h.hood).firstOrNull?.points;
    if (pts != null) _fit(pts, 17);
  }

  void _selectStreet(int i) {
    final s = _openHood?.streets.elementAtOrNull(i);
    if (s == null) return;
    setState(() => _cur = i);
    _fit([for (final l in s.lines) ...l], 18, 160);
  }

  void _fit(List<LatLng> pts, double maxZoom, [double pad = 60]) {
    if (pts.length < 2) return;
    try {
      _ctrl.fitCamera(CameraFit.coordinates(coordinates: pts, padding: EdgeInsets.all(pad), maxZoom: maxZoom));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final wide = ProMapSplit.wide(context);
    final r = _report;
    final ready = !_busy && _error == null && r != null;
    return Scaffold(
      backgroundColor: AppColors.paper,
      appBar: ProBar(
        title: const ProBarTitle('کۆڵانە هەڵنەگیراوەکان'),
        actions: [
          if (!wide)
            IconButton(
              key: const Key('ms-map-all'),
              tooltip: 'هەمووی لەسەر نەخشە',
              icon: const Icon(Icons.map_rounded),
              onPressed: !ready || r.hoods.isEmpty
                  ? null
                  : () => _openMap([for (final h in _shown) ...h.streets], hoodNames: [for (final h in _shown) h.hood]),
            ),
          IconButton(
            key: const Key('ms-history'),
            tooltip: 'مێژووی 30 ڕۆژ',
            icon: const Icon(Icons.insights_rounded),
            onPressed: _shift == null
                ? null
                : () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => CoverageHistoryScreen(
                        shift: _shift!,
                        shiftName: _shifts.where((s) => s.key == _shift).map((s) => s.name).firstOrNull ?? '',
                        vehicle: _v,
                        streetName: _streetName,
                      ),
                    )),
          ),
          IconButton(
              key: const Key('ms-refresh'), tooltip: 'نوێکردنەوە', onPressed: _busy ? null : _load, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      body: _error != null
          ? attErrorView(_error!, _load)
          : !wide
              ? RefreshIndicator(onRefresh: _reloadDay, child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 28), children: _list()))
              : ProMapSplit(
                  map: _overview(),
                  panel: (_, _) {
                    final h = ready ? _openHood : null;
                    return h == null
                        ? ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 24), children: _list())
                        : _hoodPanel(h);
                  },
                ),
    );
  }

  Widget _hoodPanel(HoodMissing h) => Column(key: const Key('ms-hood-panel'), crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          padding: const EdgeInsetsDirectional.fromSTEB(4, 8, 14, 8),
          decoration: BoxDecoration(color: AppColors.surface, border: Border(bottom: BorderSide(color: AppColors.line))),
          child: Row(children: [
            IconButton(
              key: const Key('ms-back'),
              tooltip: 'گەڕانەوە بۆ لیست',
              onPressed: () => setState(() {
                _open = null;
                _cur = -1;
              }),
              icon: const Icon(Icons.arrow_back_rounded),
            ),
            Expanded(
              child: Text('گەڕەکی ${h.hood}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
          ]),
        ),
        Expanded(
          child: ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 24), children: [
            _hoodHead(h),
            const SizedBox(height: 12),
            ..._hoodBody(h, onStreet: _selectStreet, panel: true),
          ]),
        ),
      ]);

  /// ناوەڕۆکی لیستەکە: لە مۆبایل پەڕەکە خۆیەتی، لە کۆمپیوتەر پانێڵی لای ڕاست
  List<Widget> _list() {
    final shiftKeys = {for (final z in _zones) z.shift};
    final shifts = [for (final s in _shifts) if (shiftKeys.contains(s.key)) s];
    final date = OutlinedButton.icon(
      key: const Key('ms-date'),
      style: OutlinedButton.styleFrom(backgroundColor: AppColors.surface, padding: const EdgeInsets.symmetric(horizontal: 10)),
      onPressed: _busy ? null : _pickDate,
      icon: const Icon(Icons.calendar_month_rounded, size: 18),
      label: FittedBox(child: Text(AttendanceService.dmy(_date), maxLines: 1)),
    );
    final head = [
      Row(children: [
        Expanded(flex: 3, child: date),
        if (shifts.length > 1) ...[
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: const ButtonStyle(visualDensity: VisualDensity.compact),
              segments: [
                for (final s in shifts)
                  ButtonSegment(value: s.key, label: Text(s.name.replaceFirst('شەفتی ', ''), key: Key('ms-shift-${s.key}'), maxLines: 1)),
              ],
              selected: {?_shift},
              emptySelectionAllowed: true,
              onSelectionChanged: (x) => _setShift(x.first),
            ),
          ),
        ],
      ]),
      const SizedBox(height: 12),
    ];
    if (_busy) {
      return [
        ...head,
        const ProLoading(height: 180),
        Text(_status ?? '', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
      ];
    }
    final r = _report;
    final zones = widget.isAdmin && !_preview
        ? () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const VehicleZonesScreen()));
            _load();
          }
        : null;
    if (r == null || r.hoods.isEmpty) {
      return [
        ...head,
        attEmptyView(Icons.wrong_location_outlined, 'بۆ ئەم شەفتە هیچ گەڕەکێک بە ئۆتۆمبێلێکەوە نەبەستراوە'),
        if (r != null && r.unmapped.isNotEmpty) ...[_unmapped(r), const SizedBox(height: 12)],
        Center(
          child: FilledButton.icon(
            key: const Key('ms-zones'),
            onPressed: zones,
            icon: const Icon(Icons.edit_location_alt_rounded),
            label: const Text('گەڕەکی ئۆتۆمبێلەکان دیاری بکە'),
          ),
        ),
      ];
    }
    final vIds = {for (final z in _shiftZones) z.vehicleId}.toList()..sort((a, b) => (_v(a)?.name ?? '').compareTo(_v(b)?.name ?? ''));
    final shown = _shown;
    final free = _hoods.length - {for (final z in _shiftZones) z.hood}.length;
    return [
      ...head,
      _summary(r),
      const SizedBox(height: 10),
      if (free > 0 && widget.isAdmin) ...[
        CovNote(Icons.info_outline_rounded, '$free گەڕەک لەم شەفتەدا ئۆتۆمبێلیان بۆ دیاری نەکراوە و لێرە ناژمێردرێن.',
            action: zones == null ? null : 'دیاریان بکە', onTap: zones, color: AppColors.muted),
        const SizedBox(height: 10),
      ],
      if (r.unmapped.isNotEmpty) ...[_unmapped(r), const SizedBox(height: 10)],
      TextField(
        key: const Key('ms-search'),
        onChanged: (v) => setState(() => _q = v),
        decoration: const InputDecoration(
          hintText: 'گەڕان: گەڕەک، کۆڵان، ئۆتۆمبێل…',
          prefixIcon: Icon(Icons.search_rounded),
        ),
      ),
      if (vIds.length > 1) ...[
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            for (final id in [null, ...vIds])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: ChoiceChip(
                  key: Key('ms-veh-${id ?? 'all'}'),
                  showCheckmark: false,
                  label: Text(id == null ? 'هەموو' : _v(id)?.name ?? '$id'),
                  selected: _vFilter == id,
                  selectedColor: id == null ? null : AppColors.fill(Color(vehicleZoneColor(id))),
                  onSelected: (_) => setState(() => _vFilter = id),
                ),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 10),
      if (shown.isEmpty) attEmptyView(Icons.search_off_rounded, 'هیچ شتێک نەدۆزرایەوە'),
      for (final h in shown) Padding(padding: const EdgeInsets.only(bottom: 8), child: _hoodCard(h)),
    ];
  }

  Widget _unmapped(MissingReport r) =>
      CovNote(Icons.map_outlined, 'نەخشەی کۆڵانی ئەم گەڕەکانە هێشتا نییە: ${r.unmapped.join('، ')}', color: AppColors.muted);

  Widget _summary(MissingReport r) {
    final done = r.hoods.where((h) => h.streets.isEmpty).length;
    final noGps = {for (final z in _shiftZones) z.vehicleId}.where(_noGps).length;
    return ProCard(
      child: Row(children: [
        CovRing(r.percent, size: 86, textKey: const Key('ms-percent')),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.streetCount} کۆڵان هەڵنەگیراوە',
                key: const Key('ms-count'), style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
            const SizedBox(height: 2),
            Text('${covKm(r.missingM)} لە ${covKm(r.totalM)} • ${r.hoods.length} گەڕەک',
                style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            if (done > 0 || noGps > 0) ...[
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                if (done > 0) ProTag('$done گەڕەک تەواو', color: AppColors.present, icon: Icons.check_rounded),
                if (noGps > 0) ProTag('$noGps ئۆتۆمبێل بێ GPS', color: AppColors.hiVisText, icon: Icons.gps_off_rounded),
              ]),
            ],
          ]),
        ),
      ]),
    );
  }

  Widget _hoodCard(HoodMissing h) {
    final c = covColor(h.percent);
    return ProCard(
      inkKey: Key('mhood-${h.hood}'),
      radius: AppRadius.lg,
      accent: c,
      padding: const EdgeInsets.fromLTRB(14, 11, 14, 12),
      onTap: () => _tapHood(h),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          Expanded(
            child: Text(h.hood, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md)),
          ),
          Text('${h.percent.round()}٪', style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.onTint(c))),
        ]),
        const SizedBox(height: 7),
        ProMeter(h.percent / 100, color: c),
        const SizedBox(height: 7),
        Text(
          h.streets.isEmpty ? 'هەموو کۆڵانەکان هەڵگیراون' : '${h.streets.length} کۆڵان ماوە • ${covKm(h.missingM)}',
          style: TextStyle(fontSize: AppText.sm, color: h.streets.isEmpty ? AppColors.onTint(AppColors.present) : AppColors.muted),
        ),
        for (final id in h.vehicleIds)
          if (_v(id) != null)
            Padding(
              padding: const EdgeInsets.only(top: 3),
              child: Row(children: [
                ProSwatch(Color(vehicleZoneColor(id))),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(_vehicleLine(id),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ),
                if (_noGps(id)) Tooltip(message: 'لەم ڕۆژەدا GPS ـی نییە', child: Icon(Icons.gps_off_rounded, size: 15, color: AppColors.hiVisText)),
              ]),
            ),
      ]),
    );
  }

  // ── کۆمپیوتەر: هەموو گەڕەکەکان لەسەر یەک نەخشە ──
  Widget _overview() {
    final r = _busy ? null : _report;
    final byName = {for (final h in r?.hoods ?? const <HoodMissing>[]) h.hood: h};
    final open = _busy ? null : _openHood;
    final cur = _cur < 0 ? null : open?.streets.elementAtOrNull(_cur);
    final hoods = [..._hoods]..sort((a, b) {
        int rank(Neighborhood h) => h.name == _open ? 0 : byName.containsKey(h.name) ? 1 : 2;
        return rank(a).compareTo(rank(b));
      });
    final first = byName.isEmpty ? const <LatLng>[] : [for (final h in _hoods) if (byName.containsKey(h.name)) ...h.points];
    return Stack(children: [
      Positioned.fill(
        child: mapWithNotice(
          controls: false,
          FlutterMap(
            key: ValueKey('ms-map-${first.length > 2}'),
            mapController: _ctrl,
            options: MapOptions(
              initialCenter: kalarCenter,
              initialZoom: 14,
              initialCameraFit: first.length > 2
                  ? CameraFit.coordinates(coordinates: first, padding: const EdgeInsets.all(60), maxZoom: 16)
                  : null,
              backgroundColor: AppColors.wash,
            ),
            children: [
              osmTiles(),
              MouseRegion(
                hitTestBehavior: HitTestBehavior.deferToChild,
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    final h = byName[_hoodHit.value?.hitValues.firstOrNull];
                    if (h != null) _tapHood(h);
                  },
                  child: PolygonLayer<String>(hitNotifier: _hoodHit, polygons: [
                    for (final h in hoods.reversed)
                      Polygon<String>(
                        points: h.points,
                        hitValue: h.name,
                        color: byName.containsKey(h.name) ? const Color(0x1FFFFFFF) : const Color(0x05FFFFFF),
                        borderColor: Colors.white.withValues(alpha: h.name == _open ? 1 : (byName.containsKey(h.name) ? .75 : .3)),
                        borderStrokeWidth: h.name == _open ? 3 : (byName.containsKey(h.name) ? 1.8 : 1),
                      ),
                  ]),
                ),
              ),
              PolylineLayer(polylines: [
                for (final h in byName.values)
                  for (final l in h.doneLines) Polyline(points: l, color: covDone, strokeWidth: open == h ? 4 : 2.6, strokeCap: StrokeCap.round),
              ]),
              MouseRegion(
                hitTestBehavior: HitTestBehavior.deferToChild,
                cursor: SystemMouseCursors.click,
                child: GestureDetector(
                  onTap: () {
                    final hit = _streetHit.value?.hitValues.firstOrNull;
                    if (hit == null) return;
                    if (_open != hit.$1) setState(() => _open = hit.$1);
                    _selectStreet(hit.$2);
                  },
                  child: PolylineLayer<(String, int)>(hitNotifier: _streetHit, minimumHitbox: 12, polylines: [
                    for (final h in byName.values)
                      for (final (i, s) in h.streets.indexed)
                        if (s != cur)
                          for (final l in s.lines)
                            Polyline<(String, int)>(
                              points: l,
                              color: covMiss,
                              strokeWidth: open == h ? 4.5 : 2.8,
                              strokeCap: StrokeCap.round,
                              hitValue: (h.hood, i),
                            ),
                  ]),
                ),
              ),
              if (cur != null) ...[
                PolylineLayer(polylines: [
                  for (final l in cur.lines)
                    Polyline(
                        points: l, color: covMiss, strokeWidth: 8, borderStrokeWidth: 3, borderColor: Colors.white, strokeCap: StrokeCap.round),
                ]),
                MarkerLayer(markers: [pinMarker(cur.at, color: covMiss)]),
              ],
              if (open == null)
                ProLabelLayer([
                  for (final h in hoods)
                    ProLabel(h.center, h.name,
                        color: byName[h.name] == null ? null : covColor(byName[h.name]!.percent),
                        sub: byName[h.name] == null ? null : '${byName[h.name]!.percent.round()}٪',
                        onTap: byName[h.name] == null ? null : () => _tapHood(byName[h.name]!)),
                ]),
            ],
          ),
        ),
      ),
      const Positioned(top: 4, left: 12, right: 12, child: Center(child: MapTilesNotice())),
      PositionedDirectional(end: 12, bottom: 26, child: _mapTools(first)),
      if (byName.isNotEmpty) const PositionedDirectional(start: 12, bottom: 26, child: _MapKey()),
    ]);
  }

  Widget _mapTools(List<LatLng> all) => ValueListenableBuilder<MapStyle>(
        valueListenable: mapStyle,
        builder: (_, st, _) => ProMapTools([
          (const Key('ms-style'), mapStyleIcon(st), 'جۆری نەخشە', () => pickMapStyle(context)),
          (const Key('ms-fit'), Icons.center_focus_strong_rounded, 'هەموو گەڕەکەکان', all.length < 3 ? null : () => _fit(all, 16)),
        ]),
      );
}

/// واتای ڕەنگەکانی سەر نەخشە
class _MapKey extends StatelessWidget {
  const _MapKey();

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: Material(
          color: AppColors.surface,
          elevation: 3,
          shadowColor: const Color(0x33000000),
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final (i, (c, t)) in const [(covDone, 'هەڵگیراو'), (covMiss, 'هەڵنەگیراو')].indexed) ...[
                if (i > 0) const SizedBox(width: 14),
                Container(width: 18, height: 5, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 6),
                Text(t, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
              ],
            ]),
          ),
        ),
      );
}

/// 🗺️ نیشاندانی کۆڵانە هەڵنەگیراوەکان لەسەر نەخشە، یەک یەک
class MissingStreetMap extends StatefulWidget {
  const MissingStreetMap({
    super.key,
    required this.streets,
    required this.hoods,
    required this.report,
    required this.vehicle,
    required this.tracks,
    required this.onAction,
    required this.onRoute,
    this.focus = 0,
    this.isAdmin = true,
  });

  final List<MissingStreet> streets;
  final List<Neighborhood> hoods;
  final MissingReport report;
  final Vehicle? Function(int id) vehicle;
  final Map<int, List<LatLng>> tracks;
  final Future<bool> Function(MissingStreet s, String action, int vehicleId) onAction;
  final void Function(int vehicleId) onRoute;
  final int focus;
  final bool isAdmin;

  @override
  State<MissingStreetMap> createState() => _MissingStreetMapState();
}

class _MissingStreetMapState extends State<MissingStreetMap> {
  late final List<MissingStreet> _list = [...widget.streets];
  late int _i = widget.focus.clamp(0, _list.isEmpty ? 0 : _list.length - 1);
  final _ctrl = MapController();
  final _hit = LayerHitNotifier<int>(null);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

  MissingStreet? get _cur => _list.isEmpty ? null : _list[_i];

  List<int> _vehiclesOf(MissingStreet s) {
    for (final h in widget.report.hoods) {
      if (h.hood == s.hood) return h.vehicleIds;
    }
    return const [];
  }

  void _fit() {
    final s = _cur;
    final pts = s == null ? <LatLng>[for (final h in widget.hoods) ...h.points] : [for (final g in s.segs) ...[g.$1, g.$2]];
    if (pts.length < 2) return;
    try {
      _ctrl.fitCamera(CameraFit.coordinates(
          coordinates: pts, padding: const EdgeInsets.fromLTRB(60, 60, 60, 280), maxZoom: s == null ? 16 : 18));
    } catch (_) {}
  }

  void _go(int d) {
    if (_list.isEmpty) return;
    setState(() => _i = (_i + d) % _list.length);
    _fit();
  }

  void _onTap() {
    final hits = _hit.value?.hitValues;
    if (hits == null || hits.isEmpty) return;
    setState(() => _i = hits.first);
    _fit();
  }

  Future<void> _do(String action) async {
    final s = _cur;
    if (s == null) return;
    final vs = _vehiclesOf(s);
    if (vs.isEmpty) return;
    final ok = await widget.onAction(s, action, vs.first);
    if (!ok || !mounted) return;
    attSnack(context, action == 'done' ? '«${s.label}» وەک ڕۆیشتووە دیاری کرا' : '«${s.label}»: ${streetRuleKinds[action]}');
    setState(() {
      _list.removeAt(_i);
      if (_i >= _list.length) _i = 0;
    });
    _fit();
  }

  @override
  Widget build(BuildContext context) {
    final cur = _cur;
    final vIds = {for (final h in widget.hoods) ...?widget.report.hoods.where((r) => r.hood == h.name).firstOrNull?.vehicleIds};
    return Scaffold(
      appBar: ProBar(
        title: ProBarTitle(widget.hoods.length == 1 ? 'گەڕەکی ${widget.hoods.first.name}' : 'کۆڵانە هەڵنەگیراوەکان'),
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsetsDirectional.only(end: 16),
              child: Text(_list.isEmpty ? '0' : '${_i + 1} لە ${_list.length}',
                  key: const Key('msm-pos'),
                  style: TextStyle(color: Theme.of(context).appBarTheme.foregroundColor, fontWeight: FontWeight.w800)),
            ),
          ),
        ],
      ),
      body: Stack(children: [
        mapWithNotice(
          FlutterMap(
            mapController: _ctrl,
            options: MapOptions(initialCenter: kalarCenter, initialZoom: 15, backgroundColor: AppColors.wash),
            children: [
              osmTiles(),
              PolygonLayer(polygons: [
                for (final h in widget.hoods)
                  Polygon(
                    points: h.points,
                    color: const Color(0x10FFFFFF),
                    borderColor: const Color(0xAAFFFFFF),
                    borderStrokeWidth: 1.6,
                  ),
              ]),
              PolylineLayer(polylines: [
                for (final id in vIds)
                  if ((widget.tracks[id]?.length ?? 0) > 1)
                    Polyline(points: widget.tracks[id]!, color: const Color(0x55FFFFFF), strokeWidth: 1.6),
              ]),
              GestureDetector(
                onTap: _onTap,
                child: PolylineLayer<int>(
                  hitNotifier: _hit,
                  minimumHitbox: 16,
                  polylines: [
                    for (var k = 0; k < _list.length; k++)
                      if (k != _i)
                        for (final line in _list[k].lines)
                          Polyline<int>(
                            points: line,
                            color: covMiss.withValues(alpha: .6),
                            strokeWidth: 4,
                            strokeCap: StrokeCap.round,
                            hitValue: k,
                          ),
                  ],
                ),
              ),
              if (cur != null)
                PolylineLayer(polylines: [
                  for (final line in cur.lines)
                    Polyline(
                      points: line,
                      color: covMiss,
                      strokeWidth: 8,
                      borderStrokeWidth: 3,
                      borderColor: Colors.white,
                      strokeCap: StrokeCap.round,
                    ),
                ]),
              if (cur != null)
                MarkerLayer(markers: [pinMarker(cur.at, color: covMiss)]),
            ],
          ),
          controls: false,
        ),
        const Positioned(top: 4, left: 12, right: 12, child: Center(child: MapTilesNotice())),
        Align(
          alignment: Alignment.bottomCenter,
          child: SafeArea(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Padding(padding: const EdgeInsets.all(12), child: _card2(cur)),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _card2(MissingStreet? s) {
    if (s == null) {
      return ProCard(
        padding: const EdgeInsets.all(20),
        child: Text('🎉 هیچ کۆڵانێکی هەڵنەگیراو نەماوە',
            textAlign: TextAlign.center, style: TextStyle(color: AppColors.onTint(AppColors.present), fontWeight: FontWeight.w800)),
      );
    }
    final vs = _vehiclesOf(s);
    return ProCard(
      key: const Key('msm-card'),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton.filledTonal(
            style: IconButton.styleFrom(backgroundColor: AppColors.mint, foregroundColor: AppColors.deepText),
            tooltip: 'پێشوو',
            key: const Key('msm-prev'),
            onPressed: _list.length > 1 ? () => _go(-1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Column(children: [
              Text(s.label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
              Text('${s.hood} • ${covKm(s.meters)} ماوە',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.fg(AppColors.danger), fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            ]),
          ),
          IconButton.filledTonal(
            style: IconButton.styleFrom(backgroundColor: AppColors.mint, foregroundColor: AppColors.deepText),
            tooltip: 'دواتر',
            key: const Key('msm-next'),
            onPressed: _list.length > 1 ? () => _go(1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ]),
        const SizedBox(height: 4),
        for (final id in vs)
          if (widget.vehicle(id) case final v?)
            Row(children: [
              const SizedBox(width: 4),
              ProSwatch(Color(vehicleZoneColor(id))),
              const SizedBox(width: 8),
              Expanded(
                child: Text([v.label, if (v.driverName != null) 'شۆفێر: ${v.driverName}'].join(' • '),
                    overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
              ),
              TextButton(
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                onPressed: () => widget.onRoute(id),
                child: const Text('ڕێڕەو'),
              ),
            ]),
        if (widget.isAdmin) ...[
          const SizedBox(height: 6),
          Row(children: [
            Expanded(
              child: FilledButton.icon(
                key: const Key('msm-done'),
                style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => _do('done'),
                icon: const Icon(Icons.task_alt_rounded, size: 18),
                label: const FittedBox(child: Text('ڕۆیشتووە')),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                key: const Key('msm-narrow'),
                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46), padding: const EdgeInsets.symmetric(horizontal: 8)),
                onPressed: () => _do('narrow'),
                icon: const Icon(Icons.compress_rounded, size: 18),
                label: const FittedBox(child: Text('تەسکە، ناچێت')),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}
