// lib/screens/admin/admin_daily_tab.dart
//
// تابی «ئامادەبوونی ڕۆژانە» ـی پانێڵی سەرپەرشتیار (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// ڕۆژانە
// ═══════════════════════════════════════════════════════════════════
/// بۆ تاقیکردنەوە/وێنە: داتای ڕۆژانە لەبری Supabase (ناردنەکان + لیستی هەر «تیم/شەفت»)
@visibleForTesting
Future<(List<AttSubmission>, Map<String, List<AttRosterEntry>>)> Function(DateTime day)? debugDailyLoader;

/// بۆ تاقیکردنەوە: ڕۆژی سەرەتا لەبری ئەمڕۆ
@visibleForTesting
DateTime? debugDailyDate;

class _DailyTab extends StatefulWidget {
  const _DailyTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_DailyTab> createState() => _DailyTabState();
}

class _DailyTabState extends State<_DailyTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  @override
  void onRefreshAll() {
    if (_onToday && !_isToday) _date = ServerClock.now();
    _load();
  }

  DateTime _date = debugDailyDate ?? ServerClock.now();

  /// «ئەمڕۆ» کراوەیە: ئەگەر پەڕەکە تا ڕۆژی دواتر کراوە بمێنێتەوە، خۆی دەچێتە سەر ڕۆژە نوێیەکە
  bool _onToday = debugDailyDate == null;
  List<AttSubmission>? _subs;
  /// "team/shift" ← لیستی تەواو (بۆ ڕەنگەکان)
  final Map<String, List<AttRosterEntry>> _rosters = {};
  bool _error = false;

  /// فلتەری تیم (null = هەموو)
  String? _teamFilter;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  bool get _isToday => AttendanceService.ymd(_date) == AttendanceService.ymd(ServerClock.now());

  /// ژمارەی دوایین بارکردن: وەڵامی کۆن (مانگ یان ڕۆژێکی تر) کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  Future<void> _load() async {
    final req = ++_req, date = _date;
    setState(() {
      _error = false;
      _subs = null;
      _rosters.clear();
    });
    try {
      if (debugDailyLoader case final load?) {
        final (subs, rosters) = await load(date);
        if (!mounted || req != _req) return;
        setState(() {
          _subs = subs;
          _rosters.addAll(rosters);
        });
        return;
      }
      final subs = await AttendanceService.submissions(date);
      final rosters = <String, List<AttRosterEntry>>{};
      await Future.wait([
        for (final t in widget.teams)
          for (final s in widget.shifts)
            AttendanceService.roster(t.key, s.key, date: date).then((r) {
              if (r.isNotEmpty) rosters['${t.key}/${s.key}'] = r;
            }),
      ]);
      if (!mounted || req != _req) return;
      setState(() {
        _subs = subs;
        _rosters.addAll(rosters);
      });
    } catch (e) {
      debugPrint('⚠️ att daily: $e');
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  Future<void> _open(AttTeam t, AttShift s) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => AttendanceScreen(team: t, shift: s.key, adminMode: true, date: _isToday ? null : _date),
    ));
    _load();
  }

  static const _wd = ['دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی', 'شەممە', 'یەکشەممە'];

  void _shiftDay(int d) {
    setState(() => _date = _date.add(Duration(days: d)));
    _onToday = _isToday;
    _load();
  }

  Future<void> _pickDay() async {
    final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime(2025), lastDate: ServerClock.now());
    if (d != null) {
      setState(() => _date = d);
      _onToday = _isToday;
      _load();
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final subs = _subs;
    // هەموو لیستەکانی ئەم ڕۆژە (تیم × شەفت)
    final lists = <(AttTeam, AttShift, AttSubmission?)>[
      if (subs != null)
        for (final t in widget.teams)
          for (final s in widget.shifts)
            if (_rosters.containsKey('${t.key}/${s.key}') || subs.any((x) => x.team == t.key && x.shift == s.key))
              (t, s, subs.where((x) => x.team == t.key && x.shift == s.key).firstOrNull),
    ];
    // 🕌 هەینی: تیمێک کە کار ناکات چاوەڕێی لیستی لێ ناکرێت
    bool off(AttTeam t) => _date.weekday == DateTime.friday && !t.fridayWork(_date);
    bool waits((AttTeam, List<(AttShift, AttSubmission?)>) g) => !off(g.$1) && g.$2.any((x) => x.$2 == null);
    // نەنێردراوەکان سەرەتا
    lists.sort((x, y) => (x.$3 == null ? 0 : 1).compareTo(y.$3 == null ? 0 : 1));
    var present = 0, absent = 0, leave = 0, people = 0;
    for (final (t, s, sub) in lists) {
      if (sub == null && off(t)) continue;
      final r = _rosters['${t.key}/${s.key}'] ?? const <AttRosterEntry>[];
      people += r.length;
      if (sub == null) continue;
      final a = r.where((e) => e.present == false && !e.onLeave).length;
      final l = r.where((e) => e.onLeave).length;
      absent += a;
      leave += l;
      present += r.length - a - l;
    }
    final sent = lists.where((x) => x.$3 != null).length;
    final expected = lists.where((x) => x.$3 != null || !off(x.$1)).length;
    // کۆکردنەوە بەپێی تیم (بە ڕیزی تیمەکان، بەیانیان پێش ئێواران)
    final allTeams = <(AttTeam, List<(AttShift, AttSubmission?)>)>[
      for (final t in widget.teams)
        if (lists.any((x) => x.$1.key == t.key))
          (t, [for (final s in widget.shifts) for (final x in lists) if (x.$1.key == t.key && x.$2.key == s.key) (s, x.$3)]),
    ];
    final byTeam = [for (final g in allTeams) if (_teamFilter == null || g.$1.key == _teamFilter) g];
    int teamPeople(String key) => [
          for (final e in _rosters.entries)
            if (e.key.startsWith('$key/')) e.value.length,
        ].fold(0, (a, b) => a + b);

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 760;
        final cols = c.maxWidth >= 1200 ? 3 : (wide ? 2 : 1);
        final side = ProPage.side(c.maxWidth);
        return ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 20 : 12, side, 28),
          children: [
            _DailyHero(
              date: _date,
              weekday: _wd[_date.weekday - 1],
              isToday: _isToday,
              sent: sent,
              total: expected,
              present: present,
              absent: absent,
              leave: leave,
              people: people,
              loading: subs == null,
              onPrev: () => _shiftDay(-1),
              onNext: _isToday ? null : () => _shiftDay(1),
              onPick: _pickDay,
            ),
            SizedBox(height: wide ? 16 : 14),
            if (allTeams.length > 1) ...[
              // ── تیمەکان (وەک لاپەڕەی کارمەندان) ──
              ProFilterRow(filters: [
                ProPill(
                  label: 'هەموو',
                  icon: Icons.apps_rounded,
                  count: people,
                  selected: _teamFilter == null,
                  dot: sent == expected ? attGreen : attOrange,
                  onTap: () => setState(() => _teamFilter = null),
                ),
                for (final (t, sh) in allTeams)
                  ProPill(
                    label: t.name,
                    icon: teamIcon(t.key),
                    count: teamPeople(t.key),
                    selected: _teamFilter == t.key,
                    dot: sh.every((x) => x.$2 != null)
                        ? attGreen
                        : off(t)
                            ? AppColors.muted
                            : attOrange,
                    onTap: () => setState(() => _teamFilter = _teamFilter == t.key ? null : t.key),
                  ),
              ]),
              SizedBox(height: wide ? 16 : 12),
            ],
            if (_error)
              attErrorView('نەتوانرا بار بکرێت', _load)
            else if (subs == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (lists.isEmpty)
              attEmptyView(Icons.event_busy_rounded, 'هیچ لیستێک بۆ ئەم ڕۆژە نییە')
            else ...[
              // هەر تیمێک یەک کارت؛ هەر شەفتێک یەک ڕیزی کورت
              if (byTeam.any(waits)) ...[
                _sectionLabel('چاوەڕێی ناردن',
                    [for (final g in byTeam) if (waits(g)) ...g.$2].where((x) => x.$2 == null).length, attOrange),
                EvenGrid(cols: (_) => cols, gap: wide ? 16 : 12, children: [
                  for (final g in byTeam)
                    if (waits(g)) _teamCard(g.$1, g.$2),
                ]),
              ],
              if (byTeam.any((g) => g.$2.every((x) => x.$2 != null))) ...[
                SizedBox(height: wide ? 22 : 14),
                _sectionLabel('هەمووی نێردراوە', byTeam.where((g) => g.$2.every((x) => x.$2 != null)).length, attGreen,
                    unit: 'تیم'),
                EvenGrid(cols: (_) => cols, gap: wide ? 16 : 12, children: [
                  for (final g in byTeam)
                    if (g.$2.every((x) => x.$2 != null)) _teamCard(g.$1, g.$2),
                ]),
              ],
              // هەینی پشوون: چاوەڕێی لیستیان لێ ناکرێت، بەڵام هێشتا دەکرێنەوە
              if (byTeam.any((g) => off(g.$1) && g.$2.any((x) => x.$2 == null))) ...[
                SizedBox(height: wide ? 22 : 14),
                _sectionLabel('هەینی پشوون',
                    byTeam.where((g) => off(g.$1) && g.$2.any((x) => x.$2 == null)).length, AppColors.muted, unit: 'تیم'),
                EvenGrid(cols: (_) => cols, gap: wide ? 16 : 12, children: [
                  for (final g in byTeam)
                    if (off(g.$1) && g.$2.any((x) => x.$2 == null)) _teamCard(g.$1, g.$2, rest: true),
                ]),
              ],
            ],
          ],
        );
      }),
    );
  }

  Widget _sectionLabel(String title, int n, Color c, {String unit = 'لیست'}) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
          const SizedBox(width: 6),
          Text('$n $unit', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
        ]),
      );

  Widget _teamCard(AttTeam t, List<(AttShift, AttSubmission?)> shifts, {bool rest = false}) {
    final rows = <_ShiftRow>[];
    var people = 0;
    for (final (s, sub) in shifts) {
      final roster = _rosters['${t.key}/${s.key}'] ?? const <AttRosterEntry>[];
      people += roster.length;
      rows.add(_ShiftRow(
        shift: s.name,
        evening: s.key == 'evening',
        sub: sub,
        rest: rest && sub == null,
        total: roster.length,
        absent: [for (final e in roster) if (e.present == false && !e.onLeave) e.name],
        leave: roster.where((e) => e.onLeave).length,
        started: roster.where((e) => e.startedAt != null).length,
        replaced: [if (sub != null) for (final w in replacedButPresent(roster)) w.name],
        // تەنها ئەگەر کرێکارانی ئەم تیمە خۆیان دوگمەی کار دادەگرن؛ ئەگەرنا هەمووان «جیاواز» دەبوون
        mismatch: sub == null || !(FeatureService.current.value.selfAttendance || t.selfAttendance)
            ? 0
            : roster
                .where((w) =>
                    !w.onLeave &&
                    ((w.startedAt != null && w.present == false) || (w.hasPhone && w.startedAt == null && w.present == true)))
                .length,
        onTap: () => _open(t, s),
        onMap: sub?.hasLocation == true
            ? () => launchUrl(Uri.parse(sub!.mapUrl), mode: LaunchMode.externalApplication)
            : null,
      ));
    }
    return _DailyTeamCard(team: t.name, people: people, rows: rows);
  }
}

