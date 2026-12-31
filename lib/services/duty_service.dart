// lib/services/duty_service.dart
//
// 🟢 دەوامی کرێکار و ناردنی شوێن.
//
//  • کرێکار دوگمەی سوور دادەگرێت ← سەوز دەبێت و شوێنی ئێستای دەنێردرێت.
//  • هەر ٢٠ خولەک جارێک شوێنەکەی دەنێردرێت، تەنانەت ئەگەر مۆبایل قفڵ بێت
//    (ئاگادارییەکی بەردەوام لە ئەندرۆید دەردەکەوێت).
//  • بێ ئینتەرنێت: هەموو شتێک لە مۆبایل هەڵدەگیرێت و کاتێک ئینتەرنێت
//    گەڕایەوە دەنێردرێت. هەر ڕووداوێک ناسنامەی خۆی هەیە، بۆیە دووبارە نابێتەوە.
//  • تەنها لە کاتی کاردا: دوگمەکە تەنها لە کاتی کاری شەفتەکەدا کار دەکات (یەک کاتژمێر
//    پێش دەستپێک تا کۆتایی) و لە کاتی تەواوبوونی کار هەمیشە ڕادەوەستێت؛ دوای کار
//    یان ئەگەر کرێکار نەهاتبێت هیچ شوێنێک نانێردرێت. سێرڤەریش هەمان شت دەپشکنێت.
//  • سێلفی لە کاتی دەستپێکردن: لە مۆبایل هەڵدەگیرێت و کاتێک ئینتەرنێت هەبوو
//    بۆ Storage (selfies/<worker_id>/<session>.jpg) بار دەکرێت.
//  • پشکنینی لەناکاو: لە کاتێکی هەڕەمەکیدا ئاگادارییەک دێت و کرێکار دەبێت لە
//    ماوەی چەند خولەکێکدا سێلفییەک بگرێت.
//  • هەموو ئەمانە بەپێی سویچەکانی سەرپەرشتیار (FeatureService) کار دەکەن.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:battery_plus/battery_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState, WidgetsBinding;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:geolocator/geolocator.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:timezone/timezone.dart' as tz;

import 'best_fix.dart';
import 'device_id.dart';
import 'features.dart';
import 'photo_shrink.dart';
import 'precise_location.dart';
import 'server_clock.dart';

/// شەفتێکی کرێکار لەگەڵ کاتی کارکردن ("05:00" / "13:00"، یان بەتاڵ)
class WorkerShift {
  const WorkerShift({required this.key, required this.name, this.start = '', this.end = '', this.self = true});

  final String key;
  final String name;
  final String start;
  final String end;

  /// تیمی ئەم شەفتە لە قۆناغی ٢ ـدایە: خۆی دەست پێ دەکات. ئەگەرنا چاودێر تۆماری دەکات
  /// (کەسێک دەکرێت لە هەر شەفتێکدا لە تیمێکی جیاواز بێت)
  final bool self;

  factory WorkerShift.fromMap(Map<String, dynamic> m) => WorkerShift(
        key: '${m['key']}',
        name: '${m['name'] ?? m['key']}',
        start: '${m['start'] ?? ''}',
        end: '${m['end'] ?? ''}',
        self: m['self'] != false,
      );
}

/// ئەنجامی هەوڵی دەستپێکردن
enum DutyStartResult { ok, gpsOff, denied, deniedForever, noHours, outsideHours, tooLate, mockLocation }

/// وەڵامی سێرڤەر بۆ کۆمەڵێک ڕووداو
class DutyPosted {
  const DutyPosted(this.n, [this.skipped = const []]);

  /// ژمارەی وەرگیراوەکان. ‎-1: ئەکاونتی کرێکار نییە، ‎-2: ئەم مۆبایلە هی ئەم ئەکاونتە نییە، ‎-3: وێنەی سەرەکی پەسەند نەکراوە
  final int n;

  /// ئەوەی تۆمار نەکرا: {id, kind, session, reason}
  final List<Map<String, dynamic>> skipped;
}

/// 🚫 دەستپێکردنێک کە سێرڤەر تۆماری نەکرد: کرێکار دەبێت بیزانێت، نەک وا بزانێت لە کاردایە
class DutyRefusal {
  const DutyRefusal({required this.reason, required this.at, this.shift = ''});

  /// late | again | hours | no_hours | too_old | phase1 | other_session | error
  final String reason;
  final DateTime at;
  final String shift;

  Map<String, dynamic> toMap() => {'reason': reason, 'at': at.toIso8601String(), 'shift': shift};

  static DutyRefusal? tryParse(String? json) {
    try {
      final m = jsonDecode(json ?? '') as Map;
      return DutyRefusal(reason: '${m['reason']}', at: DateTime.parse('${m['at']}'), shift: '${m['shift'] ?? ''}');
    } catch (_) {
      return null;
    }
  }
}

class DutyService extends ChangeNotifier {
  DutyService._();

  static final DutyService instance = DutyService._();

  /// ماوەی نێوان دوو شوێن (لە سویچەکانی سەرپەرشتیار، بنەڕەت ٢٠ خولەک)
  static Duration get interval => FeatureService.current.value.locationInterval;

  static Features get _f => FeatureService.current.value;

  static const _kSession = 'duty.session';
  static const _kShift = 'duty.shift';
  static const _kStarted = 'duty.started';
  static const _kEnd = 'duty.end';
  static const _kLast = 'duty.last';
  static const _kQueue = 'duty.queue';
  static const _kSent = 'duty.sent';
  static const _kPhotos = 'duty.photos';
  static const _kChecks = 'duty.checks';
  static const _kWorker = 'duty.worker';
  static const _kGpsOff = 'duty.gpsoff';
  static const _kTrail = 'duty.trail';
  static const _kQuiet = 'duty.quiet';
  static const _kRefused = 'duty.refused';
  static const _kDone = 'duty.done';

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  @visibleForTesting
  static Future<DutyPosted> Function(List<Map<String, dynamic>> events) poster = _post;

  /// بۆ تاقیکردنەوە دەگۆڕدرێت: (ناوی فایل لە Storage، ڕێڕەوی فایل لە مۆبایل)
  @visibleForTesting
  static Future<void> Function(String name, String path) uploader = _upload;

  /// بۆ تاقیکردنەوە دەگۆڕدرێت: ئاگاداری پشکنینی لەناکاو
  @visibleForTesting
  static Future<void> Function(int windowMinutes) notifier = _notify;

  String? _session;
  String? _shift;
  DateTime? _startedAt;
  DateTime? _autoEndAt;
  DateTime? _lastPointAt;
  DateTime? _lastSentAt;
  List<Map<String, dynamic>> _queue = [];

  /// سێلفییە بارنەکراوەکان: {name, path}
  List<Map<String, dynamic>> _photos = [];
  StreamSubscription<Position>? _stream;
  StreamSubscription<ServiceStatus>? _gpsStatus;
  Timer? _timer;

  /// 📍 لۆکەیشن لە کاتی کاردا کوژاوەیە لە کەیەوە (null = هەڵکراوە)
  DateTime? _gpsOffSince;
  DateTime? _gpsWarnedAt;
  DateTime? get gpsOffSince => _gpsOffSince;

  /// 🎯 مۆبایلەکە تەنها «شوێنی نزیکەیی» دەدات (لەوانەیە کیلۆمەترێک هەڵە بێت)
  bool _approximate = false;
  bool get approximate => _approximate;

  /// 🧍 مۆبایلی وەستاو
  final _still = StillDetector();

  /// شۆفێری کابیسە و پاسەوان: پشکنینی مۆبایلی وەستاو نییە (لە پرۆفایلەوە دادەنرێت)
  bool stillExempt = false;

  /// 🤫 بێدەنگ (ڕێڕەوی چاودێر دوای ناردنی غیابات): بێ پشکنینی لەناکاو، بێ پشکنینی وەستان،
  /// بێ ئاگاداریی «لۆکەیشن کوژاوەیە» — تەنها شوێن تۆمار دەکرێت
  bool _quiet = false;
  bool get quiet => _quiet;
  bool get _noStill => stillExempt || _quiet;

  /// 🛣 ڕێڕەوی ورد (کرێکار/چاودێر): خاڵ هەر چەند چرکەیەک، بە کۆمەڵ دەنێردرێت (post_track)
  bool detailed = false;

