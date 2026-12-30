// lib/screens/places/place_editor.dart
//
// 🗺 دانانی شوێنێک لەسەر نەخشە: بازنە (خاڵ و تیرە) یان هێڵ بەسەر کۆڵانەکاندا.
// شوێنی ناردنی ئامادەبوون (بۆ تیم و شەفتێک، یان کەسێک)، یان شوێنی کارکردنی یەک یان چەند کەسێک.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart';
import '../../services/features.dart';
import '../../services/place_geometry.dart';
import '../../services/street_coverage.dart';
import '../../services/team_areas.dart';
import '../../theme.dart';
import '../../widgets/att_alert.dart';
import '../../widgets/map_pin.dart';
import '../attendance_widgets.dart';
import '../tracking_screen.dart' show MapStyleButton, MapTilesNotice, NeighborhoodLayer, kalarCenter, mapWithNotice, osmTiles;
import 'place_layers.dart';

/// ڕادیۆسی بازنە و دووری لە هێڵ: ژمارە خێراکان (مەتر)
const _quickRadii = [50, 100, 200, 300, 500, 1000];
const _quickBuffers = [15, 25, 40, 50, 60, 100];

/// دوایین شوێنی ناسراوی کەسەکە (ئەمڕۆ)
typedef LastSeen = ({LatLng point, DateTime? at});

class PlaceEditorScreen extends StatefulWidget {
  const PlaceEditorScreen({
    super.key,
    required this.kind,
    required this.who,
    this.initial,
    this.others = const [],
    this.lastSeenLoader,
    this.areaLoader,
    this.streetsLoader,
    this.onDone,
  });

  /// ئەگەر درا: لە ناو پەڕەیەکی ترەوەیە (کۆمپیوتەر)؛ لە جیاتی داخستنی پەڕە ئەمە بانگ دەکرێت
  final ValueChanged<bool>? onDone;

  final PlaceKind kind;

  /// شوێنەکە بۆ کێ دادەنرێت
  final List<PlaceTarget> who;
  final AttendancePoint? initial;

  /// شوێنی ئەوانی تر، هەمان جۆر (بە کاڵی؛ دەستلێدان لە ناوەکە = هەمان شوێن)
  final List<AttendancePoint> others;

  final Future<LastSeen?> Function()? lastSeenLoader;
  final Future<List<LatLng>> Function()? areaLoader;

  /// بۆ تاقیکردنەوە؛ بنەڕەت: کۆڵانەکانی OpenStreetMap
  final Future<List<Street>> Function()? streetsLoader;

  /// دەیکاتەوە؛ true = گۆڕانکاری کرا
  static Future<bool> open(BuildContext context, PlaceKind kind, List<PlaceTarget> who, {List<AttendancePoint>? places}) async {
    var all = places;
    if (all == null) {
      try {
        all = await AttendancePointService.list(kind);
      } catch (e) {
        debugPrint('⚠️ places: $e');
        all = const [];
      }
    }
    if (!context.mounted) return false;
    final page = forTargets(kind, who, all);
    final r = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => page));
    return r == true;
  }

  /// دەستکاریکەری شوێنی [who]، لەگەڵ شوێنی ئەوانی تر لە [all]
  static PlaceEditorScreen forTargets(PlaceKind kind, List<PlaceTarget> who, List<AttendancePoint> all,
      {Key? key, ValueChanged<bool>? onDone}) {
    final keys = {for (final t in who) t.key};
    final mine = all.where((p) => keys.contains(p.key)).toList();
    final one = who.length == 1 ? who.first : null;
    return PlaceEditorScreen(
        key: key,
        onDone: onDone,
        kind: kind,
        who: who,
        // چەند کەس: ئەگەر هەموویان هەمان شوێنیان هەیە، ئەوە نیشان دەدرێت
        initial: mine.length == who.length && mergePlaces(mine).length == 1 ? mine.first : null,
        others: all.where((p) => !keys.contains(p.key)).toList(),
        lastSeenLoader: one == null || one.isGroup || one.team.isEmpty
            ? null
            : () async {
                final rows = await AttendanceService.dutyOverview(one.team, DateTime.now());
                final m = rows.where((r) => r.workerId == one.id && r.lastLat != null).firstOrNull;
                return m == null ? null : (point: LatLng(m.lastLat!, m.lastLng!), at: m.lastAt);
              },
        // ناوچەی تیمەکە هی کارکردنە، نەک ناردن
        areaLoader: kind != PlaceKind.work || one == null || one.team.isEmpty
            ? null
            : () async =>
                (await TeamAreas.list()).where((a) => a.team == one.team).firstOrNull?.points ?? const <LatLng>[],
      );
  }

  @override
  State<PlaceEditorScreen> createState() => _PlaceEditorScreenState();
}

