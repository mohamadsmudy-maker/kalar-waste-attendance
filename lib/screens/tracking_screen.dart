// lib/screens/tracking_screen.dart
//
// 🗺️ شوێنی کرێکاران (ئەدمین و چاودێر): کێ کەی دەستی بە کار کرد، سێلفییەکەی،
// دوایین شوێنی، و ڕێڕەوی هەر کرێکارێک لەسەر نەخشە (OpenStreetMap، بێ کلیل).
// ⚠️ ئاگادارییەکان: چاودێر و ئەپ یەک ناڵێن، یان دوو مۆبایل پێکەوە ڕۆیشتوون.
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/attendance_service.dart';
import '../theme.dart';
import '../services/face_match.dart';
import '../services/features.dart';
import '../services/team_areas.dart';
import '../services/track_timeline.dart';
import 'admin/team_area_screen.dart';
import 'attendance_widgets.dart';
import 'face_review_screen.dart';
import '../widgets/pro_map.dart';

/// 🤖 نمرەی ڕووخسار لە خوار سنوورەکەیە؟
bool _lowFace(double? score) => FaceMatch.suspicious(score, FeatureService.current.value.faceMatchMin);

/// 🔋 «— باتری 63%» بۆ ئاگادارییەکانی لۆکەیشن/ئینتەرنێت؛ باتری زۆر ← ڕوونە کە بیانووی «شەحنی نەما» ڕاست نییە
String batteryNote(int? battery, {bool last = false}) {
  if (battery == null) return '';
  final label = last ? 'دوایین باتری' : 'باتری';
  return battery >= 20 ? ' — 🔋 $label $battery% (شەحنی تەواو نەبووبوو)' : ' — 🪫 $label $battery%';
}

/// ناوەندی کەلار
const kalarCenter = LatLng(34.6297, 45.3222);

/// نەخشەی OpenStreetMap؛ ئەگەر سێرڤەرەکەی وێنەیەکی نەدا (ڕاگرتن یان هێڵی خراپ)
/// ئەو پارچەیە لە CARTO وەردەگیرێت تا نەخشەکە بەتاڵ نەمێنێت.
/// تایلەکانی نەخشە: CARTO سەرەکییە (لەسەر ویندۆز و وێب جێگیرترە)، OSM یەدەگە
/// [dark]: هەمان وێنەکان بە فلتەری شینی شەو (وەک نەخشەی گەڕەکەکانی ڕێبەری کەلار)
TileLayer osmTiles({bool dark = false}) => TileLayer(
      // OSM سەرەکییە؛ CARTO کلیلی دەوێت (وێنەی «API KEY REQUIRED» دەدات)، بۆیە بەکارنایەت
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      fallbackUrl: 'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
      userAgentPackageName: 'iq.kalar.waste.kalar_waste_attendance',
      maxNativeZoom: 19,
      tileBuilder: dark ? nightTileBuilder : null,
      errorTileCallback: (tile, error, stack) => mapTilesFailing.value = true,
    );

/// ڕەنگی پاشبنەمای نەخشە تا تایلەکان بار دەبن
Color mapBackground(bool dark) => dark ? const Color(0xFF1D2433) : const Color(0xFFE0E0E0);

/// ئەگەر تایلەکان بار نەبن، ئاگادارییەک لەسەر نەخشەکە دەردەکەوێت
final mapTilesFailing = ValueNotifier<bool>(false);

