// lib/screens/admin/vehicle_coverage_screen.dart
//
// 🛣️ ڕێڕەوی سەیارە کۆڵان بە کۆڵان: لە گەڕەکەکانی خۆیدا بە کام کۆڵاندا ڕۆیشتووە (سەوز)
// و بە کامدا نەڕۆیشتووە (سوور). ڕێڕەوەکە لە GPS ـی مۆبایلی شۆفێرەکەوە دێت.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_service.dart';
import '../../services/neighborhood_service.dart';
import '../../services/ops_service.dart';
import '../../services/street_coverage.dart';
import '../../services/vehicle_zones.dart';
import '../tracking_screen.dart' show kalarCenter, mapWithNotice, osmTiles, pickMapStyle, mapStyle, mapStyleIcon, MapStyle;

const _ink = Color(0xFF1B2030);
const _panel = Color(0xFF232838);
const _card = Color(0xFF2A3042);
const _soft = Color(0xFFB9C0D4);
const _green = Color(0xFF34D399);
const _red = Color(0xFFFF5A5F);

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
  String? _status;
  String? _error;
  bool _busy = true;
  final _ctrl = MapController();

  bool get _preview => widget.streets != null;

  @override
  void initState() {
    super.initState();
    _shift = widget.shift;
    _loadAll();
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
      } else {
        setState(() => _status = 'گەڕەکەکان بار دەکرێن…');
        final r = await Future.wait([AttendanceService.shifts(), VehicleZoneService.all(), NeighborhoodService.load()]);
        _shifts = r[0] as List<AttShift>;
        _zones = [for (final z in r[1] as List<VehicleZone>) if (z.vehicleId == widget.vehicle.id) z];
        _hoods = r[2] as List<Neighborhood>;
        if (!StreetService.loaded && mounted) setState(() => _status = 'نەخشەی کۆڵانەکان دادەبەزێت (تەنها جاری یەکەم)…');
        _streets = await StreetService.load();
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

  Future<void> _loadTrack() async {
    if (_preview) {
      _track = widget.track ?? const [];
    } else if (widget.vehicle.driverId == null) {
      _track = const [];
    } else {
      if (mounted) setState(() => _status = 'ڕێڕەوی ڕۆژەکە بار دەکرێت…');
      final pts = await AttendanceService.workerTrack(widget.vehicle.driverId!, _date);
      _track = [for (final p in pts) if ((p.accuracy ?? 0) <= 60) LatLng(p.lat, p.lng)];
    }
    _compute();
  }

  List<Neighborhood> get _myHoods {
    final names = {for (final z in _zones) if (z.shift == _shift) z.hood};
    return [for (final h in _hoods) if (names.contains(h.name)) h];
  }

  void _compute() {
    final hoods = _myHoods;
    _res = _streets == null ? null : computeCoverage(streets: _streets!, track: _track, hoods: hoods);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fit());
  }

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
      options: const MapOptions(initialCenter: kalarCenter, initialZoom: 15, backgroundColor: _ink),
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
            for (final p in r.pieces)
              Polyline(points: [p.a, p.b], color: p.covered ? _green : _red, strokeWidth: 5, strokeCap: StrokeCap.round),
          ]),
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
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white70),
                    ),
                    child: Text(h.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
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
                    borderRadius: BorderRadius.circular(18),
                    boxShadow: const [BoxShadow(color: Color(0x66000000), blurRadius: 12, offset: Offset(0, 4))],
                  ),
                  child: Row(children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: () => Navigator.maybePop(context),
                      icon: const Icon(Icons.arrow_forward_rounded, color: Colors.white),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(10)),
                      child: Text(widget.vehicle.name,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('ڕێڕەوی کۆڵانەکان',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w900)),
                    ),
                    InkWell(
                      key: const Key('cov-date'),
                      borderRadius: BorderRadius.circular(12),
                      onTap: _busy ? null : _pickDate,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(12)),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(Icons.calendar_month_rounded, size: 16, color: _soft),
                          const SizedBox(width: 4),
                          Text(AttendanceService.dmy(_date),
                              style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.w700)),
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
                          borderRadius: BorderRadius.circular(20),
                          child: InkWell(
                            key: Key('cov-shift-${s.key}'),
                            borderRadius: BorderRadius.circular(20),
                            onTap: () => setState(() {
                              _shift = s.key;
                              _compute();
                            }),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                              child: Text(
                                '${s.name} (${_zones.where((z) => z.shift == s.key).length})',
                                style: TextStyle(
                                    color: _shift == s.key ? Colors.white : _soft, fontWeight: FontWeight.w800, fontSize: 13),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ]),
                ),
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
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
            ),
          ]),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('کۆڵانەکانی گەڕەکەکانی', style: TextStyle(color: _soft, fontSize: 12.5)),
            const SizedBox(height: 4),
            _legend(_green, 'ڕۆیشتووە', _km(r.coveredM)),
            const SizedBox(height: 4),
            _legend(_red, 'نەڕۆیشتووە', _km(r.totalM - r.coveredM)),
            const SizedBox(height: 4),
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
      if (r.missing.isNotEmpty) ...[
        const SizedBox(height: 8),
        Row(children: [
          const Icon(Icons.wrong_location_rounded, color: _red, size: 20),
          const SizedBox(width: 6),
          Expanded(
            child: Text('کۆڵانە نەڕۆیشتووەکان (${r.missing.length})',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 15)),
          ),
        ]),
        const SizedBox(height: 8),
        for (final (name, hood, m, at) in r.missing.take(40))
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Material(
              color: _card,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _ctrl.move(at, 18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    Container(width: 4, height: 30, decoration: BoxDecoration(color: _red, borderRadius: BorderRadius.circular(4))),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(name, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                        if (hood != null) Text(hood, style: const TextStyle(color: _soft, fontSize: 12)),
                      ]),
                    ),
                    Text(_km(m), style: const TextStyle(color: _red, fontWeight: FontWeight.w900)),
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
        style: TextStyle(color: Color(0xFF8A91A8), fontSize: 11.5, height: 1.5),
      ),
    ]);
    return out;
  }

  Widget _legend(Color c, String label, String value) => Row(children: [
        Container(width: 18, height: 5, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 8),
        Expanded(child: Text(label, style: const TextStyle(color: _soft, fontSize: 13))),
        Text(value, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
      ]);

  Widget _note(IconData icon, String text, Color c) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: c.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withValues(alpha: .4)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: c),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(color: Colors.white, height: 1.5))),
        ]),
      );
}
