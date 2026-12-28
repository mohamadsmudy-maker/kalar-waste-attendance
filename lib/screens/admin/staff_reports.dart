// lib/screens/admin/staff_reports.dart
//
// ⏰ بەڵگەنامەی بەسەرچوو/نزیک لە بەسەرچوون
// 📋 ڕاپۆرتی چاودێران: ناردنی لیست لە کاتی خۆیدا، ئامادەنەبوون و لێبڕین
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../../services/staff_tools.dart';
import '../attendance_widgets.dart';
import '../worker_profile_screen.dart';
import '../../widgets/app_sheet.dart';

class ExpiringDocsScreen extends StatefulWidget {
  const ExpiringDocsScreen({super.key, this.teams = const [], this.shifts = const [], this.loader});

  final List<AttTeam> teams;
  final List<AttShift> shifts;

  /// بۆ تاقیکردنەوە
  final Future<List<ExpiringDoc>> Function(int days)? loader;

  @override
  State<ExpiringDocsScreen> createState() => _ExpiringDocsScreenState();
}

class _ExpiringDocsScreenState extends State<ExpiringDocsScreen> {
  int _days = 60;
  List<ExpiringDoc>? _rows;
  bool _error = false;

  /// ژمارەی دوایین بارکردن: وەڵامی کۆن کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// [keep]: دوای گەڕانەوە لە پەڕەیەک لیستەکە نامێنێتە بەتاڵ (شوێنی سکڕۆڵ دەمێنێت)
  Future<void> _load({bool keep = false}) async {
    final req = ++_req;
    setState(() {
      if (!keep) _rows = null;
      _error = false;
    });
    try {
      final l = await (widget.loader ?? (d) => ExpiringDoc.load(days: d))(_days);
      if (mounted && req == _req) setState(() => _rows = l);
    } catch (_) {
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  String _teamName(String key) => widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ?? key;

  Future<void> _open(ExpiringDoc d) async {
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => WorkerProfileScreen(
          workerId: d.workerId,
          mode: ProfileMode.admin,
          teams: widget.teams,
          shifts: widget.shifts,
        ),
      ),
    );
    _load(keep: true);
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: ProBar(title: const ProBarTitle('بەسەرچوونی بەڵگەنامە')),
        body: WideBody(maxWidth: 980, child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 30),
            children: [
              Wrap(
                spacing: 6,
                children: [
                  for (final d in const [30, 60, 90, 180])
                    ChoiceChip(
                      label: Text('$d ڕۆژی داهاتوو'),
                      selected: _days == d,
                      onSelected: (_) {
                        _days = d;
                        _load();
                      },
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'بەسەرچووەکان و ئەوانەی لەم ماوەیەدا بەسەردەچن. کاتی بەسەرچوون لە پرۆفایلی کرێکار، '
                'لە ژێر هەر بەڵگەنامەیەک دادەنرێت.',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              if (_error)
                attErrorView('نەهێنرا', _load)
              else if (rows == null)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (rows.isEmpty)
                attEmptyView(Icons.event_available_rounded, 'هیچ بەڵگەنامەیەک لەم ماوەیەدا بەسەرناچێت')
              else
                Card(
                  margin: EdgeInsets.zero,
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      for (final (i, d) in rows.indexed) ...[if (i > 0) const Divider(height: 1, indent: 64), _tile(d)],
                    ],
                  ),
                ),
            ],
          ),
        )),
      ),
    );
  }

  Widget _tile(ExpiringDoc d) {
    final c = d.expired ? attRed : (d.daysLeft <= 30 ? attOrange : attGreen);
    return ListTile(
      onTap: () => _open(d),
      leading: CircleAvatar(
        backgroundColor: c.withValues(alpha: .12),
        child: Icon(d.expired ? Icons.event_busy_rounded : Icons.schedule_rounded, color: c),
      ),
      title: Text(d.name, style: const TextStyle(fontWeight: FontWeight.w800)),
      subtitle: Text(
        '${d.title}${d.owner == 'خۆی' ? '' : ' • ${d.owner}'} • ${_teamName(d.team)}\n'
        '${AttendanceService.dmy(d.expiresOn)}',
      ),
      isThreeLine: true,
      trailing: Text(
        ExpiringDoc.label(d.daysLeft),
        style: TextStyle(color: c, fontWeight: FontWeight.w800, fontSize: AppText.sm),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════
// 📋 ڕاپۆرتی چاودێران
// ═══════════════════════════════════════════════════════════════════
class SupervisorReportScreen extends StatefulWidget {
  const SupervisorReportScreen({super.key, this.loader, this.initialMonth});

  /// بۆ تاقیکردنەوە
  final Future<List<SupervisorRow>> Function(DateTime month)? loader;
  final DateTime? initialMonth;

  @override
  State<SupervisorReportScreen> createState() => _SupervisorReportScreenState();
}

class _SupervisorReportScreenState extends State<SupervisorReportScreen> {
  late DateTime _month;
  List<SupervisorRow>? _rows;
  bool _error = false;

  /// ژمارەی دوایین بارکردن: وەڵامی کۆن کە درەنگ دێت پشتگوێ دەخرێت
  int _req = 0;

  @override
  void initState() {
    super.initState();
    final m = widget.initialMonth ?? DateTime.now();
    _month = DateTime(m.year, m.month);
    _load();
  }

  /// [keep]: دوای گەڕانەوە لە پەڕەیەک لیستەکە نامێنێتە بەتاڵ (شوێنی سکڕۆڵ دەمێنێت)
  Future<void> _load({bool keep = false}) async {
    final req = ++_req;
    setState(() {
      if (!keep) _rows = null;
      _error = false;
    });
    try {
      final l = [...await (widget.loader ?? SupervisorRow.load)(_month)];
      // خراپترین سەرەتا: کەمترین ڕێژەی ناردن لە کاتی خۆیدا
      l.sort((a, b) => (a.onTimeRate ?? 2).compareTo(b.onTimeRate ?? 2));
      if (mounted && req == _req) setState(() => _rows = l);
    } catch (_) {
      if (mounted && req == _req) setState(() => _error = true);
    }
  }

  void _shift(int d) {
    final n = DateTime(_month.year, _month.month + d);
    final now = DateTime.now();
    if (n.isAfter(DateTime(now.year, now.month))) return;
    _month = n;
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    final now = DateTime.now();
    final isCurrent = _month.year == now.year && _month.month == now.month;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: ProBar(title: const ProBarTitle('ڕاپۆرتی چاودێران')),
        body: WideBody(maxWidth: 980, child: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 30),
            children: [
              Row(
                children: [
                  IconButton(tooltip: 'پێشوو', onPressed: () => _shift(-1), icon: const Icon(Icons.chevron_left_rounded)),
                  Expanded(
                    child: Text(
                      'مانگی ${_month.month}/${_month.year}${isCurrent ? ' (تا ئێستا)' : ''}',
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: AppText.lg, fontWeight: FontWeight.w900),
                    ),
                  ),
                  IconButton(tooltip: 'دواتر', 
                    onPressed: isCurrent ? null : () => _shift(1),
                    icon: const Icon(Icons.chevron_right_rounded),
                  ),
                ],
              ),
              Text(
                'بۆ هەر تیم و شەفتێک: چەند ڕۆژ لیستی ئامادەبوون لە کاتی خۆیدا نێردراوە، بە دواکەوتن، یان هەر نەنێردراوە. '
                'خراپترینەکان لە سەرەوەن.',
                style: TextStyle(fontSize: AppText.sm, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              if (_error)
                attErrorView('ڕاپۆرت نەهێنرا', _load)
              else if (rows == null)
                const Padding(
                  padding: EdgeInsets.all(40),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (rows.isEmpty)
                attEmptyView(Icons.assignment_ind_rounded, 'هیچ داتایەک بۆ ئەم مانگە نییە')
              else
                for (final r in rows) _card(r),
            ],
          ),
        )),
      ),
    );
  }

  Widget _card(SupervisorRow r) {
    final rate = r.onTimeRate;
    final c = rate == null ? AppColors.muted : (rate >= .9 ? attGreen : (rate >= .7 ? attOrange : attRed));
    Widget seg(int n, Color color) => n == 0
        ? const SizedBox()
        : Expanded(
            flex: n,
            child: Container(color: color),
          );
    Widget stat(String label, String value, {Color? color}) => Expanded(
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color),
          ),
          Text(
            label,
            style: TextStyle(fontSize: AppText.xs, color: AppColors.muted),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${r.teamName} • ${r.shiftName}',
                        style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg),
                      ),
                      Text(
                        r.supervisors.isEmpty ? 'چاودێری بۆ دانەنراوە' : r.supervisors,
                        style: TextStyle(fontSize: AppText.sm, color: r.supervisors.isEmpty ? attRed : AppColors.muted),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(color: c.withValues(alpha: .12), borderRadius: BorderRadius.circular(AppRadius.xl)),
                  child: Text(
                    rate == null ? '—' : '${(rate * 100).round()}%',
                    style: TextStyle(color: c, fontWeight: FontWeight.w900),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            if (r.expected > 0) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: SizedBox(
                  height: 10,
                  child: Row(children: [seg(r.onTime, attGreen), seg(r.late, attOrange), seg(r.missing, attRed)]),
                ),
              ),
              const SizedBox(height: 10),
            ],
            Row(
              children: [
                stat('لە کاتی خۆی', '${r.onTime}', color: attGreen),
                stat('بە دواکەوتن', '${r.late}', color: attOrange),
                stat('نەنێردراو', '${r.missing}', color: r.missing > 0 ? attRed : null),
                stat('دواکەوتنی ناوەند', r.avgLateMinutes == null ? '—' : '${r.avgLateMinutes} خولەک'),
              ],
            ),
            const Divider(height: 20),
            Row(
              children: [
                stat('ڕۆژی کار', '${r.expected}'),
                stat('ئامادەنەبوون', '${r.absences}'),
                stat('لێبڕین', '${r.deductions}'),
                stat('بڕی لێبڕین', '${AttendanceService.money(r.deductionAmount)} د.'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
