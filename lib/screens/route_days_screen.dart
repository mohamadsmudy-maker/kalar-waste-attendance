// lib/screens/route_days_screen.dart
//
// 🗓️🛣️ ڕێڕەوی چەند ڕۆژێک پێکەوە لەسەر یەک نەخشە: هەر کۆڵانێک بە ڕەنگی ژمارەی جارەکان
//   (شینی کاڵ = یەک جار … سوور = زۆر جار)، و لیستێک: «شەقامی کفری — 10 جار لە 8 ڕۆژدا».
//   ڕێڕەو هەڵدەگیرێت: چاودێر و شۆفێر 40 ڕۆژ، کرێکار 7 ڕۆژ.
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/attendance_service.dart';
import '../services/route_passes.dart';
import '../services/street_coverage.dart';
import '../theme.dart';
import 'attendance_widgets.dart';
import 'tracking_screen.dart' show osmTiles, mapWithNotice;

class RouteDaysScreen extends StatefulWidget {
  const RouteDaysScreen({super.key, required this.workerId, required this.name, required this.end, this.days = 10});

  final int workerId;
  final String name;

  /// دوایین ڕۆژ
  final DateTime end;
  final int days;

  /// تەنها بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<List<TrackPoint>> Function(int workerId, DateTime date)? debugLoader;

  @override
  State<RouteDaysScreen> createState() => _RouteDaysScreenState();
}

RoutePasses _calc((List<Street>, Map<DateTime, List<TrackPoint>>) x) => computePasses(streets: x.$1, days: x.$2);

/// پارچە یەک لە دوای یەکەکانی هەمان کۆڵان و هەمان ڕەنگ ← یەک هێڵ (نەخشە سووکتر دەبێت)
List<(List<LatLng>, int)> passLines(List<PassPiece> pieces) {
  int band(int n) => n <= 1 ? 1 : n <= 3 ? 3 : n <= 6 ? 6 : 7;
  final out = <(List<LatLng>, int, int)>[];
  for (final p in pieces) {
    final b = band(p.passes);
    final last = out.isEmpty ? null : out.last;
    if (last != null && last.$2 == b && last.$3 == p.street && last.$1.last == p.a) {
      last.$1.add(p.b);
    } else {
      out.add(([p.a, p.b], b, p.street));
    }
  }
  return [for (final l in out) (l.$1, l.$2)]..sort((a, b) => a.$2.compareTo(b.$2));
}

/// ڕەنگ بەپێی ژمارەی جار
Color passColor(int n) => switch (n) {
      <= 1 => const Color(0xFF90CAF9),
      <= 3 => const Color(0xFF1E88E5),
      <= 6 => const Color(0xFFFB8C00),
      _ => const Color(0xFFD32F2F),
    };

class _RouteDaysScreenState extends State<RouteDaysScreen> {
  late DateTime _from;
  late DateTime _to;
  RoutePasses? _r;
  bool _error = false;
  int _loaded = 0;
  int _run = 0;
  final _map = MapController();

  @override
  void initState() {
    super.initState();
    _to = DateTime(widget.end.year, widget.end.month, widget.end.day);
    _from = _to.subtract(Duration(days: widget.days - 1));
    _load();
  }

  int get _count => _to.difference(_from).inDays + 1;

  Future<void> _load() async {
    final run = ++_run;
    setState(() {
      _r = null;
      _error = false;
      _loaded = 0;
    });
    try {
      final load = RouteDaysScreen.debugLoader ?? AttendanceService.workerTrack;
      final dates = [for (var i = 0; i < _count; i++) _from.add(Duration(days: i))];
      final days = <DateTime, List<TrackPoint>>{};
      // ٥ ڕۆژ پێکەوە، بۆ ئەوەی سێرڤەر و ئینتەرنێتی لاواز قورس نەبن
      for (var i = 0; i < dates.length; i += 5) {
        final part = dates.skip(i).take(5).toList();
        final got = await Future.wait([for (final d in part) load(widget.workerId, d)]);
        if (run != _run || !mounted) return;
        for (final (j, d) in part.indexed) {
          days[d] = got[j];
        }
        setState(() => _loaded = days.length);
      }
      final streets = await StreetService.load();
      // لە پشتەوە، بۆ ئەوەی شاشەکە نەوەستێت (لە تاقیکردنەوە ڕاستەوخۆ)
      final r = RouteDaysScreen.debugLoader != null ? _calc((streets, days)) : await compute(_calc, (streets, days));
      if (run == _run && mounted) setState(() => _r = r);
    } catch (e) {
      debugPrint('⚠️ route days: $e');
      if (run == _run && mounted) setState(() => _error = true);
    }
  }

  void _setRange(DateTime from, DateTime to) {
    _from = from;
    _to = to;
    _load();
  }

