// lib/screens/admin/leaves_tab.dart
//
// 🏖️ ئەدمین: مۆڵەتەکان. داواکارییەکانی کرێکار و چاودێرەکان پەسەند/ڕەت دەکاتەوە.
// مۆڵەتی پەسەندکراو بە ئامادەنەبوون هەژمار ناکرێت و لە مووچە نابڕدرێت.
// بۆ زیادکردنی مۆڵەت بۆ کەسێک: لیستی ئامادەنەبوون یان پرۆفایلەکەی ← «زیادکردنی مۆڵەت».
import 'package:flutter/material.dart';

import '../../services/attendance_service.dart';
import '../attendance_widgets.dart';

class LeavesTab extends StatefulWidget {
  const LeavesTab({super.key, required this.teams, required this.shifts, this.onChanged});

  final List<AttTeam> teams;
  final List<AttShift> shifts;
  final VoidCallback? onChanged;

  @override
  State<LeavesTab> createState() => _LeavesTabState();
}

class _LeavesTabState extends State<LeavesTab> with AutomaticKeepAliveClientMixin {
  List<Leave>? _items;
  bool _history = false;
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
      final items = await AttendanceService.leaves(pendingOnly: !_history);
      if (mounted) setState(() => _items = items);
    } catch (e) {
      debugPrint('⚠️ leaves: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  Future<void> _decide(Leave l, bool approve) async {
    final note = await promptText(context,
        title: approve ? 'پەسەندکردنی مۆڵەتی ${l.workerName}' : 'ڕەتکردنەوەی مۆڵەتی ${l.workerName}',
        hint: 'تێبینی (ئارەزوومەندانە)',
        action: approve ? 'پەسەندکردن' : 'ڕەتکردنەوە');
    if (note == null) return;
    try {
      final r = await AttendanceService.reviewLeave(l.id, approve, note: note);
      if (!mounted) return;
      attSnack(context, r == 'ok' ? (approve ? 'پەسەندکرا ✅' : 'ڕەتکرایەوە') : AttendanceService.message(r), ok: r == 'ok');
      _load();
      widget.onChanged?.call();
    } catch (e) {
      if (mounted) attSnack(context, friendlyError(e, 'هەڵەیەک ڕوویدا'), ok: false);
    }
  }

  Future<void> _cancel(Leave l) async {
    final yes = await promptText(context, title: 'هەڵوەشاندنەوەی مۆڵەتی ${l.workerName}؟', action: 'هەڵوەشاندنەوە');
    if (yes == null) return;
    try {
      await AttendanceService.cancelLeave(l.id);
      _load();
    } catch (_) {}
  }

  String _teamName(String key) => widget.teams.where((t) => t.key == key).map((t) => t.name).firstOrNull ?? key;
  String _shiftName(String? key) =>
      key == null ? 'هەموو شەفتەکان' : widget.shifts.where((s) => s.key == key).map((s) => s.name).firstOrNull ?? key;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          const Text(
            'مۆڵەتی پەسەندکراو بە ئامادەنەبوون هەژمار ناکرێت و لە مووچە نابڕدرێت. '
            'بۆ زیادکردنی مۆڵەت بۆ کەسێک: لیستی ئامادەنەبوون ← ⋮ ← «زیادکردنی مۆڵەت».',
            style: TextStyle(fontSize: 12.5),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('پیشاندانی مۆڵەتە کۆنەکانیش'),
            value: _history,
            onChanged: (v) {
              setState(() => _history = v);
              _load();
            },
          ),
          if (_error)
            attErrorView('نەتوانرا بار بکرێت', _load)
          else if (items == null)
            const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
          else if (items.isEmpty)
            attEmptyView(Icons.event_available_rounded, 'هیچ داوای مۆڵەتێکی چاوەڕوان نییە')
          else
            for (final l in items)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 5),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.event_busy_rounded, color: attBlue),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text('${l.workerName} — ${l.kindName}',
                            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
                      ),
                      leaveStatusChip(l.status),
                    ]),
                    const SizedBox(height: 6),
                    Text('${AttendanceService.ymd(l.from)}${l.days > 1 ? ' تا ${AttendanceService.ymd(l.to)}' : ''}'
                        '  •  ${l.days} ڕۆژ  •  ${_shiftName(l.shift)}'),
                    Text('تیم: ${_teamName(l.team)}'),
                    if (l.note.isNotEmpty) Text('هۆکار: ${l.note}'),
                    Text('داواکار: ${l.requestedByName}'
                        '${l.createdAt == null ? '' : '  •  ${AttendanceService.ymd(l.createdAt!)}'}',
                        style: const TextStyle(fontSize: 12)),
                    if (l.reviewedBy.isNotEmpty)
                      Text('بڕیار: ${l.reviewedBy}${l.reviewNote.isEmpty ? '' : ' — ${l.reviewNote}'}',
                          style: const TextStyle(fontSize: 12)),
                    Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                      if (l.status == 'approved')
                        TextButton(onPressed: () => _cancel(l), child: const Text('هەڵوەشاندنەوە')),
                      if (l.status == 'pending') ...[
                        TextButton(
                          style: TextButton.styleFrom(foregroundColor: attRed),
                          onPressed: () => _decide(l, false),
                          child: const Text('ڕەتکردنەوە'),
                        ),
                        const SizedBox(width: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: attGreen),
                          onPressed: () => _decide(l, true),
                          child: const Text('پەسەندکردن'),
                        ),
                      ],
                    ]),
                  ]),
                ),
              ),
        ],
      ),
    );
  }
}
