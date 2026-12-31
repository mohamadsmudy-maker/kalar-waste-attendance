// lib/screens/admin/duty_review_screen.dart
//
// 👁 پێداچوونەوەی هاتن: ئەو هاتنانەی شتێکیان نائاساییە (دوور، کورت، بێ شوێن، سێلفی…)، لەگەڵ وێنە و
// هۆکارەکانیان. هیچ لێبڕینێک خۆکار نییە: سەرپەرشتیار بۆ هەر یەکێک بڕیار دەدات.
// لە سەرەوە: شەفتە ڕاگیراوەکان، کە کەم کەسیان تێدا دەستی پێکردووە («کێ هاتبوو؟»).
import 'package:flutter/material.dart';

import '../../services/attendance_point_service.dart';
import '../../services/attendance_service.dart';
import '../../services/duty_review.dart';
import '../../services/features.dart';
import '../../services/ops_service.dart' show normName;
import '../../services/server_clock.dart';
import '../../services/team_areas.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../../widgets/refresh_bus.dart';
import '../attendance_widgets.dart';
import '../face_review_screen.dart';
import '../places/places_screen.dart';
import '../tracking_screen.dart';
import 'held_shift_sheet.dart';

/// هۆکارەکان بەپێی گرنگی (هەمان ڕیزی سێرڤەر)
enum ReviewReason {
  mock('mock', 'GPSی ساختە', Icons.gps_off_rounded, serious: true),
  face('face', 'ڕووخسار جیاوازە', Icons.face_retouching_off_rounded, serious: true),
  far('far', 'دوور لە شوێنی خۆی', Icons.wrong_location_rounded, serious: true),
  refused('refused', 'تۆمار نەکرا', Icons.block_rounded),
  mockTry('mock_try', 'هەوڵی GPSی ساختە', Icons.gpp_maybe_rounded, serious: true),
  noPhoto('no_photo', 'بێ سێلفی', Icons.no_photography_rounded),
  tardy('late', 'درەنگ', Icons.schedule_rounded),
  brief('short', 'کورت', Icons.timelapse_rounded),
  lost('lost', 'پچڕا', Icons.signal_cellular_connected_no_internet_0_bar_rounded),
  noPlace('no_place', 'بێ شوێن', Icons.location_off_rounded),
  gap('gap', 'ماوەیەک بێ شوێن', Icons.signal_wifi_off_rounded),
  still('live', 'سێلفی بێ زیندوویی', Icons.motion_photos_off_rounded),
  sentLate('sent_late', 'دواتر گەیشت', Icons.cloud_upload_rounded),
  missed('missed', 'پشکنینی بێ وەڵام', Icons.notifications_off_rounded),
  otherPhone('other_phone', 'مۆبایلی کەسێکی تر', Icons.phonelink_rounded),
  endAway('end_away', 'کۆتایی لە شوێنی خۆی نەبوو', Icons.sports_score_rounded);

  const ReviewReason(this.key, this.title, this.icon, {this.serious = false});

  final String key;

  /// بۆ فلتەر (کورت)
  final String title;
  final IconData icon;

  /// گومانی فێڵ: هەر یەکێک بە جیا سەیر دەکرێت
  final bool serious;

  Color get color => serious ? attRed : attOrange;

  static ReviewReason? of(String key) => values.where((r) => r.key == key).firstOrNull;
}

