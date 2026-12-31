// lib/screens/worker/my_places.dart
//
// 🗺️ کارتی «شوێنەکانی کارم» (لە ژێر کاتی کارکردن) و نەخشەکەی.
// کارتەکە تەنها ناو و دووری پیشان دەدات؛ نەخشەکە بە دەستلێدان دەکرێتەوە، با پەڕەی کار سووک بمێنێتەوە.
// هیچ شوێنێک دانەنراوە = کارتەکە دیار نییە.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/attendance_point_service.dart';
import '../../services/duty_service.dart' show WorkerShift;
import '../../services/my_places.dart';
import '../../services/neighborhood_service.dart';
import '../../services/place_geometry.dart';
import '../../services/server_clock.dart';
import '../../theme.dart';
import '../../widgets/map_pin.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import '../attendance_widgets.dart';
import '../places/place_layers.dart';
import '../tracking_screen.dart' show NeighborhoodLayer, mapWithNotice, osmTiles;

const _askSupervisor = 'ئەمڕۆ لە تیمێکی تریت؛ شوێنەکەت لە چاودێرەکەت بپرسە';

/// ناوی شوێنێک: ئەوەی سەرپەرشتیار نووسیویەتی، ئەگەرنا گەڕەکەکەی
String myPlaceName(AttendancePoint p, PlaceKind kind) {
  final label = p.label.trim();
  if (label.isNotEmpty && label != kind.title) return label;
  final at = placeLabelPoint(p);
  return NeighborhoodService.nameAt(at.latitude, at.longitude) ?? 'لەسەر نەخشە دیاری کراوە';
}

/// «لێرەیت» یان «350 مەتر»؛ null = شوێنەکەم نازانرێت یان زۆر ناڕوونە
(String, bool)? _away(List<AttendancePoint> places, Position? me) {
  if (me == null || places.isEmpty || me.accuracy > 300) return null;
  final p = AttendancePointService.nearest(places, me.latitude, me.longitude);
  if (p.contains(me.latitude, me.longitude, accuracy: me.accuracy)) return ('لێرەیت', true);
  return (AttendancePointService.formatMeters(p.outsideBy(me.latitude, me.longitude)), false);
}

class MyPlacesCard extends StatefulWidget {
  const MyPlacesCard({super.key, required this.shifts});

  /// لە کاتی کاردا تەنها شەفتەکەی ئێستا؛ ئەگەرنا هەموو شەفتەکانی خۆی
  final List<WorkerShift> shifts;

  @override
  State<MyPlacesCard> createState() => _MyPlacesCardState();
}

class _MyPlacesCardState extends State<MyPlacesCard> with RefreshOn {
  MyPlaces _places = const MyPlaces();
  Position? _me;
  Timer? _tick;
  late final AppLifecycleListener _life;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    // دوورییەکە لەگەڵ ڕۆیشتندا دەگۆڕێت؛ تەنها کاتێک شاشەکە کراوەیە
    _tick = Timer.periodic(const Duration(minutes: 2), (_) {
      final state = WidgetsBinding.instance.lifecycleState;
      if (state == null || state == AppLifecycleState.resumed) unawaited(_locate());
    });
    _life = AppLifecycleListener(onResume: _locate);
  }

  @override
  void dispose() {
    _life.dispose();
    _tick?.cancel();
    super.dispose();
  }

  @override
  void onRefreshAll() => _load();

  List<MyPlaceRow> get _rows => _places.rows(widget.shifts, ServerClock.now());

  Future<void> _load() async {
    final r = await MyPlaces.load(_places);
    if (!mounted) return;
    setState(() => _places = r);
    await _locate();
  }

  Future<void> _locate() async {
    if (_rows.every((r) => r.places.isEmpty)) return;
    final p = await AttendancePointService.quietHere();
    if (mounted) setState(() => _me = p);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    if (rows.isEmpty) return const SizedBox.shrink();
    final map = rows.any((r) => r.places.isNotEmpty);
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Card(
        key: const Key('my-places'),
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: !map
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => MyPlacesScreen(rows: rows, me: _me))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.map_rounded, color: AppColors.brand, size: 20),
                const SizedBox(width: 8),
                const Expanded(
                    child: Text('شوێنەکانی کارم', style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg))),
                if (map) ...[
                  Text('نەخشە',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, color: AppColors.fg(AppColors.brand))),
                  Icon(Icons.chevron_right_rounded, color: AppColors.fg(AppColors.brand), size: 20),
                ],
              ]),
              for (final r in rows)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: _PlaceLine(
                    kind: r.kind,
                    shift: r.shift,
                    name: r.moved ? _askSupervisor : {for (final p in r.places) myPlaceName(p, r.kind)}.join('، '),
                    trailing: switch (_away(r.places, _me)) {
                      null => null,
                      (final text, final here) => ProTag(text, color: here ? AppColors.present : AppColors.muted),
                    },
                  ),
                ),
            ]),
          ),
        ),
      ),
    );
  }
}

