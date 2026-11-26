// lib/screens/tracking_screen.dart
//
// 🗺️ شوێنی کرێکاران (ئەدمین و چاودێر): کێ کەی دەستی بە کار کرد، سێلفییەکەی،
// دوایین شوێنی، و ڕێڕەوی هەر کرێکارێک لەسەر نەخشە (OpenStreetMap، بێ کلیل).
// ⚠️ ئاگادارییەکان: چاودێر و ئەپ یەک ناڵێن، یان دوو مۆبایل پێکەوە ڕۆیشتوون.
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/attendance_service.dart';
import 'attendance_widgets.dart';
import 'face_review_screen.dart';

/// ناوەندی کەلار
const kalarCenter = LatLng(34.6297, 45.3222);

TileLayer osmTiles() => TileLayer(
      urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      userAgentPackageName: 'iq.kalar.waste.kalar_waste_attendance',
    );

class TrackingScreen extends StatefulWidget {
  const TrackingScreen({super.key, required this.teams, this.overviewLoader});

  final List<AttTeam> teams;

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
  List<CheckItem> _checks = const [];
  List<FaceFlag> _flags = const [];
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
      ]);
      if (mounted) {
        setState(() {
          _items = r[0] as List<DutyOverview>;
          _mismatch = (r[1] as List<MismatchItem>).where((m) => _inTeam(m.team)).toList();
          _together = (r[2] as List<TogetherItem>).where((t) => _inTeam(t.teamA) || _inTeam(t.teamB)).toList();
          _checks = (r[3] as List<CheckItem>).where((c) => _inTeam(c.team)).toList();
          _flags = (r[4] as List<FaceFlag>).where((f) => _inTeam(f.team)).toList();
          _gaps = (r[5] as List<LocationGap>).where((g) => _inTeam(g.team)).toList();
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
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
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
                  for (final t in widget.teams)
                    ChoiceChip(
                      avatar: CircleAvatar(backgroundColor: _teamColor(t.key), radius: 6),
                      label: Text(t.name),
                      selected: _team?.key == t.key,
                      onSelected: (_) {
                        setState(() => _team = t);
                        _load();
                      },
                    ),
                ]),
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
                    label: Text(_isToday ? 'ئەمڕۆ' : AttendanceService.ymd(_date)),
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
                Text('${started.length} دەستیان بە کار کردووە • ${notStarted.length} دەستیان پێ نەکردووە',
                    style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                presenceLegend({
                  for (final p in AppPresence.values)
                    p: items
                        .where((i) => appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null) == p)
                        .length,
                }),
                const SizedBox(height: 8),
                _alerts(),
                _checksCard(),
                if (withPos.isNotEmpty)
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: SizedBox(
                      height: 260,
                      child: FlutterMap(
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
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                for (final i in [...started, ...notStarted, ...others])
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    color: presenceColor(
                            appPresence(onLeave: i.onLeave, hasPhone: i.hasPhone, started: i.startedAt != null))
                        .withValues(alpha: 0.10),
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
                        warn: i.photo != null && i.liveness == false,
                        onTap: () => showFaceCompare(context,
                            workerId: i.workerId,
                            name: i.name,
                            selfie: i.photo,
                            faceRef: i.faceRef,
                            liveness: i.liveness,
                            when: i.startedAt == null ? '' : attClock(i.startedAt!)),
                      ),
                      title: Row(children: [
                        Icon(
                          i.startedAt == null
                              ? Icons.radio_button_unchecked_rounded
                              : (i.endedAt == null ? Icons.circle : Icons.check_circle_rounded),
                          size: 14,
                          color: i.startedAt == null ? attRed : (i.endedAt == null ? attGreen : Colors.grey),
                        ),
                        const SizedBox(width: 6),
                        Expanded(child: Text(i.name, style: const TextStyle(fontWeight: FontWeight.w800))),
                        if (i.isSupervisor)
                          Container(
                            margin: const EdgeInsetsDirectional.only(start: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(color: attBlue.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                            child: const Text('چاودێر', style: TextStyle(fontSize: 11, color: attBlue, fontWeight: FontWeight.w800)),
                          ),
                        if (i.isSubstitute)
                          Container(
                            margin: const EdgeInsetsDirectional.only(start: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(color: attBlue, borderRadius: BorderRadius.circular(8)),
                            child: Text('جێگرەوە — لە ${_teamName(i.homeTeam)}',
                                style: const TextStyle(fontSize: 11, color: Colors.white, fontWeight: FontWeight.w800)),
                          ),
                        if (_team == null)
                          Container(
                            margin: const EdgeInsetsDirectional.only(start: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                            decoration: BoxDecoration(
                                color: _teamColor(i.team).withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                            child: Text(_teamName(i.team),
                                style: TextStyle(fontSize: 11, color: _teamColor(i.team), fontWeight: FontWeight.w800)),
                          ),
                      ]),
                      subtitle: Text(i.onLeave
                          ? 'مۆڵەتی هەیە'
                          : !i.hasPhone && i.startedAt == null
                              ? '📵 بێ مۆبایل — چاودێر غیاباتی تۆمار دەکات'
                              : i.startedAt == null
                                  ? 'دەستی بە کار نەکردووە'
                                  : 'دەستپێک ${attTime(i.startedAt!)}'
                                      '${i.endedAt == null ? ' • لە کاردایە' : ' • کۆتایی ${attTime(i.endedAt!)}'}'
                                      '${i.endReason == null ? '' : '\n🚪 زوو ڕۆیشت: ${endReasons[i.endReason] ?? ''}'
                                          '${i.endNote.isEmpty ? '' : ' (${i.endNote})'}'}'
                                      '\n${i.points} شوێن${i.lastAt == null ? '' : ' • دوایین ${attTime(i.lastAt!)}'}'),
                      isThreeLine: i.startedAt != null,
                      trailing: i.points == 0 ? null : const Icon(Icons.map_rounded),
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
        _gaps.isEmpty) {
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
            Text('ئاگادارییەکان (${_mismatch.length + _together.length + badChecks.length + _flags.length + deviceTime.length + mocked.length + _gaps.length})',
                style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
          ]),
          for (final g in _gaps)
            _alertLine(
              g.gpsOff ? Icons.location_off_rounded : Icons.signal_cellular_connected_no_internet_0_bar_rounded,
              g.gpsOff
                  ? '${g.name}: لۆکەیشنی کوژاندەوە ${attClock(g.from)}'
                      '${g.to == null ? ' — هێشتا کوژاوەیە (${g.minutes} خولەک)' : ' تا ${attClock(g.to!)} (${g.minutes} خولەک)'}'
                  : '${g.name}: ${g.minutes} خولەکە هیچ شوێنێکی نەناردووە (دوایین ${attClock(g.from)}) — '
                      'مۆبایل کوژاوە، ئینتەرنێتی نییە یان ئەپەکەی داخستووە',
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
                  ? '${m.name}: چاودێر نووسیویەتی غیاب، بەڵام مۆبایلەکەی${m.startedAt == null ? '' : ' لە ${attClock(m.startedAt!)}'} دوگمەی داگرتووە'
                  : '${m.name}: چاودێر نووسیویەتی ئامادە، بەڵام دوگمەی کاری دانەگرتووە',
            ),
          const SizedBox(height: 4),
          Text('بۆ دڵنیابوون سێلفی و ڕێڕەوی کرێکارەکە ببینە.',
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).hintColor)),
        ]),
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
                warn: c.photo != null && c.liveness == false,
                onTap: () => showFaceCompare(context,
                    workerId: c.workerId,
                    name: c.name,
                    selfie: c.photo,
                    faceRef: c.faceRef,
                    liveness: c.liveness,
                    when: c.answeredAt == null ? '' : attClock(c.answeredAt!)),
              ),
              title: Text(c.name, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('داواکرا ${attClock(c.requestedAt)}'
                  '${c.answeredAt == null ? '' : ' • وەڵام ${attClock(c.answeredAt!)}'}'),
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

class _WorkerTrackScreenState extends State<WorkerTrackScreen> {
  List<TrackPoint>? _points;
  bool _error = false;
  final _map = MapController();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await AttendanceService.workerTrack(widget.workerId, widget.date);
      if (mounted) setState(() => _points = p);
    } catch (e) {
      debugPrint('⚠️ track: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// دووری نێوان دوو خاڵ بە مەتر
  static double _meters(TrackPoint a, TrackPoint b) =>
      const Distance().as(LengthUnit.Meter, LatLng(a.lat, a.lng), LatLng(b.lat, b.lng));

  @override
  Widget build(BuildContext context) {
    final pts = _points;
    var total = 0.0;
    if (pts != null) {
      for (var i = 1; i < pts.length; i++) {
        total += _meters(pts[i - 1], pts[i]);
      }
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          title: Text('${widget.name} — ${AttendanceService.ymd(widget.date)}',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          actions: [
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
                          child: FlutterMap(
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
                                Polyline(
                                  points: [for (final p in pts) LatLng(p.lat, p.lng)],
                                  strokeWidth: 4,
                                  color: attBlue,
                                ),
                              ]),
                              MarkerLayer(markers: [
                                for (var i = 0; i < pts.length; i++)
                                  Marker(
                                    point: LatLng(pts[i].lat, pts[i].lng),
                                    width: 30,
                                    height: 30,
                                    child: CircleAvatar(
                                      backgroundColor: pts[i].kind == 'start'
                                          ? attGreen
                                          : pts[i].kind == 'end'
                                              ? attRed
                                              : attBlue,
                                      child: Text('${i + 1}',
                                          style: const TextStyle(
                                              color: Colors.white, fontSize: 11, fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                              ]),
                              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap')]),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                          child: Text(
                            '${pts.length} شوێن • نزیکەی ${(total / 1000).toStringAsFixed(2)} کم ڕۆیشتووە',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: ListView(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            children: [
                              for (var i = 0; i < pts.length; i++)
                                ListTile(
                                  dense: true,
                                  onTap: () => _map.move(LatLng(pts[i].lat, pts[i].lng), 18),
                                  leading: CircleAvatar(radius: 13, child: Text('${i + 1}', style: const TextStyle(fontSize: 11))),
                                  title: Text('${attTime(pts[i].at)}  '
                                      '${pts[i].kind == 'start' ? 'دەستپێکردن' : pts[i].kind == 'end' ? 'کۆتایی' : ''}'),
                                  subtitle: Text([
                                    if (i > 0) '${_meters(pts[i - 1], pts[i]).round()} م لە خاڵی پێشوو',
                                    if (pts[i].accuracy != null) 'وردی ±${pts[i].accuracy!.round()} م',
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
