// lib/screens/admin/admin_users_tab.dart
//
// تابی «ئەکاونتەکان» ـی پانێڵی سەرپەرشتیار (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// بەکارهێنەران: ڕۆڵ و تیمی هەر کەسێک
// ═══════════════════════════════════════════════════════════════════
class _UsersTab extends StatefulWidget {
  const _UsersTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_UsersTab> createState() => _UsersTabState();
}

/// تاقیکردنەوە/وێنە: بەکارهێنەران بێ Supabase
@visibleForTesting
Future<List<AppUser>> Function()? debugUsersLoader;

class _UsersTabState extends State<_UsersTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<AppUser>? _users;
  bool _error = false;
  bool _creating = false;
  String? _roleFilter;
  String _query = '';

  /// پەڕەی هەڵبژاردنی تیم بۆ کارە بە کۆمەڵەکان؛ null = پاشگەزبوونەوە
  Future<({String? team})?> _teamSheet({
    required IconData icon,
    required Color accent,
    required String title,
    required String subtitle,
    required String body,
    required String button,
    String? warn,
    String? safe,
    bool allowAll = false,
  }) async {
    String? team = allowAll ? null : widget.teams.firstOrNull?.key;
    return showAttSheet<({String? team})>(
      context,
      (c) => StatefulBuilder(
        builder: (c, set) => AttSheetFrame(
          title: title,
          subtitle: subtitle,
          accent: accent,
          icon: icon,
          button: attSheetButton(
            label: button,
            icon: Icons.picture_as_pdf_rounded,
            color: accent,
            onPressed: (team == null && !allowAll) ? null : () => Navigator.pop(c, (team: team)),
          ),
          children: [
            Text(body, style: const TextStyle(fontSize: AppText.md, height: 1.6)),
            if (warn != null) ...[
              const SizedBox(height: 10),
              AttSheetFrame.info(warn, color: attOrange, icon: Icons.warning_amber_rounded),
            ],
            if (safe != null) ...[
              const SizedBox(height: 10),
              AttSheetFrame.info(safe, color: AppColors.present, icon: Icons.verified_user_rounded),
            ],
            AttSheetFrame.label('تیم'),
            LayoutBuilder(builder: (context, cs) {
              final cols = cs.maxWidth > 460 ? 3 : 2;
              final w = (cs.maxWidth - 8 * (cols - 1)) / cols;
              Widget tile(String? key, String name, IconData ic) {
                final on = team == key;
                return SizedBox(
                  width: w,
                  child: Material(
                    color: on ? accent : AttSheetFrame.soft,
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: () => set(() => team = key),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                        child: Row(children: [
                          Icon(on ? Icons.check_circle_rounded : ic, size: 20, color: on ? Colors.white : accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w800, color: on ? Colors.white : AppColors.ink)),
                          ),
                        ]),
                      ),
                    ),
                  ),
                );
              }

              return Wrap(spacing: 8, runSpacing: 8, children: [
                if (allowAll) tile(null, 'هەموو تیمەکان', Icons.groups_rounded),
                for (final t in widget.teams) tile(t.key, t.name, Icons.group_rounded),
              ]);
            }),
          ],
        ),
      ),
    );
  }

  /// 🔳 کارتی نوێ (پاسۆرد + QR) بۆ هەموو کرێکارانی تیمێک کە ئەکاونتیان هەیە
  Future<void> _newTeamCards() async {
    final pick = await _teamSheet(
      icon: Icons.qr_code_2_rounded,
      accent: attBlue,
      title: 'کارتی نوێ بە QR',
      subtitle: 'پاسۆرد و QR ی نوێ بۆ کرێکارانی تیمێک',
      body: 'بۆ هەر کرێکارێکی ئەم تیمە کە ئەکاونتی هەیە، پاسۆرد و QR ی نوێ دروست دەکرێت و کارتەکان (PDF) ئامادە دەکرێن.',
      warn: 'کارت و پاسۆردە کۆنەکان یەکسەر کار ناکەن. ئەوانەی ئێستا لە ژوورەوەن دەرناکرێن. کارتەکان تەنها ئەم جارە دەردەکەون، PDF ـەکە هەڵبگرە.',
      button: 'دروستکردنی کارتەکان',
    );
    if (pick == null || !mounted) return;
    final String? team = pick.team;
    if (team == null) return;
    setState(() => _creating = true);
    try {
      final cards = await AccountService.newCards(team: team);
      if (cards.isNotEmpty) {
        final pdf = await AccountService.slipsPdf(cards, (k) => _teamName(widget.teams, k));
        final now = DateTime.now();
        await exportFile(pdf, 'کارتی_QR_${_teamName(widget.teams, team)}_${now.year}-${now.month}-${now.day}.pdf',
            mime: 'application/pdf', subject: 'کارتی QR');
      }
      if (mounted) {
        attSnack(context, cards.isEmpty ? 'هیچ کرێکارێکی ئەم تیمە ئەکاونتی نییە' : '${cards.length} کارت دروست کرا (PDF)',
            ok: cards.isNotEmpty);
      }
    } catch (e) {
      debugPrint('⚠️ team cards: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  /// 🪪 باجی کرێکارانی تیمێک: ٩ باج لە هەر پەڕەیەکی A4
  Future<void> _teamBadges() async {
    final pick = await _teamSheet(
      icon: Icons.badge_rounded,
      accent: AppColors.gold,
      title: 'باجی کرێکاران',
      subtitle: '9 باج لە هەر پەڕەیەکی A4',
      body: 'باج بۆ هەموو کرێکارە چالاکەکانی تیمەکە: وێنە، ناو، کار و تیم. پشتەوەی باجەکان لە پەڕەی دواتردایە بۆ چاپی دوو ڕوو.',
      safe: 'QR ـی چوونەژوورەوەی تێدا نییە، بۆیە ئەگەر ون بێت مەترسیی نییە. پاسۆرد ناگۆڕێت.',
      button: 'دروستکردنی باجەکان',
    );
    if (pick == null || !mounted) return;
    final String? team = pick.team;
    if (team == null) return;
    setState(() => _creating = true);
    try {
      final ws = (await AttendanceService.workers(team: team)).where((w) => w.active).toList()
        ..sort((a, b) => a.name.compareTo(b.name));
      final photos = await Future.wait([
        for (final w in ws)
          w.photo == null
              ? Future<Uint8List?>.value()
              : AttendanceService.docBytes(w.photo!).then<Uint8List?>((b) => b).catchError((Object _) => null),
      ]);
      if (ws.isNotEmpty) {
        final name = _teamName(widget.teams, team);
        final pdf = await BadgePdf.build([
          for (final (i, w) in ws.indexed)
            BadgeData(id: w.id, name: w.name, job: w.jobName, team: staffPlace(w, (_) => name), photo: photos[i]),
        ]);
        await exportFile(pdf, 'باج_$name.pdf', mime: 'application/pdf', subject: 'باجی کرێکاران');
      }
      if (mounted) {
        final noPhoto = photos.where((p) => p == null).length;
        attSnack(
            context,
            ws.isEmpty
                ? 'هیچ کرێکارێکی چالاک لەم تیمەدا نییە'
                : '${ws.length} باج دروست کرا${noPhoto > 0 ? ' ($noPhoto بێ وێنە)' : ''}',
            ok: ws.isNotEmpty);
      }
    } catch (e) {
      debugPrint('⚠️ badges: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  /// ئەکاونت بۆ هەموو کرێکاران (یان تیمێک) + کارتی چاپکراو
  Future<void> _revokeAllQr() async {
    final ok = await attConfirm(context,
        title: 'هەموو کارتەکانی QR هەڵبوەشێنرێتەوە؟',
        message: 'هیچ کەسێک ناتوانێت بە کارتی QR ـی ئێستا بچێتە ژوورەوە. پاسۆردەکان وەک خۆیان دەمێننەوە، '
            'و کەسانی ناو ئەپ دەرناکرێن. دواتر لە «کارتی QR ـی نوێ» کارتی نوێ دروست بکە.',
        action: 'هەڵوەشاندنەوە');
    if (!ok || !mounted) return;
    try {
      final n = await AccountService.revokeAllQr();
      if (!mounted) return;
      attSnack(context, n < 0 ? 'ڕێگەپێنەدراو' : n == 0 ? 'هیچ کارتێکی QR نەبوو' : '$n کارتی QR هەڵوەشێنرانەوە',
          ok: n >= 0);
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _createAccounts({bool staff = false}) async {
    String? team;
    if (staff) {
      final ok = await attConfirm(context,
          title: 'ئەکاونت بۆ ستافی ئیدارە؟',
          message: 'بۆ هەموو ستافێکی چالاک کە ئەکاونتی نییە و ژمارەی مۆبایلی هەیە، ئەکاونتێک بە ژمارەکەی و پاسۆردێکی 6 ژمارەیی دروست دەکرێت، '
              'و کارتەکانیان (PDF) بۆ چاپکردن ئامادە دەکرێن.\n\nپاسۆردەکان تەنها ئەم جارە دەردەکەون، PDF ـەکە هەڵبگرە.',
          action: 'دروستکردن',
          danger: false);
      if (!ok || !mounted) return;
    } else {
      final pick = await _teamSheet(
        icon: Icons.group_add_rounded,
        accent: AppColors.brand,
        title: 'ئەکاونت بۆ کرێکاران',
        subtitle: 'تەنها بۆ ئەوانەی هێشتا ئەکاونتیان نییە',
        body: 'بۆ هەر کرێکار و شۆفێرێک کە مۆبایلی زیرەکی هەیە، ئەکاونتێک بە ژمارە مۆبایلەکەی و پاسۆردێکی 6 ژمارەیی دروست دەکرێت. '
            'کارتەکان (PDF) بۆ چاپکردن و دابەشکردن ئامادە دەکرێن.',
        warn: 'پاسۆردەکان تەنها ئەم جارە دەردەکەون، PDF ـەکە هەڵبگرە.',
        button: 'دروستکردنی ئەکاونتەکان',
        allowAll: true,
      );
      if (pick == null || !mounted) return;
      team = pick.team;
    }
    setState(() => _creating = true);
    try {
      final res = await AccountService.createAll(team: team, staff: staff);
      final created = await AccountService.withQr(res.where((a) => a.status == 'created').toList());
      int n(String s) => res.where((a) => a.status == s).length;
      if (created.isNotEmpty) {
        final pdf = await AccountService.slipsPdf(created, (k) => _teamName(widget.teams, k));
        final now = DateTime.now();
        await exportFile(pdf, 'کارتی_ئەکاونت_${now.year}-${now.month}-${now.day}.pdf', mime: 'application/pdf', subject: 'کارتی ئەکاونت');
      }
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (c) => AttAlert(
          title: const Text('ئەنجام'),
          content: Text([
            '✅ ئەکاونتی نوێ: ${created.length}${created.isEmpty ? '' : ' (کارتەکان لە PDF دان)'}',
            if (n('linked') > 0) '🔗 پێشتر خۆیان دروستیان کردبوو، بەسترانەوە: ${n('linked')}',
            if (n('exists') > 0) '• پێشتر ئەکاونتیان هەبوو: ${n('exists')}',
            if (n('bad_phone') > 0)
              '⚠️ ژمارەی مۆبایل هەڵەیە یان نییە (${n('bad_phone')}): ${res.where((a) => a.status == 'bad_phone').map((a) => a.name).take(12).join('، ')}${n('bad_phone') > 12 ? '، ...' : ''}',
            if (n('taken') > 0) '⚠️ ژمارەکە بۆ ئەکاونتێکی تر بەکارهاتووە: ${n('taken')}',
          ].join('\n\n')),
          actions: [FilledButton(onPressed: () => Navigator.pop(c), child: const Text('باشە'))],
        ),
      );
      await _load();
    } catch (e) {
      debugPrint('⚠️ create accounts: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _creating = false);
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
      final users = await (debugUsersLoader ?? AttendanceService.users)();
      if (mounted) setState(() => _users = users);
    } catch (e) {
      debugPrint('⚠️ users: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  static String _roleName(String r) => switch (r) {
        'admin' => 'سەرپەرشتیار',
        'supervisor' => 'چاودێر',
        'worker' => 'کرێکار',
        _ => 'چاوەڕوان (هیچ نابینێت)',
      };

  /// کرێکارێک کە ژمارە مۆبایلەکەی وەک ئەم ئەکاونتە بێت
  static AttWorker? _matchByPhone(List<AttWorker> workers, String phone) {
    String d(String p) {
      final x = p.replaceAll(RegExp(r'\D'), '');
      return x.length >= 10 ? x.substring(x.length - 10) : x;
    }

    final key = d(phone);
    if (key.length < 10) return null;
    return workers.where((w) => d(w.phone) == key).firstOrNull;
  }

  Future<void> _resetPhone(AppUser u) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('مۆبایلی نوێ بۆ ${u.label}'),
          content: const Text('مۆبایلی کۆن لادەبرێت. یەکەم مۆبایلێک کە ئەم ئەکاونتەی تێدا بکرێتەوە دەبێتە مۆبایلی نوێ.\n'
              'تەنها کاتێک ئەمە بکە کە دڵنیایت کرێکارەکە خۆی مۆبایلەکەی گۆڕیوە.'),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('نەخێر')),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('ڕێگەدان بە مۆبایلی نوێ')),
          ],
        ),
      ),
    );
    if (yes != true) return;
    try {
      final r = await AttendanceService.resetDevice(u.id);
      if (mounted) attSnack(context, r == 'ok' ? 'ئێستا دەتوانێت لە مۆبایلە نوێیەکەی بچێتە ژوورەوە ✅' : 'تەنها سەرپەرشتیار', ok: r == 'ok');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  /// 🔑 پاسۆردی نوێ بۆ بەکارهێنەرێک کە بیری چووە
  Future<void> _newPassword(AppUser u) async {
    final c = TextEditingController(text: '${100000 + Random().nextInt(900000)}');
    final pw = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AttAlert(
          title: Text('پاسۆردی نوێ بۆ ${u.label}'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
              controller: c,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(labelText: 'پاسۆرد (لانیکەم 6 پیت)', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 8),
            const Text('پاسۆردەکە بە کرێکارەکە بڵێ؛ بە ژمارەی مۆبایلەکەی و ئەم پاسۆردە دەچێتە ژوورەوە.',
                style: TextStyle(fontSize: AppText.sm)),
          ]),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('پاشگەزبوونەوە')),
            FilledButton(onPressed: () => Navigator.pop(ctx, c.text.trim()), child: const Text('گۆڕین')),
          ],
        ),
      ),
    );
    c.dispose();
    if (pw == null || !mounted) return;
    try {
      final r = await AttendanceService.setPassword(u.id, pw);
      if (!mounted) return;
      attSnack(
        context,
        switch (r) {
          'ok' => 'پاسۆرد گۆڕا ✅  پاسۆردی نوێ: $pw',
          'invalid' => 'پاسۆرد دەبێت لانیکەم 6 پیت بێت',
          'forbidden' => 'تەنها سەرپەرشتیار',
          _ => 'نەدۆزرایەوە',
        },
        ok: r == 'ok',
      );
    } catch (e) {
      debugPrint('⚠️ set password: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _edit(AppUser u) async {
    var role = u.role;
    final teams = {...u.teams};
    List<AttWorker> workers = const [];
    try {
      workers = await AttendanceService.workers();
    } catch (_) {}
    if (!mounted) return;
    workers = workers.where((w) => w.active).toList();
    int? workerId = u.workerId ?? _matchByPhone(workers, u.phone)?.id;
    var query = '';
    var resetPhone = false;
    var newPassword = false;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, set) => AttAlert(
            title: Text(u.label),
            content: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (u.phone.isNotEmpty) Text(u.phone, textDirection: TextDirection.ltr),
                if (u.deviceBoundAt != null || u.deviceBlockedAt != null)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (u.deviceBlockedAt != null ? attRed : attBlue).withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(AppRadius.sm),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      if (u.deviceBoundAt != null)
                        Text('📱 بەستراوە بە مۆبایلێک لە ${AttendanceService.dmy(u.deviceBoundAt!)}'),
                      if (u.deviceBlockedAt != null)
                        Text('⚠️ هەوڵی کردنەوە لە مۆبایلێکی تر: '
                            '${AttendanceService.dmy(u.deviceBlockedAt!)} ${attClock(u.deviceBlockedAt!)}',
                            style: TextStyle(color: attRed, fontWeight: FontWeight.w700)),
                      if (u.deviceBoundAt != null)
                        TextButton.icon(
                          onPressed: () {
                            resetPhone = true;
                            Navigator.pop(ctx, false);
                          },
                          icon: const Icon(Icons.phonelink_setup_rounded),
                          label: const Text('ڕێگە بە مۆبایلی نوێ بدە'),
                        ),
                    ]),
                  ),
                const SizedBox(height: 8),
                for (final r in const ['pending', 'worker', 'supervisor', 'admin'])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    leading: Icon(role == r ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
                        color: role == r ? attGreen : null),
                    title: Text(_roleName(r)),
                    onTap: () => set(() => role = r),
                  ),
                if (role == 'worker' || role == 'supervisor') ...[
                  const Divider(),
                  Text(role == 'worker' ? 'کام کرێکارە؟' : 'پرۆفایلی چاودێر (ئارەزوومەندانە)',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                  TextField(
                    decoration: const InputDecoration(isDense: true, prefixIcon: Icon(Icons.search_rounded), hintText: 'گەڕان'),
                    onChanged: (v) => set(() => query = v.trim()),
                  ),
                  SizedBox(
                    height: 220,
                    width: 300,
                    child: ListView(children: [
                      if (role == 'supervisor')
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          selected: workerId == null,
                          leading: Icon(workerId == null ? Icons.check_circle_rounded : Icons.block_rounded),
                          title: const Text('بێ پرۆفایل'),
                          onTap: () => set(() => workerId = null),
                        ),
                      for (final w in workers.where((w) =>
                          (role == 'worker' ? !w.isSupervisor : w.isSupervisor) &&
                          (query.isEmpty || w.name.contains(query) || w.id == workerId)))
                        ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          selected: w.id == workerId,
                          leading: Icon(w.id == workerId ? Icons.check_circle_rounded : Icons.person_outline_rounded),
                          title: Text(w.name),
                          subtitle: Text('${w.jobName} • ${staffPlace(w, (k) => _teamName(widget.teams, k))}'),
                          onTap: () => set(() => workerId = w.id),
                        ),
                    ]),
                  ),
                ],
                if (role == 'supervisor') ...[
                  const Divider(),
                  const Text('چاودێری کام تیمە؟', style: TextStyle(fontWeight: FontWeight.w800)),
                  for (final t in widget.teams)
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: teams.contains(t.key),
                      title: Text(t.name),
                      onChanged: (v) => set(() => v == true ? teams.add(t.key) : teams.remove(t.key)),
                    ),
                ],
                const Divider(),
                TextButton.icon(
                  onPressed: () {
                    newPassword = true;
                    Navigator.pop(ctx, false);
                  },
                  icon: const Icon(Icons.key_rounded),
                  label: const Text('پاسۆردی نوێ (ئەگەر بیری چووبێت)'),
                ),
              ]),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('پاشگەزبوونەوە')),
              FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('پاشەکەوت')),
            ],
          ),
        ),
      ),
    );
    if (resetPhone && mounted) {
      await _resetPhone(u);
      return;
    }
    if (newPassword && mounted) {
      await _newPassword(u);
      return;
    }
    if (ok != true || !mounted) return;
    if (role == 'supervisor' && teams.isEmpty) {
      attSnack(context, 'لانیکەم یەک تیم هەڵبژێرە', ok: false);
      return;
    }
    if (role == 'worker' && workerId == null) {
      attSnack(context, 'کرێکارەکە هەڵبژێرە', ok: false);
      return;
    }
    try {
      final r = await AttendanceService.setUserRole(u.id, role, teams.toList(),
          workerId: role == 'worker' || role == 'supervisor' ? workerId : null);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'پاشەکەوت کرا ✅' : (r == 'invalid' ? 'ناتوانیت ڕۆڵی خۆت بگۆڕیت' : AttendanceService.message(r)),
          ok: r == 'ok');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  static (IconData, Color) _roleLook(String r) => switch (r) {
        'admin' => (Icons.admin_panel_settings_rounded, attBlue),
        'supervisor' => (Icons.badge_rounded, AppColors.brand),
        'worker' => (Icons.engineering_rounded, const Color(0xFF6D4C9F)),
        _ => (Icons.hourglass_top_rounded, attOrange),
      };

  Widget _userCard(AppUser u) {
    final (icon, color) = _roleLook(u.role);
    final detail = [
      if (u.isSupervisor && u.teams.isNotEmpty) u.teams.map((k) => _teamName(widget.teams, k)).join('، '),
      if (u.role == 'worker' && u.workerName.isNotEmpty && u.workerName != u.label) u.workerName,
    ].join(' • ');
    Widget warn(IconData i, String t) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(children: [
            Icon(i, size: 15, color: attRed),
            const SizedBox(width: 4),
            Expanded(child: Text(t, style: TextStyle(fontSize: AppText.sm, color: attRed, fontWeight: FontWeight.w700))),
          ]),
        );
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _edit(u),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          child: Row(children: [
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(u.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(AppRadius.xl)),
                    child: Text(u.role == 'pending' ? 'چاوەڕوان' : _roleName(u.role),
                        style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
                  ),
                ]),
                if (detail.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(detail, style: const TextStyle(fontSize: AppText.sm)),
                  ),
                if (u.name.isNotEmpty && u.phone.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Row(children: [
                      Icon(Icons.phone_rounded, size: 13, color: AppColors.muted),
                      const SizedBox(width: 4),
                      Text(u.phone,
                          textDirection: TextDirection.ltr,
                          style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                    ]),
                  ),
                if (u.role == 'pending')
                  Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text('دەست لێی بدە بۆ دانی ڕۆڵ',
                        style: TextStyle(fontSize: AppText.sm, color: attOrange, fontWeight: FontWeight.w700)),
                  ),
                if (u.deviceBlockedAt != null) warn(Icons.phonelink_lock_rounded, 'هەوڵی کردنەوە لە مۆبایلێکی تر'),
                if (u.clockWrong)
                  warn(Icons.schedule_rounded,
                      'کاتی مۆبایلەکەی ${(u.clockSkew!.abs() / 60).round()} خولەک ${u.clockSkew! > 0 ? 'لە پێشە' : 'لە دواوەیە'}'),
              ]),
            ),
            Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ]),
        ),
      ),
    );
  }

  /// کارتی ڕێنمایی: ئایکۆن، ناونیشان، ڕوونکردنەوە، دوگمەکان
  Widget _actionCard(IconData icon, Color color, String title, String sub, VoidCallback onTap, {Key? key}) => Material(
        key: key,
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: _creating ? null : onTap,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(color: color.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: Icon(icon, color: color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 2),
                  Text(sub,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.4)),
                ]),
              ),
            ]),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final users = _users;
    int count(String? r) => users == null ? 0 : users.where((u) => r == null || u.role == r).length;
    final pending = count('pending');
    final q = _query;
    final shown = users
        ?.where((u) => _roleFilter == null || u.role == _roleFilter)
        .where((u) => q.isEmpty || u.label.contains(q) || u.phone.contains(q) || u.workerName.contains(q))
        .toList()
      ?..sort((a, b) => (a.role == 'pending' ? 0 : 1).compareTo(b.role == 'pending' ? 0 : 1));
    return RefreshIndicator(
      onRefresh: _load,
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 880),
          child: attStickyList(
            side: 14,
            topPad: 10,
            bottomPad: 24,
            top: [
              // ── ١. داواکارییە چاوەڕوانەکان (لە سەرەوە، بۆ ئەوەی ون نەبن) ──
              if (pending > 0) ...[
                Material(
                  color: attOrange.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(AppRadius.lg),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => AccountRequestsScreen(teams: widget.teams)))
                        .then((_) => _load()),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(children: [
                        Icon(Icons.hourglass_top_rounded, color: attOrange),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text('$pending داواکاریی ئەکاونتی نوێ',
                              style: TextStyle(color: attOrange, fontWeight: FontWeight.w800)),
                        ),
                        Text('بینین و پەسەندکردن', style: TextStyle(color: attOrange, fontWeight: FontWeight.w700)),
                        Icon(Icons.chevron_right_rounded, color: attOrange),
                      ]),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              // ── ٢. کارەکان: یەک کەس + بە کۆمەڵ ──
              attCardGrid([
                _actionCard(Icons.person_add_alt_1_rounded, attBlue, 'یەک کارمەند',
                    'لە کارمەندان: ... ← ئەکاونتی ئەپ', () => DefaultTabController.maybeOf(context)?.index = 3),
                _actionCard(Icons.group_add_rounded, AppColors.brand, 'ئەکاونت بۆ هەمووان',
                    'بۆ ئەوانەی ئەکاونتیان نییە + کارت', _createAccounts, key: const Key('acc-bulk-create')),
                _actionCard(Icons.business_center_rounded, const Color(0xFF00838F), 'ستافی ئیدارە',
                    'ئەکاونت بۆ هەموو ستافی بێ ئەکاونت + کارت', () => _createAccounts(staff: true),
                    key: const Key('acc-bulk-staff')),
                _actionCard(Icons.qr_code_2_rounded, const Color(0xFF6A5ACD), 'کارتی QR ـی نوێ',
                    'پاسۆردی نوێ بۆ تیمێک', _newTeamCards),
                _actionCard(Icons.badge_rounded, AppColors.gold, 'باجی کرێکاران',
                    'باجی ناسنامە بۆ تیمێک (PDF)', _teamBadges),
                _actionCard(Icons.qr_code_scanner_rounded, attRed, 'هەڵوەشاندنەوەی هەموو QR',
                    'ئەگەر کارتەکان ون یان دزران', _revokeAllQr, key: const Key('acc-revoke-all-qr')),
              ], gap: 8, minWidth: 300),
              const SizedBox(height: 4),
              // ── ٤. ڕۆڵەکان ──
              const Padding(
                padding: EdgeInsets.fromLTRB(4, 6, 4, 0),
                child: Text('هەموو ئەکاونتەکان',
                    style: TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(4, 2, 4, 0),
                child: Text('دەست لە هەر کەسێک بدە بۆ گۆڕینی ڕۆڵ، تیم، پاسۆرد یان مۆبایل.',
                    style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ),
            ],
            sticky: [
              TextField(
                decoration: InputDecoration(
                  hintText: 'گەڕان بە ناو یان ژمارە',
                  prefixIcon: const Icon(Icons.search_rounded),
                  isDense: true,
                  filled: true,
                  fillColor: AppColors.surface,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                ),
                onChanged: (v) => setState(() => _query = v.trim()),
              ),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final (r, label) in [
                  (null, 'هەموو'),
                  ('pending', 'چاوەڕوان'),
                  ('admin', 'سەرپەرشتیار'),
                  ('supervisor', 'چاودێر'),
                  ('worker', 'کرێکار'),
                ])
                  if (r == null || count(r) > 0)
                    ChoiceChip(
                      label: Text('$label (${count(r)})'),
                      selected: _roleFilter == r,
                      onSelected: (_) => setState(() => _roleFilter = r),
                    ),
              ]),
            ],
            body: [
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (shown == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (shown.isEmpty)
                attEmptyView(Icons.person_search_rounded, 'هیچ کەسێک نەدۆزرایەوە')
              else
                attCardGrid([for (final u in shown) _userCard(u)], gap: 8, minWidth: 380),
            ],
          ),
        ),
      ),
    );
  }
}