  /// [چرکەی unix، lat، lng، وردی] + ناسنامەی دەوام
  List<List<num>> _trail = [];
  String? _trailSession;

  /// ڕێڕەوی دەوامە پێشووەکان کە بێ ئینتەرنێت مانەوە: [{s: دەوام، p: خاڵەکان}]
  List<Map<String, dynamic>> _oldTrails = [];
  DateTime? _trailSentAt;
  final Set<int> _answeredLocates = {};

  bool get _detailedOn => detailed && _f.detailedTracking && _f.locationTracking;
  DateTime? _lastFixAt;
  bool _flushing = false;
  bool _restored = false, _loaded = false;
  bool _needFix = false;
  bool _improving = false; // چاوەڕێی خوێندنەوەیەکی وردترە

  /// ناوی سێلفی ئەم دەوامە لە Storage (بۆ ڕووداوی start)
  String? _photo;
  bool? _liveness;
  int? _workerId;

  /// پشکنینە لەناکاوەکانی ئەم دەوامە:
  /// {id, at (کاتی پلان)، requested (کاتی داواکردن)، window، answered (bool)}
  List<Map<String, dynamic>> _checks = [];

  /// دەستپێکردنەکانی ئەم ناردنە کە سێرڤەر ڕەتی کردنەوە: {دەوام: هۆکار}
  final Map<String, DutyRefusal> _refusedStarts = {};

  /// 🚫 دوایین دەستپێکردن کە تۆمار نەکرا (تا کرێکار «باشە» دادەگرێت یان دووبارە دەست پێ دەکات)
  DutyRefusal? _refusal;
  DutyRefusal? get refusal => _refusal;

  /// سێرڤەر هیچ لەم مۆبایلە/ئەکاونتە وەرناگرێت: ‎-1 | -2 | -3 (بڕوانە [DutyPosted.n])؛ ٠ = ئاسایی
  int _blocked = 0;
  int get blocked => _blocked;

  /// ئەو شەفتانەی ئەمڕۆ لەم مۆبایلەوە تەواو کراون: «2026-12-28|morning,evening»
  String _done = '';

  bool get active => _session != null;

  /// دەستی پێکردووە بەڵام GPS هێشتا شوێنەکەی نەدۆزیوەتەوە (هیچ شوێنێک نییە، یان تەنها هی تاوەر)
  bool get searching => active && _needFix;
  String? get shift => _shift;
  DateTime? get startedAt => _startedAt;
  DateTime? get autoEndAt => _autoEndAt;
  DateTime? get lastPointAt => _lastPointAt;

  /// دوایین جار کە شوێن بە سەرکەوتوویی گەیشتە سیستەم
  DateTime? get lastSentAt => _lastSentAt;

  /// ژمارەی ئەو شوێنانەی هێشتا نەنێردراون (چاوەڕێی ئینتەرنێت)
  int get pending => _queue.length;

  /// سێلفی کە هێشتا بار نەکراوە
  int get pendingPhotos => _photos.length;

  /// پشکنینێکی لەناکاو کە ئێستا چاوەڕێی سێلفییە (یان null)
  Map<String, dynamic>? get activeCheck {
    final now = ServerClock.now();
    for (final c in _checks) {
      final req = DateTime.tryParse('${c['requested'] ?? ''}');
      if (req == null || c['answered'] == true) continue;
      if (now.isBefore(req.add(Duration(minutes: (c['window'] as num).toInt())))) return c;
    }
    return null;
  }

  /// کاتی تەواوبوونی پشکنینی ئێستا
  DateTime? get activeCheckDeadline {
    final c = activeCheck;
    if (c == null) return null;
    return DateTime.parse('${c['requested']}').add(Duration(minutes: (c['window'] as num).toInt()));
  }

  /// پشکنینی پلانکراو کە هێشتا کاتی نەهاتووە (بۆ تاقیکردنەوە)
  @visibleForTesting
  List<DateTime> get plannedChecks => [
        for (final c in _checks)
          if (c['requested'] == null) DateTime.parse('${c['at']}'),
      ];

  // ── دۆخی هەڵگیراو ─────────────────────────────────────────────────

  /// لە کاتی کردنەوەی ئەپ: ئەگەر دەوام چالاک بوو، ناردنی شوێن بەردەوام دەبێت.
  Future<void> restore() async {
    if (_restored) return;
    _restored = true;
    final p = await SharedPreferences.getInstance();
    _session = p.getString(_kSession);
    _shift = p.getString(_kShift);
    _startedAt = DateTime.tryParse(p.getString(_kStarted) ?? '');
    _autoEndAt = DateTime.tryParse(p.getString(_kEnd) ?? '');
    _lastPointAt = DateTime.tryParse(p.getString(_kLast) ?? '');
    _lastSentAt = DateTime.tryParse(p.getString(_kSent) ?? '');
    _gpsOffSince = DateTime.tryParse(p.getString(_kGpsOff) ?? '');
    _quiet = p.getBool(_kQuiet) ?? false;
    _refusal = DutyRefusal.tryParse(p.getString(_kRefused));
    _done = p.getString(_kDone) ?? '';
    try {
      final t = jsonDecode(p.getString(_kTrail) ?? '{}') as Map;
      _trailSession = t['s'] as String?;
      List<List<num>> points(Object? p) => [for (final x in (p as List? ?? const [])) [for (final v in x as List) v as num]];
      _trail = points(t['p']);
      _oldTrails = [for (final o in (t['old'] as List? ?? const [])) {'s': '${(o as Map)['s']}', 'p': points(o['p'])}];
    } catch (_) {
      _trail = [];
      _oldTrails = [];
    }
    try {
      _queue = [
        for (final e in (jsonDecode(p.getString(_kQueue) ?? '[]') as List)) Map<String, dynamic>.from(e as Map),
      ];
    } catch (_) {
      _queue = [];
    }
    try {
      _photos = [
        for (final e in (jsonDecode(p.getString(_kPhotos) ?? '[]') as List)) Map<String, dynamic>.from(e as Map),
      ];
    } catch (_) {
      _photos = [];
    }
    try {
      _checks = [
        for (final e in (jsonDecode(p.getString(_kChecks) ?? '[]') as List)) Map<String, dynamic>.from(e as Map),
      ];
    } catch (_) {
      _checks = [];
    }
    _workerId = p.getInt(_kWorker);
    _loaded = true;
    notifyListeners();
    if (active) {
      if (_autoEndAt != null && ServerClock.now().isAfter(_autoEndAt!)) {
        await stop(auto: true);
      } else {
        _startTracking();
      }
    }
    unawaited(flush().then((_) => _keepTrying()));
  }

  /// شتێک ماوە و دەوام چالاک نییە: هەر خولەکێک هەوڵ دەدرێتەوە تا ئینتەرنێت دێت
  void _keepTrying() {
    if (!active && _waiting) _timer ??= Timer.periodic(const Duration(minutes: 1), (_) => flush());
  }

  bool get _waiting => _queue.isNotEmpty || _photos.isNotEmpty || _hasTrail;
  bool get _hasTrail => _trail.isNotEmpty || _oldTrails.isNotEmpty;

  Future<void> _save() async {
    final p = await SharedPreferences.getInstance();
    Future<void> put(String k, String? v) => v == null ? p.remove(k) : p.setString(k, v);
    await put(_kSession, _session);
    await put(_kShift, _shift);
    await put(_kStarted, _startedAt?.toIso8601String());
    await put(_kEnd, _autoEndAt?.toIso8601String());
    await put(_kLast, _lastPointAt?.toIso8601String());
    await put(_kSent, _lastSentAt?.toIso8601String());
    await put(_kGpsOff, _gpsOffSince?.toIso8601String());
    await p.setString(_kTrail, jsonEncode({'s': _trailSession, 'p': _trail, if (_oldTrails.isNotEmpty) 'old': _oldTrails}));
    await p.setString(_kQueue, jsonEncode(_queue));
    await p.setString(_kPhotos, jsonEncode(_photos));
    await p.setString(_kChecks, jsonEncode(_checks));
    await p.setBool(_kQuiet, _quiet);
    await put(_kRefused, _refusal == null ? null : jsonEncode(_refusal!.toMap()));
    await put(_kDone, _done.isEmpty ? null : _done);
    if (_workerId == null) {
      await p.remove(_kWorker);
    } else {
      await p.setInt(_kWorker, _workerId!);
    }
  }