/// هۆکارەکە بە وردەکارییەوە («45 خولەک درەنگ»)
String reviewIssueText(ReviewIssue i) {
  final at = i.at == null ? '' : attClock(i.at!);
  return switch (i.kind) {
    'mock' => 'GPSی ساختە',
    'face' => 'لێکچوونی ڕووخسار ${i.n}%',
    'far' => '${i.n < 1000 ? '${i.n} مەتر' : '${(i.n / 1000).toStringAsFixed(1)} کم'} دوور لە شوێنی خۆی',
    'refused' => switch (i.reason) {
        'hours' => 'هەوڵی دا لە دەرەوەی کاتی کار${at.isEmpty ? '' : ' ($at)'}',
        'no_hours' => 'کاتی کاری ئەم شەفتە دانەنراوە',
        'too_old' => 'زیاتر لە هەفتەیەک دواتر گەیشت',
        'other_session' => 'دەوامەکە هی کەسێکی ترە',
        'again' => 'دووبارە هەوڵی دەستپێکردنی دا',
        'new_phone' => 'داوای ڕێگەپێدانی مۆبایلی نوێی کرد${at.isEmpty ? '' : ' ($at)'}',
        _ => 'هەڵەی تۆمارکردن${at.isEmpty ? '' : ' ($at)'}',
      },
    'mock_try' => 'هەوڵی GPSی ساختە${at.isEmpty ? '' : ' $at'}${i.n > 1 ? '، ${i.n} جار' : ''}',
    'no_photo' => 'بێ سێلفی',
    'late' => '${attMinutes(i.n)} درەنگ',
    'short' => 'تەنها ${attMinutes(i.n)} لە ${attMinutes(i.of)}${switch (endReasons[i.reason]) { final r? => ' ($r)', _ => '' }}',
    'lost' => 'پێش کۆتایی شەفت پچڕا${at.isEmpty ? '' : '، دوایین $at'}',
    'no_place' => 'بێ شوێن دەستی پێکرد',
    'gap' => '${attMinutes(i.n)} بێ شوێن${at.isEmpty ? '' : '، لە $at'}',
    'live' => 'زیندوویی سێلفی نەپشکنرا',
    'sent_late' => '${i.n} کاتژمێر دواتر گەیشت${i.byPhoneClock ? '، بە کاتژمێری مۆبایل' : ''}',
    'missed' => '${i.n} پشکنین بێ وەڵام',
    'other_phone' => 'بە مۆبایلی ${i.by.isEmpty ? 'کەسێکی تر' : i.by} دەستی پێکرد',
    'end_away' => '${i.reason == 'auto' ? 'سیستەم کارەکەی کۆتایی پێهێنا؛ ' : 'کۆتایی کار '}'
        '${i.n < 1000 ? '${i.n} مەتر' : '${(i.n / 1000).toStringAsFixed(1)} کم'} دوور لە شوێنی کۆتایی',
    _ => 'پێویستی بە سەیرکردنە',
  };
}

class DutyReviewScreen extends StatefulWidget {
  const DutyReviewScreen({super.key, required this.teams, required this.shifts, this.placed});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە: شوێنی هیچ تیمێک لەسەر نەخشە دیاری کراوە؟
  final Future<bool> Function()? placed;

  @override
  State<DutyReviewScreen> createState() => _DutyReviewScreenState();
}

class _DutyReviewScreenState extends State<DutyReviewScreen> with RefreshOn {
  List<ReviewItem>? _items;

  /// 🛟 ئەو شەفتانەی کەم کەس دەستی پێکردبوو و چاوەڕێی بڕیارن
  List<HeldShift> _held = const [];
  Object? _error;
  bool _loading = false;

  /// چەند ڕۆژ (لەگەڵ ئەمڕۆ)
  int _days = 3;

  /// بڕیاردراوەکان پیشان بدە، نەک چاوەڕوانەکان
  bool _done = false;
  ReviewReason? _reason;
  String _query = '';

  /// نە شوێنی ناردن و نە ناوچەی کاری هیچ تیمێک دیاری کراوە: «دوور لە شوێنی خۆی» نازانرێت
  bool _noPlace = false;
  final _busy = <String>{};

  @override
  void initState() {
    super.initState();
    _load();
    _loadPlaces();
  }

  @override
  void onRefreshAll() => _load();

