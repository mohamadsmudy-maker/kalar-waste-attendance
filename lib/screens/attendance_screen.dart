// lib/screens/attendance_screen.dart
//
// 🧹 ئامادەنەبوونی ڕۆژانەی کرێکاران — شاشەی چاودێر.
//
// چاودێر تیم و شەفت هەڵدەبژێرێت، تەنها لەسەر ناوی ئەوانەی ئامادەنەبوون دەدات و
// دەینێرێت؛ هەموو ئەوانی تر «ئامادە» تۆمار دەکرێن. شەفتی بەیانیان دوای
// کاتی دیاریکراو (٥:٣٠) لە سێرڤەرەوە دادەخرێت. سەرپەرشتیار ([adminMode]) هەر
// ڕۆژێک و هەر کاتێک دەتوانێت ڕاستی بکاتەوە.
//
// 🔁 جێگرەوە: ئەگەر کرێکارێک نەهات (بۆ نموونە لە سەیارەی کابیسە)، چاودێر
// کرێکارێکی تیمێکی تر بۆ ئەو ڕۆژە/شەفتە دەهێنێتە لیستەکەی. لە لیستی تیمی
// خۆیدا خۆڵەمێشی دەبێت و ئامادەنەبوون هەژمار ناکرێت.
//

import 'admin/announcements_screen.dart';
import 'admin/leaves_tab.dart';
import 'admin/quick_search.dart' show quickMatches;
import '../services/receipt_service.dart';
import 'receipts_screen.dart';
import 'settings_screen.dart';
import 'help_screen.dart';
import 'vehicle_swap_screen.dart';
import 'store/store_lots_screen.dart';

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show SystemNavigator;
import 'package:geolocator/geolocator.dart';

import '../services/attendance_point_service.dart';
import '../services/attendance_service.dart';
import '../services/attendance_pdf_service.dart';
import '../services/features.dart';
import '../services/start_for.dart';
import '../services/supervisor_reminders.dart';
import 'attendance_requests_screen.dart';
import 'action_sheet.dart';
import 'remove_request_sheet.dart';
import 'start_flow.dart';
import 'store/store_screen.dart';
import 'workshop/workshop_screen.dart';
import '../services/store_service.dart';
import '../services/push_service.dart';
import '../services/worker_notices.dart';
import '../services/workshop_service.dart';
import 'attendance_points_screen.dart' show ensureInsideAttendancePoint;
import 'attendance_widgets.dart';
import 'supervisor_home.dart';
import 'worker/month_card.dart' show HomeMonthCard;
import 'worker/worker_home.dart' show DutyPanel, FaceRefGate, MyAccountScreen;
import 'worker_month_screen.dart';
import 'worker_profile_screen.dart';
import '../services/duty_review.dart';
import '../services/duty_service.dart';
import '../services/offline_cache.dart';
import '../services/outbox.dart';
import '../services/server_clock.dart';
import '../theme.dart';
import '../widgets/pro_frame.dart';
import '../widgets/identity_qr.dart';
import '../widgets/att_alert.dart';
import '../widgets/app_sheet.dart';
import '../widgets/app_window.dart';
import '../widgets/min_box.dart';
import '../widgets/announcement_bar.dart';
import '../widgets/app_drawer.dart';
import '../widgets/home_kit.dart';
import '../widgets/push_off_hint.dart';
import '../widgets/pro_ui.dart' show ProTag;
import '../widgets/refresh_bus.dart';
import 'staff_complaint_screen.dart';

class AttendanceScreen extends StatefulWidget {
  const AttendanceScreen({
    super.key,
    this.team,
    this.date,
    this.shift,
    this.adminMode = false,
    this.staffId,
    this.me,
    this.testData,
    this.availableLoader,
    this.testRestDay,
    this.testStatus,
    this.home = false,
  });

  /// پەڕەی سەرەکیی چاودێر: لۆگۆ و کورتەکان؛ لیستەکە بە «لیستەکە بکەرەوە» دەکرێتەوە
  final bool home;

  /// بۆ تاقیکردنەوە: ئەمڕۆ پشووە؟
  final String? testRestDay;

  /// تەنها بۆ تاقیکردنەوە: دۆخی ناردنی ئەمڕۆ
  final AttStatus? testStatus;

  /// بۆ تاقیکردنەوە: کرێکارە بەردەستەکان بۆ جێگرەوە
  final Future<List<AvailableWorker>> Function(String team, String shift)?
  availableLoader;

  /// بۆ تاقیکردنەوە: تیم، شەفت و لیست لەبری Supabase
  final (List<AttTeam>, List<AttShift>, List<AttRosterEntry>)? testData;

  /// پرۆفایلی ستافی چاودێر (بۆ دوگمەی «پرۆفایلەکەم»)
  final int? staffId;

  /// چاودێری چووەژوورەوە (بۆ دوگمەی کار و ناردنی شوێنی خۆی)
  final AppUser? me;

  /// ئەگەر null بێت، تیمەکانی بەکارهێنەر بار دەکرێن
  final AttTeam? team;

