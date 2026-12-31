import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'attendance_service.dart' show AttWorker;
import 'best_fix.dart';
import 'offline_cache.dart';
import 'place_geometry.dart';
import 'precise_location.dart';

/// شێوەی شوێن: بازنە (خاڵ و تیرە) یان هێڵ (بەسەر کۆڵانەکاندا)
enum PlaceShape { circle, line }

/// شوێنەکان: لە کوێ ئامادەبوون دەنێرن ([send])، لە کوێ کار کۆتایی دێت ([end])، و لە کوێ کار دەکەن ([work])
enum PlaceKind { send, end, work }

/// شوێن بۆ کێ دادەنرێت: کەسێک، یان (تەنها شوێنی ناردن) تیمێک لە شەفتێکدا، واتە چاودێر و هەموو کارمەندەکانی
class PlaceTarget {
  const PlaceTarget({required this.id, required this.name, this.job = '', this.team = ''}) : shift = '';

  const PlaceTarget.group({required this.team, required this.shift, required this.name})
      : id = 0,
        job = '';

  PlaceTarget.of(AttWorker w) : this(id: w.id, name: w.name, job: w.job, team: w.team);

  final int id;
  final String name;
  final String job;
  final String team;

  /// تەنها بۆ تیم
  final String shift;

  bool get isGroup => id == 0;

  /// هەمان کلیلی [AttendancePoint.key]
  String get key => placeKey(id, team, shift);
}

/// هی کێیە: «58» (کەسێک) یان «market/morning» (تیم و شەفت)
String placeKey(int workerId, String team, String shift) => workerId != 0 ? '$workerId' : '$team/$shift';

/// 📍 شوێنێک: بازنەیەک، یان هێڵێک و دووری ڕێگەپێدراو لێی (مەتر)
class AttendancePoint {
  final int workerId;
  final String name;
  final String job;
  final String team;

  /// شوێنی ناردنی تیمێک: لەم شەفتەدا ([workerId] = 0)
  final String shift;
  final double lat;
  final double lng;
  final int radius;
  final String label;
  final DateTime? updatedAt;

  const AttendancePoint({
    this.workerId = 0,
    this.name = '',
    this.job = '',
    this.team = '',
    this.shift = '',
    required this.lat,
    required this.lng,
    required this.radius,
    this.label = '',
    this.updatedAt,
    this.shape = PlaceShape.circle,
    this.path = const [],
    this.buffer = 30,
  });

  final PlaceShape shape;

  /// بەشەکانی هێڵ (هەر بەشێک کۆڵانێک یان پارچەیەک)
  final List<List<LatLng>> path;

  /// هێڵ: دووری ڕێگەپێدراو لە هەر دوو لای هێڵەکە (مەتر)
  final int buffer;

  String get key => placeKey(workerId, team, shift);
  bool get isGroup => workerId == 0;

  bool get isLine => shape == PlaceShape.line && path.any((l) => l.length >= 2);

  LatLng get center => LatLng(lat, lng);

  /// ماوەی ڕێگەپێدراو: تیرەی بازنە، یان دووری لە هێڵ
  int get reach => isLine ? buffer : radius;

  double get lineLength => isLine ? pathLength(path) : 0;

  /// «بازنە ١٥٠ مەتر» یان «هێڵ ٤٢٠ مەتر»
  String get summary => isLine
      ? 'هێڵ ${AttendancePointService.formatMeters(lineLength)}'
      : 'بازنە ${AttendancePointService.formatMeters(radius.toDouble())}';

  /// خاڵەکان بۆ ڕێکخستنی کامێرای نەخشە
  List<LatLng> get outline {
    if (isLine) return [for (final l in path) ...l];
    final d = const Distance();
    return [for (final b in const [0.0, 90.0, 180.0, 270.0]) d.offset(center, radius.toDouble(), b)];
  }

