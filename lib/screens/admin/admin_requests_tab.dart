// lib/screens/admin/admin_requests_tab.dart
//
// تابی «داواکارییەکان» ـی پانێڵی سەرپەرشتیار (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// داواکارییەکان
// ═══════════════════════════════════════════════════════════════════
class _RequestsTab extends StatefulWidget {
  const _RequestsTab({required this.teams, required this.shifts, required this.onChanged});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback onChanged;

  @override
  State<_RequestsTab> createState() => _RequestsTabState();
}

class _RequestsTabState extends State<_RequestsTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<AttRequest>? _items;

  /// ئیزافییە پێشنیارکراوەکانی چاودێران
  List<AttAdjustment> _overtime = const [];

  /// داواکانی چاککردنی ئامادەبوون
  List<AttCorrection> _fixes = const [];
  bool _history = false;
  bool _error = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final (items, ot, fx) = await (
        AttendanceService.requests(pendingOnly: !_history),
        AttendanceService.pendingOvertime().catchError((Object _) => const <AttAdjustment>[]),
        AttendanceService.corrections(status: _history ? null : 'pending').catchError((Object _) => const <AttCorrection>[]),
      ).wait;
      if (mounted) {
        setState(() {
          _items = items;
          _overtime = ot;
          _fixes = fx;
        });
      }
    } catch (e) {
      debugPrint('⚠️ att requests: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _decideOvertime(AttAdjustment a, bool approve) async {
    String note = '';
    if (!approve) {
      final t = await promptText(context,
          title: 'ڕەتکردنەوەی ئیزافیی ${a.workerName}', hint: 'هۆکار (ئارەزوومەندانە)', action: 'ڕەتکردنەوە');
      if (t == null) return;
      note = t;
    }
    try {
      final r = await AttendanceService.reviewAdjustment(a.id, approve, note: note);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? (approve ? 'ئیزافی پەسەندکرا ✅' : 'ڕەتکرایەوە') : AttendanceService.message(r),
          ok: r == 'ok');
      _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Widget _overtimeCard(AttAdjustment a) => ProCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(
          'ئیزافی: ${a.workerName} — ${a.days != null ? '${a.days} ڕۆژ = ' : ''}${AttendanceService.money(a.amount)}\u00A0د.',
          style: const TextStyle(fontWeight: FontWeight.w900),
        ),
        Text('${AttendanceService.dmy(a.date)}'
            '${a.shift == null ? '' : ' • ${_shiftName(widget.shifts, a.shift!)}'}'
            '${a.createdBy.isEmpty ? '' : ' • پێشنیاری ${a.createdBy}'}'),
        if (a.why.isNotEmpty) Text('هۆکار: ${a.why}', style: const TextStyle(fontSize: AppText.sm)),
        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
          TextButton(
            style: TextButton.styleFrom(foregroundColor: attRed),
            onPressed: () => _decideOvertime(a, false),
            child: const Text('ڕەتکردنەوە'),
          ),
          const SizedBox(width: 6),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
            onPressed: () => _decideOvertime(a, true),
            child: const Text('پەسەندکردن'),
          ),
        ]),
      ]),
  );

  Future<void> _decideFix(AttCorrection c, bool approve) async {
    final t = await promptText(
      context,
      title: approve
          ? '${c.name}: بیکە بە «${c.present ? 'هاتوو' : 'نەهاتوو'}»؟'
          : 'ڕەتکردنەوەی داوای چاککردن',
      hint: 'تێبینی بۆ چاودێر (ئارەزوومەندانە)',
      action: approve ? 'پەسەندکردن' : 'ڕەتکردنەوە',
    );
    if (t == null) return;
    try {
      final r = await AttendanceService.reviewCorrection(c.id, approve, note: t);
      if (!mounted) return;
      attSnack(
        context,
        r == 'ok'
            ? (approve ? 'ئامادەبوون چاک کرا ✅' : 'ڕەتکرایەوە')
            : r == 'closed'
            ? 'ئەم مانگە داخراوە؛ سەرەتا بیکەرەوە'
            : AttendanceService.message(r),
        ok: r == 'ok',
      );
      _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Widget _fixCard(AttCorrection c) {
    final to = c.present ? attGreen : attRed;
    return ProCard(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.edit_calendar_rounded, color: to),
            const SizedBox(width: 8),
            Expanded(
              child: Text.rich(TextSpan(children: [
                TextSpan(text: '${c.name}  ', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                TextSpan(
                  text: '${(c.currentPresent ?? true) ? 'هاتوو' : 'نەهاتوو'} ← ',
                  style: TextStyle(color: AppColors.muted, decoration: TextDecoration.lineThrough),
                ),
                TextSpan(
                  text: c.present ? 'هاتوو' : 'نەهاتوو',
                  style: TextStyle(color: to, fontWeight: FontWeight.w900),
                ),
              ])),
            ),
            if (c.status != 'pending') attRequestStatusChip(c.status),
          ]),
          const SizedBox(height: 4),
          Text('${AttendanceService.dmy(c.date)} • ${c.shiftName} • ${c.teamName}'
              '${c.requestedByName.isEmpty ? '' : ' • چاودێر: ${c.requestedByName}'}',
              style: const TextStyle(fontSize: AppText.sm)),
          Text('هۆکار: ${c.reason}', style: const TextStyle(fontSize: AppText.sm)),
          if (c.reviewNote.isNotEmpty) Text('وەڵام: ${c.reviewNote}', style: const TextStyle(fontSize: AppText.sm)),
          if (c.status == 'pending')
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              TextButton(
                style: TextButton.styleFrom(foregroundColor: attRed),
                onPressed: () => _decideFix(c, false),
                child: const Text('ڕەتکردنەوە'),
              ),
              const SizedBox(width: 6),
              FilledButton(
                style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                onPressed: () => _decideFix(c, true),
                child: const Text('پەسەندکردن'),
              ),
            ]),
        ]),
    );
  }

  Future<void> _decide(AttRequest r, bool approve) async {
    List<AttShiftSalary>? shifts;
    String note = '';
    if (approve && r.isAdd) {
      final f = await showWorkerForm(
        context,
        title: 'پەسەندکردنی ${r.name}',
        shifts: widget.shifts,
        withSalary: true,
        editableName: false,
        noteLabel: 'تێبینی بۆ چاودێر',
        initial: AttWorkerForm(name: r.name, phone: r.phone, shifts: r.shifts),
        action: 'پەسەندکردن',
      );
      if (f == null) return;
      shifts = f.shifts;
      note = f.note;
    } else {
      final t = await promptText(
        context,
        title: approve ? 'لابردنی ${r.displayName} پەسەند دەکەیت؟' : 'ڕەتکردنەوەی داواکاری',
        hint: 'تێبینی (ئارەزوومەندانە)',
        action: approve ? 'پەسەندکردن' : 'ڕەتکردنەوە',
      );
      if (t == null) return;
      note = t;
    }
    try {
      final res = await AttendanceService.review(r.id, approve, note: note, shifts: shifts);
      if (!mounted) return;
      attSnack(context, res == 'ok' ? (approve ? 'پەسەندکرا ✅' : 'ڕەتکرایەوە') : AttendanceService.message(res),
          ok: res == 'ok');
      _load();
      widget.onChanged();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  /// سەری هەر کۆمەڵێک: ئایکۆن، ناو، ژمارەی چاوەڕوان، ڕوونکردنەوەیەکی کورت و دوگمەی کۆنەکان
  Widget _groupHeader(IconData icon, Color color, String title, int pending, String hint) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 14, 2, 12),
        child: ProHeading(
          title,
          icon: icon,
          color: color,
          hint: hint,
          count: pending > 0 ? pending : null,
          trailing: ProPill(
            dense: true,
            icon: Icons.history_rounded,
            label: 'کۆنەکانیش',
            selected: _history,
            onTap: () {
              setState(() => _history = !_history);
              _load();
            },
          ),
        ),
      );

  Widget _empty(String msg, String hint) =>
      attEmptyView(Icons.task_alt_rounded, msg, hint: hint, card: true);

  /// جۆری پیشاندراو: یەکەم جۆر کە شتی چاوەڕوانی تێدایە
  String? _cat;
  String get cat {
    if (_cat != null) return _cat!;
    if (_fixes.any((c) => c.status == 'pending')) return 'fix';
    if (_overtime.isNotEmpty) return 'ot';
    return 'req';
  }

  Widget _reqCard(AttRequest r) => ProCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(r.isAdd ? Icons.person_add_rounded : Icons.person_remove_rounded,
                    color: AppColors.fg(r.isAdd ? attGreen : attRed)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('${r.isAdd ? 'زیادکردن' : 'لابردن'}: ${r.displayName}',
                      style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                ),
                attRequestStatusChip(r.status),
              ]),
              const SizedBox(height: 6),
              Text('تیم: ${_teamName(widget.teams, r.team)}'),
              if (r.isAdd && r.phone.isNotEmpty) Text('مۆبایل: ${r.phone}'),
              if (r.isAdd && r.shifts.isNotEmpty)
                Text('شەفت: ${r.shifts.map((s) => _shiftName(widget.shifts, s.shift)).join(' + ')}'),
              if (r.reason.isNotEmpty) Text('هۆکار: ${r.reason}'),
              Text('لەلایەن: ${r.requestedByName}'
                  '${r.createdAt == null ? '' : '  •  ${AttendanceService.dmy(r.createdAt!)} ${attTime(r.createdAt!)}'}',
                  style: const TextStyle(fontSize: AppText.sm)),
              if (r.reviewNote.isNotEmpty) Text('تێبینی: ${r.reviewNote}', style: const TextStyle(fontSize: AppText.sm)),
              if (r.status == 'pending')
                Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                  TextButton(
                    onPressed: () => _decide(r, false),
                    style: TextButton.styleFrom(foregroundColor: attRed),
                    child: const Text('ڕەتکردنەوە'),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: () => _decide(r, true),
                    style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                    child: const Text('پەسەندکردن'),
                  ),
                ]),
            ],
          ),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    final cat = this.cat;
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
        final side = ProPage.side(c.maxWidth), wide = c.maxWidth >= 760;
        return ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 20 : 14, side, 28),
          children: [
            // 🔢 جۆرەکانی داواکاری: هەر کارتێک ژمارەی چاوەڕوانەکانی هەیە و فلتەرە
            Row(children: [
              for (final (i, (k, icon, color, label, n)) in [
                ('fix', Icons.edit_note_rounded, attBlue, 'چاککردن', _fixes.where((c) => c.status == 'pending').length),
                ('ot', Icons.more_time_rounded, attGreen, 'ئیزافی', _overtime.length),
                ('req', Icons.manage_accounts_rounded, attOrange, 'کرێکار', items?.where((r) => r.status == 'pending').length ?? 0),
              ].indexed) ...[
                if (i > 0) SizedBox(width: wide ? 16 : 8),
                Expanded(
                  child: AttKpiTile(
                    key: ValueKey('req-cat-$k'),
                    icon: icon,
                    label: label,
                    count: items == null ? null : n,
                    color: color,
                    selected: cat == k,
                    onTap: () => setState(() => _cat = k),
                  ),
                ),
              ],
            ]),
            SizedBox(height: wide ? 10 : 4),
            if (_error)
              Padding(padding: const EdgeInsets.only(top: 10), child: attErrorView('نەتوانرا بار بکرێت', _load, card: true))
            else if (items == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (cat == 'fix') ...[
              _groupHeader(Icons.edit_note_rounded, attBlue, 'چاککردنی ئامادەبوون',
                  _fixes.where((c) => c.status == 'pending').length,
                  'چاودێر بە هەڵە هاتوو/نەهاتووی کردووە؛ بە پەسەندکردن لیستەکە خۆکار چاک دەبێت.'),
              if (_fixes.isEmpty)
                _empty('هیچ داوای چاککردنێک نییە', 'کاتێک چاودێرێک داوای چاککردنی ڕۆژێک بکات، لێرە دەردەکەوێت.'),
              attCardGrid([for (final c in _fixes) _fixCard(c)], gap: wide ? 12 : 10, even: true),
            ] else if (cat == 'ot') ...[
              _groupHeader(Icons.more_time_rounded, attGreen, 'ئیزافیی پێشنیارکراو', _overtime.length,
                  'تا پەسەندی نەکەیت لە مووچەدا هەژمار ناکرێت.'),
              if (_overtime.isEmpty)
                _empty('هیچ ئیزافییەکی چاوەڕوان نییە', 'کاتێک چاودێرێک ئیزافی پێشنیار بکات، لێرە دەردەکەوێت.'),
              attCardGrid([for (final a in _overtime) _overtimeCard(a)], gap: wide ? 12 : 10, even: true),
            ] else ...[
              _groupHeader(Icons.manage_accounts_rounded, attOrange, 'زیادکردن و لابردنی کرێکار',
                  items.where((r) => r.status == 'pending').length, 'داواکاری چاودێران بۆ گۆڕینی لیستی تیمەکانیان.'),
              if (items.isEmpty)
                _empty('هیچ داواکارییەکی چاوەڕوان نییە',
                    'کاتێک چاودێرێک داوای زیادکردن یان لابردنی کرێکارێک بکات، لێرە دەردەکەوێت.'),
              attCardGrid([for (final r in items) _reqCard(r)], gap: wide ? 12 : 10, even: true),
            ],
          ],
        );
      }),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// بەشێک بە چەند بەشی ناوەوە (داواکاری، کارمەندان، ڕاپۆرت، ڕێکخستن)