/// سەرپەڕەی ڕۆژانە: بەروار + پوختەی ئەمڕۆ
class _DailyHero extends StatelessWidget {
  const _DailyHero({
    required this.date,
    required this.weekday,
    required this.isToday,
    required this.sent,
    required this.total,
    required this.present,
    required this.absent,
    required this.leave,
    required this.people,
    required this.loading,
    required this.onPrev,
    required this.onNext,
    required this.onPick,
  });

  final DateTime date;
  final String weekday;
  final bool isToday, loading;
  final int sent, total, present, absent, leave, people;
  final VoidCallback onPrev, onPick;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final pct = total == 0 ? 0.0 : sent / total;
    Widget nav(IconData icon, VoidCallback? onTap) => IconButton(
          tooltip: icon == Icons.chevron_left_rounded ? 'ڕۆژی پێشوو' : 'ڕۆژی دواتر',
          style: IconButton.styleFrom(
            backgroundColor: const Color(0x24FFFFFF),
            foregroundColor: Colors.white,
            disabledBackgroundColor: const Color(0x0DFFFFFF),
            disabledForegroundColor: Colors.white30,
          ),
          onPressed: onTap,
          icon: Icon(icon),
        );
    final day = InkWell(
      borderRadius: BorderRadius.circular(AppRadius.lg),
      onTap: onPick,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(isToday ? 'ئەمڕۆ • $weekday' : weekday,
              style: const TextStyle(color: ProHero.soft, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              const Icon(Icons.calendar_month_rounded, color: AppColors.goldSoft, size: 18),
              const SizedBox(width: 6),
              Text(AttendanceService.dmy(date),
                  textDirection: TextDirection.ltr,
                  style: TextStyle(
                      fontFamily: AppTheme.display, color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
      ),
    );
    // پێشکەوتنی ناردنی لیستەکان
    final line = loading
        ? 'بار دەبێت…'
        : sent == total
            ? 'هەموو لیستەکان نێردراون ✓'
            : '$sent لە $total لیست نێردراوە';
    final bar = ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.sm),
      child: LinearProgressIndicator(
        value: loading ? null : pct,
        minHeight: 8,
        backgroundColor: const Color(0x24FFFFFF),
        valueColor: const AlwaysStoppedAnimation(ProHero.good),
      ),
    );
    final stats = [
      ProHeroStat('ئامادە', loading ? '—' : '$present', dot: ProHero.good),
      ProHeroStat('ئامادەنەبوو', loading ? '—' : '$absent', dot: const Color(0xFFFF9C8F)),
      ProHeroStat('مۆڵەت', loading ? '—' : '$leave', dot: const Color(0xFF9CC3FF)),
    ];
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 900) {
        // کۆمپیوتەر: ڕۆژ، پێشکەوتن و ژمارەکان لە یەک ڕیزدا
        return ProHero(
          mark: true,
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
          child: Row(children: [
            nav(Icons.chevron_left_rounded, onPrev),
            day,
            nav(Icons.chevron_right_rounded, onNext),
            Container(width: 1, height: 56, margin: const EdgeInsets.symmetric(horizontal: 24), color: const Color(0x24FFFFFF)),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                Text(line,
                    style: TextStyle(
                        fontFamily: AppTheme.display,
                        fontFamilyFallback: AppTheme.fallback,
                        color: Colors.white,
                        fontSize: AppText.xl,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 8),
                bar,
                const SizedBox(height: 6),
                Text('$people کەس لەم ڕۆژەدا', style: const TextStyle(color: ProHero.soft, fontSize: AppText.sm)),
              ]),
            ),
            const SizedBox(width: 28),
            for (final (i, x) in stats.indexed) ...[if (i > 0) const SizedBox(width: 10), SizedBox(width: 118, child: x)],
          ]),
        );
      }
      return ProHero(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            nav(Icons.chevron_left_rounded, onPrev),
            Expanded(child: day),
            nav(Icons.chevron_right_rounded, onNext),
          ]),
          const SizedBox(height: 14),
          Row(children: [
            Expanded(child: Text(line, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800))),
            Text('$people کەس', style: const TextStyle(color: ProHero.soft, fontSize: AppText.sm)),
          ]),
          const SizedBox(height: 6),
          bar,
          const SizedBox(height: 12),
          Row(children: [
            for (final (i, x) in stats.indexed) ...[if (i > 0) const SizedBox(width: 8), Expanded(child: x)],
          ]),
        ]),
      );
    });
  }
}

