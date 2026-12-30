// lib/screens/admin/audit_screen.dart
//
// 🧾 تۆماری گۆڕانکارییەکان (تەنها سەرپەرشتیار): کێ، کەی، چی گۆڕی.
// بۆ ناکۆکی: «من هاتبووم بەڵام ئامادەنەبوون کرام» ← دەبینیت کێ و کەی نیشانەکەی گۆڕیوە.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../attendance_widgets.dart';
import '../../widgets/app_sheet.dart';

/// گروپەکانی فلتەر ← ناوی خشتەکان
const auditGroups = {
  'هەموو': <String>[],
  'ئامادەنەبوون': ['attendance', 'leaves', 'assignments'],
  'پارە': ['adjustments', 'worker_shifts'],
  'کرێکاران': ['workers', 'profiles', 'supervisor_teams', 'auth'],
  'ڕێکخستن': ['holidays', 'fine_reasons', 'app_settings', 'team_shift_hours', 'send_places', 'end_places', 'announcements'],
};

IconData auditIcon(String tbl) => switch (tbl) {
  'attendance' => Icons.fact_check_rounded,
  'leaves' => Icons.event_busy_rounded,
  'assignments' => Icons.swap_horiz_rounded,
  'adjustments' || 'worker_shifts' => Icons.payments_rounded,
  'workers' => Icons.person_rounded,
  'profiles' || 'supervisor_teams' => Icons.admin_panel_settings_rounded,
  'auth' => Icons.key_rounded,
  'announcements' => Icons.campaign_rounded,
  'send_places' => Icons.share_location_rounded,
  'end_places' => Icons.sports_score_rounded,
  _ => Icons.tune_rounded,
};

class AuditScreen extends StatefulWidget {
  const AuditScreen({super.key, this.workerId, this.title, this.loader});

  /// تەنها گۆڕانکارییەکانی ئەم کرێکارە
  final int? workerId;
  final String? title;

  /// بۆ تاقیکردنەوە
  final Future<List<AuditEntry>> Function({int? workerId, List<String>? tables, DateTime? before})? loader;

  @override
  State<AuditScreen> createState() => _AuditScreenState();
}

class _AuditScreenState extends State<AuditScreen> {
  String _group = 'هەموو';
  String _query = '';
  final List<AuditEntry> _items = [];
  bool _loading = false;
  bool _more = true;
  bool _error = false;

  static const _page = 100;

  @override
  void initState() {
    super.initState();
    _load(reset: true);
  }

  Future<void> _load({bool reset = false}) async {
    if (_loading) return;
    setState(() {
      _loading = true;
      _error = false;
      if (reset) {
        _items.clear();
        _more = true;
      }
    });
    try {
      final tables = auditGroups[_group]!;
      final f = widget.loader ?? AttendanceService.auditLog;
      final rows = await f(
        workerId: widget.workerId,
        tables: tables.isEmpty ? null : tables,
        before: _items.isEmpty ? null : _items.last.at,
      );
      if (!mounted) return;
      setState(() {
        _items.addAll(rows);
        _more = rows.length >= _page;
      });
    } catch (e) {
      debugPrint('⚠️ audit: $e');
      if (mounted) setState(() => _error = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  static (String, Color) _actionLook(String a) => switch (a) {
        'insert' => ('زیادکرا', attGreen),
        'delete' => ('سڕایەوە', attRed),
        _ => ('گۆڕدرا', attBlue),
      };

  Widget _entry(AuditEntry e) {
    final (label, color) = _actionLook(e.action);
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(AppRadius.md)),
          child: Icon(auditIcon(e.tbl), color: color, size: 20),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(e.summary, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: AppText.md, height: 1.5)),
            const SizedBox(height: 4),
            Wrap(spacing: 10, runSpacing: 2, crossAxisAlignment: WrapCrossAlignment.center, children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(color: color.withValues(alpha: 0.10), borderRadius: BorderRadius.circular(AppRadius.xl)),
                child: Text(label, style: TextStyle(color: color, fontSize: AppText.xs, fontWeight: FontWeight.w800)),
              ),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.schedule_rounded, size: 13, color: AppColors.muted),
                const SizedBox(width: 3),
                Text(attClock(e.at), style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
              Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.person_outline_rounded, size: 13, color: AppColors.muted),
                const SizedBox(width: 3),
                Text(e.actorName, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
              ]),
            ]),
          ]),
        ),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.trim();
    final shown = [for (final e in _items) if (q.isEmpty || e.summary.contains(q) || e.actorName.contains(q)) e];
    // کۆکردنەوە بەپێی ڕۆژ: هەر ڕۆژێک یەک کارت
    final days = <String, List<AuditEntry>>{};
    for (final e in shown) {
      days.putIfAbsent(AttendanceService.dmy(e.at), () => []).add(e);
    }
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: ProBar(title: ProBarTitle(widget.title ?? 'تۆماری گۆڕانکارییەکان')),
        body: WideBody(maxWidth: 980, child: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 880),
              child: attStickyList(
                bottomPad: 24,
                sticky: [
                  TextField(
                    decoration: InputDecoration(
                      isDense: true,
                      filled: true,
                      fillColor: AppColors.surface,
                      prefixIcon: const Icon(Icons.search_rounded),
                      hintText: 'گەڕان بە ناوی کرێکار یان ئەوەی گۆڕیویەتی',
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.lg)),
                    ),
                    onChanged: (v) => setState(() => _query = v),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 40,
                    child: ListView(scrollDirection: Axis.horizontal, children: [
                      for (final g in auditGroups.keys)
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: ChoiceChip(
                            label: Text(g),
                            selected: _group == g,
                            onSelected: (_) {
                              setState(() => _group = g);
                              _load(reset: true);
                            },
                          ),
                        ),
                    ]),
                  ),
                ],
                body: [
                  if (_error) attErrorView('نەتوانرا بار بکرێت', () => _load(reset: true)),
                  if (!_error && !_loading && shown.isEmpty) attEmptyView(Icons.history_rounded, 'هیچ گۆڕانکارییەک نییە'),
                  for (final MapEntry(key: day, value: list) in days.entries) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
                      child: Row(children: [
                        Icon(Icons.calendar_today_rounded, size: 16, color: attGreen),
                        const SizedBox(width: 6),
                        Text(day, style: TextStyle(fontWeight: FontWeight.w900, color: attGreen)),
                        const SizedBox(width: 8),
                        Text('${list.length} گۆڕانکاری', style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
                      ]),
                    ),
                    Card(
                      margin: EdgeInsets.zero,
                      clipBehavior: Clip.antiAlias,
                      child: Column(children: [
                        for (final (i, e) in list.indexed) ...[
                          if (i > 0) const Divider(height: 1, indent: 60),
                          _entry(e),
                        ],
                      ]),
                    ),
                  ],
                  if (_loading)
                    const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
                  if (!_loading && _more && _items.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: OutlinedButton.icon(
                        onPressed: _load,
                        icon: const Icon(Icons.expand_more_rounded),
                        label: const Text('گۆڕانکاریی کۆنتر'),
                      ),
                    ),
                ],
              ),
            ),
          ),
        )),
      ),
    );
  }
}
