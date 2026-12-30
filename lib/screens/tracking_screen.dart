// lib/screens/tracking_screen.dart
//
// 🗺️ شوێنی کرێکاران (سەرپەرشتیار و چاودێر): کێ کەی دەستی بە کار کرد، سێلفییەکەی،
// دوایین شوێنی، و ڕێڕەوی هەر کرێکارێک لەسەر نەخشە (OpenStreetMap، بێ کلیل).
// ⚠️ ئاگادارییەکان: چاودێر و ئەپ یەک ناڵێن، یان دوو مۆبایل پێکەوە ڕۆیشتوون.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/neighborhood_service.dart';
import '../services/attendance_point_service.dart';
import '../services/attendance_service.dart';
import '../theme.dart';
import '../widgets/pro_frame.dart';
import '../services/face_match.dart';
import '../services/features.dart';
import '../services/team_areas.dart';
import '../services/track_timeline.dart';
import 'admin/team_area_screen.dart';
import 'attendance_widgets.dart';
import 'face_review_screen.dart';
import 'places/place_editor.dart';
import 'places/place_layers.dart';
import 'tracking_alerts.dart';
import 'places/places_screen.dart';
import 'route_days_screen.dart';
import '../widgets/att_alert.dart';
import '../widgets/app_window.dart';
import '../widgets/map_pin.dart';
import '../widgets/pro_ui.dart';

/// 🤖 نمرەی ڕووخسار لە خوار سنوورەکەیە؟
bool _lowFace(double? score) => FaceMatch.suspicious(score, FeatureService.current.value.faceMatchMin);

/// «• باتری 63%» بۆ ئاگادارییەکانی لۆکەیشن/ئینتەرنێت؛ باتری زۆر ← ڕوونە کە بیانووی «شەحنی نەما» ڕاست نییە
String batteryNote(int? battery, {bool last = false}) {
  if (battery == null) return '';
  final label = last ? 'دوایین باتری' : 'باتری';
  return ' • $label $battery% (${battery >= 20 ? 'شەحنی تەواو نەبووبوو' : 'شەحنی خەریک بوو تەواو بێت'})';
}

/// «7:10 تا 7:50 (40 خولەک)» — بۆشایی شوێن: هێشتا بەردەوامە، یان دواتر شوێنەکانی گەڕانەوە
String gapDetail(LocationGap g) {
  final from = attClock(g.from), to = g.to;
  if (!g.gpsOff && to == null) return '${g.minutes} خولەکە، دوایین $from${batteryNote(g.battery, last: true)}';
  return '$from تا ${to == null ? 'ئێستا' : attClock(to)} (${g.minutes} خولەک)${batteryNote(g.battery, last: !g.gpsOff)}';
}

/// ناوەندی کەلار
const kalarCenter = LatLng(34.6297, 45.3222);

/// نەخشەی OpenStreetMap؛ ئەگەر سێرڤەرەکەی وێنەیەکی نەدا (ڕاگرتن یان هێڵی خراپ)
/// ئەو پارچەیە لە CARTO وەردەگیرێت تا نەخشەکە بەتاڵ نەمێنێت.
/// تایلەکانی نەخشە: CARTO سەرەکییە (لەسەر ویندۆز و وێب جێگیرترە)، OSM یەدەگە
/// 🗺️ جۆری نەخشە: تاریک (وەک ڕێبەری کەلار)، ئاسایی یان وێنەی ئاسمانی؛ پاشەکەوت دەکرێت
enum MapStyle { dark, normal, satellite }

final mapStyle = ValueNotifier<MapStyle>(MapStyle.dark);
bool _mapStyleLoaded = false;

Future<void> _loadMapStyle() async {
  if (_mapStyleLoaded) return;
  _mapStyleLoaded = true;
  try {
    final p = await SharedPreferences.getInstance();
    final v = p.getString('map_style');
    mapStyle.value = MapStyle.values.firstWhere((e) => e.name == v, orElse: () => MapStyle.dark);
  } catch (_) {}
}

/// بۆ «ڕێکخستنەکان»: جۆری نەخشەی پاشەکەوتکراو بخوێنەوە
Future<void> loadMapStyle() => _loadMapStyle();

Future<void> setMapStyle(MapStyle s) async {
  mapStyle.value = s;
  try {
    final p = await SharedPreferences.getInstance();
    await p.setString('map_style', s.name);
  } catch (_) {}
}

/// هەڵبژاردنی جۆری نەخشە
Future<void> pickMapStyle(BuildContext context) async {
  final s = await attPickSheet<MapStyle>(context,
      title: 'جۆری نەخشە',
      icon: Icons.layers_rounded,
      options: const [
        (MapStyle.dark, 'تاریک', 'وەک نەخشەی ڕێبەری کەلار'),
        (MapStyle.normal, 'ئاسایی', 'نەخشەی ڕووناک'),
        (MapStyle.satellite, 'وێنەی ئاسمانی', 'Satellite'),
      ]);
  if (s != null) await setMapStyle(s);
}

IconData mapStyleIcon(MapStyle s) => switch (s) {
      MapStyle.dark => Icons.dark_mode_rounded,
      MapStyle.normal => Icons.light_mode_rounded,
      MapStyle.satellite => Icons.satellite_alt_rounded,
    };

/// پێچەوانەکردنەوەی ڕەنگ + شینی تۆخ ← هەمان هەستی نەخشە تاریکەکەی ڕێبەری کەلار
const _navyMatrix = <double>[
  -0.1645, -0.3229, -0.0627, 0, 168.25, //
  -0.1794, -0.3522, -0.0684, 0, 185.0, //
  -0.2093, -0.4109, -0.0798, 0, 226.5, //
  0, 0, 0, 1, 0,
];

Widget _navyTiles(BuildContext context, Widget tile, TileImage image) =>
    ColorFiltered(colorFilter: const ColorFilter.matrix(_navyMatrix), child: _plainTiles(context, tile, image));

Widget _plainTiles(BuildContext context, Widget tile, TileImage image) {
  final done = image.loadFinishedAt;
  if (done != null && !image.loadError) mapTiles.tileLoaded(done);
  return tile;
}

TileLayer _osmLayer({Key? key, TileBuilder container = _plainTiles}) => TileLayer(
      key: key,
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      fallbackUrl: 'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
      userAgentPackageName: 'iq.kalar.waste.kalar_waste_attendance',
      maxNativeZoom: 19,
      tileBuilder: container,
      errorTileCallback: (tile, error, stack) => mapTiles.tileFailed(),
    );

Widget osmTiles() {
  _loadMapStyle();
  return ValueListenableBuilder<MapStyle>(
    valueListenable: mapStyle,
    builder: (context, st, _) => switch (st) {
      MapStyle.satellite => TileLayer(
          key: const ValueKey('tiles-sat'),
          // 📱 شاشەی ورد: وێنەی دوو ئەوەندە ڕوون. تەنها بۆ ئاسمانی — لە نەخشەی ئاساییدا ناوەکان
          // بچووک دەبوونەوە و سێرڤەرە خۆبەخشەکەی OSM چوار ئەوەندە بارگران دەبوو.
          retinaMode: MediaQuery.devicePixelRatioOf(context) >= 2,
          urlTemplate: 'https://server.arcgisonline.com/ArcGIS/rest/services/World_Imagery/MapServer/tile/{z}/{y}/{x}',
          userAgentPackageName: 'iq.kalar.waste.kalar_waste_attendance',
          maxNativeZoom: 18,
          tileBuilder: _plainTiles,
          errorTileCallback: (tile, error, stack) => mapTiles.tileFailed(),
        ),
      MapStyle.dark => _osmLayer(key: const ValueKey('tiles-dark'), container: _navyTiles),
      MapStyle.normal => _osmLayer(key: const ValueKey('tiles-osm')),
    },
  );
}

/// دوگمەی گۆڕینی نەخشە (ئاسایی ⇄ ئاسمانی)
class MapStyleButton extends StatelessWidget {
  const MapStyleButton({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<MapStyle>(
        valueListenable: mapStyle,
        builder: (_, st, _) {
          final dark = st != MapStyle.normal;
          return Material(
            color: dark ? const Color(0xFF232838) : AppColors.surface,
            elevation: 3,
            shadowColor: const Color(0x33000000),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            child: InkWell(
              key: const ValueKey('map-style'),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              onTap: () => pickMapStyle(context),
              child: Tooltip(
                message: 'جۆری نەخشە',
                child: SizedBox(
                    width: 44,
                    height: 44,
                    child: Icon(mapStyleIcon(st), color: dark ? const Color(0xFF7FD8B0) : attGreen, size: 22)),
              ),
            ),
          );
        },
      );
}

/// سەرچاوەی وێنەی ئاسمانی (پێویستە دیار بێت)
Widget _satCredit() => ValueListenableBuilder<MapStyle>(
      valueListenable: mapStyle,
      builder: (_, st, _) => st != MapStyle.satellite
          ? const SizedBox.shrink()
          : Positioned(
              right: 6,
              bottom: 4,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                color: Colors.white.withValues(alpha: .75),
                // کۆڵان و گەڕەکەکان لە OpenStreetMap ـەوەن (ODbL)
                child: const Text('Imagery © Esri • © OpenStreetMap',
                    textDirection: TextDirection.ltr, style: TextStyle(fontSize: AppText.micro, color: Color(0xFF13221A))),
              ),
            ),
    );

/// ئایا وێنەکانی نەخشە بار دەبن؟ یەک وێنەی شکستخواردوو بەس نییە بۆ ئاگاداری (زۆر جار هێڵی کاتییە)،
/// و هەر وێنەیەک دواتر بار بێت ئاگادارییەکە لادەبات.
class MapTileHealth {
  final failing = ValueNotifier<bool>(false);
  int _failed = 0;
  DateTime? _lastFail;

  void tileFailed([DateTime? at]) {
    _lastFail = at ?? DateTime.now();
    if (++_failed >= 3) failing.value = true;
  }

  /// لە کاتی build بانگ دەکرێت، بۆیە ئاگادارییەکە دوای فرەیمەکە لادەبرێت.
  /// [at]: وێنەیەک کە پێش هەڵەکە بار بووە نابێتە بەڵگەی گەڕانەوەی هێڵ.
  void tileLoaded(DateTime at) {
    if (_failed == 0 || !at.isAfter(_lastFail!)) return;
    _failed = 0;
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (_failed == 0) failing.value = false;
      })
      ..ensureVisualUpdate();
  }
}

final mapTiles = MapTileHealth();

/// «نەخشە بار نابێت». لە شاشەکانی پڕ-نەخشەدا لە ژێر سەردێڕەکە دابنرێت، نەک لەسەر نەخشەکە (لەوێ دادەپۆشرێت)
class MapTilesNotice extends StatelessWidget {
  const MapTilesNotice({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: mapTiles.failing,
        builder: (_, failing, _) => !failing
            ? const SizedBox.shrink()
            : Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Material(
                  color: Colors.white.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text('وێنەی نەخشەکە بار نابێت — ئینتەرنێت یان فایەروۆڵ بپشکنە',
                        style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: Color(0xFFB23A0A))),
                  ),
                ),
              ),
      );
}

/// نەخشەکە لەگەڵ دوگمەی جۆری نەخشە و ئاگاداری «نەخشە بار نابێت»
/// [top]: ئەگەر دوگمەی تر لە سەرەوەی نەخشەکەن، ئەمانە دەچنە ژێریان.
/// [controls]: false = شاشەکە سەردێڕی خۆی هەیە و [MapTilesNotice] لەوێ دادەنێت.
/// ⚠️ SizedBox.expand: بەبێ ئەوە لە ناو Column/Expanded پانییەکەی دەبێت 0 و نەخشەکە بەتاڵ دەردەکەوێت
Widget mapWithNotice(Widget map, {bool controls = true, double top = 0}) => SizedBox.expand(child: Stack(children: [
      Positioned.fill(child: map),
      _satCredit(),
      if (controls)
        Positioned(
          top: top,
          left: 8,
          right: 8,
          child: const Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            MapTilesNotice(),
            SizedBox(height: 8),
            Align(alignment: Alignment.centerLeft, child: MapStyleButton()),
          ]),
        ),
    ]));

class TrackingScreen extends StatefulWidget {
  const TrackingScreen(
      {super.key, required this.teams, this.overviewLoader, this.isAdmin = false, this.areaLoader, this.placeLoader});

  final List<AttTeam> teams;

  /// سەرپەرشتیار: دوگمەی «ناوچەی کار» و پشکنینی دەرچوون لە ناوچە
  final bool isAdmin;

  /// بۆ تاقیکردنەوە: ناوچەکان و ئەوانەی لە دەرەوە بوون
  final Future<(List<TeamArea>, List<OutsideItem>)> Function(DateTime date)? areaLoader;