/// ئایکۆنی جۆرەکە بە ڕەنگی سەر نەخشە، جۆرەکە و ناوی شوێنەکە
class _PlaceLine extends StatelessWidget {
  const _PlaceLine({required this.kind, required this.name, this.shift = '', this.trailing});

  final PlaceKind kind;
  final String name, shift;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Row(children: [
        ProIcon(kind.icon, color: kind.color),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text([kind.myTitle, if (shift.isNotEmpty) shift].join(' • '),
                style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.muted)),
            Text(name,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w800, height: 1.4, color: AppColors.ink)),
          ]),
        ),
        if (trailing != null) ...[const SizedBox(width: 8), trailing!],
      ]);
}

/// نەخشەی گەورە: هەموو شوێنەکان بە ڕەنگی جیا، شوێنی خۆم، و ڕێگا بە Google Maps
class MyPlacesScreen extends StatefulWidget {
  const MyPlacesScreen({super.key, required this.rows, this.me, this.locate = AttendancePointService.here});

  final List<MyPlaceRow> rows;

  /// ئەوەی کارتەکە زانیویەتی، تا وردترین دێت
  final Position? me;

  /// بۆ تاقیکردنەوە
  final Future<Position?> Function() locate;

  @override
  State<MyPlacesScreen> createState() => _MyPlacesScreenState();
}

class _MyPlacesScreenState extends State<MyPlacesScreen> {
  final _map = MapController();
  late Position? _me = widget.me;
  bool _finding = false;

  /// هەر شوێنێک لە ڕیزی خۆیدا (ڕیزێک دەکرێت زیاتر لە یەکی تێدا بێت)
  late final _all = [
    for (final r in widget.rows)
      for (final p in r.places) (row: r, place: p),
  ];

  @override
  void initState() {
    super.initState();
    unawaited(_locate());
  }

  @override
  void dispose() {
    _map.dispose();
    super.dispose();
  }

  LatLng? get _here => _me == null ? null : LatLng(_me!.latitude, _me!.longitude);

  Future<void> _locate({bool show = false}) async {
    if (_finding) return;
    setState(() => _finding = true);
    final p = await widget.locate();
    if (!mounted) return;
    setState(() {
      _finding = false;
      _me = p ?? _me;
    });
    if (!show) return;
    if (p == null) {
      attSnack(context, 'شوێنەکەت نەدۆزرایەوە. لۆکەیشن هەڵبکە و دووبارە هەوڵ بدەرەوە.', ok: false);
    } else {
      _fit([_here!]);
    }
  }

  void _fit(List<LatLng> points) => _map.fitCamera(
      CameraFit.coordinates(coordinates: points, padding: const EdgeInsets.all(48), maxZoom: 17));

  /// هێڵ: نزیکترین خاڵی لێمەوە، ئەگەر شوێنەکەم زانرابێت
  LatLng _door(AttendancePoint p) => switch (_here) {
        final me? when p.isLine => nearestOnPath(p.path, me)?.point ?? placeLabelPoint(p),
        _ => placeLabelPoint(p),
      };

