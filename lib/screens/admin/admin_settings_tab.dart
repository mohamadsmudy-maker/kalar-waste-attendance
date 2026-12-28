// lib/screens/admin/admin_settings_tab.dart
//
// تابی «ڕێکخستن» ـی پانێڵی سەرپەرشتیار (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// ڕێکخستن: ناوی تیمەکان و کاتی ناردن
// ═══════════════════════════════════════════════════════════════════
class _SettingsTab extends StatefulWidget {
  const _SettingsTab({required this.teams, required this.shifts, required this.onChanged});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback onChanged;

  @override
  State<_SettingsTab> createState() => _SettingsTabState();
}

class _SettingsTabState extends State<_SettingsTab> {
  late final Map<String, TextEditingController> _teamName = {
    for (final t in widget.teams) t.key: TextEditingController(text: t.name),
  };
  late final Map<String, TextEditingController> _shiftName = {
    for (final s in widget.shifts) s.key: TextEditingController(text: s.name),
  };
  /// "team/shift" ← کاتەکان
  Map<String, TeamHours>? _hours;

  /// تیمەکانی کە کرێکارەکانی بەیەکەوە کار دەکەن
  late final Map<String, bool> _worksTogether = {for (final t in widget.teams) t.key: t.worksTogether};
  late final Map<String, bool> _detailed = {for (final t in widget.teams) t.key: t.detailedTracking};
  late final Map<String, bool> _fridays = {for (final t in widget.teams) t.key: t.worksFridays};
  bool _saving = false;

  /// گۆڕانکارییەک (کات، ناو، سویچ) کە هێشتا پاشەکەوت نەکراوە
  bool _dirty = false;
  final _tick = ValueNotifier<int>(0);

  // کورتەی بەشەکانی تر بۆ سەر کارتەکان؛ null = هێشتا نازانرێت
  List<FineReason>? _reasons;
  List<Holiday>? _holidays;
  List<(DateTime, num)>? _rates;

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void initState() {
    super.initState();
    AttendanceService.teamHours().then((h) {
      if (mounted) setState(() => _hours = h);
    }).catchError((Object e) {
      debugPrint('⚠️ team hours: $e');
      if (mounted) setState(() => _hours = {});
    });
    for (final c in [..._teamName.values, ..._shiftName.values]) {
      c.addListener(_nameChanged);
    }
    _loadSummary();
  }

  void _nameChanged() {
    final same = widget.teams.every((t) => _teamName[t.key]!.text == t.name) &&
        widget.shifts.every((s) => _shiftName[s.key]!.text == s.name);
    if (!same && !_dirty) setState(() => _dirty = true);
  }

  /// هۆکارەکان، پشووەکان و نرخی دۆلار (هەر یەکە بە جیا؛ ئەگەر یەکێکیان نەهات ئەوانی تر دەردەکەون)
  void _loadSummary() {
    void get<T>(Future<T> f, void Function(T v) set) => f.then((v) {
          if (mounted) setState(() => set(v));
        }).catchError((Object e) => debugPrint('⚠️ settings summary: $e'));
    get(AttendanceService.fineReasons(), (v) => _reasons = v);
    get(AttendanceService.holidays(year: DateTime.now().year), (v) => _holidays = v);
    get(AttendanceService.exchangeRates(), (v) => _rates = v);
  }

