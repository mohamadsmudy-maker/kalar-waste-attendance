// lib/screens/admin/audit_screen.dart
//
// 🧾 تۆماری گۆڕانکارییەکان (تەنها ئەدمین): کێ، کەی، چی گۆڕی.
// بۆ ناکۆکی: «من هاتبووم بەڵام ئامادەنەبوون کرام» ← دەبینیت کێ و کەی نیشانەکەی گۆڕیوە.
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../attendance_widgets.dart';

/// گروپەکانی فلتەر ← ناوی خشتەکان
const auditGroups = {
  'هەموو': <String>[],
  'ئامادەنەبوون': ['attendance', 'leaves', 'assignments'],
  'پارە': ['adjustments', 'worker_shifts'],
  'کرێکاران': ['workers', 'profiles', 'supervisor_teams', 'auth'],
  'ڕێکخستن': ['holidays', 'fine_reasons', 'app_settings', 'team_shift_hours'],
};

IconData auditIcon(String tbl) => switch (tbl) {
  'attendance' => Icons.fact_check_rounded,
  'leaves' => Icons.event_busy_rounded,
  'assignments' => Icons.swap_horiz_rounded,
  'adjustments' || 'worker_shifts' => Icons.payments_rounded,
  'workers' => Icons.person_rounded,
  'profiles' || 'supervisor_teams' => Icons.admin_panel_settings_rounded,
  'auth' => Icons.key_rounded,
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

  @override
  Widget build(BuildContext context) {
    final q = _query.trim();
    final shown = [for (final e in _items) if (q.isEmpty || e.summary.contains(q) || e.actorName.contains(q)) e];
    String? lastDay;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          title: Text(widget.title ?? 'تۆماری گۆڕانکارییەکان', style: const TextStyle(fontWeight: FontWeight.w900)),
        ),
        body: RefreshIndicator(
          onRefresh: () => _load(reset: true),
          child: ListView(
            padding: const EdgeInsets.all(12),
            children: [
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final g in auditGroups.keys)
                  ChoiceChip(
                    label: Text(g),
                    selected: _group == g,
                    onSelected: (_) {
                      setState(() => _group = g);
                      _load(reset: true);
                    },
                  ),
              ]),
              const SizedBox(height: 8),
              TextField(
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded),
                  hintText: 'گەڕان (ناوی کرێکار یان ئەوەی گۆڕیویەتی)',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _query = v),
              ),
              const SizedBox(height: 8),
              if (_error) attErrorView('نەتوانرا بار بکرێت', () => _load(reset: true)),
              if (!_error && !_loading && shown.isEmpty) attEmptyView(Icons.history_rounded, 'هیچ گۆڕانکارییەک نییە'),
              for (final e in shown) ...[
                if (AttendanceService.dmy(e.at) != lastDay) ...[
                  Padding(
                    padding: const EdgeInsets.only(top: 10, bottom: 4),
                    child: Text(lastDay = AttendanceService.dmy(e.at),
                        style: const TextStyle(fontWeight: FontWeight.w900, color: attGreen)),
                  ),
                ],
                Card(
                  margin: const EdgeInsets.symmetric(vertical: 2),
                  child: ListTile(
                    dense: true,
                    leading: Icon(auditIcon(e.tbl),
                        color: e.action == 'delete' ? attRed : (e.action == 'insert' ? attGreen : attBlue)),
                    title: Text(e.summary, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${attClock(e.at)} — ${e.actorName}'),
                  ),
                ),
              ],
              if (_loading) const Padding(padding: EdgeInsets.all(20), child: Center(child: CircularProgressIndicator())),
              if (!_loading && _more && _items.isNotEmpty)
                TextButton(onPressed: _load, child: const Text('زیاتر')),
            ],
          ),
        ),
      ),
    );
  }
}