  Future<void> _load() async {
    final days = _days;
    setState(() {
      _loading = true;
      _error = null;
    });
    final held = _loadHeld(); // هاوکات؛ هەڵەی خۆی دەگرێت
    try {
      final now = ServerClock.now();
      final l = await DutyReviewApi.load(DateTime(now.year, now.month, now.day - days + 1), now);
      await held;
      if (mounted && days == _days) setState(() => _items = l);
    } catch (e) {
      debugPrint('⚠️ duty review: $e');
      if (!mounted || days != _days) return;
      setState(() => _error = e);
      if (_items != null) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted && days == _days) setState(() => _loading = false);
    }
  }

  Future<void> _loadHeld() async {
    try {
      final l = await DutyReviewApi.holds();
      if (mounted) setState(() => _held = l);
    } catch (e) {
      debugPrint('⚠️ held shifts: $e');
    }
  }

  /// «کێ هاتبوو؟» ← ناوەکان ← تۆمارکردن
  Future<void> _decideHeld(HeldShift h) async {
    // هەموویان لە نێوانەوە تۆمارێکیان بۆ کراوە: تەنها ئاگادارییەکە دادەخرێت
    final absent = h.people.isEmpty ? const <int>{} : await showHeldShift(context, h);
    if (absent == null || !mounted) return;
    if (absent.isNotEmpty) {
      final ok = await attConfirm(
        context,
        title: '${absent.length} کەس نەهاتبوون؟',
        message: '${h.teamName} • ${h.shiftName} • ${kuLongDate(h.day)}\nوەک ئامادەنەبوو تۆمار دەکرێن و مووچەی ئەو ڕۆژەیان پێ نادرێت.',
        action: 'تۆمارکردن',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy.add(h.key));
    try {
      final r = await DutyReviewApi.decide(h, absent);
      if (!mounted) return;
      final came = h.people.length - absent.length;
      attSnack(
          context,
          r != 'ok'
              ? DutyReviewApi.message(r)
              : h.people.isEmpty
                  ? 'داخرا ✅'
                  : 'تۆمار کرا: $came هات، ${absent.length} نەهات ✅',
          ok: r == 'ok');
      if (r != 'closed') await _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _busy.remove(h.key));
    }
  }

  static Future<bool> _anyPlace() async =>
      (await AttendancePointService.list(PlaceKind.send)).isNotEmpty ||
      (await TeamAreas.list()).any((a) => a.points.length >= 3);

  Future<void> _loadPlaces() async {
    try {
      final any = await (widget.placed ?? _anyPlace)();
      if (mounted) setState(() => _noPlace = !any);
    } catch (e) {
      debugPrint('⚠️ duty review places: $e');
    }
  }

  Future<void> _openPlaces() async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const PlacesScreen()));
    if (mounted) await _loadPlaces();
  }

  String _team(String key) => widget.teams.where((t) => t.key == key).firstOrNull?.name ?? key;
  String _shift(String key) => widget.shifts.where((s) => s.key == key).firstOrNull?.name ?? key;

  static String _key(ReviewItem i) => '${i.workerId}/${i.shift}/${AttendanceService.ymd(i.date)}';

  static bool _has(ReviewItem i, ReviewReason r) => i.issues.any((x) => x.kind == r.key);

  Future<void> _pickDays() async {
    final d = await attPickSheet<int>(context, title: 'چەند ڕۆژ؟', icon: Icons.date_range_rounded, options: const [
      (3, '3 ڕۆژی دوایی', null),
      (7, '7 ڕۆژی دوایی', null),
      (30, '30 ڕۆژی دوایی', null),
    ]);
    if (d == null || d == _days || !mounted) return;
    setState(() {
      _days = d;
      _items = null;
    });
    await _load();
  }

  /// → ئایا تۆمار کرا؟
  Future<bool> _save(ReviewItem i, String? verdict) async {
    final k = _key(i);
    setState(() => _busy.add(k));
    try {
      final r = await DutyReviewApi.set(workerId: i.workerId, shift: i.shift, date: i.date, verdict: verdict);
      if (!mounted) return false;
      if (r != 'ok') {
        attSnack(context, DutyReviewApi.message(r), ok: false);
        return false;
      }
      // گەڕاندنەوە: دۆخی پێشووی ئامادەبوون تەنها سێرڤەر دەیزانێت
      if (verdict == null) {
        await _load();
      } else {
        setState(() => _items = [for (final x in _items ?? const <ReviewItem>[]) _key(x) == k ? x.decided(verdict) : x]);
      }
      return mounted;
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
      return false;
    } finally {
      if (mounted) setState(() => _busy.remove(k));
    }
  }

  Future<void> _decide(ReviewItem i, String verdict) async {
    if (verdict == 'absent') {
      final ok = await attConfirm(
        context,
        title: '${i.name} ئامادەنەبوو؟',
        message: '${kuLongDate(i.date)} • ${_shift(i.shift)}\nوەک ئامادەنەبوو تۆمار دەکرێت و مووچەی ئەو ڕۆژەی پێ نادرێت.',
        action: 'ئامادەنەبوو',
      );
      if (!ok || !mounted) return;
    }
    if (!await _save(i, verdict) || !mounted) return;
    attSnack(
      context,
      switch (verdict) {
        'absent' => '${i.name}: ئامادەنەبوو تۆمار کرا',
        'present' => '${i.name}: ئامادە تۆمار کرا ✅',
        _ => '${i.name}: وەک خۆی مایەوە ✅',
      },
      actionLabel: 'گەڕاندنەوە',
      onAction: () {
        if (mounted) _undo(i);
      },
    );
  }

  Future<void> _undo(ReviewItem i) async {
    if (await _save(i, null) && mounted) attSnack(context, '${i.name}: بڕیارەکە گەڕێندرایەوە');
  }

  Future<void> _allFine(List<ReviewItem> list, ReviewReason reason) async {
    final ok = await attConfirm(
      context,
      title: 'هەر ${list.length} هاتنەکە باشن؟',
      message: 'ئەوانەی تەنها «${reason.title}»یان هەیە وەک خۆیان دەمێننەوە و مووچەیان ناگۆڕێت. ئەوانەی هۆکارێکی تریشیان هەیە لێرە دەمێننەوە.',
      action: 'هەمووی باشە',
      danger: false,
    );
    if (!ok || !mounted) return;
    var done = 0;
    // پێنج پێنج: سێرڤەر بار نەکرێت
    for (var n = 0; n < list.length && mounted; n += 5) {
      final part = await Future.wait([for (final i in list.skip(n).take(5)) _save(i, 'ok')]);
      final good = part.where((x) => x).length;
      done += good;
      if (good < part.length) break; // هەڵەیەک: پەیامەکەی پیشان دراوە
    }
    if (mounted && done == list.length) attSnack(context, '$done هاتن وەک باش دانران ✅');
  }

  void _openRoute(ReviewItem i) => Navigator.of(context).push(MaterialPageRoute<void>(
      builder: (_) => WorkerTrackScreen(workerId: i.workerId, name: i.name, date: i.date, photo: i.photo)));

  @override
  Widget build(BuildContext context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.paper,
          appBar: ProBar(
            title: ProBarTitle('پێداچوونەوەی هاتن', subtitle: _days == 3 ? 'ئەمڕۆ و دوو ڕۆژی پێشوو' : '$_days ڕۆژی دوایی'),
            actions: [
              IconButton(tooltip: 'نوێکردنەوە', onPressed: _loading ? null : _load, icon: const Icon(Icons.refresh_rounded)),
            ],
            bottom: _loading && _items != null
                ? const PreferredSize(preferredSize: Size.fromHeight(3), child: LinearProgressIndicator(minHeight: 3))
                : null,
          ),
          body: LayoutBuilder(builder: (context, box) => _body(box.maxWidth >= 1000)),
        ),
      );

  Widget _body(bool wide) {
    final all = _items;
    if (all == null) {
      final e = _error;
      if (e == null) return const Center(child: CircularProgressIndicator());
      return ProPage(children: [
        attErrorView('$e'.contains('PGRST202') ? 'سێرڤەر هێشتا بۆ ئەم بەشە نوێ نەکراوەتەوە.' : friendlyError(e), _load, card: true),
      ]);
    }
    final q = normName(_query);
    final found = [for (final i in all) if (q.isEmpty || normName(i.name).contains(q) || normName(_team(i.team)).contains(q)) i];
    final side = [for (final i in found) if (i.waiting != _done) i];
    final reasons = {
      for (final r in ReviewReason.values)
        if (side.where((i) => _has(i, r)).length case final n when n > 0) r: n,
    };
    final reason = reasons.containsKey(_reason) ? _reason : null;
    final shown = [for (final i in side) if (reason == null || _has(i, reason)) i];
    final days = <DateTime, List<ReviewItem>>{};
    for (final i in shown) {
      (days[i.date] ??= []).add(i);
    }
    // هەمووی باشە: تەنها بۆ یەک هۆکاری سادە، و ئەوانەی هیچ هۆکارێکی تریان نییە
    final fine = reason == null || reason.serious || _done
        ? const <ReviewItem>[]
        : [for (final i in shown) if (i.issues.length == 1 && i.counted) i];
    return RefreshIndicator(
      onRefresh: _load,
      child: ProPage(
        maxWidth: wide ? ProWidth.page : 760,
        children: [
          const ProHint('ئەم هاتنانە شتێکی نائاساییان تێدایە. بەهۆیانەوە هیچ مووچەیەک خۆکار نابڕدرێت؛ تۆ بڕیار دەدەیت.'),
          const SizedBox(height: 12),
          if (_held.isNotEmpty && !_done) ...[
            ProGrid(minWidth: 330, maxCols: 3, gap: 12, children: [for (final h in _held) _heldCard(h)]),
            const SizedBox(height: 12),
          ],
          if (_noPlace) ...[_placeNote(), const SizedBox(height: 12)],
          ProFilterRow(
            search: all.length > 8
                ? ProSearch(
                    fieldKey: const Key('review-search'),
                    hint: 'گەڕان بە ناو یان تیم',
                    onChanged: (v) => setState(() => _query = v),
                  )
                : null,
            filters: [
              for (final (done, label) in const [(false, 'چاوەڕێی بڕیار'), (true, 'بڕیاردراو')])
                ProPill(
                  inkKey: Key(done ? 'review-done' : 'review-waiting'),
                  label: label,
                  count: found.where((i) => i.waiting != done).length,
                  selected: _done == done,
                  onTap: () => setState(() => _done = done),
                ),
              ProPill(
                inkKey: const Key('review-days'),
                label: '$_days ڕۆژ',
                icon: Icons.date_range_rounded,
                selected: false,
                onTap: _pickDays,
              ),
            ],
          ),
          if (reasons.length > 1) ...[
            const SizedBox(height: 10),
            ProFilterRow(filters: [
              for (final MapEntry(key: r, value: n) in reasons.entries)
                ProPill(
                  inkKey: Key('review-${r.key}'),
                  label: r.title,
                  dot: r.color,
                  count: n,
                  dense: true,
                  selected: reason == r,
                  onTap: () => setState(() => _reason = reason == r ? null : r),
                ),
            ]),
          ],
          SizedBox(height: wide ? 18 : 14),
          if (fine.length > 1) ...[
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                key: const Key('review-all-ok'),
                onPressed: _busy.isEmpty ? () => _allFine(fine, reason!) : null,
                icon: const Icon(Icons.done_all_rounded),
                label: Text('هەمووی باشە (${fine.length})', style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
            const SizedBox(height: 14),
          ],
          if (shown.isEmpty) _empty(filtered: q.isNotEmpty),
          for (final MapEntry(key: day, value: list) in days.entries) ...[
            ProHeading(_dayTitle(day), icon: Icons.today_rounded, count: list.length),
            const SizedBox(height: 10),
            ProGrid(minWidth: 330, maxCols: 3, gap: 12, children: [
              for (final i in list..sort(_order)) _card(i),
            ]),
            const SizedBox(height: 20),
          ],
        ],
      ),
    );
  }

  /// گومانی گەورەتر سەرەتا، پاشان بە ناو
  static int _order(ReviewItem a, ReviewItem b) {
    int rank(ReviewItem i) => ReviewReason.values.where((r) => _has(i, r)).firstOrNull?.index ?? 99;
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : a.name.compareTo(b.name);
  }

  static String _dayTitle(DateTime d) {
    final now = ServerClock.now();
    return switch (DateTime(now.year, now.month, now.day).difference(DateTime(d.year, d.month, d.day)).inDays) {
      0 => 'ئەمڕۆ، ${kuLongDate(d)}',
      1 => 'دوێنێ، ${kuLongDate(d)}',
      _ => kuLongDate(d),
    };
  }

  Widget _empty({required bool filtered}) => filtered
      ? attEmptyView(Icons.search_off_rounded, 'هیچ کەسێک نەدۆزرایەوە', card: true)
      : _done
          ? attEmptyView(Icons.rule_rounded, 'هێشتا هیچ بڕیارێک نەدراوە', card: true)
          : attEmptyView(Icons.verified_rounded, 'هیچ هاتنێک چاوەڕێی بڕیار نییە',
              hint: 'ئەگەر کەسێک ${FeatureService.current.value.lateIsAbsent ? '' : 'درەنگ هات، '}زوو ڕۆیشت یان لە دوورەوە دەستی پێکرد، لێرە دەردەکەوێت.',
              card: true);

  /// 🛟 شەفتێک کە کەس تێیدا خۆکار ئامادەنەبوو نەکراوە
  Widget _heldCard(HeldShift h) {
    final n = h.people.length;
    return ProCard(
      key: ValueKey('held-${h.key}'),
      accent: attRed,
      border: attRed.withValues(alpha: .4),
      padding: const EdgeInsets.all(14),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ProIcon(Icons.wifi_off_rounded, color: attRed),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${h.teamName} • ${h.shiftName}', style: const TextStyle(fontWeight: FontWeight.w900, height: 1.4)),
              Text('${_dayTitle(h.day)}${h.start == null ? '' : ' • ${attClock(h.start!)}'}',
                  style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted)),
              const SizedBox(height: 6),
              Text(
                h.closed
                    ? 'مانگەکە داخراوە 🔒؛ سەرەتا لە «ڕاپۆرتی مانگ» بیکەرەوە، پاشان بڵێ کێ هاتبوو.'
                    : n == 0
                        ? 'کەم کەس دەستیان بە کار کردبوو، بەڵام ئێستا هەموویان تۆمارێکیان هەیە.'
                        : '$n لە ${h.expected} کەس دەستیان بە کار نەکردووە. لەوانەیە ئینتەرنێت یان سێرڤەر وەستابێت، بۆیە کەس بە '
                            'ئامادەنەبوو نەنووسراوە.',
                style: const TextStyle(fontSize: AppText.sm, height: 1.6),
              ),
            ]),
          ),
        ]),
        const SizedBox(height: 12),
        FilledButton.icon(
          key: ValueKey('held-open-${h.key}'),
          onPressed: h.closed || _busy.contains(h.key) ? null : () => _decideHeld(h),
          icon: Icon(n == 0 ? Icons.check_rounded : Icons.how_to_reg_rounded),
          label: Text(n == 0 ? 'داخستن' : 'کێ هاتبوو؟', style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
      ]),
    );
  }

  Widget _placeNote() => ProCard(
        accent: attOrange,
        border: attOrange.withValues(alpha: .4),
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Row(children: [
          ProIcon(Icons.wrong_location_rounded, color: attOrange),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('شوێنی هیچ تیمێک دیاری نەکراوە', style: TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
              Text('تا دیاری نەکرێت، ئەپەکە نازانێت کەسێک لە دوورەوە دەستی پێکردووە یان نا.',
                  style: TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted)),
            ]),
          ),
          const SizedBox(width: 8),
          TextButton(
            key: const Key('review-places'),
            onPressed: _openPlaces,
            child: const Text('دانان', style: TextStyle(fontWeight: FontWeight.w900)),
          ),
        ]),
      );

  Widget _card(ReviewItem i) {
    final k = _key(i), busy = _busy.contains(k);
    final start = i.startedAt, end = i.endedAt;
    final (now, nowColor) = switch (i.present) {
      true => ('ئامادە', attGreen),
      false => ('ئامادەنەبوو', attRed),
      null => (start == null ? 'تۆمار نەکراوە' : 'هێشتا لە لیستدا نییە', AppColors.muted),
    };
    final left = end != null
        ? 'ڕۆیشت ${attClock(end)}'
        : AttendanceService.ymd(i.date) == AttendanceService.ymd(ServerClock.now()) && !_has(i, ReviewReason.lost)
            ? 'هێشتا لە کاردایە'
            : 'کۆتایی تۆمار نەکراوە';
    final muted = TextStyle(fontSize: AppText.sm, height: 1.5, color: AppColors.muted);
    return ProCard(
      key: ValueKey('review-card-$k'),
      padding: const EdgeInsets.all(14),
      child: Column(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelfieAvatar(
              path: i.photo,
              name: i.name,
              radius: 26,
              warn: i.liveness == false,
              onTap: () => showFaceCompare(
                context,
                workerId: i.workerId,
                name: i.name,
                selfie: i.photo,
                faceRef: i.faceRef,
                liveness: i.liveness,
                faceScore: i.faceScore,
                when: start == null ? '' : attAgo(start, time: true),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.name, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, height: 1.4)),
                Text([_team(i.team), _shift(i.shift), if (i.job == 'driver') 'شۆفێر'].join(' • '), style: muted),
                Text(
                  start == null ? 'دەستپێکردنەکەی تۆمار نەکراوە' : 'هات ${attClock(start)} • $left',
                  style: muted,
                ),
              ]),
            ),
            if (start != null)
              IconButton(
                key: ValueKey('review-route-$k'),
                tooltip: 'ڕێڕەوی ئەو ڕۆژە',
                onPressed: () => _openRoute(i),
                icon: Icon(Icons.route_rounded, color: AppColors.fg(attBlue)),
              ),
          ]),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final x in i.issues)
              ProTag(reviewIssueText(x),
                  maxLines: 3,
                  icon: ReviewReason.of(x.kind)?.icon ?? Icons.help_outline_rounded,
                  color: ReviewReason.of(x.kind)?.color ?? attOrange),
          ]),
          const SizedBox(height: 10),
        ]),
        Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text.rich(TextSpan(style: muted, children: [
            const TextSpan(text: 'لە لیستی ئامادەبوون: '),
            TextSpan(text: now, style: TextStyle(fontWeight: FontWeight.w900, color: AppColors.fg(nowColor))),
          ])),
          const SizedBox(height: 10),
          i.waiting ? _choices(i, busy) : _verdict(i, busy, muted),
        ]),
      ]),
    );
  }

  /// «باشە» هیچ ناگۆڕێت؛ دوگمەی دووەم پێچەوانەی دۆخی ئێستایە
  Widget _choices(ReviewItem i, bool busy) {
    final k = _key(i), other = i.counted ? 'absent' : 'present';
    final c = i.counted ? attRed : attGreen;
    const text = TextStyle(fontWeight: FontWeight.w900);
    return Row(children: [
      Expanded(
        child: FilledButton(
          key: ValueKey('review-ok-$k'),
          onPressed: busy ? null : () => _decide(i, 'ok'),
          child: Text(i.counted ? 'باشە' : 'وەک خۆی بمێنێت', maxLines: 1, overflow: TextOverflow.ellipsis, style: text),
        ),
      ),
      const SizedBox(width: 8),
      Expanded(
        child: OutlinedButton(
          key: ValueKey('review-$other-$k'),
          style: OutlinedButton.styleFrom(foregroundColor: AppColors.fg(c), side: BorderSide(color: c.withValues(alpha: .5))),
          onPressed: busy ? null : () => _decide(i, other),
          child: Text(i.counted ? 'ئامادەنەبوو' : 'ئامادە بوو', maxLines: 1, overflow: TextOverflow.ellipsis, style: text),
        ),
      ),
    ]);
  }

  Widget _verdict(ReviewItem i, bool busy, TextStyle muted) {
    final (text, c, icon) = switch (i.verdict) {
      'absent' => ('ئامادەنەبوو', attRed, Icons.close_rounded),
      'present' => ('ئامادە بوو', attGreen, Icons.check_rounded),
      _ => (i.counted ? 'باشە' : 'وەک خۆی مایەوە', attGreen, Icons.check_rounded),
    };
    return Row(children: [
      ProIcon(icon, color: c, size: 34),
      const SizedBox(width: 10),
      Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('بڕیار: $text', style: const TextStyle(fontWeight: FontWeight.w800, height: 1.4)),
          Text([if (i.reviewedBy.isNotEmpty) i.reviewedBy, if (i.reviewedAt != null) attAgo(i.reviewedAt!, time: true)].join(' • '),
              style: muted),
        ]),
      ),
      TextButton.icon(
        key: ValueKey('review-undo-${_key(i)}'),
        onPressed: busy ? null : () => _undo(i),
        icon: const Icon(Icons.undo_rounded, size: 18),
        label: const Text('گەڕاندنەوە', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
    ]);
  }
}