  @override
  void dispose() {
    for (final c in [..._teamName.values, ..._shiftName.values]) {
      c.dispose();
    }
    _tick.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      for (final t in widget.teams) {
        await AttendanceService.saveTeam(t.key, _teamName[t.key]!.text,
            worksTogether: _worksTogether[t.key], detailedTracking: _detailed[t.key]);
        final fri = _fridays[t.key] ?? false;
        if (fri != t.worksFridays) {
          final r = await AttendanceService.setTeamFriday(t.key, fri);
          if (r != 'ok') throw StateError('set_team_friday: $r');
        }
      }
      for (final s in widget.shifts) {
        await AttendanceService.saveShift(s.key, _shiftName[s.key]!.text);
      }
      for (final e in (_hours ?? const <String, TeamHours>{}).entries) {
        final [team, shift] = e.key.split('/');
        await AttendanceService.saveTeamHours(team, shift, e.value);
      }
      if (mounted) {
        setState(() => _dirty = false);
        attSnack(context, 'پاشەکەوت کرا ✅');
      }
      widget.onChanged();
    } catch (e) {
      debugPrint('⚠️ att settings: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  /// "13:30" ← کاتژمێر؛ null = پاشگەزبوونەوە، '' = سڕینەوە
  Future<String?> _pick(String current, String label) async {
    final p = current.split(':');
    final initial = p.length == 2
        ? TimeOfDay(hour: int.tryParse(p[0]) ?? 6, minute: int.tryParse(p[1]) ?? 0)
        : const TimeOfDay(hour: 6, minute: 0);
    final t = await showTimePicker(
      context: context,
      initialTime: initial,
      // 🕐 ١٢ کاتژمێری (ب.ن / د.ن)، هەرچەندە ڕێکخستنی مۆبایل ٢٤ کاتژمێری بێت
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: false),
        child: child!,
      ),
      helpText: label,
      cancelText: 'پاشگەزبوونەوە',
      confirmText: 'باشە',
    );
    if (t == null) return null;
    return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  }