  // ── دەستپێکردن / کۆتایی ───────────────────────────────────────────

  /// هەمان مۆڵەتی سێرڤەر (start_too_late): سێلفی و دۆزینەوەی شوێن چەند خولەکێک دەخایەنن
  static const startGrace = Duration(minutes: 5);

  /// مۆڵەتی شوێن دەپرسێت؛ null = ئامادەیە
  static Future<DutyStartResult?> _checkPermission() async {
    if (!await Geolocator.isLocationServiceEnabled()) return DutyStartResult.gpsOff;
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.deniedForever) return DutyStartResult.deniedForever;
    if (perm == LocationPermission.denied) return DutyStartResult.denied;
    return null;
  }

  /// [photoPath]: سێلفی کە کرێکار ئێستا گرتی؛ [workerId] بۆ ناوی فایلەکە؛
  /// [liveness]: ئایا چاوتروکاندن و سووڕاندنی سەر پشکنران؛ [faceScore]: بەراوردی خۆکار بە وێنەی سەرەکی (٠–١٠٠).
  /// [until]: دوا کاتی دەستپێکردن. ئەوەی لە کاتی خۆیدا دوگمەکەی داگرتووە [startGrace] ی بۆ سێلفی و شوێن هەیە.
  Future<DutyStartResult> start(WorkerShift shift,
      {String? photoPath, int? workerId, bool? liveness, double? faceScore, bool quiet = false, DateTime? until}) async {
    if (active) return DutyStartResult.ok;
    // کاتی سێرڤەر (ئەگەر ئینتەرنێت هەبێت)؛ بێ ئینتەرنێت کۆتا کاتی وەرگیراو بەردەوام دەبێت
    await ServerClock.sync(force: false, timeout: const Duration(seconds: 5));
    final now = ServerClock.now();
    final hours = checkHours(shift, now);
    if (hours != null) return hours;
    if (until != null && now.isAfter(until.add(startGrace))) return DutyStartResult.tooLate;
    final problem = await _checkPermission();
    if (problem != null) return problem;
    // 🎯 تەنها «شوێنی نزیکەیی»: داوای ورد دەکرێت، بەڵام ڕێگری لە دەستپێکردن ناکات (چاودێر بێدەنگە)
    _approximate = quiet ? await PreciseLocation.isApproximate() : !await PreciseLocation.ensure();
    // شوێن پێش دروستکردنی دەوام: GPSی ساختە ڕێگەی پێ نادرێت
    final pos = await _currentPosition();
    if (pos != null && pos.isMocked && _f.blockMockLocation) {
      await _reportMock(shift, pos, now);
      return DutyStartResult.mockLocation;
    }

    _session = newId();
    _workerId = workerId;
    _photo = photoPath != null && workerId != null ? await _keepPhoto(photoPath, '$workerId/$_session.jpg') : null;
    _liveness = photoPath == null ? null : liveness;
    _shift = shift.key;
    _startedAt = now;
    // کۆتایی کار هەمیشە ڕادەوەستێت (ناکوژێنرێتەوە)
    _autoEndAt = shiftEnd(shift, now);
    _lastPointAt = null;
    _quiet = quiet;
    _refusal = null;
    _checks = !quiet && _f.randomChecks ? planChecks(now, shiftEnd(shift, now), _f.randomChecksCount, Random()) : [];
    await _save();
    notifyListeners();
    if (_checks.isNotEmpty) unawaited(_askNotificationPermission());

    // شوێنی تاوەر: دەستپێکردن دواناکەوێت، بەڵام یەکەم شوێنی GPS یەکسەر دەنێردرێت، نەک دوای ماوەکە
    _needFix = pos == null || pos.accuracy > towerFix;
    await _enqueue('start', pos, now, extra: {
      if (photoPath != null) 'face': ?faceScore,
      if (quiet) 'quiet': true,
    });
    _startTracking();
    unawaited(flush());
    return DutyStartResult.ok;
  }

  /// [reason]: ئەگەر کار پێش کات جێدەهێڵێت (sick | personal | other) و [note].
  Future<void> stop({bool auto = false, String? reason, String note = ''}) async {
    if (!active) return;
    await _halt();
    // کۆتایی خۆکار (دوای کاتی کار): بەبێ شوێن
    final pos = auto || _afterWork(ServerClock.now()) ? null : await _currentPosition(timeout: const Duration(seconds: 10));
    // ئەپەکە داخرابوو و دوای کۆتایی شەفت کرایەوە: کۆتایی کار کۆتایی شەفتەکەیە، نەک کاتی کردنەوە
    final now = ServerClock.now(), end = _autoEndAt;
    await _enqueue('end', pos, auto && end != null && end.isBefore(now) ? end : now,
        extra: reason == null ? null : {'reason': reason, if (note.trim().isNotEmpty) 'note': note.trim()});
    if (auto) debugPrint('⏹ duty ended automatically at shift end');
    if (!_quiet) _markDone(_shift, _startedAt);
    _forget();
    await _save();
    notifyListeners();
    await flush();
    // ئەگەر هێشتا شتێک ماوە، هەر خولەکێک هەوڵ دەدرێتەوە
    _keepTrying();
  }

  /// گوێگرتن لە شوێن و کاتژمێرەکان ڕادەوەستێت
  Future<void> _halt() async {
    await _stream?.cancel();
    _stream = null;
    await _gpsStatus?.cancel();
    _gpsStatus = null;
    _timer?.cancel();
    _timer = null;
    unawaited(_cancelAway());
  }

  /// دۆخی «لە کاردایە» پاک دەبێتەوە (ڕیزی ناردن وەک خۆی دەمێنێتەوە)
  void _forget() {
    _session = null;
    _shift = null;
    _startedAt = null;
    _autoEndAt = null;
    _photo = null;
    _liveness = null;
    _quiet = false;
    _checks = [];
    _gpsOffSince = null;
    _gpsWarnedAt = null;
    _approximate = false;
    _needFix = false;
    _still.reset();
    _lastFixAt = null;
  }

  // ── کام شەفت؟ ─────────────────────────────────────────────────────

  static String _day(DateTime d) => '${d.year}-${'${d.month}'.padLeft(2, '0')}-${'${d.day}'.padLeft(2, '0')}';

  void _markDone(String? shift, DateTime? startedAt) {
    if (shift == null || shift.isEmpty || startedAt == null) return;
    final day = _day(startedAt);
    final old = _done.startsWith('$day|') ? _done.substring(day.length + 1).split(',') : const <String>[];
    _done = '$day|${{...old, shift}.join(',')}';
  }

  /// ئایا ئەم شەفتە ئەمڕۆ لەم مۆبایلەوە تەواو کراوە؟
  bool doneToday(String shift) => doneOn(ServerClock.now(), shift);

  /// ...و لەلایەن هەمان کەسەوە (مۆبایلێک کە دوو کارمەند بەکاری دەهێنن)
  bool doneTodayBy(int? worker, String shift) => (_workerId == null || _workerId == worker) && doneToday(shift);

  /// ...یان لەو ڕۆژەدا (شەفتی شەو: ڕۆژی دەستپێکردنەکەی)
  bool doneOn(DateTime date, String shift) {
    final day = _day(date);
    return _done.startsWith('$day|') && _done.substring(day.length + 1).split(',').contains(shift);
  }

  /// ئەو شەفتانەی ئێستا دەکرێت دەستیان پێ بکرێت (یەک کاتژمێر پێش دەستپێک تا کۆتایی).
  /// زیاتر لە یەک: دەبێت لە کرێکار بپرسرێت. ئەوەی ئەمڕۆ تەواوی کردووە لادەبرێت، مەگەر هیچی تر نەبێت.
  List<WorkerShift> openShifts(List<WorkerShift> shifts, [DateTime? at]) {
    final now = at ?? ServerClock.now();
    final open = [for (final s in shifts) if (checkHours(s, now) == null) s];
    final left = [for (final s in open) if (!doneToday(s.key)) s];
    return left.isEmpty ? open : left;
  }

  /// 📱 سێرڤەر دەڵێت ئەمڕۆ لەم شەفتەدا دەستی پێ کردووە، بەڵام ئەم مۆبایلە هیچی لێ نازانێت: ئەپەکە سڕابووەوە.
  /// سێرڤەر دەوامە کراوەکە دادەخات و ڕۆژەکە بە ئامادەنەبوو دەنووسێت. true = وای لێهات.
  /// تا دۆخی هەڵگیراو نەخوێنرابێتەوە، یان شتێک مابێت بۆ ناردن، هیچ ناوترێت.
  Future<bool> reportLeft(String shift) async {
    if (!_loaded || active || _waiting || shift.isEmpty || doneToday(shift)) return false;
    try {
      return await rpc('duty_left', {'p_device': await DeviceId.get(), 'p_shift': shift}) == 'left';
    } catch (e) {
      debugPrint('⚠️ duty left: $e');
      return false;
    }
  }

  // ── دەستپێکردنی تۆمارنەکراو ────────────────────────────────────────

  /// 🛰 هەوڵی دەستپێکردن بە GPSی ساختە: دەوام دەست پێ ناکات، بەڵام هەوڵەکە بۆ سەرپەرشتیار دەچێت
  Future<void> _reportMock(WorkerShift shift, Position pos, DateTime at) async {
    _queue.add({
      'id': newId(),
      'kind': 'mock',
      'shift': shift.key,
      'at': at.toUtc().toIso8601String(),
      'trusted': ServerClock.trusted,
      'lat': pos.latitude,
      'lng': pos.longitude,
      'acc': double.parse(pos.accuracy.toStringAsFixed(1)),
    });
    await _save();
    notifyListeners();
    unawaited(flush().then((_) => _keepTrying()));
  }

  /// وەڵامی سێرڤەر: ئەو دەستپێکردنانەی تۆمار نەکران. ئەگەر شتێکی تری هەمان دەوام وەرگیرا
  /// (بۆ نموونە شوێنێک دوای کرانەوەی کاتی کار)، دەوامەکە لە سێرڤەر هەیە و کرێکار لە کاردایە.
  void _noteSkipped(List<Map<String, dynamic>> batch, List<Map<String, dynamic>> skipped) {
    final why = {for (final s in skipped) '${s['id']}': '${s['reason']}'};
    for (final e in batch) {
      final session = e['session'];
      if (session == null) continue;
      final reason = why['${e['id']}'];
      if (reason == null) {
        _refusedStarts.remove('$session');
      } else if (e['kind'] == 'start') {
        _refusedStarts['$session'] = DutyRefusal(
          reason: e['quiet'] == true ? '' : reason,
          at: DateTime.parse('${e['at']}').toLocal(),
          shift: '${e['shift'] ?? ''}',
        );
      }
    }
  }

  /// دەستپێکردنەکە تۆمار نەکرا و هیچی تری نەماوە: دوگمەکە دەگەڕێتەوە و هۆکارەکە بە کرێکار دەوترێت
  Future<void> _settleRefused() async {
    for (final MapEntry(key: session, value: r) in _refusedStarts.entries.toList()) {
      if (_queue.any((e) => e['session'] == session)) continue;
      _refusedStarts.remove(session);
      _oldTrails.removeWhere((t) => t['s'] == session);
      if (_trailSession == session) _trail = [];
      if (_session == session) {
        await _halt();
        _forget();
      }
      if (r.reason.isNotEmpty) {
        _refusal = r;
        unawaited(refusedNotifier());
      }
      await _save();
      notifyListeners();
    }
  }

  /// کرێکار پەیامەکەی خوێندەوە
  Future<void> dismissRefusal() async {
    if (_refusal == null) return;
    _refusal = null;
    notifyListeners();
    await _save();
  }

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<void> Function() refusedNotifier = _notifyRefused;

  static Future<void> _notifyRefused() async {
    // ئەپەکە لەبەردەمیدایە: لە پەڕەکەدا دیارە
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) return;
    try {
      await _initNotifications();
      await _notifications.show(
        id: 10,
        title: '🚫 دەستپێکردنەکەت تۆمار نەکرا',
        body: 'ئەپەکە بکەرەوە و هۆکارەکە ببینە.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('duty', 'دەستپێکردنی کار', importance: Importance.max, priority: Priority.high),
          iOS: DarwinNotificationDetails(presentSound: true),
        ),
      );
    } catch (e) {
      debugPrint('⚠️ refused notice: $e');
    }
  }

  // ── ئەپەکە لە کاتی کاردا داخرا؟ ─────────────────────────────────────

  /// تا ئەپەکە کار دەکات، ئاگادارییەکە بەردەوام دوا دەخرێت و هەرگیز دەرناکەوێت.
  /// ئەگەر داخرا (لابردنی لە لیستی ئەپەکان، یان مۆبایلەکە کوژاندیەوە)، دوای ئەم ماوەیە دێت.
  static const awayAfter = Duration(minutes: 15);
  static const _awayRenew = Duration(minutes: 3);
  DateTime? _awaySetAt;

  /// بۆ تاقیکردنەوە دەگۆڕدرێت: کاتی دەرکەوتنی ئاگادارییەکە؛ null = لادەبرێت
  static Future<void> Function(DateTime? at) awayNotifier = _notifyAway;

  /// «هێشتا لێرەم»: ئاگادارییەکە دوا دەخرێت
  void _stillHere() {
    if (!active || _quiet) return;
    final now = DateTime.now(), set = _awaySetAt;
    if (set != null && now.difference(set).abs() < _awayRenew) return;
    _awaySetAt = now;
    final at = now.add(awayAfter);
    // نزیکی کۆتایی شەفت پێویست ناکات
    final left = _autoEndAt?.difference(ServerClock.now());
    unawaited(awayNotifier(left != null && left <= awayAfter ? null : at));
  }

  /// هەمیشە: لەوانەیە ئاگادارییەکە لە کردنەوەی پێشووی ئەپەوە مابێتەوە
  Future<void> _cancelAway() async {
    _awaySetAt = null;
    await awayNotifier(null);
  }

  static bool get _phone =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);

  static Future<void> _notifyAway(DateTime? at) async {
    if (!_phone) return;
    try {
      await _initNotifications();
      await _notifications.cancel(id: 9);
      if (at == null) return;
      await _notifications.zonedSchedule(
        id: 9,
        title: '⏸ ئەپەکە لە کاتی کاردا داخرا',
        body: 'ئەپەکە بکەرەوە تا تۆماری کارەکەت نەپچڕێت، و تا کۆتایی کار دایمەخە.',
        scheduledDate: tz.TZDateTime.from(at.toUtc(), tz.UTC),
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('duty', 'دەستپێکردنی کار', importance: Importance.max, priority: Priority.high),
          iOS: DarwinNotificationDetails(presentSound: true),
        ),
      );
    } catch (e) {
      debugPrint('⚠️ away notice: $e');
    }
  }

  /// ئایا ئێستا کاتی کاری ئەم شەفتەیە؟ null = بەڵێ؛ ئەگەرنا هۆکارەکە.
  /// یەک کاتژمێر پێش دەستپێک تا کۆتایی (شەفتی شەو پشتگیری دەکرێت).
  static DutyStartResult? checkHours(WorkerShift s, DateTime now) {
    if (_mins(s.start) == null || _mins(s.end) == null) return DutyStartResult.noHours;
    return shiftStart(s, now) == null ? DutyStartResult.outsideHours : null;
  }

  static int? _mins(String hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
    return m == null ? null : int.parse(m[1]!) * 60 + int.parse(m[2]!);
  }

  /// سەرەتای ئەو شەفتەی ئێستا تێیداین (یەک کاتژمێر پێش دەستپێک تا کۆتایی)؛ null = کاتی کار نییە.
  /// شەفتی شەو: دوای نیوەشەو سەرەتاکەی دوێنێیە.
  static DateTime? shiftStart(WorkerShift s, DateTime now) {
    final a = _mins(s.start), b = _mins(s.end);
    if (a == null || b == null) return null;
    // خولەکەکانی دوای «یەک کاتژمێر پێش دەستپێک» و درێژی پەنجەرەکە (بە شەفتی شەویشەوە)
    final sinceOpen = (now.hour * 60 + now.minute - (a - 60)) % 1440;
    if (sinceOpen >= (b - a) % 1440 + 60) return null;
    return DateTime(now.year, now.month, now.day, now.hour, now.minute + 60 - sinceOpen);
  }

  /// دوای کاتی کار؟
  bool _afterWork(DateTime now) => _autoEndAt != null && !now.isBefore(_autoEndAt!);

  /// کاتی کۆتایی شەفت بە کاتی مۆبایل. ئەگەر کۆتایی لە دەستپێک کەمتر بێت
  /// (شەفتی شەو)، دەچێتە ڕۆژی دواتر.
  @visibleForTesting
  static DateTime? shiftEnd(WorkerShift s, DateTime startedAt) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s.end);
    if (m == null) return null;
    var end = DateTime(startedAt.year, startedAt.month, startedAt.day, int.parse(m[1]!), int.parse(m[2]!));
    if (!end.isAfter(startedAt)) {
      // دەستی پێکرد دوای کۆتایی؟ ئەگەر شەفتی ئەمڕۆ تەواو بووە، تەنها ١ کاتژمێر بەردەوام بێت
      final st = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(s.start);
      final startMin = st == null ? null : int.parse(st[1]!) * 60 + int.parse(st[2]!);
      final endMin = int.parse(m[1]!) * 60 + int.parse(m[2]!);
      end = startMin != null && endMin < startMin ? end.add(const Duration(days: 1)) : startedAt.add(const Duration(hours: 1));
    }
    return end;
  }

  // ── پشکنینی لەناکاو ────────────────────────────────────────────────

  /// [count] کاتی هەڕەمەکی لە نێوان دەستپێک و کۆتایی (١٥ خولەک دوای دەستپێک
  /// و ١٥ خولەک پێش کۆتایی). بێ کاتی کۆتایی: ٦ کاتژمێر.
  @visibleForTesting
  static List<Map<String, dynamic>> planChecks(DateTime start, DateTime? end, int count, Random rnd) {
    var from = start.add(const Duration(minutes: 15));
    var to = (end ?? start.add(const Duration(hours: 6))).subtract(const Duration(minutes: 15));
    if (!to.isAfter(from)) {
      from = start.add(const Duration(minutes: 2));
      to = end ?? start.add(const Duration(hours: 1));
      if (!to.isAfter(from)) return [];
    }
    final span = to.difference(from).inSeconds;
    final times = [for (var i = 0; i < count; i++) from.add(Duration(seconds: rnd.nextInt(span)))]..sort();
    return [
      for (final t in times) {'id': newId(), 'at': t.toIso8601String()},
    ];
  }

  /// کاتی پشکنینێک هاتووە؟ داوای دەکات و ئاگادار دەکاتەوە.
  Future<void> _dueChecks(DateTime now) async {
    for (final c in _checks) {
      if (c['requested'] != null || now.isBefore(DateTime.parse('${c['at']}'))) continue;
      // پشکنینی سێرڤەر (دوو مۆبایل پێکەوە) ماوەی خۆی هەیە (٣ خولەک)
      final window = (c['window'] as num?)?.toInt() ?? _f.randomCheckWindow;
      c['requested'] = now.toIso8601String();
      c['window'] = window;
      await _enqueue('check_request', null, now, extra: {
        'check': c['id'],
        'window': window,
        if (c['reason'] != null) 'reason': c['reason'],
        if (c['still'] != null) 'still': c['still'],
      });
      try {
        await notifier(window);
      } catch (e) {
        debugPrint('⚠️ check notification: $e');
      }
    }
  }

  /// وەڵامی پشکنینی ئێستا بە سێلفی
  Future<bool> answerCheck(String photoPath, {bool? liveness, double? faceScore}) async {
    final c = activeCheck;
    if (c == null || !active) return false;
    final now = ServerClock.now();
    final name = _workerId == null ? null : await _keepPhoto(photoPath, '$_workerId/check_${c['id']}.jpg');
    c['answered'] = true;
    final pos = await _currentPosition(timeout: const Duration(seconds: 15));
    await _enqueue('check_reply', pos, now, extra: {'check': c['id'], 'photo': ?name, 'liveness': ?liveness, 'face': ?faceScore});
    unawaited(flush());
    return true;
  }

  static final _notifications = FlutterLocalNotificationsPlugin();
  static bool _notificationsReady = false;

  static Future<void> _initNotifications() async {
    if (_notificationsReady) return;
    await _notifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_logo'),
        iOS: DarwinInitializationSettings(),
      ),
    );
    _notificationsReady = true;
  }

  static Future<void> _askNotificationPermission() async {
    try {
      await _initNotifications();
      await _notifications
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint('⚠️ notification permission: $e');
    }
  }

  static Future<void> _notify(int windowMinutes) async {
    await _initNotifications();
    await _notifications.show(
      id: 7,
      title: '📸 پشکنینی لەناکاو',
      body: 'لە ماوەی $windowMinutes خولەکدا ئەپەکە بکەرەوە و وێنەیەکی خۆت بگرە',
      notificationDetails: const NotificationDetails(
        android: AndroidNotificationDetails(
          'checks',
          'پشکنینی لەناکاو',
          importance: Importance.max,
          priority: Priority.high,
          playSound: true,
          enableVibration: true,
        ),
        iOS: DarwinNotificationDetails(presentSound: true, interruptionLevel: InterruptionLevel.timeSensitive),
      ),
    );
  }

  // ── شوێن ──────────────────────────────────────────────────────────

  static LocationSettings _settings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        // بۆ ناسینەوەی مۆبایلی وەستاو شوێن هەر ٥ خولەک دەپشکنرێت (ناردن هەر بە ماوەی خۆی)
        intervalDuration: instance._detailedOn
            ? Duration(seconds: _f.detailedSeconds)
            : _f.stationaryCheck && !instance._noStill && interval > const Duration(minutes: 5)
                ? const Duration(minutes: 5)
                : interval,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'لە کاردایت',
          notificationText: 'تا کۆتایی کار ئەپەکە دامەخە',
          notificationChannelName: 'دەوام',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 0,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
        pauseLocationUpdatesAutomatically: false,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high);
  }

  void _startTracking() {
    _stream?.cancel();
    _stream = null;
    // 📍 هەر کاتێک لۆکەیشن کوژایەوە یان هەڵکرایەوە (ئەندرۆید یەکسەر دەیڵێت)
    _gpsStatus?.cancel();
    _gpsStatus = null;
    try {
      _gpsStatus = Geolocator.getServiceStatusStream().listen(
        (_) => unawaited(_checkGps(ServerClock.now())),
        onError: (Object e) => debugPrint('⚠️ gps status: $e'),
      );
    } catch (e) {
      debugPrint('⚠️ gps status: $e');
    }
    // ئەگەر سەرپەرشتیار ناردنی شوێنی کوژاندبێتەوە، تەنها شوێنی دەستپێک و کۆتایی دەنێردرێت
    if (_f.locationTracking) {
      try {
        _stream = Geolocator.getPositionStream(locationSettings: _settings()).listen(
          _onPosition,
          onError: (Object e) => debugPrint('⚠️ location stream: $e'),
        );
      } catch (e) {
        debugPrint('⚠️ location stream: $e');
      }
    }
    // پشتگیری: هەر خولەکێک دەپشکنێت ئایا کاتی شوێنی نوێیە، کاتی کۆتایی شەفتە،
    // یان شتێک لە ڕیزدا ماوە بۆ ناردن.
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => _tick());
    _stillHere();
  }

  Future<void> _tick() async {
    if (!active) return;
    _stillHere();
    final now = ServerClock.now();
    if (_autoEndAt != null && now.isAfter(_autoEndAt!)) {
      await stop(auto: true);
      return;
    }
    await _dueChecks(now);
    await _checkGps(now);
    // بۆ مۆبایلی وەستاو: ئەگەر ٥ خولەکە هیچ شوێنێک نەهاتووە، ڕاستەوخۆ بپرسە
    Position? asked;
    if (_f.stationaryCheck && !_noStill && _gpsOffSince == null &&
        (_lastFixAt == null || now.difference(_lastFixAt!) >= const Duration(minutes: 5))) {
      asked = await _currentPosition(timeout: const Duration(seconds: 15));
      if (asked != null) {
        _lastFixAt = now;
        await _trackStill(asked.latitude, asked.longitude, asked.accuracy, now);
      }
    }
    if (!active) return; // لەم چەند چرکەیەدا کارەکە تەواو کرا
    final last = _lastPointAt ?? _startedAt!;
    if (_f.locationTracking && !_improving && now.difference(last) >= interval + const Duration(minutes: 1)) {
      // stream نەیگەیاندووە؛ ڕاستەوخۆ بپرسە
      final pos = asked ?? await _currentPosition();
      if (pos != null) {
        _needFix = true;              // کاتەکەی هاتووە؛ با یەکسەر تۆمار بێت
        _onPosition(pos, best: true);
      }
    }
    await _answerLocates(now);
    await _remoteChecks(now);
    if (_queue.isNotEmpty || _photos.isNotEmpty) unawaited(flush());
    if (_hasTrail && (_trailSentAt == null || now.difference(_trailSentAt!) >= const Duration(minutes: 5))) {
      unawaited(_uploadTrail());
    }
  }

  /// 🛣 خاڵێکی ڕێڕەوی ورد: تەنها شوێنی ڕوون و ڕاستەقینە؛ ئەگەر نەجووڵابوو تەنها هەر ٣ خولەک جارێک
  void _addTrail(Position pos, DateTime now) {
    if (!active || !_detailedOn || pos.isMocked || pos.accuracy > 50 || _afterWork(now)) return;
    if (_trailSession != _session) _newTrail();
    final sec = now.millisecondsSinceEpoch ~/ 1000;
    if (_trail.isNotEmpty) {
      final last = _trail.last;
      final moved = StillDetector.distanceMeters(last[1].toDouble(), last[2].toDouble(), pos.latitude, pos.longitude);
      if (moved < 15 && sec - last[0] < 180) return;
    }
    _trail.add([sec, double.parse(pos.latitude.toStringAsFixed(6)), double.parse(pos.longitude.toStringAsFixed(6)), pos.accuracy.round()]);
    if (_trail.length >= 40) unawaited(_uploadTrail());
  }

  /// دەوامی نوێ: ڕێڕەوی پێشوو کە هێشتا نەنێردراوە ون نابێت
  void _newTrail() {
    if (_trail.isNotEmpty && _trailSession != null) _oldTrails.add({'s': _trailSession, 'p': _trail});
    _trail = [];
    _trailSession = _session;
  }

  bool _uploadingTrail = false;

  Future<void> _uploadTrail() async {
    if (_uploadingTrail || !_hasTrail) return;
    _uploadingTrail = true;
    try {
      while (_oldTrails.isNotEmpty) {
        final t = _oldTrails.first;
        if (!await _sendTrail(t['s'] as String, t['p'] as List<List<num>>)) break;
        _oldTrails.removeAt(0);
        await _save();
      }
      if (_trailSession != null) await _sendTrail(_trailSession!, _trail);
    } catch (e) {
      debugPrint('📴 trail kept (${_trail.length}): $e');
    } finally {
      _uploadingTrail = false;
    }
  }

  /// هەموو خاڵەکانی دەوامێک، بەش بەش (دوای ڕۆژێک بێ ئینتەرنێت سەدان خاڵن). true = هەمووی گەیشت.
  Future<bool> _sendTrail(String session, List<List<num>> points) async {
    // سێرڤەر خاڵی دەوامێک کە هێشتا نایناسێت فڕێ دەدات: سەرەتا «start» دەبێت بگات
    if (_queue.any((e) => e['session'] == session && e['kind'] == 'start')) return false;
    while (points.isNotEmpty) {
      final batch = points.take(300).toList();
      if (await trailPoster(session, batch) < 0) return false;
      points.removeRange(0, batch.length);
      _trailSentAt = ServerClock.now();
      await _save();
    }
    return true;
  }

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<int> Function(String session, List<List<num>> points) trailPoster = _postTrail;

  static Future<int> _postTrail(String session, List<List<num>> points) async =>
      (await Supabase.instance.client.rpc('post_track',
              params: {'p_session': session, 'p_points': points, 'p_device': await DeviceId.get()}) as num)
          .toInt();

  /// 👥 پشکنینی سێرڤەر: مۆبایلەکەت و مۆبایلێکی تر ماوەیەک پێکەوە بوون ← هەردووکیان لە هەمان کاتدا سێلفی
  Future<void> _remoteChecks(DateTime now) async {
    if (!active || _afterWork(now)) return;
    try {
      final rows = await Supabase.instance.client.rpc('my_remote_checks') as List;
      var added = false;
      for (final r in rows) {
        final m = Map<String, dynamic>.from(r as Map);
        final id = '${m['id']}';
        if (_checks.any((c) => c['id'] == id)) continue;
        _checks.add({'id': id, 'at': now.toIso8601String(), 'reason': 'together', 'window': m['window_minutes'] ?? 3});
        added = true;
      }
      if (!added) return;
      await _dueChecks(now);
      await _save();
      notifyListeners();
      unawaited(flush());
    } catch (e) {
      debugPrint('📴 remote checks: $e');
    }
  }

  /// 📍 «ئێستا لە کوێیە؟»: سەرپەرشتیار/چاودێر داوای کردووە ← شوێنی ئێستا (تەنها شوێنی تازە)
  Future<void> _answerLocates(DateTime now) async {
    if (!active || _afterWork(now)) return;
    try {
      final rows = await Supabase.instance.client.rpc('my_locate_requests') as List;
      final ids = [for (final r in rows) (r as num).toInt()].where((id) => !_answeredLocates.contains(id)).toList();
      if (ids.isEmpty) return;
      final pos = await _currentPosition(timeout: const Duration(seconds: 20));
      if (pos == null) return; // لۆکەیشن کوژاوەیە ← وەڵام نادرێتەوە (سەرپەرشتیار دەیبینێت)
      for (final id in ids) {
        _answeredLocates.add(id);
        await _enqueue('locate', pos, ServerClock.now(), extra: {'request': id});
      }
      unawaited(flush());
    } catch (e) {
      debugPrint('📴 locate requests: $e');
    }
  }

  /// [best]: مۆبایلەکە ڕاستەوخۆ پرسیاری لێ کراوە و لەمە وردتری نییە
  void _onPosition(Position pos, {bool best = false}) {
    if (!active) return;
    final now = ServerClock.now();
    _lastFixAt = now;
    unawaited(_trackStill(pos.latitude, pos.longitude, pos.accuracy, now));
    // ئەگەر لە کاتی دەستپێکردن GPS ئامادە نەبوو، یەکەم شوێن یەکسەر دەنێردرێت
    final due = _f.locationTracking && !_improving &&
        (_needFix || now.difference(_lastPointAt ?? _startedAt!) >= interval - const Duration(minutes: 1));
    // شوێنی تاوەر یان Wi-Fi وەک شوێنی کەسەکە نانێردرێت پێش ئەوەی GPS تاقی بکرێتەوە
    // (GPSی ساختە وەک خۆی دەنێردرێت، تا نیشانە بکرێت)
    final improve = due && !best && !pos.isMocked && pos.accuracy > clearFix;
    if (!improve) _addTrail(pos, now);
    if (!_f.locationTracking) return;
    // دوای کاتی کار هیچ شوێنێک نانێردرێت
    if (_afterWork(now)) {
      unawaited(stop(auto: true));
      return;
    }
    if (!due) return;
    _needFix = false;
    if (improve) {
      unawaited(_sendImproved(pos, now));
      return;
    }
    _enqueue('track', pos, now).then((_) => flush());
  }

  Future<void> _sendImproved(Position first, DateTime at) async {
    _improving = true;
    try {
      final session = _session;
      // کەس چاوەڕێ ناکات: GPS نیو خولەکی پێ دەدرێت
      const time = Duration(seconds: 30);
      final next = await _currentPosition(timeout: time, gpsTime: time);
      if (!active || _session != session) return;
      final best = next != null && !next.isMocked && next.accuracy < first.accuracy ? next : first;
      _addTrail(best, ServerClock.now());
      await _enqueue('track', best, at);
      unawaited(flush());
    } finally {
      _improving = false;
    }
  }

  static Future<Position?> _currentPosition({Duration timeout = const Duration(seconds: 25), Duration? gpsTime}) async {
    try {
      return await currentFix(timeout: timeout, gpsTime: gpsTime);
    } catch (e) {
      debugPrint('⚠️ current position: $e');
      // دوایین شوێنی ناسراو تەنها ئەگەر تازە بێت (٢ خولەک)؛ شوێنی کۆن هەرگیز وەک شوێنی ئێستا نانێردرێت
      try {
        final last = await Geolocator.getLastKnownPosition();
        if (last != null && isFresh(last.timestamp, DateTime.now())) return last;
      } catch (_) {}
      return null;
    }
  }

  /// 🧍 ئەگەر مۆبایل [Features.stationaryMinutes] خولەک لە یەک شوێن (٦٠ مەتر) وەستا، یەکسەر پشکنینێک
  Future<void> _trackStill(double lat, double lng, double accuracy, DateTime now) async {
    if (!active || !_f.stationaryCheck || _noStill || _afterWork(now)) return;
    final minutes = _still.feed(lat, lng, accuracy, now, Duration(minutes: _f.stationaryMinutes),
        busy: activeCheck != null);
    if (minutes == null) return;
    _checks.add({'id': newId(), 'at': now.toIso8601String(), 'reason': 'stationary', 'still': minutes});
    await _dueChecks(now);
    await _save();
    notifyListeners();
    unawaited(flush());
  }

  /// ئایا شوێنەکە تازەیە؟ (کەمتر لە ٢ خولەک)
  @visibleForTesting
  static bool isFresh(DateTime positionTime, DateTime now) => now.difference(positionTime).abs() < const Duration(minutes: 2);

  /// لۆکەیشن هەڵکراوە و ڕێگەی پێدراوە؟
  static Future<bool> _gpsOn() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) return false;
      final p = await Geolocator.checkPermission();
      return p == LocationPermission.always || p == LocationPermission.whileInUse;
    } catch (_) {
      return true; // نەزانراو: ئاگاداری هەڵە مەدە
    }
  }

  /// 📍 ئەگەر کرێکار لە کاتی کاردا لۆکەیشن بکوژێنێتەوە: بۆ سێرڤەر دەنێردرێت و کرێکار ئاگادار دەکرێتەوە
  Future<void> _checkGps(DateTime now) async {
    if (!active || _afterWork(now)) return;
    final on = await _gpsOn();
    if (on) await _checkPrecise();
    if (!on) {
      if (_gpsOffSince == null) {
        _gpsOffSince = now;
        await _enqueue('gps_off', null, now);
        unawaited(flush());
      }
      // هەر ٥ خولەک جارێک بیری دەخرێتەوە
      if (!_quiet && (_gpsWarnedAt == null || now.difference(_gpsWarnedAt!) >= const Duration(minutes: 5))) {
        _gpsWarnedAt = now;
        unawaited(gpsNotifier());
      }
      notifyListeners();
    } else if (_gpsOffSince != null) {
      _gpsOffSince = null;
      _gpsWarnedAt = null;
      _needFix = true; // یەکسەر شوێنی نوێ
      await _enqueue('gps_on', null, now);
      unawaited(_cancelGpsNotice());
      final pos = await _currentPosition();
      if (pos != null) _onPosition(pos, best: true);
      unawaited(flush());
      notifyListeners();
    }
  }

  /// 🎯 «نزیکەیی» یان «ورد»؟ کرێکار لە شاشەکەی دەیبینێت، و کە چاکی کرد یەکسەر شوێنی ورد دەنێردرێت
  Future<void> _checkPrecise() async {
    final rough = await PreciseLocation.isApproximate();
    if (rough == _approximate) return;
    _approximate = rough;
    notifyListeners();
    if (rough || !active) return;
    // داواکارییە کۆنەکە بە مۆڵەتی «نزیکەیی» کراوە؛ دەبێت لە نوێوە داوا بکرێت
    _startTracking();
    _needFix = true;
    final pos = await _currentPosition();
    if (pos != null) _onPosition(pos, best: true);
  }

  /// گەڕانەوە بۆ ئەپ (بۆ نموونە لە ڕێکخستنەکانی مۆبایل): یەکسەر بپشکنە، چاوەڕێی خولەکەکە مەکە
  Future<void> recheckLocation() => _checkGps(ServerClock.now());

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<void> Function() gpsNotifier = _notifyGpsOff;

  static Future<void> _notifyGpsOff() async {
    try {
      await _initNotifications();
      await _notifications.show(
        id: 8,
        title: '📍 لۆکەیشن کوژاوەیە',
        body: 'تۆ لە کاتی کاردایت — لۆکەیشنی مۆبایلەکەت هەڵبکەرەوە. کاتی کوژاوەبوون بۆ بەڕێوەبەر دەردەکەوێت.',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('gps', 'لۆکەیشن', importance: Importance.max, priority: Priority.high),
          iOS: DarwinNotificationDetails(presentSound: true),
        ),
      );
    } catch (e) {
      debugPrint('⚠️ gps notice: $e');
    }
  }

  static Future<void> _cancelGpsNotice() async {
    try {
      await _notifications.cancel(id: 8);
    } catch (_) {}
  }

  /// 🔋 ڕێژەی باتری (٠–١٠٠) یان null؛ بۆ تاقیکردنەوە دەگۆڕدرێت
  static Future<int?> Function() batteryReader = _readBattery;

  static Future<int?> _readBattery() async {
    try {
      final v = await Battery().batteryLevel.timeout(const Duration(seconds: 2));
      return v >= 0 && v <= 100 ? v : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _enqueue(String kind, Position? pos, DateTime at, {Map<String, dynamic>? extra}) async {
    final session = _session;
    if (session == null) return;
    // 🔋 باتری لەگەڵ هەموو ڕووداوێک (دەستپێک، شوێن، کوژاندنەوەی لۆکەیشن، کۆتایی) —
    // سەرپەرشتیار دەبینێت کاتێک لۆکەیشن کوژایەوە یان ئینتەرنێت پچڕا باتری چەند بوو
    final bat = await batteryReader();
    if (_session != session) return; // لەم ماوەیەدا دەوامەکە تەواو بوو
    // پاراستنی کۆتایی: دوای کاتی کار هەرگیز شوێن هەڵناگیرێت
    if (_afterWork(at)) {
      if (kind != 'end') return;
      pos = null;
    }
    _queue.add({
      ...?extra,
      'id': newId(),
      'session': session,
      'kind': kind,
      'shift': _shift,
      'at': at.toUtc().toIso8601String(),
      // ئایا کاتەکە لە کاتژمێری سێرڤەرەوە هاتووە (نەک کاتی مۆبایل)
      'trusted': ServerClock.trusted,
      'bat': ?bat,
      if (kind == 'start' && _photo != null) 'photo': _photo,
      if (kind == 'start' && _liveness != null) 'liveness': _liveness,
      if (pos != null) ...{
        'lat': pos.latitude,
        'lng': pos.longitude,
        'acc': double.parse(pos.accuracy.toStringAsFixed(1)),
        // GPSی ساختە: هەر تۆمار دەکرێت بەڵام بۆ سەرپەرشتیار نیشانە دەکرێت
        if (pos.isMocked) 'mock': true,
      },
    });
    if (pos != null || kind == 'start' || kind == 'end') _lastPointAt = at;
    notifyListeners();
    await _save();
  }

  // ── ناردن ─────────────────────────────────────────────────────────

  /// سێلفییەکە دەگوازرێتەوە بۆ بوخچەی ئەپ تا دوای داخستنی ئەپیش بمێنێت
  Future<String> _keepPhoto(String src, String name) async {
    var path = src;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final dest = File('${dir.path}/selfie_${name.replaceAll('/', '_')}');
      await File(src).copy(dest.path);
      path = dest.path;
    } catch (e) {
      debugPrint('⚠️ keep selfie: $e');
    }
    _photos.add({'name': name, 'path': path});
    await _save();
    return name;
  }

  Future<void> _uploadPhotos() async {
    while (_photos.isNotEmpty) {
      final ph = _photos.first;
      await uploader('${ph['name']}', '${ph['path']}');
      await _lateFace(ph);
      _photos.removeAt(0);
      try {
        await File('${ph['path']}').delete();
      } catch (_) {}
      await _save();
      notifyListeners();
    }
  }

  /// 🤖 بەراوردی درەنگ: لە کاتی گرتنی سێلفیدا وێنەی سەرەکی لەسەر مۆبایل نەبوو و ئینتەرنێتیش نەبوو؛
  /// ئێستا ئینتەرنێت هەیە و وێنەکە هێشتا لێرەیە.
  static Future<double?> Function(String photoPath)? lateFaceScore;

  Future<void> _lateFace(Map<String, dynamic> ph) async {
    final compare = lateFaceScore;
    if (compare == null) return;
    for (final e in [..._queue]) {
      if (e['photo'] != ph['name'] || e['face'] != null) continue;
      try {
        final s = await compare('${ph['path']}');
        if (s != null) e['face'] = s;
      } catch (e) {
        debugPrint('⚠️ late face score: $e');
      }
    }
  }

  static Future<void> _upload(String name, String path) async {
    final file = File(path);
    if (!await file.exists()) return; // سڕاوەتەوە؛ هیچ ناکرێت
    try {
      await Supabase.instance.client.storage
          .from('selfies')
          .uploadBinary(name, await shrinkSelfie(await file.readAsBytes()),
              fileOptions: const FileOptions(contentType: 'image/jpeg'));
    } on StorageException catch (e) {
      // پێشتر بار کراوە (وەڵامەکە نەگەیشتبوو)
      if (e.statusCode == '409' || e.message.toLowerCase().contains('exist')) return;
      rethrow;
    }
  }

  /// هەموو ئەوەی لە ڕیزدایە دەنێرێت. بێ ئینتەرنێت هیچ ون نابێت.
  Future<void> flush() async {
    if (_flushing) return;
    if (_queue.isEmpty && _photos.isEmpty) {
      if (!active && _hasTrail) await _uploadTrail();
      _stopIfDone();
      return;
    }
    _flushing = true;
    try {
      try {
        await _uploadPhotos();
      } catch (e) {
        debugPrint('📴 selfie upload postponed: $e');
      }
      while (_queue.isNotEmpty) {
        final batch = _queue.take(100).toList();
        final r = await poster(batch);
        if (r.n < 0) {
          debugPrint('⚠️ post_events refused (${r.n})');
          if (_blocked != r.n) {
            _blocked = r.n;
            notifyListeners();
          }
          break;
        }
        _blocked = 0;
        final ids = {for (final e in batch) e['id']};
        _queue.removeWhere((e) => ids.contains(e['id']));
        _noteSkipped(batch, r.skipped);
        _lastSentAt = ServerClock.now();
        unawaited(ServerClock.sync(force: false));
        await _save();
        notifyListeners();
      }
      await _settleRefused();
      // دەوامەکە گەیشت: ئێستا ڕێڕەوەکەی
      if (_hasTrail && (!active || _oldTrails.isNotEmpty)) await _uploadTrail();
      _stopIfDone();
    } catch (e) {
      debugPrint('📴 offline, ${_queue.length} events kept: $e');
    } finally {
      _flushing = false;
    }
  }

  void _stopIfDone() {
    if (active || _waiting) return;
    _timer?.cancel();
    _timer = null;
  }

  /// بۆ تاقیکردنەوە دەگۆڕدرێت
  @visibleForTesting
  static Future<Object?> Function(String name, Map<String, dynamic> params) rpc =
      (name, params) => Supabase.instance.client.rpc(name, params: params);

  static Future<DutyPosted> _post(List<Map<String, dynamic>> events) async {
    final device = await DeviceId.get();
    try {
      final r = await rpc('post_events_detail', {'p_events': events, 'p_device': device}) as Map;
      return DutyPosted((r['n'] as num).toInt(),
          [for (final s in (r['skipped'] as List? ?? const [])) Map<String, dynamic>.from(s as Map)]);
    } on PostgrestException catch (e) {
      if (e.code != 'PGRST202') rethrow;
      // سێرڤەری کۆن: تەنها ژمارەکە. هەوڵی GPSی ساختە لێی تێناگات و دەیکردە دەوام، بۆیە نانێردرێت
      final known = [for (final e in events) if (e['kind'] != 'mock') e];
      if (known.isEmpty) return const DutyPosted(0);
      return DutyPosted((await rpc('post_events', {'p_events': known, 'p_device': device}) as num).toInt());
    }
  }

  /// UUID v4
  static String newId() {
    final r = Random.secure();
    final b = List<int>.generate(16, (_) => r.nextInt(256));
    b[6] = (b[6] & 0x0f) | 0x40;
    b[8] = (b[8] & 0x3f) | 0x80;
    final h = b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
    return '${h.substring(0, 8)}-${h.substring(8, 12)}-${h.substring(12, 16)}-${h.substring(16, 20)}-${h.substring(20)}';
  }

  /// بۆ تاقیکردنەوە: دۆخەکە پاک دەکاتەوە
  @visibleForTesting
  Future<void> resetForTest() async {
    await _stream?.cancel();
    _stream = null;
    _timer?.cancel();
    _timer = null;
    _session = _shift = null;
    _startedAt = _autoEndAt = _lastPointAt = _lastSentAt = null;
    _gpsOffSince = _gpsWarnedAt = null;
    _approximate = _needFix = false;
    _trail = [];
    _oldTrails = [];
    _trailSession = null;
    _still.reset();
    _lastFixAt = null;
    await _gpsStatus?.cancel();
    _gpsStatus = null;
    _queue = [];
    _photos = [];
    _photo = null;
    _liveness = null;
    _quiet = false;
    _checks = [];
    _workerId = null;
    _restored = _loaded = false;
    _refusedStarts.clear();
    _refusal = null;
    _blocked = 0;
    _done = '';
    _awaySetAt = null;
  }

  /// بۆ تاقیکردنەوە: ڕووداوێک بێ GPS زیاد دەکات
  @visibleForTesting
  Future<void> debugStartWithoutGps(String shift, {String? photoPath, int? workerId, List<Map<String, dynamic>>? checks}) async {
    _session = newId();
    _workerId = workerId;
    _checks = checks ?? [];
    _photo = photoPath != null && workerId != null ? await _keepPhoto(photoPath, '$workerId/$_session.jpg') : null;
    _shift = shift;
    _startedAt = ServerClock.now();
    await _enqueue('start', null, _startedAt!);
    await flush();
  }

  /// بۆ تاقیکردنەوە: خاڵێکی ڕێڕەوی ورد
  @visibleForTesting
  void debugTrail(int unix, double lat, double lng) {
    if (_trailSession != _session) _newTrail();
    _trail.add([unix, lat, lng, 5]);
  }

  /// بۆ تاقیکردنەوە: ڕێڕەوە نەنێردراوەکان (ژمارەی خاڵ)
  @visibleForTesting
  int get debugTrailPoints => _trail.length + _oldTrails.fold(0, (n, t) => n + (t['p'] as List).length);

  /// بۆ تاقیکردنەوە: کاتژمێری خولەکێک
  @visibleForTesting
  Future<void> debugTick(DateTime now) => _dueChecks(now);

  /// بۆ تاقیکردنەوە: ڕووداوێک بێ شوێن
  @visibleForTesting
  Future<void> debugEvent(String kind) => _enqueue(kind, null, ServerClock.now());

  /// بۆ تاقیکردنەوە: خولەکێکی تەواوی کار
  @visibleForTesting
  Future<void> debugMinute() => _tick();
}