  factory AttendancePoint.fromMap(Map<String, dynamic> m) => AttendancePoint(
        workerId: (m['worker_id'] as num?)?.toInt() ?? 0,
        name: '${m['name'] ?? ''}',
        job: '${m['job'] ?? ''}',
        team: '${m['team'] ?? ''}',
        shift: '${m['shift'] ?? ''}',
        lat: (m['lat'] as num).toDouble(),
        lng: (m['lng'] as num).toDouble(),
        radius: (m['radius'] as num?)?.toInt() ?? 150,
        label: '${m['label'] ?? ''}',
        updatedAt: DateTime.tryParse('${m['updated_at'] ?? ''}')?.toLocal(),
        shape: m['shape'] == 'line' ? PlaceShape.line : PlaceShape.circle,
        path: parsePath(m['path']),
        buffer: (m['buffer'] as num?)?.toInt() ?? 30,
      );

  /// [[[lat,lng],…],…] ← بەشەکانی هێڵ (خاڵی هەڵە پشتگوێ دەخرێت)
  static List<List<LatLng>> parsePath(Object? raw) => raw is! List
      ? const []
      : [
          for (final line in raw)
            if (line is List)
              [
                for (final p in line)
                  if (p is List && p.length == 2 && p[0] is num && p[1] is num)
                    LatLng((p[0] as num).toDouble(), (p[1] as num).toDouble()),
              ],
        ];

  static List<List<List<double>>> encodePath(List<List<LatLng>> path) => [
        for (final line in path)
          [
            for (final p in line)
              [double.parse(p.latitude.toStringAsFixed(6)), double.parse(p.longitude.toStringAsFixed(6))],
          ],
      ];

  /// دووری (مەتر): لە ناوەندی بازنە، یان لە نزیکترین خاڵی هێڵ
  double distanceTo(double lat, double lng) => isLine
      ? distanceToPath(path, LatLng(lat, lng))
      : const Distance().as(LengthUnit.Meter, center, LatLng(lat, lng));

  /// چەند مەتر لە دەرەوەیەتی (٠ یان کەمتر: لە ناوەوەیە)
  double outsideBy(double lat, double lng) => distanceTo(lat, lng) - reach;

  /// ئایا ئەم خاڵە لە ناو شوێنەکەدایە؟ (وەک سێرڤەر: وردی GPS تا ٥٠ م لێخۆشبوونی هەیە)
  bool contains(double lat, double lng, {double? accuracy}) => outsideBy(lat, lng) <= (accuracy ?? 0).clamp(0, 50);

  /// بۆ دوو شوێن کە لەسەر نەخشە ڕێک وەک یەکن (بۆ نموونە دوو شەفتی یەک تیم) هەمان دەقە
  String get shapeKey => isLine ? '$buffer ${encodePath(path)}' : '$lat,$lng $radius';
}

/// 📍 شوێنەکانی ناردنی ئامادەبوونم: بۆ هەر شەفتێکم، و چاودێر بۆ لیستی هەر تیمێکیش
class SendPlaces {
  const SendPlaces({this.on = true, this.rows = const []});

  /// سویچی «تەنها لە شوێنی خۆیەوە»
  final bool on;

  /// team = null: ئامادەبوونی خۆم؛ ئەگەرنا لیستی ئەو تیمە
  final List<({String shift, String? team, List<AttendancePoint> places})> rows;

  /// ئەو شوێنانەی ڕێگەیان پێدراوە؛ بەتاڵ = لە هەر شوێنێکەوە
  List<AttendancePoint> of(String shift, {String? team}) => [
        if (on)
          for (final r in rows)
            if (r.shift == shift && r.team == team) ...r.places,
      ];

  /// شوێنی دەستپێکردنی خۆم بۆ زانین: تەنانەت ئەگەر سویچەکە کوژاوە بێت
  List<AttendancePoint> known(String shift) => [
        for (final r in rows)
          if (r.shift == shift && r.team == null) ...r.places,
      ];

  factory SendPlaces.fromMap(Map<String, dynamic> m) => SendPlaces(on: m['on'] == true, rows: [
        for (final r in (m['rows'] as List? ?? const []).whereType<Map>())
          (
            shift: '${r['shift']}',
            team: r['team'] as String?,
            places: [
              for (final p in (r['places'] as List? ?? const []).whereType<Map>())
                AttendancePoint.fromMap(Map<String, dynamic>.from(p)),
            ],
          ),
      ]);
}

