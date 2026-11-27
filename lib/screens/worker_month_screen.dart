// lib/screens/worker_month_screen.dart
//
// 📅 ڕۆژژمێری ئامادەنەبوونی کرێکارێک بۆ هەر مانگێک:
//   سەوز = ئامادە، سوور = ئامادەنەبوون، شین = مۆڵەت، خۆڵەمێشی = هیچ تۆمارێک نییە،
//   خاڵی پرتەقاڵی = کاری پێش کات جێهێشت.
// بۆ هەر شەفتێک ڕۆژژمێرێکی جیا. PDF بۆ ئەم مانگە یان هەموو ساڵ.
import 'package:flutter/material.dart';

import '../services/attendance_pdf_service.dart';
import '../services/attendance_service.dart';
import 'attendance_widgets.dart';

/// ناوی ڕۆژەکانی هەفتە، لە شەممەوە
const weekDays = ['شەممە', 'یەکشەممە', 'دووشەممە', 'سێشەممە', 'چوارشەممە', 'پێنجشەممە', 'هەینی'];

/// شوێنی ڕۆژ لە هەفتەدا (شەممە = ٠ ... هەینی = ٦)
int weekIndex(DateTime d) => (d.weekday + 1) % 7;

const dayStatusNames = {'present': 'ئامادە', 'absent': 'ئامادەنەبوون', 'leave': 'مۆڵەت', 'none': 'تۆمار نییە'};

Color dayStatusColor(String s) => switch (s) {
      'present' => attGreen,
      'absent' => attRed,
      'leave' => attBlue,
      _ => Colors.grey,
    };

class WorkerMonthScreen extends StatefulWidget {
  const WorkerMonthScreen({
    super.key,
    required this.workerId,
    required this.name,
    this.teamName = '',
    this.shifts = const [],
    this.initialMonth,
    this.loader,
  });

  final int workerId;
  final String name;
  final String teamName;
  final List<AttShift> shifts;
  final DateTime? initialMonth;

  /// بۆ تاقیکردنەوە: لەبری Supabase
  final Future<List<DayStatus>> Function(int workerId, DateTime month)? loader;

  @override
  State<WorkerMonthScreen> createState() => _WorkerMonthScreenState();
}

class _WorkerMonthScreenState extends State<WorkerMonthScreen> {
  late DateTime _month = DateTime((widget.initialMonth ?? DateTime.now()).year, (widget.initialMonth ?? DateTime.now()).month);
  List<DayStatus>? _days;
  bool _error = false;
  bool _pdf = false;

