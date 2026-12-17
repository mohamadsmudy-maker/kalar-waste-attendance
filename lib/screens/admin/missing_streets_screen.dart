// lib/screens/admin/missing_streets_screen.dart
//
// 🧹 کۆڵانە هەڵنەگیراوەکان: بۆ ڕۆژ و شەفتێک، گەڕەک بە گەڕەک، لەگەڵ سەیارە و
// شۆفێری هەر گەڕەکێک. دەستلێدان لە کۆڵانێک ← لەسەر نەخشە نیشان دەدرێت.
import '../../theme.dart';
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
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show kalarCenter, mapWithNotice, osmTiles;
import 'coverage_history_screen.dart';
import 'vehicle_coverage_screen.dart';
import '../../widgets/app_sheet.dart';

Color get _ink => AppColors.fg(Color(0xFF1B2030));
const _panel = Color(0xFF232838);
const _card = Color(0xFF2A3042);
const _soft = Color(0xFFB9C0D4);
const _green = Color(0xFF34D399);
const _red = Color(0xFFFF5A5F);
const _amber = Color(0xFFFFB547);
const _mint = Color(0xFFA7F3D0);

String _km(double m) => m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} م';

Color _pctColor(double p) => p >= 90 ? _green : (p >= 60 ? _amber : _red);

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
  MissingReport? _report;
  String _q = '';
  int? _vFilter;
  bool _busy = true;
  String? _status;
  String? _error;

  bool get _preview => widget.streets != null;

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
        setState(() => _status = 'گەڕەک و سەیارەکان بار دەکرێن');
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
        if (!StreetService.loaded && mounted) setState(() => _status = 'نەخشەی کۆڵانەکان دادەبەزێت (تەنها جاری یەکەم)');
        _streets = await StreetService.load();
        // سێرڤەر نەخشەی کۆڵانەکانی پێویستە بۆ ژماردنی خۆکار (یەکجار، لە پشتەوە)
        if (widget.isAdmin) unawaited(StreetServerSync.ensure(_streets!));
        try {
          _rules = await StreetRuleService.rules();
        } catch (_) {}
      }
      _shift ??= _shifts.where((s) => _zones.any((z) => z.shift == s.key)).map((s) => s.key).firstOrNull ??
          (_shifts.isEmpty ? null : _shifts.first.key);
      await _loadDay();
    } catch (e) {
      _error = _streets == null
          ? 'نەخشەی کۆڵانەکان دانەبەزی — ئینتەرنێت بپشکنە و دووبارە هەوڵ بدەوە'
          : 'بار نەکرا — ئینتەرنێت بپشکنە';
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

  /// ڕێڕەوی شۆفێری هەموو سەیارەکانی شەفتەکە
  Future<void> _loadDay() async {
    if (_preview) {
      _tracks = {...?widget.tracks};
      _marks = {for (final e in (widget.marks ?? const <int, Set<int>>{}).entries) e.key: {...e.value}};
    } else {
      if (mounted) setState(() => _status = 'ڕێڕەوی سەیارەکان بار دەکرێت');
      final ids = {for (final z in _shiftZones) z.vehicleId};
      final tracks = <int, List<LatLng>>{};
      await Future.wait([
        for (final id in ids)
          if (_v(id)?.driverId != null)
            AttendanceService.workerTrack(_v(id)!.driverId!, _date).then((pts) {
              tracks[id] = [for (final p in pts) if ((p.accuracy ?? 0) <= 60) LatLng(p.lat, p.lng)];
            }).catchError((_) {}),
      ]);
      _tracks = tracks;
      try {
        _marks = await StreetRuleService.marksForDate(_date);
      } catch (_) {
        _marks = {};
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
    if (_preview || !widget.isAdmin || r == null || sh == null) return;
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

  Future<void> _pickDate() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
    if (d == null) return;
    _date = d;
    await _reloadDay();
  }

  String _vehicleLine(int id) {
    final v = _v(id);
    if (v == null) return '';
    return [v.name, if (v.driverName != null) 'شۆفێر: ${v.driverName}'].join(' • ');
  }

  String _streetName(int wayId) {
    for (final s in _streets ?? const <Street>[]) {
      if (s.id == wayId) return s.name ?? 'کۆڵانی بێ ناو';
    }
    return 'کۆڵانی بێ ناو';
  }

  bool _noGps(int id) => (_tracks[id]?.length ?? 0) < 2;

  /// گەڕەکەکان بەپێی گەڕان و فلتەری سەیارە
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
    await Clipboard.setData(ClipboardData(text: missingReportText(h, AttendanceService.dmy(_date), vs)));
    if (mounted) attSnack(context, 'لیستی «${h.hood}» کۆپی کرا — لە WhatsApp دایبنێ');
  }

  // ── پەنجەرەی گەڕەک ──
  Future<void> _hoodWindow(HoodMissing h) async {
    await showAppSheet<void>(
      context: context,
      backgroundColor: _panel,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 720),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .86,
        maxChildSize: .95,
        minChildSize: .4,
        builder: (ctx, sc) => StatefulBuilder(builder: (ctx, setSheet) {
          final pc = _pctColor(h.percent);
          return ListView(
            key: const Key('hood-window'),
            controller: sc,
            padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
            children: [
              Row(children: [
                Container(
                  width: 50,
                  height: 50,
                  decoration: BoxDecoration(color: pc.withValues(alpha: .18), borderRadius: BorderRadius.circular(AppRadius.lg)),
                  child: Icon(Icons.holiday_village_rounded, color: pc, size: 26),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('گەڕەکی ${h.hood}',
                        style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
                    Text(AttendanceService.dmy(_date), style: const TextStyle(color: _soft, fontSize: AppText.sm)),
                  ]),
                ),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                _stat('${h.streets.length}', 'کۆڵان', _red),
                const SizedBox(width: 8),
                _stat(_km(h.missingM), 'هەڵنەگیراو', _red),
                const SizedBox(width: 8),
                _stat('${h.percent.round()}٪', 'هەڵگیراوە', pc),
              ]),
              const SizedBox(height: 14),
              const Text('بەرپرسی گەڕەکەکە', style: TextStyle(color: _soft, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              const SizedBox(height: 8),
              for (final id in h.vehicleIds) _vehicleRow(id),
              const SizedBox(height: 10),
              Row(children: [
                Expanded(
                  child: _btn(Icons.map_rounded, 'نەخشەی گەڕەک', _green, key: 'hood-map', () {
                    Navigator.pop(ctx);
                    _openMap(h.streets, hoodNames: [h.hood]);
                  }),
                ),
                const SizedBox(width: 8),
                Expanded(child: _btn(Icons.copy_rounded, 'کۆپیکردنی لیست', const Color(0xFF60A5FA), () => _copy(h))),
              ]),
              const SizedBox(height: 16),
              Text('کۆڵانە هەڵنەگیراوەکان (${h.streets.length})',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              const SizedBox(height: 8),
              if (h.streets.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(20),
                  child: Text('🎉 هەموو کۆڵانەکان هەڵگیراون', textAlign: TextAlign.center, style: TextStyle(color: _green)),
                ),
              for (var i = 0; i < h.streets.length; i++)
                _streetRow(h.streets[i], i + 1, () {
                  Navigator.pop(ctx);
                  _openMap(h.streets, focus: i, hoodNames: [h.hood]);
                }),
            ],
          );
        }),
      ),
    );
  }

  Widget _stat(String v, String l, Color c) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Column(children: [
            FittedBox(child: Text(v, style: TextStyle(color: c, fontSize: AppText.xl, fontWeight: FontWeight.w900))),
            Text(l, style: const TextStyle(color: _soft, fontSize: AppText.xs)),
          ]),
        ),
      );

  Widget _btn(IconData icon, String label, Color c, VoidCallback onTap, {String? key}) => Material(
        color: c.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          key: key == null ? null : Key(key),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: c, size: 20),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ]),
          ),
        ),
      );

  Widget _vehicleRow(int id) {
    final v = _v(id);
    if (v == null) return const SizedBox.shrink();
    final c = Color(vehicleZoneColor(id));
    final noGps = _noGps(id);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Row(children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(AppRadius.md)),
          child: const Icon(Icons.local_shipping_rounded, color: Colors.white, size: 18),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.label, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            Text(v.driverName == null ? 'شۆفێری بۆ دانەنراوە' : 'شۆفێر: ${v.driverName}',
                style: const TextStyle(color: _soft, fontSize: AppText.sm)),
          ]),
        ),
        if (noGps)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: _amber.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: const Text('GPS نییە', style: TextStyle(color: _amber, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
          ),
        IconButton(
          tooltip: 'ڕێڕەوی سەیارە',
          icon: const Icon(Icons.route_rounded, color: _soft),
          onPressed: () => _openRoute(id),
        ),
      ]),
    );
  }

  Widget _streetRow(MissingStreet s, int n, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Material(
          color: _card,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            key: Key('mstreet-${s.street}'),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              child: Row(children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: _red.withValues(alpha: .16), shape: BoxShape.circle),
                  child: Text('$n', style: const TextStyle(color: _red, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(s.label,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                ),
                Text(_km(s.meters), style: const TextStyle(color: _red, fontWeight: FontWeight.w800)),
                const SizedBox(width: 6),
                const Icon(Icons.place_rounded, color: _soft, size: 18),
              ]),
            ),
          ),
        ),
      );

  // ── شاشە ──
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ink,
      body: SafeArea(
        child: Column(children: [
          _top(),
          Expanded(child: _body()),
        ]),
      ),
    );
  }

  Widget _top() {
    final shiftKeys = {for (final z in _zones) z.shift};
    final vIds = {for (final z in _shiftZones) z.vehicleId}.toList()..sort();
    return Container(
      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
      decoration: const BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(AppRadius.xl)),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          IconButton(tooltip: 'گەڕانەوە', 
            icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
            onPressed: () => Navigator.maybePop(context),
          ),
          const Expanded(
            child: Text('کۆڵانە هەڵنەگیراوەکان',
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
          ),
          ActionChip(
            key: const Key('ms-date'),
            avatar: const Icon(Icons.calendar_month_rounded, size: 18, color: _soft),
            label: Text(AttendanceService.dmy(_date)),
            labelStyle: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800),
            backgroundColor: _card,
            side: BorderSide.none,
            visualDensity: VisualDensity.compact,
            onPressed: _busy ? null : _pickDate,
          ),
          IconButton(
            key: const Key('ms-history'),
            tooltip: 'مێژووی ٣٠ ڕۆژ',
            icon: const Icon(Icons.insights_rounded, color: Color(0xFF9DB4FF)),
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
            key: const Key('ms-map-all'),
            tooltip: 'هەمووی لەسەر نەخشە',
            icon: const Icon(Icons.map_rounded, color: _green),
            onPressed: _report == null || _busy
                ? null
                : () => _openMap([for (final h in _shown) ...h.streets], hoodNames: [for (final h in _shown) h.hood]),
          ),
        ]),
        if (_shifts.length > 1)
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final s in _shifts)
                if (shiftKeys.contains(s.key))
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 6),
                    child: ChoiceChip(
                      key: Key('ms-shift-${s.key}'),
                      label: Text(s.name),
                      selected: _shift == s.key,
                      showCheckmark: false,
                      labelStyle: TextStyle(color: _shift == s.key ? Colors.white : _soft, fontWeight: FontWeight.w800),
                      backgroundColor: _card,
                      selectedColor: const Color(0xFF4F5BD5),
                      side: BorderSide.none,
                      onSelected: (_) {
                        if (_shift == s.key || _busy) return;
                        _shift = s.key;
                        _vFilter = null;
                        _reloadDay();
                      },
                    ),
                  ),
            ]),
          ),
        const SizedBox(height: 6),
        TextField(
          key: const Key('ms-search'),
          onChanged: (v) => setState(() => _q = v),
          style: const TextStyle(color: Colors.white),
          decoration: InputDecoration(
            isDense: true,
            filled: true,
            fillColor: _card,
            hintText: 'گەڕان: گەڕەک، کۆڵان، سەیارە یان شۆفێر',
            hintStyle: const TextStyle(color: _soft),
            prefixIcon: const Icon(Icons.search_rounded, color: _soft),
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
          ),
        ),
        if (vIds.length > 1) ...[
          const SizedBox(height: 6),
          SizedBox(
            height: 36,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              _vChip(null, 'هەموو سەیارەکان'),
              for (final id in vIds) _vChip(id, _v(id)?.name ?? '$id'),
            ]),
          ),
        ],
      ]),
    );
  }

  Widget _vChip(int? id, String label) {
    final sel = _vFilter == id;
    final c = id == null ? const Color(0xFF5B6478) : Color(vehicleZoneColor(id));
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 6),
      child: ChoiceChip(
        key: Key('ms-veh-${id ?? 'all'}'),
        avatar: id == null ? null : CircleAvatar(backgroundColor: c, radius: 6),
        label: Text(label),
        selected: sel,
        showCheckmark: false,
        visualDensity: VisualDensity.compact,
        labelStyle: TextStyle(color: sel ? Colors.white : _soft, fontWeight: FontWeight.w800, fontSize: AppText.sm),
        backgroundColor: _card,
        selectedColor: c.withValues(alpha: .55),
        side: BorderSide.none,
        onSelected: (_) => setState(() => _vFilter = id),
      ),
    );
  }

  Widget _body() {
    if (_busy) {
      return Center(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const CircularProgressIndicator(color: _green),
          const SizedBox(height: 14),
          Text(_status ?? '', style: const TextStyle(color: _soft)),
        ]),
      );
    }
    if (_error != null) return Theme(data: ThemeData.dark(), child: attErrorView(_error!, _load));
    final r = _report;
    if (r == null || r.hoods.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(30),
          child: Text('بۆ ئەم شەفتە هیچ گەڕەکێک بە سەیارەیەکەوە نەبەستراوە.\nلە «گەڕەکی سەیارەکان» دایبنێ.',
              textAlign: TextAlign.center, style: TextStyle(color: _soft, height: 1.6)),
        ),
      );
    }
    final shown = _shown;
    return RefreshIndicator(
      onRefresh: _reloadDay,
      child: LayoutBuilder(builder: (context, c) {
        final cols = c.maxWidth >= 1100 ? 3 : (c.maxWidth >= 700 ? 2 : 1);
        final w = (c.maxWidth - 28 - 10 * (cols - 1)) / cols;
        return ListView(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 30),
          children: [
            _hero(r),
            const SizedBox(height: 14),
            if (shown.isEmpty)
              const Padding(
                padding: EdgeInsets.all(30),
                child: Text('هیچ شتێک نەدۆزرایەوە', textAlign: TextAlign.center, style: TextStyle(color: _soft)),
              ),
            Wrap(spacing: 10, runSpacing: 10, children: [
              for (final h in shown) SizedBox(width: w, child: _hoodCard(h)),
            ]),
          ],
        );
      }),
    );
  }

  Widget _hero(MissingReport r) {
    final pc = _pctColor(r.percent);
    final done = r.hoods.where((h) => h.streets.isEmpty).length;
    final noGps = {for (final z in _shiftZones) z.vehicleId}.where(_noGps).length;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.xl),
        gradient: const LinearGradient(colors: [Color(0xFF3A1E27), Color(0xFF232838)]),
        border: Border.all(color: _red.withValues(alpha: .35)),
      ),
      child: Row(children: [
        SizedBox(
          width: 86,
          height: 86,
          child: Stack(alignment: Alignment.center, children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: r.percent / 100,
                strokeWidth: 9,
                backgroundColor: _red.withValues(alpha: .25),
                color: pc,
              ),
            ),
            Text('${r.percent.round()}٪',
                key: const Key('ms-percent'),
                style: const TextStyle(color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w900)),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.streetCount} کۆڵان هەڵنەگیراوە',
                key: const Key('ms-count'),
                style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text('${_km(r.missingM)} لە ${_km(r.totalM)} • ${r.hoods.length} گەڕەک',
                style: const TextStyle(color: _soft, fontSize: AppText.sm)),
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (done > 0) _pill('$done گەڕەک تەواو', _green),
              if (noGps > 0) _pill('$noGps سەیارە GPS ـی نییە', _amber),
            ]),
          ]),
        ),
      ]),
    );
  }

  Widget _pill(String t, Color c) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
        decoration: BoxDecoration(color: c.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Text(t, style: TextStyle(color: c, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
      );

  Widget _hoodCard(HoodMissing h) {
    final pc = _pctColor(h.percent);
    return Material(
      color: _panel,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: InkWell(
        key: Key('mhood-${h.hood}'),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        onTap: () => _hoodWindow(h),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(h.hood,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
                  Text(
                    h.streets.isEmpty ? 'هەموو کۆڵانەکان هەڵگیراون' : '${h.streets.length} کۆڵان • ${_km(h.missingM)} هەڵنەگیراوە',
                    style: TextStyle(color: h.streets.isEmpty ? _green : _soft, fontSize: AppText.sm),
                  ),
                ]),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(color: pc.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Text('${h.percent.round()}٪', style: TextStyle(color: pc, fontWeight: FontWeight.w900)),
              ),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: h.percent / 100,
                minHeight: 7,
                color: pc,
                backgroundColor: _red.withValues(alpha: .22),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final id in h.vehicleIds)
                if (_v(id) != null)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: Color(vehicleZoneColor(id)).withValues(alpha: .2),
                      borderRadius: BorderRadius.circular(AppRadius.md),
                      border: Border.all(color: Color(vehicleZoneColor(id)).withValues(alpha: .6)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.local_shipping_rounded, size: 14, color: Colors.white),
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 220),
                        child: Text(_vehicleLine(id),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w700)),
                      ),
                      if (_noGps(id)) ...[
                        const SizedBox(width: 4),
                        const Icon(Icons.gps_off_rounded, size: 13, color: _amber),
                      ],
                    ]),
                  ),
            ]),
            if (h.streets.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final s in h.streets.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    const Icon(Icons.circle, size: 7, color: _red),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(s.label,
                          overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white70, fontSize: AppText.sm)),
                    ),
                    Text(_km(s.meters), style: const TextStyle(color: _soft, fontSize: AppText.sm)),
                  ]),
                ),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(h.streets.length > 3 ? 'هەموو ${h.streets.length} کۆڵان ‹' : 'وردەکاری ‹',
                    style: const TextStyle(color: _green, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ),
            ],
          ]),
        ),
      ),
    );
  }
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
          coordinates: pts, padding: const EdgeInsets.fromLTRB(60, 120, 60, 300), maxZoom: s == null ? 16 : 18));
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
      backgroundColor: _ink,
      body: Stack(children: [
        mapWithNotice(
          FlutterMap(
            mapController: _ctrl,
            options: MapOptions(initialCenter: kalarCenter, initialZoom: 15, backgroundColor: _ink),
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
                            color: _red.withValues(alpha: .55),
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
                      color: _red,
                      strokeWidth: 8,
                      borderStrokeWidth: 3,
                      borderColor: Colors.white,
                      strokeCap: StrokeCap.round,
                    ),
                ]),
              if (cur != null)
                MarkerLayer(markers: [
                  Marker(
                    point: cur.at,
                    width: 44,
                    height: 44,
                    alignment: Alignment.topCenter,
                    child: const IgnorePointer(child: Icon(Icons.location_on_rounded, color: _red, size: 44)),
                  ),
                ]),
            ],
          ),
          styleButton: false,
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
            child: Material(
              color: _panel.withValues(alpha: .95),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              child: Row(children: [
                IconButton(tooltip: 'گەڕانەوە', 
                  icon: const Icon(Icons.arrow_back_rounded, color: Colors.white),
                  onPressed: () => Navigator.maybePop(context),
                ),
                Expanded(
                  child: Text(
                    widget.hoods.length == 1 ? 'گەڕەکی ${widget.hoods.first.name}' : 'کۆڵانە هەڵنەگیراوەکان',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(_list.isEmpty ? '0' : '${_i + 1} لە ${_list.length}',
                      key: const Key('msm-pos'), style: const TextStyle(color: _soft, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          ),
        ),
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
      return Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: const Text('🎉 هیچ کۆڵانێکی هەڵنەگیراو نەماوە',
            textAlign: TextAlign.center, style: TextStyle(color: _green, fontWeight: FontWeight.w800)),
      );
    }
    final vs = _vehiclesOf(s);
    return Container(
      key: const Key('msm-card'),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
      decoration: BoxDecoration(
        color: _panel,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: const [BoxShadow(color: Colors.black54, blurRadius: 18)],
      ),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton.filledTonal(tooltip: 'پێشوو', 
            key: const Key('msm-prev'),
            onPressed: _list.length > 1 ? () => _go(-1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Expanded(
            child: Column(children: [
              Text(s.label,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.xl, fontWeight: FontWeight.w900)),
              Text('${s.hood} • ${_km(s.meters)} هەڵنەگیراوە',
                  textAlign: TextAlign.center, style: const TextStyle(color: _red, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            ]),
          ),
          IconButton.filledTonal(tooltip: 'دواتر', 
            key: const Key('msm-next'),
            onPressed: _list.length > 1 ? () => _go(1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ]),
        const SizedBox(height: 8),
        for (final id in vs)
          if (widget.vehicle(id) != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(color: Color(vehicleZoneColor(id)), shape: BoxShape.circle),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    [widget.vehicle(id)!.label, if (widget.vehicle(id)!.driverName != null) 'شۆفێر: ${widget.vehicle(id)!.driverName}']
                        .join(' • '),
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: _soft, fontSize: AppText.sm),
                  ),
                ),
                InkWell(
                  onTap: () => widget.onRoute(id),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    child: Text('ڕێڕەو', style: TextStyle(color: _green, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                  ),
                ),
              ]),
            ),
        if (widget.isAdmin) ...[
          const SizedBox(height: 8),
          Row(children: [
            Expanded(
              child: _act('msm-done', Icons.task_alt_rounded, 'ڕۆیشتووە (بە دەست)', _mint, () => _do('done')),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _act('msm-narrow', Icons.compress_rounded, 'تەسکە، سەیارە ناچێت', _soft, () => _do('narrow')),
            ),
          ]),
        ],
      ]),
    );
  }

  Widget _act(String key, IconData icon, String label, Color c, VoidCallback onTap) => Material(
        color: c.withValues(alpha: .14),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          key: Key(key),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, color: c, size: 18),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ),
            ]),
          ),
        ),
      );
}
