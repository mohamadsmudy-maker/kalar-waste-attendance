// lib/screens/admin/admin_workers_tab.dart
//
// تابی «کارمەندان» ـی پانێڵی سەرپەرشتیار (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// کرێکاران
// ═══════════════════════════════════════════════════════════════════
class _WorkersTab extends StatefulWidget {
  const _WorkersTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_WorkersTab> createState() => _WorkersTabState();
}

/// فلتەری تایبەت لە پاڵ تیمەکان
const _allKey = '__all', _staffKey = '__staff';

/// تەنها بۆ تاقیکردنەوە
@visibleForTesting
Future<List<AttWorker>> Function()? debugWorkersLoader;

/// تەنها بۆ تاقیکردنەوە: تابی کارمەندان
@visibleForTesting
Widget debugWorkersTab(List<AttTeam> teams, List<AttShift> shifts) => _WorkersTab(teams: teams, shifts: shifts);

class _WorkersTabState extends State<_WorkersTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  @override
  void onRefreshAll() => _load();

  /// هەموو کەسەکان (یەکجار بار دەکرێن؛ فلتەر لێرەدا دەکرێت بۆ ئەوەی ژمارەی هەر تیمێک دیار بێت)
  List<AttWorker>? _all;
  late String _team = widget.teams.isEmpty ? _allKey : widget.teams.first.key;
  String _job = ''; // '' = هەموو پیشەکان
  bool _inactive = false;
  bool _error = false;
  bool _exporting = false;
  String _q = '';

  /// ئەکاونتی ئەپ: ژمارەی کارمەند ← ڕۆڵ (null = هێشتا بار نەکراوە)
  Map<int, String>? _acc;

  Future<void> _exportStaff() async {
    setState(() => _exporting = true);
    try {
      final saved = await StaffListExcel.share(teams: widget.teams, shifts: widget.shifts);
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      debugPrint('⚠️ staff list: $e');
      if (mounted) attSnack(context, friendlyError(e, 'Excel دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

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
      final items = await (debugWorkersLoader ?? () => AttendanceService.workers(includeInactive: _inactive))();
      if (mounted) setState(() => _all = items);
      if (debugWorkersLoader == null) {
        // ئەکاونتەکان: بۆ ئەوەی لەسەر هەر کارتێک دیار بێت ئەکاونتی هەیە یان نا
        final users = await AttendanceService.users().catchError((Object _) => <AppUser>[]);
        if (mounted && users.isNotEmpty) {
          setState(() => _acc = {for (final u in users) if (u.workerId != null) u.workerId!: u.role});
        }
      }
    } catch (e) {
      debugPrint('⚠️ att workers: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  bool _inTeam(AttWorker w, String key) => switch (key) {
        _allKey => true,
        _staffKey => w.job == 'staff',
        _ => w.team == key,
      };

  /// تیمی کرێکاری نوێ: تیمی هەڵبژێردراو، یان یەکەم تیم
  String get _targetTeam {
    if (_team != _allKey && _team != _staffKey) return _team;
    if (_team == _staffKey) {
      final t = _all?.where((w) => w.job == 'staff').map((w) => w.team).firstOrNull;
      if (t != null) return t;
    }
    return widget.teams.isEmpty ? '' : widget.teams.first.key;
  }

  Future<void> _edit([AttWorker? w]) async {
    final team = w?.team ?? _targetTeam;
    final f = await showWorkerForm(
      context,
      title: w == null ? 'کەسی نوێ — ${_teamName(widget.teams, team)}' : 'دەستکاری ${w.name}',
      shifts: widget.shifts,
      withSalary: true,
      initial: w == null ? null : AttWorkerForm(name: w.name, phone: w.phone, note: w.note, shifts: w.shifts, job: w.job),
    );
    if (f == null) return;
    try {
      final id = await AttendanceService.saveWorker(
          id: w?.id, team: team, name: f.name, phone: f.phone, note: f.note, job: f.job, shifts: f.shifts);
      if (!mounted) return;
      if (w == null) {
        // کەسی نوێ: پرۆفایلەکەی لە بەشی «ئەکاونت و QR» دەکرێتەوە
        attSnack(context, 'زیاد کرا ✅ — ئێستا «دروستکردنی ئەکاونت» دابگرە بۆ ئەوەی بچێتە ناو ئەپەکە');
        await _openProfile(id, tab: 3);
      } else {
        attSnack(context, 'پاشەکەوت کرا ✅');
        _load();
      }
    } catch (e) {
      debugPrint('⚠️ save worker: $e');
      if (mounted) attSnack(context, friendlyError(e, 'پاشەکەوت نەکرا'), ok: false);
    }
  }

  Future<void> _calendar(AttWorker w) => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => WorkerMonthScreen(
          workerId: w.id,
          name: w.name,
          teamName: staffPlace(w, (k) => _teamName(widget.teams, k)),
          shifts: widget.shifts,
        ),
      ));

  Future<void> _profile(AttWorker w) => _openProfile(w.id);

  /// مەنیوی کردارەکانی کەسێک (لە خوارەوە)
  /// دوای گەڕانەوە لە پرۆفایل/ڕۆژژمێر/ئەکاونت، مەنیوەکە لە هەمان شوێن دووبارە دەکرێتەوە
  Future<void> _actions(AttWorker w) async {
    final key = 'staff-${w.id}';
    resetActionSheetScroll(key);
    while (mounted) {
      final a = await _actionsOnce(w, key);
      if (a == null || !mounted) return;
      await _runAction(w, a);
      if (!const {'profile', 'calendar', 'account', 'qr', 'point'}.contains(a)) return;
    }
  }

  Future<String?> _actionsOnce(AttWorker w, String key) {
    final color = _WorkerCard.jobColor(w.job);
    return showActionSheet(
      context,
      memoryKey: key,
      header: SheetPersonHeader(
        name: w.name,
        pills: [
          (w.jobName, color),
          (staffPlace(w, (k) => _teamName(widget.teams, k)), AppColors.muted),
          for (final s in w.shifts) (_shiftName(widget.shifts, s.shift), attOrange),
          if (!w.active) ('لابراوە', attRed),
        ],
      ),
      sections: [
        SheetSection(null, grid: true, [
          const SheetAction('profile', Icons.account_circle_rounded, 'پرۆفایل', subtitle: 'زانیاری و بەڵگەنامە'),
          SheetAction('calendar', Icons.calendar_month_rounded, 'ڕۆژژمێر',
              subtitle: 'ئامادەبوونی مانگ', color: attBlue),
          if (w.phone.isNotEmpty)
            SheetAction('call', Icons.call_rounded, 'پەیوەندی', subtitle: 'تەلەفۆن', color: attGreen),
        ]),
        SheetSection('ئەکاونت و ناسنامە', [
          SheetAction('account', Icons.key_rounded, 'ئەکاونتی ئەپ',
              subtitle: switch (_acc?[w.id]) {
                null when _acc == null => 'چوونەژوورەوە: دروستکردن، پاسۆرد و کارتی QR',
                null => 'هێشتا ئەکاونتی نییە: دروستکردنی ئەکاونت',
                'pending' => 'داوای ئەکاونتی ناردووە: پەسەندکردن',
                _ => 'هەیەتی: پاسۆردی نوێ، کارتی QR، مۆبایلی نوێ',
              },
              color: attBlue),
          SheetAction('qr', Icons.qr_code_2_rounded, 'QR ـی ناسنامە',
              subtitle: 'بۆ مەخزەن: پیشاندان یان چاپکردنی باج', color: AppColors.fuel),
          const SheetAction('point', Icons.share_location_rounded, 'شوێنی کارکردن',
              subtitle: 'لەسەر نەخشە: بازنە یان هێڵ بەسەر کۆڵانەکاندا', color: Color(0xFF1565C0)),
          if (w.active)
            const SheetAction('announce', Icons.campaign_rounded, 'ئاگاداری بۆ بنێرە',
                subtitle: 'تەنها ئەم کەسە لە ئەپەکەی و مۆبایلەکەی دەیبینێت', color: AppColors.brandDeep),
        ]),
        SheetSection('دەستکاری', [
          SheetAction('edit', Icons.edit_note_rounded, 'دەستکاری / مووچە',
              subtitle: 'ناو، تیم، شەفت، مووچە و ژمارەی مۆبایل', color: AppColors.warn),
          if (w.active)
            SheetAction('deactivate', Icons.person_off_rounded, 'لابردن',
                subtitle: 'لە لیست و مووچە دەردەچێت؛ مێژووەکەی دەمێنێت', color: attRed)
          else
            SheetAction('activate', Icons.settings_backup_restore_rounded, 'گەڕاندنەوە',
                subtitle: 'دووبارە دەبێتەوە بە کارمەندی چالاک', color: attGreen),
        ]),
      ],
    );
  }

  Future<void> _runAction(AttWorker w, String a) async {
    switch (a) {
      case 'edit':
        _edit(w);
      case 'profile':
        await _profile(w);
      case 'calendar':
        await _calendar(w);
      case 'announce':
        final done = await showAnnouncementEditor(context, widget.teams, people: [AnnounceStaff(id: w.id, name: w.name)]);
        if (done != null && mounted) attSnack(context, done);
      case 'deactivate':
        if (await _confirmRemove(w)) _setActive(w, false);
      case 'activate':
        _setActive(w, true);
      case 'call':
        launchUrl(Uri.parse('tel:${w.phone}'));
      case 'account':
        await _openProfile(w.id, tab: 3);
      case 'qr':
        await showIdentityQr(context, workerId: w.id, name: w.name, sub: w.jobName);
      case 'point':
        await PlaceEditorScreen.open(context, [PlacePerson.of(w)]);
    }
  }

  Future<void> _openProfile(int id, {int tab = 0}) async {
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => WorkerProfileScreen(
        workerId: id,
        initialTab: tab,
        mode: ProfileMode.admin,
        teams: widget.teams,
        shifts: widget.shifts,
      ),
    ));
    _load();
  }

  /// پێش لابردن: پرسیار بە ناوی کەسەکە؛ بۆ چاودێر و خاوەن ئەکاونت ئاگادارکردنەوەی زیاتر
  Future<bool> _confirmRemove(AttWorker w) {
    final acc = _acc?[w.id];
    final sup = w.job == 'supervisor';
    return attConfirm(
      context,
      title: 'لابردنی ${w.name}؟',
      message: [
        w.payMode == 'attendance'
            ? 'لە ئەمڕۆوە لە لیستی ئامادەبووندا نابێت. ناوی و ئەو ڕۆژانەی کاری کردووە تا کۆتایی ئەم مانگە لە لیستی مووچەدا دەمێننەوە. '
                'دەتوانیت لە «لابراوەکانیش» بیگەڕێنیتەوە.'
            : 'لە لیستی مووچە دەردەچێت. مێژووەکەی دەمێنێت و دەتوانیت لە «لابراوەکانیش» بیگەڕێنیتەوە.',
        if (sup) '⚠ ئەمە چاودێرە: تیمەکەی بێ چاودێر دەمێنێت و ئیتر ناتوانێت ئامادەبوون بنێرێت.',
        if (acc != null && acc != 'pending') '⚠ ئەکاونتی ئەپی هەیە.',
      ].join('\n\n'),
      action: 'بەڵێ، لای ببە',
    );
  }

  Future<void> _setActive(AttWorker w, bool active) async {
    try {
      await AttendanceService.setWorkerActive(w.id, active);
      if (mounted) attSnack(context, active ? '${w.name} گەڕایەوە' : '${w.name} لابرا');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final all = _all;
    final inTeam = all?.where((w) => _inTeam(w, _team)).toList();
    final items = inTeam
        ?.where((w) => (_job.isEmpty || w.job == _job) && (_q.isEmpty || w.name.contains(_q) || w.phone.contains(_q)))
        .toList();
    final total = <String, num>{};
    for (final w in items ?? const <AttWorker>[]) {
      if (!w.active) continue;
      for (final s in w.shifts) {
        total[s.shift] = (total[s.shift] ?? 0) + s.salary;
      }
    }
    final active = items?.where((w) => w.active).length ?? 0;
    int count(String key) => all?.where((w) => w.active && _inTeam(w, key)).length ?? 0;
    int jobCount(String j) => inTeam?.where((w) => w.active && (j.isEmpty || w.job == j)).length ?? 0;
    final teamName = switch (_team) {
      _allKey => 'هەموو کارمەندان',
      _staffKey => 'ئیدارە',
      _ => _teamName(widget.teams, _team),
    };

    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 760;
        final cols = c.maxWidth >= 1250 ? 3 : (wide ? 2 : 1);
        return attStickyList(
          side: wide ? 22 : 12,
          top: [
            // ── سەرپەڕە ──
            _WorkersHero(
              title: teamName,
              active: active,
              total: items?.length ?? 0,
              salaries: [
                for (final e in total.entries)
                  ('مووچەی ${_shiftName(widget.shifts, e.key)}', '${AttendanceService.money(e.value)} د.'),
              ],
              onAdd: () => _edit(),
              onExport: _exporting ? null : _exportStaff,
              onImport: () async {
                final which = await attPickSheet<String>(context,
                    title: 'نوێکردنەوە بە Excel',
                    icon: Icons.upload_file_rounded,
                    options: const [
                      ('staff', 'لیستی کارمەندان', 'ناو، پیشە، تیم، مووچە، مۆبایل، کارمەندی نوێ و لابردن'),
                      ('private', 'زانیاری تایبەتی', 'ژمارەی ناسنامە، لەدایکبوون، ناونیشان، کەسی پەیوەندی'),
                    ]);
                if (which == null || !context.mounted) return;
                final done = await Navigator.of(context).push<bool>(MaterialPageRoute(
                    builder: (_) => which == 'staff'
                        ? StaffImportScreen(teams: widget.teams, shifts: widget.shifts)
                        : const ExcelImportScreen(
                            title: 'زانیاری تایبەتی بە Excel', load: ImportLists.private, file: 'زانیاری_تایبەتی')));
                if (done == true) _load();
              },
              exporting: _exporting,
              noAccount: _acc == null ? null : items?.where((w) => w.active && !_acc!.containsKey(w.id)).length,
              onAccounts: () => DefaultTabController.maybeOf(context)?.index = 8,
              onDocs: () => runBulkDocsPdf(context, widget.teams),
            ),
          ],
          sticky: [
            // ── تیمەکان ──
            SizedBox(
              height: 44,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                _TeamPill(
                  label: 'هەموو',
                  icon: Icons.apps_rounded,
                  count: count(_allKey),
                  selected: _team == _allKey,
                  onTap: () => setState(() => _team = _allKey),
                ),
                for (final t in widget.teams)
                  _TeamPill(
                    label: t.name,
                    icon: switch (t.key) {
                      'supervisors' => Icons.badge_rounded,
                      'compactor' => Icons.local_shipping_rounded,
                      'market' => Icons.storefront_rounded,
                      _ => Icons.cleaning_services_rounded,
                    },
                    count: count(t.key),
                    selected: _team == t.key,
                    onTap: () => setState(() => _team = t.key),
                  ),
                _TeamPill(
                  label: 'ئیدارە',
                  icon: Icons.business_center_rounded,
                  count: count(_staffKey),
                  selected: _team == _staffKey,
                  onTap: () => setState(() {
                    _team = _staffKey;
                    _job = '';
                  }),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            // ── گەڕان ──
            TextField(
              decoration: InputDecoration(
                isDense: true,
                filled: true,
                fillColor: AppColors.surface,
                prefixIcon: const Icon(Icons.search_rounded),
                hintText: 'گەڕان بە ناو یان ژمارە…',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg), borderSide: BorderSide.none),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  borderSide: BorderSide(color: AppColors.line),
                ),
              ),
              onChanged: (v) => setState(() => _q = v.trim()),
            ),
            const SizedBox(height: 8),
            // ── پیشە + لابراوەکان (یەک ڕیزی خشۆک) ──
            SizedBox(
              height: 40,
              child: ListView(scrollDirection: Axis.horizontal, children: [
                if (_team != _staffKey)
                  for (final (j, label) in const [
                    ('', 'هەموو'),
                    ('worker', 'کرێکار'),
                    ('driver', 'شۆفێر'),
                    ('supervisor', 'چاودێر'),
                    ('staff', 'ستاف'),
                  ])
                    if (j.isEmpty || jobCount(j) > 0)
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 6),
                        child: _JobFilter(
                          label: '$label ${jobCount(j)}',
                          selected: _job == j,
                          onTap: () => setState(() => _job = j),
                        ),
                      ),
                FilterChip(
                  avatar: Icon(_inactive ? Icons.visibility_rounded : Icons.visibility_off_rounded,
                      size: 18, color: _inactive ? Colors.white : null),
                  label: const Text('لابراوەکانیش'),
                  selected: _inactive,
                  showCheckmark: false,
                  onSelected: (v) {
                    setState(() {
                      _inactive = v;
                      _all = null;
                    });
                    _load();
                  },
                ),
              ]),
            ),
          ],
          body: [
            if (_error)
              attErrorView('نەتوانرا بار بکرێت', _load)
            else if (items == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else if (items.isEmpty)
              attEmptyView(Icons.groups_rounded, _q.isEmpty ? 'هیچ کەسێک لێرە نییە' : 'هیچ ئەنجامێک بۆ «$_q» نییە')
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: cols,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  mainAxisExtent: 118,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final w = items[i];
                  return _WorkerCard(
                    w: w,
                    account: _acc == null ? null : (_acc![w.id] ?? ''),
                    teamName: _team == _allKey || _team == _staffKey ? staffPlace(w, (k) => _teamName(widget.teams, k)) : null,
                    shiftName: (k) => _shiftName(widget.shifts, k),
                    onTap: () => _profile(w),
                    menu: IconButton(
                      key: ValueKey('worker-menu-${w.id}'),
                      tooltip: 'کردارەکان',
                      icon: Icon(Icons.more_horiz_rounded, color: AppColors.muted),
                      onPressed: () => _actions(w),
                    ),
                  );
                },
              ),
          ],
        );
      }),
    );
  }
}