// ═══════════════════════════════════════════════════════════════════
class _SubTabs extends StatefulWidget {
  const _SubTabs({required this.sub, required this.parts, required this.children});

  /// کام بەشی ناوەوە کراوەیە
  final ValueNotifier<int> sub;

  /// ئایکۆن، ناو، ژمارەی چاوەڕوان
  final List<(IconData, String, int)> parts;
  final List<Widget> children;

  @override
  State<_SubTabs> createState() => _SubTabsState();
}

class _SubTabsState extends State<_SubTabs> {
  /// تەنها ئەو بەشانە دروست دەکرێن کە کراونەتەوە (بارکردنی بێهودە نییە)
  final _seen = <int>{};

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<int>(
        valueListenable: widget.sub,
        builder: (context, at, _) {
          _seen.add(at);
          final pages = IndexedStack(index: at, children: [
            for (final (i, c) in widget.children.indexed) _seen.contains(i) ? c : const SizedBox.shrink(),
          ]);
          // کۆمپیوتەر: تابەکان بەشێکن لە سەرپەڕەکە
          if (ProDesk.of(context)) {
            return Column(children: [
              ProTabStrip(
                items: widget.parts,
                at: at,
                onTap: (i) => widget.sub.value = i,
                keys: (i) => Key('sub-${widget.parts[i].$2}'),
              ),
              Expanded(child: ProLane(child: pages)),
            ]);
          }
          final compact = MediaQuery.sizeOf(context).width < 420 && widget.parts.length > 2;
          // زیاتر لە ٣ بەش: ڕیزێکی ڕاکێشراو (ناوەکان کورت نابنەوە)
          final many = widget.parts.length > 3;
          return Column(children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 2),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: many
                    ? _scroller(at)
                    : ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: 220.0 * widget.parts.length),
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      border: Border.all(color: AppColors.line),
                    ),
                    child: Row(children: [
                      for (final (i, (icon, label, n)) in widget.parts.indexed)
                        Expanded(
                          child: Semantics(
                            selected: at == i,
                            button: true,
                            child: Material(
                              color: at == i ? AppColors.fill(AppColors.brand) : Colors.transparent,
                              borderRadius: BorderRadius.circular(AppRadius.lg),
                              child: InkWell(
                                key: Key('sub-$label'),
                                borderRadius: BorderRadius.circular(AppRadius.lg),
                                onTap: () => widget.sub.value = i,
                                child: SizedBox(
                                  height: 44,
                                  child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                    if (!compact) ...[
                                      Icon(icon, size: 19, color: at == i ? Colors.white : AppColors.muted),
                                      const SizedBox(width: 6),
                                    ],
                                    Flexible(
                                      child: Text(label,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              fontWeight: FontWeight.w800,
                                              color: at == i ? Colors.white : AppColors.ink)),
                                    ),
                                    if (n > 0) ...[
                                      const SizedBox(width: 5),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                                        decoration: BoxDecoration(
                                            color: AppColors.fill(AppColors.hiVis), borderRadius: BorderRadius.circular(AppRadius.xl)),
                                        child: Text('$n',
                                            style: const TextStyle(
                                                color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                                      ),
                                    ],
                                  ]),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ]),
                  ),
                ),
              ),
            ),
            Expanded(child: pages),
          ]);
        },
      );

  /// دوگمەکان وەک ڕیزێکی ڕاکێشراو، هەر یەکە بە قەبارەی ناوەکەی خۆی
  Widget _scroller(int at) => SizedBox(
        height: 46,
        // هەموو دوگمەکان دروست دەکرێن (کەمن)، بۆیە ڕیزێکی ئاسایی ڕاکێشراو
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, (icon, label, n)) in widget.parts.indexed)
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 8),
                child: Semantics(
                  selected: at == i,
                  button: true,
                  child: Material(
                    color: at == i ? AppColors.fill(AppColors.brand) : AppColors.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      side: BorderSide(color: at == i ? AppColors.fill(AppColors.brand) : AppColors.line),
                    ),
                    child: InkWell(
                      key: Key('sub-$label'),
                      borderRadius: BorderRadius.circular(AppRadius.xl),
                      onTap: () => widget.sub.value = i,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(icon, size: 19, color: at == i ? Colors.white : AppColors.muted),
                          const SizedBox(width: 6),
                          Text(label,
                              style: TextStyle(
                                  fontWeight: FontWeight.w800, color: at == i ? Colors.white : AppColors.ink)),
                          if (n > 0) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                              decoration: BoxDecoration(
                                  color: AppColors.fill(AppColors.hiVis), borderRadius: BorderRadius.circular(AppRadius.xl)),
                              child: Text('$n',
                                  style: const TextStyle(
                                      color: Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                            ),
                          ],
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
          ]),
        ),
      );
}
