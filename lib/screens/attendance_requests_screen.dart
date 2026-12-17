// lib/screens/attendance_requests_screen.dart
//
// 📝 چاودێر: داواکاری زیادکردنی کرێکاری نوێ و بینینی دۆخی داواکارییەکانی
// (زیادکردن/لابردن). ئەدمین پەسەندیان دەکات.

import 'package:flutter/material.dart';

import '../services/attendance_service.dart';
import '../theme.dart';
import 'attendance_widgets.dart';
import '../widgets/app_sheet.dart';

class AttendanceRequestsScreen extends StatefulWidget {
  const AttendanceRequestsScreen({super.key, required this.team, required this.shifts, this.loader});

  /// بۆ تاقیکردنەوە
  final Future<List<AttRequest>> Function()? loader;

  final AttTeam team;
  final List<AttShift> shifts;

  @override
  State<AttendanceRequestsScreen> createState() => _AttendanceRequestsScreenState();
}

class _AttendanceRequestsScreenState extends State<AttendanceRequestsScreen> {
  List<AttRequest>? _items;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final items = await (widget.loader?.call() ?? AttendanceService.requests(team: widget.team.key));
      if (mounted) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ attendance requests: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _requestAdd() async {
    final f = await showWorkerForm(
      context,
      title: 'داوای زیادکردنی کرێکار',
      shifts: widget.shifts,
      noteLabel: 'هۆکار / تێبینی بۆ ئەدمین',
      action: 'ناردنی داواکاری',
    );
    if (f == null) return;
    try {
      final r = await AttendanceService.requestAdd(widget.team.key, f.name, f.phone, f.shifts, reason: f.note);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? 'داواکاری نێردرا بۆ ئەدمین' : AttendanceService.message(r), ok: r == 'ok');
      _load();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e), ok: false);
    }
  }

  String _shiftNames(List<AttShiftSalary> s) =>
      s.map((x) => widget.shifts.firstWhere((v) => v.key == x.shift, orElse: () => AttShift(key: x.shift, name: x.shift)).name).join(' + ');

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: Text('داواکارییەکان — ${widget.team.name}', style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [IconButton(tooltip: 'نوێکردنەوە', onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
        ),
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          onPressed: _requestAdd,
          icon: const Icon(Icons.person_add_alt_1_rounded),
          label: const Text('کرێکاری نوێ'),
        ),
        body: WideBody(maxWidth: 980, child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 96),
            children: [
              // ڕێنمایی کورت
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: attBlue.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(AppRadius.lg)),
                child: const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Icon(Icons.info_outline_rounded, color: attBlue, size: 20),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'زیادکردن: دوگمەی «کرێکاری نوێ» لە خوارەوە.\n'
                      'لابردن: لە لیستی ئامادەبوون لەسەر «•••»ی تەنیشت ناوەکە بدە و «داوای لابردن» هەڵبژێرە.\n'
                      'هەموو داواکارییەک دوای پەسەندکردنی ئەدمین جێبەجێ دەبێت.',
                      style: TextStyle(fontSize: AppText.sm, height: 1.6),
                    ),
                  ),
                ]),
              ),
              const SizedBox(height: 8),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (items == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (items.isEmpty)
                attEmptyView(Icons.inbox_rounded, 'هیچ داواکارییەک نییە')
              else ...[
                for (final (title, group) in [
                  ('چاوەڕوانی ئەدمین', items.where((r) => r.status == 'pending').toList()),
                  ('وەڵام دراوەتەوە', items.where((r) => r.status != 'pending').toList()),
                ])
                  if (group.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(4, 12, 4, 6),
                      child: Text('$title (${group.length})',
                          style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w800, color: AppColors.muted)),
                    ),
                    for (final r in group) _card(r),
                  ],
              ],
            ],
          ),
        )),
      ),
    );
  }

  Widget _card(AttRequest r) {
    final color = r.isAdd ? attGreen : attRed;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: AppColors.line),
      ),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.11), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Icon(r.isAdd ? Icons.person_add_rounded : Icons.person_remove_rounded, color: color, size: 22),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(
                child: Text(r.displayName, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              ),
              attRequestStatusChip(r.status),
            ]),
            const SizedBox(height: 2),
            Text(
              [
                r.isAdd ? 'زیادکردن' : 'لابردن',
                if (r.isAdd && r.shifts.isNotEmpty) _shiftNames(r.shifts),
                if (r.createdAt != null) AttendanceService.dmy(r.createdAt!),
              ].join(' • '),
              style: TextStyle(fontSize: AppText.sm, fontWeight: FontWeight.w700, color: color),
            ),
            if (r.reason.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('هۆکار: ${r.reason}', style: const TextStyle(fontSize: AppText.sm)),
              ),
            if (r.reviewNote.isNotEmpty)
              Container(
                margin: const EdgeInsets.only(top: 6),
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(color: AppColors.paper, borderRadius: BorderRadius.circular(AppRadius.md)),
                child: Text('وەڵامی ئەدمین: ${r.reviewNote}', style: const TextStyle(fontSize: AppText.sm)),
              ),
          ]),
        ),
      ]),
    );
  }
}