/// سەرپەڕەی کارمەندان: ناوی تیم، ژمارەکان، مووچە، دوگمەکان
class _WorkersHero extends StatelessWidget {
  const _WorkersHero({
    required this.title,
    required this.active,
    required this.total,
    required this.salaries,
    required this.onAdd,
    required this.onExport,
    this.onImport,
    required this.exporting,
    this.noAccount,
    this.onAccounts,
    this.onDocs,
  });

  final String title;
  final int active, total;
  final List<(String, String)> salaries;
  final VoidCallback onAdd;
  final VoidCallback? onExport;

  /// نوێکردنەوەی لیستەکە بە Excel
  final VoidCallback? onImport;
  final bool exporting;

  /// ژمارەی کارمەندە چالاکەکانی بێ ئەکاونتی ئەپ (null = نەزانراو)
  final int? noAccount;
  final VoidCallback? onAccounts;

  /// PDF ـی بەڵگەنامەکان بە کۆمەڵ (کارتی نیشتمانی…)
  final VoidCallback? onDocs;

  @override
  Widget build(BuildContext context) {
    Widget stat(String label, String value) => Padding(
          padding: const EdgeInsetsDirectional.only(end: 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text(label, style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
            Text(value,
                style: TextStyle(
                    fontFamily: AppTheme.display,
                    fontFamilyFallback: AppTheme.fallback,
                    color: Colors.white,
                    fontSize: AppText.h2,
                    fontWeight: FontWeight.w800,
                    height: 1.35)),
          ]),
        );
    final add = FilledButton.icon(
      key: const ValueKey('workers-add'),
      style: FilledButton.styleFrom(
        backgroundColor: AppColors.gold,
        foregroundColor: const Color(0xFF1B1405),
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 18),
      ),
      onPressed: onAdd,
      icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
      label: const Text('کارمەندی نوێ', maxLines: 1, style: TextStyle(fontWeight: FontWeight.w900)),
    );
    Widget ghost(Key key, IconData icon, String label, VoidCallback onTap) => OutlinedButton.icon(
          key: key,
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            minimumSize: const Size(0, 44),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            side: const BorderSide(color: Color(0x59FFFFFF)),
          ),
          onPressed: onTap,
          icon: Icon(icon, size: 19),
          label: Text(label, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w800)),
        );
    final accounts = onAccounts == null
        ? null
        : ghost(const ValueKey('workers-accounts'), Icons.key_rounded,
            (noAccount ?? 0) > 0 ? 'ئەکاونتەکان • $noAccount بێ ئەکاونت' : 'ئەکاونتەکان', onAccounts!);
    final docs = onDocs == null ? null : ghost(const ValueKey('workers-docs'), Icons.folder_copy_rounded, 'بەڵگەنامەکان (PDF)', onDocs!);
    final excel = IconButton(
      tooltip: 'لیستی کارمەندان (Excel)',
      style: IconButton.styleFrom(backgroundColor: const Color(0x1FFFFFFF), foregroundColor: Colors.white),
      onPressed: onExport,
      icon: exporting
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
          : const Icon(Icons.table_view_rounded),
    );
    final update = onImport == null
        ? null
        : IconButton(
            key: const ValueKey('workers-import'),
            tooltip: 'نوێکردنەوەی کارمەندان بە Excel',
            style: IconButton.styleFrom(backgroundColor: const Color(0x1FFFFFFF), foregroundColor: Colors.white),
            onPressed: onImport,
            icon: const Icon(Icons.upload_file_rounded),
          );
    final head = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text(title,
            maxLines: 1,
            style: TextStyle(fontFamily: AppTheme.display, color: Colors.white, fontSize: AppText.h2, fontWeight: FontWeight.w800)),
      ),
      const SizedBox(height: 8),
      Wrap(runSpacing: 8, children: [
        stat('کەسی چالاک', '$active'),
        if (total != active) stat('لابراو', '${total - active}'),
        for (final (l, v) in salaries) stat(l, v),
      ]),
    ]);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(gradient: AppColors.emblemGradient, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 860) {
          // کۆمپیوتەر: ژمارەکان و دوگمەکان لە یەک ڕیزدا
          return Row(children: [
            Expanded(child: head),
            const SizedBox(width: 16),
            Column(crossAxisAlignment: CrossAxisAlignment.end, mainAxisSize: MainAxisSize.min, children: [
              Row(mainAxisSize: MainAxisSize.min, children: [?update, const SizedBox(width: 8), excel, const SizedBox(width: 8), add]),
              if (accounts != null || docs != null) ...[
                const SizedBox(height: 8),
                Row(mainAxisSize: MainAxisSize.min, children: [
                  ?docs,
                  if (accounts != null && docs != null) const SizedBox(width: 8),
                  ?accounts,
                ]),
              ],
            ]),
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: head), ?update, const SizedBox(width: 6), excel]),
          const SizedBox(height: 14),
          add,
          if (accounts != null) ...[const SizedBox(height: 8), accounts],
          if (docs != null) ...[const SizedBox(height: 8), docs],
        ]);
      }),
    );
  }
}