/// 🧹 شوێنی کارکردنی خۆم، و ئەو شەفتانەی [day] لە تیمێکی ترم (ئەو ڕۆژە شوێنە ئاساییەکە ڕاست نییە)
class MyWorkPlace {
  const MyWorkPlace({this.place, this.day = '', this.moved = const {}});

  final AttendancePoint? place;

  /// «2026-12-31»: وەڵامی هەڵگیراوی دوێنێ بۆ ئەمڕۆ بەکارنایەت
  final String day;
  final Set<String> moved;

  factory MyWorkPlace.fromMap(Map<String, dynamic> m) => MyWorkPlace(
        place: m['place'] is Map ? AttendancePoint.fromMap(Map<String, dynamic>.from(m['place'] as Map)) : null,
        day: '${m['day'] ?? ''}',
        moved: {for (final s in (m['moved'] as List? ?? const [])) '$s'},
      );
}

class AttendancePointService {
  static SupabaseClient get _db => Supabase.instance.client;

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<SendPlaces?> Function()? debugMine;

  /// شوێنەکانی ناردنی ئامادەبوونم (null = نازانرێت؛ سێرڤەر خۆی بڕیار دەدات)
  static Future<SendPlaces?> mine() async {
    if (debugMine != null) return debugMine!();
    // هەڵدەگیرێت: بێ ئینتەرنێتیش دەزانرێت لە ناو شوێنەکەیدایە یان نا
    final r = await OfflineCache.fetch('my_send_places', () => _db.rpc('my_send_places'));
    return r is Map ? SendPlaces.fromMap(Map<String, dynamic>.from(r)) : null;
  }

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<AttendancePoint?> Function()? debugMyEnd;

  /// 🏁 شوێنی کۆتایی کاری خۆم؛ null = سیستەم خۆی کار کۆتایی پێدەهێنێت
  static Future<AttendancePoint?> myEnd() async {
    if (debugMyEnd != null) return debugMyEnd!();
    final r = await OfflineCache.fetch('my_end_place', () => _db.rpc('my_end_place'));
    return r is Map ? AttendancePoint.fromMap(Map<String, dynamic>.from(r)) : null;
  }

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<MyWorkPlace> Function()? debugMyWork;

  /// 🧹 شوێنی کارکردنی خۆم (تەنها بۆ زانین؛ ڕێگری لە هیچ ناکات)
  static Future<MyWorkPlace> myWork() async {
    if (debugMyWork != null) return debugMyWork!();
    final r = await OfflineCache.fetch('my_work_place', () => _db.rpc('my_work_place'));
    return r is Map ? MyWorkPlace.fromMap(Map<String, dynamic>.from(r)) : const MyWorkPlace();
  }

  static String _rpc(PlaceKind kind, String send, String end, String work) => switch (kind) {
        PlaceKind.send => send,
        PlaceKind.end => end,
        PlaceKind.work => work,
      };

  /// هەموو شوێنە دانراوەکان (تەنها سەرپەرشتیار)
  static Future<List<AttendancePoint>> list(PlaceKind kind) async {
    final rows = await _db.rpc(_rpc(kind, 'send_places_list', 'end_places_list', 'attendance_points_list')) as List;
    return [for (final r in rows) AttendancePoint.fromMap(Map<String, dynamic>.from(r as Map))];
  }

  /// بۆ تاقیکردنەوە: لەبری Supabase
  @visibleForTesting
  static Future<String> Function(PlaceKind kind, List<PlaceTarget> who, AttendancePoint place)? debugSave;

  static Map<String, dynamic> _who(PlaceKind kind, List<PlaceTarget> who) => {
        if (kind == PlaceKind.send)
          'p_groups': [
            for (final t in who)
              if (t.isGroup) {'team': t.team, 'shift': t.shift},
          ],
        'p_workers': [
          for (final t in who)
            if (!t.isGroup) t.id,
        ],
      };