  /// بۆ تاقیکردنەوە: لەبری Supabase (ئاگادارییەکان بەتاڵ دەبن)
  final Future<List<DutyOverview>> Function(String team, DateTime date)? overviewLoader;

  /// بۆ تاقیکردنەوە: شوێنەکانی کارکردن، و شوێنەکانی ناردنی ئامادەبوون
  final Future<(List<AttendancePoint> work, List<AttendancePoint> send)> Function()? placeLoader;

  @override
  State<TrackingScreen> createState() => _TrackingScreenState();
}

class _TrackingScreenState extends State<TrackingScreen> {
  /// null = هەموو تیمەکان
  late AttTeam? _team = widget.teams.length > 1 ? null : widget.teams.first;

  /// ڕەنگی هەر تیمێک لەسەر نەخشە
  static const _teamColors = [Color(0xFF16A34A), Color(0xFF2563EB), Color(0xFFD97706), Color(0xFF9333EA), Color(0xFFDB2777)];

  Color _teamColor(String key) {
    final i = widget.teams.indexWhere((t) => t.key == key);
    return _teamColors[(i < 0 ? 0 : i) % _teamColors.length];
  }

  String _teamName(String key) => widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ?? key;

  bool _inTeam(String key) => _team == null || _team!.key == key;
  DateTime _date = DateTime.now();
  List<DutyOverview>? _items;

  /// تیمەکانی تری هەمان کەس (چاودێرێک کە لە چەند تیمێکدایە تەنها یەک جار دەردەکەوێت)
  Map<int, List<String>> _extraTeams = const {};
  List<MismatchItem> _mismatch = const [];
  List<TogetherItem> _together = const [];
  List<LocationGap> _gaps = const [];
  Map<int, IdleRow> _idle = const {};
  List<PairCheck> _pairs = const [];
  List<CheckItem> _checks = const [];
  List<FaceFlag> _flags = const [];
  List<TeamArea> _areas = const [];
  List<OutsideItem> _outside = const [];

  /// 📍 شوێنی کارکردنی هەر کەسێک (سەرپەرشتیار)
  Map<int, AttendancePoint> _places = const {};

  /// 📍 شوێنەکانی ناردنی ئامادەبوون: هی تیم و شەفتێک، یان تایبەت بە کەسێک
  List<AttendancePoint> _sends = const [];

  /// 🏘️ سنووری گەڕەکەکانی کەلار
  List<Neighborhood> _hoods = const [];
  String? _selHood;
  bool _showHoods = true;
  bool _error = false;

  bool get _isToday => AttendanceService.ymd(_date) == AttendanceService.ymd(DateTime.now());

  /// 🗺️ نەخشەی تەواو: هەر گۆڕانێک لێرە نەخشە کراوەکەش نوێ دەکاتەوە
  final _rev = ValueNotifier<int>(0);

