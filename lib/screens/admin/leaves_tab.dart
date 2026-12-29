// lib/screens/admin/leaves_tab.dart
//
// 🏖️ مۆڵەتەکان. داوای کرێکار: چاودێری تیمەکەی ← سەرپەرشتیار.
//   • [checker] = true (چاودێر): داواکارییەکانی تیمەکەی دەنێرێت بۆ سەرپەرشتیار یان ڕەتیان دەکاتەوە.
//   • سەرپەرشتیار: پەسەند/ڕەت دەکاتەوە. مۆڵەتی زیادە لە سنووری مانگ تەنها بە هۆکارەوە.
// مۆڵەتی پەسەندکراو بە هاتوو هەژمار دەکرێت و لە مووچە نابڕدرێت.
// بۆ زیادکردنی مۆڵەت بۆ کەسێک: لیستی ئامادەنەبوون یان پرۆفایلەکەی، «زیادکردنی مۆڵەت».
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/features.dart';
import '../../theme.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import '../../widgets/refresh_bus.dart';

/// تاقیکردنەوە/وێنە: مۆڵەتەکان بێ Supabase
@visibleForTesting
Future<List<Leave>> Function(bool pendingOnly)? debugLeavesLoader;

class LeavesTab extends StatefulWidget {
  const LeavesTab({super.key, required this.teams, required this.shifts, this.onChanged, this.checker = false});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback? onChanged;

  /// چاودێر: تەنها قۆناغی یەکەم (ناردن بۆ سەرپەرشتیار)
  final bool checker;

  @override
  State<LeavesTab> createState() => _LeavesTabState();
}

class _LeavesTabState extends State<LeavesTab> with AutomaticKeepAliveClientMixin, RefreshOn {
  @override
  void onRefreshAll() => _load();

  List<Leave>? _items;
  bool _history = false;

  /// لە مێژوودا: null = هەموو، approved = تەنها پەسەندکراو
  String? _status;

  void _showHistory(String? status) {
    final reload = !_history;
    setState(() {
      _history = true;
      _status = status;
    });
    if (reload) _load();
  }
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
      final dbg = debugLeavesLoader;
      final items = dbg != null ? await dbg(!_history) : await AttendanceService.leaves(pendingOnly: !_history, checker: widget.checker);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ leaves: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  /// ئەم مۆڵەتە لێرە بڕیاری لەسەر دەدرێت؟
  bool _canDecide(Leave l) => widget.checker ? l.status == 'waiting' : l.open;