/// یەک ڕیزی شەفت لە کارتی تیمدا
class _ShiftRow {
  const _ShiftRow({
    required this.shift,
    required this.evening,
    required this.sub,
    required this.total,
    required this.absent,
    required this.leave,
    required this.started,
    required this.mismatch,
    required this.replaced,
    required this.onTap,
    this.onMap,
    this.rest = false,
  });

  /// هەینی پشووە و لیستی نییە
  final bool rest;
  final String shift;
  final bool evening;
  final AttSubmission? sub;
  final int total, leave, started, mismatch;

  /// ناوی ئامادەنەبووەکان، و ئەوانەی جێگرەوەیان هەیە بەڵام «ئامادە» تۆمار کراون
  final List<String> absent, replaced;
  final VoidCallback onTap;
  final VoidCallback? onMap;
}

/// کارتی تیمێک: هەموو شەفتەکانی بە ڕیزی کورت
class _DailyTeamCard extends StatelessWidget {
  const _DailyTeamCard({required this.team, required this.people, required this.rows});

  final String team;
  final int people;
  final List<_ShiftRow> rows;

  @override
  Widget build(BuildContext context) {
    final allSent = rows.every((r) => r.sub != null);
    return ProCard(
      padding: EdgeInsets.zero,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
          child: Row(children: [
            Expanded(
              child: Text(team,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
            ),
            Text('$people کەس', style: TextStyle(color: AppColors.muted, fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            if (allSent) ...[
              const SizedBox(width: 6),
              Icon(Icons.check_circle_rounded, size: 18, color: AppColors.fg(attGreen)),
            ],
          ]),
        ),
        for (final (i, r) in rows.indexed) ...[
          if (i > 0) Divider(height: 1, indent: 16, endIndent: 16, color: AppColors.line),
          _row(r),
        ],
        const SizedBox(height: 4),
      ]),
    );
  }