  /// خانەیەکی کات: دەستلێدان = گۆڕین، × = سڕینەوە
  Widget _timeCell(String value, String label, ValueChanged<String> onChanged, {Color? color}) {
    final empty = value.isEmpty;
    final c = color ?? AppColors.ink;
    Future<void> pick() async {
      final v = await _pick(value, label);
      if (v == null) return;
      setState(() {
        onChanged(v);
        _dirty = true;
      });
    }

    void clear() => setState(() {
          onChanged('');
          _dirty = true;
        });

    return Expanded(
      child: Stack(children: [
        ProCard(
          radius: AppRadius.md,
          accent: color,
          color: empty ? AppColors.wash : null,
          border: empty || color == null ? null : color.withValues(alpha: .35),
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
          onTap: pick,
          child: SizedBox(
            width: double.infinity,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Text(label,
                  maxLines: MediaQuery.textScalerOf(context).scale(1) > 1.3 ? 2 : 1,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: AppText.xs, height: 1.35, fontWeight: FontWeight.w700, color: AppColors.muted)),
              const SizedBox(height: 2),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(empty ? '+ دانان' : attPretty(value),
                    maxLines: 1,
                    style: TextStyle(
                        fontWeight: FontWeight.w900,
                        fontSize: AppText.lg,
                        height: 1.35,
                        color: empty ? AppColors.muted : AppColors.fg(c))),
              ),
            ]),
          ),
        ),
        if (!empty)
          PositionedDirectional(
            top: 0,
            end: 0,
            child: Tooltip(
              message: 'سڕینەوەی کات',
              child: InkResponse(
                radius: 18,
                onTap: clear,
                child: Padding(
                  padding: const EdgeInsets.all(7),
                  child: Icon(Icons.close_rounded, size: 15, color: AppColors.muted.withValues(alpha: .75)),
                ),
              ),
            ),
          ),
      ]),
    );
  }

  // ── ١. کاتی کار ──

  List<Widget> _hoursChildren() {
    final hours = _hours;
    return [
      LayoutBuilder(builder: (context, c) {
        const hints = [
          ProHint('دەست لە کاتەکە بدە بۆ گۆڕین، × بۆ سڕینەوە. کاتی عێراقە.', icon: Icons.touch_app_rounded),
          ProHint('دوای «کۆتایی»، ناردنی شوێنی کرێکار ڕادەوەستێت.', icon: Icons.location_off_rounded),
          ProHint('دوای «کۆتا کاتی ناردن» چاودێر ناتوانێت لیستی ئامادەنەبوون بنێرێت یان بیگۆڕێت. بەتاڵ = تا کۆتایی ڕۆژ.',
              icon: Icons.lock_clock_rounded),
        ];
        return ProCard(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: c.maxWidth >= 900
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  for (final (i, h) in hints.indexed) ...[if (i > 0) const SizedBox(width: 20), Expanded(flex: i == 2 ? 6 : 4, child: h)],
                ])
              : Column(children: [
                  for (final (i, h) in hints.indexed) ...[if (i > 0) const SizedBox(height: 6), h],
                ]),
        );
      }),
      const SizedBox(height: 14),
      if (hours == null)
        const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator()))
      else
        ProGrid(minWidth: 480, maxCols: 2, gap: 14, children: [for (final t in widget.teams) _teamHoursCard(t, hours)]),
    ];
  }

  Widget _teamHoursCard(AttTeam t, Map<String, TeamHours> hours) => ProCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading(t.name, icon: Icons.groups_rounded),
          const SizedBox(height: 14),
          _DayTrack(shifts: [
            for (final (i, s) in widget.shifts.indexed)
              if (hours['${t.key}/${s.key}'] case final h?) (h, _DayTrack.colorOf(i)),
          ], height: 18, axis: true),
          for (final (i, s) in widget.shifts.indexed) ...[
            const SizedBox(height: 12),
            if (widget.shifts.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Container(
                      width: 10,
                      height: 10,
                      decoration: BoxDecoration(color: _DayTrack.colorOf(i), borderRadius: BorderRadius.circular(3))),
                  const SizedBox(width: 6),
                  Text(s.name, style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                ]),
              ),
            Builder(builder: (_) {
              final k = '${t.key}/${s.key}';
              final h = hours[k] ?? const TeamHours();
              return Row(children: [
                _timeCell(h.start, 'دەستپێک', (v) => hours[k] = h.copyWith(start: v)),
                const SizedBox(width: 8),
                _timeCell(h.end, 'کۆتایی', (v) => hours[k] = h.copyWith(end: v)),
                const SizedBox(width: 8),
                _timeCell(h.deadline, 'کۆتا کاتی ناردن', (v) => hours[k] = h.copyWith(deadline: v), color: attRed),
              ]);
            }),
          ],
        ]),
      );

  // ── ٢. تیم و شەفت ──

  List<Widget> _teamChildren() => [
        const ProCard(
          padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: ProHint('«بەیەکەوە کار دەکەن» بۆ تیمێکی وەک کابیسەیە کە کرێکارەکانی لە یەک ئۆتۆمبێلدان. '
              'ئەو تیمانە ئاگاداریی «دوو مۆبایل پێکەوە» یان بۆ نایەت.'),
        ),
        const SizedBox(height: 14),
        ProGrid(minWidth: 480, maxCols: 2, gap: 14, children: [
          for (final t in widget.teams)
            ProCard(
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextField(
                  controller: _teamName[t.key],
                  decoration: const InputDecoration(labelText: 'ناوی تیم', prefixIcon: Icon(Icons.groups_rounded)),
                ),
                const SizedBox(height: 8),
                ProSwitchTile(
                  icon: Icons.airport_shuttle_rounded,
                  title: 'کرێکارەکانی بەیەکەوە کار دەکەن',
                  value: _worksTogether[t.key] ?? false,
                  onChanged: (v) => setState(() {
                    _worksTogether[t.key] = v;
                    _dirty = true;
                  }),
                ),
                ProSwitchTile(
                  icon: Icons.route_rounded,
                  title: 'ڕێڕەوی ورد بەسەر کۆڵانەکاندا',
                  subtitle: 'کرێکار و چاودێر؛ شۆفێر هەرگیز (ئامێری GPS ـی ئۆتۆمبێل هەیە)',
                  value: _detailed[t.key] ?? true,
                  onChanged: (v) => setState(() {
                    _detailed[t.key] = v;
                    _dirty = true;
                  }),
                ),
                ProSwitchTile(
                  key: ValueKey('team-friday-${t.key}'),
                  icon: Icons.add_task_rounded,
                  title: 'هەینیش کار دەکات',
                  subtitle: 'ئامادە بێت: هەینی + یەک ئیزافی (بۆ هەر شەفتێک). نەیەت: تەنها هەینی',
                  value: _fridays[t.key] ?? false,
                  onChanged: (v) => setState(() {
                    _fridays[t.key] = v;
                    _dirty = true;
                  }),
                ),
              ]),
            ),
        ]),
        const SizedBox(height: 14),
        ProCard(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const ProHeading('ناوی شەفتەکان', icon: Icons.wb_twilight_rounded),
            const SizedBox(height: 12),
            ProGrid(minWidth: 300, maxCols: 2, children: [
              for (final s in widget.shifts)
                TextField(
                  controller: _shiftName[s.key],
                  decoration: const InputDecoration(labelText: 'ناوی شەفت', prefixIcon: Icon(Icons.schedule_rounded)),
                ),
            ]),
          ]),
        ),
      ];

  Widget _saveBar() => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          border: Border(top: BorderSide(color: AppColors.line)),
        ),
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: SafeArea(
          top: false,
          child: LayoutBuilder(builder: (context, c) {
            final wide = c.maxWidth >= 900;
            final save = FilledButton.icon(
              key: const Key('settings-save'),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.fill(attGreen),
                minimumSize: wide ? const Size(300, 48) : const Size.fromHeight(48),
              ),
              onPressed: _saving || _hours == null || !_dirty ? null : _save,
              icon: _saving
                  ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.save_rounded),
              label: const Text('پاشەکەوتکردن'),
            );
            final note = ProHint(
              _dirty ? 'گۆڕانکارییەکانت هێشتا پاشەکەوت نەکراون' : 'هیچ گۆڕانکارییەک نییە',
              icon: _dirty ? Icons.edit_note_rounded : Icons.check_circle_outline_rounded,
              color: _dirty ? attOrange : null,
            );
            return Center(
              heightFactor: 1,
              child: Container(
                constraints: const BoxConstraints(maxWidth: ProWidth.page + 48),
                padding: EdgeInsets.symmetric(horizontal: ProPage.side(c.maxWidth)),
                child: wide ? Row(children: [Expanded(child: note), const SizedBox(width: 16), save]) : save,
              ),
            );
          }),
        ),
      );

  /// پەڕەیەکی جیا بۆ هەر بەشێک؛ بە گۆڕانی داتا نوێ دەبێتەوە
  Future<void> _openPage(String key, String title, List<Widget> Function() body, {bool save = false}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) => Scaffold(
            key: Key('settings-page-$key'),
            appBar: ProBar(title: ProBarTitle(title)),
            body: ProPage(maxWidth: save ? ProWidth.page : ProWidth.form, children: body()),
            bottomNavigationBar: save ? _saveBar() : null,
          ),
        ),
      ),
    ));
    if (mounted && !save) _loadSummary();
  }

  /// کارتی بەشێک: سەرەوە ناو، ناوەڕاست کورتەی ئەوەی ئێستا دانراوە
  Widget _tile(String key, IconData icon, Color color, String title, String sub, Widget body, VoidCallback onTap) => ProCard(
        inkKey: Key('settings-tile-$key'),
        accent: color,
        onTap: onTap,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          ProHeading(title, icon: icon, color: color, hint: sub, trailing: Icon(Icons.chevron_right_rounded, color: AppColors.muted)),
          const SizedBox(height: 14),
          body,
        ]),
      );

  Widget _line(String a, String b, {Color? color, Widget? lead}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          if (lead != null) ...[lead, const SizedBox(width: 10)],
          Expanded(
            child: Text(a, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Text(b, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.fg(color ?? AppColors.muted))),
        ]),
      );

  Widget _none(String t) => Text(t, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.6));

  Widget _hoursTile() {
    final hours = _hours;
    return _tile(
      'hours',
      Icons.schedule_rounded,
      AppColors.brand,
      'کاتی کار',
      'دەستپێک، کۆتایی و کۆتا کاتی ناردنی لیست بۆ هەر تیمێک',
      hours == null
          ? const Center(child: Padding(padding: EdgeInsets.all(12), child: CircularProgressIndicator()))
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              for (final (n, t) in widget.teams.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SizedBox(
                      width: 112,
                      child: Text(t.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: AppText.sm, height: 1.3, fontWeight: FontWeight.w800)),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _DayTrack(shifts: [
                        for (final (i, s) in widget.shifts.indexed)
                          if (hours['${t.key}/${s.key}'] case final h?) (h, _DayTrack.colorOf(i)),
                      ], height: 18, axis: n == widget.teams.length - 1),
                    ),
                  ]),
                ),
              const SizedBox(height: 4),
              Wrap(spacing: 16, runSpacing: 4, children: [
                for (final (i, s) in widget.shifts.indexed) _DayTrack.legend(_DayTrack.colorOf(i), s.name),
                _DayTrack.legend(attRed, 'کۆتا کاتی ناردنی لیست', thin: true),
              ]),
            ]),
      () => _openPage('hours', 'کاتی کار', _hoursChildren, save: true),
    );
  }

  Widget _teamsTile() {
    final n = widget.teams.length;
    return _tile(
      'teams',
      Icons.groups_rounded,
      attBlue,
      'تیم و شەفتەکان',
      '$n تیم • ${widget.shifts.length} شەفت',
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        for (final t in widget.teams)
          _line(
            t.name,
            [
              if (_worksTogether[t.key] ?? false) 'بەیەکەوە',
              if (_detailed[t.key] ?? true) 'ڕێڕەوی ورد',
              if (_fridays[t.key] ?? false) 'هەینی کار دەکات',
            ].join(' • '),
          ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final (i, s) in widget.shifts.indexed) ProTag(s.name, icon: i == 0 ? Icons.wb_sunny_rounded : Icons.nights_stay_rounded, color: attBlue),
        ]),
      ]),
      () => _openPage('teams', 'تیم و شەفتەکان', _teamChildren, save: true),
    );
  }

  Widget _finesTile() {
    final l = _reasons;
    return _tile(
      'fines',
      Icons.gavel_rounded,
      attRed,
      'هۆکارەکانی لێبڕین',
      l == null || l.isEmpty ? 'هۆکار و بڕی ئامادە' : '${l.length} هۆکاری چالاک',
      l == null || l.isEmpty
          ? _none('چاودێر تەنها لەم لیستەوە هۆکار و بڕ هەڵدەبژێرێت.')
          : Column(children: [
              for (final r in l.take(4)) _line(r.title, '${AttendanceService.money(r.amount)} د.', color: attRed),
              if (l.length > 4) _more(l.length - 4),
            ]),
      () => _openPage('fines', 'هۆکارەکانی لێبڕین', () => const [FineReasonsCard()]),
    );
  }

  Widget _more(int n) => Align(
        alignment: AlignmentDirectional.centerStart,
        child: Text('و $n ی تر', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
      );

  Widget _holidaysTile() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final all = _holidays;
    final next = [for (final h in all ?? const <Holiday>[]) if (!h.day.isBefore(today)) h]..sort((a, b) => a.day.compareTo(b.day));
    Widget badge(DateTime d) => Container(
          width: 46,
          padding: const EdgeInsets.symmetric(vertical: 4),
          alignment: Alignment.center,
          decoration: BoxDecoration(color: AppColors.mint, borderRadius: BorderRadius.circular(AppRadius.sm)),
          child: Text('${d.day}/${d.month}',
              textDirection: TextDirection.ltr,
              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w900, color: AppColors.deepText)),
        );
    return _tile(
      'holidays',
      Icons.event_available_rounded,
      attGreen,
      'پشووە فەرمییەکان',
      all == null || all.isEmpty ? 'ڕۆژانی پشوو بە پارە' : '${all.length} پشوو لە ${now.year}',
      next.isEmpty
          ? _none(all == null ? 'هەینی خۆکارانە پشووە.' : 'هیچ پشوویەکی تر بۆ ئەمساڵ نەماوە. هەینی خۆکارانە پشووە.')
          : Column(children: [
              for (final h in next.take(4))
                _line(
                  h.name,
                  switch (h.day.difference(today).inDays) { 0 => 'ئەمڕۆ', 1 => 'سبەی', final d => '$d ڕۆژی تر' },
                  lead: badge(h.day),
                ),
            ]),
      () => _openPage('holidays', 'پشووە فەرمییەکان', () => const [HolidaysCard()]),
    );
  }

  Widget _rateTile() {
    final now = DateTime.now();
    final l = _rates ?? const <(DateTime, num)>[];
    final cur = l.where((r) => !DateTime(r.$1.year, r.$1.month).isAfter(DateTime(now.year, now.month))).firstOrNull;
    final fresh = cur != null && cur.$1.year == now.year && cur.$1.month == now.month;
    return _tile(
      'rate',
      Icons.currency_exchange_rounded,
      AppColors.warn,
      'نرخی دۆلار',
      'بۆ مووچەی بە دۆلار',
      cur == null
          ? _none('هێشتا نرخ دانەنراوە.')
          : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text.rich(
                TextSpan(children: [
                  TextSpan(
                      text: AttendanceService.money(cur.$2),
                      style: TextStyle(fontFamily: AppTheme.display, fontSize: AppText.h1, fontWeight: FontWeight.w800)),
                  TextSpan(text: '  دینار بۆ 1\$', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
              ),
              const SizedBox(height: 6),
              ProTag(
                fresh ? 'مانگی ${now.month}/${now.year}' : 'هی مانگی ${cur.$1.month}/${cur.$1.year} — بۆ ئەم مانگە دایبنێ',
                color: fresh ? AppColors.present : attOrange,
              ),
            ]),
      () => _openPage('rate', 'نرخی دۆلار', () => const [ExchangeRateCard()]),
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 900;
        const gap = 16.0;
        final side = ProPage.side(c.maxWidth);
        Widget row(List<(int, Widget)> l) => IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                for (final (i, (f, w)) in l.indexed) ...[if (i > 0) const SizedBox(width: gap), Expanded(flex: f, child: w)],
              ]),
            );
        return ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 20 : 14, side, 28),
          children: [
            if (_dirty) ...[
              ProCard(
                border: attOrange.withValues(alpha: .4),
                color: Color.alphaBlend(attOrange.withValues(alpha: .07), AppColors.surface),
                padding: const EdgeInsets.fromLTRB(16, 10, 10, 10),
                child: Row(children: [
                  Expanded(
                    child: ProHint('گۆڕانکارییەکانی کات یان تیم هێشتا پاشەکەوت نەکراون',
                        icon: Icons.edit_note_rounded, color: attOrange),
                  ),
                  const SizedBox(width: 10),
                  FilledButton(onPressed: _saving ? null : _save, child: const Text('پاشەکەوتکردن')),
                ]),
              ),
              const SizedBox(height: gap),
            ],
            if (wide) ...[
              row([(7, _hoursTile()), (5, _teamsTile())]),
              const SizedBox(height: gap),
              row([(1, _finesTile()), (1, _holidaysTile()), (1, _rateTile())]),
            ] else
              for (final w in [_hoursTile(), _teamsTile(), _finesTile(), _holidaysTile(), _rateTile()]) ...[w, const SizedBox(height: 12)],
          ],
        );
      });
}

