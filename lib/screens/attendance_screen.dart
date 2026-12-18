// lib/screens/attendance_screen.dart
//
// 🧹 ئامادەنەبوونی ڕۆژانەی کرێکاران — شاشەی چاودێر.
//
// چاودێر تیم و شەفت هەڵدەبژێرێت، تەنها لەسەر ناوی ئەوانەی ئامادەنەبوون دەدات و
// دەینێرێت؛ هەموو ئەوانی تر «ئامادە» تۆمار دەکرێن. شەفتی بەیانیان دوای
// کاتی دیاریکراو (٥:٣٠) لە سێرڤەرەوە دادەخرێت. ئەدمین ([adminMode]) هەر
// ڕۆژێک و هەر کاتێک دەتوانێت ڕاستی بکاتەوە.
//
// 🔁 جێگرەوە: ئەگەر کرێکارێک نەهات (بۆ نموونە لە سەیارەی کابیسە)، چاودێر
// کرێکارێکی تیمێکی تر بۆ ئەو ڕۆژە/شەفتە دەهێنێتە لیستەکەی. لە لیستی تیمی
// خۆیدا خۆڵەمێشی دەبێت و ئامادەنەبوون هەژمار ناکرێت.
//

import '../services/receipt_service.dart';
import 'receipts_screen.dart';
import 'settings_screen.dart';
import 'help_screen.dart';
import 'vehicle_swap_screen.dart';
import 'store/store_lots_screen.dart';

import 'dart:async';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../services/attendance_point_service.dart';
import '../services/attendance_service.dart';
import '../services/attendance_pdf_service.dart';
import '../services/features.dart';
import '../services/supervisor_reminders.dart';
import 'admin/admin_screen.dart' show confirmSignOut;
import 'attendance_requests_screen.dart';
import 'action_sheet.dart';
import 'remove_request_sheet.dart';
import 'store/store_screen.dart';
import 'workshop/workshop_screen.dart';
import '../services/store_service.dart';
import '../services/push_service.dart';
import '../services/worker_notices.dart';
import '../services/workshop_service.dart';
import 'attendance_points_screen.dart' show ensureInsideAttendancePoint;
import 'attendance_widgets.dart';
import 'worker/worker_home.dart' show DutyPanel, FaceRefGate, MyAccountScreen;
import 'worker_month_screen.dart';
import 'worker_profile_screen.dart';
import '../services/duty_service.dart';
import '../services/offline_cache.dart';
import '../theme.dart';
import '../widgets/identity_qr.dart';
import '../widgets/att_alert.dart';
import '../widgets/app_sheet.dart';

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
  });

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

  /// تەنها ئەدمین: ڕۆژێکی تر جگە لە ئەمڕۆ
  final DateTime? date;
  final String? shift;
  final bool adminMode;

  @override
  State<AttendanceScreen> createState() => _AttendanceScreenState();
}

class _AttendanceScreenState extends State<AttendanceScreen> {
  /// بۆ نوێکردنەوەی ئاگاداریی «گۆڕینی سەیارە»
  int _swapTick = 0;
  List<AttTeam>? _teams;
  List<AttShift> _shifts = const [];
  AttTeam? _team;
  String? _shift;

  List<AttRosterEntry>? _roster;
  AttStatus? _status;
  final Set<int> _absent = {};

  /// گەڕانی خێرا: دوای نیشانەکردن پاک دەبێتەوە بۆ ناوی دواتر
  final _search = TextEditingController();
  final _searchFocus = FocusNode();

  /// ئەم ڕۆژە پشووە؟ («هەینی» یان ناوی پشوو) — نەهاتن تیایدا ئامادەنەبوون نییە
  String? _restDay;

  /// ئەگەر کارکردن لە پشوودا ئیزافی بێت، لیستەکە پێچەوانە دەبێتەوە: هەمووان «نەهاتوو» ن تا لەسەر ناویان بدرێت
  bool get _invert => _restDay != null && _features.restDayOvertime;

  /// ئامادەنەبوونەکانی سەرەتا: ئەوانەی ئامادەنەبوون تۆمارکراون؛ لە ڕۆژی پشوودا هەموو ئەوانەی هێشتا تۆمار نەکراون
  Iterable<int> _initialAbsent(List<AttRosterEntry> roster) => roster
      .where(
        (r) =>
            !r.onLeave &&
            !r.isLent &&
            (r.present == false || (_invert && r.present == null)),
      )
      .map((r) => r.workerId);
  bool _dirty = false;
  bool _loading = false;
  bool _sending = false;

  /// پەنجەرەیەک کراوەتەوە: نوێکردنەوەی خۆکار ڕادەگیرێت
  bool _modalOpen = false;

  /// 📦 ئەم چاودێرە بەرپرسی مەخزەنە
  bool _storeKeeper = false;
  bool _workshop = false;
  String? _error;
  String _query = '';

  /// فلتەری لیست (null = هەمووان). قۆناغی ٢: بەپێی دوگمەی کاری ئەپ؛ قۆناغی ١: بەپێی نیشانەی چاودێر
  Object? _filter;

  /// قۆناغی ٢: کرێکاران خۆیان دوگمەی کار دادەگرن؛ قۆناغی ١: تەنها نیشانەی چاودێر
  bool get _phase2 =>
      _features.selfAttendance || (_team?.selfAttendance ?? false);

  /// 📱 قۆناغی ٢: خاوەن مۆبایل خۆی ئامادە دەبێت (دوگمەی کار)، چاودێر تەنها بێ مۆبایلەکان دەنێرێت
  bool get _autoMode =>
      _phase2 && _features.phoneAutoAttendance && _team?.key != 'supervisors';
  bool _auto(AttRosterEntry w) => _autoMode && w.hasPhone && !w.onLeave;
  static const _autoAbsentNote = 'دوگمەی دەستپێکردنی کاری دانەگرت';

  bool _matches(AttRosterEntry r) {
    final f = _filter;
    if (f == null) return true;
    if (r.isLent) return false;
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
    _live?.cancel();
    _search.dispose();
    _searchFocus.dispose();
    super.dispose();
  }

