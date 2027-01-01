// lib/screens/admin/admin_report_tab.dart
//
// تابی «ڕاپۆرتی مانگ» ـی پانێڵی سەرپەرشتیار (بەشێکە لە admin_screen.dart).

part of 'admin_screen.dart';

// ═══════════════════════════════════════════════════════════════════
// ڕاپۆرتی مانگانە
// ═══════════════════════════════════════════════════════════════════
/// بۆ تاقیکردنەوە/وێنە: داتای ڕاپۆرتی مانگ لەبری Supabase
@visibleForTesting
Future<List<AttReportRow>> Function(DateTime month)? debugReportLoader;
@visibleForTesting
List<AttAdjustment> debugReportAdjustments = const [];

/// بۆ تاقیکردنەوە: لیستە نێردراو و نەنێردراوەکانی مانگێک، و داخستنی مانگ
@visibleForTesting
Future<MonthLists> Function(DateTime month)? debugMonthLists;
@visibleForTesting
Future<String> Function(DateTime month)? debugCloseMonth;

class _ReportTab extends StatefulWidget {
  const _ReportTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  @override
  void onRefreshAll() => _load();

  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  String? _team;
  List<AttReportRow>? _rows;
  List<AttAdjustment> _adj = const [];
  bool _error = false;
  bool _pdf = false;

