// lib/screens/tracking_screen.dart
//
// 🗺️ شوێنی کرێکاران (ئەدمین و چاودێر): کێ کەی دەستی بە کار کرد، سێلفییەکەی،
// دوایین شوێنی، و ڕێڕەوی هەر کرێکارێک لەسەر نەخشە (OpenStreetMap، بێ کلیل).
// ⚠️ ئاگادارییەکان: چاودێر و ئەپ یەک ناڵێن، یان دوو مۆبایل پێکەوە ڕۆیشتوون.
import 'dart:async';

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
TileLayer osmTiles() => TileLayer(
      // OSM سەرەکییە؛ CARTO کلیلی دەوێت (وێنەی «API KEY REQUIRED» دەدات)، بۆیە بەکارنایەت
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      fallbackUrl: 'https://tile.openstreetmap.de/{z}/{x}/{y}.png',
      userAgentPackageName: 'iq.kalar.waste.kalar_waste_attendance',
      maxNativeZoom: 19,
      errorTileCallback: (tile, error, stack) => mapTilesFailing.value = true,
    );

/// ئەگەر تایلەکان بار نەبن، ئاگادارییەک لەسەر نەخشەکە دەردەکەوێت
final mapTilesFailing = ValueNotifier<bool>(false);

/// نەخشەکە لەگەڵ ئاگاداری «نەخشە بار نابێت»
Widget mapWithNotice(Widget map) => Stack(children: [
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
    ]);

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

  @override
  void initState() {
    super.initState();
    _load();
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
          _items = r[0] as List<DutyOverview>;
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
        });
      }
    } catch (e) {
      debugPrint('⚠️ duty overview: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final started = items?.where((i) => i.startedAt != null).toList() ?? const [];
    final notStarted = items?.where((i) => i.startedAt == null && !i.onLeave && i.hasPhone).toList() ?? const [];
    final others = items?.where((i) => i.startedAt == null && (i.onLeave || !i.hasPhone)).toList() ?? const [];
    final withPos = items?.where((i) => i.lastLat != null).toList() ?? const [];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: const Text('شوێنی کرێکاران', style: TextStyle(fontWeight: FontWeight.w900)),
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
            IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded)),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              if (widget.teams.length > 1)
                Wrap(spacing: 8, runSpacing: 6, children: [
                  ChoiceChip(
                    label: const Text('هەموو تیمەکان'),
                    selected: _team == null,
                    onSelected: (_) {
                      setState(() => _team = null);
                      _load();
                    },
                  ),
                  for (final t in widget.teams) ...[
                    ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: _teamColor(t.key), radius: 6),
                      label: Text(t.name),
                      selected: _team?.key == t.key,
                      onSelected: (_) {
                        setState(() => _team = t);
                        _load();
                      },
                    ),
                  ],
                ]),
              const SizedBox(height: 6),
              Row(children: [
                IconButton(
                  onPressed: () {
                    setState(() => _date = _date.subtract(const Duration(days: 1)));
                    _load();
                  },
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.calendar_month_rounded),
                    label: Text(_isToday ? 'ئەمڕۆ' : AttendanceService.dmy(_date)),
                    onPressed: () async {
                      final d = await showDatePicker(
                          context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: DateTime.now());
                      if (d != null) {
                        setState(() => _date = d);
                        _load();
                      }
                    },
                  ),
                ),
                IconButton(
                  onPressed: _isToday
                      ? null
                      : () {
                          setState(() => _date = _date.add(const Duration(days: 1)));
                          _load();
                        },
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              ]),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (items == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else ...[
                // کورتەی ڕۆژ لە یەک کارتدا
                Container(
                  margin: const EdgeInsets.only(top: 4, bottom: 10),
                  padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppColors.line),
                  ),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${started.length} دەستیان بە کار کردووە • ${notStarted.length} دەستیان پێ نەکردووە',
                        style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 6),
                    presenceLegend({
                      for (final p in AppPresence.values)
                        p: items
                            .where((i) => appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null) == p)
                            .length,
                    }),
                    const Divider(height: 18),
                    _alerts(),
                  ]),
                ),
                _checksCard(),
                _pairsCard(),
                _idleCard(),
                if (withPos.isEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      const Icon(Icons.info_outline_rounded, size: 16, color: AppColors.muted),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('هێشتا هیچ کەسێک شوێنی نەناردووە (دەبێت کرێکار «دەستپێکردنی کار» دابگرێت)',
                            style: TextStyle(color: Colors.grey.shade700, fontSize: 12.5)),
                      ),
                    ]),
                  ),
                ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 260,
                      child: mapWithNotice(FlutterMap(
                        // کاتێک تیم/ڕۆژ دەگۆڕێت نەخشەکە سەرلەنوێ لەسەر خاڵەکان ڕێکدەخرێتەوە
                        key: ValueKey(Object.hashAll([for (final i in withPos) '${i.lastLat},${i.lastLng}'])),
                        options: MapOptions(
                          initialCameraFit: withPos.length > 1
                              ? CameraFit.coordinates(
                                  coordinates: [for (final i in withPos) LatLng(i.lastLat!, i.lastLng!)],
                                  padding: const EdgeInsets.all(40),
                                  maxZoom: 17,
                                )
                              : null,
                          initialCenter: withPos.length == 1 ? LatLng(withPos.first.lastLat!, withPos.first.lastLng!) : kalarCenter,
                          initialZoom: 15,
                        ),
                        children: [
                          osmTiles(),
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
                          MarkerLayer(markers: [
                            for (final i in withPos)
                              Marker(
                                point: LatLng(i.lastLat!, i.lastLng!),
                                width: 120,
                                height: 44,
                                child: _PinLabel(i.isSupervisor ? '👤 ${i.name}' : i.name,
                                    i.endedAt == null ? _teamColor(i.team) : Colors.grey),
                              ),
                          ]),
                        ],
                      )),
                    ),
                  ),
                const SizedBox(height: 8),
                for (final i in [...started, ...notStarted, ...others])
                  // کارتی سپی و ڕوون؛ دۆخەکە بە هێڵێکی ڕەنگاوڕەنگ لە لای ڕاست (نەک هەموو کارتەکە ڕەنگ بکرێت)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    color: Colors.white,
                    clipBehavior: Clip.antiAlias,
                    child: Container(
                      decoration: BoxDecoration(
                        border: BorderDirectional(
                          start: BorderSide(
                            color: presenceColor(
                                appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null)),
                            width: 5,
                          ),
                        ),
                      ),
                      child: ListTile(
                      onTap: i.points == 0
                          ? null
                          : () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) =>
                                    WorkerTrackScreen(workerId: i.workerId, name: i.name, date: _date, photo: i.photo),
                              )),
                      leading: SelfieAvatar(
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
                      title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                        Icon(
                          i.startedAt == null
                              ? Icons.radio_button_unchecked_rounded
                              : (i.endedAt == null ? Icons.circle : Icons.check_circle_rounded),
                          size: 14,
                          color: i.startedAt == null ? attRed : (i.endedAt == null ? attGreen : Colors.grey),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(i.name, style: const TextStyle(fontWeight: FontWeight.w800))),
                        ]),
                        // پیشە، جێگرەوە و تیم لە ژێر ناوەکە (نەک لە تەنیشتی، بۆ ئەوەی ناوەکە تەسک نەبێت)
                        if (_lowFace(i.faceScore))
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Align(alignment: AlignmentDirectional.centerStart, child: FaceScoreBadge(score: i.faceScore!)),
                          ),
                        if (i.isSupervisor || i.isSubstitute || _team == null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Wrap(spacing: 4, runSpacing: 4, children: [
                        if (i.isSupervisor)
                          Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(color: attBlue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                            child: const Text('چاودێر', style: TextStyle(fontSize: 11, color: attBlue, fontWeight: FontWeight.w800)),
                          ),
                        if (i.isSubstitute)
                          Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(color: attBlue, borderRadius: BorderRadius.circular(8)),
                            child: Text('جێگرەوە — لە ${_teamName(i.homeTeam)}',
                                style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w800)),
                          ),
                        if (_team == null)
                          Container(
                                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                                color: _teamColor(i.team).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                            child: Text(_teamName(i.team),
                                style: TextStyle(fontSize: 11, color: _teamColor(i.team), fontWeight: FontWeight.w800)),
                          ),
                            ]),
                          ),
                      ]),
                      subtitle: Text(i.onLeave
                          ? 'مۆڵەتی هەیە'
                          : !i.hasPhone && i.startedAt == null
                              ? '📵 بێ مۆبایل — چاودێر ئامادەنەبوونی تۆمار دەکات'
                              : i.startedAt == null
                                  ? 'دەستی بە کار نەکردووە'
                                  : 'دەستپێک ${attTime(i.startedAt!)}'
                                      '${i.endedAt == null ? ' • لە کاردایە' : ' • کۆتایی ${attTime(i.endedAt!)}'}'
                                      '${i.endReason == null ? '' : '\n🚪 زوو ڕۆیشت: ${endReasons[i.endReason] ?? ''}'
                                          '${i.endNote.isEmpty ? '' : ' (${i.endNote})'}'}'
                                      '\n${i.points} شوێن${i.lastAt == null ? '' : ' • دوایین ${attTime(i.lastAt!)}'}'
                                      '${i.startBattery == null && i.lastBattery == null ? '' : '\n🔋 ${[if (i.startBattery != null) 'دەستپێک ${i.startBattery}%', if (i.lastBattery != null) 'دوایین ${i.lastBattery}%${i.lastBatteryAt == null ? '' : ' (${attClock(i.lastBatteryAt!)})'}'].join(' • ')}'}'
                                      '${(_idle[i.workerId]?.stoppedMinutes ?? 0) > 0 && (_idle[i.workerId]?.detailed ?? false) ? '\n⏸ وەستان: ${attMinutes(_idle[i.workerId]!.stoppedMinutes)} (${_idle[i.workerId]!.stops} جار)' : ''}'),
                      isThreeLine: i.startedAt != null,
                      // دوگمەکان لە ناوەڕاستی کارتەکە (نەک سەرەوە)
                      titleAlignment: ListTileTitleAlignment.center,
                      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                        // 📍 لە کاردایە ← «ئێستا لە کوێیە؟»
                        if (i.startedAt != null && i.endedAt == null && _isToday)
                          IconButton(
                            tooltip: 'ئێستا لە کوێیە؟',
                            icon: const Icon(Icons.my_location_rounded, color: attOrange),
                            onPressed: () => showLocateDialog(context, i.workerId, i.name),
                          ),
                        if (i.points > 0) const Icon(Icons.map_rounded),
                      ]),
                    ),
                    ),
                  ),
              ],
            ],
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
      final p = await AttendanceService.workerTrack(widget.workerId, widget.date);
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