  /// تەنها سەرپەرشتیار: ڕۆژێکی تر جگە لە ئەمڕۆ
  final DateTime? date;
  final String? shift;
  final bool adminMode;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> with RefreshOn {
  /// بۆ نوێکردنەوەی ئاگاداریی «گۆڕینی ئۆتۆمبێل»
  int _swapTick = 0;

  /// لە پەڕەی سەرەکییەوە لیستەکە کراوەتەوە. هەمان شاشەیە: نیشانە نەنێردراوەکان و نوێکردنەوەی خۆکار دەمێننەوە
  bool _listOpen = false;
  bool get _atHome => widget.home && !_listOpen;
  List<AttTeam>? _teams;
  List<AttShift> _shifts = const [];
  AttTeam? _team;
  String? _shift;

  List<AttRosterEntry>? _roster;
  AttStatus? _status;
  final Set<int> _absent = {};

  /// ⏰ ئەوانەی ئەپەکە نیشانەی کردوون (لە کاتی خۆیاندا دەستیان پێ نەکرد)، نەک چاودێر
  final Set<int> _byRule = {};

  /// ئەوانەی چاودێر خۆی بڕیاری لەسەر داون: یاساکە چیتر دەستیان لێ نادات
  final Set<int> _touched = {};

  /// 📌 لە ناو فلتەرێکدا نیشانە کران: لە شوێنی خۆیان دەمێننەوە تا فلتەرەکە دەگۆڕێت. ئەگەر یەکسەر لاچن،
  /// ناوی دواتر دێتە ژێر پەنجەکە و لێدانی دووەم کەسێکی تر نیشانە دەکات
  final Set<int> _held = {};

  /// ✏️ ئەوانەی داوای چاککردنیان بۆ نێردراوە و چاوەڕێی سەرپەرشتیارن
  final Set<int> _asked = {};

  /// 📴 لیستی ئەمڕۆ نێردراوە بەڵام چاوەڕێی ئینتەرنێتە
  PendingSubmission? _queued;

  /// گەڕانی خێرا: دوای نیشانەکردن پاک دەبێتەوە بۆ ناوی دواتر
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _scroll = ScrollController();

  /// شوێنی لیستەکە پێش دەستپێکردنی گەڕان
  double _beforeSearch = 0;

  /// 🔎 گەڕان لە هەر شوێنێکی لیستەکەوە دەست پێ بکات، ئەنجامەکان لە یەکەمەوە دیارن؛
  /// کە پاک کرایەوە، لیستەکە دەگەڕێتەوە هەمان ئەو ناوەی پێشتر لێی بوو
  void _setQuery(String v) {
    final was = _query.trim().isNotEmpty, now = v.trim().isNotEmpty;
    setState(() => _query = v);
    if (!_scroll.hasClients || !(was || now)) return;
    if (!was) _beforeSearch = _scroll.offset;
    // correctPixels: لیستەکە لە هەمان فرەیمدا درێژ دەبێتەوە، بۆیە jumpTo هێشتا سنوورە کۆنەکەی دەبینی
    now ? _scroll.jumpTo(0) : _scroll.position.correctPixels(_beforeSearch);
  }

  void _clearSearch() {
    _search.clear();
    _setQuery('');
  }

  /// ئەم ڕۆژە پشووە؟ («هەینی» یان ناوی پشوو) — نەهاتن تیایدا ئامادەنەبوون نییە
  String? _restDay;

  /// ئەگەر کارکردن لە پشوودا ئیزافی بێت، لیستەکە پێچەوانە دەبێتەوە: هەمووان «نەهاتوو» ن تا لەسەر ناویان بدرێت
  bool get _invert => _restDay != null && _features.restDayOvertime && !_fridayWork;

  /// 🕌 هەینییە و ئەم تیمە کار دەکات (ناوبازاڕ): لیستێکی ئاسایی، و هەر کەسێک ئامادە بێت یەک ئیزافی وەردەگرێت
  bool get _fridayWork => _team?.fridayWork(widget.date ?? _status?.date ?? ServerClock.now()) ?? false;

  /// بەبێ بڕیاری چاودێر: ئەوانەی ئامادەنەبوون تۆمارکراون یان لە کاتی خۆیاندا دەستیان پێ نەکرد؛
  /// لە ڕۆژی پشوودا هەموو ئەوانەی هێشتا تۆمار نەکراون
  bool _absentAtFirst(AttRosterEntry r) =>
      !r.onLeave && !r.isLent && (r.present == false || (_invert && r.present == null) || _ruleAbsent(r));

  /// نیشانەکان گۆڕاون و هێشتا نەنێردراون
  bool _dirty = false;
  bool _loading = false;
  bool _sending = false;

  /// 🔁 جێگرەوەیەک دادەنرێت یان لادەبرێت (ئینتەرنێتی خاو): تا وەڵامەکە دێت، تیم و شەفت ناگۆڕدرێت
  bool _moving = false;

  /// پەنجەرەیەک کراوەتەوە: نوێکردنەوەی خۆکار ڕادەگیرێت
  bool _modalOpen = false;

  /// 📦 ئەم چاودێرە بەرپرسی مەخزەنە
  bool _storeKeeper = false;
  bool _workshop = false;
  String? _error;
  String _query = '';

  /// 🚚 کرێکار / شۆفێر (null = هەمووان)
  String? _job;

  /// فلتەری لیست (null = هەمووان). قۆناغی ٢: بەپێی دوگمەی کاری ئەپ؛ قۆناغی ١: بەپێی نیشانەی چاودێر
  Object? _filter;

  /// قۆناغی ٢: کرێکاران خۆیان دوگمەی کار دادەگرن؛ قۆناغی ١: تەنها نیشانەی چاودێر
  bool get _phase2 =>
      _features.selfAttendance || (_team?.selfAttendance ?? false);

  /// 📱 قۆناغی ٢: ئەوەی دەتوانێت، خۆی دەست پێ دەکات (دوگمەی کار)؛ هەموو کەسی تر لە لیستی چاودێردایە
  bool get _autoMode =>
      _phase2 &&
      (_features.phoneAutoAttendance || (_team?.phoneAuto ?? false)) &&
      _team?.key != 'supervisors';
  bool _auto(AttRosterEntry w) => _autoMode && w.hasPhone && !w.onLeave;

  /// ⏰ ئەپەکەی ئامادەیە و کاتەکەی سنووری هەیە، بەڵام هێشتا دەستی پێ نەکردووە.
  /// (بۆ کەسێکی بێ مۆبایل ئەپەکە هیچ نازانێت: ئەو تەنها بە نیشانەی چاودێرە)
  bool _notStarted(AttRosterEntry w) =>
      _phase2 &&
      !_pastDay &&
      !w.onLeave &&
      !w.isLent &&
      w.phoneState == 'ready' &&
      w.startedAt == null &&
      w.startUntil != null;

  /// تیمێک کە بە لیستی چاودێرە: لە کاتی خۆیدا دەستی پێ نەکرد، بۆیە لە پێشەوە وەک ئامادەنەبوو نیشانە کراوە.
  /// (لە تیمی خۆکاردا سێرڤەر خۆی دەینووسێت)
  bool _ruleAbsent(AttRosterEntry w) =>
      !_autoMode && w.present == null && _notStarted(w) && w.startClosed(ServerClock.now());

  /// هێشتا کاتی هەیە دەست پێ بکات
  bool _hasTime(AttRosterEntry w) => _notStarted(w) && !w.startClosed(ServerClock.now());

  /// ⏰ دوا کاتی دەستپێکردنی ئەم شەفتە: ئەوەی زۆربەی ناوەکان هەیانە (جێگرەوە لەوانەیە کاتی خۆی هەبێت)
  DateTime? _limit(Iterable<AttRosterEntry> list) {
    if (_pastDay) return null;
    final n = <DateTime, int>{};
    for (final r in list) {
      if (r.startUntil case final u? when !r.isLent) n[u] = (n[u] ?? 0) + 1;
    }
    return n.isEmpty ? null : n.entries.reduce((a, b) => b.value > a.value ? b : a).key;
  }

  /// دەبوو خۆی دەست پێ بکات، بەڵام هێشتا نە دوگمەکەی داگرتووە و نە بە دەست تۆمار کراوە
  bool _waiting(AttRosterEntry w) =>
      _auto(w) && w.startedAt == null && w.present != true && !_absent.contains(w.workerId);

  bool _matches(AttRosterEntry r) {
    final f = _filter;
    if (f == null || _held.contains(r.workerId)) return true;
    if (f == 'lent') return r.isLent;
    if (r.isLent) return false;
    if (f == 'sub') return r.isBorrowed;
    if (f is AppPresence) return _dayPresence(r) == f;
    final absent = _absent.contains(r.workerId);
    return switch (f) {
      'absent' => absent,
      'present' => !absent && !r.onLeave,
      'leave' => r.onLeave,
      _ => true,
    };
  }

  /// هەر خولەکێک لیستەکە نوێ دەبێتەوە تا چاودێر ببینێت کێ ئێستا هات
  Timer? _live;

  bool get _pastDay => widget.date != null;

  /// ئەم شاشەیە پشکنینی ئاگادارکردنەوەکانی دەستپێکرد (تەنها شاشەی سەرەکیی چاودێر)
  bool _notices = false;

  @override
  void dispose() {
    if (_notices) WorkerNotices.stop();
    OfflineQueue.lastResult.removeListener(_onQueuedSent);
    PushService.received.removeListener(_onPush);
    DutyService.instance.removeListener(_onDuty);
    _live?.cancel();
    _calmTimer?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// ڕۆژی ئەو لیستەی لەسەر شاشەیە: ئەپەکە لەوانەیە لە دوێنێوە کراوە مابێتەوە
  String? _listDay;

  static String _today() => AttendanceService.ymd(ServerClock.now());

  /// 🌅 لیستی سەر شاشە هی ڕۆژێکی پێشووە
  bool get _newDay => !_pastDay && _listDay != null && _listDay != _today();

  /// ئینتەرنێت گەڕایەوە یان ڕۆژێکی نوێیە. نیشانە نەنێردراوەکانی ئەمڕۆی چاودێر دەمێننەوە ([_load])؛
  /// بەڵام هی دوێنێ لادەبرێن، چونکە نابێت بۆ ئەمڕۆ بنێردرێن
  @override
  void onRefreshAll() {
    if (widget.testData != null || _loading || _sending || _moving || _modalOpen) return;
    _teams == null ? _init() : _load();
  }

  /// 🔔 پەیامێک گەیشت (بۆ نموونە کابیسە کرێکارێکی ئەم تیمەی برد): لیستەکە یەکسەر نوێ دەبێتەوە، نیشانەکان دەمێننەوە
  void _onPush() {
    if (mounted) onRefreshAll();
  }

  /// ئامادەنەبوونێکی دواخراو (بێ ئینتەرنێت) ئێستا نێردرا
  void _onQueuedSent() {
    final v = OfflineQueue.lastResult.value;
    if (v == null || !mounted) return;
    final (_, r) = v;
    attSnack(
      context,
      r == 'ok' || r == 'sent'
          ? 'ئامادەنەبوونی هەڵگیراو نێردرا ✅'
          : r == 'error'
          ? 'ئامادەنەبوونی هەڵگیراو نەنێردرا — دووبارە بینێرە'
          : 'ئامادەنەبوونی هەڵگیراو نەنێردرا: ${AttendanceService.message(r)}',
      ok: r == 'ok' || r == 'sent',
    );
    if (_queued != null || !(_modalOpen || _sending || _moving)) _load();
  }

  Features get _features => FeatureService.current.value;

  @override
  void initState() {
    super.initState();
    _init();
    // چاودێر: ئەگەر دەوامەکەی چالاک بوو، ناردنی شوێن بەردەوام دەبێت
    if (!widget.adminMode && widget.testData == null) {
      StoreService.canUse().then((v) {
        if (mounted && v) setState(() => _storeKeeper = true);
      });
      WorkshopService.canUse().then((v) {
        if (mounted && v) setState(() => _workshop = true);
      });
      // ئاگادارکردنەوەی Firebase: کەرەستەی مەخزەن بۆ خۆی؛ بەرپرسی وەرشە: کێشەی نوێ و گۆڕینی زەیت
      unawaited(PushService.start());
      // 🔔 کەرەستەی دراو بە خۆی (یان بۆ دابەشکردن)، ئامادەنەبوون و لێبڕین: هەر خولەکێک دەپشکنرێت
      if (!_pastDay) {
        _notices = true;
        WorkerNotices.start();
      }
    }
    OfflineQueue.lastResult.addListener(_onQueuedSent);
    if (!widget.adminMode && !_pastDay) PushService.received.addListener(_onPush);
    DutyService.instance.addListener(_onDuty);
    unawaited(OfflineQueue.flush());
    if (widget.testData == null && !_pastDay) {
      _live = Timer.periodic(const Duration(minutes: 1), (_) {
        if (mounted && _newDay) return onRefreshAll();
        if (mounted && _phase2 && !_loading && !_sending && !_moving && !_modalOpen) {
          // چاودێر نیشانەی کردووە: تەنها هاتنەکان نوێ دەبنەوە، نیشانەکانی تێک ناچن
          _dirty ? _freshen() : _load();
        }
      });
    }
    if (!widget.adminMode && widget.testData == null) {
      unawaited(AttendancePointService.mine().then((_) {}, onError: (Object _) {})); // 📴 بۆ کاتی بێ ئینتەرنێت
    }
    if (widget.me?.workerId != null && !widget.adminMode) {
      // چاودێریش وەک کرێکار: ڕێڕەوی ورد و پشکنینی مۆبایلی وەستاو
      DutyService.instance.detailed = widget.me!.detailed;
      DutyService.instance.stillExempt = widget.me!.noStillCheck;
      DutyService.instance.restore();
    }
  }

  Future<void> _init() async {
    setState(() => _error = null);
    final test = widget.testData;
    if (test != null) {
      setState(() {
        _teams = test.$1;
        _shifts = test.$2;
        _team = test.$1.first;
        _shift = test.$2.first.key;
        _roster = test.$3;
        _restDay = widget.testRestDay;
        _status = widget.testStatus;
        _resetMarks(test.$3);
      });
      return;
    }
    try {
      final teams = widget.team != null
          ? [widget.team!]
          : await AttendanceService.myTeams();
      final shifts = await AttendanceService.shifts();
      if (!mounted) return;
      setState(() {
        _teams = teams;
        _shifts = shifts;
        _team = teams.isEmpty ? null : teams.first;
        _shift = widget.shift ?? (shifts.isEmpty ? null : shifts.first.key);
      });
      await _load();
      unawaited(_scheduleReminders());
    } catch (e) {
      debugPrint('⚠️ attendance init: $e');
      if (mounted) setState(() => _error = 'نەتوانرا زانیارییەکان بار بکرێن');
    }
  }

  // ── نیشانەکان ───────────────────────────────────────────────────

  /// نیشانەکان لە سەرەتاوە: ئەوەی سێرڤەر دەیزانێت و یاسای کاتەکە ([sent] = لیستێک کە چاوەڕێی ئینتەرنێتە)
  void _resetMarks(List<AttRosterEntry> roster, {Iterable<int>? sent}) {
    _touched.clear();
    _held.clear();
    _byRule
      ..clear()
      ..addAll([if (sent == null) for (final r in roster) if (_ruleAbsent(r)) r.workerId]);
    _absent
      ..clear()
      ..addAll(sent ?? [for (final r in roster) if (_absentAtFirst(r)) r.workerId]);
    _dirty = false;
  }

  /// هەموو گۆڕینێکی نیشانەکان لێرەوە دەڕوات: ناوەکان لە فلتەرەکەدا لە شوێنی خۆیان دەمێننەوە ([_held])،
  /// و نیشانەکان لە مۆبایلەکەدا هەڵدەگیرێن.
  /// [rule]: ئەپەکە نیشانەی کرد، نەک چاودێر (ئەگەر کەسەکە دواتر دەستی پێ کرد، نیشانەکە خۆی لادەچێت)
  void _mark(List<int> ids, {required bool absent, bool rule = false}) {
    setState(() {
      if (_filter != null) {
        final shown = [
          for (final r in _roster ?? const <AttRosterEntry>[])
            if (ids.contains(r.workerId) && _matches(r)) r.workerId,
        ];
        _held.addAll(shown);
      }
      for (final id in ids) {
        absent ? _absent.add(id) : _absent.remove(id);
        rule ? _byRule.add(id) : _byRule.remove(id);
        if (!rule) _touched.add(id);
      }
      _dirty = true;
    });
    _keepDraft();
  }

  /// 📝 نیشانە نەنێردراوەکانی چاودێر لە مۆبایلەکەدا هەڵدەگیرێن: ئەگەر ئەپەکە داخرا یان تیمێکی تر کرایەوە،
  /// ون نابن. (لە پانێڵ و بۆ ڕۆژی ڕابردوو نا)
  bool get _drafts => !widget.adminMode && !_pastDay && widget.testData == null;

  static String _draftKey(String team, String shift) => 'draft/$team/$shift';

  void _keepDraft() {
    final team = _team, shift = _shift;
    if (!_drafts || team == null || shift == null) return;
    unawaited(
      OfflineCache.keep(
        _draftKey(team.key, shift),
        _dirty ? {'day': _listDay, 'absent': [..._absent], 'touched': [..._touched], 'rule': [..._byRule]} : null,
      ).catchError((Object e) => debugPrint('⚠️ attendance draft: $e')),
    );
  }

  /// نیشانە هەڵگیراوەکانی هەمان ڕۆژ دەگەڕێنێتەوە ← ئایا هەبوون؟
  bool _takeDraft(Object? draft, String day, List<AttRosterEntry> roster) {
    if (draft is! Map || draft['day'] != day) return false;
    List<int> ids(String k) => [for (final x in (draft[k] as List? ?? const [])) (x as num).toInt()];
    _absent
      ..clear()
      ..addAll(ids('absent'));
    _touched.addAll(ids('touched'));
    _byRule
      ..clear()
      ..addAll(ids('rule'));
    _merge(roster);
    return _dirty = true;
  }

  /// چاودێر دەیەوێت لە سەرەتاوە دەست پێ بکاتەوە (نوێکردنەوە نیشانەکان ناسڕێتەوە)
  Future<void> _clearMarks() async {
    final roster = _roster;
    if (roster == null || _sending) return;
    final ok = await attConfirm(
      context,
      title: 'نیشانەکانت بسڕدرێنەوە؟',
      message: 'لیستەکە وەک پێش نیشانەکردن دەبێتەوە. جێگرەوەکان دەمێننەوە.',
      action: 'سڕینەوە',
    );
    if (!ok || !mounted) return;
    setState(() => _resetMarks(roster));
    _keepDraft();
    onRefreshAll();
  }

  /// 📴 ئەوانەی لەم مۆبایلەوە دەستیان پێ کراوە و هێشتا نەگەیشتوونەتە سێرڤەر
  Future<List<AttRosterEntry>> _withWaiting(List<AttRosterEntry> roster, String shift) async {
    if (_pastDay || !StartFor.mobile) return roster;
    final sent = await StartFor.waiting();
    return [
      for (final r in roster)
        if (r.startedAt == null && sent[(r.workerId, shift)] != null)
          r.asStarted(sent[(r.workerId, shift)]!, widget.me?.label)
        else
          r,
    ];
  }

  /// لیستی سێرڤەر + ئەوانەی هێشتا لەم مۆبایلەدان (دەستپێکردن، جێگرەوە و هەڵوەشاندنەوەی بێ ئینتەرنێت)
  Future<List<AttRosterEntry>> _withLocal(List<AttRosterEntry> served, AttTeam team, String shift) async => _pastDay
      ? served
      : AttendanceService.withQueuedMoves(await _withWaiting(served, shift), team.key, shift);

  /// 📱 چاودێر خەریکی نیشانەکردنە: کێ لەم چەند خولەکەدا دەستی پێکردووە و کاتی کێ تەواو بووە؟
  /// نیشانەکانی خۆی وەک خۆیان دەمێننەوە. بێ ئینتەرنێت: لیستەکە ناگۆڕێت.
  Future<void> _freshen() async {
    final team = _team, shift = _shift;
    if (!_phase2 || _pastDay || widget.testData != null || team == null || shift == null) return;
    try {
      final served = await AttendanceService.roster(team.key, shift).timeout(const Duration(seconds: 6));
      final fresh = await _withLocal(served, team, shift);
      if (!mounted || team != _team || shift != _shift || _newDay) return;
      setState(() => _merge(fresh));
    } catch (e) {
      debugPrint('⚠️ attendance freshen: $e');
    }
  }

  /// لیستێکی نوێ: بڕیارەکانی چاودێر دەمێننەوە؛ ئەوانی تر بەپێی سێرڤەر و یاسای کاتەکە نوێ دەبنەوە
  void _merge(List<AttRosterEntry> fresh) {
    final old = {for (final r in _roster ?? const <AttRosterEntry>[]) r.workerId: r};
    _roster = [
      for (final r in fresh)
        // دەستپێکردنێک کە لێرەوە تۆمار کرا، لیستێکی هەڵگیراوی کۆنتر ناسڕێتەوە
        if (old[r.workerId] case AttRosterEntry(:final startedAt?, :final startedBy) when r.startedAt == null && !r.isLent)
          r.asStarted(startedAt, startedBy)
        else
          r,
    ];
    final here = {for (final r in _roster!) if (!r.onLeave && !r.isLent) r.workerId};
    for (final marks in [_absent, _touched, _byRule]) {
      marks.retainAll(here);
    }
    for (final r in _roster!) {
      final id = r.workerId;
      if (_touched.contains(id)) continue;
      // «سوورەکە وەک ئامادەنەبوون نیشانە بکە» ـش دەمێنێتەوە، تا کەسەکە خۆی دەستی پێ دەکات
      final rule = _ruleAbsent(r) || (_byRule.contains(id) && r.startedAt == null && r.present != true && r.hasPhone);
      rule ? _byRule.add(id) : _byRule.remove(id);
      rule || _absentAtFirst(r) ? _absent.add(id) : _absent.remove(id);
    }
  }

  /// ژمارەی دوایین بارکردن: وەڵامێکی کۆن کە درەنگ دێت (تیمێکی تر، یان پێش ناردن) پشتگوێ دەخرێت
  int _req = 0;

  /// نیشانە نەنێردراوەکانی ئەمڕۆ لەگەڵ بارکردنەوەدا دەمێننەوە؛ تەنها کاتێک لادەبرێن کە لیستەکە
  /// قوفڵ بووبێت (نێردرا یان کات تەواو بوو) یان ڕۆژێکی نوێ بێت
  Future<void> _load() async {
    final team = _team, shift = _shift;
    if (team == null || shift == null) return;
    final req = ++_req;
    final day = _today(), newDay = _newDay;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait<Object?>([
        AttendanceService.roster(team.key, shift, date: widget.date),
        if (!_pastDay)
          AttendanceService.status(team.key, shift)
        else
          AttendanceService.restDay(widget.date!),
      ]);
      if (!mounted || req != _req) return;
      final queued = _pastDay || widget.adminMode
          ? null
          : await OfflineQueue.find(team.key, shift, AttendanceService.ymd(ServerClock.now()));
      final roster = await _withLocal(results[0] as List<AttRosterEntry>, team, shift);
      final draft = _drafts && !_dirty ? await OfflineCache.peek(_draftKey(team.key, shift)) : null;
      var status = _pastDay ? null : results[1] as AttStatus?;
      Iterable<int>? sent = queued?.absent;
      if (status != null && !status.submitted && queued == null && OfflineCache.offline.value) {
        // 📶 نێردرا، بەڵام ئینتەرنێت پێش نوێبوونەوەی لیستەکە نەما
        if (await AttendanceService.sentHere(team.key, shift) case (final at, final absent)) {
          sent = absent;
          status = status.sentAt(at, absent: absent.length, total: _active(roster).length);
        }
      }
      if (!mounted || req != _req) return;
      String? note;
      setState(() {
        _listDay = day;
        _queued = queued;
        _status = status;
        _restDay = _pastDay ? results[1] as String? : _status?.restDay;
        if (_dirty && !newDay) {
          if (!_closed) return _merge(roster);
          final by = _status?.submittedBy ?? '';
          note = _sent
              ? 'لیستەکە نێردراوە${by.isEmpty ? '' : ' ($by)'}، بۆیە نیشانە نەنێردراوەکانت لابران'
              : 'کاتی ناردن تەواو بوو؛ نیشانەکانت نەنێردران';
        }
        _roster = roster;
        _resetMarks(roster, sent: sent);
        if (!_closed && _takeDraft(draft, day, roster)) {
          note = 'نیشانە نەنێردراوەکانت ماون. بیانپشکنە، پاشان «ناردن» دابگرە';
        }
      });
      if (!_dirty) _keepDraft(); // هی ڕۆژێکی تر یان لیستێکی قوفڵ: چیتر پێویست نییە
      if (newDay) {
        attSnack(context, 'ڕۆژێکی نوێیە: لیستەکە بۆ ئەمڕۆ نوێ کرایەوە');
        unawaited(_scheduleReminders());
      } else if (note != null) {
        attSnack(context, note!, kind: AttToast.info);
      }
      unawaited(_loadAsked());
    } catch (e) {
      debugPrint('⚠️ attendance load: $e');
      if (mounted && req == _req) setState(() => _error = 'نەتوانرا لیستەکە بار بکرێت');
    } finally {
      if (mounted && req == _req) setState(() => _loading = false);
    }
  }

  /// تیم یان شەفتێکی تر. نیشانە نەنێردراوەکانی ئەمە لە مۆبایلەکەدا دەمێننەوە و کە گەڕایتەوە دەیانبینیتەوە؛
  /// لە پانێڵ هەڵناگیرێن، بۆیە پرسیار دەکرێت
  Future<void> _openList({AttTeam? team, String? shift}) async {
    final t = team ?? _team, s = shift ?? _shift;
    if (t?.key == _team?.key && s == _shift) return;
    if (_sending || _moving) {
      attSnack(context, 'چەند چرکەیەک چاوەڕێ بە، پاشان دووبارە هەوڵ بدەرەوە', kind: AttToast.info);
      return;
    }
    if (!_drafts && !await _confirmLeave()) return;
    if (!mounted) return;
    setState(() {
      _team = t;
      _shift = s;
      _roster = null;
      _status = null;
      _queued = null;
      _restDay = null;
      _asked.clear();
      _resetMarks(const []);
    });
    await _load();
  }

  /// 🔒 چاودێر یەک جار دەینێرێت؛ دوای ئەوە تەنها سەرپەرشتیار دەیگۆڕێت
  bool get _sent =>
      !widget.adminMode && !_pastDay && (_queued != null || (_status?.submitted ?? false));

  /// لیستەکە قوفڵە: نێردراوە یان کاتی ناردن تەواو بووە
  bool get _closed =>
      _sent || (!widget.adminMode && !_pastDay && _status != null && !_status!.open);

  /// ⚠️ لیستەکە نەنێردراوە و کاتی ناردن تەواو بووە (یان ڕۆژێکی ڕابردوو بێ هیچ تۆمارێک):
  /// نابێت وەک «هەمووان ئامادەن» نیشان بدرێت، چونکە هیچ شتێک تۆمار نەکراوە
  bool get _missed {
    final roster = _roster;
    if (roster == null || roster.isEmpty || _queued != null) return false;
    if (_pastDay) return roster.every((r) => r.present == null);
    final s = _status;
    return s != null && !s.submitted && !s.open;
  }

  /// چاودێر دوای کۆتا کات (یان ڕۆژێکی ڕابردوو): گۆڕین تەنها وەک داوای چاککردن بۆ سەرپەرشتیار
  bool get _fixOnly => !widget.adminMode && (_closed || _pastDay);

  /// ✏️ کێ داوای چاککردنی بۆ نێردراوە و هێشتا بڕیاری لەسەر نەدراوە؟ (بێ ئینتەرنێت: وەک خۆی دەمێنێتەوە)
  Future<void> _loadAsked() async {
    final shift = _shift;
    if (widget.adminMode || widget.testData != null || shift == null || !(_fixOnly || _autoMode)) return;
    try {
      final asked = await AttendanceService.askedCorrections(shift, _day);
      if (!mounted || shift != _shift) return;
      setState(() => _asked
        ..clear()
        ..addAll(asked));
    } catch (e) {
      debugPrint('⚠️ attendance corrections: $e');
    }
  }

  /// ✏️ بە هەڵە هاتوو/نەهاتوو کراوە ← پێشنیار بۆ سەرپەرشتیار
  /// [noButton]: هاتووە بەڵام دوگمەی کاری دانەگرتووە (مۆبایلەکەی کار ناکات)
  Future<void> _askCorrection(AttRosterEntry w, {bool noButton = false}) async {
    final shift = _shift;
    if (shift == null) return;
    if (_queued != null) {
      attSnack(context, 'لیستەکە نێردراوە و چاوەڕێی ئینتەرنێتە. کە گەیشت، دەتوانیت داوای چاککردن بنێریت', ok: false);
      return;
    }
    if (_asked.contains(w.workerId)) {
      attSnack(context, 'پێشتر داوای چاککردن بۆ ${w.name} نێردراوە؛ چاوەڕێی سەرپەرشتیار بە', kind: AttToast.info);
      return;
    }
    final nowPresent = !noButton && !_absent.contains(w.workerId);
    final reason = await showCorrectionDialog(
      context,
      name: w.name,
      nowPresent: nowPresent,
      noButton: noButton,
    );
    if (reason == null || !mounted) return;
    try {
      final r = await AttendanceService.requestCorrection(
        workerId: w.workerId,
        shift: shift,
        date: _day,
        present: !nowPresent,
        reason: reason,
      );
      if (!mounted) return;
      attSnack(context, switch (r) {
        'ok' => 'داوای چاککردن نێردرا بۆ سەرپەرشتیار ✅',
        'duplicate' =>
          'پێشتر داوای چاککردن بۆ ئەم کەسە نێردراوە؛ چاوەڕێی سەرپەرشتیار بە',
        'closed' => 'ئەم مانگە داخراوە',
        'invalid' => 'تەنها بۆ 7 ڕۆژی ڕابردوو دەکرێت',
        _ => AttendanceService.message(r),
      }, ok: r == 'ok' || r == 'queued');
      if (const {'ok', 'queued', 'duplicate'}.contains(r) && shift == _shift) {
        setState(() => _asked.add(w.workerId));
      }
    } catch (e) {
      if (mounted) {
        attSnack(context, friendlyError(e), ok: false);
      }
    }
  }

  /// ئەوانەی ئەمڕۆ لەم تیمەدا کار دەکەن (گوازراوەکان بۆ تیمی تر دەرکراون)
  List<AttRosterEntry> _active(List<AttRosterEntry> roster) => [
    for (final r in roster)
      if (!r.isLent) r,
  ];

  /// 🖐 دوو لێدانی بەدوای یەکدا: دووەمیان نابێت هەمان نیشانە بگەڕێنێتەوە، و ئەگەر ناوەکان جووڵان، نابێت ناوێکی تر
  /// نیشانە بکات. ژمارەی کەسەکە؛ 0 = هەموو ناوەکان
  int? _calm;
  Timer? _calmTimer;

  /// سەرەتای ناوەکان لەسەر شاشە (null = بە سکرۆڵ لەبەرچاو نەماوە، بۆیە گۆڕینی سەرەوە ناوەکان ناجووڵێنێت)
  final _namesTop = GlobalKey();
  double? get _namesAt => switch (_namesTop.currentContext?.findRenderObject()) {
    final RenderBox box when box.attached => box.localToGlobal(Offset.zero).dy,
    _ => null,
  };

  void _rest(int id) {
    _calm = id;
    _calmTimer?.cancel();
    _calmTimer = Timer(const Duration(milliseconds: 350), () => _calm = null);
  }

  /// لیستەکە لە ناردندایە؟ هیچ ناگۆڕدرێت: ئەوەی لە پەنجەرەی ناردندا بینرا، ڕێک ئەوە دەنێردرێت
  bool _whileSending() {
    if (_sending) attSnack(context, 'لیستەکە دەنێردرێت؛ چەند چرکەیەک چاوەڕێ بە', kind: AttToast.info);
    return _sending;
  }

  void _toggle(AttRosterEntry w) {
    if (_calm == w.workerId || _calm == 0) return;
    if (w.isLent) {
      attSnack(
        context,
        '${w.name} ئەمڕۆ لە «${w.lentTo}» ـە؛ لەوێ ئامادەنەبوونەکەی دەنێردرێت',
      );
      return;
    }
    if (w.onLeave) {
      attSnack(
        context,
        '${w.name} مۆڵەتی پەسەندکراوی هەیە؛ بە ئامادەنەبوون هەژمار ناکرێت',
      );
      return;
    }
    if (_fixOnly) {
      _askCorrection(w, noButton: _auto(w) && w.startedAt == null && w.present != true);
      return;
    }
    if (_whileSending()) return;
    if (_auto(w)) {
      _toggleAuto(w);
      return;
    }
    if (_byRule.contains(w.workerId) && w.startUntil != null) {
      _cameInTime(w);
      return;
    }
    if (_absent.contains(w.workerId)) {
      _unmark(w);
    } else {
      _mark([w.workerId], absent: true);
      _marked(w);
    }
  }

  /// دوای نیشانەکردنێک. ئەگەر بە گەڕان دۆزرابێتەوە: گەڕان پاک دەبێتەوە تا ناوی دواتر ڕاستەوخۆ بنووسرێت،
  /// و چونکە ناوەکە لەبەرچاو نامێنێت، دەوترێت چی کرا
  void _marked(AttRosterEntry w) {
    final id = w.workerId, absent = _absent.contains(id);
    if (_query.trim().isEmpty) {
      final was = _namesAt;
      _rest(id);
      // ئاگادارییەک لە سەرەوە دەرکەوت یان لاچوو؟ ناوێکی تر هاتە ژێر پەنجەکە
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _namesAt != was) _rest(0);
      });
      return;
    }
    _clearSearch();
    _searchFocus.requestFocus();
    _rest(0);
    final team = _team, shift = _shift;
    attSnack(
      context,
      '${w.name}: ${_invert ? (absent ? 'نەهاتوو' : 'هاتوو') : (absent ? 'ئامادەنەبوو' : 'ئامادە')}',
      kind: absent ? AttToast.warn : AttToast.ok,
      actionLabel: 'گەڕاندنەوە',
      onAction: () {
        if (mounted && team == _team && shift == _shift && !_fixOnly && !_sending) _mark([id], absent: !absent);
      },
    );
  }

  /// نیشانەی «ئامادەنەبوو» لادەبرێت. ئەگەر جێگرەوەی بۆ دانرابێت پرسیار دەکرێت، چونکە ڕۆژەکە بۆ
  /// هەردووکیان دەژمێردرێت
  Future<void> _unmark(AttRosterEntry w) async {
    final sub = _replacementOf(w);
    if (sub == null) {
      _mark([w.workerId], absent: false);
      return _marked(w);
    }
    _modalOpen = true;
    final pick = await attPickSheet<String>(
      context,
      title: '${w.name} هاتووە؟',
      icon: Icons.swap_horiz_rounded,
      accent: attBlue,
      options: [
        ('drop', 'هاتووە: جێگرەوەکەی لاببە', '${sub.name} دەگەڕێتەوە بۆ تیمی خۆی'),
        ('both', 'هاتووە: هەردووکیان کار دەکەن', 'ڕۆژەکە بۆ هەردووکیان دەژمێردرێت'),
        ('absent', 'نەهاتووە: وەک خۆی بمێنێتەوە', '${sub.name} لە شوێنی کار دەکات'),
      ],
    ).whenComplete(() => _modalOpen = false);
    if (pick == null || pick == 'absent' || !mounted || _fixOnly || _whileSending()) return;
    _mark([w.workerId], absent: false);
    _marked(w);
    if (pick == 'drop') await _cancelAssignment(sub, ask: false);
  }

  /// ⏰ یاساکە وەک ئامادەنەبوو نیشانەی کردووە: تەنها ئەگەر لە کاتی خۆیدا هاتبێت لادەبرێت
  Future<void> _cameInTime(AttRosterEntry w) async {
    final until = attClock(w.startUntil!);
    final ok = await attConfirm(
      context,
      title: '${w.name} لە کاتی خۆیدا هاتووە؟',
      message: 'تا $until دوگمەی کاری دانەگرتووە. ئەگەر دوای $until هاتووە، دەبێت ئامادەنەبوو بمێنێتەوە.',
      action: 'لە کاتی خۆیدا هات',
      danger: false,
    );
    if (ok && mounted) await _unmark(w);
  }

  /// 🤝 دەتوانرێت لێرەوە دەستی پێ بکرێت؟ (وێنە و شوێنی دەوێت، بۆیە تەنها لە مۆبایلی چاودێرەوە)
  bool get _startsForOthers =>
      _phase2 && !_pastDay && !widget.adminMode && _features.startBySupervisor && StartFor.mobile;

  bool _canStartFor(AttRosterEntry w) =>
      _startsForOthers &&
      w.startedAt == null &&
      !w.onLeave &&
      !w.isLent &&
      w.job != 'supervisor' &&
      // 📵 بێ مۆبایل: وێنەی ناگیرێت، چاودێر تەنها لە لیستەکەدا ئامادە/ئامادەنەبووی دەکات
      w.phoneState != 'no_phone';

  Future<void> _startFor(AttRosterEntry w) async {
    final shift = _shift;
    if (shift == null) return;
    _modalOpen = true; // لیستەکە لە کاتی وێنەگرتندا ناگۆڕێت
    final r = await startForPerson(
      context,
      StartPerson(workerId: w.workerId, name: w.name, shift: shift, until: w.startUntil),
    ).whenComplete(() => _modalOpen = false);
    if (r == null || !mounted) return;
    final started = r.code == 'ok' || r.code == 'queued';
    if (started) {
      setState(() {
        _absent.remove(w.workerId);
        _byRule.remove(w.workerId);
        _roster = [
          for (final x in _roster ?? const <AttRosterEntry>[])
            x.workerId == w.workerId ? x.asStarted(r.at, widget.me?.label) : x,
        ];
      });
      _keepDraft();
    }
    // نیشانەکانی تری چاودێر ون نابن
    if (_dirty) {
      if (!started) unawaited(_freshen());
    } else {
      onRefreshAll();
    }
  }

  /// 📱 ئەوەی خۆی دەست پێ دەکات: ئامادەبوونی لە ئەپەکەیەوە دێت. چاودێر دەتوانێت وەک ئامادەنەبوو نیشانەی
  /// بکات، یان بڵێت هاتووە بەڵام مۆبایلەکەی کار ناکات (سەرپەرشتیار پەسەندی دەکات)
  Future<void> _toggleAuto(AttRosterEntry w) async {
    final id = w.workerId;
    if (_absent.contains(id)) {
      // تۆمار کراوە: ناردنەوەی لیستەکە کەسی خۆکار ناگۆڕێت، بۆیە بە دەست دەگۆڕدرێت
      return w.present == false ? _sayCame(w) : _unmark(w);
    }
    if (_waiting(w)) {
      final until = w.startUntil, closed = w.startClosed(ServerClock.now());
      final pick = await attPickSheet<String>(
        context,
        title: w.name,
        icon: Icons.hourglass_empty_rounded,
        options: [
          if (_canStartFor(w) && !closed)
            ('start', 'هاتووە: بە مۆبایلی من دەستی پێ بکە', 'وێنەی دەگریت و یەکسەر ئامادە دەبێت'),
          (
            'came',
            closed ? 'لە کاتی خۆیدا هات، مۆبایلەکەی کار ناکات' : 'هاتووە، مۆبایلەکەی کار ناکات',
            widget.adminMode ? 'بەبێ دوگمەی کار وەک ئامادە تۆمار دەکرێت' : 'داواکە دەچێت بۆ سەرپەرشتیار بۆ پەسەندکردن',
          ),
          (
            'absent',
            'ئامادەنەبوو',
            closed
                ? 'تا ${attClock(until!)} دەستی پێ نەکرد'
                : 'ئەگەر تا ${until == null ? 'کۆتایی شەفت' : attClock(until)} دوگمەکە دانەگرێت، خۆکار ئامادەنەبوو دەبێت',
          ),
        ],
      );
      if (pick == null || !mounted) return;
      if (pick == 'start') return _startFor(w);
      if (pick == 'came') return _sayCame(w);
    } else {
      final ok = await attConfirm(
        context,
        title: '${w.name} ئامادەنەبووە؟',
        message: w.startedAt != null
            ? 'لە ${attClock(w.startedAt!)} دوگمەی دەستپێکردنی کاری داگرتووە. ئەگەر لە شوێنی کار نییە، وەک ئامادەنەبوو نیشانەی بکە.'
            : 'بەبێ دوگمەی کار وەک ئامادە تۆمار کراوە. ئەگەر لە شوێنی کار نییە، وەک ئامادەنەبوو نیشانەی بکە.',
        action: 'ئامادەنەبوو',
      );
      if (!ok || !mounted) return;
    }
    _mark([id], absent: true);
    _marked(w);
  }

  /// هاتووە بێ دوگمەی کار: چاودێر داوا دەکات، سەرپەرشتیار یەکسەر تۆماری دەکات
  Future<void> _sayCame(AttRosterEntry w) async {
    if (!widget.adminMode) return _askCorrection(w, noButton: w.startedAt == null);
    final shift = _shift;
    if (shift == null) return;
    final ok = await attConfirm(
      context,
      title: '${w.name} ئامادە بووە؟',
      message: w.startedAt != null
          ? 'لە ${attClock(w.startedAt!)} دوگمەی دەستپێکردنی کاری داگرتووە. یەکسەر وەک ئامادە تۆمار دەکرێت.'
          : 'دوگمەی دەستپێکردنی کاری دانەگرتووە. یەکسەر وەک ئامادە تۆمار دەکرێت.',
      action: 'ئامادە بوو',
      danger: false,
    );
    if (!ok || !mounted) return;
    try {
      final r = await DutyReviewApi.set(workerId: w.workerId, shift: shift, date: _day, verdict: 'present');
      if (!mounted) return;
      attSnack(context, DutyReviewApi.message(r), ok: r == 'ok');
      if (r != 'ok') return;
      setState(() {
        _absent.remove(w.workerId);
        _roster = [for (final x in _roster ?? const <AttRosterEntry>[]) x.workerId == w.workerId ? x.asPresent() : x];
      });
      onRefreshAll();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _send() async {
    if (_moving) {
      attSnack(context, 'جێگرەوەکە هێشتا دادەنرێت؛ چەند چرکەیەک چاوەڕێ بە', kind: AttToast.info);
      return;
    }
    if (_newDay) return onRefreshAll();
    if (_phase2 && !_pastDay && widget.testData == null) {
      // لیستەکە لەوانەیە چەند خولەکێک کۆن بێت: لەو کاتەوە هەندێک دەستیان پێکردووە یان کاتیان تەواو بووە
      setState(() => _sending = true);
      await _freshen();
      if (!mounted) return;
      setState(() => _sending = false);
    }
    final team = _team, shift = _shift, all = _roster;
    if (team == null || shift == null || all == null || all.isEmpty) return;
    _modalOpen = true; // لیستەکە لەژێر ئەم پەنجەرەیەدا ناگۆڕێت
    // ڕێک ئەوەی لە پەنجەرەکەدا بینرا دەنێردرێت، نەک ئەوەی دواتر بگۆڕدرێت
    final absent = await showDialog<Set<int>>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, again) => AttAlert(
            title: const Text('ناردنی ئامادەنەبوون'),
            content: SingleChildScrollView(child: _sendSummary(team, shift, all, () => again(() {}))),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('پاشگەزبوونەوە'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, {..._absent}),
                child: const Text('ناردن'),
              ),
            ],
          ),
        ),
      ),
    ).whenComplete(() => _modalOpen = false);
    if (absent == null || !mounted) return;
    if (_newDay) return onRefreshAll();

    setState(() => _sending = true);
    try {
      // 📍 شوێنی چاودێر لەگەڵ ناردن تۆمار دەکرێت (ئەگەر GPS نەبوو، ناردن ناوەستێت)
      final pos = widget.adminMode || widget.testData != null
          ? null
          : await _here();
      // 📍 ئەگەر ئەم تیمە شوێنی ناردنی بۆ دانراوە و لە دەرەوەیە، ناردن ناکرێت
      if (!mounted) return;
      if (!widget.adminMode &&
          widget.testData == null &&
          !await ensureInsideAttendancePoint(context, pos, shift: shift, team: team.key)) {
        return;
      }
      if (!mounted) return;
      final r = await AttendanceService.submit(
        team.key,
        shift,
        absent,
        date: widget.date,
        lat: pos?.latitude,
        lng: pos?.longitude,
        accuracy: pos?.accuracy,
      );
      if (!mounted) return;
      attSnack(
        context,
        AttendanceService.message(r),
        ok: r == 'ok' || r == 'queued',
      );
      if (const {'ok', 'queued', 'sent', 'closed', 'month_closed'}.contains(r)) {
        _dirty = false; // نێردرا یان قوفڵە: لەمەودوا تەنها ئەوەی سێرڤەر دەیزانێت
        _keepDraft();
        await _load();
      }
      if (r == 'ok') unawaited(_scheduleReminders());
      if (r == 'ok' || r == 'queued') await _trackMe(shift);
    } catch (e) {
      debugPrint('⚠️ attendance submit: $e');
      if (mounted) {
        attSnack(context, 'نەنێردرا — پەیوەندی ئینتەرنێت بپشکنە', ok: false);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// ناوەڕۆکی پەنجەرەی ناردن: ژمارەکان، ئاگادارییەکان، و هەر ئامادەنەبوویەک لەگەڵ جێگرەوەکەی.
  /// [again]: دوای نیشانەکردنێک لە ناو پەنجەرەکەدا، ژمارەکان نوێ دەکاتەوە
  Widget _sendSummary(AttTeam team, String shift, List<AttRosterEntry> all, VoidCallback again) {
    // 📱 ئەوانەی خۆیان دەست پێ دەکەن خۆکارن؛ تەنها ئەوەی چاودێر وەک ئامادەنەبوو نیشانەی کردووە دەنێردرێت
    final roster = [
      for (final r in _active(all))
        if (!_auto(r) || _absent.contains(r.workerId)) r,
    ];
    final absent = [for (final r in roster) if (_absent.contains(r.workerId)) r];
    final twice = [for (final r in _active(all)) if (_paidTwice(r)) r];
    final late = roster.where((r) => _byRule.contains(r.workerId) && r.startUntil != null).length;
    final early = [for (final r in roster) if (!_absent.contains(r.workerId) && _hasTime(r)) r];
    final leave = roster.where((r) => r.onLeave).length, present = roster.length - leave - absent.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '${team.name} — ${_shiftName(shift)}',
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
        if (_pastDay)
          Text('بەرواری ${AttendanceService.dmy(widget.date!)}'),
        const SizedBox(height: 10),
        if (early.isNotEmpty) ...[_tooEarly(early), const SizedBox(height: 10)],
        if (twice.isNotEmpty) ...[
          _twiceBox(twice, () {
            _mark([for (final w in twice) w.workerId], absent: true);
            again();
          }),
          const SizedBox(height: 10),
        ],
        Text(
          'ئامادە: $present   •   ئامادەنەبوون: ${absent.length}${leave > 0 ? '   •   مۆڵەت: $leave' : ''}',
        ),
        if (_fridayWork)
          Text(
            'هەینی: $present کەس یەک ئیزافی وەردەگرن',
            key: const Key('friday-extra'),
            style: TextStyle(color: AppColors.fg(attGreen), fontWeight: FontWeight.w800),
          ),
        if (roster.any((r) => r.isBorrowed))
          Text(
            'جێگرەوە: ${roster.where((r) => r.isBorrowed).map((r) => r.name).join('، ')}',
            style: TextStyle(color: AppColors.fg(attBlue), fontSize: AppText.sm),
          ),
        if (all.any((r) => r.isLent))
          Text(
            'گوازراوە بۆ تیمی تر: ${all.where((r) => r.isLent).length} کەس (ئامادەنەبوون نین)',
            style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
          ),
        if (late > 0)
          Padding(
            key: const Key('send-late'),
            padding: const EdgeInsets.only(top: 6),
            child: _hint(
              Icons.timer_off_rounded,
              '$late کەس لە کاتی خۆیاندا دەستیان بە کار نەکرد، بۆیە ئامادەنەبوون',
              color: attRed,
            ),
          ),
        const SizedBox(height: 8),
        if (absent.isEmpty)
          Text(
            _autoMode
                ? 'هیچ کەسێک ئامادەنەبوون نییە — هەموو کەسانی لیستی چاودێر ئامادە تۆمار دەکرێن.'
                : 'هیچ کەسێک ئامادەنەبوون نییە — هەمووان ئامادە تۆمار دەکرێن.',
          )
        else
          for (final w in absent)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.close_rounded,
                    color: AppColors.fg(attRed),
                    size: 18,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(w.name),
                        if (_replacementOf(w) case final sub?)
                          Text(
                            '🔁 جێگرەوەکەی: ${sub.name}',
                            style: TextStyle(color: AppColors.fg(attBlue), fontSize: AppText.sm, fontWeight: FontWeight.w700),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
        if (!widget.adminMode) ...[
          const SizedBox(height: 10),
          Text(
            '📍 شوێنەکەت لەگەڵ ناردن تۆمار دەکرێت.',
            style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
          ),
          if (!_pastDay) ...[
            const SizedBox(height: 6),
            Text(
              'تەنها یەک جار دەنێردرێت: دوای ناردن ناتوانیت لیستەکە بگۆڕیت. ناوەکان بپشکنە.',
              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.fg(attOrange)),
            ),
          ],
        ],
      ],
    );
  }

  /// 🔁 جێگرەوەیان هەیە بەڵام وەک «ئامادە» دەنێردرێن: زۆربەی کات لەبیرکراوە نیشانە بکرێن
  Widget _twiceBox(List<AttRosterEntry> twice, VoidCallback fix) => Container(
    key: const Key('send-twice'),
    padding: const EdgeInsets.fromLTRB(10, 10, 10, 4),
    decoration: BoxDecoration(
      color: attOrange.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(AppRadius.md),
      border: Border.all(color: attOrange.withValues(alpha: .5)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint(
          Icons.swap_horiz_rounded,
          '${twice.length == 1 ? 'ئەم کەسە جێگرەوەی هەیە، بەڵام وەک «ئامادە» دەنێردرێت' : 'ئەم ${twice.length} کەسە جێگرەوەیان هەیە، بەڵام وەک «ئامادە» دەنێردرێن'}:\n'
          '${[for (final w in twice) '• ${w.name} (جێگرەوەکەی: ${_replacementOf(w)?.name ?? ''})'].join('\n')}\n'
          'ئەگەر نەهات${twice.length == 1 ? 'ووە' : 'وون'} و نیشانە نەکرێ${twice.length == 1 ? 'ت' : 'ن'}، ڕۆژەکە دوو جار دەژمێردرێت.',
          color: attOrange,
        ),
        TextButton(
          key: const Key('fix-twice'),
          style: TextButton.styleFrom(foregroundColor: AppColors.fg(attRed), minimumSize: const Size(48, 48)),
          onPressed: fix,
          child: Text(twice.length == 1 ? 'نەهاتووە: وەک ئامادەنەبوو نیشانەی بکە' : 'نەهاتوون: وەک ئامادەنەبوو نیشانەیان بکە'),
        ),
      ],
    ),
  );

  /// ⏳ ئەگەر ئێستا بنێردرێت، ئەوانەی هێشتا نەهاتوون بە «ئامادە» تۆمار دەکرێن
  Widget _tooEarly(List<AttRosterEntry> early) {
    final last = early.map((r) => r.startUntil!).reduce((a, b) => b.isAfter(a) ? b : a);
    final until = attClock(last), names = early.take(5).map((r) => r.name).join('، ');
    // ئەگەر کۆتا کاتی ناردن پێش ئەو کاتە بێت، چاوەڕێکردن لیستەکە دادەخات
    final deadline = _status?.deadline ?? '';
    final hm = '${last.hour.toString().padLeft(2, '0')}:${last.minute.toString().padLeft(2, '0')}';
    final wait = widget.adminMode || deadline.isEmpty || deadline.compareTo(hm) > 0;
    return Container(
      key: const Key('send-early'),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: attOrange.withValues(alpha: .1),
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: attOrange.withValues(alpha: .5)),
      ),
      child: _hint(
        Icons.hourglass_empty_rounded,
        '${early.length} کەس هێشتا دەستیان پێ نەکردووە و تا $until کاتیان هەیە: '
        '$names${early.length > 5 ? ' و ${early.length - 5}ی تر' : ''}.\n'
        'ئەگەر ئێستا بینێریت، ئامادە تۆمار دەکرێن. '
        '${wait ? 'باشترە دوای $until بینێریت.' : 'ئەوەی لێرە نییە، پێش ناردن نیشانەی بکە.'}',
        color: attOrange,
      ),
    );
  }

  /// 🛣 ئایا دوای ناردن ڕێڕەوی ئەم چاودێرە دەست پێ دەکات؟
  bool _willTrack(String shift) =>
      !widget.adminMode &&
      !_pastDay &&
      !kIsWeb &&
      widget.testData == null &&
      _features.supervisorTracking &&
      !DutyService.instance.active &&
      (widget.me?.workerShifts.any((s) => s.key == shift) ?? false);

  /// 🛣 دوای ناردنی غیابات: ڕێڕەوی چاودێر تا کۆتایی شەفتەکەی (خۆکار ڕادەوەستێت؛ بێ ئاگادارکردنەوە)
  Future<void> _trackMe(String shift) async {
    if (!_willTrack(shift)) return;
    final me = widget.me!;
    final ws = me.workerShifts.firstWhere((s) => s.key == shift);
    try {
      // بێدەنگ: هیچ پەیامێک بۆ چاودێر پیشان نادرێت
      await DutyService.instance.start(ws, workerId: me.workerId, quiet: true);
    } catch (e) {
      debugPrint('⚠️ supervisor tracking: $e');
    }
  }

  /// شوێنی ئێستا (١٠ چرکە)؛ یان دوایین شوێنی ناسراو ئەگەر تازە بێت؛ ئەگەرنا null
  Future<Position?> _here() => AttendancePointService.here();

  String _shiftName(String key) => _shifts
      .firstWhere(
        (s) => s.key == key,
        orElse: () => AttShift(key: key, name: key),
      )
      .name;

  Future<void> _workerMenu(AttRosterEntry w, String action) async {
    final team = _team;
    if (team == null) return;
    switch (action) {
      case 'start':
        await _startFor(w);
      case 'leave':
        final f = await showLeaveForm(
          context,
          title: 'مۆڵەت بۆ ${w.name}',
          workerName: w.name,
          today: _day,
          shifts: _shifts,
          pastAllowed: widget.adminMode,
        );
        if (f == null) return;
        try {
          final r = await AttendanceService.requestLeave(
            workerId: w.workerId,
            from: f.from,
            to: f.to,
            kind: f.kind,
            note: f.note,
            shift: f.shift,
          );
          if (!mounted) return;
          attSnack(
            context,
            r == 'ok'
                ? (widget.adminMode
                      ? 'مۆڵەت زیاد کرا ✅'
                      : 'داواکاری نێردرا بۆ سەرپەرشتیار')
                : AttendanceService.message(r),
            ok: r == 'ok' || r == 'queued',
          );
          if (r == 'ok') _load();
        } catch (e) {
          if (mounted) {
            attSnack(context, friendlyError(e), ok: false);
          }
        }
      case 'calendar':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => WorkerMonthScreen(
              workerId: w.workerId,
              name: w.name,
              teamName: team.name,
              shifts: _shifts,
            ),
          ),
        );
      case 'profile':
        await Navigator.of(context).push(
          MaterialPageRoute(
            builder: (_) => WorkerProfileScreen(
              workerId: w.workerId,
              mode: widget.adminMode
                  ? ProfileMode.admin
                  : ProfileMode.supervisor,
              teams: _teams ?? const [],
              shifts: _shifts,
            ),
          ),
        );
      case 'adjust':
      case 'overtime':
      case 'deduction':
        var kind = action == 'deduction' ? 'deduction' : 'overtime';
        final saved = await showAdjustmentDialog(
          context,
          workerId: w.workerId,
          workerName: w.name,
          kind: kind,
          shifts: _shifts,
          shift: _shift,
          admin: widget.adminMode,
          onSaved: (k) => kind = k,
        );
        if (saved == true && mounted) {
          attSnack(
            context,
            !widget.adminMode && kind == 'overtime'
                ? 'پێشنیارەکە نێردرا بۆ سەرپەرشتیار ✅'
                : 'تۆمار کرا ✅',
          );
        }
      case 'correction':
        await _askCorrection(w);
      case 'transfer':
        await _transferOut(w);
      case 'replace':
        await _addSubstitute(only: w);
      case 'replaced':
        if (_replacementOf(w) case final sub?) await _cancelAssignment(sub);
      case 'cancel_assign':
        await _cancelAssignment(w);
      case 'remove':
        _modalOpen = true;
        final sent = await showRemoveRequestSheet(
          context,
          workerName: w.name,
          subtitle: team.name,
          send: (reason) =>
              AttendanceService.requestRemove(w.workerId, reason: reason),
        ).whenComplete(() => _modalOpen = false);
        if (sent && mounted) attSnack(context, 'داواکاری نێردرا بۆ سەرپەرشتیار ✅');
    }
  }

  /// ⏰ چاودێر: ١٥ خولەک پێش کۆتا کاتی هەر تیم و شەفتێک ئاگادار دەکرێتەوە (ئەگەر نەینێردبێت)
  Future<void> _scheduleReminders() async {
    if (widget.adminMode || widget.testData != null || _pastDay) return;
    final teams = _teams ?? const <AttTeam>[];
    if (teams.isEmpty) return;
    try {
      final slots = <ReminderSlot>[];
      for (final t in teams) {
        for (final sh in _shifts) {
          final st = await AttendanceService.status(t.key, sh.key);
          if (st == null || st.deadline.isEmpty) continue;
          slots.add(
            ReminderSlot(
              teamName: t.name,
              shiftName: sh.name,
              deadline: st.deadline,
              fridays: t.worksFridays,
              submittedToday: st.submitted ||
                  await OfflineQueue.find(t.key, sh.key, AttendanceService.ymd(ServerClock.now())) != null,
            ),
          );
        }
      }
      final now = ServerClock.now();
      final hol = await AttendanceService.holidays(year: now.year);
      await SupervisorReminders.schedule(
        slots,
        holidays: {
          for (final h in hol) DateTime(h.day.year, h.day.month, h.day.day),
        },
      );
    } catch (e) {
      debugPrint('⚠️ reminders: $e');
    }
  }

  /// دەوامی چاودێر خۆی: هەمان دوگمە، سێلفی و ناردنی شوێنی کرێکاران (چاودێرانیش چاودێری دەکرێن)
  Future<void> _openMyDuty() async {
    final me = widget.me;
    if (me == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: ProBar(title: const ProBarTitle('دەوامی من')),
            body: WideBody(maxWidth: 760, child: _features.faceReference && me.workerFaceStatus != 'approved'
                ? FaceRefGate(me: me)
                : DutyPanel(me: me)),
          ),
        ),
      ),
    );
  }

  /// ⏱ وەک ئەپی شۆفێر: چاودێر تا دەوامی خۆی دەست پێ نەکات، لیستی کرێکاران ناکرێتەوە
  bool get _dutyFirst =>
      !widget.adminMode &&
      !_pastDay &&
      _features.supervisorDutyFirst &&
      widget.me?.workerId != null &&
      (widget.me?.workerShifts.isNotEmpty ?? false) &&
      !DutyService.instance.active;

  bool _wasGated = false, _wasOn = false;
  void _onDuty() {
    if (!mounted) return;
    if (_dutyFirst != _wasGated || (_atHome && DutyService.instance.active != _wasOn)) setState(() {});
  }

  /// پەڕەی دەوام لە جیاتی لیست
  Widget _dutyGate() {
    final me = widget.me!;
    return Column(
      key: const Key('duty-first'),
      children: [
        // نووسینێکی نەرم، نەک ئاگاداری: چاودێر خۆی دەڵێت دەوام دەست پێدەکات
        const Padding(
          padding: EdgeInsets.fromLTRB(14, 16, 14, 0),
          child: Text(
            'دەوامی خۆم دەست پێدەکەم',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w800),
          ),
        ),
        // پەڕەی دەوام خۆی سکرۆڵ دەکات
        Expanded(
          child: _features.faceReference && me.workerFaceStatus != 'approved' ? FaceRefGate(me: me) : DutyPanel(me: me),
        ),
      ],
    );
  }

  /// ⏱ دەوامی خۆم لە سەرپەڕە: بە نووسین و ڕەنگ (ئایکۆنی ⏻ وەک «کوژاندنەوە» دەخوێنرایەوە)
  Widget _dutyChip() {
    final on = DutyService.instance.active && !DutyService.instance.quiet;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 2),
      child: Tooltip(
        message: 'دەوامی من',
        child: Semantics(
          button: true,
          label: on ? 'دەوامی من: لە دەوامم' : 'دەوامی من: دەستم پێ نەکردووە',
          excludeSemantics: true,
          child: Material(
            key: const Key('duty-chip'),
            color: on ? const Color(0xFF2E7D32) : Colors.white.withValues(alpha: .14),
            shape: StadiumBorder(side: BorderSide(color: on ? Colors.lightGreenAccent : Colors.white54)),
            child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: _openMyDuty,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 36, minWidth: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        color: on ? Colors.lightGreenAccent : Colors.white60,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    MediaQuery.withClampedTextScaling(
                      maxScaleFactor: 1.2,
                      child: Text(
                        on ? 'لە دەوامم' : 'دەوام',
                        style: const TextStyle(color: Colors.white, fontSize: AppText.md, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// ئاگاداری بۆ چاودێر: دەوامی خۆی دەست پێ نەکردووە
  Widget _myDutyBanner() => ListenableBuilder(
    listenable: DutyService.instance,
    builder: (context, _) {
      // دوگمەی کاری خودی چاودێر: بەپێی قۆناغی تیمی «چاودێران»
      final mine =
          _features.selfAttendance || (widget.me?.selfAttendance ?? false);
      if (DutyService.instance.active || !mine) return const SizedBox.shrink();
      return Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
        decoration: BoxDecoration(
          color: attRed.withValues(alpha: 0.08),
          border: Border.all(color: attRed.withValues(alpha: 0.5)),
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        child: Row(
          children: [
            Icon(Icons.power_settings_new_rounded, color: AppColors.fg(attRed)),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'دەوامی خۆت دەست پێ نەکردووە. وەک کرێکاران، ئامادەبوون و شوێنی چاودێرانیش تۆمار دەکرێت.',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
              onPressed: _openMyDuty,
              child: const Text('دەستپێکردن'),
            ),
          ],
        ),
      );
    },
  );

  /// 📋 لیستی ئامادەبوونی مانگانەی تیمەکەم بە Excel (بۆ چاپ و ئیمزا)
  Future<void> _exportMonthSheet(int offset) async {
    final team = _team;
    if (team == null) return;
    final now = ServerClock.now();
    final month = DateTime(now.year, now.month + offset);
    try {
      // 📄 PDF (نەک Excel): تەنها شەفتی هەڵبژێردراو، ڕەنگاوڕەنگ و ئامادەی چاپ
      final shift = _shift;
      final rows = (await AttendanceService.monthGrid(
        month,
        team: team.key,
        supervisors: true,
      )).where((r) => shift == null || r.shift == shift).toList();
      if (!mounted) return;
      if (rows.isEmpty) {
        attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      await AttendancePdfService.shareMonthGrid(
        month: month,
        rows: rows,
        shiftName: _shiftName,
        title: '${team.name}${shift == null ? '' : ' — ${_shiftName(shift)}'}',
        fileSuffix: '${team.key}${shift == null ? '' : '_$shift'}',
      );
    } catch (e) {
      debugPrint('⚠️ attendance pdf: $e');
      if (mounted) {
        attSnack(context, 'PDF دروست نەکرا — ئینتەرنێت بپشکنە', ok: false);
      }
    }
  }

  // ── جێگرەوە ─────────────────────────────────────────────────────

  /// ڕۆژی ئەم لیستە. ئەمڕۆ لە سێرڤەرەوە: بەرواری مۆبایلی چاودێر لەوانەیە هەڵە بێت
  DateTime get _day => widget.date ?? ServerClock.now();

  /// دەتوانرێت گواستنەوە بکرێت؟ (چاودێر: تەنها ئەمڕۆ؛ سەرپەرشتیار: هەر ڕۆژێک)
  bool get _canAssign => widget.adminMode || !_pastDay;

  /// ئەو جێگرەوەیەی ئەمڕۆ لە شوێنی [w] دانراوە
  AttRosterEntry? _replacementOf(AttRosterEntry w) => _roster?.where((r) => r.replaces(w)).firstOrNull;

  /// 🔁 جێگرەوەی هەیە و کار دەکات، بەڵام خۆی وەک «ئامادە» ماوەتەوە: ڕۆژەکە بۆ هەردووکیان دەژمێردرێت
  bool _paidTwice(AttRosterEntry w) {
    if (w.onLeave || w.isLent || _absent.contains(w.workerId) || _waiting(w) || (_missed && !_dirty)) return false;
    final sub = _replacementOf(w);
    return sub != null && !_absent.contains(sub.workerId);
  }

  /// ئەنجامی دانان، ناردن یان هەڵوەشاندنەوەی جێگرەوەیەک. لیستەکە نوێ دەبێتەوە و نیشانەکان دەمێننەوە
  /// (بێ ئینتەرنێت: کارە هەڵگیراوەکە لە لیستەکەدا دەردەکەوێت)
  Future<void> _afterAssign(String r, String okText) async {
    if (!mounted) return;
    attSnack(
      context,
      r == 'ok' ? okText : AttendanceService.message(r),
      ok: r == 'ok' || r == 'queued',
    );
    if (const {'ok', 'queued', 'sent'}.contains(r)) await _load();
  }

  /// تا وەڵامی سێرڤەر دێت، هێڵێکی باریک لە سەرەوە دەجوڵێت و تیم و شەفت ناگۆڕدرێن
  Future<T> _move<T>(Future<T> Function() job) async {
    setState(() => _moving = true);
    try {
      return await job();
    } finally {
      if (mounted) setState(() => _moving = false);
    }
  }

  /// هێنانی کرێکارێکی تیمێکی تر وەک جێگرەوە بۆ ئەم تیمە
  /// [only]: لە مەنیوی کرێکارێکەوە — جێگرەوە ڕاستەوخۆ لە شوێنی ئەو دادەنرێت.
  Future<void> _addSubstitute({AttRosterEntry? only}) async {
    final team = _team, shift = _shift, roster = _roster;
    if (team == null || shift == null || roster == null || _moving || _whileSending()) return;
    // کەسانی ئەم تیمە کە جێگرەوەیان بۆ دادەنرێت (ئەوانەی هەیانە دووبارە پیشان نادرێن)؛ نەهاتووەکان یەکەم
    final own = [
      for (final w in _active(roster))
        if (!w.isBorrowed && !w.onLeave && _replacementOf(w) == null) w,
    ];
    // قۆناغی ١: ئەپی کرێکار بەکارنایەت، بۆیە «دەستی پێ نەکردووە» واتای نەهاتن نییە
    bool gone(AttRosterEntry w) => _absent.contains(w.workerId) || (_phase2 && _unmarked(w));
    final picked = await showAppWindow<(AvailableWorker, int?, String)>(
      context,
      (_) => _SubstituteSheet(
        teamName: team.name,
        shiftName: _shiftName(shift),
        forWorker: only,
        missing: only != null ? const [] : [for (final w in own) if (gone(w)) w],
        others: only != null ? const [] : [for (final w in own) if (!gone(w)) w],
        loader: () =>
            (widget.availableLoader ??
            (t, s) => AttendanceService.availableWorkers(
              t,
              s,
              date: widget.date,
            ))(team.key, shift),
      ),
    );
    if (picked == null || !mounted) return;
    final (who, replaces, note) = picked;
    final replaced = roster.where((w) => w.workerId == replaces).firstOrNull;
    try {
      final r = await _move(
        () => AttendanceService.assignWorker(
          who.workerId,
          team.key,
          date: _day,
          shift: shift,
          replaces: replaces,
          note: note,
          name: who.name,
          from: who.teamName,
          to: team.name,
          replacesName: replaced?.name,
          hasPhone: who.hasPhone,
        ),
      );
      if (!mounted) return;
      if (r == 'ok' || r == 'queued') {
        // ئەوەی جێگرەوەی بۆ دانرا ئامادەنەبووە؛ لە ڕۆژی پشوودا جێگرەوەکە خۆی هاتووە
        if (replaces != null && !_absent.contains(replaces)) _mark([replaces], absent: true);
        // کە دەبرێت، لێرە کار دەکات: «ئامادەنەبوو»ی لیستی تیمی خۆی نابێت لێرە بمێنێتەوە
        if (_invert || who.marked == false) _mark([who.workerId], absent: false);
      }
      await _afterAssign(r, '${who.name} وەک جێگرەوە${replaced == null ? '' : ' لە شوێنی ${replaced.name}'} دانرا ✅');
      if (r == 'ok' && mounted && _dirty) {
        attSnack(context, '${who.name} دانرا. لیستەکە هێشتا نەنێردراوە — «ناردن» دابگرە');
      }
    } catch (e) {
      debugPrint('⚠️ assign: $e');
      if (mounted) {
        attSnack(context, friendlyError(e), ok: false);
      }
    }
  }

  /// ناردنی کرێکارێکی ئەم تیمە بۆ تیمێکی تر بۆ ئەمڕۆ
  Future<void> _transferOut(AttRosterEntry w) async {
    final team = _team, shift = _shift;
    if (team == null || shift == null || _moving) return;
    Map<String, String> names;
    try {
      names = await AttendanceService.allTeams();
    } catch (_) {
      names = {for (final t in _teams ?? const <AttTeam>[]) t.key: t.name};
    }
    names.remove(team.key);
    if (!mounted) return;
    if (names.isEmpty) {
      attSnack(context, 'هیچ تیمێکی تر نییە', ok: false);
      return;
    }
    String to = names.keys.first;
    final note = TextEditingController();
    final ok = await showAttSheet<bool>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, set) => AttSheetFrame(
          title: w.name,
          subtitle: 'ناردن بۆ تیمێکی تر',
          accent: attBlue,
          button: attSheetButton(
            key: const Key('transfer-save'),
            label: 'ناردن بۆ ${names[to] ?? ''}',
            icon: Icons.swap_horiz_rounded,
            color: attBlue,
            onPressed: () => Navigator.pop(ctx, true),
          ),
          children: [
            AttSheetFrame.info(
              'تەنها بۆ ${AttendanceService.dmy(_day)} — ${_shiftName(shift)}. سبەی خۆکار دەگەڕێتەوە بۆ تیمی خۆی.',
              icon: Icons.event_available_rounded,
            ),
            AttSheetFrame.label('بۆ کام تیم؟'),
            for (final e in names.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Material(
                  color: to == e.key
                      ? attBlue.withValues(alpha: .07)
                      : AppColors.surface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    side: BorderSide(
                      color: to == e.key ? attBlue : AttSheetFrame.line,
                      width: to == e.key ? 1.6 : 1,
                    ),
                  ),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    onTap: () => set(() => to = e.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            to == e.key
                                ? Icons.radio_button_checked_rounded
                                : Icons.radio_button_off_rounded,
                            color: AppColors.fg(to == e.key ? attBlue : AppColors.muted),
                          ),
                          const SizedBox(width: 10),
                          Icon(
                            Icons.groups_rounded,
                            size: 18,
                            color: AppColors.muted,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              e.value,
                              style: TextStyle(
                                fontWeight: to == e.key
                                    ? FontWeight.w900
                                    : FontWeight.w700,
                                fontSize: AppText.md,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            AttSheetFrame.label('تێبینی'),
            TextField(
              controller: note,
              maxLength: 300,
              minLines: 2,
              maxLines: 3,
              decoration: InputDecoration(
                labelText: 'تێبینی (ئارەزوومەندانە)',
                alignLabelWithHint: true,
                filled: true,
                fillColor: AttSheetFrame.soft,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    final text = note.text;
    note.dispose();
    if (ok != true || !mounted) return;
    try {
      final r = await _move(
        () => AttendanceService.assignWorker(
          w.workerId,
          to,
          date: _day,
          shift: shift,
          note: text,
          name: w.name,
          from: team.name,
          to: names[to] ?? '',
          hasPhone: w.hasPhone,
        ),
      );
      await _afterAssign(
        r,
        '${w.name} بۆ ئەمڕۆ گوازرایەوە بۆ «${names[to]}» ✅',
      );
    } catch (e) {
      debugPrint('⚠️ transfer: $e');
      if (mounted) {
        attSnack(context, friendlyError(e), ok: false);
      }
    }
  }

  /// [ask]: پێشتر پرسیار کراوە («جێگرەوەکەی لاببە»)
  Future<void> _cancelAssignment(AttRosterEntry w, {bool ask = true}) async {
    final id = w.assignmentId, shift = _shift;
    if (shift == null || _moving || _whileSending()) return;
    if (ask) {
      final ok = await attConfirm(
        context,
        title: w.isLent ? 'هەڵوەشاندنەوەی گواستنەوە' : 'هەڵوەشاندنەوەی جێگرەوە',
        message: w.isLent ? '${w.name} دەگەڕێتەوە بۆ لیستی تیمی ئێرە.' : '${w.name} دەگەڕێتەوە بۆ لیستی تیمی خۆی.',
        action: w.isLent ? 'بیگەڕێنەوە' : 'لابردنی جێگرەوە',
      );
      if (!ok || !mounted) return;
    }
    try {
      final r = await _move(() async {
        // 📴 هێشتا نەگەیشتووەتە سێرڤەر: هەر لە مۆبایلەکەدا لادەبرێت
        if (id == null) return await AttendanceService.dropQueuedMove(w.workerId, shift) ? 'ok' : 'gone';
        return AttendanceService.cancelAssignment(id);
      });
      if (r == 'gone') {
        if (!mounted) return;
        attSnack(context, 'ئەم گواستنەوەیە هەر ئێستا نێردرا؛ دووبارە هەڵیبوەشێنەوە', kind: AttToast.info);
        await _load();
        return;
      }
      await _afterAssign(r, 'هەڵوەشێنرایەوە ✅');
    } catch (e) {
      if (mounted) {
        attSnack(context, friendlyError(e), ok: false);
      }
    }
  }

  Future<bool> _confirmLeave() async {
    if (!_dirty) return true;
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('نەنێردراوە'),
          content: Text(
            _drafts
                ? 'لیستەکە هێشتا نەنێردراوە. نیشانەکانت هەڵدەگیرێن، بەڵام تا «ناردن» دانەگریت هیچ تۆمار ناکرێت.'
                : 'گۆڕانکارییەکانت نەنێردراون. دەتەوێت بەبێ ناردن بڕۆیت؟',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('مانەوە'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ڕۆیشتن'),
            ),
          ],
        ),
      ),
    );
    return leave == true;
  }

  @override
  Widget build(BuildContext context) {
    final teams = _teams;
    return PopScope(
      canPop: !_dirty && !(widget.home && _listOpen),
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || closeAppMenu(_shell)) return;
        if (widget.home && _listOpen) return _closeList();
        if (await _confirmLeave() && context.mounted) {
          _dirty = false;
          final nav = Navigator.of(context);
          // شاشەی سەرەکیی چاودێر: هیچ پەڕەیەک لە پشتیەوە نییە، ئەپەکە دادەخرێت
          nav.canPop() ? nav.pop() : unawaited(SystemNavigator.pop());
        }
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          key: _shell,
          backgroundColor: AppColors.paper,
          extendBodyBehindAppBar: _atHome,
          appBar: _atHome ? HomeBar(name: _myName) : ProBar(
            leading: widget.adminMode
                ? null
                : widget.home
                ? IconButton(
                    key: const Key('list-back'),
                    tooltip: 'پەڕەی سەرەکی',
                    icon: const Icon(Icons.arrow_back_rounded),
                    onPressed: _closeList,
                  )
                : const AppMenuButton(),
            title: ProBarTitle(widget.adminMode && _team != null
                      ? _team!.name
                      : widget.home
                      ? 'لیستی ئەمڕۆ'
                      : 'ژینگەپارێزی کەلار', subtitle: _pastDay
                      ? 'ئامادەبوونی ${AttendanceService.dmy(widget.date!)}'
                      : 'ئامادەبوونی ئەمڕۆ'),
            actions: [
              // ⏻ دەوامی خۆم و ⟳ نوێکردنەوە دیارن؛ هەموو شتەکانی تر لە «☰» دان (بە ناو و ئایکۆن)
              if (widget.me?.workerId != null && !widget.adminMode)
                ListenableBuilder(
                  listenable: DutyService.instance,
                  builder: (context, _) => _dutyChip(),
                ),
              IconButton(
                tooltip: 'نوێکردنەوە',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
            ],
          ),
          drawer: widget.adminMode
              ? null
              : AppDrawer(
                  name: widget.me?.name ?? '',
                  role: 'چاودێر',
                  place: _team?.name ?? '',
                  sections: _menuSections,
                  counts: () => {'receipts': ReceiptService.pending.value},
                  stayOpen: _pages,
                  onSelect: _menu,
                  settings: SettingsRole.supervisor,
                  help: const [
                    HelpRole.supervisor,
                    HelpRole.worker,
                    HelpRole.driver,
                    HelpRole.store,
                    HelpRole.workshop,
                  ],
                ),
          body: _atHome ? _homeBody() : WideBody(maxWidth: 980, child: teams == null
              ? (_error != null
                    ? attErrorView(_error!, _init)
                    : const Center(child: CircularProgressIndicator()))
              : teams.isEmpty
              ? _noTeam()
              : widget.adminMode
              ? _body(teams)
              : Column(children: [
                  // لە پەڕەی سەرەکیدا هەن
                  if (!widget.home) ...const [AnnouncementBar(), PushOffHint(), ReceiptsBanner()],
                  Expanded(child: (_wasGated = _dutyFirst) ? _dutyGate() : _body(teams)),
                ])),
          bottomNavigationBar: _atHome || _dutyFirst ? null : _bottomBar(),
        ),
      ),
    );
  }

  final _shell = GlobalKey<ScaffoldState>();

  /// ئەو کردارانەی پەڕەیەک دەکەنەوە: دوای گەڕانەوە، ☰ هێشتا لە هەمان شوێن کراوەیە
  static const _pages = {
    'duty',
    'receipts',
    'profile',
    'myaccount',
    'myqr',
    'requests',
    'leaves',
    'announce',
    'swaps',
    'lots',
    'complain',
    'store',
    'workshop',
  };

  /// ☰ هەموو بەشەکانی چاودێر
  List<SheetSection> get _menuSections => [
    // نەخشە، سکاڵا، ئۆتۆمبێل و وێنەی سەرەکی تەنها بۆ سەرپەرشتیارن
    SheetSection('تیمەکەم', [
      if (_team != null && _features.supervisorRequests)
        SheetAction(
          'requests',
          Icons.person_add_alt_1_rounded,
          'داواکارییەکان',
          color: attBlue,
        ),
      if (_teams?.isNotEmpty ?? false)
        const SheetAction(
          'leaves',
          Icons.event_busy_rounded,
          'مۆڵەتەکان',
          color: Color(0xFF2B57A8),
        ),
      if (_teams?.isNotEmpty ?? false)
        const SheetAction(
          'announce',
          Icons.campaign_rounded,
          'ئاگاداری بۆ تیمەکەم',
          color: Color(0xFF14663F),
        ),
      const SheetAction(
        'swaps',
        Icons.car_crash_rounded,
        'گۆڕینی ئۆتۆمبێل',
        color: Color(0xFF4B3F8F),
      ),
      const SheetAction(
        'lots',
        Icons.inventory_2_rounded,
        'کەرەستەی لای من',
        color: AppColors.brandDeep,
      ),
    ]),
    SheetSection('مەخزەن و وەرشە', [
      if (_storeKeeper)
        SheetAction(
          'store',
          Icons.warehouse_rounded,
          'مەخزەن',
          color: AppColors.fuel,
        ),
      if (_workshop)
        const SheetAction(
          'workshop',
          Icons.car_repair_rounded,
          'وەرشە',
          color: Color(0xFF2F4A5C),
        ),
    ]),
    SheetSection('بۆ چاپ (PDF)', [
      if (_team != null) ...[
        SheetAction(
          'month0',
          Icons.fact_check_rounded,
          'لیستی ئەم مانگە',
        ),
        SheetAction(
          'month-1',
          Icons.history_rounded,
          'لیستی مانگی پێشوو',
          color: AppColors.muted,
        ),
      ],
    ]),
    SheetSection('هەژمارەکەم', [
      if (widget.me?.workerId != null)
        SheetAction(
          'duty',
          Icons.timer_rounded,
          'دەوامی من',
          subtitle: DutyService.instance.active ? 'لە دەوامدایت' : 'دەستپێکردن و کۆتاییهێنانی دەوامی خۆت',
          color: attGreen,
        ),
      if (widget.staffId != null)
        const SheetAction(
          'profile',
          Icons.account_circle_rounded,
          'پرۆفایلەکەم',
        ),
      if (widget.staffId != null && widget.me != null)
        SheetAction(
          'myaccount',
          Icons.receipt_long_rounded,
          'مووچە و لێبڕینەکانم',
          color: Color(0xFF2B6CB0),
        ),
      if (widget.staffId != null)
        SheetAction(
          'myqr',
          Icons.qr_code_2_rounded,
          'QR ـی ناسنامەکەم',
          color: AppColors.fuel,
        ),
      SheetAction(
        'receipts',
        Icons.move_to_inbox_rounded,
        'وەرگرتنەکانم',
        color: AppColors.warn,
      ),
      if (_features.staffComplaints)
        const SheetAction(
          'complain',
          Icons.record_voice_over_rounded,
          'سکاڵا بۆ سەرپەرشتیار',
          color: Color(0xFFB3261E),
        ),
    ]),
  ];

  Future<void> _menu(String v) async {
    final nav = Navigator.of(context);
    switch (v) {
      case 'duty':
        await _openMyDuty();
      case 'complain':
        await nav.push(MaterialPageRoute(builder: (_) => const StaffComplaintScreen()));
      case 'receipts':
        await nav.push(MaterialPageRoute(builder: (_) => const ReceiptsScreen()));
        ReceiptService.refresh();
      case 'myaccount':
        await nav.push(
          MaterialPageRoute(builder: (_) => MyAccountScreen(me: widget.me!)),
        );
      case 'myqr':
        await showIdentityQr(
          context,
          workerId: widget.staffId!,
          name: widget.me?.workerName.isNotEmpty ?? false
              ? widget.me!.workerName
              : (widget.me?.label ?? ''),
          sub: widget.me?.workerTeamName ?? '',
        );
      case 'profile':
        await nav.push(
          MaterialPageRoute(
            builder: (_) => WorkerProfileScreen(
              workerId: widget.staffId!,
              mode: ProfileMode.self,
              teams: _teams ?? const [],
              shifts: _shifts,
              shiftHours: {
                for (final s
                    in widget.me?.workerShifts ?? const <WorkerShift>[])
                  if (attShiftHours(s).isNotEmpty) s.key: attShiftHours(s),
              },
            ),
          ),
        );
      case 'month0':
        await _exportMonthSheet(0);
      case 'month-1':
        await _exportMonthSheet(-1);
      case 'announce':
        await nav.push(MaterialPageRoute(
          builder: (_) => AnnouncementsScreen(teams: _teams ?? const [], supervisor: true),
        ));
      case 'swaps':
        await nav.push(
          MaterialPageRoute(builder: (_) => const VehicleSwapsScreen()),
        );
        if (mounted) setState(() => _swapTick++);
      case 'lots':
        await nav.push(
          MaterialPageRoute(builder: (_) => const StoreLotsScreen()),
        );
        if (mounted) setState(() => _swapTick++);
      case 'requests':
        await nav.push(
          MaterialPageRoute(
            builder: (_) =>
                AttendanceRequestsScreen(team: _team!, shifts: _shifts),
          ),
        );
      case 'leaves':
        await nav.push(
          MaterialPageRoute(
            builder: (_) => Scaffold(
              appBar: AppBar(title: const Text('مۆڵەتەکان')),
              body: LeavesTab(
                teams: _teams ?? const [],
                shifts: _shifts,
                checker: true,
              ),
            ),
          ),
        );
      case 'store':
        await nav.push(MaterialPageRoute(builder: (_) => const StoreScreen()));
      case 'workshop':
        await nav.push(
          MaterialPageRoute(builder: (_) => const WorkshopScreen()),
        );
    }
  }

  Widget _noTeam() => attEmptyView(
    Icons.lock_outline_rounded,
    'تۆ وەک چاودێری هیچ تیمێک دانەنراویت.\nبا بەڕێوەبەر لە بەشی «بەکارهێنەران» تیمەکەت دیاری بکات.',
  );

  Widget _teamPills(List<AttTeam> teams) => SizedBox(
    height: 42,
    child: ListView(
      scrollDirection: Axis.horizontal,
      children: [
        for (final t in teams)
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 8),
            child: _Pill(label: t.name, selected: _team?.key == t.key, onTap: () => _openList(team: t)),
          ),
      ],
    ),
  );

  Widget _shiftTabs(Color color) => Container(
    padding: const EdgeInsets.all(4),
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(AppRadius.lg)),
    child: Row(
      children: [
        for (final sh in _shifts)
          Expanded(
            child: _ShiftTab(
              label: sh.name,
              evening: sh.key == 'evening',
              selected: _shift == sh.key,
              onTap: () => _openList(shift: sh.key),
            ),
          ),
      ],
    ),
  );

  // ── پەڕەی سەرەکی ─────────────────────────────────────────────────

  String get _myName => (widget.me?.workerName.isNotEmpty ?? false) ? widget.me!.workerName : (widget.me?.label ?? '');

  void _closeList() {
    _searchFocus.unfocus();
    _search.clear();
    setState(() {
      _query = '';
      _listOpen = false;
    });
  }

  /// دەوامی خۆی لە ژێر لۆگۆکەیە: هەمان دوگمە و پشکنینی «دەوامی من»
  Widget _homeBody() {
    _wasGated = _dutyFirst;
    _wasOn = DutyService.instance.active;
    final me = widget.me;
    final mine = _features.selfAttendance || (me?.selfAttendance ?? false) || _features.supervisorDutyFirst;
    if (me?.workerId == null || me!.workerShifts.isEmpty || !(mine || _wasOn)) {
      return _homePage(context, const HomeWork());
    }
    return _features.faceReference && me.workerFaceStatus != 'approved'
        ? FaceRefGate(me: me, builder: _homePage)
        : DutyPanel(me: me, builder: _homePage, onDetails: _openMyDuty);
  }

  Widget _homePage(BuildContext context, HomeWork work) {
    final teams = _teams ?? const <AttTeam>[];
    return HomeBody(
      hero: HomeHero(
        name: _myName,
        small: true,
        chips: ['چاودێر', if (teams.length > 2) '${teams.length} تیم' else for (final t in teams) t.name],
        code: widget.staffId == null ? null : identityNumber(widget.staffId!),
        onCode: () => _menu('myqr'),
        work: work,
      ),
      children: [
        const AnnouncementBar(margin: EdgeInsets.only(top: 12)),
        const PushOffHint(margin: EdgeInsets.only(top: 12)),
        const ReceiptsBanner(card: true),
        ...work.top,
        KeyedSubtree(key: const ValueKey('k-list'), child: _listCard()),
        SupervisorTiles(
          key: const ValueKey('k-tiles'),
          parts: {
            if (teams.isNotEmpty) 'leaves',
            if (_team != null && _features.supervisorRequests) 'requests',
            'lots',
            'swaps',
            if (_storeKeeper) 'store',
            if (_workshop) 'workshop',
          },
          onOpen: _menu,
        ),
        ...work.mid,
        if (widget.staffId != null && widget.me != null)
          HomeMonthCard(
            key: const ValueKey('k-month'),
            workerId: widget.staffId,
            brief: true,
            onTap: () => _menu('myaccount'),
          ),
        ...work.bottom,
      ],
    );
  }

  /// 📋 «لیستی ئەمڕۆ»: دۆخی ناردن، ژمارەکان و دوگمەی کردنەوە
  Widget _listCard() {
    final teams = _teams, roster = _roster, status = _status;
    if (teams == null || teams.isEmpty) {
      return HomeCard(children: [
        if (teams != null)
          _noTeam()
        else if (_error != null)
          attErrorView(_error!, _init)
        else
          const SizedBox(height: 180, child: Center(child: CircularProgressIndicator())),
      ]);
    }
    final (tag, color, icon) = _queued != null
        ? ('چاوەڕێی ئینتەرنێت', AppColors.warn, Icons.cloud_off_rounded)
        : _sent
        ? ('نێردراوە', AppColors.present, Icons.check_circle_rounded)
        : _missed
        ? ('نەنێردرا', AppColors.absent, Icons.error_outline_rounded)
        : _restDay != null && !_fridayWork
        ? ('ئەمڕۆ پشووە', AppColors.leave, Icons.beach_access_rounded)
        : ('هێشتا نەنێردراوە', AppColors.warn, Icons.schedule_rounded);
    final sentAt = status?.submittedAt;
    return HomeCard(
      border: AppColors.brand.withValues(alpha: .5),
      children: [
        HomeHead(
          Icons.fact_check_rounded,
          'لیستی ئەمڕۆ',
          tag: roster == null || roster.isEmpty ? null : ProTag(tag, color: color, icon: icon),
        ),
        const SizedBox(height: 2),
        Text(
          [
            _team?.name ?? '',
            if (_shifts.length == 1) _shifts.first.name,
            if (_sent && sentAt != null)
              'نێردرا ${attClock(sentAt)}'
            else if (!_closed && status != null && status.deadline.isNotEmpty)
              'تا ${attPretty(status.deadline)} بینێرە',
          ].where((t) => t.isNotEmpty).join(' • '),
          style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted),
        ),
        if (teams.length > 1) ...[const SizedBox(height: 10), _teamPills(teams)],
        if (_shifts.length > 1) ...[const SizedBox(height: 10), _shiftTabs(AppColors.wash)],
        if (roster == null)
          _error != null
              ? attErrorView(_error!, _load)
              : const SizedBox(height: 84, child: Center(child: CircularProgressIndicator()))
        else if (roster.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(
              'هیچ کرێکارێک لەم شەفتەدا نییە',
              style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w700, color: AppColors.muted),
            ),
          )
        else
          HomeCounts(_homeCounts(roster)),
        if (_dirty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: _hint(Icons.edit_note_rounded, 'نیشانەکانت هێشتا نەنێردراون.', color: attOrange),
          ),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: const Key('open-list'),
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            backgroundColor: AppColors.fill(AppColors.brand),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
          ),
          onPressed: () => setState(() => _listOpen = true),
          icon: const Icon(Icons.checklist_rtl_rounded, size: 26),
          label: const Text('لیستەکە بکەرەوە', style: TextStyle(fontSize: AppText.xl, fontWeight: FontWeight.w900)),
        ),
      ],
    );
  }

  /// هەمان ژمارەکانی سەرەوەی لیستەکە
  List<(String, String, Color)> _homeCounts(List<AttRosterEntry> all) {
    final roster = _active(all);
    final leave = roster.where((r) => r.onLeave).length;
    final total = ('${roster.length}', 'کارمەند', AppColors.brand);
    final off = [if (leave > 0) ('$leave', 'مۆڵەت', AppColors.leave)];
    if (_missed && !_dirty) return [total, ...off]; // هیچ شتێک تۆمار نەکراوە
    if (_autoMode) {
      int n(AppPresence p) => roster.where((r) => _dayPresence(r) == p).length;
      final waiting = n(AppPresence.waiting);
      return [
        total,
        ('${n(AppPresence.came)}', 'هاتوون', AppColors.present),
        if (waiting > 0) ('$waiting', 'چاوەڕێ', AppColors.warn),
        ('${n(AppPresence.notCame)}', 'نەهاتوون', AppColors.absent),
        ...off,
      ];
    }
    final absent = roster.where((r) => !r.onLeave && _absent.contains(r.workerId)).length;
    final here = roster.length - leave - absent;
    // پشوو: نەهاتن ئامادەنەبوون نییە
    if (_invert) return [total, ('$here', 'هاتوون', AppColors.present), ...off];
    return [
      total,
      ('$here', 'ئامادە', AppColors.present),
      ('$absent', 'ئامادەنەبوون', AppColors.absent),
      ...off,
    ];
  }

  Widget _body(List<AttTeam> teams) {
    final roster = _roster;
    final q = _query.trim();
    final shown = roster
        ?.where((r) => q.isEmpty || quickMatches(q, r.name))
        .where(_matches)
        .where((r) => _job == null || r.isDriver == (_job == 'driver'))
        .toList();
    final ready = roster != null && roster.isNotEmpty;
    return Column(children: [
      // لیستی بەتاڵ یان هەڵە: هیچ ناوێک نییە بۆ گەڕان
      if (ready || (roster == null && _error == null)) _searchBar(),
      if (_moving) const LinearProgressIndicator(key: Key('moving'), minHeight: 3),
      Expanded(child: RefreshIndicator(
      onRefresh: () async {
        setState(() => _swapTick++);
        await _load();
      },
      child: CustomScrollView(
        controller: _scroll,
        slivers: [
          // لە کاتی گەڕاندا دەشاردرێنەوە، تا ناوە دۆزراوەکان ڕاستەوخۆ لە ژێر گەڕانەکەدا بن
          SliverOffstage(
            offstage: q.isNotEmpty && ready && _error == null,
            sliver: SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 0),
            sliver: SliverList.list(
              children: [
                // لە پەڕەی سەرەکیدا دوگمەی خۆیان بە ژمارەوە هەیە
                if (!widget.adminMode && !widget.home) ...[
                  SwapPendingBanner(key: ValueKey('swapb-$_swapTick')),
                  MyLotsBanner(key: ValueKey('lotsb-$_swapTick')),
                ],
                if (teams.length > 1)
                  _teamPills(teams)
                else if (!widget.adminMode)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _team?.name ?? '',
                        style: TextStyle(
                          fontFamily: AppTheme.display,
                          fontSize: AppText.h2,
                          fontWeight: FontWeight.w800,
                          height: 1.2,
                        ),
                      ),
                      Text(
                        [
                          if (_shifts.length == 1) _shifts.first.name,
                          kuLongDate(_day),
                        ].join(' • '),
                        style: TextStyle(
                          color: AppColors.muted,
                          fontSize: AppText.md,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: 10),
                if (_shifts.length > 1)
                  _shiftTabs(AppColors.surface),
                const SizedBox(height: 12),
                // چاودێر خۆی: ناردنی لیستی غیابات = ئامادەبوونی خۆی (لەگەڵ شوێنی ناردن) — کارتی جیا نییە
                if (widget.me?.workerId != null && !widget.adminMode)
                  _myDutyBanner(),
                if (_status != null) _statusCard(_status!),
                if (_error != null) attErrorView(_error!, _load),
                if (roster == null && _error == null)
                  const Padding(
                    padding: EdgeInsets.all(40),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (roster != null && roster.isEmpty)
                  attEmptyView(
                    Icons.groups_rounded,
                    'هیچ کرێکارێک لەم شەفتەدا نییە.\nلە دوگمەی سەرەوە داوای زیادکردن بنێرە.',
                  ),
              ],
            ),
          )),
          // فلتەرەکان: کاتی سکرۆڵ بۆ خوارەوە دەشاردرێنەوە (ناوی زیاتر دیار دەبێت)،
          // بە کەمێک سکرۆڵ بۆ سەرەوە یەکسەر دەگەڕێنەوە. بەرزییەکەی بە ناوەڕۆکەکەی خۆیەتی (بێ بۆشایی).
          if (ready)
            SliverFloatingHeader(
              child: Container(
                color: AppColors.paper,
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 6),
                child: _filterPills(roster),
              ),
            ),
          if (ready)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
              sliver: SliverList.list(
                children: [
                  if (q.isEmpty || _job != null) _jobBar(roster),
                  if (q.isEmpty) ...[
                  _lentBanner(roster),
                  _summary(roster),
                  if (_canAssign && !_closed)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: AppColors.fg(attBlue),
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _moving ? null : _addSubstitute,
                        icon: const Icon(Icons.person_add_alt_rounded),
                        label: const Text('زیادکردنی جێگرەوە لە تیمێکی تر'),
                      ),
                    ),
                  if (_fridayWork)
                    Container(
                      key: const Key('friday-work'),
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: attGreen.withValues(alpha: 0.10),
                        border: Border.all(color: attGreen.withValues(alpha: 0.6)),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Icon(Icons.add_task_rounded, size: 20, color: AppColors.fg(attGreen)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'هەینییە و «${_team!.name}» کار دەکات. وەک ڕۆژانی تر لەسەر ناوی ئەوانە بدە کە نەهاتوون.\n'
                            'ئامادە بوو: هەینییەکەی + یەک ئیزافی. نەهات: تەنها هەینییەکەی.',
                            style: TextStyle(fontWeight: FontWeight.w800, height: 1.5, color: AppColors.fg(attGreen)),
                          ),
                        ),
                      ]),
                    )
                  else if (_restDay != null)
                    Container(
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: attOrange.withValues(alpha: 0.12),
                        border: Border.all(color: attOrange),
                        borderRadius: BorderRadius.circular(AppRadius.md),
                      ),
                      child: Text(
                        _invert
                            ? 'ئەمڕۆ پشووە ($_restDay). تەنها لەسەر ناوی ئەوانە بدە کە هاتوون — هەر کەسێک بێت ڕۆژێکی ئیزافی بۆ هەژمار دەکرێت. '
                                  'ئەوانەی نەهاتوون ئامادەنەبوون نین.'
                            : 'ئەمڕۆ پشووە ($_restDay). وەک ڕۆژانی تر لەسەر ناوی ئەوانە بدە کە نەهاتوون. '
                                  'نەهاتنی ئەمڕۆ لە مووچە کەم ناکرێتەوە'
                                  '${FeatureService.current.value.saturdayTakesFriday ? ' — مەگەر سبەی (شەممە) ئامادەنەبوون بێت' : ''}.',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg(Color(0xFF9A3F0B)),
                        ),
                      ),
                    )
                  else if (_phase2 && !_autoMode)
                    Text(
                      'لەسەر ناوی نەهاتووەکان بدە؛ ئەوانی تر ئامادە دەبن.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: AppText.sm,
                      ),
                    ),
                  SizedBox(key: _namesTop, height: 6),
                  ],
                  if (shown!.isEmpty && (_filter != null || q.isNotEmpty))
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          _filter == null && _job == null ? 'هیچ ناوێک بەم شێوەیە نییە' : 'کەس لەم بەشەدا نییە',
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      ),
                    ),
                  for (final (title, sub, icon, list) in _sections(shown))
                    if (list.isNotEmpty) ...[
                      if (title.isNotEmpty) _listHeader(title, sub, icon, list.length),
                      for (final (i, w) in list.indexed) _workerTile(w, i + 1),
                    ],
                ],
              ),
            ),
        ],
      ),
      )),
    ]);
  }

  /// 🔎 گەڕان لە سەرەوە جێگیرە: لەگەڵ سکرۆڵی لیستەکە ناجوڵێت و ناشاردرێتەوە
  Widget _searchBar() => Padding(
    padding: const EdgeInsets.fromLTRB(14, 6, 14, 6),
    child: TextField(
      key: const Key('roster-search'),
      controller: _search,
      focusNode: _searchFocus,
      style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w700),
      decoration: InputDecoration(
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(vertical: 10),
        filled: true,
        fillColor: AppColors.surface,
        prefixIcon: const Icon(Icons.search_rounded),
        suffixIcon: _query.isEmpty
            ? null
            : IconButton(tooltip: 'داخستن', icon: const Icon(Icons.close_rounded), onPressed: _clearSearch),
        // لیستی قوفڵکراو یان پشوو: نیشانەکردنی نەهاتوو نییە
        hintText: _phase2 || _fixOnly || _invert ? 'گەڕان بە ناو' : 'ناوی ئەوەی نەهاتووە بنووسە',
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          borderSide: BorderSide(color: AppColors.line),
        ),
      ),
      onChanged: _setQuery,
    ),
  );

  /// فلتەرەکان وەک شریتێکی بچووک لە ژێر گەڕان (لە سەرەوە دەمێنێتەوە)
  List<(Object?, String, int, Color, String?)> _filterItems(List<AttRosterEntry> all) {
    final roster = _active(all);
    final items = <(Object?, String, int, Color, String?)>[];
    if (_phase2) {
      final counts = <AppPresence, int>{};
      for (final w in roster) {
        counts.update(_dayPresence(w), (v) => v + 1, ifAbsent: () => 1);
      }
      items.add((null, 'هەمووان', roster.length, AppColors.ink, null));
      for (final (p, label) in const [
        (AppPresence.came, 'هاتوون'),
        (AppPresence.waiting, 'چاوەڕێ'),
        (AppPresence.notCame, 'نەهاتوون'),
        (AppPresence.leave, 'مۆڵەت'),
        (AppPresence.noPhone, 'بێ ئەپ'),
      ]) {
        // فلتەرێکی هەڵبژێردراو لە ژێر دەستی چاودێردا ون نابێت (کە کات تەواو بوو، «چاوەڕێ» دەبێتە 0)
        if ((counts[p] ?? 0) > 0 ||
            p == AppPresence.came ||
            p == AppPresence.notCame ||
            p == _filter) {
          items.add((p, label, counts[p] ?? 0, presenceColor(p), null));
        }
      }
    } else if (_missed && !_dirty) {
      final leave = roster.where((r) => r.onLeave).length;
      items
        ..add((null, 'هەمووان', roster.length, AppColors.ink, null))
        ..add((
          'present',
          'تۆمار نەکراو',
          roster.length - leave,
          AppColors.muted,
          null,
        ));
      if (leave > 0) {
        items.add(('leave', 'مۆڵەت', leave, AppColors.leave, null));
      }
    } else {
      final leave = roster.where((r) => r.onLeave).length;
      final absent = roster
          .where((r) => !r.onLeave && _absent.contains(r.workerId))
          .length;
      items
        ..add((null, 'هەمووان', roster.length, AppColors.ink, null))
        ..add((
          'present',
          'ئامادە',
          roster.length - leave - absent,
          AppColors.present,
          null,
        ))
        ..add(('absent', 'نەهاتوو', absent, AppColors.absent, 'ئامادەنەبوون'));
      if (leave > 0) {
        items.add(('leave', 'مۆڵەت', leave, AppColors.leave, null));
      }
    }
    // 🔁 ئەوانەی ئەمڕۆ لە تیمێکی ترەوە هاتوون: ڕاستەوخۆ دوای «نەهاتوو»، تەنها کاتێک هەبن
    final subs = roster.where((r) => r.isBorrowed).length;
    if (subs > 0 || _filter == 'sub') {
      final at = items.indexWhere((i) => i.$1 == 'absent' || i.$1 == AppPresence.notCame);
      items.insert(at < 0 ? items.length : at + 1, ('sub', 'جێگرەوە', subs, attBlue, null));
    }
    // 🚚 ئەوانەی ئەمڕۆ چوونەتە تیمێکی تر (بۆ نموونە کابیسە): تەنها کاتێک هەبن
    final lent = [for (final r in all) if (r.isLent) r.lentTo!];
    if (lent.isNotEmpty || _filter == 'lent') {
      final to = lent.toSet();
      items.add(('lent', to.length == 1 ? 'چوونە ${to.single}' : 'چوونە تیمی تر', lent.length, attBlue, null));
    }
    return items;
  }

  Widget _filterPills(List<AttRosterEntry> all) {
    final items = _filterItems(all);
    final pills = [
      for (final (key, label, n, color, semantic) in items)
        Padding(
          padding: const EdgeInsetsDirectional.only(end: 6),
          child: _FilterPill(
            key: _phase2 ? null : ValueKey('stat-${key ?? 'all'}'),
            label: label,
            count: n,
            color: color,
            dot: key != null,
            semantic: _phase2 ? null : '${semantic ?? label} $n',
            selected: _filter == key,
            onTap: () => setState(() {
              _filter = _filter == key || key == null ? null : key;
              _held.clear();
            }),
          ),
        ),
    ];
    // 📱 مۆبایل: یەک دێڕ کە بە پەنجە بە لادا دەڕوات (نووسینی گەورە شریتەکە سێ دێڕ ناکات)
    if (MediaQuery.sizeOf(context).width < 600) {
      return MediaQuery.withClampedTextScaling(
        maxScaleFactor: 1.3,
        child: SingleChildScrollView(
          key: const Key('filter-row'),
          scrollDirection: Axis.horizontal,
          child: Row(children: pills),
        ),
      );
    }
    // کۆمپیوتەر: قەبارەی تەواو؛ ئەگەر جێ نەبوو دەچێتە دێڕی دووەم
    return Align(
      alignment: AlignmentDirectional.topStart,
      child: Wrap(spacing: 0, runSpacing: 6, children: pills),
    );
  }

  Widget _statusCard(AttStatus s) {
    final color = s.submitted || _queued != null ? attGreen : (!s.open ? attRed : attOrange);
    // 📱 شاشەی کورت: یەک دێڕ، تا ناوەکان لە سەرەتای شاشەکەدا دەربکەون
    if (MediaQuery.sizeOf(context).height < 720) return _statusLine(s, color);
    final by = s.submittedBy ?? '';
    final title = _queued != null
        ? 'هەڵگیرا لە ${attTime(_queued!.savedAt)}'
        : s.submitted
        ? 'نێردرا لە ${attTime(s.submittedAt!)}'
        : (!s.open ? 'کاتی ناردن تەواو بووە' : 'هێشتا نەنێردراوە');
    final sub = _queued != null
        ? 'قوفڵە. ئینتەرنێت نییە؛ کە هات خۆکار دەنێردرێت'
        : s.submitted
        ? '${s.absentCount} ئامادەنەبوون لە ${s.totalCount} کەس${_sent ? ' • قوفڵە' : ''}'
        : (!s.open
              ? (widget.adminMode
                    ? 'سەرپەرشتیار دەتوانێت بیگۆڕێت'
                    : 'پەیوەندی بە بەڕێوەبەرەوە بکە')
              : 'لەسەر ناوی ئامادەنەبووەکان بدە، پاشان «ناردن»');
    Widget chip(IconData icon, String text) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.wash,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: AppColors.muted),
          const SizedBox(width: 4),
          Flexible(child: Text(
            text,
            style: TextStyle(
              fontSize: AppText.md,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          )),
        ],
      ),
    );
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        border: BorderDirectional(start: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: color.withValues(alpha: .12),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
                child: Icon(
                  _sent
                      ? Icons.lock_rounded
                      : !s.open
                      ? Icons.lock_clock_rounded
                      : (s.submitted
                            ? Icons.task_alt_rounded
                            : Icons.schedule_rounded),
                  color: AppColors.fg(color),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: AppText.lg,
                        color: AppColors.fg(color),
                      ),
                    ),
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: AppText.md,
                        color: AppColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              chip(Icons.today_rounded, AttendanceService.dmy(s.date)),
              chip(Icons.access_time_rounded, 'ئێستا ${attPretty(s.now)}'),
              if (s.deadline.isNotEmpty)
                chip(Icons.timer_outlined, 'کۆتا کات ${attPretty(s.deadline)}'),
              if (s.submitted && by.isNotEmpty) chip(Icons.person_rounded, by),
              if (s.receivedAt != null) chip(Icons.cloud_off_rounded, 'بێ ئینتەرنێت • گەیشت ${attTime(s.receivedAt!)}'),
              if (s.deviceTime) chip(Icons.schedule_rounded, 'کاتی مۆبایل'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _statusLine(AttStatus s, Color color) {
    final title = _queued != null
        ? 'هەڵگیرا لە ${attTime(_queued!.savedAt)} • قوفڵە'
        : s.submitted
        ? 'نێردرا لە ${attTime(s.submittedAt!)}${_sent ? ' • قوفڵە' : ''}'
        : (!s.open ? 'کاتی ناردن تەواو بووە' : 'هێشتا نەنێردراوە');
    final facts = [
      if (s.submitted) '${s.absentCount} ئامادەنەبوون لە ${s.totalCount}',
      if (!s.submitted && s.deadline.isNotEmpty) 'کۆتا کات ${attPretty(s.deadline)}',
      if (s.submitted && (s.submittedBy ?? '').isNotEmpty) s.submittedBy!,
      if (s.receivedAt != null) 'بێ ئینتەرنێت',
    ];
    return Container(
      key: const Key('status-line'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: BorderDirectional(start: BorderSide(color: color, width: 4)),
      ),
      child: Row(children: [
        Icon(
          _sent ? Icons.lock_rounded : (!s.open ? Icons.lock_clock_rounded : (s.submitted ? Icons.task_alt_rounded : Icons.schedule_rounded)),
          color: AppColors.fg(color),
          size: 22,
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.fg(color))),
            if (facts.isNotEmpty)
              Text(facts.join(' • '), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
          ]),
        ),
      ]),
    );
  }

  AppPresence _presence(AttRosterEntry w) => appPresence(
    onLeave: w.onLeave,
    hasPhone: w.hasPhone,
    started: w.startedAt != null,
  );

  /// بۆ ژمارە و فلتەر: لە دۆخی خۆکار هەمووان «هات/نەهات»ن (لیستی چاودێر بەپێی نیشانەی چاودێر)
  AppPresence _dayPresence(AttRosterEntry w) {
    if (_hasTime(w) && !_absent.contains(w.workerId)) return AppPresence.waiting;
    final p = _presence(w);
    // نیشانەی «ئامادەنەبوو»ی چاودێر هەمیشە دەژمێردرێت (بێ مۆبایلیش)
    if (!_autoMode) return p != AppPresence.leave && _absent.contains(w.workerId) ? AppPresence.notCame : p;
    if (p == AppPresence.noPhone) {
      return _absent.contains(w.workerId)
          ? AppPresence.notCame
          : AppPresence.came;
    }
    if (p == AppPresence.came && _absent.contains(w.workerId)) {
      return AppPresence.notCame;
    }
    // بەبێ دوگمە، بە دەست تۆمار کراوە
    if (p == AppPresence.notCame && w.present == true && !_absent.contains(w.workerId)) {
      return AppPresence.came;
    }
    return p;
  }

  /// ئەپ و نیشانەی چاودێر یەک ناڵێن؟ (هات بەڵام ئامادەنەبوون، یان نەهات بەڵام ئامادە)
  bool _mismatch(AttRosterEntry w) {
    if (w.isLent || !_phase2 || _auto(w)) return false;
    final p = _presence(w);
    final absent = _absent.contains(w.workerId);
    return (p == AppPresence.came && absent) ||
        (p == AppPresence.notCame && !absent && !_hasTime(w));
  }

  /// سوور و هێشتا نیشانە نەکراو: دوگمەی دانەگرتووە و کاتی نەماوە
  bool _unmarked(AttRosterEntry w) =>
      _presence(w) == AppPresence.notCame && !_hasTime(w) && !_absent.contains(w.workerId);

  /// هەموو ئەوانەی دوگمەیان دانەگرتووە (سوور) وەک ئامادەنەبوون نیشانە دەکات
  void _markNotCame() {
    final roster = _roster;
    if (roster == null || _closed || _whileSending()) return;
    final ids = [
      for (final w in _active(roster))
        if (_unmarked(w)) w.workerId,
    ];
    if (ids.isEmpty) return;
    _mark(ids, absent: true, rule: true); // ئەگەر یەکێکیان دوای ئەمە دەستی پێ کرد، نیشانەکەی لادەچێت
    attSnack(
      context,
      '${ids.length} کەس وەک ئامادەنەبوون نیشانە کران؛ پێش ناردن بیانپشکنە',
    );
  }

  /// قۆناغی ١: شریتی ڕێژە + ڕێنمایی (ژمارەکان و فلتەر لە شریتی سەرەوەن)
  Widget _phase1Summary(List<AttRosterEntry> all) {
    final roster = _active(all);
    final leave = roster.where((r) => r.onLeave).length;
    final absent = roster
        .where((r) => !r.onLeave && _absent.contains(r.workerId))
        .length;
    final present = roster.length - leave - absent;
    if (_missed && !_dirty) {
      return _ProgressCard(
        segments: [
          (roster.length - leave, AppColors.muted),
          (leave, AppColors.leave),
        ],
        headline: 'نەنێردراوە • ئامادەبوون تۆمار نەکراوە',
        children: [
          _hint(
            Icons.warning_amber_rounded,
            widget.adminMode
                ? 'هیچ لیستێک بۆ ئەم شەفتە نەنێردراوە. ئەگەر دەزانیت کێ هات و کێ نەهات، نەهاتووەکان نیشانە بکە و «ناردن» دابگرە.'
                : 'لیستی ئەم شەفتە نەنێردراوە و کاتی ناردن تەواو بووە. ئەم ڕۆژە بۆ کرێکاران وەک «تۆمار نەکراو» دەمێنێتەوە تا سەرپەرشتیار تۆماری بکات؛ پەیوەندی بە سەرپەرشتیارەوە بکە.',
          ),
        ],
      );
    }
    return _ProgressCard(
      segments: [
        (present, AppColors.present),
        (absent, AppColors.absent),
        (leave, AppColors.leave),
      ],
      headline: roster.isEmpty
          ? ''
          : '${(present * 100 / roster.length).round()}٪ ئامادە',
      children: [
        if (_sent)
          _hint(
            Icons.lock_rounded,
            'لیستەکە نێردراوە و قوفڵە. ئەگەر کەسێک بە هەڵە نیشانە کراوە، دەست لە ناوەکەی بدە و «داوای چاککردن» بنێرە بۆ بەڕێوەبەر.',
          )
        else _hint(
          Icons.info_outline_rounded,
          'تەنها نەهاتووەکان نیشانە بکە: ناوەکەی بگەڕێ و لەسەری بدە. ئەوانی تر خۆکار ئامادەن، پاشان «ناردن».',
        ),
        ..._twiceNote(roster),
      ],
    );
  }

  /// لە ژێر کورتەکەدا: کێ جێگرەوەی هەیە و هێشتا «ئامادە»یە
  List<Widget> _twiceNote(List<AttRosterEntry> roster) {
    final twice = [for (final w in roster) if (_paidTwice(w)) w.name];
    final names = '${twice.take(4).join('، ')}${twice.length > 4 ? ' و ${twice.length - 4}ی تر' : ''}';
    return [
      if (twice.isNotEmpty) ...[
        const SizedBox(height: 6),
        KeyedSubtree(
          key: const Key('paid-twice'),
          child: _hint(
            Icons.warning_amber_rounded,
            twice.length == 1
                ? '$names: جێگرەوەی هەیە، بەڵام خۆی وەک «ئامادە» ${_closed ? 'تۆمار کراوە' : 'ماوەتەوە'}. ئەگەر نەهاتووە، '
                      '${_fixOnly ? 'دەست لە ناوەکەی بدە و داوای چاککردن بنێرە.' : 'نیشانەی بکە.'}'
                : '$names: جێگرەوەیان هەیە، بەڵام خۆیان وەک «ئامادە» ${_closed ? 'تۆمار کراون' : 'ماونەتەوە'}. ئەگەر نەهاتوون، '
                      '${_fixOnly ? 'دەست لە ناوەکەیان بدە و داوای چاککردن بنێرە.' : 'نیشانەیان بکە.'}',
            color: attOrange,
          ),
        ),
      ],
    ];
  }

  /// بەشەکانی لیست: لە دۆخی خۆکاردا لیستی چاودێر / ئەوانەی خۆیان دەست پێ دەکەن؛ ئەگەرنا یەک لیست بێ سەردێڕ
  List<(String, String, IconData, List<AttRosterEntry>)> _sections(List<AttRosterEntry> shown) => !_autoMode
      ? [('', '', Icons.groups_rounded, shown)]
      : [
          (
            'لیستی چاودێر',
            'مۆبایلیان نییە یان ئەپەکەیان هێشتا ئامادە نییە؛ بە لیست دەنێردرێن',
            Icons.fact_check_rounded,
            [for (final w in shown) if (!w.hasPhone) w],
          ),
          (
            'خۆیان دەست پێ دەکەن',
            switch (_limit(shown.where((w) => w.hasPhone))) {
              null => 'کە دوگمەی کاریان داگرت، خۆکار ئامادە دەبن',
              final u when ServerClock.now().isAfter(u) => 'کاتی دەستپێکردن لە ${attClock(u)} تەواو بوو',
              final u => 'تا ${attClock(u)} کاتیان هەیە دوگمەی کار دابگرن',
            },
            Icons.phone_android_rounded,
            [for (final w in shown) if (w.hasPhone) w],
          ),
        ];

  /// 🚚 کرێکار / شۆفێر: دوو دوگمە لە ژێر فلتەرەکان؛ دووبارە دەستلێدان ← هەمووان
  Widget _jobBar(List<AttRosterEntry> all) {
    final roster = _active(all);
    final drivers = roster.where((r) => r.isDriver).length;
    if (drivers == 0 || drivers == roster.length) return const SizedBox.shrink();
    Widget pill(String key, String label, IconData icon, int n) {
      final on = _job == key;
      return Expanded(
        child: Material(
          key: ValueKey('job-$key'),
          color: on ? AppColors.fill(AppColors.brand) : AppColors.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            side: BorderSide(color: on ? Colors.transparent : AppColors.line),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => setState(() => _job = on ? null : key),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Icon(icon, size: 20, color: on ? Colors.white : AppColors.fg(AppColors.brand)),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text('$label  $n',
                        style: TextStyle(
                            fontWeight: FontWeight.w900, fontSize: AppText.md, color: on ? Colors.white : AppColors.ink)),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(children: [
        pill('worker', 'کرێکار', Icons.engineering_rounded, roster.length - drivers),
        const SizedBox(width: 8),
        pill('driver', 'شۆفێر', Icons.local_shipping_rounded, drivers),
      ]),
    );
  }

  Widget _listHeader(String title, String sub, IconData icon, int n) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
    child: Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: AppColors.mint,
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(icon, size: 18, color: AppColors.brand),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '$title ($n)',
                style: const TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: AppText.lg,
                ),
              ),
              if (sub.isNotEmpty)
              Text(
                sub,
                style: TextStyle(
                  fontSize: AppText.md,
                  color: AppColors.muted,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  Widget _hint(IconData icon, String text, {Color? color}) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Icon(icon, size: 16, color: color == null ? AppColors.muted : AppColors.fg(color)),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          style: TextStyle(
            fontSize: AppText.md,
            height: 1.45,
            color: color == null ? AppColors.muted : AppColors.fg(color),
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    ],
  );

  /// ڕوونکردنەوەی دۆخی خۆکار (یەکجار، نەک لەسەر هەر کرێکارێک)
  void _autoHelp() {
    final money = widget.adminMode || _features.supervisorAdjustments;
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('چۆن کار دەکات؟'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _hint(
                Icons.fact_check_rounded,
                'لیستی چاودێر: ئەوانەی مۆبایلیان نییە، یان ئەپەکەیان هێشتا ئامادە نییە (ئەکاونت، چوونە ژوورەوە یان وێنەی سەرەکی). '
                'تۆ نیشانەیان دەکەیت و دەیاننێریت. ئامادەبوونی خۆشت لەگەڵیدا دەچێت.',
              ),
              const SizedBox(height: 10),
              _hint(
                Icons.phone_android_rounded,
                'خۆیان دەست پێ دەکەن: کە گەیشتە لات و دوگمەی «دەستپێکردنی کار»ی داگرت، خۆکار ئامادە دەبێت. '
                'ئەگەر تا ${_features.lateIsAbsent ? '${_features.lateMinutes} خولەک دوای دەستپێکی شەفت' : 'کۆتایی شەفت'} دایینەگرێت، ئامادەنەبوو دەبێت.',
              ),
              const SizedBox(height: 10),
              _hint(
                Icons.touch_app_rounded,
                'هاتووە بەڵام مۆبایلەکەی کار ناکات؟ دەست لە ناوەکەی بدە: '
                '${_startsForOthers ? 'بە مۆبایلی خۆت دەستی پێ بکە، یان ' : ''}«هاتووە، مۆبایلەکەی کار ناکات» هەڵبژێرە.',
              ),
              if (money) ...[
                const SizedBox(height: 10),
                _hint(
                  Icons.remove_circle_outline_rounded,
                  'لێبڕین: سێ خاڵەکەی کەسەکە، پاشان «لێبڕین».',
                  color: attOrange,
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('تێگەیشتم'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _summary(List<AttRosterEntry> all) {
    if (!_phase2) return _phase1Summary(all);
    final roster = _active(all);
    final lent = all.length - roster.length;
    final borrowed = roster.where((r) => r.isBorrowed).length;
    final counts = <AppPresence, int>{};
    for (final w in roster) {
      counts.update(_dayPresence(w), (v) => v + 1, ifAbsent: () => 1);
    }
    final mismatches = roster.where(_mismatch).length;
    final notCame = counts[AppPresence.notCame] ?? 0;
    final came = counts[AppPresence.came] ?? 0;
    final waiting = counts[AppPresence.waiting] ?? 0;
    final red = roster.where(_unmarked).length;
    final limit = _limit(roster), over = limit != null && ServerClock.now().isAfter(limit);
    final withApp = roster.where((r) => r.hasPhone && !r.onLeave).length;
    return _ProgressCard(
      segments: [
        for (final p in AppPresence.values) (counts[p] ?? 0, presenceColor(p)),
      ],
      headline: _autoMode
          ? (roster.length - (counts[AppPresence.leave] ?? 0) <= 0
                ? ''
                : '$came لە ${roster.length - (counts[AppPresence.leave] ?? 0)} هاتوون  •  '
                  '${waiting > 0 ? '$waiting چاوەڕێ  •  ' : ''}$notCame نەهاتوون')
          : withApp <= 0
          ? ''
          : '$came لە $withApp دەستیان پێکردووە',
      children: [
        if (_autoMode)
          InkWell(
            borderRadius: BorderRadius.circular(AppRadius.sm),
            onTap: _autoHelp,
            child: Row(
              children: [
                Expanded(
                  child: _hint(
                    Icons.phone_android_rounded,
                    'تەنها نەهاتووەکانی «لیستی چاودێر» نیشانە بکە و بنێرە.',
                  ),
                ),
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.brand,
                ),
              ],
            ),
          ),
        if (limit != null) ...[
          const SizedBox(height: 6),
          _hint(
            over ? Icons.timer_off_rounded : Icons.timer_outlined,
            over
                ? 'کاتی دەستپێکردن لە ${attClock(limit)} تەواو بوو. ئەوەی دوای ئەو کاتە بێت، ئامادەنەبوو دەژمێردرێت.'
                : 'تا ${attClock(limit)} کاتی دەستپێکردنە. ئەوەی دوای ئەو کاتە بێت، ئامادەنەبوو دەژمێردرێت.',
            color: over ? attRed : attOrange,
          ),
        ],
        if (mismatches > 0) ...[
          const SizedBox(height: 6),
          _hint(
            Icons.warning_amber_rounded,
            '$mismatches کەس ناکۆکن — بیانپشکنە.',
            color: attOrange,
          ),
        ] else if (!_autoMode && waiting == 0) ...[
          const SizedBox(height: 6),
          _hint(
            Icons.verified_rounded,
            'هەمووی یەک دەگرنەوە.',
            color: attGreen,
          ),
        ],
        if (borrowed > 0 || lent > 0) ...[
          const SizedBox(height: 6),
          _hint(
            Icons.swap_horiz_rounded,
            [
              if (borrowed > 0) '$borrowed جێگرەوە لە تیمی تر',
              if (lent > 0) '$lent کەس ئەمڕۆ لە تیمێکی ترن',
            ].join('   •   '),
            color: attBlue,
          ),
        ],
        if (red > 0 && !_closed && !_autoMode) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                foregroundColor: AppColors.fg(attRed),
                backgroundColor: attRed.withValues(alpha: .09),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: _markNotCame,
              icon: const Icon(Icons.playlist_remove_rounded),
              label: Text('$red سوورەکە وەک ئامادەنەبوون نیشانە بکە'),
            ),
          ),
        ],
        ..._twiceNote(roster),
      ],
    );
  }

  Widget _assignMenu(AttRosterEntry w) => IconButton(
    tooltip: 'کردارەکان',
    icon: const Icon(Icons.more_vert_rounded),
    onPressed: () async {
      final a = await showActionSheet(
        context,
        header: SheetPersonHeader(
          name: w.name,
          pills: [if (w.phone.isNotEmpty) (w.phone, AppColors.muted)],
        ),
        sections: [
          SheetSection(null, [
            SheetAction(
              'calendar',
              Icons.calendar_month_rounded,
              'ڕۆژژمێری ئامادەنەبوون',
              subtitle: 'ئامادەبوون و ئامادەنەبوونی هەر ڕۆژێکی مانگ',
              color: attBlue,
            ),
            if (_canAssign && w.isLent)
              SheetAction(
                'cancel_assign',
                Icons.undo_rounded,
                'هەڵوەشاندنەوەی گواستنەوە',
                subtitle: 'دەگەڕێتەوە بۆ تیمی خۆی',
                color: attRed,
              ),
          ]),
        ],
      );
      if (a != null && mounted) _workerMenu(w, a);
    },
  );

  /// کرێکاری ئەم تیمە کە ئەمڕۆ لە تیمێکی ترە — خۆڵەمێشی، دەستکاری ناکرێت
  Widget _lentTile(AttRosterEntry w) => Card(
    margin: const EdgeInsets.symmetric(vertical: 2),
    color: attBlue.withValues(alpha: 0.06),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      side: BorderSide(color: attBlue.withValues(alpha: 0.45)),
    ),
    child: ListTile(
      onTap: () => _toggle(w),
      leading: Icon(Icons.swap_horiz_rounded, color: AppColors.fg(attBlue), size: 30),
      title: _nameLine(
        Text(
          w.name,
          style: TextStyle(
            fontSize: AppText.xl,
            fontWeight: FontWeight.w800,
            height: 1.3,
            color: AppColors.muted,
          ),
        ),
        'چووەتە لای ${w.lentTo}',
      ),
      subtitle: Text(
        'ئەمڕۆ چووەتە لای «${w.lentTo}»'
        '${w.replacesName == null ? '' : ' — لە شوێنی ${w.replacesName}'}'
        '\nلێرە ئامادەنەبوون نییە؛ ئامادەنەبوونەکەی لەوێ دەنێردرێت'
        '${w.assignmentId == null ? '\n📴 گواستنەوەکە کە ئینتەرنێت هات دەنێردرێت' : ''}',
        style: TextStyle(
          fontSize: AppText.md,
          fontWeight: FontWeight.w700,
          color: AppColors.fg(attBlue),
        ),
      ),
      isThreeLine: true,
      trailing: _assignMenu(w),
    ),
  );

  /// ناوی کرێکار و نیشانەیەکی شین لە تەنیشتی: ئەگەر پێکەوە جێیان نەبوو، نیشانەکە دەچێتە ژێر ناوەکە
  Widget _nameLine(Widget name, String badge) => Wrap(
    spacing: 6,
    runSpacing: 2,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      name,
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
        decoration: BoxDecoration(
          color: attBlue,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          badge,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: AppText.sm,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    ],
  );

  /// ئاگاداری سەرەوەی لیست: کێ لە تیمەکەت چووەتە تیمێکی تر
  Widget _lentBanner(List<AttRosterEntry> roster) {
    final lent = roster.where((r) => r.isLent).toList();
    if (lent.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: attBlue.withValues(alpha: 0.10),
        border: Border.all(color: attBlue.withValues(alpha: 0.5)),
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ئەمڕۆ ${lent.length} کرێکارت چووەتە تیمێکی تر:',
            style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(attBlue)),
          ),
          for (final w in lent)
            Text(
              '• ${w.name} ← چووەتە لای ${w.lentTo}${w.replacesName == null ? '' : ' (لە شوێنی ${w.replacesName})'}',
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
        ],
      ),
    );
  }

  Widget _workerTile(AttRosterEntry w, [int? n]) {
    if (w.isLent) return _lentTile(w);
    final absent = _absent.contains(w.workerId);
    final auto = _auto(w);
    final hasTime = _hasTime(w), late = _notStarted(w) && !hasTime;
    final p = auto || hasTime ? _dayPresence(w) : _presence(w);
    // قۆناغی ١: ڕەنگ تەنها بەپێی نیشانەی چاودێرە (ئەپی کرێکار بەکارنایەت)
    final color = _phase2
        ? presenceColor(p)
        : (w.onLeave
              ? attBlue
              : (absent
                    ? attRed
                    : (!_dirty && _missed ? AppColors.muted : attGreen)));
    final mismatch = _mismatch(w);
    // 📱 هێشتا دوگمەی کاری دانەگرتووە: چاوەڕێ (نە ئامادە، نە ئامادەنەبوو)
    final waiting = _waiting(w) || (hasTime && !absent);
    // دۆخی خۆکار: تەنها یەک دێڕی کورت (ڕوونکردنەوەکە یەکجار لە سەرەوەی بەشەکەیە)
    final autoText = !auto
        ? null
        : absent
        ? (w.startedAt != null
              ? 'هات — ${attClock(w.startedAt!)} • ئامادەنەبوو'
              : 'ئامادەنەبوو')
        : waiting
        ? (late
              ? 'تا ${attClock(w.startUntil!)} دەستی پێ نەکرد'
              : 'چاوەڕێی دوگمەی کار${hasTime ? ' • تا ${attClock(w.startUntil!)}' : ''}')
        : w.startedAt == null
        ? 'ئامادە — بەبێ دوگمە'
        : 'هات — ${attClock(w.startedAt!)}';
    // نەنێردراوە: نە ✓ نە ✗، بەڵکو «تۆمار نەکراو»
    final unknown = !_phase2 && _missed && !_dirty && !absent && !w.onLeave;
    final mark = w.onLeave
        ? attBlue
        : (absent || (waiting && late) ? attRed : (waiting || unknown ? AppColors.muted : attGreen));
    // قۆناغی ١ و ئامادە و هیچ تێبینییەک: تەنها یەک دێڕ (لیستێکی کورتتر بۆ ١٠٠+ کەس)
    final plain =
        !_phase2 &&
        _restDay == null &&
        !_fridayWork &&
        (!absent || w.absentNote == null) &&
        !w.onLeave &&
        !w.isBorrowed &&
        _replacementOf(w) == null &&
        !_asked.contains(w.workerId) &&
        w.endedEarlyAt == null &&
        !mismatch;
    final name = Text(
      w.name,
      style: TextStyle(
        fontSize: AppText.xl,
        fontWeight: FontWeight.w800,
        height: 1.3,
        decoration: absent ? TextDecoration.lineThrough : null,
      ),
    );
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 2),
      color: absent ? AppColors.soft(Color(0xFFFFF5F4)) : AppColors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: BorderSide(color: mismatch ? attOrange.withValues(alpha: .55) : AppColors.line),
      ),
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: mismatch ? attOrange : color, width: 4)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsetsDirectional.fromSTEB(10, 0, 0, 0),
          minVerticalPadding: 6,
          horizontalTitleGap: 10,
          onTap: () => _toggle(w),
          leading: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: plain ? 32 : 36,
            height: plain ? 32 : 36,
            decoration: BoxDecoration(
              color: mark.withValues(alpha: absent ? 1 : .12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              w.onLeave
                  ? Icons.event_busy_rounded
                  : (absent
                        ? Icons.close_rounded
                        : (waiting
                              ? (late ? Icons.timer_off_rounded : Icons.hourglass_empty_rounded)
                              : (unknown
                                    ? Icons.help_outline_rounded
                                    : Icons.check_rounded))),
              color: absent ? Colors.white : AppColors.fg(mark),
              size: plain ? 20 : 22,
            ),
          ),
          title: Row(
            children: [
              if (n != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 6),
                  child: Text(
                    '$n.',
                    style: TextStyle(
                      color: AppColors.muted,
                      fontSize: AppText.md,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Flexible(child: w.isBorrowed ? _nameLine(name, 'جێگرەوە') : name),
            ],
          ),
          dense: plain,
          visualDensity: plain ? VisualDensity.compact : null,
          subtitle: plain ? null : _tileInfo(w, absent, p, mismatch, auto, autoText, waiting, late),
          trailing: IconButton(
            tooltip: 'کردارەکان',
            style: IconButton.styleFrom(foregroundColor: AppColors.muted),
            icon: const Icon(Icons.more_vert_rounded),
            onPressed: () => _openWorkerSheet(w, absent),
          ),
        ),
      ),
    );
  }

  /// 🏷️ زانیاری کورتی ڕیزی کرێکار: چیپی بچووک لە جیاتی چەند دێڕ دەق
  Widget? _tileInfo(
    AttRosterEntry w,
    bool absent,
    AppPresence p,
    bool mismatch,
    bool auto,
    String? autoText,
    bool waiting,
    bool late,
  ) {
    final chips = <(String, Color, IconData)>[
      if (autoText != null)
        (
          autoText,
          absent || (waiting && late) ? attRed : (waiting ? attOrange : attGreen),
          !waiting ? Icons.touch_app_rounded : (late ? Icons.timer_off_rounded : Icons.hourglass_empty_rounded),
        )
      else if (_phase2 || p == AppPresence.leave)
        switch (p) {
          AppPresence.came => ('هات — ${attClock(w.startedAt!)}', attGreen, Icons.touch_app_rounded),
          AppPresence.waiting => ('چاوەڕێ • تا ${attClock(w.startUntil!)}', attOrange, Icons.hourglass_empty_rounded),
          AppPresence.notCame when late => ('تا ${attClock(w.startUntil!)} دەستی پێ نەکرد', attRed, Icons.timer_off_rounded),
          AppPresence.notCame => ('دوگمەی کاری نەداوە', attRed, Icons.phonelink_erase_rounded),
          AppPresence.leave => ('مۆڵەت', attBlue, Icons.event_busy_rounded),
          AppPresence.noPhone => (noAppLabel(w.phoneState).$1, AppColors.muted, noAppLabel(w.phoneState).$2),
        },
      if (!w.onLeave && !auto && absent)
        // ئامادەنەبووی ئاسایی: ✗ ـە سوورەکە بەسە؛ تەنها هەینی و پشوو ڕوونکردنەوەیان دەوێت
        if (_fridayWork || _restDay != null)
          (_fridayWork ? 'نەهات (تەنها هەینی)' : 'نەهات (پشوو)', attRed, Icons.close_rounded),
      if (!w.onLeave && !auto && !absent && (_invert || _fridayWork)) ('هات — ئیزافی', attGreen, Icons.add_task_rounded),
      if (mismatch) ('ناکۆکە', attOrange, Icons.warning_amber_rounded),
    ];
    final sub = _replacementOf(w);
    final lines = <(String, Color)>[
      // 🔁 کێ لە شوێنی دانراوە؛ ئەگەر خۆی «ئامادە» بێت، دژیەکە و بە پرتەقاڵی دەردەکەوێت
      if (sub != null)
        _paidTwice(w)
            ? ('🔁 جێگرەوەکەی: ${sub.name} — بەڵام خۆی ئامادەنەبوو نییە', attOrange)
            : ('🔁 جێگرەوەکەی: ${sub.name}', attBlue),
      if (w.isBorrowed)
        ('لە «${w.borrowedFrom}» ـەوە${w.replacesName == null ? '' : ' — لە شوێنی ${w.replacesName}'}', attBlue),
      if (w.isBorrowed && w.assignmentId == null) ('📴 کە ئینتەرنێت هات دەنێردرێت', attOrange),
      if (_asked.contains(w.workerId)) ('✏️ داوای چاککردن نێردراوە، چاوەڕێی سەرپەرشتیارە', attOrange),
      if (w.startedBy != null) ('🤝 بە مۆبایلی ${w.startedBy}', attBlue),
      if (absent && w.absentNote != null) ('🚪 ${w.absentNote}', attRed),
      if (w.endedEarlyAt != null) ('🚪 لە ${attClock(w.endedEarlyAt!)} ڕۆیشت — ${endReasons[w.endReason] ?? ''}', attOrange),
    ];
    if (chips.isEmpty && lines.isEmpty) return null;
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 3, children: [
          for (final (t, c, i) in chips)
            Container(
              padding: const EdgeInsets.fromLTRB(8, 2, 8, 3),
              decoration: BoxDecoration(
                color: c.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(99),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(i, size: 15, color: AppColors.fg(c)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(t,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: AppColors.fg(c), fontSize: AppText.md, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
        ]),
        for (final (t, c) in lines)
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Text(t, style: TextStyle(color: AppColors.fg(c), fontSize: AppText.md, fontWeight: FontWeight.w700)),
          ),
      ]),
    );
  }

  /// 🧾 کردارەکانی کرێکارێک (پەڕەی خوارەوە)
  Future<void> _openWorkerSheet(AttRosterEntry w, bool absent) async {
    if (_whileSending()) return;
    final key = 'worker-${w.workerId}';
    resetActionSheetScroll(key);
    while (mounted) {
      final a = await _workerSheetOnce(w, absent, key);
      if (a == null || !mounted) return;
      await _workerMenu(w, a);
      // دوای پرۆفایل و ڕۆژژمێر مەنیوەکە دووبارە دەکرێتەوە
      if (a != 'profile' && a != 'calendar') return;
    }
  }

  Future<String?> _workerSheetOnce(
    AttRosterEntry w,
    bool absent,
    String key,
  ) async {
    // جێگرەوەیەک لە تیمێکی ترەوە: چاودێری ئەم تیمە تەنها دەتوانێت هەڵیبوەشێنێتەوە
    final own = widget.adminMode || !w.isBorrowed;
    final money = widget.adminMode || _features.supervisorAdjustments;
    final status = w.onLeave
        ? ('مۆڵەت', AppColors.leave)
        : absent
        ? ('ئامادەنەبوون', AppColors.absent)
        : _waiting(w) || _hasTime(w)
        ? (w.startClosed(ServerClock.now()) ? ('کاتی تەواو بوو', attRed) : ('چاوەڕێی دوگمەی کار', attOrange))
        : ('ئامادە', AppColors.present);
    final closed = w.startClosed(ServerClock.now());
    return showActionSheet(
      context,
      memoryKey: key,
      header: SheetPersonHeader(
        name: w.name,
        pills: [
          status,
          if (_team != null) (_team!.name, AppColors.muted),
          if (w.isBorrowed) ('جێگرەوە', attBlue),
        ],
      ),
      sections: [
        SheetSection(null, grid: true, [
          if (own)
            const SheetAction(
              'profile',
              Icons.badge_rounded,
              'پرۆفایل',
              subtitle: 'زانیاری و وێنە',
            ),
          SheetAction(
            'calendar',
            Icons.calendar_month_rounded,
            'ڕۆژژمێر',
            subtitle: 'ئامادەنەبوونی ئەم مانگە',
            color: attBlue,
          ),
        ]),
        SheetSection('ئەمڕۆ', [
          // 🤝 مۆبایلی هەیە بەڵام ئەپەکەی ئەمڕۆ کار ناکات (بێ مۆبایل: تەنها لە لیستەکەدا)
          if (_canStartFor(w))
            SheetAction(
              'start',
              Icons.photo_camera_front_rounded,
              'دەستپێکردن بە مۆبایلی من',
              subtitle: closed
                  ? 'کاتی دەستپێکردن لە ${attClock(w.startUntil!)} تەواو بوو'
                  : 'وێنەی دەگریت و یەکسەر ئامادە دەبێت${w.startUntil == null ? '' : ' • تا ${attClock(w.startUntil!)}'}',
              color: attGreen,
              enabled: !closed,
            ),
          if (_fixOnly && !w.onLeave)
            SheetAction(
              'correction',
              Icons.edit_note_rounded,
              'داوای چاککردن',
              subtitle: 'بە هەڵە نیشانە کراوە، بۆ سەرپەرشتیار دەچێت',
              color: attBlue,
            ),
          if (_canAssign && !_fixOnly && !w.isBorrowed && !w.onLeave)
            if (_replacementOf(w) case final sub?)
              SheetAction(
                'replaced',
                Icons.how_to_reg_rounded,
                'جێگرەوەکەی: ${sub.name}',
                subtitle: 'بۆ لابردنی، دەستی لێ بدە',
                color: attGreen,
              )
            else
              SheetAction(
                'replace',
                Icons.person_add_alt_1_rounded,
                'جێگرەوە دابنێ',
                subtitle: absent ? 'کرێکارێک لە شوێنی ئەم بۆ ئەمڕۆ' : 'ئەمیش وەک ئامادەنەبوو نیشانە دەکرێت',
                color: attGreen,
              ),
          // 🔒 چاودێر دوای ناردن (یان کۆتا کات): دیارە بەڵام ناچالاکە
          if (_canAssign && _closed && !w.isBorrowed && !w.onLeave && _replacementOf(w) == null)
            SheetAction(
              'replace',
              Icons.person_add_alt_1_rounded,
              'جێگرەوە دابنێ',
              subtitle: _sent ? 'لیستەکە نێردراوە، تەنها سەرپەرشتیار دەتوانێت' : 'کاتی ناردن تەواو بووە',
              color: attGreen,
              enabled: false,
            ),
          if (_canAssign && !_fixOnly && w.isBorrowed)
            SheetAction(
              'cancel_assign',
              Icons.undo_rounded,
              'هەڵوەشاندنەوەی جێگرەوە',
              color: attOrange,
            ),
          if (_canAssign && !_fixOnly && !w.isBorrowed)
            SheetAction(
              'transfer',
              Icons.swap_horiz_rounded,
              'ناردن بۆ تیمێکی تر',
              subtitle: 'تەنها بۆ ئەمڕۆ',
              color: attBlue,
            ),
        ]),
        if (own)
          SheetSection('مۆڵەت و مووچە', [
            SheetAction(
              'leave',
              Icons.beach_access_rounded,
              widget.adminMode ? 'زیادکردنی مۆڵەت' : 'داوای مۆڵەت',
              color: AppColors.leave,
            ),
            // یەک ڕیز: لە ناو پەڕەکەدا ئیزافی یان لێبڕین هەڵدەبژێردرێت
            if (money)
              SheetAction(
                'adjust',
                Icons.more_time_rounded,
                'ئیزافی و لێبڕین',
                subtitle: 'کاتژمێر یان ڕۆژی زیادە، یان لێبڕین بە هۆکار',
              ),
          ]),
        if (own &&
            !w.isBorrowed &&
            (widget.adminMode || _features.supervisorRequests))
          SheetSection(null, [
            SheetAction(
              'remove',
              Icons.person_remove_rounded,
              'داوای لابردن لە تیم',
              color: AppColors.absent,
            ),
          ]),
      ],
    );
  }

  /// لیستی چاودێر، و ئەوانەی خۆیان دەست پێ دەکەن بەڵام بە دەست وەک ئامادەنەبوو نیشانە کراون
  String _autoSendText(List<AttRosterEntry> roster) {
    final list = [for (final r in roster) if (!r.onLeave && !_auto(r)) r];
    final marked = roster.where((r) => _auto(r) && r.present != false && _absent.contains(r.workerId)).length;
    return '${list.where((r) => _absent.contains(r.workerId)).length} ئامادەنەبوون لە ${list.length}'
        '${marked > 0 ? '، لەگەڵ $marked خاوەن ئەپ' : ''}';
  }

  /// ناردن. ئەگەر نیشانەی نەنێردراو هەبن، دوگمەی سڕینەوەیان لە تەنیشتییەتی (لە سەرەوە نا: ناوەکان دەجووڵانەوە)
  Widget? _bottomBar() {
    final roster = _roster;
    if (roster == null || roster.isEmpty || _team == null) return null;
    final closed = _fixOnly;
    final submitted = _pastDay
        ? roster.any((r) => r.present != null)
        : (_status?.submitted ?? false);
    final label = closed
        ? (_queued != null
              ? 'هەڵگیراوە و قوفڵە • کە ئینتەرنێت هات دەنێردرێت'
              : _sent
              ? 'نێردراوە و قوفڵە • بۆ هەڵەیەک دەست لە ناوەکە بدە'
              : _missed
              ? 'نەنێردرا • کاتی ناردن تەواو بووە'
              : 'بۆ چاککردن دەست لە ناوێک بدە')
        : _invert
        ? '${submitted ? 'ناردنەوە' : 'ناردن'}  •  ${_active(roster).where((r) => !r.onLeave && !_absent.contains(r.workerId)).length} هاتوون (پشوو)'
        : _autoMode
        ? '${submitted ? 'ناردنەوە' : 'ناردن'}  •  ${_autoSendText(_active(roster))}'
        : '${submitted ? 'ناردنەوە' : 'ناردن'}  •  ${_absent.length} ئامادەنەبوون لە ${_active(roster).length}';
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.xl)),
        boxShadow: [
          BoxShadow(
            color: Color(0x1A0B3D24),
            blurRadius: 20,
            offset: Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        child: Padding(
          // قوفڵ: زانیارییە نەک دوگمە، بۆیە باریکە و ناوی زیاتر دیار دەبێت
          padding: EdgeInsets.symmetric(horizontal: 14, vertical: closed ? 6 : 10),
          child: Align(
            heightFactor: 1,
            child: MinBox(
            height: closed ? 40 : 54,
            width: 620,
            // قوفڵ: شریتی زانیاری بە نووسینی تۆخ (دوگمەی ناچالاک بە ئاستەم دەخوێنرایەوە)
            child: closed
                ? Container(
                    key: const Key('list-locked'),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.wash,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(children: [
                      Icon(Icons.lock_rounded, size: 20, color: AppColors.ink),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(label,
                            maxLines: 2,
                            style: TextStyle(fontSize: AppText.md, fontWeight: FontWeight.w800, color: AppColors.ink)),
                      ),
                    ]),
                  )
                : Row(children: [
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(48, 54),
                          backgroundColor: AppColors.fill(attGreen),
                          disabledForegroundColor: AppColors.muted,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                        ),
                        onPressed: _sending ? null : _send,
                        icon: _sending
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.send_rounded),
                        label: Text(
                          label,
                          maxLines: 2,
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                        ),
                      ),
                    ),
                    if (_dirty) ...[
                      const SizedBox(width: 8),
                      IconButton.outlined(
                        key: const Key('clear-marks'),
                        tooltip: 'سڕینەوەی نیشانە نەنێردراوەکان',
                        style: IconButton.styleFrom(
                          minimumSize: const Size(54, 54),
                          foregroundColor: AppColors.fg(attRed),
                          side: BorderSide(color: AppColors.line),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                        ),
                        onPressed: _sending ? null : _clearMarks,
                        icon: const Icon(Icons.restart_alt_rounded),
                      ),
                    ],
                  ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// دوگمەی تیم
class _Pill extends StatelessWidget {
  const _Pill({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    color: selected ? AppColors.fill(attGreen) : AppColors.surface,
    borderRadius: BorderRadius.circular(AppRadius.lg),
    child: InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Text(
          label,
          style: TextStyle(
            fontWeight: FontWeight.w800,
            color: selected ? Colors.white : AppColors.ink,
          ),
        ),
      ),
    ),
  );
}

/// هەڵبژاردنی شەفت (☀️ / 🌙)
class _ShiftTab extends StatelessWidget {
  const _ShiftTab({
    required this.label,
    required this.evening,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool evening, selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final c = evening ? attBlue : attOrange;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      decoration: BoxDecoration(
        color: selected ? AppColors.brandDeep : Colors.transparent,
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 11),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                evening ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                size: 20,
                color: selected ? Colors.white : c,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: AppText.lg,
                      color: selected ? Colors.white : AppColors.ink,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// هەڵبژاردنی جێگرەوە: لە شوێنی کێ + کرێکارێکی تیمێکی تر + تێبینی ← (کرێکار، لە شوێنی کێ، تێبینی)
class _SubstituteSheet extends StatefulWidget {
  const _SubstituteSheet({
    required this.teamName,
    required this.shiftName,
    required this.missing,
    required this.others,
    required this.loader,
    this.forWorker,
  });

  /// جێگرەوە بۆ کەسێکی دیاریکراو (لە مەنیوی کرێکارەوە): پرسیاری «لە شوێنی کێ؟» نییە
  final AttRosterEntry? forWorker;
  final String teamName;
  final String shiftName;

  /// کەسانی ئەم تیمە کە هێشتا جێگرەوەیان نییە: نەهاتووەکان، و ئەوانی تر
  final List<AttRosterEntry> missing, others;
  final Future<List<AvailableWorker>> Function() loader;

  @override
  State<_SubstituteSheet> createState() => _SubstituteSheetState();
}

class _SubstituteSheetState extends State<_SubstituteSheet> {
  List<AvailableWorker>? _list;
  bool _error = false;

  /// لە شوێنی کێ؛ [_extra] = چاودێر وتی لە شوێنی کەس نییە. هیچیان = هێشتا دیاری نەکراوە
  AttRosterEntry? _for;
  bool _extra = false;
  String _query = '';
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _for = widget.forWorker ?? (widget.missing.length == 1 ? widget.missing.first : null);
    _load();
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final l = await widget.loader();
      // ئەوانەی ئەمڕۆ هاتوون سەرەتا؛ ئەوانەی تیمی خۆیان وەک نەهاتوو ناردوونی لە کۆتاییدا
      int rank(AvailableWorker w) => w.startedAt != null || w.marked == true ? 0 : w.marked == null ? 1 : 2;
      l.sort((a, b) => rank(a).compareTo(rank(b)));
      if (mounted) setState(() => _list = l);
    } catch (e) {
      debugPrint('⚠️ available workers: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// لیستی تیمەکە بە گەڕان ← ئایا وەڵام درایەوە
  Future<bool> _choose(String title) async {
    final r = await showAppWindow<(AttRosterEntry?,)>(
      context,
      (_) => _ForWhomSheet(title: title, missing: widget.missing, others: widget.others),
    );
    if (r == null || !mounted) return false;
    setState(() {
      _for = r.$1;
      _extra = r.$1 == null;
    });
    return true;
  }

  /// بێ ئەوەی بزانرێت لە شوێنی کێیە، دانانرێت: ئەگەرنا نەهاتووەکە وەک «ئامادە» دەمێنێتەوە و کەس نازانێت
  Future<void> _pick(AvailableWorker w) async {
    final known = _for != null || _extra || (widget.missing.isEmpty && widget.others.isEmpty);
    if (!known && !await _choose('${w.name} لە شوێنی کێ کار دەکات؟')) return;
    if (mounted) Navigator.pop(context, (w, _for?.workerId, _note.text));
  }

  Widget _forWhom() {
    // لیستێکی درێژ (ڕۆژی پشوو): تەنها لە پەنجەرەی گەڕانەوە
    final chips = [if (widget.missing.length <= 8) ...widget.missing];
    if (_for case final f? when !chips.any((m) => m.workerId == f.workerId)) chips.add(f);
    ChoiceChip chip(String label, bool on, ValueChanged<bool> tap, {Key? key}) => ChoiceChip(
      key: key,
      label: Text(label),
      selected: on,
      selectedColor: attRed.withValues(alpha: 0.2),
      labelStyle: TextStyle(fontWeight: FontWeight.w700, color: AppColors.ink),
      checkmarkColor: AppColors.ink,
      onSelected: tap,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'لە شوێنی کێ؟',
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            for (final m in chips)
              chip(
                m.name,
                _for?.workerId == m.workerId,
                (v) => setState(() {
                  _for = v ? m : null;
                  _extra = false;
                }),
              ),
            if (widget.others.isNotEmpty || widget.missing.length > 8)
              ActionChip(
                key: const Key('sub-for-other'),
                avatar: Icon(Icons.search_rounded, size: 18, color: AppColors.fg(attBlue)),
                label: Text(
                  widget.missing.isEmpty ? 'هەڵبژێرە…' : 'کەسێکی تر…',
                  style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.fg(attBlue)),
                ),
                onPressed: () => _choose('لە شوێنی کێ؟'),
              ),
            chip(
              'کەس نییە، زیادەیە',
              _extra,
              key: const Key('sub-for-nobody'),
              (v) => setState(() {
                _extra = v;
                if (v) _for = null;
              }),
            ),
          ],
        ),
        const SizedBox(height: 10),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _list?.where((w) => quickMatches(_query, w.name)).toList();
    final only = widget.forWorker;
    return AppWindow(
      title: only == null ? 'جێگرەوە بۆ ${widget.teamName}' : 'جێگرەوە لە شوێنی ${only.name}',
      subtitle: '${widget.shiftName} • تەنها بۆ ئەمڕۆ',
      icon: Icons.swap_horiz_rounded,
      accent: attGreen,
      body: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              const AppWindowNote(
                'بۆ ئەم ڕۆژە لە لیستی ئەم تیمەدا هەژمار دەکرێت، با چاودێرەکەی لیستی خۆی ناردبێتیش. چاودێرەکەی خۆکار ئاگادار دەکرێتەوە. '
                'مووچەی خۆی وەردەگرێت و سبەی دەگەڕێتەوە بۆ تیمی خۆی.',
              ),
              const SizedBox(height: 12),
              if (only == null && (widget.missing.isNotEmpty || widget.others.isNotEmpty)) _forWhom(),
              TextField(
                controller: _note,
                maxLength: 300,
                decoration: const InputDecoration(
                  isDense: true,
                  labelText: 'تێبینی (ئارەزوومەندانە)',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const Key('sub-search'),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'گەڕان بە ناو',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 8),
              const Text(
                'کرێکارێک هەڵبژێرە:',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (list == null)
                const Padding(
                  padding: EdgeInsets.all(30),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (list.isEmpty)
                attEmptyView(
                  Icons.person_search_rounded,
                  _query.trim().isEmpty ? 'هیچ کرێکارێکی بەردەست نییە' : 'هیچ ناوێک بەم شێوەیە نییە',
                )
              else
                for (final w in list)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    child: ListTile(
                      leading: Icon(
                        w.startedAt != null || w.marked == true
                            ? Icons.check_circle_rounded
                            : w.marked == false
                            ? Icons.person_off_rounded
                            : Icons.person_rounded,
                        color: AppColors.fg(
                          w.startedAt != null || w.marked == true
                              ? attGreen
                              : w.marked == false
                              ? attOrange
                              : AppColors.muted,
                        ),
                      ),
                      title: Text(
                        w.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        [
                          w.teamName,
                          if (w.startedAt != null)
                            'ئەمڕۆ هاتووە ${attClock(w.startedAt!)}'
                          else if (w.marked != null)
                            w.marked! ? 'لە لیستی چاودێرەکەیدا ئامادەیە' : 'چاودێرەکەی وەک نەهاتوو ناردوویەتی',
                          if (!w.hasPhone) 'بێ مۆبایل',
                        ].join(' • '),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => _pick(w),
                    ),
                  ),
            ],
      ),
    );
  }
}

/// 🔁 جێگرەوەکە لە شوێنی کێ کار دەکات؟ لیستی تیمەکە بە گەڕان، نەهاتووەکان یەکەم.
/// (null,) = لە شوێنی کەس نییە
class _ForWhomSheet extends StatefulWidget {
  const _ForWhomSheet({required this.title, required this.missing, required this.others});

  final String title;
  final List<AttRosterEntry> missing, others;

  @override
  State<_ForWhomSheet> createState() => _ForWhomSheetState();
}

class _ForWhomSheetState extends State<_ForWhomSheet> {
  String _query = '';

  Widget _tile(String name, IconData icon, Color color, AttRosterEntry? w) => Card(
    margin: const EdgeInsets.symmetric(vertical: 3),
    child: ListTile(
      leading: Icon(icon, color: AppColors.fg(color)),
      title: Text(name, style: const TextStyle(fontWeight: FontWeight.w800)),
      onTap: () => Navigator.pop(context, (w,)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    List<AttRosterEntry> found(List<AttRosterEntry> l) => [for (final w in l) if (quickMatches(_query, w.name)) w];
    final missing = found(widget.missing), others = found(widget.others);
    Widget label(String t) => Padding(
      padding: const EdgeInsets.only(top: 12, bottom: 4),
      child: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
    );
    return AppWindow(
      title: widget.title,
      subtitle: 'ئەوەی هەڵیدەبژێریت، وەک ئامادەنەبوو نیشانە دەکرێت',
      icon: Icons.person_search_rounded,
      accent: attBlue,
      body: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        children: [
          TextField(
            key: const Key('for-search'),
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search_rounded),
              hintText: 'گەڕان بە ناو',
              border: OutlineInputBorder(),
            ),
            onChanged: (v) => setState(() => _query = v),
          ),
          const SizedBox(height: 6),
          if (_query.trim().isEmpty) _tile('لە شوێنی کەس نییە، زیادەیە', Icons.group_add_rounded, attGreen, null),
          if (missing.isNotEmpty) ...[
            label('نەهاتووەکان'),
            for (final w in missing) _tile(w.name, Icons.close_rounded, attRed, w),
          ],
          if (others.isNotEmpty) ...[
            label('ئەوانی تری تیمەکە'),
            for (final w in others) _tile(w.name, Icons.person_rounded, AppColors.muted, w),
          ],
          if (missing.isEmpty && others.isEmpty) attEmptyView(Icons.person_search_rounded, 'هیچ ناوێک بەم شێوەیە نییە'),
        ],
      ),
    );
  }
}

/// 🙋 چاودێر ئامادەبوونی خۆی دەنێرێت (هەر شەفتێکی خۆی، بۆ ئەمڕۆ)
class MyAttendanceCard extends StatefulWidget {
  const MyAttendanceCard({super.key});

  /// بۆ تاقیکردنەوە
  static Future<List<TodayStatus>> Function() loader =
      AttendanceService.myToday;
  static Future<String> Function(
    String shift,
    bool present, {
    double? lat,
    double? lng,
    double? accuracy,
  })
  sender = AttendanceService.submitMyAttendance;

  /// بۆ تاقیکردنەوە: شوێن وەرناگیرێت
  @visibleForTesting
  static bool skipLocation = false;

  @override
  State<MyAttendanceCard> createState() => _MyAttendanceCardState();
}

class _MyAttendanceCardState extends State<MyAttendanceCard> {
  List<TodayStatus>? _items;
  Map<String, bool> _kept = const {};
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await MyAttendanceCard.loader();
      // 📴 ئەوەی هەڵگیراوە و هێشتا نەگەیشتووە
      final today = AttendanceService.ymd(ServerClock.now());
      final kept = <String, bool>{};
      for (final op in await Outbox.list().catchError((Object _) => <OutboxOp>[])) {
        final p = op.call['params'];
        if (op.call['rpc'] != 'submit_my_attendance' || p is! Map) continue;
        final at = DateTime.tryParse('${p['p_at']}')?.toLocal();
        if (at != null && AttendanceService.ymd(at) == today) kept['${p['p_shift']}'] = p['p_present'] == true;
      }
      if (mounted) {
        setState(() {
          _items = r;
          _kept = kept;
        });
      }
    } catch (e) {
      debugPrint('⚠️ my attendance: $e');
      if (mounted) setState(() => _items = const []);
    }
  }

  Future<void> _send(TodayStatus t, bool present) async {
    // 🔒 یەک جار دەنێردرێت
    final sure = await attConfirm(
      context,
      title: present ? 'ئامادەیت؟' : 'ئامادە نیت؟',
      message: '${t.shiftName}: تەنها یەک جار دەنێردرێت و دواتر ناتوانیت بیگۆڕیت.',
      action: present ? 'ئامادەم' : 'ئامادە نیم',
      danger: !present,
    );
    if (!sure || !mounted) return;
    setState(() => _busy = t.shift);
    try {
      // 📍 «ئامادەم» شوێن دەوێت (ئەگەر شوێنی ناردنی بۆ دانرابێت)
      final pos = present && !MyAttendanceCard.skipLocation && !kIsWeb
          ? await AttendancePointService.here()
          : null;
      if (present && !MyAttendanceCard.skipLocation) {
        if (!mounted || !await ensureInsideAttendancePoint(context, pos, shift: t.shift)) {
          return;
        }
      }
      final r = await MyAttendanceCard.sender(
        t.shift,
        present,
        lat: pos?.latitude,
        lng: pos?.longitude,
        accuracy: pos?.accuracy,
      );
      if (!mounted) return;
      attSnack(
        context,
        r == 'ok'
            ? (present ? 'ئامادەبوونت تۆمار کرا ✅' : 'ئامادەنەبوونت تۆمار کرا')
            : AttendanceService.message(r),
        ok: r == 'ok' || r == 'queued',
      );
      await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'نەنێردرا'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    if (items == null || items.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.how_to_reg_rounded, color: AppColors.fg(attGreen)),
                SizedBox(width: 8),
                Text(
                  'ئامادەبوونی خۆم — ئەمڕۆ',
                  style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                ),
              ],
            ),
            for (final t in items) ...[
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          t.shiftName,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          switch (t.status) {
                            'present' => '✅ ئامادە تۆمار کراوە • قوفڵە',
                            'absent' => '❌ ئامادەنەبوون تۆمار کراوە • قوفڵە',
                            'leave' => '🔵 مۆڵەتت هەیە',
                            _ => switch (_kept[t.shift]) {
                              true => '📴 «ئامادەم» هەڵگیراوە؛ کە ئینتەرنێت هات دەنێردرێت',
                              false => '📴 «ئامادە نیم» هەڵگیراوە؛ کە ئینتەرنێت هات دەنێردرێت',
                              null => 'هێشتا نەتناردووە',
                            },
                          },
                          style: TextStyle(
                            fontSize: AppText.sm,
                            color: switch (t.status) {
                              'present' => attGreen,
                              'absent' => attRed,
                              'leave' => attBlue,
                              _ => attOrange,
                            },
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!const {'leave', 'present', 'absent'}.contains(t.status) && _kept[t.shift] == null) ...[
                    if (_busy == t.shift)
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else ...[
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.fill(attGreen),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _send(t, true),
                        child: const Text('ئامادەم'),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.fg(attRed),
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: () => _send(t, false),
                        child: const Text('ئامادە نیم'),
                      ),
                    ],
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}


/// فلتەرێک: خاڵی ڕەنگ + ناو + ژمارە
class _FilterPill extends StatelessWidget {
  const _FilterPill({
    super.key,
    required this.label,
    required this.count,
    required this.color,
    required this.selected,
    required this.onTap,
    this.dot = true,
    this.semantic,
  });

  final String label;
  final int count;
  final Color color;
  final bool selected, dot;
  final String? semantic;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? Colors.white : AppColors.fg(color);
    final pill = Material(
      color: selected ? (dot ? color : AppColors.brandDeep) : AppColors.surface,
      shape: StadiumBorder(
        side: BorderSide(
          color: selected ? Colors.transparent : color.withValues(alpha: .25),
        ),
      ),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        // ≥ 48 بۆ پەنجە (بە دەستکێشیش)
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48, minWidth: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (dot) ...[
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: selected ? AppColors.surface : color,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 7),
                ] else if (selected) ...[
                  const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 5),
                ],
                // ناوی درێژ (بۆ نموونە ناوی تیمێک) لە پانی شاشە دەرناچێت
                Flexible(
                  child: Text.rich(
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  TextSpan(
                    children: [
                      TextSpan(text: '$label '),
                      TextSpan(
                        text: '$count',
                        style: const TextStyle(fontWeight: FontWeight.w900),
                      ),
                    ],
                  ),
                  style: TextStyle(
                    color: selected || dot ? fg : AppColors.ink,
                    fontWeight: FontWeight.w700,
                    fontSize: AppText.md,
                  ),
                ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return semantic == null
        ? pill
        : Semantics(
            button: true,
            selected: selected,
            label: semantic,
            excludeSemantics: true,
            child: pill,
          );
  }
}

/// کارتی کورتە: شریتی ڕێژەی ڕەنگاوڕەنگ + دێڕی سەرەکی + ڕێنمایی
class _ProgressCard extends StatelessWidget {
  const _ProgressCard({
    required this.segments,
    required this.headline,
    required this.children,
  });

  final List<(int, Color)> segments;
  final String headline;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final total = segments.fold<int>(0, (a, s) => a + s.$1);
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 6),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.xl),
        boxShadow: AppColors.softShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (headline.isNotEmpty) ...[
            Text(
              headline,
              style: TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: AppText.lg,
                color: AppColors.ink,
              ),
            ),
            const SizedBox(height: 8),
          ],
          if (total > 0 && total <= 80)
            // 🧍 هەر کەسێک یەک خانە: ژماردنی ڕاستەقینەی تیمەکە، نەک ڕێژە
            ExcludeSemantics(
              child: Wrap(
                key: const ValueKey('roll-pips'),
                spacing: 4,
                runSpacing: 5,
                children: [
                  for (final (n, c) in segments)
                    for (var i = 0; i < n; i++)
                      Container(
                        width: 11,
                        height: 20,
                        decoration: BoxDecoration(
                          color: c,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                ],
              ),
            )
          else
          ClipRRect(
            borderRadius: BorderRadius.circular(5),
            child: SizedBox(
              height: 8,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (n, c) in segments)
                    if (n > 0)
                      Expanded(
                        flex: n * 1000 ~/ (total == 0 ? 1 : total) + 1,
                        child: ColoredBox(color: c),
                      ),
                  if (total == 0)
                    Expanded(child: ColoredBox(color: AppColors.line)),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}