  /// ئەگەر ئەم مانگە داخراوە: کەی و کێ
  ClosedMonth? _closed;
  bool _locking = false;
  final _tick = ValueNotifier<int>(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _tick.value++;
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// ژمارەی دوایین بارکردن: وەڵامی کۆن (مانگ یان ڕۆژێکی تر) کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  Future<void> _load() async {
    final req = ++_req, month = _month;
    setState(() {
      _error = false;
      _rows = null;
    });
    try {
      final dbg = debugReportLoader;
      final r = dbg != null
          ? <Object>[await dbg(month), debugReportAdjustments, <ClosedMonth>[]]
          : await Future.wait<Object>([
              AttendanceService.monthReport(month),
              AttendanceService.adjustments(month),
              MonthLock.list().catchError((Object _) => <ClosedMonth>[]),
            ]);
      if (!mounted || req != _req) return;
      setState(() {
        _rows = r[0] as List<AttReportRow>;
        _adj = r[1] as List<AttAdjustment>;
        _closed = (r[2] as List<ClosedMonth>)
            .where((c) => c.month.year == month.year && c.month.month == month.month)
            .firstOrNull;
      });
    } catch (e) {
      debugPrint('⚠️ att report: $e');
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  Future<void> _toggleLock() async {
    final month = _month;
    final ym = '${month.month}/${month.year}';
    final closing = _closed == null;
    // پێش داخستن: ئایا هەموو لیستەکان نێردراون؟ null = نەتوانرا بپشکنرێت
    MonthLists? lists;
    if (closing) {
      setState(() => _locking = true);
      try {
        lists = await (debugMonthLists ?? MonthLists.load)(month);
      } catch (e) {
        debugPrint('⚠️ month lists: $e');
      }
      if (!mounted) return;
      setState(() => _locking = false);
      if (month != _month) return; // لەو کاتەدا مانگێکی تر هەڵبژێردرا
    }
    final warn = closing && (lists == null || (lists.missing > 0 && !lists.imported));
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AttAlert(
        icon: Icon(closing ? Icons.lock_rounded : Icons.lock_open_rounded, size: 36, color: warn ? AppColors.warn : null),
        title: Text(closing ? 'داخستنی مانگی $ym' : 'کردنەوەی مانگی $ym'),
        content: closing
            ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (warn) ...[_missingLists(lists), const SizedBox(height: 14)],
                const Text(
                    'دوای داخستن هیچ کەسێک (تەنانەت سەرپەرشتیاریش) ناتوانێت ئامادەنەبوون، لێبڕین، ئیزافی، مۆڵەت یان گواستنەوەی ئەم مانگە بگۆڕێت.\n\n'
                    'لیستی مووچەکە وەک ئێستا هەڵدەگیرێت و Excelـەکەی هەمیشە هەمان دەبێت، تەنانەت ئەگەر دواتر مووچەی کەسێک بگۆڕیت.\n\n'
                    'دوای داخستن، دانی مووچە بە سکانی QR کارا دەبێت.'),
              ])
            : const Text('ئەگەر بیکەیتەوە گۆڕانکاری دەکرێت و لیستی مووچە دووبارە دەژمێردرێتەوە (بە مووچەی ئێستا). '
                'ئەمە لە تۆماری گۆڕانکارییەکان دەنووسرێت.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
          FilledButton(
            key: const Key('month-lock-yes'),
            style: closing && !warn
                ? null
                : FilledButton.styleFrom(backgroundColor: AppColors.fill(closing ? AppColors.warn : attRed)),
            onPressed: () => Navigator.pop(c, true),
            child: Text(!closing ? 'بیکەرەوە' : (warn ? 'هەر دایبخە' : 'دایبخە')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _locking = true);
    try {
      final r = closing ? await (debugCloseMonth ?? MonthLock.close)(month) : await MonthLock.reopen(month);
      if (!mounted) return;
      attSnack(
          context,
          switch (r) {
            'ok' => closing ? 'مانگی $ym داخرا 🔒' : 'مانگی $ym کرایەوە',
            'future' => 'مانگی داهاتوو داناخرێت',
            // مانگەکە تەواو بووە، بەڵام کۆتا ڕۆژی هەینییە: پارەی ئەو هەینییە بەندە بە شەممەی دوای
            'not_ended' when month.isBefore(DateTime(DateTime.now().year, DateTime.now().month)) =>
              'کۆتا ڕۆژی مانگەکە هەینییە و بەندە بە شەممە. دوای تەواوبوونی ڕۆژی شەممە دایبخە',
            'not_ended' => 'مانگ هێشتا تەواو نەبووە، دوای کۆتایی دادەخرێت',
            'already' => 'پێشتر داخراوە',
            _ => 'تەنها سەرپەرشتیار دەتوانێت',
          },
          ok: r == 'ok');
      await _load();
    } catch (e) {
      debugPrint('⚠️ month lock: $e');
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    } finally {
      if (mounted) setState(() => _locking = false);
    }
  }

  /// ⚠️ لیستە نەنێردراوەکانی مانگێک کە خەریکە دابخرێت؛ null = نەتوانرا بپشکنرێت
  Widget _missingLists(MonthLists? lists) {
    const most = 5;
    final rows = lists?.worst ?? const [];
    final ink = AppColors.fg(const Color(0xFF6B4A0E));
    final small = TextStyle(fontSize: AppText.sm, height: 1.6, color: ink);
    return Container(
      key: const Key('month-missing-lists'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.soft(const Color(0xFFFFF7E8)),
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: const Color(0xFFF0D9A8)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(
          lists == null ? 'نەزانرا هەموو لیستەکان نێردراون یان نا' : '${lists.missing} لیستی ئامادەبوون نەنێردراون',
          style: TextStyle(fontWeight: FontWeight.w900, color: ink),
        ),
        const SizedBox(height: 4),
        for (final r in rows.take(most))
          Row(children: [
            Expanded(
                child: Text('${_teamName(widget.teams, r.team)} — ${_shiftName(widget.shifts, r.shift)} (${r.people} کەس)',
                    style: small)),
            Text('${r.missing} لە ${r.expected} ڕۆژ', style: small.copyWith(fontWeight: FontWeight.w800)),
          ]),
        if (rows.length > most) Text('و ${rows.length - most} شوێنی تر', style: small),
        if (rows.isNotEmpty) const SizedBox(height: 4),
        Text(
          lists == null
              ? 'پەیوەندی لاوازە. باشترە کەمێکی تر هەوڵ بدەیتەوە.'
              : FeatureService.current.value.payByDays
              ? 'ڕۆژی بێ لیست پارەی نییە: ئەگەر ئێستا دایبخەیت، مووچەی ئەم تیمانە بە کەمی هەڵدەگیرێت. '
                  'سەرەتا با لیستەکان بنێردرێن، یان «زیادکردنی لیستی مووچە» بەکاربهێنە.'
              : 'ئامادەنەبوونی ئەو ڕۆژانە لە مووچە کەم نەکراوەتەوە. سەرەتا با لیستەکان بنێردرێن.',
          style: small,
        ),
      ]),
    );
  }

  Widget _lockCard() {
    final c = _closed;
    final now = DateTime.now();
    final future = DateTime(_month.year, _month.month).isAfter(DateTime(now.year, now.month));
    if (future) return const SizedBox.shrink();
    final open = c == null;
    // مانگی ئێستا: تا کۆتایی نەیەت داناخرێت (دانی مووچە بە QR ـیش دوای داخستن کارا دەبێت)
    final running = open && _month.year == now.year && _month.month == now.month;
    return ProCard(
      color: open ? null : AppColors.asphalt,
      border: open ? null : AppColors.asphalt,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(children: [
        if (open)
          ProIcon(Icons.lock_open_rounded, color: AppColors.muted)
        else
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(color: const Color(0x26FFFFFF), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: const Icon(Icons.lock_rounded, size: 21, color: AppColors.gold),
          ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(open ? 'مانگەکە کراوەیە' : 'مانگەکە داخراوە',
                style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: open ? null : Colors.white)),
            Text(
              running
                  ? 'دوای کۆتایی مانگ دادەخرێت • ئینجا دانی مووچە بە QR کارا دەبێت'
                  : open
                  ? 'دایبخە بۆ ئەوەی دانی مووچە بە QR کارا بێت'
                  : [
                      if (c.closedBy.isNotEmpty) c.closedBy,
                      if (c.closedAt != null) '${c.closedAt!.day}/${c.closedAt!.month}/${c.closedAt!.year}',
                    ].join(' • '),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppText.sm, color: open ? AppColors.muted : const Color(0xB3FFFFFF)),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        if (_locking)
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
        else if (running)
          const ProTag('مانگەکە بەردەوامە', icon: Icons.hourglass_top_rounded)
        else if (open)
          FilledButton.icon(
            onPressed: _toggleLock,
            style: FilledButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            icon: const Icon(Icons.lock_rounded, size: 18),
            label: const Text('داخستن'),
          )
        else
          TextButton(
            onPressed: _toggleLock,
            style: TextButton.styleFrom(foregroundColor: Colors.white),
            child: const Text('کردنەوە'),
          ),
      ]),
    );
  }

  void _shiftMonth(int d) {
    setState(() => _month = DateTime(_month.year, _month.month + d));
    _load();
  }

  /// بەڵگەنامەی لێبڕین/ئیزافی (PDF) بۆ چاپ
  Future<void> _printAdj(AttAdjustment a) async {
    try {
      await FineDocPdf.share(
        a,
        teamName: _teamName(widget.teams, a.team),
        shiftName: a.shift == null ? '' : _shiftName(widget.shifts, a.shift!),
      );
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    }
  }

  Future<void> _deleteAdj(AttAdjustment a) async {
    final yes = await attConfirm(context,
        title: 'سڕینەوەی ${a.isOvertime ? 'ئیزافی' : 'لێبڕین'}ی ${a.workerName}؟',
        message: '${AttendanceService.money(a.amount)}\u00A0د. • ${AttendanceService.dmy(a.date)}\n'
            'دوای سڕینەوە لە مووچەی ئەم مانگە دەردەچێت.');
    if (!yes) return;
    try {
      await AttendanceService.deleteAdjustment(a.id);
      if (mounted) attSnack(context, 'سڕایەوە');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, 'نەسڕایەوە', ok: false);
    }
  }

  /// خشتەی ئامادەنەبوونی هەموو کرێکاران (A4 ی ئاسۆیی، ✓ ✗ وەک Excel) — هەر شەفتێک فایلێکی جیا
  Future<void> _exportGrid() async {
    // کام شەفت؟
    String? shift = widget.shifts.length == 1 ? widget.shifts.first.key : null;
    if (shift == null) {
      shift = await attPickSheet<String>(context,
          title: 'کام شەفت؟', icon: Icons.schedule_rounded, options: [for (final s in widget.shifts) (s.key, s.name, null)]);
      if (shift == null) return;
    }
    final month = _month;
    setState(() => _pdf = true);
    try {
      final rows = (await AttendanceService.monthGrid(month, team: _team)).where((r) => r.shift == shift).toList();
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کرێکارێک لەم شەفتەدا نییە', ok: false);
        return;
      }
      final team = _team == null ? 'هەموو تیمەکان' : _teamName(widget.teams, _team!);
      await AttendancePdfService.shareMonthGrid(
        month: month,
        rows: rows,
        shiftName: (k) => _shiftName(widget.shifts, k),
        title: '$team — ${_shiftName(widget.shifts, shift)}',
        fileSuffix: '${_team ?? 'all'}_$shift',
      );
    } catch (e) {
      debugPrint('⚠️ grid pdf: $e');
      if (mounted) attSnack(context, 'PDF دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 🧾 پسوولەی مووچە بۆ هەر کرێکارێک (PDF)
  Future<void> _exportPayslips() async {
    final month = _month;
    setState(() => _pdf = true);
    try {
      final rows = (await AttendanceService.payroll(month)).where((r) => _team == null || r.team == _team).toList();
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      final saved = await PayslipPdf.share(rows, month,
          teamName: (k) => _teamName(widget.teams, k), shiftName: (k) => _shiftName(widget.shifts, k));
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      debugPrint('⚠️ payslips: $e');
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 💰 لیستی مووچەی Excel (هەمان شێوە و ڕیزبەندی لیستی کۆمپانیا) — هەموو تیمەکان پێکەوە
  Future<void> _exportPayroll() async {
    final month = _month;
    setState(() => _pdf = true);
    try {
      final rows = await AttendanceService.payroll(month);
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک لەم مانگەدا نییە', ok: false);
        return;
      }
      if (!mounted) return;
      // تا پەنجەرەکە کراوەیە بار دەبن (هیچیان هەڵە ناگەڕێننەوە)، بۆ ئەوەی دوای دوگمەکە چاوەڕوانی نەبێت
      final ready = (PayoutService.paidIds(month), PayrollOrder.apply(rows, month)).wait;
      final choice = await PayrollExportSheet.show(context,
          month: month, total: rows.fold<num>(0, (a, r) => a + r.net), count: rows.length);
      if (choice == null) return;
      final (paid, ordered) = await ready;
      final saved = await PayrollExcel.share(ordered, month,
          shiftName: (k) => _shiftName(widget.shifts, k), paid: paid, advance: choice.advance);
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      debugPrint('⚠️ payroll excel: $e');
      if (mounted) attSnack(context, 'Excel دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 📋 لیستی ئامادەبوونی مانگ (Excel) — هەمان شێوەی لیستی چاودێرەکان؛ هەر تیمێک پەڕەیەک
  Future<void> _exportAttendanceSheet() async {
    final month = _month;
    setState(() => _pdf = true);
    try {
      final rows = await AttendanceService.monthGrid(month, team: _team, supervisors: true);
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      final saved = await AttendanceSheetExcel.share(
        month: month,
        rows: rows,
        teamName: (k) => _teamName(widget.teams, k),
        shiftName: (k) => _shiftName(widget.shifts, k),
        shiftOrder: [for (final s in widget.shifts) s.key],
        teamOrder: [for (final t in widget.teams) t.key],
        fileSuffix: _team ?? 'all',
      );
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا: $saved');
    } catch (e) {
      debugPrint('⚠️ attendance excel: $e');
      if (mounted) attSnack(context, 'Excel دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  Future<void> _exportPdf(List<AttReportRow> rows) async {
    setState(() => _pdf = true);
    try {
      await AttendancePdfService.share(
        month: _month,
        rows: rows,
        teamName: (k) => _teamName(widget.teams, k),
        shiftName: (k) => _shiftName(widget.shifts, k),
        title: _team == null ? 'هەموو تیمەکان' : _teamName(widget.teams, _team!),
      );
    } catch (e) {
      debugPrint('⚠️ att pdf: $e');
      if (mounted) attSnack(context, 'PDF دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 🔍 بەراوردی Excel ـی مووچە لەگەڵ ژماردنی سیستەم (هیچ ناگۆڕێت)
  void _comparePayroll() => Navigator.push(context,
      MaterialPageRoute(builder: (_) => const PayrollImportScreen(compareOnly: true)));

  /// 📥 زیادکردنی لیستی مووچەی مانگێک لە Excel ـی کۆمپانیا
  Future<void> _importPayroll() async {
    final m = await Navigator.push<DateTime>(
        context, MaterialPageRoute(builder: (_) => const PayrollImportScreen()));
    if (m == null || !mounted) return;
    _month = DateTime(m.year, m.month);
    await _load();
  }

  /// لێبڕین و ئیزافییەکانی مانگ (بەپێی تیمی هەڵبژێردراو)
  List<AttAdjustment> get _adjShown {
    final rows = _rows?.where((r) => _team == null || r.team == _team).toList();
    return _adj.where((a) => _team == null || rows?.any((r) => r.workerId == a.workerId) == true).toList();
  }

  void _openAdjPage() {
    Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => Directionality(
        textDirection: TextDirection.rtl,
        child: ValueListenableBuilder<int>(
          valueListenable: _tick,
          builder: (context, _, _) {
            final adj = _adjShown;
            final fines = adj.where((a) => !a.isOvertime).length;
            return Scaffold(
              key: const Key('report-adj-page'),
              appBar: ProBar(title: ProBarTitle('لێبڕین و ئیزافییەکان • ${_month.month}/${_month.year}')),
              body: adj.isEmpty
                  ? attEmptyView(Icons.check_circle_outline_rounded, 'هیچ لێبڕین یان ئیزافییەک نییە')
                  : ProPage(children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 0, 4, 10),
                        child: Text('$fines لێبڕین • ${adj.length - fines} ئیزافی',
                            style: TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted)),
                      ),
                      _adjGrid(adj),
                    ]),
            );
          },
        ),
      ),
    ));
  }

  Widget _adjGrid(List<AttAdjustment> adj) => ProGrid(minWidth: 330, maxCols: 3, gap: 12, children: [
        for (final a in adj)
          ProCard(key: ValueKey('adj-card-${a.id}'), padding: EdgeInsets.zero, child: _adjTile(a)),
      ]);

  Widget _fileTile(String key, IconData icon, Color color, String title, String sub, VoidCallback? onTap,
          {bool busy = false, IconData trailing = Icons.download_rounded, String? badge}) =>
      Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: Key('report-tile-$key'),
          borderRadius: BorderRadius.circular(AppRadius.md),
          onTap: onTap,
          child: Opacity(
            opacity: onTap == null && !busy ? 0.45 : 1,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 10),
              child: Row(children: [
                if (busy)
                  SizedBox(
                    width: 40,
                    height: 40,
                    child: Padding(padding: const EdgeInsets.all(10), child: CircularProgressIndicator(strokeWidth: 2, color: color)),
                  )
                else
                  ProIcon(icon, color: color),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md, height: 1.4)),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, height: 1.4)),
                  ]),
                ),
                const SizedBox(width: 8),
                if (badge != null)
                  ProTag(badge, icon: trailing, color: badge == 'PDF' ? AppColors.danger : const Color(0xFF1D6F42))
                else
                  Icon(trailing, size: 21, color: AppColors.muted),
              ]),
            ),
          ),
        ),
      );

  /// گرووپێکی فایل یان ڕاپۆرت
  Widget _fileGroup(IconData icon, String title, List<Widget> rows, {bool fill = false}) =>
      ProPanel(icon: icon, title: title, fill: fill, children: rows);

  /// 💵 کورتەی مانگ: کۆی پارەی دەدرێت، لە چی پێکهاتووە و چی لێ کەم بووەتەوە
  Widget _hero(List<AttReportRow> rows) {
    num sum(num Function(AttReportRow) f) => rows.fold<num>(0, (a, r) => a + f(r));
    final net = sum((r) => r.net), absence = sum((r) => r.absenceDeduction), fines = sum((r) => r.deductions);
    const lost = Color(0xFFFFAB9E), extra = AppColors.gold;
    final stats = <(IconData, String, num, String, Color)>[
      (Icons.account_balance_wallet_rounded, 'کۆی مووچە', sum((r) => r.salary), '', Colors.white),
      // نەهاتوو یان لیستی نەنێردراو: هەردووکیان بێ پارەن
      (Icons.event_busy_rounded, 'ڕۆژی بێ پارە', absence, '−', lost),
      (Icons.remove_circle_outline_rounded, 'لێبڕین', fines, '−', lost),
      (Icons.add_circle_outline_rounded, 'ئیزافی', sum((r) => r.overtime), '+', extra),
    ];
    Widget stat((IconData, String, num, String, Color) x) {
      final (icon, label, value, sign, color) = x;
      return Container(
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        decoration: BoxDecoration(color: const Color(0x14FFFFFF), borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Row(children: [
            Icon(icon, size: 16, color: AppColors.gold),
            const SizedBox(width: 6),
            Expanded(
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
            ),
          ]),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              '${value > 0 ? sign : ''}${AttendanceService.money(value)}',
              textDirection: TextDirection.ltr,
              style: TextStyle(color: value > 0 ? color : Colors.white, fontWeight: FontWeight.w800, fontSize: AppText.xl),
            ),
          ),
        ]),
      );
    }

    final total = Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      const Text('کۆی پارەی دەدرێت', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
      FittedBox(
        fit: BoxFit.scaleDown,
        alignment: AlignmentDirectional.centerStart,
        child: Text.rich(
          TextSpan(children: [
            TextSpan(
                text: AttendanceService.money(net),
                style: TextStyle(fontFamily: AppTheme.display, fontSize: 32, fontWeight: FontWeight.w800, color: Colors.white)),
            const TextSpan(text: '  دینار', style: TextStyle(fontSize: AppText.md, color: Color(0xCCFFFFFF), fontWeight: FontWeight.w700)),
          ]),
          maxLines: 1,
          style: const TextStyle(height: 1.35),
        ),
      ),
      Text('${{for (final r in rows) r.workerId}.length} کرێکار • مووچەی ڕۆژێک = مووچەی مانگانە ÷ 30',
          style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
    ]);

    // هێڵێک: لە کۆی مووچە و ئیزافی چەندی دەدرێت و چەندی کەم بووەتەوە
    final parts = [
      ('دەدرێت', net, ProPay.paid(onDark: true)),
      ('ڕۆژی بێ پارە', absence, ProPay.unpaid(onDark: true)),
      ('لێبڕین', fines, ProPay.fine(onDark: true)),
    ];
    final whole = parts.fold<num>(0, (a, x) => a + math.max(0, x.$2));
    final bar = whole <= 0
        ? null
        : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            ProSplitBar([for (final (l, v, c) in parts) ('$l: ${AttendanceService.money(v)} دینار', v, c)]),
            const SizedBox(height: 8),
            Wrap(spacing: 18, runSpacing: 4, children: [
              for (final (label, v, c) in parts)
                if (v > 0)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    ProSwatch(c),
                    const SizedBox(width: 6),
                    Text('$label ', style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
                    Text('${v / whole < .01 ? '<1' : (v / whole * 100).round()}٪',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: Colors.white, fontSize: AppText.sm, fontWeight: FontWeight.w800)),
                  ]),
            ]),
          ]);

    return ProHero(
      mark: MediaQuery.sizeOf(context).width >= 900,
      padding: EdgeInsets.all(MediaQuery.sizeOf(context).width >= 900 ? 20 : 16),
      child: LayoutBuilder(builder: (context, c) {
        final wide = c.maxWidth >= 860;
        final half = (c.maxWidth - 8) / 2;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (wide)
            IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(flex: 6, child: Align(alignment: AlignmentDirectional.centerStart, child: total)),
                const SizedBox(width: 16),
                for (final (i, x) in stats.indexed) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(flex: 3, child: stat(x)),
                ],
              ]),
            )
          else ...[
            total,
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [for (final x in stats) SizedBox(width: half, child: stat(x))]),
          ],
          if (bar != null) ...[const SizedBox(height: 14), bar],
        ]);
      }),
    );
  }

  /// مانگ و تیم: لە شاشەی پاندا لە یەک ڕیزدا
  Widget _filters() {
    final month = ProMonthBar(month: _month, onShift: _shiftMonth, locked: _closed != null);
    final teams = ProFilterRow(filters: [
      for (final (k, n) in [(null, 'هەموو تیمەکان'), for (final t in widget.teams) (t.key, t.name)])
        ProPill(
          icon: k == null ? Icons.apps_rounded : teamIcon(k),
          label: n,
          selected: _team == k,
          onTap: () => setState(() => _team = k),
        ),
    ]);
    return LayoutBuilder(
      builder: (context, c) => c.maxWidth >= 860
          ? Row(children: [SizedBox(width: 300, child: month), const SizedBox(width: 16), Expanded(child: teams)])
          : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [month, const SizedBox(height: 10), teams]),
    );
  }

  /// 📁 فایل و ڕاپۆرتەکان: گرووپەکان وا دابەش دەکرێن کە ستوونەکان هاوبەرز بن
  Widget _files(List<AttReportRow> rows, List<AttAdjustment> adj) {
    final pending = adj.where((a) => a.isPending).length;
    void open(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    final range = ReportRange.of(ReportSpan.month, _month);
    const next = Icons.chevron_right_rounded;

    Widget pay(bool fill) => _fileGroup(Icons.payments_rounded, 'مووچە', fill: fill, [
      _fileTile('payroll', Icons.table_view_rounded, const Color(0xFF1D6F42), 'لیستی مووچەی مانگ',
          'بە شێوەی لیستی کۆمپانیا', _pdf ? null : _exportPayroll,
          badge: 'Excel'),
      _fileTile('payout', Icons.qr_code_scanner_rounded, AppColors.brandDeep, 'دانی مووچە بە QR',
          'سکانی باج و ئاگادارکردنەوەی کارمەند', () => open(PayoutScreen(month: _month, admin: true)),
          trailing: next),
      _fileTile('payslips', Icons.receipt_long_rounded, AppColors.brandDeep,
          _team == null ? 'پسوولەی مووچەی هەمووان' : 'پسوولەی مووچەی ئەم تیمە', 'یەکێک بۆ هەر کرێکارێک',
          _pdf ? null : _exportPayslips,
          badge: 'PDF'),
      _fileTile('pdf', Icons.picture_as_pdf_rounded, attBlue, 'ڕاپۆرتی مووچە', 'کورتەی هەمووان',
          rows.isEmpty || _pdf ? null : () => _exportPdf(rows),
          busy: _pdf, badge: 'PDF'),
    ]);
    final attendance = _fileGroup(Icons.fact_check_rounded, 'ئامادەبوون', [
      _fileTile('sheet', Icons.fact_check_rounded, const Color(0xFF2F5597),
          _team == null ? 'لیستی ئامادەبوونی مانگ' : 'لیستی ئامادەبوونی ئەم تیمە', 'ڕۆژ بە ڕۆژ',
          _pdf ? null : _exportAttendanceSheet,
          badge: 'Excel'),
      _fileTile('grid', Icons.grid_on_rounded, attGreen, 'خشتەی ئامادەنەبوون', 'هەمان نیشانەکانی Excel، بۆ چاپ', _pdf ? null : _exportGrid,
          badge: 'PDF'),
    ]);
    final docs = _fileGroup(Icons.folder_copy_rounded, 'بەڵگەنامەکان', [
      _fileTile('docs', Icons.folder_copy_rounded, attBlue, 'بەڵگەنامەی کارمەندان', 'کارتی نیشتمانی، دەنگدان… بە کۆمەڵ',
          () => runBulkDocsPdf(context, widget.teams),
          badge: 'PDF'),
      _fileTile('expiry', Icons.event_busy_rounded, attOrange, 'بەسەرچوونی بەڵگەنامە', 'ئەوانەی بەسەرچوون یان نزیکن',
          () => open(ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts)),
          trailing: next),
    ]);
    Widget reports(bool fill) => _fileGroup(Icons.query_stats_rounded, 'ڕاپۆرتەکان', fill: fill, [
      if (adj.isNotEmpty)
        _fileTile('adj', Icons.gavel_rounded, attRed, 'لێبڕین و ئیزافییەکان',
            '${adj.length} تۆمار${pending > 0 ? ' • $pending چاوەڕوان' : ''}', _openAdjPage,
            trailing: next),
      _fileTile('attendance-report', Icons.how_to_reg_rounded, attGreen, 'ڕاپۆرتی ئامادەبوون', 'ڕێژە، غیاب و مۆڵەت بە چارت',
          () => open(AttendanceReportScreen(initial: range)),
          trailing: next),
      _fileTile('adjust-report', Icons.pie_chart_rounded, attRed, 'ڕاپۆرتی لێبڕین و ئیزافی', 'هۆکار، بڕ و کێ داویەتی',
          () => open(AdjustReportScreen(initial: range)),
          trailing: next),
      _fileTile('supervisors', Icons.assignment_ind_rounded, AppColors.brandDeep, 'ڕاپۆرتی چاودێران',
          'ناردنی لیست، ئامادەنەبوون و لێبڕین', () => open(SupervisorReportScreen(initialMonth: _month)),
          trailing: next),
    ]);
    final compare = _fileTile('compare', Icons.compare_arrows_rounded, const Color(0xFF6A5ACD), 'بەراوردی مووچە',
        'Excel ـی خۆتان لەگەڵ سیستەم، هیچ ناگۆڕێت', _comparePayroll,
        trailing: Icons.upload_rounded);
    final import = _fileTile('import', Icons.upload_file_rounded, const Color(0xFF1D6F42), 'زیادکردنی لیستی مووچە',
        'Excel ـی کۆمپانیا، مانگەکە دادەخات', _importPayroll,
        trailing: Icons.upload_rounded);
    final gap = MediaQuery.sizeOf(context).width >= 900 ? 16.0 : 12.0;
    Widget stack(List<Widget> w) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (i, x) in w.indexed) ...[if (i > 0) SizedBox(height: gap), x],
        ]);

    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1050 ? 3 : (c.maxWidth >= 700 ? 2 : 1);
      if (cols == 1) {
        return stack([pay(false), attendance, reports(false), docs, _fileGroup(Icons.upload_file_rounded, 'لیستی کۆمپانیا (Excel)', [compare, import])]);
      }
      // دوو کاری بارکردنەکە: لە یەک ڕیزدا لە خوارەوە
      final upload = _fileGroup(Icons.upload_file_rounded, 'لیستی کۆمپانیا (Excel)', [
        Row(children: [Expanded(child: compare), SizedBox(width: gap), Expanded(child: import)]),
      ]);
      // ستوونەکان هاوبەرزن: ڕیزی گرووپە کورتەکان خۆیان بڵاو دەکەنەوە
      final columns = cols == 3
          ? [
              pay(true),
              stack([attendance, docs]),
              reports(true),
            ]
          : [
              stack([pay(false), docs]),
              stack([reports(false), attendance]),
            ];
      return stack([
        IntrinsicHeight(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            for (final (i, w) in columns.indexed) ...[if (i > 0) SizedBox(width: gap), Expanded(child: w)],
          ]),
        ),
        upload,
      ]);
    });
  }

  Widget _adjTile(AttAdjustment a) {
    final color = a.isOvertime ? attGreen : attRed;
    final meta = [
      AttendanceService.dmy(a.date),
      if (a.shift != null) _shiftName(widget.shifts, a.shift!),
      if (a.createdBy.isNotEmpty) a.createdBy,
    ].join(' • ');
    final (String? stLabel, Color stColor) = a.isPending
        ? ('چاوەڕوانی پەسەندکردن', AppColors.warn)
        : a.isRejected
            ? ('ڕەتکراوە', AppColors.muted)
            : (null, color);
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 10, 6, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.lg)),
          child: Icon(a.isOvertime ? Icons.add_rounded : Icons.remove_rounded, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.workerName,
                maxLines: 1, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.lg)),
            const SizedBox(height: 3),
            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(AppRadius.xl)),
                child: Text(
                    '${a.isOvertime ? 'ئیزافی' : 'لێبڕین'} ${AttendanceService.money(a.amount)}\u00A0د.',
                    style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
              ),
              if (stLabel != null)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(a.isPending ? Icons.schedule_rounded : Icons.block_rounded, size: 14, color: stColor),
                  const SizedBox(width: 4),
                  Text(stLabel, style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: stColor)),
                ]),
              if (a.hasEvidence)
                Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.photo_camera_rounded, size: 14, color: AppColors.muted),
                  SizedBox(width: 4),
                  Text('بەڵگەی هەیە', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
            ]),
            const SizedBox(height: 3),
            Text(meta, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
            if (a.why.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(a.why, style: const TextStyle(fontSize: AppText.sm)),
              ),
            // 📷📍 وێنە و شوێنی بەڵگە
            FineEvidence(photo: a.photo, lat: a.lat, lng: a.lng),
          ]),
        ),
        PopupMenuButton<int>(
          tooltip: 'زیاتر',
          icon: const Icon(Icons.more_vert_rounded),
          onSelected: (v) => v == 0 ? _printAdj(a) : _deleteAdj(a),
          itemBuilder: (_) => [
            PopupMenuItem(
                value: 0,
                child: ListTile(leading: Icon(Icons.picture_as_pdf_rounded), title: Text('بەڵگەنامە (PDF)'))),
            PopupMenuItem(
                value: 1,
                child: ListTile(
                    leading: Icon(Icons.delete_outline_rounded, color: attRed),
                    title: Text('سڕینەوە', style: TextStyle(color: attRed)))),
          ],
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final rows = _rows?.where((r) => _team == null || r.team == _team).toList();
    final adj = _adj.where((a) => _team == null || rows?.any((r) => r.workerId == a.workerId) == true).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
        final side = ProPage.side(c.maxWidth), wide = c.maxWidth >= 760;
        final gap = SizedBox(height: wide ? 16 : 12);
        return ListView(
          padding: EdgeInsets.fromLTRB(side, wide ? 20 : 14, side, 28),
          children: [
            _filters(),
            gap,
            if (_error)
              attErrorView('نەتوانرا بار بکرێت', _load, card: true)
            else if (rows == null)
              const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
            else ...[
              _hero(rows),
              gap,
              _lockCard(),
              gap,
              _files(rows, adj),
              if (rows.isEmpty) ...[
                gap,
                attEmptyView(Icons.bar_chart_rounded, 'هیچ داتایەک بۆ ئەم مانگە نییە', card: true),
              ],
            ],
          ],
        );
      }),
    );
  }
}