  Future<List<DayStatus>> Function(int, DateTime) get _loader => widget.loader ?? AttendanceService.workerMonth;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _error = false;
      _days = null;
    });
    try {
      final d = await _loader(widget.workerId, _month);
      if (mounted) setState(() => _days = d);
    } catch (e) {
      debugPrint('⚠️ worker month: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  void _shiftMonth(int d) {
    setState(() => _month = DateTime(_month.year, _month.month + d));
    _load();
  }

  String _shiftName(String key) => widget.shifts.where((s) => s.key == key).map((s) => s.name).firstOrNull ?? key;

  Future<void> _exportPdf({required bool year}) async {
    setState(() => _pdf = true);
    try {
      final months = year ? [for (var m = 1; m <= 12; m++) DateTime(_month.year, m)] : [_month];
      final data = <DateTime, List<DayStatus>>{};
      for (final m in months) {
        data[m] = await _loader(widget.workerId, m);
      }
      await AttendancePdfService.shareWorkerCalendar(
        name: widget.name,
        teamName: widget.teamName,
        months: data,
        shiftName: _shiftName,
        title: year ? 'ساڵی ${_month.year}' : 'مانگی ${_ym(_month)}',
      );
    } catch (e) {
      debugPrint('⚠️ calendar pdf: $e');
      if (mounted) attSnack(context, 'PDF دروست نەکرا', ok: false);
    } finally {
      if (mounted) setState(() => _pdf = false);
    }
  }

  static String _ym(DateTime m) => '${m.year}-${m.month.toString().padLeft(2, '0')}';

  @override
  Widget build(BuildContext context) {
    final days = _days;
    final shifts = <String>{for (final d in days ?? const <DayStatus>[]) d.shift}.toList();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: attGreen,
          foregroundColor: Colors.white,
          title: Text(widget.name, style: const TextStyle(fontWeight: FontWeight.w900)),
          actions: [
            PopupMenuButton<bool>(
              tooltip: 'PDF',
              icon: _pdf
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Icon(Icons.picture_as_pdf_rounded),
              enabled: !_pdf,
              onSelected: (year) => _exportPdf(year: year),
              itemBuilder: (_) => [
                PopupMenuItem(value: false, child: Text('PDF ی مانگی ${_ym(_month)}')),
                PopupMenuItem(value: true, child: Text('PDF ی هەموو ساڵی ${_month.year}')),
              ],
            ),
          ],
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(
            padding: const EdgeInsets.all(14),
            children: [
              Row(children: [
                IconButton(onPressed: () => _shiftMonth(-1), icon: const Icon(Icons.chevron_right_rounded)),
                Expanded(
                  child: Column(children: [
                    Text('مانگی ${_month.month}', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900)),
                    Text('${_month.year}', style: const TextStyle(fontSize: 12)),
                  ]),
                ),
                IconButton(onPressed: () => _shiftMonth(1), icon: const Icon(Icons.chevron_left_rounded)),
              ]),
              if (widget.teamName.isNotEmpty) Center(child: Text(widget.teamName)),
              const SizedBox(height: 8),
              Wrap(alignment: WrapAlignment.center, spacing: 12, runSpacing: 6, children: [
                for (final e in dayStatusNames.entries)
                  Row(mainAxisSize: MainAxisSize.min, children: [
                    Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(color: dayStatusColor(e.key), borderRadius: BorderRadius.circular(3)),
                    ),
                    const SizedBox(width: 4),
                    Text(e.value, style: const TextStyle(fontSize: 12.5)),
                  ]),
                const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.circle, size: 9, color: attOrange),
                  SizedBox(width: 4),
                  Text('زوو ڕۆیشت', style: TextStyle(fontSize: 12.5)),
                ]),
              ]),
              const SizedBox(height: 10),
              if (_error)
                attErrorView('نەتوانرا بار بکرێت', _load)
              else if (days == null)
                const Padding(padding: EdgeInsets.all(40), child: Center(child: CircularProgressIndicator()))
              else if (days.isEmpty)
                attEmptyView(Icons.event_note_rounded, 'هیچ شەفتێکی نییە')
              else
                for (final sh in shifts) _calendar(sh, days.where((d) => d.shift == sh).toList()),
            ],
          ),
        ),
      ),
    );
  }

  Widget _calendar(String shift, List<DayStatus> days) {
    final counts = <String, int>{};
    for (final d in days) {
      counts.update(d.status, (v) => v + 1, ifAbsent: () => 1);
    }
    final early = days.where((d) => d.endedEarly).length;
    final lead = days.isEmpty ? 0 : weekIndex(days.first.day);
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          if (widget.shifts.length > 1 || shift.isNotEmpty)
            Text(_shiftName(shift), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15.5)),
          const SizedBox(height: 4),
          Wrap(spacing: 12, children: [
            Text('ئامادە ${counts['present'] ?? 0}', style: const TextStyle(color: attGreen, fontWeight: FontWeight.w800)),
            Text('ئامادەنەبوون ${counts['absent'] ?? 0}', style: const TextStyle(color: attRed, fontWeight: FontWeight.w800)),
            Text('مۆڵەت ${counts['leave'] ?? 0}', style: const TextStyle(color: attBlue, fontWeight: FontWeight.w800)),
            if (early > 0) Text('زوو ڕۆیشت $early', style: const TextStyle(color: attOrange, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 8),
          GridView.count(
            crossAxisCount: 7,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            mainAxisSpacing: 4,
            crossAxisSpacing: 4,
            children: [
              for (final w in weekDays)
                Center(
                  child: Text(w.substring(0, w.length > 4 ? 4 : w.length),
                      style: const TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800)),
                ),
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (final d in days) _dayCell(d),
            ],
          ),
          const SizedBox(height: 6),
          for (final d in days.where((d) => d.status == 'absent' || d.status == 'leave' || d.endedEarly))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 1),
              child: Text(
                '${AttendanceService.ymd(d.day)} (${weekDays[weekIndex(d.day)]}): ${dayStatusNames[d.status]}'
                '${d.endedEarly ? ' — زوو ڕۆیشت${d.endReason == null ? '' : ' (${endReasons[d.endReason]})'}' : ''}',
                style: TextStyle(fontSize: 12.5, color: d.endedEarly && d.status != 'absent' ? attOrange : dayStatusColor(d.status)),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _dayCell(DayStatus d) {
    final color = dayStatusColor(d.status);
    return Tooltip(
      message: '${AttendanceService.ymd(d.day)} — ${dayStatusNames[d.status]}'
          '${d.startedAt == null ? '' : ' — دەستپێک ${attClock(d.startedAt!)}'}',
      child: Container(
        decoration: BoxDecoration(
          color: d.status == 'none' ? Colors.grey.withValues(alpha: 0.15) : color,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Stack(children: [
          Center(
            child: Text('${d.day.day}',
                style: TextStyle(
                    fontWeight: FontWeight.w900, color: d.status == 'none' ? Colors.grey.shade700 : Colors.white)),
          ),
          if (d.endedEarly)
            const Positioned(top: 3, left: 3, child: Icon(Icons.circle, size: 8, color: attOrange)),
        ]),
      ),
    );
  }
}