/// بارودۆخی هێڵ بۆ «گەڕانەوە»
typedef _Step = ({List<List<LatLng>> lines, StreetSnap? end, bool fresh});

class _PlaceEditorScreenState extends State<PlaceEditorScreen> {
  final _map = MapController();
  late final TextEditingController _label = TextEditingController(text: widget.initial?.label ?? '');

  late PlaceShape _shape;
  LatLng? _center;
  late int _radius;
  late int _buffer;
  final _lines = <List<LatLng>>[];
  final _history = <_Step>[];
  StreetSnap? _end; // کۆتایی هێڵی ئێستا، بۆ ڕۆیشتن بەدوای کۆڵانەکەدا
  bool _newLine = true; // دەستلێدانی داهاتوو بەشێکی نوێ دەست پێ دەکات
  bool _snap = true;

  StreetGraph? _graph;
  String? _streetsError;
  bool _streetsBusy = false;

  LastSeen? _seen;
  List<LatLng> _area = const [];
  Position? _me;
  bool _locating = false;
  bool _saving = false;
  bool _moved = false; // بەکارهێنەر خۆی نەخشەکەی جووڵاندووە

  bool get _send => widget.kind == PlaceKind.send;
  PlaceTarget? get _one => widget.who.length == 1 ? widget.who.first : null;
  bool get _isLine => _shape == PlaceShape.line;

  @override
  void initState() {
    super.initState();
    final p = widget.initial;
    // کرێکارانی سەر جادە بەزۆری بە درێژایی کۆڵان کار دەکەن ← بنەڕەت هێڵ
    _shape = p?.shape ??
        (!_send && widget.who.every((w) => w.job == 'worker' && w.team == 'street') ? PlaceShape.line : PlaceShape.circle);
    if (p != null && !p.isLine) _center = p.center;
    _radius = p != null && !p.isLine ? p.radius : 150;
    _buffer = p?.buffer ?? 30;
    if (p != null && p.isLine) _lines.addAll([for (final l in p.path) [...l]]);
    if (_isLine) unawaited(_loadStreets());
    _loadContext();
  }

  Future<void> _loadContext() async {
    try {
      final seen = await widget.lastSeenLoader?.call();
      if (mounted && seen != null) {
        setState(() => _seen = seen);
        _goTo(() => _map.move(seen.point, 16.5));
      }
    } catch (e) {
      debugPrint('⚠️ last seen: $e');
    }
    try {
      final area = await widget.areaLoader?.call();
      if (mounted && area != null) {
        setState(() => _area = area);
        if (_seen == null && area.length >= 3) {
          _goTo(() => _map.fitCamera(CameraFit.coordinates(coordinates: area, padding: const EdgeInsets.all(40))));
        }
      }
    } catch (e) {
      debugPrint('⚠️ team area: $e');
    }
  }