  Widget _row(_ShiftRow r) {
    final sent = r.sub != null;
    final accent = sent
        ? attGreen
        : r.rest
            ? AppColors.muted
            : attOrange;
    final present = r.total - r.absent.length - r.leave;
    final shiftColor = r.evening ? attBlue : attOrange;
    Widget chip(IconData icon, String text, Color c, {VoidCallback? onTap}) => Padding(
          padding: const EdgeInsetsDirectional.only(start: 6),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.md),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(color: c.withValues(alpha: .1), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 13, color: AppColors.fg(c)),
                const SizedBox(width: 3),
                Text(text, style: TextStyle(color: AppColors.fg(c), fontWeight: FontWeight.w800, fontSize: AppText.xs)),
              ]),
            ),
          ),
        );
    final sentAt = r.sub?.submittedAt;
    return InkWell(
      onTap: r.onTap,
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 10, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(color: shiftColor.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Icon(r.evening ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded, size: 17, color: AppColors.fg(shiftColor)),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r.shift} • ${r.total} کەس',
                    maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                Text(
                  sent
                      ? [
                          '$present ئامادە',
                          if (r.absent.isNotEmpty) '${r.absent.length} ئامادەنەبوو',
                          if (r.leave > 0) '${r.leave} مۆڵەت',
                        ].join('  •  ')
                      : r.rest
                          ? 'پشوو'
                          : r.started > 0
                          ? 'نەنێردراوە • ${r.started} لە ئەپ دەستیان پێکردووە'
                          : 'لیست نەنێردراوە',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: sent || r.rest ? AppColors.muted : attOrange, fontSize: AppText.sm, fontWeight: FontWeight.w700),
                ),
              ]),
            ),
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
              decoration: BoxDecoration(color: accent.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.xl)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(
                    sent
                        ? Icons.check_rounded
                        : r.rest
                            ? Icons.weekend_rounded
                            : Icons.hourglass_top_rounded,
                    size: 14,
                    color: AppColors.onTint(accent)),
                const SizedBox(width: 3),
                Text(
                    sent
                        ? (sentAt != null ? attClock(sentAt) : 'نێردرا')
                        : r.rest
                            ? 'هەینی'
                            : 'چاوەڕێ',
                    style: TextStyle(color: AppColors.onTint(accent), fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, size: 20, color: AppColors.muted),
          ]),
          if (sent && r.total > 0) ...[
            const SizedBox(height: 7),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42, end: 20),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: SizedBox(
                  height: 5,
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (present > 0) Expanded(flex: present, child: ColoredBox(color: attGreen)),
                    if (r.absent.isNotEmpty) Expanded(flex: r.absent.length, child: ColoredBox(color: attRed)),
                    if (r.leave > 0) Expanded(flex: r.leave, child: ColoredBox(color: attBlue)),
                  ]),
                ),
              ),
            ),
          ],
          if (sent && r.absent.isNotEmpty) ...[
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42),
              child: Text('ئامادەنەبوو: ${r.absent.join('، ')}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.fg(attRed), fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            ),
          ],
          // 🔁 ڕۆژەکە بۆ هەردووکیان دەژمێردرێت: زۆربەی کات لەبیرکراوە نەهاتووەکە نیشانە بکرێت
          if (r.replaced.isNotEmpty) ...[
            const SizedBox(height: 5),
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42),
              child: Text(
                  '${r.replaced.length == 1 ? 'جێگرەوەی هەیە، بەڵام ئامادە تۆمار کراوە' : 'جێگرەوەیان هەیە، بەڵام ئامادە تۆمار کراون'}: '
                  '${r.replaced.join('، ')}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: AppColors.fg(attOrange), fontSize: AppText.sm, fontWeight: FontWeight.w700)),
            ),
          ],
          if (sent && (r.sub!.submittedBy.isNotEmpty || r.onMap != null || r.mismatch > 0))
            Padding(
              padding: const EdgeInsetsDirectional.only(start: 42, top: 5),
              child: Row(children: [
                Expanded(
                  child: Text(r.sub!.submittedBy.isEmpty ? '' : 'ناردنی ${r.sub!.submittedBy}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: AppText.xs)),
                ),
                if (r.mismatch > 0) chip(Icons.warning_amber_rounded, '${r.mismatch} جیاوازی', attOrange),
                if (r.onMap != null) chip(Icons.location_on_rounded, 'شوێن', attBlue, onTap: r.onMap),
              ]),
            ),
        ]),
      ),
    );
  }
}