  /// کەسی هەڵبژێردراو لە لیستی لای نەخشەی تەواو (نیشانەکەی گەورەتر دەبێت)
  int? _focus;
  final _search = TextEditingController();
  String _query = '';

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _rev.value++;
  }

  @override
  void initState() {
    super.initState();
    _load();
    NeighborhoodService.load().then((h) {
      if (mounted) setState(() => _hoods = h);
    });
  }

  @override
  void dispose() {
    _rev.dispose();
    _search.dispose();
    super.dispose();
  }

  /// ژمارەی دوایین بارکردن: وەڵامی کۆن (ڕۆژ یان تیمێکی تر) کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  Future<void> _load() async {
    final req = ++_req;
    setState(() {
      _error = false;
      _items = null;
    });
    try {
      final overview = widget.overviewLoader ?? AttendanceService.dutyOverview;
      final test = widget.overviewLoader != null;
      final r = await Future.wait<Object>([
        _team != null
            ? overview(_team!.key, _date)
            : Future.wait([for (final t in widget.teams) overview(t.key, _date)]).then((l) => [for (final x in l) ...x]),
        test ? Future.value(<MismatchItem>[]) : AttendanceService.mismatchReport(_date).catchError((Object _) => <MismatchItem>[]),
        test ? Future.value(<TogetherItem>[]) : AttendanceService.togetherReport(_date).catchError((Object _) => <TogetherItem>[]),
        test ? Future.value(<CheckItem>[]) : AttendanceService.checksReport(_date).catchError((Object _) => <CheckItem>[]),
        test ? Future.value(<FaceFlag>[]) : AttendanceService.faceFlags(_date).catchError((Object _) => <FaceFlag>[]),
        test ? Future.value(<LocationGap>[]) : AttendanceService.locationGaps(_date).catchError((Object _) => <LocationGap>[]),
        test ? Future.value(<IdleRow>[]) : AttendanceService.idleReport(_date).catchError((Object _) => <IdleRow>[]),
        test ? Future.value(<PairCheck>[]) : AttendanceService.togetherChecks(_date).catchError((Object _) => <PairCheck>[]),
        widget.areaLoader != null
            ? widget.areaLoader!(_date)
            : !widget.isAdmin || test
                ? Future.value((<TeamArea>[], <OutsideItem>[]))
                : Future.wait([TeamAreas.list(), TeamAreas.outside(_date)])
                    .then((l) => (l[0] as List<TeamArea>, l[1] as List<OutsideItem>))
                    .catchError((Object _) => (<TeamArea>[], <OutsideItem>[])),
        widget.placeLoader != null
            ? widget.placeLoader!()
            : !widget.isAdmin || test
                ? Future.value((<AttendancePoint>[], <AttendancePoint>[]))
                : Future.wait([AttendancePointService.list(PlaceKind.work), AttendancePointService.list(PlaceKind.send)])
                    .then((l) => (l[0], l[1]))
                    .catchError((Object _) => (<AttendancePoint>[], <AttendancePoint>[])),
      ]);
      if (mounted && req == _req) {
        setState(() {
          final (list, extra) = dedupeOverview(r[0] as List<DutyOverview>);
          _items = list;
          _extraTeams = extra;
          _mismatch = (r[1] as List<MismatchItem>).where((m) => _inTeam(m.team)).toList();
          _together = (r[2] as List<TogetherItem>).where((t) => _inTeam(t.teamA) || _inTeam(t.teamB)).toList();
          _checks = (r[3] as List<CheckItem>).where((c) => _inTeam(c.team)).toList();
          _flags = (r[4] as List<FaceFlag>).where((f) => _inTeam(f.team)).toList();
          _gaps = (r[5] as List<LocationGap>).where((g) => _inTeam(g.team)).toList();
          _idle = {for (final x in r[6] as List<IdleRow>) x.workerId: x};
          _pairs = (r[7] as List<PairCheck>).where((p) => _inTeam(p.team)).toList();
          final (areas, outside) = r[8] as (List<TeamArea>, List<OutsideItem>);
          _areas = areas.where((a) => _inTeam(a.team)).toList();
          _outside = outside.where((o) => _inTeam(o.team)).toList();
          final (work, send) = r[9] as (List<AttendancePoint>, List<AttendancePoint>);
          _places = {for (final p in work) p.workerId: p};
          _sends = send;
        });
      }
    } catch (e) {
      debugPrint('⚠️ duty overview: $e');
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  /// پاڵاوتنی لیست: all | working | not | done | other
  String _status = 'all';

  String _statusOf(DutyOverview i) => i.startedAt != null
      ? (i.endedAt == null ? 'working' : 'done')
      : (i.onLeave || !i.hasPhone ? 'other' : 'not');

  void _pickTeam(AttTeam? t) {
    setState(() => _team = t);
    _load();
  }

  void _shiftDay(int d) {
    setState(() => _date = _date.add(Duration(days: d)));
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final started = items?.where((i) => i.startedAt != null).toList() ?? const [];
    final notStarted = items?.where((i) => i.startedAt == null && !i.onLeave && i.hasPhone).toList() ?? const [];
    final others = items?.where((i) => i.startedAt == null && (i.onLeave || !i.hasPhone)).toList() ?? const [];
    final withPos = items?.where((i) => i.lastLat != null).toList() ?? const [];
    final ordered = [...started, ...notStarted, ...others];
    final shown = _status == 'all' ? ordered : ordered.where((i) => _statusOf(i) == _status).toList();

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.paper,
        appBar: ProBar(
          title: ProBarTitle('نەخشەی کرێکاران', subtitle: '${_team?.name ?? 'هەموو تیمەکان'} • ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}'),
          actions: [
            if (widget.isAdmin)
              IconButton(
                tooltip: 'ناوچەی کاری تیمەکان',
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => TeamAreaScreen(teams: widget.teams)));
                  _load();
                },
                icon: const Icon(Icons.pentagon_outlined),
              ),
            if (widget.isAdmin)
              IconButton(
                tooltip: 'شوێنی ناردن و کار',
                onPressed: () async {
                  await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PlacesScreen()));
                  if (mounted) _load();
                },
                icon: const Icon(Icons.share_location_rounded),
              ),
            IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 1000;
            final side = ProPage.side(c.maxWidth);
            final gap = SizedBox(height: wide ? 16 : 12);
            final controls = <Widget>[
              if (widget.teams.length > 1) ...[_teamBar(wide: wide), gap],
            ];
            if (_error || items == null) {
              return ProPage(maxWidth: ProWidth.form, children: [
                ...controls,
                _dateBar(),
                gap,
                if (_error)
                  attErrorView('نەتوانرا بار بکرێت', _load, card: true)
                else
                  const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              ]);
            }
            final summary = <Widget>[
              _hero(items, started, notStarted, wide: wide),
              gap,
              TrackAlertsTile(alerts: _alertList(), onTap: _openAlerts),
              _checksCard(),
              _pairsCard(),
              _idleCard(),
            ];
            final list = <Widget>[
              _statusBar(ordered, wide: wide),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                attEmptyView(Icons.person_search_rounded, 'هیچ کەسێک لەم بەشەدا نییە', card: true)
              else
                for (final i in shown) _personCard(context, i),
            ];
            if (wide) {
              return Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(
                  width: (c.maxWidth * .44).clamp(480.0, 600.0),
                  child: ListView(
                    padding: EdgeInsetsDirectional.fromSTEB(side, 20, 16, 24),
                    children: [...controls, ...summary, const SizedBox(height: 4), ...list],
                  ),
                ),
                Expanded(
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(0, 20, side, 24),
                    child: _mapCard(withPos, expand: true),
                  ),
                ),
              ]);
            }
            return ListView(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 24),
              children: [
                ...controls,
                ...summary,
                _mapCard(withPos),
                const SizedBox(height: 14),
                ...list,
              ],
            );
          }),
        ),
      ),
    );
  }

  // ── تیمەکان: لە کۆمپیوتەر هەموویان دیارن، لە مۆبایل ڕیزێکی خشۆک ──
  Widget _teamBar({required bool wide}) {
    final pills = [
      ProPill(label: 'هەموو تیمەکان', dense: true, selected: _team == null, onTap: () => _pickTeam(null)),
      for (final t in widget.teams)
        ProPill(
            key: ValueKey('team-${t.key}'),
            label: t.name,
            dense: true,
            dot: _teamColor(t.key),
            selected: _team?.key == t.key,
            onTap: () => _pickTeam(t)),
    ];
    return _pillRow(pills, wide: wide, key: const ValueKey('team-bar'));
  }

  Widget _pillRow(List<Widget> pills, {required bool wide, Key? key}) => wide
      ? Wrap(key: key, spacing: 8, runSpacing: 8, children: pills)
      : SingleChildScrollView(
          key: key,
          scrollDirection: Axis.horizontal,
          child: Row(children: [
            for (final (i, w) in pills.indexed) ...[if (i > 0) const SizedBox(width: 8), w],
          ]),
        );

  // ── ڕۆژ ── (لە ناو کارتی سەوزی سەرەوە [onDark]، یان بەتەنها لە کاتی بارکردن)
  Widget _dateBar({bool onDark = false}) {
    final fg = onDark ? Colors.white : attGreen, sub = onDark ? Colors.white70 : AppColors.muted;
    return Container(
      height: 44,
      decoration: BoxDecoration(
        color: onDark ? const Color(0x1AFFFFFF) : AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: onDark ? null : Border.all(color: AppColors.line),
      ),
      child: Row(children: [
        IconButton(
          tooltip: 'ڕۆژی پێشوو',
          color: onDark ? Colors.white : null,
          onPressed: () => _shiftDay(-1),
          icon: const Icon(Icons.chevron_left_rounded),
        ),
        Expanded(
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: () async {
              final d = await showDatePicker(
                  context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
              if (d != null) {
                setState(() => _date = d);
                _load();
              }
            },
            child: SizedBox.expand(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.calendar_month_rounded, size: 19, color: onDark ? AppColors.gold : attGreen),
                  const SizedBox(width: 8),
                  Text(_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date),
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: fg)),
                  if (_isToday) ...[
                    const SizedBox(width: 8),
                    Text(AttendanceService.dmy(_date), style: TextStyle(color: sub, fontSize: AppText.sm)),
                  ],
                ]),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: 'ڕۆژی دواتر',
          color: onDark ? Colors.white : null,
          disabledColor: onDark ? Colors.white24 : null,
          onPressed: _isToday ? null : () => _shiftDay(1),
          icon: const Icon(Icons.chevron_right_rounded),
        ),
      ]),
    );
  }

  // ── کورتەی ڕۆژ ──
  Widget _hero(List<DutyOverview> items, List<DutyOverview> started, List<DutyOverview> notStarted, {required bool wide}) {
    final counts = {
      for (final p in AppPresence.values)
        p: items.where((i) => appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null) == p).length,
    };
    final working = started.where((i) => i.endedAt == null).length;
    final expected = started.length + notStarted.length;
    final ratio = expected == 0 ? 0.0 : started.length / expected;
    // هەر کەسێک یەک جار: هێڵەکە و ناوەکانی ژێری هەمان ژمارەن
    final parts = [
      ('هاتوون', counts[AppPresence.came]!, const Color(0xFF7FE0A8)),
      ('نەهاتوون', counts[AppPresence.notCame]!, const Color(0xFFFF8A7A)),
      ('مۆڵەت', counts[AppPresence.leave]!, const Color(0xFF8FB8FF)),
      ('بێ ئەپ', counts[AppPresence.noPhone]!, const Color(0xFF8FA39A)),
    ];
    return ProHero(
      padding: EdgeInsets.all(wide ? 16 : 14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _dateBar(onDark: true),
        const SizedBox(height: 14),
        Row(children: [
          SizedBox(
            width: 66,
            height: 66,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: ratio,
                  strokeWidth: 7,
                  strokeCap: StrokeCap.round,
                  backgroundColor: const Color(0x1FFFFFFF),
                  color: const Color(0xFF7FE0A8),
                ),
              ),
              Text('${(ratio * 100).round()}٪',
                  textScaler: TextScaler.noScaling,
                  style: const TextStyle(color: Colors.white, fontSize: AppText.lg, fontWeight: FontWeight.w900)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Wrap(spacing: 12, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                Text.rich(TextSpan(children: [
                  TextSpan(
                      text: '${started.length}',
                      style: TextStyle(
                          fontFamily: AppTheme.display, fontSize: AppText.h1, fontWeight: FontWeight.w800, color: Colors.white)),
                  TextSpan(
                      text: ' لە $expected',
                      style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700, color: Color(0xCCFFFFFF))),
                ])),
                if (_isToday)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(AppRadius.sm)),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.circle, size: 9, color: Color(0xFF7FE0A8)),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text('$working ئێستا لە کاردان',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                      ),
                    ]),
                  ),
              ]),
              Text('${started.length} دەستیان بە کار کردووە • ${notStarted.length} دەستیان پێ نەکردووە',
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm, height: 1.5)),
            ]),
          ),
        ]),
        if (items.isNotEmpty) ...[
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: Row(children: [
              for (final (_, n, c) in parts)
                if (n > 0) Expanded(flex: n, child: Container(height: 8, margin: const EdgeInsetsDirectional.only(end: 2), color: c)),
            ]),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 16, runSpacing: 4, children: [
            for (final (label, n, c) in parts)
              Row(mainAxisSize: MainAxisSize.min, children: [
                Container(width: 9, height: 9, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
                const SizedBox(width: 6),
                Text('$label ', style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm, fontWeight: FontWeight.w600)),
                Text('$n', style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w900)),
              ]),
          ]),
        ],
      ]),
    );
  }

  /// دەستلێدان لە ناوی گەڕەک: دیاری دەکرێت و کێ لەوێیە
  Future<void> _hoodTapped(Neighborhood h, List<DutyOverview> withPos) async {
    setState(() => _selHood = h.name);
    final inside = [for (final i in withPos) if (h.contains(i.lastLat!, i.lastLng!)) i];
    await showHoodSheet(context, h, people: [for (final i in inside) (i.name, LatLng(i.lastLat!, i.lastLng!))]);
    if (mounted) setState(() => _selHood = null);
  }

  Color _pinColor(DutyOverview i) => i.endedAt == null ? _teamColor(i.team) : const Color(0xFF546E7A);

  /// شوێنەکانی ناردنی تیمی هەڵبژێردراو؛ هەمان شوێنی چەند تیم یان شەفتێک یەک جار دەکێشرێت
  List<List<AttendancePoint>> get _sendSpots => mergePlaces(_sends.where((p) => _inTeam(p.team)));

  // ── نەخشە ──
  Widget _map(List<DutyOverview> withPos,
          {MapController? ctrl,
          void Function(DutyOverview)? onTap,
          // ناوەکان ٤٤ پیکسڵ لەسەرووی خاڵەکانن: با نەچنە ژێر دوگمەکانی سەرەوە
          EdgeInsets fitPadding = const EdgeInsets.fromLTRB(62, 92, 62, 30)}) =>
      FlutterMap(
        // کاتێک تیم/ڕۆژ دەگۆڕێت نەخشەکە سەرلەنوێ لەسەر خاڵەکان ڕێکدەخرێتەوە
        key: ctrl != null
            ? const ValueKey('full-map')
            : ValueKey(Object.hashAll([for (final i in withPos) '${i.lastLat},${i.lastLng}'])),
        mapController: ctrl,
        options: MapOptions(
          initialCameraFit: withPos.length > 1
              ? CameraFit.coordinates(
                  coordinates: [for (final i in withPos) LatLng(i.lastLat!, i.lastLng!)],
                  padding: fitPadding,
                  maxZoom: 17,
                )
              : null,
          initialCenter: withPos.length == 1 ? LatLng(withPos.first.lastLat!, withPos.first.lastLng!) : kalarCenter,
          initialZoom: 15,
        ),
        children: [
          osmTiles(),
          if (_showHoods && _hoods.isNotEmpty)
            ...hoodLayers(_hoods, selected: _selHood, onTap: (h) => _hoodTapped(h, withPos)),
          if (_areas.isNotEmpty)
            PolygonLayer(polygons: [
              for (final a in _areas)
                if (a.points.length >= 3)
                  Polygon(
                    points: a.points,
                    color: _teamColor(a.team).withValues(alpha: .08),
                    borderColor: _teamColor(a.team).withValues(alpha: .7),
                    borderStrokeWidth: 2,
                  ),
            ]),
          ...placeLayers([
            for (final same in _sendSpots) PlaceDraw(same.first, _teamColor(same.first.team)),
            // هەمان شوێنی چەند کەسێک: یەک جار دەکێشرێت
            for (final same in mergePlaces([for (final i in _items ?? const <DutyOverview>[]) ?_places[i.workerId]]))
              PlaceDraw(same.first, _teamColor(same.first.team)),
          ]),
          MarkerLayer(markers: [
            for (final same in _sendSpots)
              Marker(
                // لێواری خوارەوەی بازنەکە: لە ناوەڕاستدا دەچێتە ژێر نیشانەی ئەوانەی لەوێن
                point: same.first.isLine
                    ? placeLabelPoint(same.first)
                    : LatLng(same.first.lat - same.first.radius / 111320, same.first.lng),
                width: 190,
                height: 26,
                child: IgnorePointer(
                  child: PlaceTag('ناردن: ${placesTitle(same)}', _teamColor(same.first.team), faded: true),
                ),
              ),
          ]),
          accuracyLayer([for (final i in withPos) (LatLng(i.lastLat!, i.lastLng!), i.lastAcc, _pinColor(i))]),
          MarkerLayer(markers: [
            for (final i in withPos)
              pinMarker(
                LatLng(i.lastLat!, i.lastLng!),
                size: _focus == i.workerId ? 40 : 22,
                color: _pinColor(i),
                label: _PinLabel(i.name, _pinColor(i), accuracy: i.lastAcc, supervisor: i.isSupervisor),
                onTap: onTap == null ? null : () => onTap(i),
              ),
          ]),
        ],
      );

  Widget _mapCard(List<DutyOverview> withPos, {bool expand = false}) {
    final map = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: Stack(children: [
        Positioned.fill(child: mapWithNotice(_map(withPos), top: 42)),
        // سەرەوە: ژمارەی سەر نەخشە + گەورەکردن
        PositionedDirectional(
          top: 10,
          start: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.xl),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.place_rounded, size: 16, color: attGreen),
              const SizedBox(width: 4),
              Text('${withPos.length} لەسەر نەخشە',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: AppColors.fg(Color(0xFF1C2B23)))),
            ]),
          ),
        ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: Material(
            color: AppColors.fill(attGreen),
            borderRadius: BorderRadius.circular(AppRadius.xl),
            elevation: 2,
            child: InkWell(
              key: const ValueKey('open-full-map'),
              borderRadius: BorderRadius.circular(AppRadius.xl),
              onTap: _openFullMap,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.fullscreen_rounded, color: Colors.white, size: 19),
                  SizedBox(width: 5),
                  Text('نەخشەی تەواو',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                ]),
              ),
            ),
          ),
        ),
        if (withPos.isEmpty)
          PositionedDirectional(
            bottom: 10,
            start: 10,
            end: 10,
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: const Color(0xEB1C2B23), borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: const Row(children: [
                Icon(Icons.info_outline_rounded, size: 17, color: Colors.white),
                SizedBox(width: 8),
                Expanded(
                  child: Text('هێشتا هیچ کەسێک شوێنی نەناردووە. کاتێک کرێکار «دەستپێکردنی کار» دادەگرێت لێرە دەردەکەوێت.',
                      style: TextStyle(color: Colors.white, fontSize: AppText.sm)),
                ),
              ]),
            ),
          ),
      ]),
    );
    return expand ? map : SizedBox(height: 330, child: map);
  }

  // ── پاڵاوتنی دۆخ ──
  Widget _statusBar(List<DutyOverview> all, {required bool wide}) {
    int n(String s) => s == 'all' ? all.length : all.where((i) => _statusOf(i) == s).length;
    final opts = <(String, String, Color?)>[
      ('all', 'هەموو', null),
      ('working', 'لە کاردا', attGreen),
      ('not', 'نەهاتوو', attRed),
      ('done', 'تەواوی کرد', Colors.blueGrey),
      ('other', 'مۆڵەت / بێ ئەپ', attBlue),
    ];
    return _pillRow([
      for (final (k, label, c) in opts)
        if (k == 'all' || n(k) > 0)
          ProPill(
              label: label,
              count: n(k),
              dot: c,
              dense: true,
              selected: _status == k,
              onTap: () => setState(() => _status = k)),
    ], wide: wide);
  }

  // ── 🗺️ نەخشەی تەواو: نەخشە هەموو شاشەکە دەگرێت، گەڕان و پاڵاوتن لەسەرییەتی، لیست لە خوارەوە ──
  void _openFullMap() {
    final ctrl = MapController();
    // کۆمپیوتەر: لیستی لای ڕاستیش دادەپۆشێت، چونکە «هەموو شاشەکە» داوا کراوە
    Navigator.of(context, rootNavigator: true).push(MaterialPageRoute(
      builder: (_) => ValueListenableBuilder<int>(
        valueListenable: _rev,
        builder: (ctx, _, _) => _fullMap(ctx, ctrl),
      ),
    ));
  }

  Widget _pillBtn(IconData icon, String tip, VoidCallback? onTap, {Key? key, bool last = false}) => Container(
        key: key,
        decoration: BoxDecoration(border: last ? null : Border(bottom: BorderSide(color: AppColors.line))),
        child: InkWell(
          onTap: onTap,
          child: Tooltip(message: tip, child: SizedBox(width: 44, height: 44, child: Icon(icon, color: attGreen, size: 22))),
        ),
      );

  Widget _mapChip(String label, bool sel, Color c, VoidCallback onTap, {Color? dot, Key? key}) => Padding(
        key: key,
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: Material(
          color: sel ? c : AppColors.surface,
          elevation: sel ? 0 : 2,
          shadowColor: const Color(0x33000000),
          borderRadius: BorderRadius.circular(AppRadius.xl),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (dot != null && !sel) ...[
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: TextStyle(
                        fontWeight: FontWeight.w800, fontSize: AppText.sm, color: sel ? Colors.white : AppColors.fg(Color(0xFF1C2B23)))),
              ]),
            ),
          ),
        ),
      );

  void _fitAll(MapController ctrl, List<DutyOverview> pos, EdgeInsets pad) {
    if (pos.isEmpty) return;
    try {
      if (pos.length == 1) {
        ctrl.move(LatLng(pos.first.lastLat!, pos.first.lastLng!), 16);
      } else {
        ctrl.fitCamera(CameraFit.coordinates(
          coordinates: [for (final i in pos) LatLng(i.lastLat!, i.lastLng!)],
          padding: pad,
          maxZoom: 17,
        ));
      }
    } catch (_) {}
  }

  void _personSheet(BuildContext ctx, DutyOverview i) => showAppPage<void>(
        ctx,
        // پەڕەکانی ناو کارتەکە لەسەر هەمان نەخشە دەکرێنەوە
        (context) => AppWindow(
          title: i.name,
          subtitle: 'زانیاری ئەمڕۆ لەسەر نەخشە',
          icon: Icons.person_pin_circle_rounded,
          accent: attGreen,
          children: [_personCard(context, i)],
        ),
      );

  static const double _sideW = 380;

  /// کرتە لە ناوێک: نەخشەکە دەچێتە سەر شوێنەکەی؛ ئەگەر شوێنی نەبوو زانیارییەکەی دەکرێتەوە
  void _focusOn(BuildContext ctx, MapController ctrl, DutyOverview i) {
    if (i.lastLat == null) {
      _personSheet(ctx, i);
      return;
    }
    setState(() => _focus = i.workerId);
    try {
      ctrl.move(LatLng(i.lastLat!, i.lastLng!), math.max(ctrl.camera.zoom, 17));
    } catch (_) {}
  }

  Widget _sidePanel(BuildContext ctx, MapController ctrl, List<DutyOverview> shown, List<DutyOverview> pos, String q) =>
      Material(
        key: const ValueKey('full-map-side'),
        color: AppColors.surface,
        elevation: 4,
        shadowColor: const Color(0x44000000),
        borderRadius: BorderRadius.circular(AppRadius.xl),
        clipBehavior: Clip.antiAlias,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Row(children: [
              Text('${shown.length} کەس',
                  style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.fg(Color(0xFF1C2B23)))),
              const SizedBox(width: 8),
              Expanded(
                child: Text(_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
              ),
              Icon(Icons.place_rounded, size: 15, color: attGreen),
              const SizedBox(width: 3),
              Text('${pos.length} لەسەر نەخشە',
                  style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: attGreen)),
            ]),
          ),
          Divider(height: 1, color: AppColors.line),
          Expanded(
            child: _items == null
                ? const Center(child: CircularProgressIndicator())
                : shown.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(q.isEmpty ? 'هیچ کەسێک لەم بەشەدا نییە' : 'کەس بە ناوی «$q» نەدۆزرایەوە',
                              textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        itemCount: shown.length,
                        separatorBuilder: (_, _) => Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.line),
                        itemBuilder: (_, k) => _sideRow(ctx, ctrl, shown[k]),
                      ),
          ),
        ]),
      );

  Widget _sideRow(BuildContext ctx, MapController ctrl, DutyOverview i) {
    final st = _statusOf(i);
    final (String text, Color c) = switch (st) {
      'working' => ('لە کاردایە • ${attTime(i.startedAt!)}', attGreen),
      'done' => ('تەواوی کرد', Colors.blueGrey),
      'not' => ('دەستی بە کار نەکردووە', attRed),
      _ => (i.onLeave ? 'مۆڵەتی هەیە' : noAppLabel(i.phoneState).$1, attBlue),
    };
    final sel = _focus == i.workerId;
    final hasPos = i.lastLat != null;
    return Material(
      color: sel ? attGreen.withValues(alpha: .10) : Colors.transparent,
      child: InkWell(
        key: ValueKey('side-${i.workerId}'),
        onTap: () => _focusOn(ctx, ctrl, i),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 9),
          child: Row(children: [
            Container(
              width: 10,
              height: 10,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  if (i.isSupervisor) ...[
                    Icon(Icons.shield_rounded, size: 15, color: attBlue, semanticLabel: 'چاودێر'),
                    const SizedBox(width: 4),
                  ],
                  Flexible(
                    child: Text(i.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontWeight: FontWeight.w800, color: sel ? attGreen : null)),
                  ),
                ]),
                Text('${_teamName(i.team)} • $text',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.xs, color: AppColors.muted)),
              ]),
            ),
            Tooltip(
              message: hasPos ? 'لەسەر نەخشەیە' : 'شوێنی نییە',
              child: Icon(hasPos ? Icons.place_rounded : Icons.location_off_rounded,
                  size: 18, color: hasPos ? _pinColor(i) : AppColors.line),
            ),
            IconButton(
              tooltip: 'زانیاری',
              visualDensity: VisualDensity.compact,
              icon: Icon(Icons.info_outline_rounded, size: 20, color: AppColors.muted),
              onPressed: () => _personSheet(ctx, i),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _fullMap(BuildContext ctx, MapController ctrl) {
    final items = _items ?? const <DutyOverview>[];
    final q = _query.trim();
    bool match(DutyOverview i) => q.isEmpty || i.name.contains(q);
    final started = items.where((i) => i.startedAt != null);
    final notStarted = items.where((i) => i.startedAt == null && !i.onLeave && i.hasPhone);
    final others = items.where((i) => i.startedAt == null && (i.onLeave || !i.hasPhone));
    final ordered = [...started, ...notStarted, ...others].where(match).toList();
    final shown = _status == 'all' ? ordered : ordered.where((i) => _statusOf(i) == _status).toList();
    final pos = shown.where((i) => i.lastLat != null).toList();
    final h = MediaQuery.of(ctx).size.height;
    // 🖥️ شاشەی پان: لیست لە لای ڕاست، لە جیاتی لیستی خوارەوە؛ دوگمەکان دەچنە لای چەپ
    final wide = MediaQuery.of(ctx).size.width >= 1000;
    final bottomGap = wide ? 0.0 : h * .2;
    final pad = wide
        ? const EdgeInsets.fromLTRB(80, 184, _sideW + 60, 40)
        : EdgeInsets.fromLTRB(66, 184, 122, h * .2 + 20); // ڕاست: ستوونی دوگمەکان + نیوەی ناوێک
    int n(String k) => k == 'all' ? ordered.length : ordered.where((i) => _statusOf(i) == k).length;
    final opts = [
      ('all', 'هەموو', const Color(0xFF1C2B23)),
      ('working', 'لە کاردا', attGreen),
      ('not', 'نەهاتوو', attRed),
      ('done', 'تەواوی کرد', Colors.blueGrey),
      ('other', 'مۆڵەت / بێ ئەپ', attBlue),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        body: Stack(children: [
          Positioned.fill(child: mapWithNotice(controls: false, _map(pos, ctrl: ctrl, onTap: (i) => _personSheet(ctx, i), fitPadding: pad))),

          // ── سەرەوە: گەڕانەوە، گەڕان، تیم و دۆخ ──
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              bottom: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
                child: Column(children: [
                  Row(children: [
                    Material(
                      color: AppColors.surface,
                      elevation: 3,
                      shadowColor: const Color(0x33000000),
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        onTap: () => Navigator.of(ctx).pop(),
                        child: SizedBox(
                            width: 46, height: 46, child: Icon(Icons.arrow_back_rounded, color: AppColors.fg(Color(0xFF1C2B23)))),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Material(
                        color: AppColors.surface,
                        elevation: 3,
                        shadowColor: const Color(0x33000000),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        child: SizedBox(
                          height: 46,
                          child: TextField(
                            key: const ValueKey('full-map-search'),
                            controller: _search,
                            onChanged: (v) => setState(() => _query = v),
                            textInputAction: TextInputAction.search,
                            decoration: InputDecoration(
                              hintText: 'گەڕان بەدوای کرێکار…',
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 12),
                              prefixIcon: Icon(Icons.search_rounded, color: attGreen),
                              suffixIcon: _query.isEmpty
                                  ? null
                                  : IconButton(tooltip: 'داخستن', 
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () {
                                        _search.clear();
                                        setState(() => _query = '');
                                      },
                                    ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ]),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 34,
                    child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                      if (widget.teams.length > 1)
                        _mapChip('${_team?.name ?? 'هەموو تیمەکان'} ▾', _team != null, _team == null ? attGreen : _teamColor(_team!.key),
                            () async {
                          final k = await attPickSheet<String>(ctx,
                              title: 'کام تیم؟',
                              icon: Icons.groups_rounded,
                              options: [('', 'هەموو تیمەکان', null), for (final t in widget.teams) (t.key, t.name, null)]);
                          if (k == null) return;
                          _pickTeam(k.isEmpty ? null : widget.teams.firstWhere((t) => t.key == k));
                        }, dot: _team == null ? null : _teamColor(_team!.key), key: const ValueKey('full-team-pick')),
                      for (final (k, label, c) in opts)
                        if (k == 'all' || n(k) > 0)
                          _mapChip('$label ${n(k)}', _status == k, c, () => setState(() => _status = k),
                              key: ValueKey('full-status-$k')),
                    ]),
                  ),
                  const MapTilesNotice(),
                ]),
              ),
            ),
          ),

          // ── دوگمەکانی لای نەخشە ──
          PositionedDirectional(
            start: wide ? null : 12,
            end: wide ? 12 : null,
            bottom: bottomGap + 14,
            child: Material(
              color: AppColors.surface,
              elevation: 3,
              shadowColor: const Color(0x33000000),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              clipBehavior: Clip.antiAlias,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                _pillBtn(Icons.calendar_month_rounded, 'ڕۆژ', () async {
                  final d = await showDatePicker(
                      context: ctx, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
                  if (d != null) {
                    setState(() => _date = d);
                    _load();
                  }
                }),
                if (widget.isAdmin)
                  _pillBtn(Icons.pentagon_outlined, 'ناوچەی کاری تیمەکان', () async {
                    await Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => TeamAreaScreen(teams: widget.teams)));
                    _load();
                  }),
                _pillBtn(_showHoods ? Icons.layers_rounded : Icons.layers_clear_rounded,
                    _showHoods ? 'شاردنەوەی گەڕەکەکان' : 'پیشاندانی گەڕەکەکان', () => setState(() => _showHoods = !_showHoods),
                    key: const ValueKey('full-map-hoods')),
                ValueListenableBuilder<MapStyle>(
                  valueListenable: mapStyle,
                  builder: (_, st, _) => _pillBtn(mapStyleIcon(st), 'جۆری نەخشە', () => pickMapStyle(ctx),
                      key: const ValueKey('full-map-style')),
                ),
                _pillBtn(Icons.refresh_rounded, 'نوێکردنەوە', _load),
                _pillBtn(Icons.center_focus_strong_rounded, 'هەمووی پیشان بدە', () => _fitAll(ctrl, pos, pad),
                    key: const ValueKey('full-map-fit'), last: true),
              ]),
            ),
          ),

          // ── 🖥️ لیست لە لای ڕاست (شاشەی پان) ──
          if (wide)
            PositionedDirectional(
              start: 12,
              top: 110,
              bottom: 12,
              width: _sideW,
              child: _sidePanel(ctx, ctrl, shown, pos, q),
            ),

          // ── لیست لە خوارەوە ──
          if (!wide)
          DraggableScrollableSheet(
            initialChildSize: .2,
            minChildSize: .1,
            maxChildSize: .92,
            snap: true,
            snapSizes: const [.2, .55],
            builder: (c, sc) => Container(
              decoration: BoxDecoration(
                color: AppColors.wash,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
                boxShadow: [BoxShadow(color: Color(0x33000000), blurRadius: 18, offset: Offset(0, -2))],
              ),
              child: ListView(
                controller: sc,
                padding: const EdgeInsets.fromLTRB(14, 8, 14, 24),
                children: [
                  Center(
                    child: Container(
                      width: 42,
                      height: 5,
                      decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(3)),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(children: [
                    Text('${shown.length} کەس',
                        style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900, color: AppColors.fg(Color(0xFF1C2B23)))),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text('${_team?.name ?? 'هەموو تیمەکان'} • ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700)),
                    ),
                    Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.place_rounded, size: 15, color: attGreen),
                      const SizedBox(width: 3),
                      Text('${pos.length} لەسەر نەخشە',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.sm, color: attGreen)),
                    ]),
                  ]),
                  const SizedBox(height: 12),
                  if (_items == null)
                    const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                  else if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Text(q.isEmpty ? 'هیچ کەسێک لەم بەشەدا نییە' : 'کەس بە ناوی «$q» نەدۆزرایەوە',
                            style: TextStyle(color: AppColors.muted)),
                      ),
                    )
                  else
                    for (final i in shown) _personCard(context, i),
                ],
              ),
            ),
          ),
        ]),
      ),
    );
  }

  // ── کارتی هەر کەسێک ──
  /// دەستی پێ نەکردووە (زۆرینە لە بەیانیدا): یەک ڕیزی کورت، نەک کارتێکی گەورەی بەتاڵ
  Widget _idlePerson(BuildContext context, DutyOverview i) {
    final (noApp, noAppIcon) = noAppLabel(i.phoneState);
    final (IconData icon, String text, Color c) = i.onLeave
        ? (Icons.beach_access_rounded, 'مۆڵەتی هەیە', attBlue)
        : !i.hasPhone
            ? (noAppIcon, noApp, AppColors.muted)
            : (Icons.schedule_rounded, 'دەستی بە کار نەکردووە', attRed);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: ProCard(
        radius: AppRadius.lg,
        padding: const EdgeInsetsDirectional.fromSTEB(12, 8, 4, 8),
        child: Row(children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(color: c.withValues(alpha: .1), shape: BoxShape.circle),
            child: Icon(icon, size: 19, color: AppColors.fg(c)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(i.name, style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
              const SizedBox(height: 2),
              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (i.isSupervisor) _personChip('چاودێر', attBlue),
                if (i.isSubstitute) _personChip('جێگرەوە — لە ${_teamName(i.homeTeam)}', attBlue, solid: true),
                if (_team == null) _personChip(_teamName(i.team), _teamColor(i.team)),
                Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: AppColors.fg(c))),
              ]),
            ]),
          ),
          if (widget.isAdmin) _placeButton(context, i),
        ]),
      ),
    );
  }

  Widget _personChip(String t, Color c, {bool solid = false}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: solid ? AppColors.fill(c) : c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.sm)),
        child: Text(t, style: TextStyle(fontSize: AppText.xs, color: solid ? Colors.white : AppColors.onTint(c), fontWeight: FontWeight.w800)),
      );

  /// شوێنی ناردنی ئەم کەسە: هی خۆی، ئەگەرنا هی تیمەکەی (شەفتەکە لێرە نازانرێت، بۆیە هی هەموو شەفتەکانی)
  Iterable<AttendancePoint> _sendPlacesOf(DutyOverview i) {
    final own = _sends.where((p) => p.workerId == i.workerId);
    return own.isNotEmpty ? own : _sends.where((p) => p.isGroup && (p.team == i.team || p.team == i.homeTeam));
  }

  /// دوایین شوێنی: لە شوێنی کارە، هێشتا لە شوێنی ناردنە، یان لە دەرەوەیە؟ (null = نازانرێت)
  (IconData, String, Color)? _whereNow(DutyOverview i) {
    final lat = i.lastLat, lng = i.lastLng;
    if (lat == null || lng == null) return null;
    // وردی GPS لێخۆشبوونی هەیە، وەک سێرڤەر (نەزانراو: ٣٠ مەتر)
    bool inside(AttendancePoint p) => p.contains(lat, lng, accuracy: i.lastAcc ?? 30);
    final work = _places[i.workerId];
    if (work != null && inside(work)) return (Icons.where_to_vote_rounded, 'لە شوێنی کارە', attGreen);
    if (_sendPlacesOf(i).any(inside)) return (Icons.share_location_rounded, 'لە شوێنی ناردنی ئامادەبوونە', attBlue);
    if (work == null) return null;
    return (
      Icons.wrong_location_rounded,
      'دەرەوەی شوێنی کار • ${AttendancePointService.formatMeters(work.outsideBy(lat, lng))}',
      attRed
    );
  }

  Widget _placeButton(BuildContext context, DutyOverview i) => IconButton(
        key: ValueKey('set-place-${i.workerId}'),
        tooltip: 'شوێنی کارکردن',
        icon: Icon(_places.containsKey(i.workerId) ? Icons.share_location_rounded : Icons.add_location_alt_outlined,
            color: AppColors.fg(placeBlue), size: 21),
        onPressed: () async {
          final changed = await PlaceEditorScreen.open(
              context, PlaceKind.work, [PlaceTarget(id: i.workerId, name: i.name, job: i.job, team: i.team)],
              places: widget.placeLoader != null || widget.overviewLoader != null ? _places.values.toList() : null);
          if (changed && mounted) _load();
        },
      );

  Widget _personCard(BuildContext context, DutyOverview i) {
    if (i.startedAt == null) return _idlePerson(context, i);
    final p = appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null);
    final pc = presenceColor(p);
    final working = i.startedAt != null && i.endedAt == null;
    final idle = _idle[i.workerId];
    final (IconData stIcon, String stText, Color stColor) = i.onLeave
        ? (Icons.beach_access_rounded, 'مۆڵەتی هەیە', attBlue)
        : working
            ? (Icons.play_circle_fill_rounded, 'لە کاردایە • دەستپێک ${attTime(i.startedAt!)}', attGreen)
            : (Icons.check_circle_rounded, 'تەواوی کرد • ${attTime(i.startedAt!)} – ${attTime(i.endedAt!)}', AppColors.muted);
    final chip = _personChip;
    Widget info(IconData ic, String t, {Color? c}) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic, size: 14, color: c ?? AppColors.muted),
          const SizedBox(width: 3),
          Flexible(child: Text(t, style: TextStyle(fontSize: AppText.sm, color: c ?? AppColors.muted, fontWeight: FontWeight.w600))),
        ]);
    final battery = i.lastBattery ?? i.startBattery;
    // کۆمپیوتەر: دوگمەکان لە تەنیشت ناوەکەن، تا کارتەکە نزم بێت و زانیارییەکان هەموو پانییەکە بگرن
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final actions = [
      // 📍 لە کاردایە ← «ئێستا لە کوێیە؟»
      if (working && _isToday)
        IconButton(
          tooltip: 'ئێستا لە کوێیە؟',
          style: IconButton.styleFrom(backgroundColor: attOrange.withValues(alpha: .12)),
          icon: Icon(Icons.my_location_rounded, color: attOrange, size: 21),
          onPressed: () => showLocateDialog(context, i.workerId, i.name),
        ),
      if (widget.isAdmin) _placeButton(context, i),
      if (i.points > 0)
        Padding(
          padding: wide ? const EdgeInsets.symmetric(horizontal: 9) : const EdgeInsets.only(top: 4),
          child: Icon(Icons.route_rounded, color: AppColors.muted, size: 21),
        ),
    ];
    final name = Text(i.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg));
    final tags = [
      if (i.isSupervisor) chip('چاودێر', attBlue),
      if (i.isSubstitute) chip('جێگرەوە — لە ${_teamName(i.homeTeam)}', attBlue, solid: true),
      if (_team == null) chip(_teamName(i.team), _teamColor(i.team)),
      if (_team == null)
        for (final t in _extraTeams[i.workerId] ?? const <String>[]) chip(_teamName(t), _teamColor(t)),
      if (_lowFace(i.faceScore)) FaceScoreBadge(score: i.faceScore!),
    ];
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: ProCard(
        padding: EdgeInsets.zero,
        onTap: i.points == 0
            ? null
            : () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => WorkerTrackScreen(workerId: i.workerId, name: i.name, date: _date, photo: i.photo),
                )),
        child: Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 8, 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: pc, width: 2.5)),
                child: SelfieAvatar(
                  path: i.photo,
                  name: i.name,
                  warn: i.photo != null && (i.liveness == false || _lowFace(i.faceScore)),
                  onTap: () => showFaceCompare(context,
                      workerId: i.workerId,
                      name: i.name,
                      selfie: i.photo,
                      faceRef: i.faceRef,
                      liveness: i.liveness,
                      faceScore: i.faceScore,
                      when: i.startedAt == null ? '' : attClock(i.startedAt!)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (wide)
                    Row(children: [
                      Expanded(
                        child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [name, ...tags]),
                      ),
                      ...actions,
                    ])
                  else ...[
                    name,
                    if (tags.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Wrap(spacing: 4, runSpacing: 4, children: tags),
                    ],
                  ],
                  SizedBox(height: wide ? 2 : 6),
                  Row(children: [
                    Icon(stIcon, size: 15, color: stColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(stText,
                          style: TextStyle(color: stColor, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                  if (i.startedAt != null) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      info(Icons.place_outlined,
                          '${i.points} شوێن${i.lastAt == null ? '' : ' • دوایین ${attTime(i.lastAt!)}'}'),
                      if (i.lastAcc case final acc?)
                        info(acc > vagueMeters ? Icons.gps_not_fixed_rounded : Icons.gps_fixed_rounded,
                            'وردی ${accuracyText(acc)}', c: acc > vagueMeters ? attOrange : null),
                      if (_whereNow(i) case (final icon, final text, final color)) info(icon, text, c: color),
                      if (NeighborhoodService.nameAt(i.lastLat, i.lastLng) case final hood?)
                        info(Icons.holiday_village_outlined, hood, c: attBlue),
                      if (battery != null)
                        info(battery <= 15 ? Icons.battery_alert_rounded : Icons.battery_std_rounded, '$battery%',
                            c: battery <= 15 ? attRed : null),
                      if ((idle?.stoppedMinutes ?? 0) > 0 && (idle?.detailed ?? false))
                        info(Icons.pause_circle_outline_rounded,
                            'وەستان ${attMinutes(idle!.stoppedMinutes)} (${idle.stops} جار)', c: attOrange),
                    ]),
                  ],
                  if (i.endReason != null) ...[
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                          color: attOrange.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.md)),
                      child: Text(
                        '🚪 زوو ڕۆیشت: ${endReasons[i.endReason] ?? ''}${i.endNote.isEmpty ? '' : ' (${i.endNote})'}',
                        style: TextStyle(fontSize: AppText.sm, color: attOrange, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ]),
              ),
              if (!wide) Column(mainAxisSize: MainAxisSize.min, children: actions),
            ]),
          ),
      ),
    );
  }
}