/// 🕐 ڕۆژێکی ٢٤ کاتژمێری: ماوەی کاری هەر شەفتێک، و کۆتا کاتی ناردنی لیست وەک هێڵێکی سوور
class _DayTrack extends StatelessWidget {
  const _DayTrack({required this.shifts, this.height = 14, this.axis = false});

  final List<(TeamHours, Color)> shifts;
  final double height;

  /// ژمارەی کاتژمێرەکان لە ژێری
  final bool axis;

  static Color colorOf(int shift) => shift == 0 ? AppColors.brand : (shift == 1 ? AppColors.gold : AppColors.info);

  static double? _at(String hhmm) {
    final p = hhmm.split(':');
    final h = p.length == 2 ? int.tryParse(p[0]) : null, m = p.length == 2 ? int.tryParse(p[1]) : null;
    return h == null || m == null ? null : (h * 60 + m) / 1440;
  }

  static Widget legend(Color c, String text, {bool thin = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: thin ? 3 : 10, height: thin ? 13 : 10, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(text, style: TextStyle(fontSize: AppText.xs, fontWeight: FontWeight.w700, color: AppColors.muted)),
      ]);

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(
          height: height,
          child: CustomPaint(
            painter: _DayTrackPainter(
              // (دەستپێک، کۆتایی، کۆتا کات، ڕەنگ)؛ شەفتێک کە دەستپێکی نییە ناکێشرێت
              [for (final (h, c) in shifts) if (_at(h.start) case final a?) (a, _at(h.end), _at(h.deadline), c)],
              track: AppColors.line,
              limit: attRed,
              rtl: Directionality.of(context) == TextDirection.rtl,
            ),
          ),
        ),
        if (axis)
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
              for (final t in const ['12 شەو', '6 ب.ن', '12 نیوەڕۆ', '6 د.ن', '12 شەو'])
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(t, style: TextStyle(fontSize: AppText.tiny, color: AppColors.muted)),
                  ),
                ),
            ]),
          ),
      ]);
}

