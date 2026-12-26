// lib/screens/admin/staff_import_screen.dart
//
// 👥 نوێکردنەوەی لیستی کارمەندان بە Excel: دابەزاندن ← گۆڕین ← هەڵبژاردن ← پشکنین ← تۆمارکردن.
// پێش تۆمارکردن هەموو گۆڕانکارییەک پیشان دەدرێت؛ ئەگەر یەک هەڵە هەبێت هیچ تۆمار ناکرێت.
import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show Uint8List;
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/file_export.dart';
import '../../services/staff_import.dart';
import '../../services/xlsx_reader.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';

class StaffImportScreen extends StatefulWidget {
  const StaffImportScreen({super.key, required this.teams, required this.shifts, this.workersLoader, this.picker});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە
  final Future<List<AttWorker>> Function()? workersLoader;
  final Future<(String, Uint8List)?> Function()? picker;

  @override
  State<StaffImportScreen> createState() => _StaffImportScreenState();
}

class _StaffImportScreenState extends State<StaffImportScreen> {
  StaffPlan? _plan;
  String? _file, _error;
  bool _busy = false;

  Future<List<AttWorker>> _workers() =>
      (widget.workersLoader ?? () => AttendanceService.workers(includeInactive: true))();

  Future<void> _download() async {
    setState(() => _busy = true);
    try {
      final bytes = buildStaffUpdateXlsx(workers: await _workers(), teams: widget.teams, shifts: widget.shifts);
      final now = DateTime.now();
      final path = await exportFile(bytes, 'نوێکردنەوەی_کارمەندان_${now.year}-${now.month}-${now.day}.xlsx',
          subject: 'لیستی کارمەندان بۆ نوێکردنەوە');
      if (mounted && path != null) attSnack(context, 'پاشەکەوت کرا: $path');
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'دانەبەزی'), ok: false);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<(String, Uint8List)?> _openFile() async {
    final f = await openFile(acceptedTypeGroups: const [
      XTypeGroup(
        label: 'Excel',
        extensions: ['xlsx'],
        uniformTypeIdentifiers: ['org.openxmlformats.spreadsheetml.sheet'],
        mimeTypes: ['application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'],
      ),
    ]);
    return f == null ? null : (f.name, await f.readAsBytes());
  }