/// دوگمەی تیم لەگەڵ ژمارە
class _TeamPill extends StatelessWidget {
  const _TeamPill({
    required this.label,
    required this.icon,
    required this.count,
    required this.selected,
    required this.onTap,
    this.dot,
  });

  /// خاڵی دۆخ (بۆ نموونە پرتەقاڵی = لیستی نەنێردراو)
  final Color? dot;

  final String label;
  final IconData icon;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: Material(
          color: selected ? AppColors.brand : AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          child: InkWell(
            borderRadius: BorderRadius.circular(AppRadius.lg),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: Border.all(color: selected ? AppColors.brand : AppColors.line),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(icon, size: 18, color: selected ? Colors.white : AppColors.brand),
                if (dot != null)
                  Container(
                    margin: const EdgeInsetsDirectional.only(start: 4),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dot,
                      shape: BoxShape.circle,
                      border: Border.all(color: selected ? Colors.white : Colors.transparent, width: 1.2),
                    ),
                  ),
                const SizedBox(width: 6),
                Text(label,
                    style: TextStyle(fontWeight: FontWeight.w800, color: selected ? Colors.white : AppColors.ink)),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                  decoration: BoxDecoration(
                    color: selected ? Colors.white24 : AppColors.brand.withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(AppRadius.md),
                  ),
                  child: Text('$count',
                      style: TextStyle(
                          fontSize: AppText.sm, fontWeight: FontWeight.w800, color: selected ? Colors.white : AppColors.brand)),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// فلتەری پیشە (بچووک)
class _JobFilter extends StatelessWidget {
  const _JobFilter({required this.label, required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ChoiceChip(
        label: Text(label),
        selected: selected,
        showCheckmark: false,
        onSelected: (_) => onTap(),
        labelStyle: TextStyle(fontWeight: FontWeight.w700, color: selected ? Colors.white : AppColors.ink),
        selectedColor: AppColors.brand,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: selected ? AppColors.brand : AppColors.line),
      );
}

/// کارتی کەسێک: ڕەنگی پیشە لە لای ڕاست، وێنە، ناو، شەفت و مووچە
class _WorkerCard extends StatelessWidget {
  const _WorkerCard(
      {required this.w, required this.shiftName, required this.onTap, required this.menu, this.teamName, this.account});

  final AttWorker w;

  /// ئەکاونتی ئەپ: null = نەزانراو، '' = نییە، 'pending' = چاوەڕوان، هی تر = ڕۆڵ
  final String? account;
  final String? teamName;
  final String Function(String) shiftName;
  final VoidCallback onTap;
  final Widget menu;

  static Color jobColor(String job) => switch (job) {
        'driver' => attBlue,
        'supervisor' => const Color(0xFF7B3FB5),
        'staff' => AppColors.warn,
        _ => AppColors.brand,
      };

  static IconData jobIcon(String job) => switch (job) {
        'driver' => Icons.local_shipping_rounded,
        'supervisor' => Icons.badge_rounded,
        'staff' => Icons.business_center_rounded,
        _ => Icons.cleaning_services_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final color = jobColor(w.job);
    return Opacity(
      opacity: w.active ? 1 : .55,
      child: Material(
        color: AppColors.surface,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.lg), side: BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            padding: const EdgeInsetsDirectional.fromSTEB(12, 10, 2, 10),
            child: Row(children: [
              Stack(clipBehavior: Clip.none, children: [
                DocImage(path: w.photo, title: w.name, radius: 27),
                PositionedDirectional(
                  bottom: -2,
                  end: -2,
                  child: Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: color,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 2),
                    ),
                    child: Icon(jobIcon(w.job), size: 12, color: Colors.white),
                  ),
                ),
              ]),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(
                    w.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: AppText.lg,
                      decoration: w.active ? null : TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    [w.title.isNotEmpty ? w.title : w.jobName, ?teamName].join(' • '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: AppColors.fg(color), fontWeight: FontWeight.w700, fontSize: AppText.sm),
                  ),
                  const SizedBox(height: 6),
                  Row(children: [
                    if (account != null) ...[
                      Tooltip(
                        message: switch (account) {
                          '' => 'هێشتا ئەکاونتی ئەپی نییە',
                          'pending' => 'داوای ئەکاونتی ناردووە',
                          _ => 'ئەکاونتی ئەپی هەیە',
                        },
                        child: Icon(
                          switch (account) {
                            '' => Icons.key_off_rounded,
                            'pending' => Icons.hourglass_top_rounded,
                            _ => Icons.key_rounded,
                          },
                          size: 15,
                          color: switch (account) {
                            '' => AppColors.muted,
                            'pending' => attOrange,
                            _ => attGreen,
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                    ],
                    for (final s in w.shifts.take(2)) ...[
                      Icon(s.shift == 'evening' ? Icons.nights_stay_rounded : Icons.wb_sunny_rounded,
                          size: 14, color: AppColors.fg(s.shift == 'evening' ? attBlue : attOrange)),
                      const SizedBox(width: 3),
                      Flexible(
                        child: Text(s.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700)),
                      ),
                      const SizedBox(width: 10),
                    ],
                    if (w.phone.isNotEmpty && (w.shifts.length < 2 || MediaQuery.sizeOf(context).width >= 760)) ...[
                      Icon(Icons.phone_rounded, size: 13, color: AppColors.muted),
                      const SizedBox(width: 3),
                      Text(w.phone,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                    ],
                  ]),
                ]),
              ),
              menu,
            ]),
          ),
        ),
      ),
    );
  }
}