extension on _TrackingScreenState {
  /// ⚠️ هەموو ئاگادارییەکان؛ تەنها ئەوەی تایبەتە بە هەر کەسێک (ڕوونکردنەوەی جۆرەکە لە پەیجەکەدایە)
  List<TrackAlert> _alertList() {
    String shift(String k) => switch (k) { 'morning' => 'بەیانیان', 'evening' => 'ئێواران', _ => '' };
    final items = _items ?? const <DutyOverview>[];
    return [
      for (final i in items)
        if (i.mocked > 0) TrackAlert(TrackAlertKind.mocked, i.name, workerId: i.workerId, team: _teamName(i.team)),
      for (final f in _flags)
        TrackAlert(TrackAlertKind.face, f.name,
            workerId: f.workerId,
            team: _teamName(f.team),
            detail: [if (f.flaggedBy.isNotEmpty) '${f.flaggedBy} نیشانەی کرد', if (f.note.isNotEmpty) f.note].join(' — ')),
      for (final t in _together)
        TrackAlert(TrackAlertKind.together, '${t.nameA} و ${t.nameB}',
            workerId: t.workerA,
            other: (t.workerB, t.nameB),
            team: {_teamName(t.teamA), _teamName(t.teamB)}.join('، '),
            detail: '${t.percent}٪ ی کاتەکە پێکەوە بوون'),
      for (final c in _checks)
        if (c.problem)
          TrackAlert(TrackAlertKind.check, c.name,
              workerId: c.workerId,
              team: _teamName(c.team),
              detail: [
                if (c.stationary) 'مۆبایلەکەی ${c.stillMinutes ?? ''} خولەک وەستابوو',
                c.status == 'missed'
                    ? '${attClock(c.requestedAt)} وەڵامی نەدایەوە'
                    : '${attClock(c.requestedAt)}، درەنگ وەڵامی دایەوە (${attClock(c.answeredAt!)})',
              ].join(' • ')),
      for (final o in _outside)
        TrackAlert(TrackAlertKind.outside, o.name,
            workerId: o.workerId,
            team: _teamName(o.team),
            detail: [
              if (o.nowOutside) 'ئێستا لە دەرەوەیە',
              if (o.firstOut != null)
                '${attClock(o.firstOut!)}${o.lastOut != null && o.lastOut != o.firstOut ? ' – ${attClock(o.lastOut!)}' : ''}',
              '${o.percent}٪ ی شوێنەکانی',
            ].join(' • ')),
      for (final g in _gaps)
        TrackAlert(g.gpsOff ? TrackAlertKind.gpsOff : TrackAlertKind.silent, g.name,
            workerId: g.workerId,
            team: _teamName(g.team),
            detail: gapDetail(g)),
      for (final m in _mismatch)
        TrackAlert(m.absentButCheckedIn ? TrackAlertKind.absentButStarted : TrackAlertKind.presentNoButton, m.name,
            workerId: m.workerId,
            team: _teamName(m.team),
            detail: [
              if (shift(m.shift).isNotEmpty) shift(m.shift),
              if (m.startedAt != null) 'دوگمەی لە ${attClock(m.startedAt!)} داگرت',
            ].join(' • ')),
      for (final i in items)
        if (i.deviceTime) TrackAlert(TrackAlertKind.deviceTime, i.name, workerId: i.workerId, team: _teamName(i.team)),
    ];
  }