  Future<void> _decide(Leave l, bool approve) async {
    final forward = widget.checker && approve;
    final needNote = approve && l.extra && !widget.checker;
    final note = await promptText(context,
        title: forward
            ? 'ناردنی مۆڵەتی ${l.workerName} بۆ سەرپەرشتیار'
            : approve
                ? 'پەسەندکردنی مۆڵەتی ${l.workerName}'
                : 'ڕەتکردنەوەی مۆڵەتی ${l.workerName}',
        hint: needNote ? 'هۆکار (پێویستە: مۆڵەتی زیادەیە)' : 'تێبینی (ئارەزوومەندانە)',
        action: forward ? 'ناردن' : approve ? 'پەسەندکردن' : 'ڕەتکردنەوە');
    if (note == null || !mounted) return;
    if (needNote && note.trim().isEmpty) {
      attSnack(context, AttendanceService.message('need_note'), ok: false);
      return;
    }
    try {
      final r = await AttendanceService.reviewLeave(l.id, approve, note: note);
      if (!mounted) return;
      attSnack(
          context,
          r == 'ok'
              ? (forward ? 'نێردرا بۆ سەرپەرشتیار ✅' : approve ? 'پەسەندکرا ✅' : 'ڕەتکرایەوە')
              : AttendanceService.message(r),
          ok: r == 'ok');
      _load();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  Future<void> _cancel(Leave l) async {
    final yes = await attConfirm(context,
        title: 'هەڵوەشاندنەوەی مۆڵەتی ${l.workerName}؟',
        message: 'ئەو ڕۆژانە دەبنەوە ڕۆژی ئاسایی؛ ئەگەر نەهاتبێت، ئامادەنەبوون هەژمار دەکرێت.',
        action: 'هەڵوەشاندنەوە');
    if (!yes) return;
    try {
      await AttendanceService.cancelLeave(l.id);
      if (mounted) attSnack(context, 'مۆڵەتەکە هەڵوەشێنرایەوە');
      _load();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵنەوەشێنرایەوە'), ok: false);
    }
  }

  String _teamName(String key) => widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ?? key;
  String _shiftName(String? key) =>
      key == null ? 'هەموو شەفتەکان' : widget.shifts.where((s) => s.key == key).map((s) => s.name).firstOrNull ?? key;

  static (IconData, Color) _kindLook(String kind) => switch (kind) {
        'sick' => (Icons.medical_services_rounded, AppColors.danger),
        'personal' => (Icons.person_rounded, const Color(0xFF6D4C9F)),
        _ => (Icons.event_note_rounded, AppColors.muted),
      };

  Widget _meta(IconData icon, String text) => Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, size: 15, color: AppColors.muted),
          const SizedBox(width: 6),
          Expanded(child: Text(text, style: const TextStyle(fontSize: AppText.sm))),
        ]),
      );

  Widget _card(Leave l) {
    final (icon, color) = _kindLook(l.kind);
    final pending = _canDecide(l);
    final range = l.days > 1
        ? '${AttendanceService.dmy(l.from)} تا ${AttendanceService.dmy(l.to)}'
        : AttendanceService.dmy(l.from);
    return ProCard(
      padding: EdgeInsets.zero,
      child: Container(
        decoration: BoxDecoration(
          border: BorderDirectional(start: BorderSide(color: pending ? attOrange : color, width: 4)),
        ),
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.lg)),
              child: Icon(icon, color: color),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(l.workerName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
                Text('مۆڵەتی ${l.kindName} • ${_teamName(l.team)}',
                    style: TextStyle(fontSize: AppText.sm, color: color, fontWeight: FontWeight.w700)),
              ]),
            ),
            leaveStatusChip(l.status),
          ]),
          if (l.extra)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(color: attRed.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Row(children: [
                Icon(Icons.warning_amber_rounded, size: 16, color: attRed),
                const SizedBox(width: 6),
                Expanded(
                  child: Text('زیادە لە سنووری مۆڵەتی مانگ: تەنها سەرپەرشتیار، بە هۆکارەوە',
                      style: TextStyle(fontSize: AppText.sm, color: attRed, fontWeight: FontWeight.w700)),
                ),
              ]),
            ),
          const SizedBox(height: 10),
          // ماوەی مۆڵەت: ژمارەی ڕۆژ بە گەورەیی
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: AppColors.brand.withValues(alpha: 0.05), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Row(children: [
              Icon(Icons.date_range_rounded, size: 18, color: AppColors.brand),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(range, style: const TextStyle(fontWeight: FontWeight.w800)),
                  Text(_shiftName(l.shift), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                ]),
              ),
              Text('${l.days}', style: TextStyle(fontSize: AppText.h2, fontWeight: FontWeight.w900, color: AppColors.brand)),
              const SizedBox(width: 4),
              Text('ڕۆژ', style: TextStyle(fontSize: AppText.sm, color: AppColors.brand, fontWeight: FontWeight.w700)),
            ]),
          ),
          if (l.note.isNotEmpty) _meta(Icons.notes_rounded, 'هۆکار: ${l.note}'),
          _meta(Icons.person_outline_rounded,
              'داواکار: ${l.requestedByName}${l.createdAt == null ? '' : ' • ${AttendanceService.dmy(l.createdAt!)}'}'),
          if (l.checkedBy.isNotEmpty)
            _meta(Icons.how_to_reg_rounded,
                'چاودێر: ${l.checkedBy} ناردی بۆ سەرپەرشتیار${l.checkNote.isEmpty ? '' : ' • ${l.checkNote}'}'),
          if (l.reviewedBy.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8),
              padding: const EdgeInsets.all(8),
              width: double.infinity,
              decoration: BoxDecoration(color: AppColors.wash, borderRadius: BorderRadius.circular(AppRadius.md)),
              child: Text('بڕیاری ${l.reviewedBy}${l.reviewNote.isEmpty ? '' : ': ${l.reviewNote}'}',
                  style: const TextStyle(fontSize: AppText.sm)),
            ),
          if (pending || (l.status == 'approved' && !widget.checker)) ...[
            const SizedBox(height: 10),
            Row(children: [
              if (l.status == 'approved' && !widget.checker)
                OutlinedButton.icon(
                  onPressed: () => _cancel(l),
                  icon: const Icon(Icons.undo_rounded, size: 18),
                  label: const Text('هەڵوەشاندنەوە'),
                ),
              if (pending) ...[
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(backgroundColor: AppColors.fill(attGreen)),
                    onPressed: () => _decide(l, true),
                    icon: Icon(widget.checker ? Icons.send_rounded : Icons.check_rounded, size: 18),
                    label: Text(widget.checker ? 'ناردن بۆ سەرپەرشتیار' : 'پەسەندکردن'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                        foregroundColor: attRed, side: BorderSide(color: attRed.withValues(alpha: 0.5))),
                    onPressed: () => _decide(l, false),
                    icon: const Icon(Icons.close_rounded, size: 18),
                    label: const Text('ڕەتکردنەوە'),
                  ),
                ),
              ],
            ]),
          ],
        ]),
      ),
    );
  }

  Widget _groupTitle(String text, Color color) => Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Text(text, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color)),
      );

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    final pending = items?.where(_canDecide).toList() ?? const <Leave>[];
    final done = items?.where((l) => !_canDecide(l)).toList() ?? const <Leave>[];
    final shown = _status == null ? done : done.where((l) => l.status == _status).toList();
    return RefreshIndicator(
      onRefresh: _load,
      child: LayoutBuilder(builder: (context, c) {
          final side = ProPage.side(c.maxWidth), wide = c.maxWidth >= 760;
          final gap = SizedBox(width: wide ? 16 : 8);
          return ListView(
            padding: EdgeInsets.fromLTRB(side, wide ? 20 : 10, side, 24),
            children: [
              // 🔢 کورتە و فلتەر: چاوەڕوان / پەسەندکراو / ڕەتکراو
              Row(children: [
                Expanded(
                  child: AttKpiTile(
                    key: const ValueKey('leaves-pending'),
                    icon: Icons.hourglass_top_rounded,
                    label: 'چاوەڕوان',
                    count: items == null ? null : pending.length,
                    color: attOrange,
                    selected: !_history,
                    onTap: () {
                      setState(() {
                        _history = false;
                        _status = null;
                      });
                      _load();
                    },
                  ),
                ),
                gap,
                Expanded(
                  child: AttKpiTile(
                    key: const ValueKey('leaves-approved'),
                    icon: Icons.check_circle_rounded,
                    label: 'پەسەندکراو',
                    count: _history && items != null ? done.where((l) => l.status == 'approved').length : null,
                    color: AppColors.present,
                    selected: _history && _status == 'approved',
                    onTap: () => _showHistory('approved'),
                  ),
                ),
                gap,
                Expanded(
                  child: AttKpiTile(
                    key: const ValueKey('leaves-history'),
                    icon: Icons.history_rounded,
                    label: 'هەموو',
                    count: _history && items != null ? items.length : null,
                    color: AppColors.brand,
                    selected: _history && _status == null,
                    onTap: () => _showHistory(null),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'ڕوونکردنەوە',
                  icon: Icon(Icons.info_outline_rounded, color: AppColors.brand),
                  onPressed: () => attShowInfo(
                    context,
                    'مۆڵەت',
                    widget.checker
                        ? 'داوای مۆڵەتی کرێکارانی تیمەکەت سەرەتا دێت بۆ تۆ. ئەگەر هۆکارەکەی ڕاست بوو، بینێرە بۆ سەرپەرشتیار؛ '
                            'ئەو بڕیاری کۆتایی دەدات.\n\n'
                            'مۆڵەتی پەسەندکراو بە هاتوو هەژمار دەکرێت و لە مووچە نابڕدرێت.'
                        : 'مۆڵەتی پەسەندکراو بە هاتوو هەژمار دەکرێت و لە مووچە نابڕدرێت.\n\n'
                            'هەر کەسێک لە مانگێکدا ${FeatureService.current.value.leaveMonthly} مۆڵەتی هەیە. '
                            'زیاتر لەوە تەنها تۆ پەسەندی دەکەیت و دەبێت هۆکارەکەی بنووسیت.\n\n'
                            'بۆ دانی مۆڵەت بە کەسێک: لە لیستی ئامادەنەبوون دەست لە ناوەکەی بدە، پاشان «زیادکردنی مۆڵەت».',
                  ),
                ),
              ]),
              SizedBox(height: wide ? 14 : 12),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load, card: true)
              else if (items == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (items.isEmpty)
                attEmptyView(Icons.event_available_rounded,
                    _history ? 'هیچ مۆڵەتێک تۆمار نەکراوە' : 'هیچ داوای مۆڵەتێکی چاوەڕوان نییە',
                    hint: 'بۆ دانی مۆڵەت: لە لیستی ئامادەنەبوون دەست لە ناوی کەسەکە بدە، پاشان «زیادکردنی مۆڵەت».',
                    card: true)
              else ...[
                if (pending.isNotEmpty && _status == null) ...[
                  _groupTitle('چاوەڕوانی بڕیار (${pending.length})', attOrange),
                  attCardGrid([for (final l in pending) _card(l)], gap: wide ? 12 : 10, even: true),
                ],
                if (shown.isNotEmpty) ...[
                  _groupTitle('بڕیار دراوە (${shown.length})', AppColors.muted),
                  attCardGrid([for (final l in shown) _card(l)], gap: wide ? 12 : 10, even: true),
                ],
              ],
            ],
          );
        }),
    );
  }
}