  Future<void> _pickRange() async {
    final now = DateTime.now();
    final first = now.subtract(const Duration(days: 60));
    final r = await showDateRangePicker(
      context: context,
      firstDate: _from.isBefore(first) ? _from : first,
      lastDate: now,
      initialDateRange: DateTimeRange(start: _from, end: _to),
      helpText: 'ماوەی ڕێڕەو',
      saveText: 'پیشاندان',
    );
    if (r != null) _setRange(r.start, r.end);
  }

  Widget _rangeBar() => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(10, 8, 10, 4),
        child: Row(children: [
          for (final n in const [7, 10, 20, 40])
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                key: Key('route-days-$n'),
                label: Text('$n ڕۆژ'),
                selected: _count == n && _to == DateTime(widget.end.year, widget.end.month, widget.end.day),
                onSelected: (_) {
                  final to = DateTime(widget.end.year, widget.end.month, widget.end.day);
                  _setRange(to.subtract(Duration(days: n - 1)), to);
                },
              ),
            ),
          ActionChip(
            avatar: const Icon(Icons.date_range_rounded, size: 18),
            label: Text('${AttendanceService.dmy(_from)} تا ${AttendanceService.dmy(_to)}'),
            onPressed: _pickRange,
          ),
        ]),
      );

  Widget _legend() => Wrap(spacing: 12, runSpacing: 4, children: [
        for (final (n, t) in const [(1, '1 جار'), (3, '2–3'), (6, '4–6'), (7, '7+')])
          Row(mainAxisSize: MainAxisSize.min, children: [
            Container(width: 18, height: 5, decoration: BoxDecoration(color: passColor(n), borderRadius: BorderRadius.circular(3))),
            const SizedBox(width: 5),
            Text(t, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ]),
      ]);

  Widget _mapView(RoutePasses r) {
    final pts = [for (final p in r.pieces) p.a];
    final lines = passLines(r.pieces);
    return mapWithNotice(FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: pts.length > 1
            ? CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(30), maxZoom: 17)
            : null,
        initialCenter: pts.isEmpty ? const LatLng(34.63, 45.32) : pts.first,
        initialZoom: 15,
      ),
      children: [
        osmTiles(),
        // زۆرترین جار لە سەرەوە
        PolylineLayer(polylines: [
          for (final (pts, n) in lines)
            Polyline(points: pts, strokeWidth: 3.0 + (n - 1) * 0.8, color: passColor(n)),
        ]),
        SimpleAttributionLayer.singleLink(text: 'OpenStreetMap'),
      ],
    ));
  }

  Widget _list(RoutePasses r) => ListView(padding: const EdgeInsets.only(bottom: 16), children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r.days} ڕۆژ ڕێڕەوی هەیە لە $_count ڕۆژ • ${(r.meters / 1000).toStringAsFixed(1)} کم',
                key: const Key('route-days-sum'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            _legend(),
          ]),
        ),
        const Divider(height: 1),
        if (r.streets.isEmpty)
          attEmptyView(Icons.route_rounded, 'لەم ماوەیەدا هیچ ڕێڕەوێک بەسەر کۆڵانەکاندا نییە'),
        for (final s in r.streets)
          ListTile(
            dense: true,
            onTap: () => _map.move(s.at, 17),
            leading: CircleAvatar(
              radius: 17,
              backgroundColor: passColor(s.passes),
              child: Text('${s.passes}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.md)),
            ),
            title: Text(s.name ?? 'کۆڵانی بێ ناو', style: const TextStyle(fontWeight: FontWeight.w800)),
            subtitle: Text('${s.passes} جار لە ${s.days} ڕۆژدا • ${s.meters.round()} م'),
            trailing: Icon(Icons.chevron_left_rounded, color: AppColors.muted),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final r = _r;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text('${widget.name} — ڕێڕەوی چەند ڕۆژ',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
        ),
        body: Column(children: [
          _rangeBar(),
          Expanded(
            child: _error
                ? attErrorView('نەتوانرا بار بکرێت', _load)
                : r == null
                    ? Center(
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          const CircularProgressIndicator(),
                          const SizedBox(height: 12),
                          Text('$_loaded لە $_count ڕۆژ', style: TextStyle(color: AppColors.muted)),
                        ]),
                      )
                    : r.pieces.isEmpty
                        ? attEmptyView(Icons.location_off_rounded, 'لەم ماوەیەدا هیچ ڕێڕەوێک تۆمار نەکراوە')
                        : LayoutBuilder(
                            builder: (context, cs) => cs.maxWidth >= 1000
                                ? Row(children: [
                                    SizedBox(width: 380, child: _list(r)),
                                    const VerticalDivider(width: 1),
                                    Expanded(child: _mapView(r)),
                                  ])
                                : Column(children: [
                                    Expanded(flex: 5, child: _mapView(r)),
                                    const Divider(height: 1),
                                    Expanded(flex: 4, child: _list(r)),
                                  ]),
                          ),
          ),
        ]),
      ),
    );
  }
}