/// کێشانی ڕۆژەکە: بە CustomPaint (نەک LayoutBuilder) تا کارتەکان لە ڕیزی هاوبەرزدا بەکاربهێنرێن
class _DayTrackPainter extends CustomPainter {
  const _DayTrackPainter(this.shifts, {required this.track, required this.limit, required this.rtl});

  final List<(double, double?, double?, Color)> shifts;
  final Color track, limit;
  final bool rtl;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    void bar(double from, double to, Color c, {double top = 0, double? tall, double least = 0, double? round}) {
      final double len = math.max((to - from) * w, least);
      final double x = (rtl ? w - from * w - len : from * w).clamp(0.0, math.max(0.0, w - len)).toDouble();
      final t = tall ?? h;
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTWH(x, top, len, t), Radius.circular(round ?? t * .35)), Paint()..color = c);
    }

    bar(0, 1, track.withValues(alpha: .6), round: 5);
    for (var i = 1; i < 4; i++) {
      bar(i / 4, i / 4, track, least: 1.2, round: 0);
    }
    // هەر شەفتێک هێڵی خۆی هەیە، بۆ ئەوەی شەفتە تێکەڵەکان یەکتر دانەپۆشن
    final n = shifts.length, gap = n > 1 ? 2.0 : 0.0;
    final lane = n == 0 ? h : (h - gap * (n - 1)) / n;
    for (final (i, (a, b, _, c)) in shifts.indexed) {
      final top = i * (lane + gap);
      if (b == null) {
        bar(a, a, c, top: top, tall: lane, least: 6);
      } else if (b > a) {
        bar(a, b, c, top: top, tall: lane);
      } else {
        // شەوانە: لە نیوەشەو تێدەپەڕێت
        bar(a, 1, c, top: top, tall: lane);
        bar(0, b, c, top: top, tall: lane);
      }
    }
    for (final (i, (_, _, d, _)) in shifts.indexed) {
      if (d != null) bar(d, d, limit, top: i * (lane + gap) - 2, tall: lane + 4, least: 3, round: 2);
    }
  }

  @override
  bool shouldRepaint(_DayTrackPainter old) => true;
}