  Future<void> _openAlerts() => Navigator.of(context).push(MaterialPageRoute<void>(
        builder: (_) => TrackAlertsScreen(
          alerts: _alertList,
          subtitle: '${_team?.name ?? 'هەموو تیمەکان'} • ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}',
          changes: _rev,
          onRefresh: _load,
          onOpen: (ctx, id) {
            final i = _items?.where((x) => x.workerId == id).firstOrNull;
            if (i == null) {
              attSnack(ctx, 'زانیاری ئەم کەسە لەم لیستەدا نییە', ok: false);
            } else {
              _personSheet(ctx, i);
            }
          },
        ),
      ));

  /// 👥 دوو مۆبایل پێکەوە ← پشکنینی هاوکات: هەر جووتێک بە سێلفی و وێنەی سەرەکیی هەردووکیان
  /// کارتێک کە دەکرێتەوە (وەستان، پشکنین، دوو مۆبایل)
  Widget _foldCard({required Widget child, Color? border}) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: ProCard(padding: EdgeInsets.zero, border: border, child: child),
      );

  Widget _pairsCard() {
    final events = <int, List<PairCheck>>{};
    for (final p in _pairs) {
      events.putIfAbsent(p.eventId, () => []).add(p);
    }
    if (events.isEmpty) return const SizedBox.shrink();
    Color c(String s) => switch (s) {
          'answered' => attGreen,
          'late' => attOrange,
          'waiting' => attBlue,
          _ => attRed,
        };
    return _foldCard(
      border: attRed.withValues(alpha: .4),
      child: ExpansionTile(
        shape: const Border(),
        initiallyExpanded: true,
        leading: ProIcon(Icons.people_alt_rounded, color: attRed),
        title: Text('دوو مۆبایل پێکەوە (${events.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text('هەردوو مۆبایل لە هەمان کاتدا سێلفییان داوا کرا — بەراوردیان بکە', style: TextStyle(fontSize: AppText.sm)),
        children: [
          for (final pair in events.values)
            ListTile(
              onTap: () => showPairCompare(context, pair),
              leading: SizedBox(
                width: 64,
                child: Stack(children: [
                  for (final (k, p) in pair.take(2).indexed)
                    PositionedDirectional(
                      start: k * 24.0,
                      child: SelfieAvatar(path: p.photo, name: p.name, radius: 18, warn: p.status != 'answered'),
                    ),
                ]),
              ),
              title: Text(pair.map((p) => p.name).join(' و '), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Wrap(spacing: 8, children: [
                Text('${attClock(pair.first.at)} • ${pair.first.minutes} خولەک پێکەوە'),
                for (final p in pair)
                  Text('● ${p.name.split(' ').first}',
                      style: TextStyle(color: c(p.status), fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ]),
              trailing: const Icon(Icons.compare_rounded),
            ),
        ],
      ),
    );
  }

  /// ⏸ کاتی وەستانی هەر کەسێک لە کاتی کاردا (زۆرترین لە سەرەوە)
  Widget _idleCard() {
    final rows = [
      for (final x in _idle.values)
        if (x.detailed && _inTeam(x.team) && x.workMinutes > 0) x,
    ]..sort((a, b) => b.stoppedMinutes.compareTo(a.stoppedMinutes));
    if (rows.isEmpty) return const SizedBox.shrink();
    return _foldCard(
      child: ExpansionTile(
        shape: const Border(),
        leading: ProIcon(Icons.pause_circle_rounded, color: attOrange),
        title: const Text('کاتی وەستان لە کاتی کاردا', style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('وەستان = 5 خولەک یان زیاتر لە ناو ${FeatureService.current.value.number('stop_radius')} مەتردا',
            style: const TextStyle(fontSize: AppText.sm)),
        children: [
          for (final x in rows)
            ListTile(
              dense: true,
              onTap: () => Navigator.of(context).push(MaterialPageRoute(
                builder: (_) => WorkerTrackScreen(workerId: x.workerId, name: x.name, date: _date),
              )),
              title: Text(x.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('کار ${attMinutes(x.workMinutes)} • ${x.stops} جار وەستا'
                    '${x.longest > 0 ? ' • درێژترین ${attMinutes(x.longest)}' : ''}'),
                const SizedBox(height: 4),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: x.ratio,
                    minHeight: 6,
                    color: x.ratio > 0.4 ? attRed : attOrange,
                    backgroundColor: attGreen.withValues(alpha: 0.15),
                  ),
                ),
              ]),
              trailing: Text(attMinutes(x.stoppedMinutes),
                  style: TextStyle(fontWeight: FontWeight.w900, color: x.ratio > 0.4 ? attRed : null)),
            ),
        ],
      ),
    );
  }

  /// هەموو پشکنینە لەناکاوەکانی ئەمڕۆ لەگەڵ سێلفییەکان
  Widget _checksCard() {
    if (_checks.isEmpty) return const SizedBox.shrink();
    (String, Color) label(String status) => switch (status) {
          'answered' => ('لە کاتی خۆیدا', attGreen),
          'late' => ('درەنگ', attOrange),
          'missed' => ('وەڵامی نەدایەوە', attRed),
          _ => ('چاوەڕوان', attBlue),
        };
    return _foldCard(
      child: ExpansionTile(
        shape: const Border(),
        leading: ProIcon(Icons.camera_front_rounded, color: attBlue),
        title: Text('پشکنینە لەناکاوەکان (${_checks.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
        children: [
          for (final c in _checks)
            ListTile(
              dense: true,
              leading: SelfieAvatar(
                path: c.photo,
                name: c.name,
                radius: 18,
                warn: c.photo != null && (c.liveness == false || _lowFace(c.faceScore)),
                onTap: () => showFaceCompare(context,
                    workerId: c.workerId,
                    name: c.name,
                    selfie: c.photo,
                    faceRef: c.faceRef,
                    liveness: c.liveness,
                    faceScore: c.faceScore,
                    when: c.answeredAt == null ? '' : attClock(c.answeredAt!)),
              ),
              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('داواکرا ${attClock(c.requestedAt)}'
                    '${c.answeredAt == null ? '' : ' • وەڵام ${attClock(c.answeredAt!)}'}'),
                if (_lowFace(c.faceScore))
                  Padding(padding: const EdgeInsets.only(top: 3), child: FaceScoreBadge(score: c.faceScore!)),
              ]),
              trailing: Builder(builder: (_) {
                final (text, color) = label(c.status);
                return Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm));
              }),
            ),
        ],
      ),
    );
  }
}