/// نەخشەکە لەگەڵ ئاگاداری «نەخشە بار نابێت»
/// ⚠️ SizedBox.expand: بەبێ ئەوە لە ناو Column/Expanded پانییەکەی دەبێت 0 و نەخشەکە بەتاڵ دەردەکەوێت
Widget mapWithNotice(Widget map) => SizedBox.expand(child: Stack(children: [
      Positioned.fill(child: map),
      ValueListenableBuilder<bool>(
        valueListenable: mapTilesFailing,
        builder: (_, failing, _) => !failing
            ? const SizedBox.shrink()
            : Positioned(
                top: 8,
                left: 8,
                right: 8,
                child: Material(
                  color: Colors.white.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(10),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    child: Text('وێنەی نەخشەکە بار نابێت — ئینتەرنێت یان فایەروۆڵ بپشکنە',
                        style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.deepOrange)),
                  ),
                ),
              ),
      ),
    ]));

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.teams, this.overviewLoader, this.isAdmin = false, this.areaLoader});

  final List<AttTeam> teams;

  /// ئەدمین: دوگمەی «ناوچەی کار» و پشکنینی دەرچوون لە ناوچە
  final bool isAdmin;

  /// بۆ تاقیکردنەوە: ناوچەکان و ئەوانەی لە دەرەوە بوون
  final Future<(List<TeamArea>, List<OutsideItem>)> Function(DateTime date)? areaLoader;

  /// بۆ تاقیکردنەوە: لەبری Supabase (ئاگادارییەکان بەتاڵ دەبن)
  final Future<List<DutyOverview>> Function(String team, DateTime date)? overviewLoader;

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
  bool _error = false;

  bool get _isToday => AttendanceService.ymd(_date) == AttendanceService.ymd(DateTime.now());

  /// 🗺️ نەخشەی تەواو: هەر گۆڕانێک لێرە نەخشە کراوەکەش نوێ دەکاتەوە
  final _rev = ValueNotifier<int>(0);
  final _search = TextEditingController();
  String _query = '';

  /// 🗺️ نەخشەی تەواو: ناوچەی هەڵبژێردراو (کلیلی تیم) و پیشاندانی ناوی ناوچەکان
  String? _selArea;
  bool _areaLabels = true;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _rev.value++;
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _rev.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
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
      ]);
      if (mounted) {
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
          if (!_areas.any((a) => a.team == _selArea)) _selArea = null;
          _outside = outside.where((o) => _inTeam(o.team)).toList();
        });
      }
    } catch (e) {
      debugPrint('⚠️ duty overview: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// پاڵاوتنی لیست: all | working | not | done | other
  String _status = 'all';

  String _statusOf(DutyOverview i) => i.startedAt != null
      ? (i.endedAt == null ? 'working' : 'done')
      : (i.onLeave || !i.hasPhone ? 'other' : 'not');

  void _pickTeam(AttTeam? t) {
    setState(() {
      _team = t;
      _selArea = null;
    });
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
        backgroundColor: const Color(0xFFF2F5F3),
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('شوێنی کرێکاران', style: TextStyle(fontWeight: FontWeight.w900)),
            Text(
              '${_team?.name ?? 'هەموو تیمەکان'} • ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}',
              style: const TextStyle(fontSize: 12, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w600),
            ),
          ]),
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
            IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 1000;
            final controls = <Widget>[
              if (widget.teams.length > 1) _teamBar(),
              const SizedBox(height: 10),
              _dateBar(),
              const SizedBox(height: 12),
            ];
            if (_error) {
              return ListView(padding: const EdgeInsets.all(14), children: [...controls, attErrorView('نەتوانرا بار بکرێت', _load)]);
            }
            if (items == null) {
              return ListView(padding: const EdgeInsets.all(14), children: [
                ...controls,
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator())),
              ]);
            }
            final summary = <Widget>[
              _hero(items, started, notStarted),
              const SizedBox(height: 12),
              _alertsBox(),
              _checksCard(),
              _pairsCard(),
              _idleCard(),
            ];
            final list = <Widget>[
              _statusBar(ordered),
              const SizedBox(height: 10),
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 30),
                  child: Center(child: Text('هیچ کەسێک لەم بەشەدا نییە', style: TextStyle(color: Colors.grey.shade600))),
                )
              else
                for (final i in shown) _personCard(i),
            ];
            if (wide) {
              return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(
                  flex: 5,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(8, 14, 16, 24),
                    children: [...controls, ...summary, const SizedBox(height: 4), ...list],
                  ),
                ),
                Expanded(
                  flex: 6,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 8, 16),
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

  // ── تیمەکان: ڕیزێکی خشۆک ──
  Widget _teamBar() {
    Widget pill(String label, Color? dot, bool sel, VoidCallback onTap, {Key? key}) => Padding(
          key: key,
          padding: const EdgeInsetsDirectional.only(end: 8),
          child: Material(
            color: sel ? attGreen : Colors.white,
            borderRadius: BorderRadius.circular(22),
            child: InkWell(
              borderRadius: BorderRadius.circular(22),
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: sel ? attGreen : const Color(0xFFE1E7E3)),
                ),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  if (sel)
                    const Icon(Icons.check_rounded, size: 17, color: Colors.white)
                  else if (dot != null)
                    Container(width: 10, height: 10, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  if (sel || dot != null) const SizedBox(width: 7),
                  Text(label,
                      style: TextStyle(
                          fontWeight: FontWeight.w800, fontSize: 14, color: sel ? Colors.white : const Color(0xFF1C2B23))),
                ]),
              ),
            ),
          ),
        );
    return SizedBox(
      height: 42,
      child: ListView(key: const ValueKey('team-bar'), scrollDirection: Axis.horizontal, children: [
        pill('هەموو تیمەکان', null, _team == null, () => _pickTeam(null)),
        for (final t in widget.teams)
          pill(t.name, _teamColor(t.key), _team?.key == t.key, () => _pickTeam(t), key: ValueKey('team-${t.key}')),
      ]),
    );
  }

  // ── ڕۆژ ──
  Widget _dateBar() => Container(
        height: 48,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE1E7E3)),
        ),
        child: Row(children: [
          IconButton(
            tooltip: 'ڕۆژی پێشوو',
            onPressed: () => _shiftDay(-1),
            icon: const Icon(Icons.chevron_right_rounded),
          ),
          Expanded(
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () async {
                final d = await showDatePicker(
                    context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
                if (d != null) {
                  setState(() => _date = d);
                  _load();
                }
              },
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                const Icon(Icons.calendar_month_rounded, size: 19, color: attGreen),
                const SizedBox(width: 8),
                Text(_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date),
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15, color: attGreen)),
                if (_isToday) ...[
                  const SizedBox(width: 8),
                  Text(AttendanceService.dmy(_date), style: TextStyle(color: Colors.grey.shade600, fontSize: 12.5)),
                ],
              ]),
            ),
          ),
          IconButton(
            tooltip: 'ڕۆژی دواتر',
            onPressed: _isToday ? null : () => _shiftDay(1),
            icon: const Icon(Icons.chevron_left_rounded),
          ),
        ]),
      );

  // ── کورتەی ڕۆژ ──
  Widget _hero(List<DutyOverview> items, List<DutyOverview> started, List<DutyOverview> notStarted) {
    final counts = {
      for (final p in AppPresence.values)
        p: items.where((i) => appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null) == p).length,
    };
    final working = started.where((i) => i.endedAt == null).length;
    final expected = started.length + notStarted.length;
    final ratio = expected == 0 ? 0.0 : started.length / expected;
    Widget stat(String label, int n, Color c) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(color: const Color(0x1AFFFFFF), borderRadius: BorderRadius.circular(14)),
            child: Column(children: [
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 4),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                    const SizedBox(width: 5),
                    Text(label,
                        style: const TextStyle(color: Color(0xD9FFFFFF), fontSize: 12, fontWeight: FontWeight.w700)),
                  ]),
                ),
              ),
              const SizedBox(height: 2),
              Text('$n',
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900, height: 1.2)),
            ]),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(gradient: AppColors.gradient, borderRadius: BorderRadius.circular(24)),
      child: Column(children: [
        Row(children: [
          SizedBox(
            width: 78,
            height: 78,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                child: CircularProgressIndicator(
                  value: ratio,
                  strokeWidth: 8,
                  strokeCap: StrokeCap.round,
                  backgroundColor: const Color(0x26FFFFFF),
                  color: const Color(0xFF7FE0A8),
                ),
              ),
              Text('${(ratio * 100).round()}٪',
                  style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
            ]),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(TextSpan(children: [
                TextSpan(
                    text: '${started.length}',
                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Colors.white)),
                TextSpan(
                    text: ' لە $expected',
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Color(0xCCFFFFFF))),
              ])),
              const Text('دەستیان بە کار کردووە',
                  style: TextStyle(color: Color(0xD9FFFFFF), fontSize: 13, fontWeight: FontWeight.w700)),
              const SizedBox(height: 6),
              if (_isToday)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                  decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(20)),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    const Icon(Icons.circle, size: 9, color: Color(0xFF7FE0A8)),
                    const SizedBox(width: 5),
                    Text('$working ئێستا لە کاردان',
                        style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.w800)),
                  ]),
                ),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          stat('هاتوون', counts[AppPresence.came]!, const Color(0xFF7FE0A8)),
          const SizedBox(width: 6),
          stat('نەهاتوون', counts[AppPresence.notCame]!, const Color(0xFFFF8A7A)),
          const SizedBox(width: 6),
          stat('مۆڵەت', counts[AppPresence.leave]!, const Color(0xFF8FB8FF)),
          const SizedBox(width: 6),
          stat('بێ مۆبایل', counts[AppPresence.noPhone]!, const Color(0xFFC7D2CC)),
        ]),
        const SizedBox(height: 10),
        Text('${started.length} دەستیان بە کار کردووە • ${notStarted.length} دەستیان پێ نەکردووە',
            style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 11.5)),
      ]),
    );
  }

  Widget _alertsBox() => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE1E7E3)),
        ),
        child: _alerts(),
      );

  // ── نەخشە ──
  /// [full]: نەخشەی تەواو ← کلیک لەسەر ناوچە هەڵیدەبژێرێت
  Widget _map(List<DutyOverview> withPos,
          {MapController? ctrl, void Function(DutyOverview)? onTap, EdgeInsets fitPadding = const EdgeInsets.all(48), bool full = false}) =>
      ValueListenableBuilder<bool>(
        valueListenable: mapDarkMode,
        builder: (context, dark, _) {
          final areas = [for (final a in _areas) if (a.points.length >= 3) a];
          final sel = full ? _selArea : null;
          final fit = [
            for (final i in withPos) LatLng(i.lastLat!, i.lastLng!),
            if (withPos.isEmpty) for (final a in areas) ...a.points,
          ];
          return FlutterMap(
            // کاتێک تیم/ڕۆژ دەگۆڕێت نەخشەکە سەرلەنوێ لەسەر خاڵەکان ڕێکدەخرێتەوە
            key: ctrl != null
                ? const ValueKey('full-map')
                : ValueKey(Object.hashAll([for (final p in fit) '${p.latitude},${p.longitude}'])),
            mapController: ctrl,
            options: MapOptions(
              backgroundColor: mapBackground(dark),
              initialCameraFit: fit.length > 1
                  ? CameraFit.coordinates(coordinates: fit, padding: fitPadding, maxZoom: 17)
                  : null,
              initialCenter: fit.length == 1 ? fit.first : kalarCenter,
              initialZoom: 15,
              onTap: !full
                  ? null
                  : (_, p) {
                      final hit = areas.where((a) => pointInArea(p, a.points)).firstOrNull;
                      setState(() => _selArea = hit?.team == _selArea ? null : hit?.team);
                    },
            ),
            children: [
              osmTiles(dark: dark),
              if (areas.isNotEmpty)
                PolygonLayer(polygons: [
                  // هەڵبژێردراو لە کۆتاییدا تا لە سەرەوە بێت
                  for (final a in [...areas.where((a) => a.team != sel), ...areas.where((a) => a.team == sel)])
                    areaPolygon(a.points, _teamColor(a.team), selected: a.team == sel, dimmed: sel != null && a.team != sel),
                ]),
              if (areas.isNotEmpty && _areaLabels)
                MarkerLayer(markers: [
                  for (final a in areas)
                    Marker(
                      point: areaLabelPoint(a.points),
                      width: 170,
                      height: 44,
                      child: AreaLabel(
                        _teamName(a.team),
                        _teamColor(a.team),
                        key: ValueKey('area-label-${a.team}'),
                        selected: a.team == sel,
                        dimmed: sel != null && a.team != sel,
                        onTap: !full ? null : () => setState(() => _selArea = a.team == _selArea ? null : a.team),
                      ),
                    ),
                ]),
              MarkerLayer(markers: [
                for (final i in withPos)
                  Marker(
                    point: LatLng(i.lastLat!, i.lastLng!),
                    width: 120,
                    height: 44,
                    child: GestureDetector(
                      onTap: onTap == null ? null : () => onTap(i),
                      child: _PinLabel(
                          i.isSupervisor ? '👤 ${i.name}' : i.name, i.endedAt == null ? _teamColor(i.team) : Colors.grey),
                    ),
                  ),
              ]),
            ],
          );
        },
      );

  Widget _mapCard(List<DutyOverview> withPos, {bool expand = false}) {
    final map = ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: Stack(children: [
        Positioned.fill(child: mapWithNotice(_map(withPos))),
        // سەرەوە: ژمارەی سەر نەخشە + گەورەکردن
        PositionedDirectional(
          top: 10,
          start: 10,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 8)],
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.place_rounded, size: 16, color: attGreen),
              const SizedBox(width: 4),
              Text('${withPos.length} لەسەر نەخشە',
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5, color: Color(0xFF1C2B23))),
            ]),
          ),
        ),
        PositionedDirectional(
          top: 8,
          end: 8,
          child: Material(
            color: attGreen,
            borderRadius: BorderRadius.circular(20),
            elevation: 2,
            child: InkWell(
              key: const ValueKey('open-full-map'),
              borderRadius: BorderRadius.circular(20),
              onTap: _openFullMap,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.fullscreen_rounded, color: Colors.white, size: 19),
                  SizedBox(width: 5),
                  Text('نەخشەی تەواو',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12.5)),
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
              decoration: BoxDecoration(color: const Color(0xEB1C2B23), borderRadius: BorderRadius.circular(14)),
              child: const Row(children: [
                Icon(Icons.info_outline_rounded, size: 17, color: Colors.white),
                SizedBox(width: 8),
                Expanded(
                  child: Text('هێشتا هیچ کەسێک شوێنی نەناردووە. کاتێک کرێکار «دەستپێکردنی کار» دادەگرێت لێرە دەردەکەوێت.',
                      style: TextStyle(color: Colors.white, fontSize: 12.5)),
                ),
              ]),
            ),
          ),
      ]),
    );
    return expand ? map : SizedBox(height: 330, child: map);
  }

  // ── پاڵاوتنی دۆخ ──
  Widget _statusBar(List<DutyOverview> all) {
    int n(String s) => s == 'all' ? all.length : all.where((i) => _statusOf(i) == s).length;
    final opts = [
      ('all', 'هەموو', const Color(0xFF1C2B23)),
      ('working', 'لە کاردا', attGreen),
      ('not', 'نەهاتوو', attRed),
      ('done', 'تەواوی کرد', Colors.blueGrey),
      ('other', 'مۆڵەت / بێ مۆبایل', attBlue),
    ];
    return SizedBox(
      height: 38,
      child: ListView(scrollDirection: Axis.horizontal, children: [
        for (final (k, label, c) in opts)
          if (k == 'all' || n(k) > 0)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: ChoiceChip(
                showCheckmark: false,
                selected: _status == k,
                selectedColor: c,
                backgroundColor: Colors.white,
                side: BorderSide(color: _status == k ? c : const Color(0xFFE1E7E3)),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                label: Text('$label ${n(k)}',
                    style: TextStyle(
                        fontWeight: FontWeight.w800, color: _status == k ? Colors.white : const Color(0xFF1C2B23))),
                onSelected: (_) => setState(() => _status = k),
              ),
            ),
      ]),
    );
  }

  // ── 🗺️ نەخشەی تەواو: نەخشە هەموو شاشەکە دەگرێت، گەڕان و پاڵاوتن لەسەرییەتی، لیست لە خوارەوە ──
  void _openFullMap() {
    final ctrl = MapController();
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => ValueListenableBuilder<int>(
        valueListenable: _rev,
        builder: (ctx, _, _) => _fullMap(ctx, ctrl),
      ),
    ));
  }

  Widget _mapChip(String label, bool sel, Color c, VoidCallback onTap, {Color? dot, Key? key, bool dark = false}) => Padding(
        key: key,
        padding: const EdgeInsetsDirectional.only(end: 7),
        child: Material(
          color: sel ? c : MapPalette.chipOf(dark),
          elevation: sel ? 0 : 3,
          shadowColor: const Color(0x55000000),
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: sel ? Colors.white.withValues(alpha: dark ? .5 : 0) : Colors.transparent, width: 1.5),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                if (dot != null && !sel) ...[
                  Container(width: 9, height: 9, decoration: BoxDecoration(color: dot, shape: BoxShape.circle)),
                  const SizedBox(width: 6),
                ],
                Text(label,
                    style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                        color: sel ? Colors.white : MapPalette.textOf(dark))),
              ]),
            ),
          ),
        ),
      );

  void _fitAll(MapController ctrl, List<DutyOverview> pos, EdgeInsets pad) {
    final pts = [
      for (final i in pos) LatLng(i.lastLat!, i.lastLng!),
      for (final a in _areas) ...a.points,
    ];
    _fitPoints(ctrl, pts, pad);
  }

  void _fitPoints(MapController ctrl, List<LatLng> pts, EdgeInsets pad) {
    if (pts.isEmpty) return;
    try {
      if (pts.length == 1) {
        ctrl.move(pts.first, 16);
      } else {
        ctrl.fitCamera(CameraFit.coordinates(coordinates: pts, padding: pad, maxZoom: 17));
      }
    } catch (_) {}
  }

  void _personSheet(BuildContext ctx, DutyOverview i) => showModalBottomSheet<void>(
        context: ctx,
        showDragHandle: true,
        backgroundColor: const Color(0xFFF2F5F3),
        builder: (_) => SafeArea(
          child: Padding(padding: const EdgeInsets.fromLTRB(12, 0, 12, 12), child: _personCard(i)),
        ),
      );

  Widget _fullMap(BuildContext ctx, MapController ctrl) => ValueListenableBuilder<bool>(
        valueListenable: mapDarkMode,
        builder: (ctx, dark, _) => _fullMapBody(ctx, ctrl, dark),
      );

  Widget _fullMapBody(BuildContext ctx, MapController ctrl, bool dark) {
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
    final sel = _areas.where((a) => a.team == _selArea && a.points.length >= 3).firstOrNull;
    // بەرزی بەشی خوارەوە: کارتی ناوچە یان لیستی کەسەکان
    final bottom = sel != null ? 330.0 : h * .3 + 14;
    final pad = EdgeInsets.fromLTRB(60, 190, 80, bottom + 10);
    int n(String k) => k == 'all' ? ordered.length : ordered.where((i) => _statusOf(i) == k).length;
    final opts = [
      ('all', 'هەموو', dark ? MapPalette.blue : const Color(0xFF1C2B23)),
      ('working', 'لە کاردا', dark ? MapPalette.areaColors.first : attGreen),
      ('not', 'نەهاتوو', attRed),
      ('done', 'تەواوی کرد', Colors.blueGrey),
      ('other', 'مۆڵەت / بێ مۆبایل', attBlue),
    ];
    final fg = MapPalette.textOf(dark);
    final surface = MapPalette.surfaceOf(dark);

    Future<void> pickDate() async {
      final d = await showDatePicker(context: ctx, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
      if (d != null) {
        setState(() {
          _date = d;
          _selArea = null;
        });
        _load();
      }
    }

    final actions = <MapMenuAction>[
      MapMenuAction(
        key: const ValueKey('map-act-date'),
        icon: Icons.calendar_month_rounded,
        label: 'ڕۆژ: ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}',
        color: MapPalette.blue,
        onTap: pickDate,
      ),
      if (widget.isAdmin)
        MapMenuAction(
          icon: Icons.pentagon_outlined,
          label: 'ناوچەی کاری تیمەکان',
          color: MapPalette.purple,
          onTap: () async {
            await Navigator.of(ctx).push(MaterialPageRoute(builder: (_) => TeamAreaScreen(teams: widget.teams)));
            _load();
          },
        ),
      MapMenuAction(
        key: const ValueKey('map-act-dark'),
        icon: dark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
        label: dark ? 'نەخشەی ڕووناک' : 'نەخشەی تاریک',
        color: MapPalette.amber,
        active: dark,
        onTap: () => mapDarkMode.value = !dark,
      ),
      if (_areas.isNotEmpty)
        MapMenuAction(
          icon: Icons.label_rounded,
          label: _areaLabels ? 'شاردنەوەی ناوی ناوچەکان' : 'پیشاندانی ناوی ناوچەکان',
          color: MapPalette.blue,
          active: _areaLabels,
          onTap: () => setState(() => _areaLabels = !_areaLabels),
        ),
      MapMenuAction(icon: Icons.refresh_rounded, label: 'نوێکردنەوە', color: MapPalette.areaColors.first, onTap: _load),
      MapMenuAction(
        key: const ValueKey('full-map-fit'),
        icon: Icons.zoom_out_map_rounded,
        label: _areas.isEmpty ? 'هەمووی پیشان بدە' : 'هەموو ناوچەکان',
        color: MapPalette.pink,
        onTap: () {
          setState(() => _selArea = null);
          _fitAll(ctrl, pos, EdgeInsets.fromLTRB(60, 190, 80, h * .3 + 24));
        },
      ),
      if (sel != null)
        MapMenuAction(
          key: const ValueKey('map-act-clear'),
          icon: Icons.close_rounded,
          label: 'لابردنی هەڵبژاردن',
          color: MapPalette.red,
          onTap: () => setState(() => _selArea = null),
        ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: dark ? MapPalette.bg : const Color(0xFFF2F5F3),
        body: Stack(children: [
          Positioned.fill(
              child: mapWithNotice(_map(pos, ctrl: ctrl, onTap: (i) => _personSheet(ctx, i), fitPadding: pad, full: true))),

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
                      color: surface,
                      elevation: 5,
                      shadowColor: const Color(0x66000000),
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => Navigator.of(ctx).pop(),
                        child: SizedBox(width: 56, height: 56, child: Icon(Icons.arrow_back_rounded, color: fg)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Material(
                        color: surface,
                        elevation: 5,
                        shadowColor: const Color(0x66000000),
                        borderRadius: BorderRadius.circular(20),
                        child: SizedBox(
                          height: 56,
                          child: TextField(
                            key: const ValueKey('full-map-search'),
                            controller: _search,
                            onChanged: (v) => setState(() => _query = v),
                            textInputAction: TextInputAction.search,
                            style: TextStyle(color: fg, fontSize: 16, fontWeight: FontWeight.w600),
                            cursorColor: MapPalette.blue,
                            decoration: InputDecoration(
                              hintText: 'گەڕان بەدوای کرێکار…',
                              hintStyle: TextStyle(color: MapPalette.mutedOf(dark), fontSize: 16),
                              filled: false,
                              border: InputBorder.none,
                              enabledBorder: InputBorder.none,
                              focusedBorder: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(vertical: 17),
                              prefixIcon: const Icon(Icons.search_rounded, color: MapPalette.blue, size: 26),
                              suffixIcon: _query.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: Icon(Icons.close_rounded, color: MapPalette.mutedOf(dark)),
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
                  const SizedBox(height: 10),
                  if (widget.teams.length > 1)
                    SizedBox(
                      height: 40,
                      child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                        _mapChip('هەموو تیمەکان', _team == null, dark ? MapPalette.blue : attGreen, () => _pickTeam(null),
                            dark: dark),
                        for (final t in widget.teams)
                          _mapChip(t.name, _team?.key == t.key, _teamColor(t.key), () => _pickTeam(t),
                              dot: _teamColor(t.key), key: ValueKey('full-team-${t.key}'), dark: dark),
                      ]),
                    ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView(scrollDirection: Axis.horizontal, clipBehavior: Clip.none, children: [
                      for (final (k, label, c) in opts)
                        if (k == 'all' || n(k) > 0)
                          _mapChip('$label ${n(k)}', _status == k, c, () => setState(() => _status = k),
                              key: ValueKey('full-status-$k'), dark: dark),
                    ]),
                  ),
                ]),
              ),
            ),
          ),

          // ── چەپ: + و − ──
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            left: 16,
            bottom: bottom + 6,
            child: MapZoomButtons(controller: ctrl, dark: dark),
          ),

          // ── ڕاست: مێنیوی کردارەکان ──
          AnimatedPositioned(
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOutCubic,
            right: 16,
            bottom: bottom + 6,
            child: MapActionMenu(actions: actions, dark: dark, maxHeight: math.max(0, h - bottom - 300)),
          ),

          // ── خوارەوە: کارتی ناوچەی هەڵبژێردراو، یان لیستی کەسەکان ──
          if (sel != null)
            Positioned(left: 0, right: 0, bottom: 0, child: _areaSheet(ctx, ctrl, sel, dark, pad))
          else
            DraggableScrollableSheet(
              initialChildSize: .3,
              minChildSize: .14,
              maxChildSize: .92,
              snap: true,
              snapSizes: const [.3],
              builder: (c, sc) => Container(
                decoration: BoxDecoration(
                  color: dark ? MapPalette.surface : const Color(0xFFF2F5F3),
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
                  boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, -2))],
                ),
                child: ListView(
                  controller: sc,
                  padding: const EdgeInsets.fromLTRB(14, 10, 14, 24),
                  children: [
                    Center(
                      child: Container(
                        width: 46,
                        height: 5,
                        decoration: BoxDecoration(
                            color: dark ? Colors.white24 : const Color(0xFFC9D3CD), borderRadius: BorderRadius.circular(3)),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(children: [
                      Container(
                        width: 50,
                        height: 50,
                        decoration: BoxDecoration(
                          color: dark ? MapPalette.purple.withValues(alpha: .18) : null,
                          gradient: dark ? null : AppColors.gradient,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Icon(Icons.groups_rounded, color: dark ? MapPalette.purple : Colors.white),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('${_team?.name ?? 'هەموو تیمەکان'} • ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12.5, color: MapPalette.mutedOf(dark), fontWeight: FontWeight.w700)),
                          Text('${shown.length} کەس', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900, color: fg)),
                        ]),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          color: (dark ? MapPalette.blue : attGreen).withValues(alpha: .12),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: (dark ? MapPalette.blue : attGreen).withValues(alpha: .3)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(Icons.place_rounded, size: 15, color: dark ? MapPalette.blue : attGreen),
                          const SizedBox(width: 4),
                          Text('${pos.length} لەسەر نەخشە',
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 12, color: dark ? MapPalette.blue : attGreen)),
                        ]),
                      ),
                    ]),
                    const SizedBox(height: 12),
                    if (_items == null)
                      const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator()))
                    else if (shown.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(q.isEmpty ? 'هیچ کەسێک لەم بەشەدا نییە' : 'کەس بە ناوی «$q» نەدۆزرایەوە',
                              style: TextStyle(color: MapPalette.mutedOf(dark))),
                        ),
                      )
                    else
                      for (final i in shown) _personCard(i),
                  ],
                ),
              ),
            ),
        ]),
      ),
    );
  }

  /// 🏘️ کارتی ناوچەی تیمێک (وەک کارتی گەڕەک لە ڕێبەری کەلار): ڕووبەر، کرێکاران، لە کاردا، لە دەرەوە
  Widget _areaSheet(BuildContext ctx, MapController ctrl, TeamArea a, bool dark, EdgeInsets pad) {
    final c = _teamColor(a.team);
    final members = (_items ?? const <DutyOverview>[]).where((i) => i.team == a.team).toList();
    final working = members.where((i) => i.startedAt != null && i.endedAt == null).length;
    final outsideNow = _outside.where((o) => o.team == a.team && o.nowOutside).length;
    final fg = MapPalette.textOf(dark);
    final team = widget.teams.where((t) => t.key == a.team).firstOrNull;
    return TweenAnimationBuilder<double>(
      key: ValueKey('area-sheet-${a.team}'),
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOutCubic,
      builder: (_, v, child) => Transform.translate(offset: Offset(0, 40 * (1 - v)), child: Opacity(opacity: v, child: child)),
      child: GestureDetector(
        onVerticalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) > 300) setState(() => _selArea = null);
        },
        child: Container(
          padding: EdgeInsets.fromLTRB(18, 10, 18, 14 + MediaQuery.paddingOf(ctx).bottom),
          decoration: BoxDecoration(
            color: MapPalette.surfaceOf(dark),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 18, offset: Offset(0, -2))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 46,
              height: 5,
              decoration: BoxDecoration(
                  color: dark ? Colors.white24 : const Color(0xFFC9D3CD), borderRadius: BorderRadius.circular(3)),
            ),
            const SizedBox(height: 14),
            Row(children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(color: c.withValues(alpha: .18), borderRadius: BorderRadius.circular(18)),
                child: Icon(Icons.location_city_rounded, color: c, size: 30),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_teamName(a.team),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 24, fontWeight: FontWeight.w900, color: fg)),
                  Text('ناوچەی کار • ${_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)}',
                      style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: MapPalette.mutedOf(dark))),
                ]),
              ),
              IconButton(
                key: const ValueKey('area-sheet-close'),
                tooltip: 'داخستن',
                onPressed: () => setState(() => _selArea = null),
                icon: const Icon(Icons.close_rounded, color: MapPalette.blue, size: 30),
              ),
            ]),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: MapStatTile(
                    icon: Icons.groups_rounded,
                    value: kuDigits(members.length),
                    label: 'کرێکار',
                    color: MapPalette.purple,
                    dark: dark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MapStatTile(
                    icon: Icons.directions_walk_rounded,
                    value: kuDigits(working),
                    label: 'لە کاردا',
                    color: MapPalette.areaColors.first,
                    dark: dark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MapStatTile(
                    icon: outsideNow > 0 ? Icons.wrong_location_rounded : Icons.where_to_vote_rounded,
                    value: kuDigits(outsideNow),
                    label: 'لە دەرەوە',
                    color: outsideNow > 0 ? MapPalette.red : Colors.blueGrey,
                    dark: dark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: MapStatTile(
                    icon: Icons.square_foot_rounded,
                    value: formatKm2(areaKm2(a.points)),
                    label: 'ڕووبەر',
                    color: MapPalette.amber,
                    dark: dark),
              ),
            ]),
            const SizedBox(height: 14),
            Row(children: [
              Material(
                color: MapPalette.chipOf(dark),
                borderRadius: BorderRadius.circular(18),
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => _fitPoints(ctrl, a.points, pad),
                  child: Tooltip(
                    message: 'نیشاندانی ناوچەکە',
                    child: SizedBox(
                        width: 60, height: 56, child: Icon(Icons.center_focus_strong_rounded, color: fg, size: 26)),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  key: const ValueKey('area-sheet-team'),
                  style: FilledButton.styleFrom(
                    backgroundColor: MapPalette.purple,
                    foregroundColor: Colors.white,
                    minimumSize: const Size.fromHeight(56),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  ),
                  onPressed: team == null
                      ? null
                      : () {
                          setState(() => _selArea = null);
                          _pickTeam(team);
                        },
                  icon: const Icon(Icons.people_alt_rounded),
                  label: const Text('کرێکارانی ئەم تیمە', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
  }

  // ── کارتی هەر کەسێک ──
  Widget _personCard(DutyOverview i) {
    final p = appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null);
    final pc = presenceColor(p);
    final working = i.startedAt != null && i.endedAt == null;
    final idle = _idle[i.workerId];
    final (IconData stIcon, String stText, Color stColor) = i.onLeave
        ? (Icons.beach_access_rounded, 'مۆڵەتی هەیە', attBlue)
        : !i.hasPhone && i.startedAt == null
            ? (Icons.phone_disabled_rounded, 'بێ مۆبایل — چاودێر ئامادەنەبوونی تۆمار دەکات', Colors.blueGrey)
            : i.startedAt == null
                ? (Icons.schedule_rounded, 'دەستی بە کار نەکردووە', attRed)
                : working
                    ? (Icons.play_circle_fill_rounded, 'لە کاردایە • دەستپێک ${attTime(i.startedAt!)}', attGreen)
                    : (Icons.check_circle_rounded,
                        'تەواوی کرد • ${attTime(i.startedAt!)} – ${attTime(i.endedAt!)}', Colors.blueGrey);
    Widget chip(String t, Color c, {bool solid = false}) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          decoration: BoxDecoration(color: solid ? c : c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
          child: Text(t, style: TextStyle(fontSize: 11.5, color: solid ? Colors.white : c, fontWeight: FontWeight.w800)),
        );
    Widget info(IconData ic, String t, {Color? c}) => Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(ic, size: 14, color: c ?? Colors.grey.shade600),
          const SizedBox(width: 3),
          Text(t, style: TextStyle(fontSize: 12, color: c ?? Colors.grey.shade700, fontWeight: FontWeight.w600)),
        ]);
    final battery = i.lastBattery ?? i.startBattery;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: working ? attGreen.withValues(alpha: .35) : const Color(0xFFE6EBE8)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: i.points == 0
              ? null
              : () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => WorkerTrackScreen(workerId: i.workerId, name: i.name, date: _date, photo: i.photo),
                  )),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 6, 12),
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
                  Text(i.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  if (i.isSupervisor || i.isSubstitute || _team == null || _lowFace(i.faceScore)) ...[
                    const SizedBox(height: 4),
                    Wrap(spacing: 4, runSpacing: 4, children: [
                      if (i.isSupervisor) chip('چاودێر', attBlue),
                      if (i.isSubstitute) chip('جێگرەوە — لە ${_teamName(i.homeTeam)}', attBlue, solid: true),
                      if (_team == null) chip(_teamName(i.team), _teamColor(i.team)),
                      if (_team == null)
                        for (final t in _extraTeams[i.workerId] ?? const <String>[]) chip(_teamName(t), _teamColor(t)),
                      if (_lowFace(i.faceScore)) FaceScoreBadge(score: i.faceScore!),
                    ]),
                  ],
                  const SizedBox(height: 6),
                  Row(children: [
                    Icon(stIcon, size: 15, color: stColor),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(stText,
                          style: TextStyle(color: stColor, fontSize: 13, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                  if (i.startedAt != null) ...[
                    const SizedBox(height: 6),
                    Wrap(spacing: 12, runSpacing: 4, children: [
                      info(Icons.place_outlined,
                          '${i.points} شوێن${i.lastAt == null ? '' : ' • دوایین ${attTime(i.lastAt!)}'}'),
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
                          color: attOrange.withValues(alpha: .1), borderRadius: BorderRadius.circular(10)),
                      child: Text(
                        '🚪 زوو ڕۆیشت: ${endReasons[i.endReason] ?? ''}${i.endNote.isEmpty ? '' : ' (${i.endNote})'}',
                        style: const TextStyle(fontSize: 12, color: attOrange, fontWeight: FontWeight.w700),
                      ),
                    ),
                  ],
                ]),
              ),
              Column(mainAxisSize: MainAxisSize.min, children: [
                // 📍 لە کاردایە ← «ئێستا لە کوێیە؟»
                if (working && _isToday)
                  IconButton(
                    tooltip: 'ئێستا لە کوێیە؟',
                    style: IconButton.styleFrom(backgroundColor: attOrange.withValues(alpha: .12)),
                    icon: const Icon(Icons.my_location_rounded, color: attOrange, size: 21),
                    onPressed: () => showLocateDialog(context, i.workerId, i.name),
                  ),
                if (i.points > 0)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Icon(Icons.route_rounded, color: Colors.grey.shade500, size: 21),
                  ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

extension on _TrackingScreenState {
  Widget _alerts() {
    final badChecks = _checks.where((c) => c.problem).toList();
    final deviceTime = (_items ?? const <DutyOverview>[]).where((i) => i.deviceTime).toList();
    final mocked = (_items ?? const <DutyOverview>[]).where((i) => i.mocked > 0).toList();
    if (_mismatch.isEmpty && _together.isEmpty && badChecks.isEmpty && _flags.isEmpty && deviceTime.isEmpty && mocked.isEmpty &&
        _gaps.isEmpty && _outside.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          const Icon(Icons.verified_rounded, color: attGreen, size: 18),
          const SizedBox(width: 6),
          Text('هیچ ئاگادارییەک نییە', style: TextStyle(color: Theme.of(context).hintColor)),
        ]),
      );
    }
    return Card(
      color: attRed.withValues(alpha: 0.07),
      shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12), side: BorderSide(color: attRed.withValues(alpha: 0.4))),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.warning_amber_rounded, color: attRed),
            const SizedBox(width: 8),
            Text('ئاگادارییەکان (${_mismatch.length + _together.length + badChecks.length + _flags.length + deviceTime.length + mocked.length + _gaps.length + _outside.length})',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          ]),
          for (final o in _outside)
            _alertLine(
              Icons.wrong_location_rounded,
              '${o.name}: ${o.nowOutside ? 'ئێستا لە دەرەوەی ناوچەی کاری تیمەکەیەتی' : 'لە دەرەوەی ناوچەی کار بوو'}'
              '${o.firstOut == null ? '' : ' (${attClock(o.firstOut!)}${o.lastOut != null && o.lastOut != o.firstOut ? ' – ${attClock(o.lastOut!)}' : ''})'}'
              ' — ${o.percent}٪ ی شوێنەکانی لە دەرەوە بوون',
            ),
          for (final g in _gaps)
            _alertLine(
              g.gpsOff ? Icons.location_off_rounded : Icons.signal_cellular_connected_no_internet_0_bar_rounded,
              g.gpsOff
                  ? '${g.name}: لۆکەیشنی کوژاندەوە ${attClock(g.from)}'
                      '${g.to == null ? ' — هێشتا کوژاوەیە (${g.minutes} خولەک)' : ' تا ${attClock(g.to!)} (${g.minutes} خولەک)'}'
                      '${batteryNote(g.battery)}'
                  : '${g.name}: ${g.minutes} خولەکە هیچ شوێنێکی نەناردووە (دوایین ${attClock(g.from)}) — '
                      'مۆبایل کوژاوە، ئینتەرنێتی نییە یان ئەپەکەی داخستووە${batteryNote(g.battery, last: true)}',
            ),
          for (final i in mocked)
            _alertLine(Icons.gps_off_rounded,
                '${i.name}: GPSی ساختە (Fake GPS) — شوێنی مۆبایلەکەی بە بەرنامە گۆڕدراوە، شوێنەکانی جێی متمانە نین'),
          for (final i in deviceTime)
            _alertLine(Icons.timer_off_rounded,
                '${i.name}: هەندێک کات بە کاتژمێری مۆبایل تۆمار کراوە نەک سێرڤەر (ئینتەرنێتی نەبووە و ئەپ دووبارە کراوەتەوە) — کاتەکان ڕەنگە ڕاست نەبن'),
          for (final f in _flags)
            _alertLine(Icons.person_off_rounded,
                '${f.name}: ${f.flaggedBy.isEmpty ? 'نیشانە کرا' : '${f.flaggedBy} نیشانەی کرد'} — «ئەمە ئەو نییە»'
                '${f.note.isEmpty ? '' : ' (${f.note})'}'),
          for (final c in badChecks)
            _alertLine(
              c.stationary ? Icons.phone_android_rounded : Icons.no_photography_rounded,
              (c.stationary
                      ? '${c.name}: مۆبایلەکەی ${c.stillMinutes ?? ''} خولەک لە یەک شوێن وەستا (${attClock(c.requestedAt)}) — '
                      : '${c.name}: ') +
                  (c.status == 'missed'
                      ? (c.stationary
                          ? 'وەڵامی پشکنینەکەی نەدایەوە. لەوانەیە مۆبایلەکەی جێهێشتبێت'
                          : 'وەڵامی پشکنینی لەناکاوی ${attClock(c.requestedAt)} ی نەدایەوە')
                      : 'پشکنینی ${attClock(c.requestedAt)} ی درەنگ وەڵام دایەوە (${attClock(c.answeredAt!)})'),
            ),
          for (final t in _together)
            _alertLine(Icons.phonelink_ring_rounded,
                '${t.nameA} و ${t.nameB}: مۆبایلەکانیان ${t.percent}٪ ی کاتەکە پێکەوە بوون — لەوانەیە یەک کەس هەردووکی هەڵگرتبێت'),
          for (final m in _mismatch)
            _alertLine(
              m.absentButCheckedIn ? Icons.person_off_rounded : Icons.touch_app_rounded,
              m.absentButCheckedIn
                  ? '${m.name}: چاودێر نووسیویەتی ئامادەنەبوون، بەڵام مۆبایلەکەی${m.startedAt == null ? '' : ' لە ${attClock(m.startedAt!)}'} دوگمەی داگرتووە'
                  : '${m.name}: چاودێر نووسیویەتی ئامادە، بەڵام دوگمەی کاری دانەگرتووە',
            ),
          const SizedBox(height: 4),
          Text('بۆ دڵنیابوون سێلفی و ڕێڕەوی کرێکارەکە ببینە.',
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
        ]),
      ),
    );
  }

  /// 👥 دوو مۆبایل پێکەوە ← پشکنینی هاوکات: هەر جووتێک بە سێلفی و وێنەی سەرەکیی هەردووکیان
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
    return Card(
      color: attRed.withValues(alpha: 0.05),
      child: ExpansionTile(
        initiallyExpanded: true,
        leading: const Icon(Icons.people_alt_rounded, color: attRed),
        title: Text('دوو مۆبایل پێکەوە (${events.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: const Text('هەردوو مۆبایل لە هەمان کاتدا سێلفییان داوا کرا — بەراوردیان بکە', style: TextStyle(fontSize: 12)),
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
                      style: TextStyle(color: c(p.status), fontWeight: FontWeight.w800, fontSize: 12)),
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
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.pause_circle_rounded, color: attOrange),
        title: const Text('کاتی وەستان لە کاتی کاردا', style: TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text('وەستان = ٥ خولەک یان زیاتر لە ناو ${FeatureService.current.value.number('stop_radius')} مەتردا',
            style: const TextStyle(fontSize: 12)),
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
    return Card(
      child: ExpansionTile(
        leading: const Icon(Icons.camera_front_rounded, color: attBlue),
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
                return Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12));
              }),
            ),
        ],
      ),
    );
  }

  Widget _alertLine(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 18, color: attRed),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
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
        child: Icon(Icons.no_photography_outlined, size: radius, color: Colors.grey),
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
          onTap: onTap ?? () => showDialog<void>(
            context: context,
            builder: (ctx) => Dialog(
              clipBehavior: Clip.antiAlias,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Image.network(url, fit: BoxFit.contain),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
          ),
          child: Stack(clipBehavior: Clip.none, children: [
            CircleAvatar(radius: radius, backgroundImage: NetworkImage(url)),
            if (warn)
              const Positioned(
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

class _PinLabel extends StatelessWidget {
  const _PinLabel(this.text, this.color);

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(mainAxisSize: MainAxisSize.min, children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(8)),
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
        ),
        Icon(Icons.location_on_rounded, color: color, size: 22),
      ]);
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
        decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(12)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          title: Text('${widget.name} — ${AttendanceService.dmy(widget.date)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          actions: [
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
                    : Column(children: [
                        Expanded(
                          flex: 3,
                          child: mapWithNotice(FlutterMap(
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
                                            ? Colors.grey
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
                                          borderRadius: BorderRadius.circular(15),
                                          border: Border.all(color: Colors.white, width: 2),
                                        ),
                                        child: Text('⏸ ${st.minutes}خ',
                                            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w900)),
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
                              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
                            ],
                          )),
                        ),
                        // ▶️ Playback
                        Container(
                          color: Colors.white,
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 4),
                          child: Column(children: [
                            Row(children: [
                              IconButton.filled(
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
                                  style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                            ]),
                            Row(children: [
                              const Text('خێرایی:', style: TextStyle(fontSize: 12.5)),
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
                                if (!detailed) _sum(Icons.info_outline_rounded, 'ڕێڕەوی ورد نییە', Colors.grey),
                              ]),
                            ),
                          ]),
                        ),
                        Expanded(
                          flex: 2,
                          child: ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            children: [
                              for (final sg in tl.segments) _segTile(sg),
                              const Divider(),
                              const Padding(
                                padding: EdgeInsets.fromLTRB(8, 4, 8, 2),
                                child: Text('خاڵە سەرەکییەکان', style: TextStyle(fontWeight: FontWeight.w800, color: Colors.grey)),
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
                          ),
                        ),
                      ]),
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
    return AlertDialog(
      title: Text('📍 ${widget.name}'),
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
                        borderRadius: BorderRadius.circular(14),
                        child: mapWithNotice(FlutterMap(
                          options: MapOptions(initialCenter: LatLng(r.lat!, r.lng!), initialZoom: 17),
                          children: [
                            osmTiles(),
                            MarkerLayer(markers: [
                              Marker(
                                point: LatLng(r.lat!, r.lng!),
                                width: 44,
                                height: 44,
                                child: const Icon(Icons.location_on_rounded, color: attRed, size: 44),
                              ),
                            ]),
                          ],
                        )),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text('کاتژمێر ${attTime(r.answeredAt!)}${r.accuracy == null ? '' : ' • وردی ±${r.accuracy!.round()} م'}',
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