  /// تەنها کاتێک هێشتا هیچ دانەنراوە و بەکارهێنەر نەخشەی نەجووڵاندووە
  void _goTo(VoidCallback move) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _moved || widget.initial != null || _center != null || _lines.isNotEmpty) return;
      move();
    });
  }

  Future<void> _loadStreets() async {
    if (_graph != null || _streetsBusy) return;
    _streetsBusy = true;
    _streetsError = null;
    if (mounted) setState(() {});
    try {
      final s = await (widget.streetsLoader ?? StreetService.load)();
      _graph = StreetGraph(s);
    } catch (e) {
      debugPrint('⚠️ streets: $e');
      _streetsError = 'کۆڵانەکان دانەبەزین (ئینتەرنێت؟) — دەتوانیت هێڵ بە دەست بکێشیت';
    }
    _streetsBusy = false;
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _label.dispose();
    super.dispose();
  }

  // ── دانان ──

  void _tap(LatLng p) {
    if (_isLine) {
      _addPoint(p);
    } else {
      setState(() => _center = p);
    }
  }

  /// مەترەکانی نزیکەی ٢٤ پیکسڵ لەم زووم ـەدا: پەنجە لە دوورەوە ورد نییە
  double get _snapMeters => (24 * 156543 * math.cos(kalarCenter.latitude * math.pi / 180) / math.pow(2, _map.camera.zoom))
      .clamp(15, 60)
      .toDouble();

  _Step _state() => (lines: [for (final l in _lines) [...l]], end: _end, fresh: _newLine);

  void _addPoint(LatLng p) {
    final snap = _snap ? _graph?.snap(p, maxMeters: _snapMeters) : null;
    final pt = snap?.point ?? p;
    setState(() {
      _history.add(_state());
      if (_newLine || _lines.isEmpty) {
        _lines.add([pt]);
      } else {
        final line = _lines.last;
        final route = snap != null && _end != null ? _graph!.route(_end!, snap) : null;
        if (route != null) {
          line.addAll(route.skip(1));
        } else if (metersBetween(line.last, pt) > 2) {
          line.add(pt);
        }
      }
      _end = snap;
      _newLine = false;
    });
  }

  void _undo() {
    if (_history.isEmpty) return;
    final s = _history.removeLast();
    setState(() {
      _lines
        ..clear()
        ..addAll(s.lines);
      _end = s.end;
      _newLine = s.fresh;
    });
  }

  void _removeLine(int i) => setState(() {
        _history.add(_state());
        _lines.removeAt(i);
        _end = null;
        _newLine = true;
      });

  void _startNewLine() => setState(() {
        _history.add(_state());
        _newLine = true;
        _end = null;
      });

  void _resetLines() => setState(() {
        _history.add(_state());
        _lines.clear();
        _newLine = true;
        _end = null;
      });

  void _setShape(PlaceShape s) {
    setState(() => _shape = s);
    if (s == PlaceShape.line) unawaited(_loadStreets());
  }

  /// هەمان شوێنی کەسێک یان تیمێکی تر
  void _copy(AttendancePoint o) {
    setState(() {
      _history.add(_state());
      _shape = o.isLine ? PlaceShape.line : PlaceShape.circle;
      if (o.isLine) {
        _lines
          ..clear()
          ..addAll([for (final l in o.path) [...l]]);
        _buffer = o.buffer;
        _end = null;
        _newLine = true;
      } else {
        _center = o.center;
        _radius = o.radius;
      }
      if (_label.text.trim().isEmpty) _label.text = o.label;
    });
    attSnack(context, 'هەمان شوێنی ${o.name.isEmpty ? o.label : o.name} دانرا');
    if (o.isLine) unawaited(_loadStreets());
  }

  // ── بەها ──

  List<List<LatLng>> get _validLines => [for (final l in _lines) if (l.length >= 2) l];

  /// ئەو شوێنەی ئێستا دیاری کراوە (null = هێشتا تەواو نییە)
  AttendancePoint? get _place {
    final label = _label.text.trim();
    if (!_isLine) {
      final c = _center;
      return c == null ? null : AttendancePoint(lat: c.latitude, lng: c.longitude, radius: _radius, label: label);
    }
    final lines = _validLines;
    if (lines.isEmpty) return null;
    final pts = [for (final l in lines) ...l];
    return AttendancePoint(
      lat: pts.fold(0.0, (a, p) => a + p.latitude) / pts.length,
      lng: pts.fold(0.0, (a, p) => a + p.longitude) / pts.length,
      radius: _radius,
      label: label,
      shape: PlaceShape.line,
      path: lines,
      buffer: _buffer,
    );
  }

  bool get _dirty {
    final p = _place;
    if (p == null) return false;
    final i = widget.initial;
    if (i == null) return true;
    if (p.shape != i.shape || p.label != i.label) return true;
    if (p.isLine) {
      return p.buffer != i.buffer ||
          '${AttendancePoint.encodePath(p.path)}' != '${AttendancePoint.encodePath(i.path)}';
    }
    return p.lat != i.lat || p.lng != i.lng || p.radius != i.radius;
  }

  // ── نەخشە ──

  void _fit() {
    final pts = _place?.outline ?? [for (final l in _lines) ...l];
    if (pts.isEmpty) return;
    if (pts.length == 1) {
      _map.move(pts.first, 17);
    } else {
      _map.fitCamera(CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(56), maxZoom: 17.5));
    }
  }

  Future<void> _myLocation() async {
    setState(() => _locating = true);
    final pos = await AttendancePointService.here();
    if (!mounted) return;
    setState(() {
      _locating = false;
      _me = pos;
    });
    if (pos == null) {
      attSnack(context, 'شوێنەکەت نەدۆزرایەوە — GPS و مۆڵەتی شوێن بپشکنە', ok: false);
      return;
    }
    final here = LatLng(pos.latitude, pos.longitude);
    _map.move(here, math.max(_map.camera.zoom, 17));
    _tap(here);
    attSnack(context, 'شوێنی ئێستات دانرا (وردی ±${pos.accuracy.round()} م)', ok: pos.accuracy <= 50);
  }

  // ── پاشەکەوت ──

  void _close(bool changed) {
    final f = widget.onDone;
    if (f != null) {
      f(changed);
    } else {
      Navigator.pop(context, changed);
    }
  }

  Future<void> _save() async {
    final p = _place;
    if (p == null) return;
    setState(() => _saving = true);
    try {
      final r = await AttendancePointService.savePlace(widget.kind, widget.who, p);
      if (!mounted) return;
      if (r == 'ok') {
        attSnack(context, '${widget.kind.title} بۆ ${placeWho(widget.who)} پاشەکەوت کرا ✅');
        _close(true);
      } else {
        attSnack(context, AttendanceService.message(r), ok: false);
      }
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _clear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AttAlert(
        title: const Text('لابردنی شوێن'),
        content: Text('${placeClearNote(widget.kind, widget.who)} دڵنیایت؟'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.absent),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('لابردن'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _saving = true);
    try {
      final r = await AttendancePointService.clearPlace(widget.kind, widget.who);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'شوێنەکە لابرا' : AttendanceService.message(r), ok: r == 'ok');
      if (r == 'ok') _close(true);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'لانەبرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  // ═════════════════════════════════════════════════════════════════════
  // UI
  // ═════════════════════════════════════════════════════════════════════

  @override
  Widget build(BuildContext context) => Scaffold(
        body: LayoutBuilder(builder: (context, cs) {
          // لە ناو پەڕەی شوێنەکان (کۆمپیوتەر): تەنها نەخشە و یەک شریتی بچووک لەسەری
          if (widget.onDone != null) return _mapArea(header: false, compact: true);
          if (cs.maxWidth >= 900) {
            return Row(children: [
              SizedBox(width: 340, child: _sidePanel()),
              Expanded(child: _mapArea(header: false)),
            ]);
          }
          return Column(children: [
            Expanded(child: _mapArea(header: true)),
            _bottomPanel(cs.maxHeight),
          ]);
        }),
      );

  Widget _mapArea({required bool header, bool compact = false}) => Stack(children: [
        Positioned.fill(child: mapWithNotice(_mapView(), controls: false)),
        if (compact)
          PositionedDirectional(
            top: 12,
            start: 12,
            end: 12,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: _compactBar())),
              const SizedBox(height: 8),
              Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 760), child: _hint())),
              const MapTilesNotice(),
            ]),
          )
        else if (header)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 10, 0),
                child: Column(children: [_headerCard(), const SizedBox(height: 8), _hint(), const MapTilesNotice()]),
              ),
            ),
          )
        else
          PositionedDirectional(
            top: 12,
            start: 12,
            end: 64,
            child: Column(mainAxisSize: MainAxisSize.min, children: [_hint(), const MapTilesNotice()]),
          ),
        // دوگمەکانی نەخشە: یەک ڕیز لە خوارەوە (هەرگیز سەر سەرپەڕە و ئاگادارییەکە ناکەون)
        PositionedDirectional(
          end: 12,
          bottom: 12,
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (_isLine) ...[
              _MapButton(
                key: const Key('place-undo'),
                icon: Icons.undo_rounded,
                tooltip: 'گەڕانەوە',
                onTap: _history.isEmpty ? null : _undo,
              ),
              const SizedBox(width: 8),
            ],
            _MapButton(icon: Icons.center_focus_strong_rounded, tooltip: 'نیشاندانی شوێنەکە', onTap: _fit),
            const SizedBox(width: 8),
            _MapButton(
              icon: _locating ? null : Icons.my_location_rounded,
              tooltip: 'شوێنی ئێستام',
              onTap: _locating ? null : _myLocation,
            ),
            const SizedBox(width: 8),
            const MapStyleButton(),
          ]),
        ),
      ]);

  Widget _mapView() {
    final cur = _place;
    final area = _area;
    // ئەوەی ڕێک هەمان شوێنە (بۆ نموونە شەفتەکەی تری تیمەکە) لەسەر یەک ناکێشرێت
    final others = [for (final o in mergePlaces(widget.others)) if (o.first.shapeKey != cur?.shapeKey) o];
    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCameraFit: widget.initial == null
            ? null
            : CameraFit.coordinates(
                coordinates: widget.initial!.outline, padding: const EdgeInsets.all(56), maxZoom: 17),
        initialCenter: widget.initial?.center ?? kalarCenter,
        initialZoom: 15,
        onTap: (_, p) {
          _moved = true;
          _tap(p);
        },
        onPositionChanged: (_, hasGesture) {
          if (hasGesture) _moved = true;
        },
      ),
      children: [
        osmTiles(),
        const NeighborhoodLayer(tappable: false),
        if (area.length >= 3)
          PolygonLayer(polygons: [
            Polygon(
              points: area,
              color: Colors.transparent,
              borderColor: AppColors.brand,
              borderStrokeWidth: 2,
              pattern: StrokePattern.dashed(segments: const [10, 6]),
            ),
          ]),
        ...placeLayers([
          for (final o in others) PlaceDraw(o.first, Colors.blueGrey),
          if (cur != null) PlaceDraw(cur, placeBlue, strong: true),
        ]),
        if (_me case final me?)
          accuracyLayer([(LatLng(me.latitude, me.longitude), me.accuracy, const Color(0xFF2E7DF6))]),
        MarkerLayer(markers: [
          for (final o in others)
            Marker(
              point: placeLabelPoint(o.first),
              width: 150,
              height: 26,
              child: GestureDetector(
                  onTap: () => _copy(o.first),
                  child: PlaceTag(o.first.label.isEmpty ? placesTitle(o) : o.first.label, Colors.blueGrey, faded: true)),
            ),
          if (_seen != null)
            pinMarker(
              _seen!.point,
              icon: Icons.person_pin_circle_rounded,
              size: 22,
              color: AppColors.present,
              labelWidth: 170,
              // دەقی گەورە: بچووک دەبێتەوە، نابڕدرێت
              label: FittedBox(
                fit: BoxFit.scaleDown,
                child: PlaceTag(_seen!.at == null ? 'دوایین شوێن' : 'دوایین شوێن ${attTime(_seen!.at!)}', AppColors.present),
              ),
            ),
          if (_me != null)
            Marker(
              point: LatLng(_me!.latitude, _me!.longitude),
              width: 22,
              height: 22,
              child: const _Dot(Color(0xFF2E7DF6), 22),
            ),
          if (_isLine)
            for (final l in _lines)
              for (final e in {l.first, l.last})
                Marker(point: e, width: 16, height: 16, child: const IgnorePointer(child: _Dot(placeBlue, 16)))
          else if (_center != null)
            pinMarker(_center!, size: 48, color: placeBlue, shadows: const [Shadow(color: Colors.black38, blurRadius: 6)]),
        ]),
      ],
    );
  }

  Widget _headerCard({bool flat = false}) {
    final one = _one;
    final content = Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 12, 10),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          IconButton(
            tooltip: 'گەڕانەوە',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => _close(false),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(placeWho(widget.who),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              Text(
                [
                  widget.kind.title,
                  if (one == null) widget.who.map((t) => t.name).join('، ') else ?jobNames[one.job],
                ].join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
            ]),
          ),
          Icon(widget.kind.icon, color: AppColors.fg(placeBlue)),
        ]),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 8),
          child: SegmentedButton<PlaceShape>(
            key: const Key('place-shape'),
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: PlaceShape.circle, icon: Icon(Icons.radio_button_checked_rounded), label: Text('بازنە')),
              ButtonSegment(value: PlaceShape.line, icon: Icon(Icons.timeline_rounded), label: Text('هێڵ')),
            ],
            selected: {_shape},
            onSelectionChanged: (s) => _setShape(s.first),
          ),
        ),
      ]),
    );
    if (flat) return content;
    return Material(
      color: AppColors.surface,
      elevation: 3,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: content,
    );
  }

  /// ئاگاداری سەر نەخشە: سویچ کوژاوە، کۆڵانەکان، یان چۆن دابنرێت
  Widget _hint() {
    final on = FeatureService.current.value.attendancePoint;
    final (IconData, Color, String)? h = _send && !on && widget.initial != null
        ? (
            Icons.toggle_off_rounded,
            AppColors.hiVisText,
            '«تەنها لە شوێنی خۆیەوە» کوژاوەیە: شوێنەکە پاشەکەوت دەبێت، بەڵام هێشتا لە هەر شوێنێکەوە دەتوانن بنێرن.'
          )
        : _isLine && _streetsBusy
            ? (Icons.downloading_rounded, placeBlue, 'کۆڵانەکان بار دەکرێن…')
            : _isLine && _streetsError != null
                ? (Icons.wifi_off_rounded, AppColors.hiVisText, _streetsError!)
                : _place != null && !(_isLine && !_newLine && _lines.isNotEmpty && _lines.last.length < 2)
                    ? null
                    : _isLine
                        ? (
                            Icons.touch_app_rounded,
                            placeBlue,
                            _lines.isEmpty || _newLine
                                ? 'دەست لە نەخشە بدە لە سەرەتای کۆڵانەکە.'
                                : 'ئێستا دەست لە کۆتاییەکەی بدە؛ هێڵەکە بەدوای کۆڵانەکەدا دەڕوات.'
                          )
                        : (Icons.touch_app_rounded, placeBlue, 'دەست لە نەخشە بدە بۆ دانانی ناوەندی بازنەکە.');
    if (h == null) return const SizedBox.shrink();
    final (icon, color, text) = h;
    return Material(
      color: AppColors.surface,
      elevation: 2,
      shadowColor: Colors.black12,
      borderRadius: BorderRadius.circular(AppRadius.lg),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
        child: Row(children: [
          Icon(icon, color: AppColors.fg(color), size: 20),
          const SizedBox(width: 10),
          Expanded(
              child: Text(text,
                  style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.fg(color)))),
        ]),
      ),
    );
  }

  Widget _bottomPanel(double height) => Material(
        color: AppColors.surface,
        elevation: 12,
        shadowColor: Colors.black38,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Center(
                child: Container(
                    width: 38, height: 4, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(4))),
              ),
              const SizedBox(height: 6),
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: math.max(120, height * .34)),
                child: SingleChildScrollView(child: _controls()),
              ),
              const SizedBox(height: 10),
              _actions(),
            ]),
          ),
        ),
      );

  /// هەنگاوەکانی − / + بۆ قەبارە
  static const _radiusSteps = [25, 50, 75, 100, 150, 200, 300, 500, 750, 1000];

  int _step(List<int> steps, int now, int dir) {
    final s = ({...steps, now}.toList()..sort());
    final i = s.indexOf(now) + dir;
    return s[i.clamp(0, s.length - 1)];
  }

  /// شریتی سادەی سەر نەخشە: کێ، بازنە/هێڵ، قەبارە، پاشەکەوت
  Widget _compactBar() {
    final size = _isLine ? _buffer : _radius;
    void change(int dir) => setState(() {
          if (_isLine) {
            _buffer = _step(_quickBuffers, _buffer, dir);
          } else {
            _radius = _step(_radiusSteps, _radius, dir);
            if (_center != null) _fit();
          }
        });
    Widget round(IconData i, String tip, VoidCallback? f, {Key? key}) =>
        IconButton(key: key, tooltip: tip, visualDensity: VisualDensity.compact, onPressed: f, icon: Icon(i, size: 20));
    return Material(
      color: AppColors.surface,
      elevation: 4,
      shadowColor: Colors.black26,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 6, 10, 6),
        child: Row(children: [
          round(Icons.close_rounded, 'داخستن', () => _close(false)),
          const SizedBox(width: 4),
          Flexible(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(placeWho(widget.who),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, height: 1.3)),
              Text(widget.kind.title,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, height: 1.3, color: AppColors.muted)),
            ]),
          ),
          const SizedBox(width: 12),
          SegmentedButton<PlaceShape>(
            key: const Key('place-shape'),
            showSelectedIcon: false,
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const [
              ButtonSegment(value: PlaceShape.circle, icon: Icon(Icons.radio_button_checked_rounded), tooltip: 'بازنە'),
              ButtonSegment(value: PlaceShape.line, icon: Icon(Icons.timeline_rounded), tooltip: 'هێڵ (بە درێژایی کۆڵان)'),
            ],
            selected: {_shape},
            onSelectionChanged: (s) => _setShape(s.first),
          ),
          const SizedBox(width: 8),
          // قەبارە: − 150 م +
          Container(
            decoration: BoxDecoration(color: placeBlue.withValues(alpha: .08), borderRadius: BorderRadius.circular(AppRadius.xl)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              round(Icons.remove_rounded, 'بچووکتر', () => change(-1)),
              Text(size >= 1000 ? '${size ~/ 1000} کم' : '$size م',
                  key: Key(_isLine ? 'place-buffer' : 'point-radius'),
                  style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(placeBlue))),
              round(Icons.add_rounded, 'گەورەتر', () => change(1)),
            ]),
          ),
          if (_isLine) ...[
            round(Icons.add_road_rounded, 'بەشی نوێ', _newLine || _lines.isEmpty ? null : _startNewLine,
                key: const Key('place-new-line')),
            round(Icons.delete_sweep_rounded, 'سڕینەوەی هێڵ', _lines.isEmpty ? null : _resetLines, key: const Key('place-reset')),
          ],
          const Spacer(),
          if (widget.initial != null)
            round(Icons.location_off_rounded, 'لابردنی شوێن', _saving ? null : _clear, key: const Key('point-clear')),
          const SizedBox(width: 4),
          FilledButton.icon(
            key: const Key('point-save'),
            style: FilledButton.styleFrom(backgroundColor: placeBlue, minimumSize: const Size(0, 42)),
            onPressed: _saving || !_dirty ? null : _save,
            icon: _saving
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded, size: 18),
            label: const Text('پاشەکەوت'),
          ),
        ]),
      ),
    );
  }

  Widget _sidePanel() => Material(
        color: AppColors.surface,
        elevation: 6,
        child: SafeArea(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _headerCard(flat: true),
            const Divider(height: 1),
            Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [_controls()])),
            Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: _actions()),
          ]),
        ),
      );

  Widget _valueHeader(IconData icon, String title, String value, Key key) => Row(children: [
        Icon(icon, color: AppColors.fg(placeBlue), size: 20),
        const SizedBox(width: 8),
        Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(color: placeBlue.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.xl)),
          child: Text(value, key: key, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(placeBlue))),
        ),
      ]);

  /// ژمارە خێراکان (لە جیاتی سلایدەر)؛ ژمارەی ئێستا هەمیشە دیارە
  Widget _chips(List<int> values, int current, void Function(int) pick) => Wrap(spacing: 6, runSpacing: 6, children: [
        for (final r in {...values, current}.toList()..sort())
          ChoiceChip(
            label: Text(r >= 1000 ? '${r ~/ 1000} کم' : '$r م'),
            selected: current == r,
            selectedColor: placeBlue.withValues(alpha: .16),
            labelStyle: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
            checkmarkColor: AppColors.ink,
            onSelected: (_) => pick(r),
          ),
      ]);

  Widget _controls() {
    final lines = _validLines;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!_isLine) ...[
        _valueHeader(Icons.radio_button_checked_rounded, 'تیرەی بازنە', '$_radius مەتر', const Key('point-radius')),
        const SizedBox(height: 8),
        _chips(_quickRadii, _radius, (r) {
          setState(() => _radius = r);
          if (_center != null) _fit();
        }),
      ] else ...[
        _valueHeader(Icons.timeline_rounded, 'دووری لە هێڵ', '$_buffer مەتر', const Key('place-buffer')),
        if (lines.isNotEmpty)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: 28, top: 2),
            child: Text(
              'درێژی ${AttendancePointService.formatMeters(pathLength(lines))} • ${lines.length} بەش',
              key: const Key('place-length'),
              style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm, color: AppColors.muted),
            ),
          ),
        const SizedBox(height: 8),
        _chips(_quickBuffers, _buffer, (b) => setState(() => _buffer = b)),
        const SizedBox(height: 6),
        // ئامرازەکانی هێڵ: یەک ڕیز
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          FilterChip(
            key: const Key('place-snap'),
            label: const Text('لەکاندن بە کۆڵان'),
            selected: _snap,
            onSelected: (v) => setState(() {
              _snap = v;
              _end = null;
            }),
          ),
          TextButton.icon(
            key: const Key('place-new-line'),
            onPressed: _newLine || _lines.isEmpty ? null : _startNewLine,
            icon: const Icon(Icons.add_road_rounded),
            label: const Text('بەشی نوێ'),
          ),
          TextButton.icon(
            key: const Key('place-reset'),
            onPressed: _lines.isEmpty ? null : _resetLines,
            icon: const Icon(Icons.delete_sweep_rounded),
            label: const Text('سڕینەوە'),
          ),
        ]),
        // هەر بەشێک بە جیا دەسڕدرێتەوە
        if (lines.length > 1) ...[
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 4, children: [
            for (var i = 0; i < _lines.length; i++)
              if (_lines[i].length >= 2)
                InputChip(
                  label: Text('بەشی ${i + 1} • ${AttendancePointService.formatMeters(pathLength([_lines[i]]))}'),
                  onDeleted: () => _removeLine(i),
                  deleteButtonTooltipMessage: 'سڕینەوەی ئەم بەشە',
                ),
          ]),
        ],
      ],
      const SizedBox(height: 10),
      TextField(
        controller: _label,
        maxLength: 80,
        onChanged: (_) => setState(() {}),
        decoration: const InputDecoration(
          labelText: 'ناوی شوێن (ئارەزوومەندانە)',
          hintText: 'بۆ نموونە: کۆڵانی مامۆستایان، بازاڕی سەرەکی',
          prefixIcon: Icon(Icons.label_outline_rounded),
          isDense: true,
          counterText: '',
        ),
      ),
      const SizedBox(height: 6),
      Text(
        _place == null ? 'هێشتا شوێن دانەنراوە' : _meaning,
        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
      ),
    ]);
  }

  /// ئەم شوێنە چی دەکات
  String get _meaning {
    if (widget.kind == PlaceKind.end) {
      final one = widget.who.length == 1;
      return '${one ? 'ئەم کەسە' : 'ئەم کەسانە'} تەنها ${_isLine ? 'لە $_buffer مەتری ئەم هێڵەوە' : 'لە ناو ئەم بازنەیەوە'} '
          '${one ? 'دەتوانێت «کۆتایی کار» دابگرێت' : 'دەتوانن «کۆتایی کار» دابگرن'}. ئەگەر لابرا، سیستەم خۆی لە کۆتایی شەفتدا کارەکە کۆتایی پێدەهێنێت.';
    }
    if (!_send) return 'بۆ نەخشە و پێداچوونەوەیە: دیار دەبێت لە شوێنی کارەکەیەتی یان نا. ڕێگری لە ناردنی ئامادەبوون ناکات.';
    final group = widget.who.any((t) => t.isGroup);
    final one = _one != null && !group;
    return '${group ? 'چاودێر و هەموو کارمەندەکانی ${_one != null ? 'تیمەکە' : 'تیمەکان'}' : one ? 'ئەم کەسە (لەبری شوێنی تیمەکەی)' : 'ئەم کەسانە (لەبری شوێنی تیمەکەیان)'} '
        'تەنها ${_isLine ? 'لە $_buffer مەتری ئەم هێڵەوە' : 'لە ناو ئەم بازنەیەوە'} '
        '${one ? 'دەتوانێت ئامادەبوون بنێرێت' : 'دەتوانن ئامادەبوون بنێرن'} (وردی GPS تا 50 مەتر لێخۆشبوونی هەیە).';
  }

  Widget _actions() => Row(children: [
        if (widget.initial != null) ...[
          OutlinedButton.icon(
            key: const Key('point-clear'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.absent,
              side: BorderSide(color: AppColors.absent),
              minimumSize: const Size(0, 52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
            ),
            onPressed: _saving ? null : _clear,
            icon: const Icon(Icons.location_off_rounded),
            label: const Text('لابردن'),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: FilledButton.icon(
            key: const Key('point-save'),
            style: FilledButton.styleFrom(
              backgroundColor: placeBlue,
              minimumSize: const Size(0, 52),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
            ),
            onPressed: _saving || !_dirty ? null : _save,
            icon: _saving
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                : const Icon(Icons.check_rounded),
            label: Text(widget.initial == null ? 'دانانی شوێن' : 'پاشەکەوتکردن',
                style: const TextStyle(fontWeight: FontWeight.w900)),
          ),
        ),
      ]);
}

class _MapButton extends StatelessWidget {
  const _MapButton({super.key, required this.icon, required this.tooltip, this.onTap});

  final IconData? icon;
  final String tooltip;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surface,
        elevation: 4,
        shadowColor: Colors.black26,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: tooltip,
          onPressed: onTap,
          icon: icon == null
              ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Icon(icon, color: onTap == null ? AppColors.muted : AppColors.fg(placeBlue)),
        ),
      );
}

class _Dot extends StatelessWidget {
  const _Dot(this.color, this.size);

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2.5),
          boxShadow: const [BoxShadow(color: Colors.black38, blurRadius: 4)],
        ),
      );
}