/// سێلفی دەستپێکردنی کار؛ لەسەری بدە بۆ گەورەکردن
class SelfieAvatar extends StatelessWidget {
  const SelfieAvatar({super.key, required this.path, required this.name, this.radius = 22, this.onTap, this.warn = false});

  final String? path;
  final String name;
  final double radius;

  /// ئەگەر درا: لەبری گەورەکردن (بۆ نموونە بەراورد لەگەڵ وێنەی سەرەکی)
  final VoidCallback? onTap;

  /// ⚠️ بچووک: زیندوویی پشکنرا نەکراوە
  final bool warn;

  @override
  Widget build(BuildContext context) {
    final p = path;
    if (p == null) {
      return CircleAvatar(
        radius: radius,
        backgroundColor: Colors.grey.withValues(alpha: 0.2),
        child: Icon(Icons.no_photography_outlined, size: radius, color: AppColors.muted),
      );
    }
    return FutureBuilder<String?>(
      future: AttendanceService.photoUrl(p),
      builder: (context, snap) {
        final url = snap.data;
        if (url == null) {
          return CircleAvatar(
            radius: radius,
            child: snap.connectionState == ConnectionState.waiting
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(Icons.hourglass_bottom_rounded, size: radius * 0.9), // هێشتا بار نەکراوە
          );
        }
        return GestureDetector(
          onTap: onTap ?? () => showPhotoViewer(context, NetworkImage(url), title: name),
          child: Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(radius: radius, backgroundImage: NetworkImage(url)),
            if (warn)
              Positioned(
                bottom: -4,
                left: -4,
                child: Icon(Icons.warning_rounded, size: 18, color: attOrange),
              ),
          ]),
        );
      },
    );
  }
}

/// 🏘️ چینی گەڕەکەکانی کەلار بۆ هەر نەخشەیەک (خۆی بار دەبێت)
/// چینەکانی گەڕەک: سنووری ڕەنگاوڕەنگ + ناوی وەک دوگمە؛ گەڕەکی هەڵبژێردراو دیارترە
List<Widget> hoodLayers(List<Neighborhood> hoods, {String? selected, void Function(Neighborhood)? onTap}) => [
      PolygonLayer(polygons: [
        for (final h in hoods)
          Polygon(
            points: h.points,
            color: Color(neighborhoodColor(h.name)).withValues(alpha: h.name == selected ? .38 : .10),
            borderColor: Color(neighborhoodColor(h.name)).withValues(alpha: h.name == selected ? 1 : .85),
            borderStrokeWidth: h.name == selected ? 4 : 2,
          ),
      ]),
      MarkerLayer(markers: [
        for (final h in hoods)
          Marker(
            point: h.center,
            width: 140,
            height: 34,
            child: _HoodLabel(h.name, Color(neighborhoodColor(h.name)),
                selected: h.name == selected, onTap: onTap == null ? null : () => onTap(h)),
          ),
      ]),
    ];

/// پەیجی زانیاری گەڕەک: نەخشەی گەڕەکەکە، ژمارەکان و ئەوانەی ئێستا لەوێن
/// [people]: ناو و دوایین شوێنی ئەو کەسانەی ئێستا لە ناو گەڕەکەکەن (null = نازانرێت، بۆ نموونە لە نەخشەی تر)
Future<void> showHoodSheet(BuildContext context, Neighborhood h, {List<(String, LatLng)>? people}) {
  final c = Color(neighborhoodColor(h.name));
  final pts = h.points;
  var perimeter = 0.0;
  const dist = Distance();
  for (var i = 0; i < pts.length; i++) {
    perimeter += dist.as(LengthUnit.Meter, pts[i], pts[(i + 1) % pts.length]);
  }
  final km = perimeter / 1000;
  return showAppPage(
    context,
    (ctx) => AttSheetFrame(
      title: h.name,
      subtitle: 'گەڕەکی کەلار',
      icon: Icons.location_city_rounded,
      accent: c,
      button: attSheetButton(label: 'داخستن', icon: Icons.close_rounded, color: c, onPressed: () => Navigator.pop(ctx)),
      children: [
        // 🗺️ نەخشەی گەڕەکەکە
        // لە کۆمپیوتەر (پەڕەی پان) نەخشەکە گەورەترە
        ClipRRect(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: SizedBox(
            height: MediaQuery.sizeOf(ctx).width >= 900 ? 420 : 260,
            child: pts.length < 3
                ? ColoredBox(color: AppColors.wash)
                : FlutterMap(
                    key: const Key('hood-map'),
                    options: MapOptions(
                      initialCameraFit: CameraFit.coordinates(coordinates: pts, padding: const EdgeInsets.all(28)),
                      interactionOptions: const InteractionOptions(flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag),
                    ),
                    children: [
                      osmTiles(),
                      PolygonLayer(polygons: [
                        Polygon(points: pts, color: c.withValues(alpha: .18), borderColor: c, borderStrokeWidth: 3),
                      ]),
                      if (people != null && people.isNotEmpty)
                        MarkerLayer(markers: [
                          for (final (_, at) in people) pinMarker(at, color: c),
                        ]),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: 12),
        _HoodStats(c, [
          (Icons.square_foot_rounded, '${h.areaKm2.toStringAsFixed(2)} کم²', 'ڕووبەر'),
          (Icons.straighten_rounded, '${km.toStringAsFixed(1)} کم', 'دەوری سنوور'),
          if (people != null) (Icons.groups_rounded, '${people.length}', 'ئێستا لێرەن'),
        ]),
        if (people != null) ...[
          AttSheetFrame.label('ئەوانەی ئێستا لەم گەڕەکەدان'),
          if (people.isEmpty)
            Container(
              key: const Key('hood-empty'),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Row(children: [
                Icon(Icons.person_search_rounded, color: AppColors.muted),
                const SizedBox(width: 10),
                Expanded(
                  child: Text('ئێستا هیچ کەسێک کە دەستی بە کار کردبێت لەم گەڕەکەدا نییە',
                      style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
                ),
              ]),
            )
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (n, _) in people)
                Chip(
                  avatar: Icon(Icons.person_rounded, size: 16, color: c),
                  label: Text(n, style: const TextStyle(fontWeight: FontWeight.w700)),
                  side: BorderSide(color: c.withValues(alpha: .4)),
                  backgroundColor: c.withValues(alpha: .08),
                ),
            ]),
        ],
      ],
    ),
  );
}

/// ژمارەکانی گەڕەک: یەک کارت، یەک ڕەنگ (ڕەنگی گەڕەکەکە)، بە هێڵی جیاکەرەوە
class _HoodStats extends StatelessWidget {
  const _HoodStats(this.color, this.items);

  final Color color;
  final List<(IconData, String, String)> items;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        // مۆبایل: ئایکۆن لە سەرەوە؛ کۆمپیوتەر: لە تەنیشت
        child: LayoutBuilder(builder: (context, box) {
          final narrow = box.maxWidth / items.length < 170;
          return IntrinsicHeight(
            child: Row(children: [
              for (var i = 0; i < items.length; i++) ...[
                if (i > 0) VerticalDivider(width: 1, thickness: 1, color: AppColors.line),
                Expanded(child: _stat(items[i], narrow)),
              ],
            ]),
          );
        }),
      );

  Widget _stat((IconData, String, String) it, bool narrow) {
    final (icon, value, label) = it;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Flex(
        direction: narrow ? Axis.vertical : Axis.horizontal,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 10, height: 6),
          Flexible(
            child: Column(
              crossAxisAlignment: narrow ? CrossAxisAlignment.center : CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900, color: AppColors.ink)),
                Text(label,
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class NeighborhoodLayer extends StatefulWidget {
  const NeighborhoodLayer({super.key, this.tappable = true});

  /// دەستلێدان لە ناوی گەڕەک ← پەنجەرەی زانیاری
  final bool tappable;

  @override
  State<NeighborhoodLayer> createState() => _NeighborhoodLayerState();
}

class _NeighborhoodLayerState extends State<NeighborhoodLayer> {
  List<Neighborhood> _h = NeighborhoodService.loaded;
  String? _sel;

  @override
  void initState() {
    super.initState();
    if (_h.isEmpty) {
      NeighborhoodService.load().then((h) {
        if (mounted) setState(() => _h = h);
      });
    }
  }

  @override
  Widget build(BuildContext context) => _h.isEmpty
      ? const SizedBox.shrink()
      : Stack(
          children: hoodLayers(_h,
              selected: _sel,
              onTap: !widget.tappable
                  ? null
                  : (h) async {
                      setState(() => _sel = h.name);
                      await showHoodSheet(context, h);
                      if (mounted) setState(() => _sel = null);
                    }));
}

/// ناوی گەڕەک لەسەر نەخشە: دوگمەیەکی ڕەنگاوڕەنگ بە چوارچێوەی سپی (وەک ڕێبەری کەلار)
class _HoodLabel extends StatelessWidget {
  const _HoodLabel(this.text, this.color, {this.selected = false, this.onTap});

  final String text;
  final Color color;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => IgnorePointer(
        ignoring: onTap == null,
        child: Center(
        child: GestureDetector(
          onTap: onTap,
          child: Container(
            padding: EdgeInsets.symmetric(horizontal: selected ? 14 : 11, vertical: selected ? 5 : 3),
            decoration: BoxDecoration(
              color: AppColors.fill(color),
              borderRadius: BorderRadius.circular(AppRadius.xl),
              border: Border.all(color: Colors.white, width: selected ? 2.4 : 1.8),
              boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6, offset: Offset(0, 2))],
            ),
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                style: TextStyle(fontSize: selected ? 13 : 11.5, fontWeight: FontWeight.w800, color: Colors.white)),
          ),
        ),
      ),
      );
}