  Future<void> _go(AttendancePoint p) async {
    final to = _door(p);
    var ok = false;
    try {
      ok = await launchUrl(
          Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${to.latitude},${to.longitude}'),
          mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('⚠️ directions: $e');
    }
    if (!ok && mounted) attSnack(context, 'نەخشەی مۆبایلەکەت نەکرایەوە', ok: false);
  }

  /// دەستپێکردن و کۆتایی زۆرجار هەمان گەراجن: یەک نیشانە بە هەردوو ناوەوە
  List<Marker> _pins() {
    final spots = <String, List<({MyPlaceRow row, AttendancePoint place})>>{};
    for (final e in _all) {
      final at = placeLabelPoint(e.place);
      (spots['${at.latitude},${at.longitude}'] ??= []).add(e);
    }
    return [
      for (final s in spots.values)
        () {
          final kind = s.first.row.kind;
          final tag = PlaceTag({for (final e in s) e.row.kind.myTitle}.join(' و '), kind.color);
          return s.first.place.isLine
              ? Marker(point: placeLabelPoint(s.first.place), width: 170, height: 28, child: tag)
              : pinMarker(s.first.place.center, color: kind.color, label: tag, labelWidth: 170);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final me = _here;
    return Scaffold(
      appBar: ProBar(title: const ProBarTitle('شوێنەکانی کارم')),
      body: Column(children: [
        Expanded(
          child: Stack(children: [
            Positioned.fill(
              child: mapWithNotice(FlutterMap(
                mapController: _map,
                options: MapOptions(
                  initialCameraFit: CameraFit.coordinates(
                      coordinates: [for (final e in _all) ...e.place.outline], padding: const EdgeInsets.all(48), maxZoom: 17),
                  initialCenter: _all.first.place.center,
                ),
                children: [
                  osmTiles(),
                  const NeighborhoodLayer(tappable: false),
                  ...placeLayers([for (final e in _all) PlaceDraw(e.place, e.row.kind.color, strong: true)]),
                  if (me != null) accuracyLayer([(me, _me!.accuracy, AppColors.absent)]),
                  MarkerLayer(markers: [
                    ..._pins(),
                    if (me != null)
                      Marker(
                        key: const Key('my-places-me'),
                        point: me,
                        width: 22,
                        height: 22,
                        child: Container(
                          decoration: BoxDecoration(
                            color: AppColors.absent,
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 3),
                            boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4)],
                          ),
                        ),
                      ),
                  ]),
                ],
              )),
            ),
            Positioned(
              left: 8,
              bottom: 24,
              child: Material(
                color: AppColors.surface,
                elevation: 3,
                borderRadius: BorderRadius.circular(AppRadius.lg),
                child: InkWell(
                  key: const Key('my-places-locate'),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  onTap: _finding ? null : () => _locate(show: true),
                  child: Tooltip(
                    message: 'شوێنی خۆم',
                    child: SizedBox(
                      width: 48,
                      height: 48,
                      child: _finding
                          ? const Padding(padding: EdgeInsets.all(14), child: CircularProgressIndicator(strokeWidth: 2.5))
                          : Icon(Icons.my_location_rounded, color: AppColors.fg(AppColors.absent)),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
        _panel(context),
      ]),
    );
  }

  Widget _panel(BuildContext context) => Material(
        color: AppColors.surface,
        elevation: 8,
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .42),
            child: ListView(
              shrinkWrap: true,
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
              children: [
                for (final (i, e) in _all.indexed)
                  InkWell(
                    key: Key('my-place-$i'),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                    onTap: () => _fit(e.place.outline),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                      child: _PlaceLine(
                        kind: e.row.kind,
                        shift: [
                          if (e.row.shift.isNotEmpty) e.row.shift,
                          if (_away([e.place], _me) case (final text, _)) text,
                        ].join(' • '),
                        name: myPlaceName(e.place, e.row.kind),
                        trailing: FilledButton.tonalIcon(
                          key: Key('my-place-go-$i'),
                          onPressed: () => _go(e.place),
                          icon: const Icon(Icons.directions_rounded),
                          label: const Text('ڕێگا'),
                        ),
                      ),
                    ),
                  ),
                for (final r in widget.rows)
                  if (r.moved)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
                      child: _PlaceLine(kind: r.kind, shift: r.shift, name: _askSupervisor),
                    ),
              ],
            ),
          ),
        ),
      );
}
