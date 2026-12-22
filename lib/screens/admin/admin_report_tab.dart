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

class _ReportTab extends StatefulWidget {
  const _ReportTab({required this.teams, required this.shifts});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  @override
  State<_ReportTab> createState() => _ReportTabState();
}

class _ReportTabState extends State<_ReportTab> with AutomaticKeepAliveClientMixin {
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

  Future<void> _load() async {
    setState(() {
      _error = false;
      _rows = null;
    });
    try {
      final dbg = debugReportLoader;
      final r = dbg != null
          ? <Object>[await dbg(_month), debugReportAdjustments, <ClosedMonth>[]]
          : await Future.wait<Object>([
              AttendanceService.monthReport(_month),
              AttendanceService.adjustments(_month),
              MonthLock.list().catchError((Object _) => <ClosedMonth>[]),
            ]);
      if (!mounted) return;
      setState(() {
        _rows = r[0] as List<AttReportRow>;
        _adj = r[1] as List<AttAdjustment>;
        _closed = (r[2] as List<ClosedMonth>)
            .where((c) => c.month.year == _month.year && c.month.month == _month.month)
            .firstOrNull;
      });
    } catch (e) {
      debugPrint('⚠️ att report: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _toggleLock() async {
    final ym = '${_month.month}/${_month.year}';
    final closing = _closed == null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AttAlert(
        icon: Icon(closing ? Icons.lock_rounded : Icons.lock_open_rounded, size: 36),
        title: Text(closing ? 'داخستنی مانگی $ym' : 'کردنەوەی مانگی $ym'),
        content: Text(closing
            ? 'دوای داخستن هیچ کەسێک (تەنانەت سەرپەرشتیاریش) ناتوانێت ئامادەنەبوون، لێبڕین، ئیزافی، مۆڵەت یان گواستنەوەی ئەم مانگە بگۆڕێت.\n\n'
                'لیستی مووچەکە وەک ئێستا هەڵدەگیرێت و Excelـەکەی هەمیشە هەمان دەبێت، تەنانەت ئەگەر دواتر مووچەی کەسێک بگۆڕیت.\n\n'
                'دوای داخستن، دانی مووچە بە سکانی QR کارا دەبێت.'
            : 'ئەگەر بیکەیتەوە گۆڕانکاری دەکرێت و لیستی مووچە دووبارە دەژمێردرێتەوە (بە مووچەی ئێستا). '
                'ئەمە لە تۆماری گۆڕانکارییەکان دەنووسرێت.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('نەخێر')),
          FilledButton(
            style: closing ? null : FilledButton.styleFrom(backgroundColor: AppColors.fill(attRed)),
            onPressed: () => Navigator.pop(c, true),
            child: Text(closing ? 'دایبخە' : 'بیکەرەوە'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _locking = true);
    try {
      final r = closing ? await MonthLock.close(_month) : await MonthLock.reopen(_month);
      if (!mounted) return;
      attSnack(
          context,
          switch (r) {
            'ok' => closing ? 'مانگی $ym داخرا 🔒' : 'مانگی $ym کرایەوە',
            'future' => 'مانگی داهاتوو داناخرێت',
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

  Widget _lockCard() {
    final c = _closed;
    final now = DateTime.now();
    final future = DateTime(_month.year, _month.month).isAfter(DateTime(now.year, now.month));
    if (future) return const SizedBox.shrink();
    final open = c == null;
    // مانگی ئێستا: تا کۆتایی نەیەت داناخرێت (دانی مووچە بە QR ـیش دوای داخستن کارا دەبێت)
    final running = open && _month.year == now.year && _month.month == now.month;
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: open ? AppColors.surface : AppColors.asphalt,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: open ? AppColors.line : AppColors.asphalt),
      ),
      child: Row(children: [
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: open ? AppColors.muted.withValues(alpha: 0.10) : const Color(0x26FFFFFF),
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
          child: Icon(open ? Icons.lock_open_rounded : Icons.lock_rounded,
              size: 21, color: open ? AppColors.muted : AppColors.hiVisText),
        ),
        const SizedBox(width: 10),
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: AppText.sm, color: open ? AppColors.muted : const Color(0xB3FFFFFF)),
            ),
          ]),
        ),
        const SizedBox(width: 8),
        if (_locking)
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
        else if (running)
          Tooltip(
            message: 'مانگ هێشتا تەواو نەبووە',
            child: Icon(Icons.hourglass_top_rounded, color: AppColors.muted),
          )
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

  /// خشتەی ئامادەنەبوونی هەموو کرێکاران (A4 ی ئاسۆیی، ڕەنگاوڕەنگ) — هەر شەفتێک فایلێکی جیا
  Future<void> _exportGrid() async {
    // کام شەفت؟
    String? shift = widget.shifts.length == 1 ? widget.shifts.first.key : null;
    if (shift == null) {
      shift = await attPickSheet<String>(context,
          title: 'کام شەفت؟', icon: Icons.schedule_rounded, options: [for (final s in widget.shifts) (s.key, s.name, null)]);
      if (shift == null) return;
    }
    setState(() => _pdf = true);
    try {
      final rows = (await AttendanceService.monthGrid(_month, team: _team)).where((r) => r.shift == shift).toList();
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کرێکارێک لەم شەفتەدا نییە', ok: false);
        return;
      }
      final team = _team == null ? 'هەموو تیمەکان' : _teamName(widget.teams, _team!);
      await AttendancePdfService.shareMonthGrid(
        month: _month,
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

  /// 💰 لیستی مووچەی Excel (هەمان شێوەی لیستی کۆمپانیا) — هەموو تیمەکان پێکەوە
  Future<void> _exportPayslips() async {
    setState(() => _pdf = true);
    try {
      final rows = (await AttendanceService.payroll(_month)).where((r) => _team == null || r.team == _team).toList();
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      final saved = await PayslipPdf.share(rows, _month,
          teamName: (k) => _teamName(widget.teams, k), shiftName: (k) => _shiftName(widget.shifts, k));
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ payslips: $e');
      if (mounted) attSnack(context, friendlyError(e, 'PDF دروست نەکرا'), ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  Future<void> _exportPayroll() async {
    setState(() => _pdf = true);
    try {
      final rows = await AttendanceService.payroll(_month);
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک لەم مانگەدا نییە', ok: false);
        return;
      }
      final paid = await PayoutService.paidIds(_month);
      final saved = await PayrollExcel.share(rows, _month,
          shiftName: (k) => _shiftName(widget.shifts, k), paid: paid);
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
    } catch (e) {
      debugPrint('⚠️ payroll excel: $e');
      if (mounted) attSnack(context, 'Excel دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  /// 📋 لیستی ئامادەبوونی مانگ (Excel) — هەمان شێوەی لیستی چاودێرەکان؛ هەر تیمێک پەڕەیەک
  Future<void> _exportAttendanceSheet() async {
    setState(() => _pdf = true);
    try {
      final rows = await AttendanceService.monthGrid(_month, team: _team, supervisors: true);
      if (rows.isEmpty) {
        if (mounted) attSnack(context, 'هیچ کەسێک نییە', ok: false);
        return;
      }
      final saved = await AttendanceSheetExcel.share(
        month: _month,
        rows: rows,
        teamName: (k) => _teamName(widget.teams, k),
        shiftName: (k) => _shiftName(widget.shifts, k),
        shiftOrder: [for (final s in widget.shifts) s.key],
        teamOrder: [for (final t in widget.teams) t.key],
        fileSuffix: _team ?? 'all',
      );
      if (saved != null && mounted) attSnack(context, 'پاشەکەوت کرا لە Downloads: $saved');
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
              appBar: AppBar(
                title: Text('لێبڕین و ئیزافییەکان • ${_month.month}/${_month.year}',
                    style: const TextStyle(fontWeight: FontWeight.w900)),
              ),
              body: adj.isEmpty
                  ? attEmptyView(Icons.check_circle_outline_rounded, 'هیچ لێبڕین یان ئیزافییەک نییە')
                  : ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 24), children: [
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

  Widget _adjGrid(List<AttAdjustment> adj) =>
LayoutBuilder(builder: (context, c) {
                final cols = c.maxWidth >= 1050 ? 3 : c.maxWidth >= 680 ? 2 : 1;
                if (cols == 1) {
                  return Card(
                    margin: EdgeInsets.zero,
                    clipBehavior: Clip.antiAlias,
                    child: Column(children: [
                      for (final (i, a) in adj.indexed) ...[
                        if (i > 0) const Divider(height: 1, indent: 72),
                        _adjTile(a),
                      ],
                    ]),
                  );
                }
                const gap = 12.0;
                final w = (c.maxWidth - gap * (cols - 1)) / cols;
                return Wrap(spacing: gap, runSpacing: gap, children: [
                  for (final a in adj)
                    SizedBox(
                      key: ValueKey('adj-card-${a.id}'),
                      width: w,
                      child: Card(margin: EdgeInsets.zero, clipBehavior: Clip.antiAlias, child: _adjTile(a)),
                    ),
                ]);
              });

  Widget _fileTile(String key, IconData icon, Color color, String title, String sub, VoidCallback? onTap,
          {bool busy = false, IconData trailing = Icons.download_rounded, String? badge}) =>
      InkWell(
        key: Key('report-tile-$key'),
        onTap: onTap,
        child: Opacity(
          opacity: onTap == null && !busy ? 0.45 : 1,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.md)),
                child: busy
                    ? Padding(padding: const EdgeInsets.all(11), child: CircularProgressIndicator(strokeWidth: 2, color: color))
                    : Icon(icon, color: color, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: AppText.md)),
                  Text(sub,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: AppText.xs, color: AppColors.muted, fontWeight: FontWeight.w600)),
                ]),
              ),
              if (badge != null) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                  decoration: BoxDecoration(
                    color: (badge == 'PDF' ? AppColors.danger : const Color(0xFF1D6F42)).withValues(alpha: .10),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(badge,
                      style: TextStyle(
                        fontSize: AppText.xs,
                        fontWeight: FontWeight.w800,
                        color: badge == 'PDF' ? AppColors.danger : AppColors.fg(Color(0xFF1D6F42)),
                      )),
                ),
              ],
              const SizedBox(width: 6),
              Icon(trailing, size: 20, color: AppColors.muted),
            ]),
          ),
        ),
      );

  /// گرووپێکی فایل: کارتی سپی بە ناونیشان و دێڕەکان
  Widget _fileGroup(IconData icon, String title, List<Widget> rows) => Container(
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(AppRadius.lg),
          border: Border.all(color: AppColors.line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Material(
          type: MaterialType.transparency,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 4),
              child: Row(children: [
                Icon(icon, size: 17, color: AppColors.brand),
                const SizedBox(width: 6),
                Text(title, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.md, color: AppColors.brand)),
              ]),
            ),
            for (final (i, r) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 64, endIndent: 12),
              r,
            ],
            const SizedBox(height: 4),
          ]),
        ),
      );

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
    num sum(num Function(AttReportRow) f) => rows == null ? 0 : rows.fold<num>(0, (a, r) => a + f(r));
    final ym = '${_month.month}/${_month.year}';

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(AppRadius.lg),
              border: Border.all(color: AppColors.line),
            ),
            child: Row(children: [
              IconButton(tooltip: 'پێشوو', onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_left_rounded)),
              Expanded(
                child: Center(
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(_closed == null ? Icons.calendar_month_rounded : Icons.lock_rounded,
                        size: 18, color: _closed == null ? AppColors.brand : AppColors.deepText),
                    const SizedBox(width: 6),
                    Text('مانگی $ym', style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900)),
                  ]),
                ),
              ),
              IconButton(tooltip: 'دواتر', onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_right_rounded)),
            ]),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 42,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final (k, n) in [(null, 'هەموو تیمەکان'), for (final t in widget.teams) (t.key, t.name)])
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: ChoiceChip(
                    label: Text(n),
                    selected: _team == k,
                    onSelected: (_) => setState(() => _team = k),
                  ),
                ),
            ]),
          ),
          const SizedBox(height: 10),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (rows == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else ...[
            // 💵 کورتەی مانگ: کۆی پارەی دەدرێت بە گەورەیی، وردەکارییەکان لە خوارەوە
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(AppRadius.xl),
                gradient: const LinearGradient(
                  begin: AlignmentDirectional.topStart,
                  end: AlignmentDirectional.bottomEnd,
                  colors: [Color(0xFF06221A), Color(0xFF0B3326), Color(0xFF1A6046)],
                ),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('کۆی پارەی دەدرێت', style: TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.md)),
                Text('${AttendanceService.money(sum((r) => r.net))}\u00A0د.',
                    style: TextStyle(
                        fontFamily: AppTheme.display, color: Colors.white, fontSize: 30, fontWeight: FontWeight.w800, height: 1.3)),
                Text('${{for (final r in rows) r.workerId}.length} کرێکار • مووچەی ڕۆژێک = مووچەی مانگانە ÷ ٣٠',
                    style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: AppText.sm)),
                const SizedBox(height: 14),
                LayoutBuilder(builder: (ctx, bc) {
                  final cols = bc.maxWidth >= 520 ? 4 : 2;
                  final w = (bc.maxWidth - (cols - 1) * 8) / cols;
                  return Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (label, value, minus, icon) in [
                      ('کۆی مووچە', sum((r) => r.salary), false, Icons.account_balance_wallet_rounded),
                      ('ئامادەنەبوون', sum((r) => r.absenceDeduction), true, Icons.event_busy_rounded),
                      ('لێبڕین', sum((r) => r.deductions), true, Icons.remove_circle_outline_rounded),
                      ('ئیزافی', sum((r) => r.overtime), false, Icons.add_circle_outline_rounded),
                    ])
                      Container(
                        width: w,
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        decoration: BoxDecoration(
                          color: const Color(0x1AFFFFFF),
                          borderRadius: BorderRadius.circular(AppRadius.lg),
                          border: Border.all(color: const Color(0x29FFFFFF)),
                        ),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Icon(icon, size: 15, color: minus && value > 0 ? const Color(0xFFFFB4A8) : AppColors.hiVis),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(color: Color(0xCCFFFFFF), fontSize: AppText.sm)),
                            ),
                          ]),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              '${minus && value > 0 ? '−' : ''}${AttendanceService.money(value)}',
                              textDirection: TextDirection.ltr,
                              style: TextStyle(
                                color: minus && value > 0 ? const Color(0xFFFFB4A8) : Colors.white,
                                fontWeight: FontWeight.w900,
                                fontSize: AppText.xl,
                              ),
                            ),
                          ),
                        ]),
                      ),
                  ]);
                }),
              ]),
            ),
            const SizedBox(height: 10),
            _lockCard(),
            const SizedBox(height: 14),
            // 📁 فایل و ڕاپۆرتەکان: سێ گرووپ (مووچە، ئامادەبوون، پەڕەکان)
            LayoutBuilder(builder: (context, c) {
              final cols = c.maxWidth >= 1050 ? 3 : c.maxWidth >= 700 ? 2 : 1;
              const gap = 12.0;
              final w = (c.maxWidth - gap * (cols - 1)) / cols;
              final pending = adj.where((a) => a.isPending).length;
              final groups = <Widget>[
                _fileGroup(Icons.payments_rounded, 'مووچە', [
                  _fileTile('payroll', Icons.table_view_rounded, const Color(0xFF1D6F42), 'لیستی مووچەی مانگ',
                      'شێوەی لیستی کۆمپانیا • ✓ بۆ وەرگرتووەکان', _pdf ? null : _exportPayroll,
                      badge: 'Excel'),
                  _fileTile('payout', Icons.qr_code_scanner_rounded, const Color(0xFF0F3B2A), 'دانی مووچە بە QR',
                      'سکانی باج • ئاگادارکردنەوەی کارمەند',
                      () => Navigator.of(context).push(
                          MaterialPageRoute(builder: (_) => PayoutScreen(month: _month, admin: true)))),
                  _fileTile(
                      'payslips',
                      Icons.receipt_long_rounded,
                      AppColors.brandDeep,
                      _team == null ? 'پسوولەی مووچەی هەمووان' : 'پسوولەی مووچەی ئەم تیمە',
                      'یەکێک بۆ هەر کرێکارێک',
                      _pdf ? null : _exportPayslips,
                      badge: 'PDF'),
                  _fileTile('pdf', Icons.picture_as_pdf_rounded, attBlue, 'ڕاپۆرتی مووچە', 'کورتەی هەمووان',
                      rows.isEmpty || _pdf ? null : () => _exportPdf(rows),
                      busy: _pdf, badge: 'PDF'),
                  _fileTile('compare', Icons.compare_arrows_rounded, const Color(0xFF6A5ACD), 'بەراوردی مووچە',
                      'Excel ـی خۆتان لەگەڵ سیستەم • هیچ ناگۆڕێت', _comparePayroll,
                      trailing: Icons.upload_rounded),
                  _fileTile('import', Icons.upload_file_rounded, const Color(0xFF1D6F42), 'زیادکردنی لیستی مووچە',
                      'Excel ـی کۆمپانیا • مانگ دادەخات', _importPayroll,
                      trailing: Icons.upload_rounded),
                ]),
                _fileGroup(Icons.fact_check_rounded, 'ئامادەبوون', [
                  _fileTile(
                      'sheet',
                      Icons.fact_check_rounded,
                      const Color(0xFF2F5597),
                      _team == null ? 'لیستی ئامادەبوونی مانگ' : 'لیستی ئامادەبوونی ئەم تیمە',
                      'ڕۆژ بە ڕۆژ',
                      _pdf ? null : _exportAttendanceSheet,
                      badge: 'Excel'),
                  _fileTile('grid', Icons.grid_on_rounded, attGreen, 'خشتەی ئامادەنەبوون', 'ڕەنگاوڕەنگ، بۆ چاپ',
                      _pdf ? null : _exportGrid,
                      badge: 'PDF'),
                ]),
                _fileGroup(Icons.folder_open_rounded, 'پەڕەکان', [
                  if (adj.isNotEmpty)
                    _fileTile('adj', Icons.gavel_rounded, attRed, 'لێبڕین و ئیزافییەکان',
                        '${adj.length} تۆمار${pending > 0 ? ' • $pending چاوەڕوان' : ''}', _openAdjPage,
                        trailing: Icons.chevron_right_rounded),
                  _fileTile('attendance-report', Icons.how_to_reg_rounded, attGreen, 'ڕاپۆرتی ئامادەبوون',
                      'ڕێژە، غیاب و مۆڵەت بە چارت', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => AttendanceReportScreen(initial: ReportRange.of(ReportSpan.month, _month))));
                  }, trailing: Icons.chevron_right_rounded),
                  _fileTile('adjust-report', Icons.gavel_rounded, attRed, 'ڕاپۆرتی لێبڕین و ئیزافی',
                      'هۆکار، بڕ و کێ داویەتی', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => AdjustReportScreen(initial: ReportRange.of(ReportSpan.month, _month))));
                  }, trailing: Icons.chevron_right_rounded),
                  _fileTile('supervisors', Icons.assignment_ind_rounded, AppColors.brandDeep, 'ڕاپۆرتی چاودێران',
                      'ناردنی لیست، ئامادەنەبوون و لێبڕین', () {
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => SupervisorReportScreen(initialMonth: _month)));
                  }, trailing: Icons.chevron_right_rounded),
                  _fileTile('docs', Icons.folder_copy_rounded, attBlue, 'بەڵگەنامەی کارمەندان',
                      'کارتی نیشتمانی، دەنگدان… بە کۆمەڵ', () => runBulkDocsPdf(context, widget.teams), badge: 'PDF'),
                  _fileTile('expiry', Icons.event_busy_rounded, attOrange, 'بەسەرچوونی بەڵگەنامە',
                      'ئەوانەی بەسەرچوون یان نزیکن', () {
                    Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ExpiringDocsScreen(teams: widget.teams, shifts: widget.shifts)));
                  }, trailing: Icons.chevron_right_rounded),
                ]),
              ];
              return Wrap(spacing: gap, runSpacing: gap, children: [
                for (final g in groups) SizedBox(width: w, child: g),
              ]);
            }),
            const SizedBox(height: 8),
            if (rows.isEmpty) attEmptyView(Icons.bar_chart_rounded, 'هیچ داتایەک بۆ ئەم مانگە نییە'),
          ],
        ],
      ),
    );
  }
}