class _PinLabel extends StatelessWidget {
  const _PinLabel(this.text, this.color, {this.accuracy, this.supervisor = false});

  final String text;
  final Color color;
  final bool supervisor;

  /// وردی شوێنەکە (مەتر)؛ تەنها کاتێک ناڕوونە لە تەنیشت ناوەکە دەنووسرێت
  final double? accuracy;

  static const _style = TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w800);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
        decoration: BoxDecoration(color: AppColors.fill(color), borderRadius: BorderRadius.circular(AppRadius.sm)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          if (supervisor) const Padding(padding: EdgeInsetsDirectional.only(end: 3), child: Icon(Icons.shield_rounded, size: 13, color: Colors.white)),
          Flexible(child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis, style: _style)),
          if (accuracy case final m? when m > vagueMeters) Text(' ${accuracyText(m)}', style: _style),
        ]),
      );
}

/// ڕێڕەوی کرێکارێک لە ڕۆژێکدا
class WorkerTrackScreen extends StatefulWidget {
  const WorkerTrackScreen({super.key, required this.workerId, required this.name, required this.date, this.photo});

  final int workerId;
  final String name;
  final DateTime date;
  final String? photo;

  /// تەنها بۆ تاقیکردنەوە: خاڵەکان لە جیاتی داتابەیس
  @visibleForTesting
  static Future<List<TrackPoint>> Function(int workerId, DateTime date)? debugLoader;

  @override
  State<WorkerTrackScreen> createState() => _WorkerTrackScreenState();
}

/// 🛣 ڕێڕەوی ڕۆژێک: هێڵ بەسەر کۆڵانەکاندا (ڕێڕەوی ورد) + Playback (▶️، خێرایی، کات)
class _WorkerTrackScreenState extends State<WorkerTrackScreen> {
  List<TrackPoint>? _points;
  bool _error = false;
  final _map = MapController();

  /// Playback: خاڵی ئێستا و خێرایی (خاڵ لە هەر چرکەیەکدا)
  int _at = 0;

  /// نەخشەی گەورە: لیستەکە دەشاردرێتەوە، تەنها نەخشە و دوگمەی لێدان دەمێننەوە
  bool _full = false;
  bool _playing = false;
  int _speed = 4;
  Timer? _timer;