  /// دانانی یەک شوێن بۆ یەک یان چەند کەس/تیمێک
  static Future<String> savePlace(PlaceKind kind, List<PlaceTarget> who, AttendancePoint place) async {
    if (debugSave != null) return debugSave!(kind, who, place);
    return '${await _db.rpc(_rpc(kind, 'save_send_place', 'save_end_place', 'save_work_place'), params: {
          ..._who(kind, who),
          'p_shape': place.isLine ? 'line' : 'circle',
          if (place.isLine) ...{
            'p_path': AttendancePoint.encodePath(place.path.where((l) => l.length >= 2).toList()),
            'p_buffer': place.buffer,
          } else ...{
            'p_lat': place.lat,
            'p_lng': place.lng,
            'p_radius': place.radius,
          },
          'p_label': place.label.trim(),
        })}';
  }

  /// بۆ تاقیکردنەوە: لەبری Supabase
  @visibleForTesting
  static Future<String> Function(PlaceKind kind, List<PlaceTarget> who)? debugClear;

  static Future<String> clearPlace(PlaceKind kind, List<PlaceTarget> who) async {
    if (debugClear != null) return debugClear!(kind, who);
    return '${await _db.rpc(_rpc(kind, 'clear_send_places', 'clear_end_places', 'clear_work_places'), params: _who(kind, who))}';
  }

  /// نزیکترین شوێن لەوانەی ڕێگەیان پێدراوە
  static AttendancePoint nearest(List<AttendancePoint> places, double lat, double lng) =>
      places.reduce((a, b) => a.outsideBy(lat, lng) <= b.outsideBy(lat, lng) ? a : b);

  /// null ئەگەر لە ناو شوێنەکەدایە؛ ئەگەرنا پەیامێک بە دووری
  /// [end]: شوێنی کۆتایی کار، نەک ناردنی ئامادەبوون
  static String? outsideMessage(AttendancePoint p, double lat, double lng, {double? accuracy, bool end = false}) {
    if (p.contains(lat, lng, accuracy: accuracy)) return null;
    final away = p.outsideBy(lat, lng).clamp(0, double.infinity);
    final where = p.label.trim().isNotEmpty
        ? '«${p.label.trim()}»'
        : end
            ? 'شوێنی کۆتایی کار'
            : 'شوێنی ناردنی ئامادەبوون';
    return 'تۆ ${formatMeters(away.toDouble())} لە $where دووریت. '
        '${p.isLine ? 'تەنها لە ${p.buffer} مەتری هێڵەکەوە' : 'تەنها لە ناو بازنەی ${p.radius} مەتریدا'} '
        '${end ? 'دەتوانیت کار کۆتایی پێبهێنیت.' : 'دەتوانیت ئامادەبوون بنێریت.'}';
  }

  static String formatMeters(double m) =>
      m >= 1000 ? '${(m / 1000).toStringAsFixed(1)} کم' : '${m.round()} مەتر';

  /// شوێنی ئێستا (وردترین خوێندنەوە لە چەند چرکەیەکدا)؛ یان دوایین شوێنی ناسراو
  /// ئەگەر تازە بێت؛ ئەگەرنا null
  static Future<Position?> here() async {
    try {
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
      if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) return null;
      await PreciseLocation.ensure(); // تەنها «نزیکەیی» درابێت: داوای ورد دەکات، بەڵام ڕێگری ناکات
      return await currentFix(timeout: const Duration(seconds: 15));
    } catch (e) {
      debugPrint('⚠️ location: $e');
      if (kIsWeb) return null;
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && DateTime.now().difference(last.timestamp).inMinutes <= 3) return last;
      } catch (_) {}
      return null;
    }
  }

  /// بۆ تاقیکردنەوە
  @visibleForTesting
  static Future<Position?> Function()? debugQuiet;

  /// شوێنی ئێستا بەبێ ئەوەی هیچ لە بەکارهێنەر بپرسرێت: تەنها ئەگەر پێشتر ڕێگەی داوە و لۆکەیشن هەڵکراوە
  static Future<Position?> quietHere() async {
    if (debugQuiet != null) return debugQuiet!();
    try {
      final perm = await Geolocator.checkPermission();
      if (perm != LocationPermission.whileInUse && perm != LocationPermission.always) return null;
      if (!await Geolocator.isLocationServiceEnabled()) return null;
      if (!kIsWeb) {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && DateTime.now().difference(last.timestamp).inMinutes < 2) return last;
      }
      return await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 10)));
    } catch (e) {
      debugPrint('⚠️ quiet location: $e');
      return null;
    }
  }
}