/// 🧍 ناسینەوەی مۆبایلی وەستاو: ئەگەر هەموو شوێنەکان بۆ ماوەی [limit] لە بازنەیەکی ٦٠ مەتریدا بن
class StillDetector {
  /// ئەگەر شوێنی نوێ لە [radius] مەتر دوورتر بێت، مۆبایلەکە جووڵاوە
  static const radius = 60.0;

  double? _lat;
  double? _lng;
  DateTime? _since;

  void reset() {
    _lat = _lng = null;
    _since = null;
  }

  /// → ژمارەی خولەکەکانی وەستان ئەگەر کاتی پشکنینە، ئەگەرنا null.
  /// دوای پشکنین دووبارە دەست پێ دەکاتەوە (ئەگەر هێشتا وەستاو بوو، دوای [limit] ـی تر).
  /// [busy]: پشکنینێکی تر هێشتا چاوەڕوانە.
  int? feed(double lat, double lng, double accuracy, DateTime now, Duration limit, {bool busy = false}) {
    if (accuracy > 100) return null; // شوێنی ناڕوون
    if (_lat == null || distanceMeters(_lat!, _lng!, lat, lng) > radius) {
      _lat = lat;
      _lng = lng;
      _since = now;
      return null;
    }
    final still = now.difference(_since!);
    if (still < limit || busy) return null;
    _since = now;
    return still.inMinutes;
  }

  /// دووری نێوان دوو شوێن بە مەتر (بۆ ماوەی کورت بەسە)
  static double distanceMeters(double lat1, double lng1, double lat2, double lng2) {
    const m = 111320.0;
    final dy = (lat2 - lat1) * m;
    final dx = (lng2 - lng1) * m * cos((lat1 + lat2) / 2 * pi / 180);
    return sqrt(dx * dx + dy * dy);
  }
}