  bool get _today => AttendanceService.ymd(widget.date) == AttendanceService.ymd(DateTime.now());

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final p = await (WorkerTrackScreen.debugLoader ?? AttendanceService.workerTrack)(widget.workerId, widget.date);
      if (mounted) {
        setState(() {
          _points = p;
          _at = p.isEmpty ? 0 : p.length - 1;
        });
      }
    } catch (e) {
      debugPrint('⚠️ track: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  void _togglePlay() {
    final pts = _points;
    if (pts == null || pts.length < 2) return;
    if (_playing) {
      _timer?.cancel();
      setState(() => _playing = false);
      return;
    }
    if (_at >= pts.length - 1) _at = 0;
    setState(() => _playing = true);
    _timer = Timer.periodic(Duration(milliseconds: (1000 / _speed).round()), (_) {
      if (!mounted) return;
      if (_at >= pts.length - 1) {
        _timer?.cancel();
        setState(() => _playing = false);
        return;
      }
      setState(() => _at++);
      _map.move(LatLng(pts[_at].lat, pts[_at].lng), _map.camera.zoom);
    });
  }

  void _setSpeed(int s) {
    setState(() => _speed = s);
    if (_playing) {
      _timer?.cancel();
      _playing = false;
      _togglePlay();
    }
  }

  Widget _sum(IconData icon, String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(AppRadius.md)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: color)),
        ]),
      );

  /// یەک بەشی ڕێڕەو لە لیستەکەدا (وەک Google Timeline)
  Widget _segTile(TrackSegment sg) {
    final (icon, color, title, sub) = switch (sg.kind) {
      SegKind.stay => (Icons.pause_circle_rounded, attOrange, 'وەستا ${attMinutes(sg.minutes)}', null),
      SegKind.move => (
          Icons.directions_walk_rounded,
          attGreen,
          'ڕۆیشت ${(sg.meters / 1000).toStringAsFixed(2)} کم',
          sg.minutes > 0 ? 'لە ماوەی ${attMinutes(sg.minutes)}' : null
        ),
      SegKind.gap => (
          Icons.location_disabled_rounded,
          attRed,
          'بێ شوێن ${attMinutes(sg.minutes)}',
          'هیچ شوێنێک نەگەیشت: ئەپەکە یان مۆبایلەکە کوژاوەتەوە، لۆکەیشن کوژاوە، یان مۆبایل ئەپەکەی ڕاگرتووە'
        ),
    };
    return ListTile(
      dense: true,
      onTap: sg.at != null
          ? () => _map.move(sg.at!, 18)
          : sg.points.isNotEmpty
              ? () => _map.move(LatLng(sg.points.first.lat, sg.points.first.lng), 17)
              : null,
      leading: Icon(icon, color: color),
      title: Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: sg.kind == SegKind.gap ? attRed : null)),
      subtitle: Text('${attTime(sg.from)} تا ${attTime(sg.to)}${sub == null ? '' : '\n$sub'}'),
      isThreeLine: sub != null && sg.kind == SegKind.gap,
    );
  }

  static const _kindNames = {'start': 'دەستپێکردن', 'end': 'کۆتایی', 'check': 'پشکنین', 'track': '', 'trail': ''};

  @override
  Widget build(BuildContext context) {
    final pts = _points;
    final detailed = pts?.any((p) => p.kind == 'trail') ?? false;
    // 🗺 وەک Google Timeline: وەستان / جووڵە / بۆشایی؛ خاڵی نادروست (±50م زیاتر) لە دووری دەرهێنراوە
    final tl = buildTimeline(pts ?? const [],
        gapMinutes: detailed ? 5 : FeatureService.current.value.locationInterval.inMinutes * 2 + 5);
    final total = tl.meters;
    TrackPoint? near(DateTime t) => pts?.firstWhere((p) => p.at == t, orElse: () => pts.first);
    final key = [for (var i = 0; i < (pts?.length ?? 0); i++) if (pts![i].kind != 'trail') i];
    final cur = pts == null || pts.isEmpty ? null : pts[_at.clamp(0, pts.length - 1)];
    // گەڕانەوە لە نەخشەی گەورە: یەکەم جار تەنها بۆ نەخشەی بچووک دەگەڕێتەوە
    return PopScope(
      canPop: !_full,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _full) setState(() => _full = false);
      },
      child: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: ProBar(
          title: ProBarTitle('${widget.name} — ${AttendanceService.dmy(widget.date)}'),
          actions: [
            IconButton(
              key: const Key('route-days'),
              tooltip: 'ڕێڕەوی چەند ڕۆژ پێکەوە',
              icon: const Icon(Icons.date_range_rounded),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => RouteDaysScreen(workerId: widget.workerId, name: widget.name, end: widget.date))),
            ),
            if (_today)
              IconButton(
                tooltip: 'ئێستا لە کوێیە؟',
                icon: const Icon(Icons.my_location_rounded),
                onPressed: () => showLocateDialog(context, widget.workerId, widget.name),
              ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              child: SelfieAvatar(path: widget.photo, name: widget.name, radius: 18),
            ),
          ],
        ),
        body: _error
            ? attErrorView('نەتوانرا بار بکرێت', _load)
            : pts == null
                ? const Center(child: CircularProgressIndicator())
                : pts.isEmpty
                    ? attEmptyView(Icons.location_off_rounded, 'هیچ شوێنێک تۆمار نەکراوە')
                    : LayoutBuilder(builder: (context, cs) {
                        final map = mapWithNotice(FlutterMap(
                            mapController: _map,
                            options: MapOptions(
                              initialCameraFit: pts.length > 1
                                  ? CameraFit.coordinates(
                                      coordinates: [for (final p in pts) LatLng(p.lat, p.lng)],
                                      padding: const EdgeInsets.all(40),
                                      maxZoom: 18,
                                    )
                                  : null,
                              initialCenter: LatLng(pts.first.lat, pts.first.lng),
                              initialZoom: 17,
                            ),
                            children: [
                              osmTiles(),
                              PolylineLayer(polylines: [
                                // ⚠️ هێڵی بێ خاڵ چینەکە دەتەقێنێت (لە Release نەخشەکە خۆڵەمێشی دەبێت)، بۆیە تەنها ≥٢ خاڵ
                                for (final l in <Polyline>[
                                // جووڵەکان (شین)؛ بۆشاییەکان بە خاڵ‌خاڵی خۆڵەمێشی (نازانرێت چی ڕوویداوە)
                                for (final sg in tl.segments)
                                  if (sg.kind == SegKind.move)
                                    Polyline(
                                      points: [for (final p in sg.points) LatLng(p.lat, p.lng)],
                                      strokeWidth: 4,
                                      color: attBlue.withValues(alpha: 0.45),
                                    )
                                  else if (sg.kind == SegKind.gap && near(sg.from) != null)
                                    Polyline(
                                      points: [
                                        LatLng(near(sg.from)!.lat, near(sg.from)!.lng),
                                        LatLng(near(sg.to)!.lat, near(sg.to)!.lng),
                                      ],
                                      strokeWidth: 3,
                                      color: Colors.grey,
                                      pattern: StrokePattern.dashed(segments: const [8, 8]),
                                    ),
                                Polyline(
                                  points: [
                                    for (final p in pts.take(_at + 1))
                                      if (p.accuracy == null || p.accuracy! <= 50) LatLng(p.lat, p.lng),
                                  ],
                                  strokeWidth: 5,
                                  color: attGreen,
                                ),
                                ])
                                  if (l.points.length >= 2) l,
                              ]),
                              MarkerLayer(markers: [
                                for (final i in key)
                                  Marker(
                                    point: LatLng(pts[i].lat, pts[i].lng),
                                    width: 16,
                                    height: 16,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        border: Border.all(color: Colors.white, width: 2),
                                        // خاڵی نادروست: خۆڵەمێشی
                                        color: (pts[i].accuracy ?? 0) > 50
                                            ? AppColors.muted
                                            : pts[i].kind == 'start'
                                                ? attGreen
                                                : pts[i].kind == 'end'
                                                    ? attRed
                                                    : attBlue,
                                      ),
                                    ),
                                  ),
                                // ⏸ وەستانەکان (وەک P لە ئامێری GPS)
                                for (final st in tl.segments.where((x) => x.kind == SegKind.stay))
                                  Marker(
                                    point: st.at!,
                                    width: 58,
                                    height: 30,
                                    child: Tooltip(
                                      message: '${attTime(st.from)} – ${attTime(st.to)}',
                                      child: Container(
                                        alignment: Alignment.center,
                                        decoration: BoxDecoration(
                                          color: attOrange,
                                          borderRadius: BorderRadius.circular(AppRadius.lg),
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                        child: Text('⏸ ${st.minutes}خ',
                                            style: const TextStyle(color: Colors.white, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
                                      ),
                                    ),
                                  ),
                                if (cur != null)
                                  Marker(
                                    point: LatLng(cur.lat, cur.lng),
                                    width: 40,
                                    height: 40,
                                    child: Container(
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: attOrange,
                                        border: Border.all(color: Colors.white, width: 3),
                                        boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 6)],
                                      ),
                                      child: const Icon(Icons.directions_walk_rounded, color: Colors.white, size: 22),
                                    ),
                                  ),
                              ]),
                              ValueListenableBuilder<MapStyle>(
                                valueListenable: mapStyle,
                                builder: (_, st, _) => st == MapStyle.satellite
                                    ? const SizedBox.shrink()
                                    : SimpleAttributionLayer.singleLink(text: 'OpenStreetMap'),
                              ),
                            ],
                          ));
                        final playRow = Row(children: [
                              IconButton.filled(tooltip: 'ڕاگرتن', 
                                onPressed: pts.length < 2 ? null : _togglePlay,
                                icon: Icon(_playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                              ),
                              Expanded(
                                child: Slider(
                                  value: _at.toDouble().clamp(0, (pts.length - 1).toDouble()),
                                  min: 0,
                                  max: (pts.length - 1).toDouble().clamp(1, double.infinity),
                                  onChanged: (v) {
                                    setState(() => _at = v.round().clamp(0, pts.length - 1));
                                    _map.move(LatLng(pts[_at].lat, pts[_at].lng), _map.camera.zoom);
                                  },
                                ),
                              ),
                              Text(cur == null ? '' : attTime(cur.at),
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                            ]);
                        final controls = Container(
                          color: AppColors.surface,
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
                          child: Column(children: [
                            playRow,
                            Row(children: [
                              const Text('خێرایی:', style: TextStyle(fontSize: AppText.sm)),
                              const SizedBox(width: 6),
                              for (final sp in const [1, 4, 16])
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(end: 6),
                                  child: ChoiceChip(
                                    label: Text('$sp×'),
                                    selected: _speed == sp,
                                    visualDensity: VisualDensity.compact,
                                    onSelected: (_) => _setSpeed(sp),
                                  ),
                                ),
                              const Spacer(),
                            ]),
                            // 📊 کورتە: دووری، جووڵە، وەستان، بێ شوێن
                            Padding(
                              padding: const EdgeInsets.only(top: 4, bottom: 2),
                              child: Wrap(spacing: 6, runSpacing: 4, children: [
                                _sum(Icons.straighten_rounded, '${(total / 1000).toStringAsFixed(2)} کم', attBlue),
                                if (tl.moveMinutes > 0) _sum(Icons.directions_walk_rounded, attMinutes(tl.moveMinutes), attGreen),
                                if (tl.stops > 0)
                                  _sum(Icons.pause_circle_rounded, '${attMinutes(tl.stopMinutes)} (${tl.stops} وەستان)', attOrange),
                                if (tl.gapMinutes > 0) _sum(Icons.location_disabled_rounded, 'بێ شوێن ${attMinutes(tl.gapMinutes)}', attRed),
                                if (!detailed) _sum(Icons.info_outline_rounded, 'ڕێڕەوی ورد نییە', AppColors.muted),
                              ]),
                            ),
                          ]),
                        );
                        final list = ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            children: [
                              for (final sg in tl.segments) _segTile(sg),
                              const Divider(),
                              Padding(
                                padding: EdgeInsets.fromLTRB(8, 4, 8, 2),
                                child: Text('خاڵە سەرەکییەکان', style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted)),
                              ),
                              for (final i in key)
                                ListTile(
                                  dense: true,
                                  onTap: () {
                                    setState(() => _at = i);
                                    _map.move(LatLng(pts[i].lat, pts[i].lng), 18);
                                  },
                                  leading: Icon(
                                    pts[i].kind == 'start'
                                        ? Icons.play_circle_rounded
                                        : pts[i].kind == 'end'
                                            ? Icons.stop_circle_rounded
                                            : Icons.place_rounded,
                                    color: pts[i].kind == 'start'
                                        ? attGreen
                                        : pts[i].kind == 'end'
                                            ? attRed
                                            : attBlue,
                                  ),
                                  title: Text('${attTime(pts[i].at)}  ${_kindNames[pts[i].kind] ?? ''}'),
                                  subtitle: Text([
                                    if (pts[i].accuracy != null)
                                      'وردی ±${pts[i].accuracy!.round()} م${pts[i].accuracy! > 50 ? ' — نادروست، لە دووری هەژمار نەکراوە' : ''}',
                                    if (pts[i].sentLate) 'بێ ئینتەرنێت بوو، ${attTime(pts[i].receivedAt!)} گەیشت',
                                  ].join(' • ')),
                                ),
                            ],
                          );
                        final bigMap = Stack(children: [
                          Positioned.fill(child: map),
                          PositionedDirectional(
                            top: 12,
                            start: 12,
                            child: Material(
                              color: AppColors.surface,
                              shape: const CircleBorder(),
                              elevation: 3,
                              child: IconButton(
                                key: const Key('trail-full'),
                                tooltip: _full ? 'نەخشەی بچووک' : 'نەخشەی گەورە',
                                icon: Icon(_full ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded),
                                onPressed: () => setState(() => _full = !_full),
                              ),
                            ),
                          ),
                        ]);
                        // ⛶ نەخشەی گەورە: لیست و کورتە دەشاردرێنەوە
                        if (_full) {
                          return Column(children: [
                            Expanded(child: bigMap),
                            Material(
                              color: AppColors.surface,
                              elevation: 4,
                              child: SafeArea(
                                top: false,
                                child: Padding(padding: const EdgeInsets.fromLTRB(8, 4, 8, 4), child: playRow),
                              ),
                            ),
                          ]);
                        }
                        // 🖥️ شاشەی پان: کۆنترۆڵ و لیست لە لایەک، نەخشە لە لای تر
                        if (cs.maxWidth >= 1000) {
                          return Row(children: [
                            SizedBox(
                              width: 420,
                              child: Material(
                                color: AppColors.surface,
                                elevation: 2,
                                child: Column(children: [controls, const Divider(height: 1), Expanded(child: list)]),
                              ),
                            ),
                            Expanded(child: bigMap),
                          ]);
                        }
                        // مۆبایل: نەخشە بەشی زۆری شاشەکە دەگرێت
                        return Column(children: [
                          Expanded(flex: 5, child: bigMap),
                          controls,
                          Expanded(flex: 3, child: list),
                        ]);
                      }),
      ),
    ),
    );
  }
}

/// 📍 «ئێستا لە کوێیە؟»: داواکاری بۆ مۆبایلی کرێکار، تا ٢ خولەک چاوەڕێ دەکات و شوێنەکەی پیشان دەدات
Future<void> showLocateDialog(BuildContext context, int workerId, String name) =>
    showDialog<void>(context: context, builder: (_) => _LocateDialog(workerId: workerId, name: name));

class _LocateDialog extends StatefulWidget {
  const _LocateDialog({required this.workerId, required this.name});

  final int workerId;
  final String name;

  @override
  State<_LocateDialog> createState() => _LocateDialogState();
}

class _LocateDialogState extends State<_LocateDialog> {
  String? _error;
  LocateResult? _result;
  Timer? _poll;
  int _waited = 0;

  @override
  void initState() {
    super.initState();
    _start();
  }

  @override
  void dispose() {
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _start() async {
    try {
      final id = await AttendanceService.requestLocate(widget.workerId);
      if (!mounted) return;
      if (id == -2) {
        setState(() => _error = '${widget.name} ئێستا لە کاردا نییە.\nشوێن تەنها لە کاتی کاردا وەردەگیرێت.');
        return;
      }
      if (id < 0) {
        setState(() => _error = 'ڕێگەت پێ نەدراوە');
        return;
      }
      _poll = Timer.periodic(const Duration(seconds: 5), (_) async {
        _waited += 5;
        try {
          final r = await AttendanceService.locateResult(id);
          if (!mounted) return;
          if (r?.answeredAt != null) {
            _poll?.cancel();
            setState(() => _result = r);
          } else if (_waited >= 150) {
            _poll?.cancel();
            setState(() => _error = 'مۆبایلەکەی وەڵامی نەدایەوە.\n'
                'لەوانەیە لۆکەیشن یان ئینتەرنێتی کوژاوە بێت، یان مۆبایلەکەی کوژاوە بێت.');
          } else {
            setState(() {});
          }
        } catch (_) {}
      });
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = _result;
    return AttAlert(
      icon: const Icon(Icons.location_on_rounded),
      title: Text(widget.name),
      content: SizedBox(
        width: 420,
        child: _error != null
            ? Text(_error!)
            : r == null
                ? Column(mainAxisSize: MainAxisSize.min, children: [
                    const SizedBox(height: 8),
                    const CircularProgressIndicator(),
                    const SizedBox(height: 14),
                    Text('داواکاری نێردرا بۆ مۆبایلەکەی… ($_waited چرکە)\nزۆربەی جار لە ماوەی یەک خولەکدا وەڵام دەداتەوە.',
                        textAlign: TextAlign.center),
                  ])
                : Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      height: 260,
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                        child: mapWithNotice(FlutterMap(
                          options: MapOptions(initialCenter: LatLng(r.lat!, r.lng!), initialZoom: 17),
                          children: [
                            osmTiles(),
                            accuracyLayer([(LatLng(r.lat!, r.lng!), r.accuracy, attRed)]),
                            MarkerLayer(markers: [pinMarker(LatLng(r.lat!, r.lng!), color: attRed)]),
                          ],
                        )),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('کاتژمێر ${attTime(r.answeredAt!)}${r.accuracy == null ? '' : ' • وردی ${accuracyText(r.accuracy!)}'}',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                  ]),
      ),
      actions: [
        if (r != null)
          TextButton.icon(
            onPressed: () => launchUrl(Uri.parse('https://www.google.com/maps/search/?api=1&query=${r.lat},${r.lng}'),
                mode: LaunchMode.externalApplication),
            icon: const Icon(Icons.map_rounded),
            label: const Text('Google Maps'),
          ),
        FilledButton(onPressed: () => Navigator.pop(context), child: const Text('داخستن')),
      ],
    );
  }
}

/// 👥 هەر کەسێک تەنها یەک جار: ئەگەر کەسێک (بۆ نموونە چاودێرێک) لە چەند تیمێکدا هەبێت،
/// ئەو ڕیزە دەمێنێتەوە کە تیمی سەرەکی خۆیەتی، و تیمەکانی تر جیا دەگەڕێنرێنەوە.
(List<DutyOverview>, Map<int, List<String>>) dedupeOverview(List<DutyOverview> all) {
  final byId = <int, DutyOverview>{};
  final teams = <int, List<String>>{};
  final order = <int>[];
  for (final x in all) {
    final cur = byId[x.workerId];
    teams.putIfAbsent(x.workerId, () => []);
    if (x.team.isNotEmpty && !teams[x.workerId]!.contains(x.team)) teams[x.workerId]!.add(x.team);
    if (cur == null) {
      byId[x.workerId] = x;
      order.add(x.workerId);
    } else if (cur.team != cur.homeTeam && x.team == x.homeTeam) {
      byId[x.workerId] = x;
    }
  }
  final list = [for (final id in order) byId[id]!];
  final extra = <int, List<String>>{
    for (final x in list)
      if (teams[x.workerId]!.length > 1) x.workerId: [for (final t in teams[x.workerId]!) if (t != x.team) t],
  };
  return (list, extra);
}