  Future<void> _pick() async {
    final got = await (widget.picker ?? _openFile)();
    if (got == null || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
      _plan = null;
      _file = got.$1;
    });
    try {
      final plan = planStaffUpdate(got.$2, workers: await _workers(), teams: widget.teams, shifts: widget.shifts);
      if (mounted) setState(() => _plan = plan);
    } on XlsxFormatException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) setState(() => _error = friendlyError(e, 'فایلەکە نەخوێندرایەوە'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _apply() async {
    final plan = _plan!;
    final off = plan.of(StaffChangeKind.deactivated).length;
    if (!await attConfirm(context,
        title: 'تۆمارکردنی ${plan.changes.length} گۆڕانکاری؟',
        message: [
          if (plan.of(StaffChangeKind.added).isNotEmpty) '${plan.of(StaffChangeKind.added).length} کارمەندی نوێ زیاد دەبێت.',
          if (plan.of(StaffChangeKind.changed).isNotEmpty) '${plan.of(StaffChangeKind.changed).length} کەس دەگۆڕدرێت.',
          if (off > 0) '$off کەس ناچالاک دەبێت و لە لیستی ئامادەبوون لادەبرێت.',
          if (plan.of(StaffChangeKind.reactivated).isNotEmpty) '${plan.of(StaffChangeKind.reactivated).length} کەس دەگەڕێتەوە.',
        ].join('\n'),
        action: 'تۆمارکردن')) {
      return;
    }
    setState(() => _busy = true);
    try {
      final (added, changed) = await StaffImport.apply(plan);
      if (!mounted) return;
      attSnack(context, 'تۆمار کرا ✅ $added نوێ، $changed گۆڕاو');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = 'هیچ شتێک تۆمار نەکرا: ${friendlyError(e, 'سێرڤەر ڕەتی کردەوە')}';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final plan = _plan;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(title: const Text('نوێکردنەوەی کارمەندان بە Excel', style: TextStyle(fontWeight: FontWeight.w900))),
        bottomNavigationBar: plan == null || plan.changes.isEmpty
            ? null
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    key: const Key('staff-apply'),
                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                    onPressed: _busy || !plan.ok ? null : _apply,
                    icon: const Icon(Icons.check_circle_rounded),
                    label: Text(plan.ok ? 'تۆمارکردنی ${plan.changes.length} گۆڕانکاری' : 'سەرەتا هەڵەکان لە فایلەکەدا چاک بکە',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                  ),
                ),
              ),
        body: ProPage(maxWidth: ProWidth.form, children: [
          _steps(),
          if (_busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (_error != null) ...[
            const SizedBox(height: 12),
            ProHint(_error!, icon: Icons.error_outline_rounded, color: attRed),
          ],
          if (plan != null && !_busy) ..._result(plan),
        ]),
      ),
    );
  }

  Widget _steps() => ProPanel(title: 'چۆن؟', icon: Icons.checklist_rounded, children: [
        ProLinkTile(
          key: const Key('staff-download'),
          icon: Icons.download_rounded,
          title: '١. لیستی ئێستا دابەزێنە',
          subtitle: 'هەر کەسێک ژمارەی خۆی هەیە؛ ئەو ستوونە مەگۆڕە',
          onTap: _busy ? null : _download,
        ),
        const ProLinkTile(
          icon: Icons.edit_note_rounded,
          title: '٢. لە Excel بیگۆڕە',
          subtitle: 'کارمەندی نوێ: ڕیزێکی نوێ بێ ژمارە • وازی هێناوە: دۆخ «ناچالاک» • مووچەی بەتاڵ: ئەو شەفتەی نییە',
        ),
        ProLinkTile(
          key: const Key('staff-pick'),
          icon: Icons.upload_file_rounded,
          title: '٣. فایلە گۆڕدراوەکە هەڵبژێرە',
          subtitle: _file ?? 'پێش تۆمارکردن هەموو گۆڕانکارییەک پیشانت دەدرێت',
          onTap: _busy ? null : _pick,
        ),
      ]);

  List<Widget> _result(StaffPlan p) {
    final added = p.of(StaffChangeKind.added).toList(),
        changed = p.of(StaffChangeKind.changed).toList(),
        off = p.of(StaffChangeKind.deactivated).toList(),
        back = p.of(StaffChangeKind.reactivated).toList();
    return [
      const SizedBox(height: 14),
      ProGrid(minWidth: 150, maxCols: 4, minCols: 2, children: [
        ProStat(icon: Icons.person_add_alt_1_rounded, label: 'نوێ', value: '${added.length}', color: attGreen, quiet: added.isEmpty),
        ProStat(icon: Icons.edit_rounded, label: 'دەگۆڕدرێن', value: '${changed.length + back.length}', color: attBlue,
            quiet: changed.isEmpty && back.isEmpty),
        ProStat(icon: Icons.person_off_rounded, label: 'ناچالاک دەبن', value: '${off.length}', color: attOrange, quiet: off.isEmpty),
        ProStat(icon: Icons.error_rounded, label: 'هەڵە', value: '${p.errors.length}', color: attRed, quiet: p.ok),
      ]),
      if (p.same > 0 || p.missing > 0) ...[
      const SizedBox(height: 8),
      Text(
        [
          if (p.same > 0) '${p.same} کەس وەک خۆیان ماونەتەوە',
          if (p.missing > 0) '${p.missing} کەسی چالاک لە فایلەکەدا نین و دەستیان لێ نادرێت',
        ].join(' • '),
        style: TextStyle(fontSize: AppText.sm, color: AppColors.muted, fontWeight: FontWeight.w700),
      ),
      ],
      if (p.errors.isNotEmpty) ...[
        const SizedBox(height: 14),
        ProPanel(
          key: const Key('staff-errors'),
          title: 'هەڵەکان (هیچ شتێک تۆمار ناکرێت تا چاک دەکرێن)',
          icon: Icons.error_rounded,
          color: attRed,
          count: p.errors.length,
          children: [
            for (final (line, msg) in p.errors)
              ProLinkTile(icon: Icons.table_rows_rounded, color: attRed, title: 'ڕیزی $line', subtitle: msg),
          ],
        ),
      ],
      if (p.ok && p.changes.isEmpty) ...[
        const SizedBox(height: 14),
        const ProHint('هیچ گۆڕانکارییەک نییە: فایلەکە ڕێک وەک سیستەمە.', icon: Icons.check_circle_rounded),
      ],
      for (final (title, icon, color, list) in [
        ('کارمەندی نوێ', Icons.person_add_alt_1_rounded, attGreen, added),
        ('دەگۆڕدرێن', Icons.edit_rounded, attBlue, changed),
        ('دەگەڕێنەوە', Icons.restore_rounded, attBlue, back),
        ('ناچالاک دەبن', Icons.person_off_rounded, attOrange, off),
      ])
        if (list.isNotEmpty) ...[
          const SizedBox(height: 14),
          ProPanel(title: title, icon: icon, color: color, count: list.length, children: [
            for (final c in list)
              ProLinkTile(
                key: ValueKey('staff-change-${c.row.line}'),
                icon: icon,
                color: color,
                title: c.row.name,
                subtitle: c.kind == StaffChangeKind.added
                    ? [
                        jobNames[c.row.job] ?? c.row.job,
                        widget.teams.where((t) => t.key == c.row.team).firstOrNull?.name ?? c.row.team,
                        for (final MapEntry(key: k, value: (n, cur)) in c.row.shifts.entries)
                          '${widget.shifts.where((s) => s.key == k).firstOrNull?.name ?? k}: '
                              '${AttendanceService.money(n)}${cur == 'USD' ? ' \$' : ''}',
                      ].join(' • ')
                    : c.what.isEmpty
                        ? 'ڕیزی ${c.row.line}'
                        : c.what.join('\n'),
              ),
          ]),
        ],
    ];
  }
}