  /// ئامادەنەبوونێکی دواخراو (بێ ئینتەرنێت) ئێستا نێردرا
  void _onQueuedSent() {
    final v = OfflineQueue.lastResult.value;
    if (v == null || !mounted) return;
    final (_, r) = v;
    attSnack(
      context,
      r == 'ok'
          ? 'ئامادەنەبوونی هەڵگیراو نێردرا ✅'
          : r == 'error'
          ? 'ئامادەنەبوونی هەڵگیراو نەنێردرا — دووبارە بینێرە'
          : 'ئامادەنەبوونی هەڵگیراو نەنێردرا: ${AttendanceService.message(r)}',
      ok: r == 'ok',
    );
    if (r == 'ok') _load();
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
    unawaited(OfflineQueue.flush());
    if (widget.testData == null && !_pastDay) {
      _live = Timer.periodic(const Duration(minutes: 1), (_) {
        // تەنها کاتێک چاودێر هیچی نەگۆڕیوە، بۆ ئەوەی نیشانەکانی تێک نەچن
        if (mounted &&
            _phase2 &&
            !_dirty &&
            !_loading &&
            !_sending &&
            !_modalOpen) {
          _load();
        }
      });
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
        _absent
          ..clear()
          ..addAll(_initialAbsent(test.$3));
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

  Future<void> _load() async {
    final team = _team, shift = _shift;
    if (team == null || shift == null) return;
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
      if (!mounted || team != _team || shift != _shift) return;
      final roster = results[0] as List<AttRosterEntry>;
      setState(() {
        _roster = roster;
        _status = _pastDay ? null : results[1] as AttStatus?;
        _restDay = _pastDay ? results[1] as String? : _status?.restDay;
        _absent
          ..clear()
          ..addAll(_initialAbsent(roster));
        _dirty = false;
      });
    } catch (e) {
      debugPrint('⚠️ attendance load: $e');
      if (mounted) setState(() => _error = 'نەتوانرا لیستەکە بار بکرێت');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _closed =>
      !widget.adminMode && !_pastDay && _status != null && !_status!.open;

  /// ⚠️ لیستەکە نەنێردراوە و کاتی ناردن تەواو بووە (یان ڕۆژێکی ڕابردوو بێ هیچ تۆمارێک):
  /// نابێت وەک «هەمووان ئامادەن» نیشان بدرێت، چونکە هیچ شتێک تۆمار نەکراوە
  bool get _missed {
    final roster = _roster;
    if (roster == null || roster.isEmpty) return false;
    if (_pastDay) return roster.every((r) => r.present == null);
    final s = _status;
    return s != null && !s.submitted && !s.open;
  }

  /// چاودێر دوای کۆتا کات (یان ڕۆژێکی ڕابردوو): گۆڕین تەنها وەک داوای چاککردن بۆ ئەدمین
  bool get _fixOnly => !widget.adminMode && (_closed || _pastDay);

  /// ✏️ بە هەڵە هاتوو/نەهاتوو کراوە ← پێشنیار بۆ ئەدمین
  Future<void> _askCorrection(AttRosterEntry w) async {
    final shift = _shift;
    if (shift == null) return;
    final nowPresent = !_absent.contains(w.workerId);
    final reason = await showCorrectionDialog(
      context,
      name: w.name,
      nowPresent: nowPresent,
    );
    if (reason == null || !mounted) return;
    try {
      final r = await AttendanceService.requestCorrection(
        workerId: w.workerId,
        shift: shift,
        date: widget.date ?? DateTime.now(),
        present: !nowPresent,
        reason: reason,
      );
      if (!mounted) return;
      attSnack(context, switch (r) {
        'ok' => 'داوای چاککردن نێردرا بۆ ئەدمین ✅',
        'duplicate' =>
          'پێشتر داوای چاککردن بۆ ئەم کەسە نێردراوە؛ چاوەڕێی ئەدمین بە',
        'closed' => 'ئەم مانگە داخراوە',
        'invalid' => 'تەنها بۆ ٧ ڕۆژی ڕابردوو دەکرێت',
        _ => AttendanceService.message(r),
      }, ok: r == 'ok');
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

  void _toggle(AttRosterEntry w) {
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
      _askCorrection(w);
      return;
    }
    if (_auto(w)) {
      _toggleAuto(w);
      return;
    }
    setState(() {
      _absent.contains(w.workerId)
          ? _absent.remove(w.workerId)
          : _absent.add(w.workerId);
      _dirty = true;
      // گەڕان پاک دەبێتەوە تا ناوی دواتر ڕاستەوخۆ بنووسرێت
      if (_query.trim().isNotEmpty) {
        _query = '';
        _search.clear();
        _searchFocus.requestFocus();
      }
    });
  }

  /// 📱 خاوەن مۆبایل: ئامادەبوونی لە ئەپەکەیەوە دێت؛ چاودێر تەنها دەتوانێت وەک ئامادەنەبوو نیشانەی بکات
  Future<void> _toggleAuto(AttRosterEntry w) async {
    final id = w.workerId;
    if (_absent.contains(id)) {
      if (w.startedAt == null && w.absentNote == _autoAbsentNote) {
        attSnack(
          context,
          '${w.name} دوگمەی دەستپێکردنی کاری دانەگرت؛ تەنها ئەدمین دەتوانێت بیگۆڕێت',
          ok: false,
        );
        return;
      }
      setState(() {
        _absent.remove(id);
        _dirty = true;
      });
      return;
    }
    final ok = await attConfirm(
      context,
      title: '${w.name} ئامادەنەبووە؟',
      message: w.startedAt != null
          ? 'لە ${attClock(w.startedAt!)} دوگمەی دەستپێکردنی کاری داگرتووە. ئەگەر لە شوێنی کار نییە، وەک ئامادەنەبوو نیشانەی بکە.'
          : 'هێشتا دوگمەی کاری دانەگرتووە. ئەگەر تا کۆتایی شەفت دانەیگرێت، خۆکار ئامادەنەبوو دەبێت. ئێستا نیشانەی بکەیت؟',
      action: 'ئامادەنەبوو',
    );
    if (!ok || !mounted) return;
    setState(() {
      _absent.add(id);
      _dirty = true;
    });
  }

  /// شریتی ئامادەنەبووەکان: کێ نیشانە کراوە، و بە ✕ لادەبرێت
  Widget _absentBar(List<AttRosterEntry> all) {
    // ڕۆژی پشوو بە ئیزافی: نیشانەکان «هات»ن، نەک ئامادەنەبوون
    if (_invert) return const SizedBox.shrink();
    final marked = [
      for (final r in _active(all))
        if (_absent.contains(r.workerId) && !r.onLeave) r,
    ];
    if (marked.isEmpty) return const SizedBox.shrink();
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
      decoration: BoxDecoration(
        color: AppColors.soft(Color(0xFFFFF1EF)),
        borderRadius: BorderRadius.circular(AppRadius.lg),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ئامادەنەبووەکان (${marked.length})',
            style: const TextStyle(color: attRed, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in marked)
                InputChip(
                  label: Text(
                    r.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  backgroundColor: AppColors.surface,
                  side: BorderSide(color: attRed.withValues(alpha: .35)),
                  deleteIconColor: attRed,
                  onDeleted: () => _toggle(r),
                  visualDensity: VisualDensity.compact,
                ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _send() async {
    final team = _team, shift = _shift, all = _roster;
    if (team == null || shift == null || all == null || all.isEmpty) return;
    final everyone = _active(all);
    // 📱 خاوەن مۆبایل خۆکارە؛ تەنها ئەوانەی چاودێر وەک ئامادەنەبوو نیشانەی کردوون دەنێردرێن
    final roster = [
      for (final r in everyone)
        if (!_auto(r) || _absent.contains(r.workerId)) r,
    ];
    final absentNames = roster
        .where((r) => _absent.contains(r.workerId))
        .map((r) => r.name)
        .toList();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('ناردنی ئامادەنەبوون'),
          content: SingleChildScrollView(
            child: Column(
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
                Text(
                  'ئامادە: ${roster.where((r) => !r.onLeave).length - absentNames.length}   •   ئامادەنەبوون: ${absentNames.length}'
                  '${roster.any((r) => r.onLeave) ? '   •   مۆڵەت: ${roster.where((r) => r.onLeave).length}' : ''}',
                ),
                if (roster.any((r) => r.isBorrowed))
                  Text(
                    'جێگرەوە: ${roster.where((r) => r.isBorrowed).map((r) => r.name).join('، ')}',
                    style: const TextStyle(color: attBlue, fontSize: AppText.sm),
                  ),
                if (all.any((r) => r.isLent))
                  Text(
                    'گوازراوە بۆ تیمی تر: ${all.where((r) => r.isLent).length} کەس (ئامادەنەبوون نین)',
                    style: TextStyle(color: AppColors.muted, fontSize: AppText.sm),
                  ),
                const SizedBox(height: 8),
                if (absentNames.isEmpty)
                  const Text(
                    'هیچ کەسێک ئامادەنەبوون نییە — هەمووان ئامادە تۆمار دەکرێن.',
                  )
                else
                  for (final n in absentNames)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.close_rounded,
                            color: attRed,
                            size: 18,
                          ),
                          const SizedBox(width: 6),
                          Expanded(child: Text(n)),
                        ],
                      ),
                    ),
                if (!widget.adminMode) ...[
                  const SizedBox(height: 10),
                  Text(
                    '📍 شوێنەکەت لەگەڵ ناردن تۆمار دەکرێت.',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('پاشگەزبوونەوە'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('ناردن'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;

    setState(() => _sending = true);
    try {
      // 📍 شوێنی چاودێر لەگەڵ ناردن تۆمار دەکرێت (ئەگەر GPS نەبوو، ناردن ناوەستێت)
      final pos = widget.adminMode || widget.testData != null
          ? null
          : await _here();
      // 📍 ئەگەر شوێنی ناردنی بۆ دانراوە و لە دەرەوەیە، ناردن ناکرێت
      if (!mounted) return;
      if (!widget.adminMode &&
          widget.testData == null &&
          !await ensureInsideAttendancePoint(context, pos)) {
        return;
      }
      if (!mounted) return;
      final r = await AttendanceService.submit(
        team.key,
        shift,
        _absent,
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
      if (r == 'ok' || r == 'closed') await _load();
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
      case 'leave':
        final f = await showLeaveForm(
          context,
          title: 'مۆڵەت بۆ ${w.name}',
          workerName: w.name,
          today: widget.date ?? DateTime.now(),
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
                      : 'داواکاری نێردرا بۆ ئەدمین')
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
      case 'overtime':
      case 'deduction':
        final saved = await showAdjustmentDialog(
          context,
          workerId: w.workerId,
          workerName: w.name,
          kind: action,
          shifts: _shifts,
          shift: _shift,
          admin: widget.adminMode,
        );
        if (saved == true && mounted) {
          attSnack(
            context,
            !widget.adminMode && action == 'overtime'
                ? 'پێشنیارەکە نێردرا بۆ ئەدمین ✅'
                : 'تۆمار کرا ✅',
          );
        }
      case 'correction':
        await _askCorrection(w);
      case 'transfer':
        await _transferOut(w);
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
        if (sent && mounted) attSnack(context, 'داواکاری نێردرا بۆ ئەدمین ✅');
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
              submittedToday: st.submitted,
            ),
          );
        }
      }
      final now = DateTime.now();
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
  void _openMyDuty() {
    final me = widget.me;
    if (me == null) return;
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            appBar: AppBar(
              backgroundColor: attGreen,
              foregroundColor: Colors.white,
              centerTitle: true,
              title: const Text(
                'دەوامی من',
                style: TextStyle(fontWeight: FontWeight.w900),
              ),
            ),
            body: WideBody(maxWidth: 760, child: _features.faceReference && me.workerFaceStatus != 'approved'
                ? FaceRefGate(me: me)
                : DutyPanel(me: me)),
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
            const Icon(Icons.power_settings_new_rounded, color: attRed),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'دەوامی خۆت دەست پێ نەکردووە. وەک کرێکاران، ئامادەبوون و شوێنی چاودێرانیش تۆمار دەکرێت.',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.sm),
              ),
            ),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: attRed),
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
    final now = DateTime.now();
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

  DateTime get _day => widget.date ?? DateTime.now();

  /// دەتوانرێت گواستنەوە بکرێت؟ (چاودێر: تەنها ئەمڕۆ؛ ئەدمین: هەر ڕۆژێک)
  bool get _canAssign => widget.adminMode || !_pastDay;

  Future<void> _afterAssign(String r, String okText) async {
    if (!mounted) return;
    attSnack(
      context,
      r == 'ok' ? okText : AttendanceService.message(r),
      ok: r == 'ok',
    );
    if (r == 'ok') {
      _dirty = false;
      await _load();
    }
  }

  /// هێنانی کرێکارێکی تیمێکی تر وەک جێگرەوە بۆ ئەم تیمە
  Future<void> _addSubstitute() async {
    final team = _team, shift = _shift, roster = _roster;
    if (team == null || shift == null || roster == null) return;
    if (_dirty && !await _confirmLeave()) return;
    if (!mounted) return;
    // ئەوانەی ئەمڕۆ نەهاتوون یان ئامادەنەبوون نیشانە کراون (بۆ «لە شوێنی کێ»)
    final missing = [
      for (final w in _active(roster))
        if (!w.isBorrowed &&
            !w.onLeave &&
            (_absent.contains(w.workerId) ||
                _presence(w) == AppPresence.notCame))
          w,
    ];
    final picked = await showAppSheet<(AvailableWorker, int?, String)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _SubstituteSheet(
        teamName: team.name,
        shiftName: _shiftName(shift),
        missing: missing,
        loader: () =>
            (widget.availableLoader ??
            (t, s) => AttendanceService.availableWorkers(
              t,
              s,
              date: widget.date,
            ))(team.key, shift),
      ),
    );
    if (picked == null) return;
    try {
      final r = await AttendanceService.assignWorker(
        picked.$1.workerId,
        team.key,
        date: _day,
        shift: shift,
        replaces: picked.$2,
        note: picked.$3,
      );
      await _afterAssign(r, '${picked.$1.name} وەک جێگرەوە زیاد کرا ✅');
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
    if (team == null || shift == null) return;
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
                            color: to == e.key ? attBlue : AppColors.muted,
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
    if (ok != true) return;
    try {
      final r = await AttendanceService.assignWorker(
        w.workerId,
        to,
        date: _day,
        shift: shift,
        note: text,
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

  Future<void> _cancelAssignment(AttRosterEntry w) async {
    final id = w.assignmentId;
    if (id == null) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: const Text('هەڵوەشاندنەوەی جێگرەوە'),
          content: Text('${w.name} دەگەڕێتەوە بۆ لیستی تیمی خۆی.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('نەخێر'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('هەڵوەشاندنەوە'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      final r = await AttendanceService.cancelAssignment(id);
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
          content: const Text(
            'گۆڕانکارییەکانت نەنێردراون. دەتەوێت بەبێ ناردن بڕۆیت؟',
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
      canPop: !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave() && context.mounted) {
          _dirty = false;
          Navigator.of(context).pop();
        }
      },
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.wash,
          appBar: AppBar(
            backgroundColor: AppColors.brandDeep,
            foregroundColor: Colors.white,
            elevation: 0,
            scrolledUnderElevation: 0,
            centerTitle: true,
            title: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  widget.adminMode && _team != null
                      ? _team!.name
                      : 'ژینگەپارێزی کەلار',
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: AppText.xl,
                  ),
                ),
                Text(
                  _pastDay
                      ? 'ئامادەبوونی ${AttendanceService.dmy(widget.date!)}'
                      : 'ئامادەبوونی ئەمڕۆ',
                  style: const TextStyle(fontSize: AppText.sm, color: Colors.white70),
                ),
              ],
            ),
            actions: [
              // ⏻ دەوامی خۆم و ⟳ نوێکردنەوە دیارن؛ هەموو شتەکانی تر لە «⋮» دان (بە ناو و ئایکۆن)
              if (widget.me?.workerId != null && !widget.adminMode)
                ListenableBuilder(
                  listenable: DutyService.instance,
                  builder: (context, _) => IconButton(
                    tooltip: 'دەوامی من',
                    icon: Icon(
                      Icons.power_settings_new_rounded,
                      color:
                          DutyService.instance.active &&
                              !DutyService.instance.quiet
                          ? Colors.lightGreenAccent
                          : Colors.white,
                    ),
                    onPressed: _openMyDuty,
                  ),
                ),
              IconButton(
                tooltip: 'نوێکردنەوە',
                onPressed: _loading ? null : _load,
                icon: const Icon(Icons.refresh_rounded),
              ),
              if (!widget.adminMode)
                IconButton(
                  tooltip: 'زیاتر',
                  icon: const Icon(Icons.more_vert_rounded),
                  onPressed: _openMainSheet,
                ),
            ],
          ),
          body: WideBody(maxWidth: 980, child: teams == null
              ? (_error != null
                    ? attErrorView(_error!, _init)
                    : const Center(child: CircularProgressIndicator()))
              : teams.isEmpty
              ? attEmptyView(
                  Icons.lock_outline_rounded,
                  'تۆ وەک چاودێری هیچ تیمێک دانەنراویت.\nبا بەڕێوەبەر لە بەشی «بەکارهێنەران» تیمەکەت دیاری بکات.',
                )
              : widget.adminMode
              ? _body(teams)
              : Column(children: [const ReceiptsBanner(), Expanded(child: _body(teams))])),
          bottomNavigationBar: _bottomBar(),
        ),
      ),
    );
  }

  /// ⋮ هەموو بەشەکان (پەڕەی خوارەوە)
  /// دوای گەڕانەوە لە پەڕەیەک، مەنیوەکە لە هەمان شوێن دووبارە دەکرێتەوە
  Future<void> _openMainSheet() async {
    resetActionSheetScroll('sup-main');
    while (mounted) {
      final v = await _mainSheetOnce();
      if (v == null || !mounted) return;
      await _menu(v);
      if (!_reopenAfter.contains(v)) return;
    }
  }

  static const _reopenAfter = {
    'receipts',
    'profile',
    'myaccount',
    'myqr',
    'requests',
    'store',
    'workshop',
    'month0',
    'month-1',
  };

  Future<String?> _mainSheetOnce() {
    return showActionSheet(
      context,
      memoryKey: 'sup-main',
      header: SheetPersonHeader(
        name: widget.me?.name ?? 'چاودێر',
        icon: Icons.shield_rounded,
        pills: [
          ('چاودێر', AppColors.brand),
          if (_team != null) (_team!.name, AppColors.muted),
        ],
      ),
      sections: [
        // نەخشە، سکاڵا، سەیارە و وێنەی سەرەکی تەنها بۆ ئەدمینن
        SheetSection('تیمەکەم', [
          if (_team != null && _features.supervisorRequests)
            const SheetAction(
              'requests',
              Icons.person_add_alt_1_rounded,
              'داواکارییەکان',
              subtitle: 'زیادکردن و لابردنی کرێکار',
              color: attBlue,
            ),
          const SheetAction(
            'swaps',
            Icons.car_crash_rounded,
            'گۆڕینی سەیارە',
            subtitle: 'شۆفێر سەیارەیەکی تر بەکاردێنێت',
            color: Color(0xFF4B3F8F),
          ),
          const SheetAction(
            'lots',
            Icons.inventory_2_rounded,
            'کەرەستەی لای من',
            subtitle: 'دابەشکردنی هێلەک، بێڵ… بە سکانی QR',
            color: AppColors.brandDeep,
          ),
        ]),
        if (_storeKeeper)
          SheetSection('مەخزەن', [
            SheetAction(
              'store',
              Icons.warehouse_rounded,
              'مەخزەن',
              subtitle: 'گاز و کەرەستە: دان و هاتن',
              color: AppColors.fuel,
            ),
          ]),
        if (_workshop)
          SheetSection('وەرشە', [
            const SheetAction(
              'workshop',
              Icons.car_repair_rounded,
              'وەرشە',
              subtitle: 'چاکردنەوەی ئۆتۆمبێل بە QR',
              color: Color(0xFF2F4A5C),
            ),
          ]),
        SheetSection('لیستی ئامادەبوون بۆ چاپ (PDF)', grid: true, [
          if (_team != null) ...[
            SheetAction(
              'month0',
              Icons.fact_check_rounded,
              'ئەم مانگە',
              subtitle: 'بۆ چاپ و ئیمزا',
            ),
            SheetAction(
              'month-1',
              Icons.history_rounded,
              'مانگی پێشوو',
              subtitle: 'بۆ ئەرشیف',
              color: AppColors.muted,
            ),
          ],
        ]),
        SheetSection('هەژمارەکەم', [
          if (widget.staffId != null)
            const SheetAction(
              'profile',
              Icons.account_circle_rounded,
              'پرۆفایلەکەم',
              subtitle: 'زانیاری و وێنە',
            ),
          if (widget.staffId != null && widget.me != null)
            const SheetAction(
              'myaccount',
              Icons.receipt_long_rounded,
              'مووچە و لێبڕینەکانم',
              subtitle: 'هۆکار، وێنە و شوێنی هەر لێبڕینێک',
              color: attRed,
            ),
          if (widget.staffId != null)
            SheetAction(
              'myqr',
              Icons.qr_code_2_rounded,
              'QR ـی ناسنامەکەم',
              subtitle: 'بۆ وەرگرتنی کەرەستە لە مەخزەن',
              color: AppColors.fuel,
            ),
          SheetAction(
            'receipts',
            Icons.inventory_2_rounded,
            'وەرگرتنەکان',
            subtitle: 'پشتڕاستکردنەوەی کەرەستە، گاز و چاکردنەوە',
            color: AppColors.warn,
          ),
          SheetAction(
            'settings',
            Icons.settings_rounded,
            'ڕێکخستنەکان',
            subtitle: 'فۆنت، قەبارەی نووسین، ئاگادارکردنەوە',
            color: AppColors.brand,
          ),
          const SheetAction(
            'help',
            Icons.help_outline_rounded,
            'یارمەتی',
            subtitle: 'چۆن ئەپەکە بەکاربهێنم',
            color: Color(0xFF2B6CB0),
          ),
          if (widget.team == null)
            SheetAction(
              'logout',
              Icons.logout_rounded,
              'چوونەدەرەوە',
              color: AppColors.absent,
            ),
        ]),
      ],
    );
  }

  Future<void> _menu(String v) async {
    final nav = Navigator.of(context);
    switch (v) {
      case 'receipts':
        await nav.push(MaterialPageRoute(builder: (_) => const ReceiptsScreen()));
        ReceiptService.refresh();
      case 'settings':
        await openSettings(context, SettingsRole.supervisor, help: const [
          HelpRole.supervisor,
          HelpRole.worker,
          HelpRole.driver,
          HelpRole.store,
          HelpRole.workshop,
        ]);
      case 'help':
        await nav.push(
          MaterialPageRoute(
            builder: (_) => const HelpScreen(
              role: HelpRole.supervisor,
              roles: [
                HelpRole.supervisor,
                HelpRole.worker,
                HelpRole.driver,
                HelpRole.store,
                HelpRole.workshop,
              ],
            ),
          ),
        );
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
      case 'store':
        await nav.push(MaterialPageRoute(builder: (_) => const StoreScreen()));
      case 'workshop':
        await nav.push(
          MaterialPageRoute(builder: (_) => const WorkshopScreen()),
        );
      case 'logout':
        confirmSignOut(context);
    }
  }

  Widget _body(List<AttTeam> teams) {
    final roster = _roster;
    final q = _query.trim();
    final shown = roster
        ?.where((r) => q.isEmpty || r.name.contains(q))
        .where(_matches)
        .toList();
    final ready = roster != null && roster.isNotEmpty;
    return RefreshIndicator(
      onRefresh: () async {
        setState(() => _swapTick++);
        await _load();
      },
      child: CustomScrollView(
        slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
            sliver: SliverList.list(
              children: [
                if (!widget.adminMode)
                  SwapPendingBanner(key: ValueKey('swapb-$_swapTick')),
                if (!widget.adminMode)
                  MyLotsBanner(key: ValueKey('lotsb-$_swapTick')),
                if (teams.length > 1)
                  SizedBox(
                    height: 42,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        for (final t in teams)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: _Pill(
                              label: t.name,
                              selected: _team?.key == t.key,
                              onTap: () async {
                                if (_team?.key == t.key ||
                                    !await _confirmLeave()) {
                                  return;
                                }
                                setState(() {
                                  _team = t;
                                  _roster = null;
                                });
                                _load();
                              },
                            ),
                          ),
                      ],
                    ),
                  )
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
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                    ),
                    child: Row(
                      children: [
                        for (final sh in _shifts)
                          Expanded(
                            child: _ShiftTab(
                              label: sh.name,
                              evening: sh.key == 'evening',
                              selected: _shift == sh.key,
                              onTap: () async {
                                if (_shift == sh.key || !await _confirmLeave()) {
                                  return;
                                }
                                setState(() {
                                  _shift = sh.key;
                                  _roster = null;
                                });
                                _load();
                              },
                            ),
                          ),
                      ],
                    ),
                  ),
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
          ),
          // 🔎 گەڕان و فلتەرەکان: لە سەرەوە دەمێننەوە کاتی سکرۆڵ
          if (ready)
            SliverPersistentHeader(
              pinned: true,
              delegate: _PinnedBar(
                height: 86 + 48 * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.2),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextField(
                      controller: _search,
                      focusNode: _searchFocus,
                      decoration: InputDecoration(
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surface,
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(tooltip: 'داخستن', 
                                icon: const Icon(Icons.close_rounded),
                                onPressed: () => setState(() {
                                  _query = '';
                                  _search.clear();
                                }),
                              ),
                        hintText: _phase2
                            ? 'گەڕان بە ناو'
                            : 'ناوی ئەوەی نەهاتووە بنووسە',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          borderSide: BorderSide.none,
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          borderSide: BorderSide(
                            color: AppColors.line,
                          ),
                        ),
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                    const SizedBox(height: 8),
                    _filterPills(roster),
                  ],
                ),
              ),
            ),
          if (ready)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 24),
              sliver: SliverList.list(
                children: [
                  _absentBar(roster),
                  _lentBanner(roster),
                  _summary(roster),
                  if (_canAssign && !_closed)
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(
                          foregroundColor: attBlue,
                          minimumSize: const Size(48, 48),
                        ),
                        onPressed: _addSubstitute,
                        icon: const Icon(Icons.person_add_alt_rounded),
                        label: const Text('زیادکردنی جێگرەوە لە تیمێکی تر'),
                      ),
                    ),
                  if (_restDay != null)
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
                                  'نەهاتنی ئەمڕۆ لە مووچە کەم ناکرێتەوە — مەگەر سبەی (شەممە) ئامادەنەبوون بێت.',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: AppColors.fg(Color(0xFF9A3F0B)),
                        ),
                      ),
                    )
                  else if (_phase2 && !_autoMode)
                    Text(
                      'لەسەر ناوی ئەوانە بدە کە ئامادەنەبوون. ئەوانی تر ئامادە تۆمار دەکرێن.',
                      style: TextStyle(
                        color: AppColors.muted,
                        fontSize: AppText.sm,
                      ),
                    ),
                  const SizedBox(height: 6),
                  if (shown!.isEmpty && _filter != null)
                    Padding(
                      padding: const EdgeInsets.all(20),
                      child: Center(
                        child: Text(
                          'کەس لەم بەشەدا نییە',
                          style: TextStyle(color: Theme.of(context).hintColor),
                        ),
                      ),
                    ),
                  if (!_autoMode)
                    for (final (i, w) in shown.indexed) _workerTile(w, i + 1)
                  else ...[
                    // 📱 دوو بەش: بێ مۆبایل (چاودێر دەینێرێت) و خاوەن مۆبایل (خۆیان ئامادە دەبن)
                    for (final (title, sub, icon, list) in [
                      (
                        'بێ مۆبایل',
                        'تۆ ئامادەبوونیان دەنێریت',
                        Icons.fact_check_rounded,
                        [
                          for (final w in shown)
                            if (!w.hasPhone) w,
                        ],
                      ),
                      (
                        'خاوەن مۆبایل',
                        'کە گەیشتە لات و دوگمەی کاری داگرت، خۆکار ئامادە دەبێت',
                        Icons.phone_android_rounded,
                        [
                          for (final w in shown)
                            if (w.hasPhone) w,
                        ],
                      ),
                    ])
                      if (list.isNotEmpty) ...[
                        _listHeader(title, sub, icon, list.length),
                        for (final (i, w) in list.indexed)
                          _workerTile(w, i + 1),
                      ],
                  ],
                ],
              ),
            ),
        ],
      ),
    );
  }

  /// فلتەرەکان وەک شریتێکی بچووک لە ژێر گەڕان (لە سەرەوە دەمێنێتەوە)
  Widget _filterPills(List<AttRosterEntry> all) {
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
        (AppPresence.notCame, 'نەهاتوون'),
        (AppPresence.leave, 'مۆڵەت'),
        (AppPresence.noPhone, 'بێ مۆبایل'),
      ]) {
        if ((counts[p] ?? 0) > 0 ||
            p == AppPresence.came ||
            p == AppPresence.notCame) {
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
    // قەبارەی تەواو (≥ 48 بۆ پەنجە)؛ ئەگەر جێ نەبوو بە لادا ڕادەکێشرێت، نەک بچووک بکرێتەوە
    return SizedBox(
      height: 52,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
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
                  onTap: () => setState(
                    () => _filter = _filter == key || key == null ? null : key,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _statusCard(AttStatus s) {
    final color = !s.open ? attRed : (s.submitted ? attGreen : attOrange);
    final title = s.submitted
        ? 'نێردرا لە ${attTime(s.submittedAt!)}'
        : (!s.open ? 'کاتی ناردن تەواو بووە' : 'هێشتا نەنێردراوە');
    final sub = s.submitted
        ? '${s.absentCount} ئامادەنەبوون لە ${s.totalCount} کەس'
        : (!s.open
              ? (widget.adminMode
                    ? 'ئەدمین دەتوانێت بیگۆڕێت'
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
          Icon(icon, size: 14, color: AppColors.muted),
          const SizedBox(width: 4),
          Text(
            text,
            style: TextStyle(
              fontSize: AppText.sm,
              fontWeight: FontWeight.w700,
              color: AppColors.ink,
            ),
          ),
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
                  !s.open
                      ? Icons.lock_clock_rounded
                      : (s.submitted
                            ? Icons.task_alt_rounded
                            : Icons.schedule_rounded),
                  color: color,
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
                        color: color,
                      ),
                    ),
                    Text(
                      sub,
                      style: TextStyle(
                        fontSize: AppText.sm,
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
            ],
          ),
        ],
      ),
    );
  }

  AppPresence _presence(AttRosterEntry w) => appPresence(
    onLeave: w.onLeave,
    hasPhone: w.hasPhone,
    started: w.startedAt != null,
  );

  /// بۆ ژمارە و فلتەر: لە دۆخی خۆکار هەمووان «هات/نەهات»ن (بێ مۆبایل بەپێی نیشانەی چاودێر)
  AppPresence _dayPresence(AttRosterEntry w) {
    final p = _presence(w);
    if (!_autoMode) return p;
    if (p == AppPresence.noPhone) {
      return _absent.contains(w.workerId)
          ? AppPresence.notCame
          : AppPresence.came;
    }
    if (p == AppPresence.came && _absent.contains(w.workerId)) {
      return AppPresence.notCame;
    }
    return p;
  }

  /// ئەپ و نیشانەی چاودێر یەک ناڵێن؟ (هات بەڵام ئامادەنەبوون، یان نەهات بەڵام ئامادە)
  bool _mismatch(AttRosterEntry w) {
    if (w.isLent || !_phase2 || _auto(w)) return false;
    final p = _presence(w);
    final absent = _absent.contains(w.workerId);
    return (p == AppPresence.came && absent) ||
        (p == AppPresence.notCame && !absent);
  }

  /// هەموو ئەوانەی دوگمەیان دانەگرتووە (سوور) وەک ئامادەنەبوون نیشانە دەکات
  void _markNotCame() {
    final roster = _roster;
    if (roster == null || _closed) return;
    final ids = [
      for (final w in _active(roster))
        if (_presence(w) == AppPresence.notCame) w.workerId,
    ];
    if (ids.isEmpty) return;
    setState(() {
      _absent.addAll(ids);
      _dirty = true;
    });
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
                : 'لیستی ئەم شەفتە نەنێردراوە و کاتی ناردن تەواو بووە. ئەم ڕۆژە بۆ کرێکاران وەک «تۆمار نەکراو» دەمێنێتەوە تا ئەدمین تۆماری بکات؛ پەیوەندی بە ئەدمینەوە بکە.',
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
        _hint(
          Icons.info_outline_rounded,
          'تەنها نەهاتووەکان نیشانە بکە: ناوەکەی بگەڕێ و لەسەری بدە. ئەوانی تر خۆکار ئامادەن، پاشان «ناردن».',
        ),
      ],
    );
  }

  /// ناونیشانی بەشێکی لیست (بێ مۆبایل / خاوەن مۆبایل)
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
              Text(
                sub,
                style: TextStyle(
                  fontSize: AppText.sm,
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
      Icon(icon, size: 16, color: color ?? AppColors.muted),
      const SizedBox(width: 6),
      Expanded(
        child: Text(
          text,
          style: TextStyle(
            fontSize: AppText.sm,
            height: 1.45,
            color: color ?? AppColors.muted,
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
                'بێ مۆبایل: تۆ نیشانەیان دەکەیت و دەینێریت. ئامادەبوونی خۆشت لەگەڵیدا دەچێت.',
              ),
              const SizedBox(height: 10),
              _hint(
                Icons.phone_android_rounded,
                'خاوەن مۆبایل: کە گەیشتە لات و دوگمەی «دەستپێکردنی کار»ی داگرت، خۆکار ئامادە دەبێت. '
                'ئەگەر تا کۆتایی شەفت دایینەگرێت، ئامادەنەبوو دەبێت.',
              ),
              const SizedBox(height: 10),
              _hint(
                Icons.touch_app_rounded,
                'ئەگەر هات بەڵام مۆبایلەکەی کار ناکات، دەست لە ناوەکەی بدە.',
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
    final withApp =
        roster.length -
        (counts[AppPresence.noPhone] ?? 0) -
        (counts[AppPresence.leave] ?? 0);
    return _ProgressCard(
      segments: [
        for (final p in AppPresence.values) (counts[p] ?? 0, presenceColor(p)),
      ],
      headline: _autoMode
          ? (roster.length - (counts[AppPresence.leave] ?? 0) <= 0
                ? ''
                : '$came لە ${roster.length - (counts[AppPresence.leave] ?? 0)} هاتوون  •  $notCame نەهاتوون')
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
                    'تەنها بێ مۆبایلەکان نیشانە بکە و بنێرە.',
                  ),
                ),
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: AppColors.brand,
                ),
              ],
            ),
          )
        else
          _hint(
            Icons.palette_outlined,
            'ڕەنگ: بەپێی دوگمەی «دەستپێکردنی کار»ی ئەپ. ✓/✗: نیشانەی تۆ.',
          ),
        if (mismatches > 0) ...[
          const SizedBox(height: 6),
          _hint(
            Icons.warning_amber_rounded,
            '$mismatches کەس ناکۆکن — دووبارە بیانپشکنە.',
            color: attOrange,
          ),
        ] else if (!_autoMode) ...[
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
        if (notCame > 0 && !_closed && !_autoMode) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: FilledButton.tonalIcon(
              style: FilledButton.styleFrom(
                foregroundColor: attRed,
                backgroundColor: attRed.withValues(alpha: .09),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: _markNotCame,
              icon: const Icon(Icons.playlist_remove_rounded),
              label: Text('$notCame سوورەکە وەک ئامادەنەبوون نیشانە بکە'),
            ),
          ),
        ],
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
            const SheetAction(
              'calendar',
              Icons.calendar_month_rounded,
              'ڕۆژژمێری ئامادەنەبوون',
              subtitle: 'ئامادەبوون و ئامادەنەبوونی هەر ڕۆژێکی مانگ',
              color: attBlue,
            ),
            if (_canAssign && w.assignmentId != null)
              const SheetAction(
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
    margin: const EdgeInsets.symmetric(vertical: 3),
    color: attBlue.withValues(alpha: 0.06),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(AppRadius.md),
      side: BorderSide(color: attBlue.withValues(alpha: 0.45)),
    ),
    child: ListTile(
      onTap: () => _toggle(w),
      leading: const Icon(Icons.swap_horiz_rounded, color: attBlue, size: 30),
      title: Row(
        children: [
          Flexible(
            child: Text(
              w.name,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: AppColors.muted,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: attBlue,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'چووەتە لای ${w.lentTo}',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: AppText.xs,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
      subtitle: Text(
        'ئەمڕۆ چووەتە لای «${w.lentTo}»'
        '${w.replacesName == null ? '' : ' — لە شوێنی ${w.replacesName}'}'
        '\nلێرە ئامادەنەبوون نییە؛ ئامادەنەبوونەکەی لەوێ دەنێردرێت',
        style: const TextStyle(
          fontSize: AppText.sm,
          fontWeight: FontWeight.w700,
          color: attBlue,
        ),
      ),
      isThreeLine: true,
      trailing: _assignMenu(w),
    ),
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
            style: const TextStyle(fontWeight: FontWeight.w900, color: attBlue),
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
    final p = _presence(w);
    // قۆناغی ١: ڕەنگ تەنها بەپێی نیشانەی چاودێرە (ئەپی کرێکار بەکارنایەت)
    final color = _phase2
        ? presenceColor(p)
        : (w.onLeave
              ? attBlue
              : (absent
                    ? attRed
                    : (!_dirty && _missed ? AppColors.muted : attGreen)));
    final mismatch = _mismatch(w);
    final appText = !_phase2 && p != AppPresence.leave
        ? null
        : switch (p) {
            AppPresence.came =>
              'هات — لە ${attClock(w.startedAt!)} دوگمەی کاری داگرت',
            AppPresence.notCame => 'دوگمەی کاری دانەگرتووە',
            AppPresence.leave => 'مۆڵەتی هەیە — ئامادەنەبوون نییە',
            AppPresence.noPhone => 'بێ مۆبایل — بە چاوی خۆت بیپشکنە',
          };
    final auto = _auto(w);
    // 📱 خاوەن مۆبایل کە هێشتا دوگمەی کاری دانەگرتووە: چاوەڕێ (نە ئامادە، نە ئامادەنەبوو)
    final waiting = auto && !absent && w.startedAt == null;
    // دۆخی خۆکار: تەنها یەک دێڕی کورت (ڕوونکردنەوەکە یەکجار لە سەرەوەی بەشەکەیە)
    final autoText = !auto
        ? null
        : absent
        ? (w.startedAt != null
              ? 'هات — ${attClock(w.startedAt!)} • ئامادەنەبوو'
              : 'ئامادەنەبوو')
        : waiting
        ? 'چاوەڕێی دوگمەی کار'
        : 'هات — ${attClock(w.startedAt!)}';
    // نەنێردراوە: نە ✓ نە ✗، بەڵکو «تۆمار نەکراو»
    final unknown = !_phase2 && _missed && !_dirty && !absent && !w.onLeave;
    final mark = w.onLeave
        ? attBlue
        : (absent ? attRed : (waiting || unknown ? AppColors.muted : attGreen));
    // قۆناغی ١ و ئامادە و هیچ تێبینییەک: تەنها یەک دێڕ (لیستێکی کورتتر بۆ ١٠٠+ کەس)
    final plain =
        !_phase2 &&
        _restDay == null &&
        !absent &&
        !w.onLeave &&
        !w.isBorrowed &&
        w.endedEarlyAt == null &&
        !mismatch;
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      color: absent ? AppColors.soft(Color(0xFFFFF5F4)) : AppColors.surface,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        side: mismatch
            ? const BorderSide(color: attOrange, width: 2)
            : BorderSide.none,
      ),
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: color, width: 4)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsetsDirectional.fromSTEB(12, 4, 4, 4),
          onTap: () => _toggle(w),
          leading: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            width: plain ? 32 : 40,
            height: plain ? 32 : 40,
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
                              ? Icons.hourglass_empty_rounded
                              : (unknown
                                    ? Icons.help_outline_rounded
                                    : Icons.check_rounded))),
              color: absent ? Colors.white : mark,
              size: plain ? 20 : 24,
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
                      fontSize: AppText.sm,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              Flexible(
                child: Text(
                  w.name,
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    decoration: absent ? TextDecoration.lineThrough : null,
                  ),
                ),
              ),
              if (w.isBorrowed) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: attBlue,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: const Text(
                    'جێگرەوە',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: AppText.xs,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ],
          ),
          dense: plain,
          visualDensity: plain ? VisualDensity.compact : null,
          subtitle: plain
              ? null
              : Text.rich(
                  TextSpan(
                    children: [
                      if (w.isBorrowed)
                        TextSpan(
                          text:
                              'لە «${w.borrowedFrom}» ـەوە${w.replacesName == null ? '' : ' — لە شوێنی ${w.replacesName}'}\n',
                          style: const TextStyle(
                            color: attBlue,
                            fontWeight: FontWeight.w800,
                            fontSize: AppText.sm,
                          ),
                        ),
                      if (autoText != null)
                        TextSpan(
                          text: autoText,
                          style: TextStyle(
                            color: absent
                                ? attRed
                                : (waiting ? attOrange : attGreen),
                            fontWeight: FontWeight.w800,
                            fontSize: AppText.sm,
                          ),
                        )
                      else if (appText != null)
                        TextSpan(
                          text: appText,
                          style: TextStyle(
                            color: color,
                            fontWeight: FontWeight.w700,
                            fontSize: AppText.sm,
                          ),
                        ),
                      if (!w.onLeave && !auto)
                        TextSpan(
                          text:
                              '${appText == null ? '' : '\n'}نیشانەی تۆ: ${absent ? (_restDay != null ? 'نەهات (پشوو)' : 'ئامادەنەبوون') : (_invert ? 'هات — ئیزافی' : 'ئامادە')}',
                          style: TextStyle(
                            color: absent ? attRed : attGreen,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      if (absent && w.absentNote != null)
                        TextSpan(
                          text: '\n🚪 ${w.absentNote}',
                          style: const TextStyle(
                            fontSize: AppText.sm,
                            color: attRed,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      if (mismatch)
                        const TextSpan(
                          text: '   ⚠️ ناکۆکە، دڵنیابەرەوە',
                          style: TextStyle(
                            color: attOrange,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      if (w.endedEarlyAt != null)
                        TextSpan(
                          text:
                              '\n🚪 لە ${attClock(w.endedEarlyAt!)} ڕۆیشت — ${endReasons[w.endReason] ?? ''}',
                          style: const TextStyle(
                            fontSize: AppText.sm,
                            color: attOrange,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ),
                ),
          // تەنها کاتێک دوو دێڕ یان زیاتر هەبێت (ڕیزی مۆڵەت بەتاڵی زیادەی تێدا نەبێت)
          isThreeLine:
              [
                w.isBorrowed,
                appText != null || autoText != null,
                !w.onLeave && !auto,
                absent && w.absentNote != null,
                w.endedEarlyAt != null,
              ].where((b) => b).length >=
              2,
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

  /// 🧾 کردارەکانی کرێکارێک (پەڕەی خوارەوە)
  Future<void> _openWorkerSheet(AttRosterEntry w, bool absent) async {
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
        : ('ئامادە', AppColors.present);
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
          const SheetAction(
            'calendar',
            Icons.calendar_month_rounded,
            'ڕۆژژمێر',
            subtitle: 'ئامادەنەبوونی ئەم مانگە',
            color: attBlue,
          ),
        ]),
        SheetSection('ئەمڕۆ', [
          if (_fixOnly && !w.onLeave)
            const SheetAction(
              'correction',
              Icons.edit_note_rounded,
              'داوای چاککردن',
              subtitle: 'بە هەڵە نیشانە کراوە، بۆ ئەدمین دەچێت',
              color: attBlue,
            ),
          if (_canAssign && w.isBorrowed && w.assignmentId != null)
            const SheetAction(
              'cancel_assign',
              Icons.undo_rounded,
              'هەڵوەشاندنەوەی جێگرەوە',
              color: attOrange,
            ),
          if (_canAssign && !w.isBorrowed)
            const SheetAction(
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
            if (money) ...const [
              SheetAction(
                'overtime',
                Icons.more_time_rounded,
                'ئیزافی کار',
                subtitle: 'کاتژمێر یان ڕۆژی زیادە',
              ),
              SheetAction(
                'deduction',
                Icons.remove_circle_outline_rounded,
                'لێبڕین',
                subtitle: 'بە هۆکار و وێنە',
                color: attOrange,
              ),
            ],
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

  Widget? _bottomBar() {
    final roster = _roster;
    if (roster == null || roster.isEmpty || _team == null) return null;
    final closed = _fixOnly;
    final submitted = _pastDay
        ? roster.any((r) => r.present != null)
        : (_status?.submitted ?? false);
    final label = closed
        ? (_missed
              ? 'نەنێردرا • کاتی ناردن تەواو بووە'
              : 'بۆ چاککردن دەست لە ناوێک بدە')
        : _invert
        ? '${submitted ? 'ناردنەوە' : 'ناردن'}  •  ${_active(roster).where((r) => !r.onLeave && !_absent.contains(r.workerId)).length} هاتوون (پشوو)'
        : _autoMode
        ? '${submitted ? 'ناردنەوە' : 'ناردن'}  •  ${_absent.length} ئامادەنەبوون لە ${_active(roster).where((r) => !r.hasPhone && !r.onLeave).length} بێ مۆبایل'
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
          padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
          child: SizedBox(
            height: 54,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: closed ? AppColors.muted : attGreen,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                ),
              ),
              onPressed: closed || _sending ? null : _send,
              icon: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Icon(closed ? Icons.lock_rounded : Icons.send_rounded),
              label: Text(
                label,
                maxLines: 2,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: closed ? 13.5 : 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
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
    color: selected ? attGreen : AppColors.surface,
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
              Text(
                label,
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: AppText.lg,
                  color: selected ? Colors.white : AppColors.ink,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// هەڵبژاردنی جێگرەوە: لە شوێنی کێ + کرێکارێکی تیمێکی تر + تێبینی
class _SubstituteSheet extends StatefulWidget {
  const _SubstituteSheet({
    required this.teamName,
    required this.shiftName,
    required this.missing,
    required this.loader,
  });

  final String teamName;
  final String shiftName;
  final List<AttRosterEntry> missing;
  final Future<List<AvailableWorker>> Function() loader;

  @override
  State<_SubstituteSheet> createState() => _SubstituteSheetState();
}

class _SubstituteSheetState extends State<_SubstituteSheet> {
  List<AvailableWorker>? _list;
  bool _error = false;
  int? _replaces;
  String _query = '';
  final _note = TextEditingController();

  @override
  void initState() {
    super.initState();
    _replaces = widget.missing.length == 1
        ? widget.missing.first.workerId
        : null;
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
      // ئەوانەی ئەمڕۆ هاتوون سەرەتا
      l.sort(
        (a, b) => (a.startedAt == null ? 1 : 0).compareTo(
          b.startedAt == null ? 1 : 0,
        ),
      );
      if (mounted) setState(() => _list = l);
    } catch (e) {
      debugPrint('⚠️ available workers: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim();
    final list = _list?.where((w) => q.isEmpty || w.name.contains(q)).toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          builder: (context, scroll) => ListView(
            controller: scroll,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Text(
                'جێگرەوە بۆ ${widget.teamName}',
                style: const TextStyle(
                  fontSize: AppText.xl,
                  fontWeight: FontWeight.w900,
                ),
              ),
              Text(
                '${widget.shiftName} — تەنها بۆ ئەمڕۆ. موچەی خۆی وەردەگرێت و سبەی دەگەڕێتەوە بۆ تیمی خۆی.',
                style: TextStyle(
                  fontSize: AppText.sm,
                  color: Theme.of(context).hintColor,
                ),
              ),
              const SizedBox(height: 12),
              if (widget.missing.isNotEmpty) ...[
                const Text(
                  'لە شوێنی کێ؟',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final m in widget.missing)
                      ChoiceChip(
                        label: Text(m.name),
                        selected: _replaces == m.workerId,
                        selectedColor: attRed.withValues(alpha: 0.2),
                        onSelected: (v) =>
                            setState(() => _replaces = v ? m.workerId : null),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
              ],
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
                  'هیچ کرێکارێکی بەردەست نییە',
                )
              else
                for (final w in list)
                  Card(
                    margin: const EdgeInsets.symmetric(vertical: 3),
                    child: ListTile(
                      leading: Icon(
                        w.startedAt != null
                            ? Icons.check_circle_rounded
                            : Icons.person_rounded,
                        color: w.startedAt != null ? attGreen : AppColors.muted,
                      ),
                      title: Text(
                        w.name,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      subtitle: Text(
                        [
                          w.teamName,
                          if (w.startedAt != null)
                            'ئەمڕۆ هاتووە ${attClock(w.startedAt!)}',
                          if (!w.hasPhone) 'بێ مۆبایل',
                        ].join(' • '),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          Navigator.pop(context, (w, _replaces, _note.text)),
                    ),
                  ),
            ],
          ),
        ),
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
  String? _busy;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await MyAttendanceCard.loader();
      if (mounted) setState(() => _items = r);
    } catch (e) {
      debugPrint('⚠️ my attendance: $e');
      if (mounted) setState(() => _items = const []);
    }
  }

  Future<void> _send(TodayStatus t, bool present) async {
    setState(() => _busy = t.shift);
    try {
      // 📍 «ئامادەم» شوێن دەوێت (ئەگەر شوێنی ناردنی بۆ دانرابێت)
      final pos = present && !MyAttendanceCard.skipLocation && !kIsWeb
          ? await AttendancePointService.here()
          : null;
      if (present && !MyAttendanceCard.skipLocation) {
        if (!mounted || !await ensureInsideAttendancePoint(context, pos)) {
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
        ok: r == 'ok',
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
            const Row(
              children: [
                Icon(Icons.how_to_reg_rounded, color: attGreen),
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
                            'present' => '✅ ئامادە تۆمار کراوە',
                            'absent' => '❌ ئامادەنەبوون تۆمار کراوە',
                            'leave' => '🔵 مۆڵەتت هەیە',
                            _ => 'هێشتا نەتناردووە',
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
                  if (t.status != 'leave') ...[
                    if (_busy == t.shift)
                      const SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    else ...[
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: attGreen,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: t.status == 'present'
                            ? null
                            : () => _send(t, true),
                        child: const Text('ئامادەم'),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: attRed,
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: t.status == 'absent'
                            ? null
                            : () => _send(t, false),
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

/// شریتی سەرەوە (گەڕان + فلتەر) کە کاتی سکرۆڵ دەمێنێتەوە
class _PinnedBar extends SliverPersistentHeaderDelegate {
  _PinnedBar({required this.child, required this.height});

  final Widget child;
  final double height;

  @override
  double get minExtent => height;
  @override
  double get maxExtent => height;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    final lifted = overlapsContent || shrinkOffset > 0;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 160),
      decoration: BoxDecoration(
        color: AppColors.wash,
        boxShadow: lifted
            ? const [
                BoxShadow(
                  color: Color(0x1A0A3F24),
                  blurRadius: 14,
                  offset: Offset(0, 6),
                ),
              ]
            : null,
      ),
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(_PinnedBar old) => true;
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
    final fg = selected ? Colors.white : color;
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
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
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
                Text.rich(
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
