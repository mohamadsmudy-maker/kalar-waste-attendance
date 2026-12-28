// lib/screens/admin/coverage_history_screen.dart
//
// 📈 مێژووی داپۆشین: ڕێژەی ڕۆژانە، گەڕەکە لاوازەکان، و ئەو کۆڵانانەی دووبارە
// هەڵنەگیراون. داتاکە لە «کۆڵانە هەڵنەگیراوەکان» پاشەکەوت دەکرێت.
import 'package:flutter/material.dart';

import '../../services/missing_streets.dart';
import '../../services/ops_service.dart';
import '../../services/vehicle_zones.dart';
import '../../theme.dart';
import '../../widgets/pro_frame.dart';
import '../../widgets/pro_ui.dart';
import '../attendance_widgets.dart';
import 'coverage_style.dart';

class CoverageHistoryScreen extends StatefulWidget {
  const CoverageHistoryScreen({
    super.key,
    required this.shift,
    required this.shiftName,
    required this.vehicle,
    required this.streetName,
    this.preview,
  });

  final String shift;
  final String shiftName;
  final Vehicle? Function(int id) vehicle;
  final String Function(int wayId) streetName;

  /// بۆ تاقیکردنەوە
  final CoverageHistory? preview;

  @override
  State<CoverageHistoryScreen> createState() => _CoverageHistoryScreenState();
}

class _CoverageHistoryScreenState extends State<CoverageHistoryScreen> {
  int _days = 30;
  CoverageHistory? _h;
  bool _busy = true;
  bool _error = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _busy = true;
      _error = false;
    });
    try {
      if (widget.preview != null) {
        _h = widget.preview;
      } else {
        final to = DateTime.now();
        _h = await CoverageHistoryService.range(to.subtract(Duration(days: _days - 1)), to, widget.shift);
      }
    } catch (_) {
      _error = true;
    }
    if (mounted) setState(() => _busy = false);
  }

  String _vNames(List<int> ids) => [
        for (final id in ids)
          if (widget.vehicle(id) != null)
            [widget.vehicle(id)!.name, if (widget.vehicle(id)!.driverName != null) widget.vehicle(id)!.driverName].join(' • '),
      ].join('، ');

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: AppColors.paper,
        appBar: ProBar(title: ProBarTitle('مێژووی داپۆشین • ${widget.shiftName}')),
        body: _busy
            ? const Center(child: CircularProgressIndicator())
            : _error
                ? attErrorView('بار نەکرا', _load)
                : _body(_h!),
      );

  Widget _body(CoverageHistory h) {
    final daily = h.daily;
    final hoods = ProPanel(
      title: 'گەڕەکەکان',
      icon: Icons.holiday_village_rounded,
      hint: 'لاوازترین یەکەم',
      children: [for (final (hood, p, n, vs) in h.hoods) _hoodRow(hood, p, n, vs)],
    );
    final repeat = ProPanel(
      title: 'کۆڵانە دووبارە هەڵنەگیراوەکان',
      icon: Icons.repeat_rounded,
      color: AppColors.danger,
      count: h.repeat.isEmpty ? null : h.repeat.length,
      children: h.repeat.isEmpty
          ? const [Padding(padding: EdgeInsets.all(10), child: ProHint('هیچ کۆڵانێک دوو جار یان زیاتر هەڵنەگیراوە', icon: Icons.task_alt_rounded))]
          : [for (final (way, hood, n) in h.repeat.take(30)) _repeatRow(way, hood, n, daily.length)],
    );
    return ProPage(children: [
      Align(
        child: SegmentedButton<int>(
          showSelectedIcon: false,
          segments: const [
            ButtonSegment(value: 7, label: Text('7 ڕۆژ')),
            ButtonSegment(value: 30, label: Text('30 ڕۆژ')),
            ButtonSegment(value: 90, label: Text('90 ڕۆژ')),
          ],
          selected: {_days},
          onSelectionChanged: (s) {
            _days = s.first;
            _load();
          },
        ),
      ),
      const SizedBox(height: 14),
      if (daily.isEmpty)
        attEmptyView(Icons.insights_rounded, 'هێشتا مێژوو نییە. هەر ڕۆژێک کە ئۆتۆمبێلەکان کار دەکەن، ئەنجامەکەی لێرە پاشەکەوت دەبێت.')
      else ...[
        _chartCard(h, daily),
        const SizedBox(height: 14),
        LayoutBuilder(
          builder: (_, c) => c.maxWidth >= 900
              ? Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: hoods),
                  const SizedBox(width: 14),
                  Expanded(child: repeat),
                ])
              : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [hoods, const SizedBox(height: 14), repeat]),
        ),
      ],
    ]);
  }

  Widget _chartCard(CoverageHistory h, List<(DateTime, double)> daily) {
    final worst = daily.reduce((a, b) => a.$2 <= b.$2 ? a : b);
    return ProCard(
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          CovRing(h.percent, textKey: const Key('hist-percent')),
          const SizedBox(width: 16),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ڕێژەی هەڵگیراو لە ${daily.length} ڕۆژدا', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg)),
              const SizedBox(height: 2),
              Text('خراپترین ڕۆژ: ${worst.$1.day}/${worst.$1.month} (${worst.$2.round()}٪)',
                  style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        SizedBox(height: 150, child: _bars(daily)),
      ]),
    );
  }

  Widget _bars(List<(DateTime, double)> daily) => Directionality(
        // کات لە چەپەوە بۆ ڕاست، وەک چارتەکانی تری ئەپ
        textDirection: TextDirection.ltr,
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          for (final (d, p) in daily)
            Expanded(
              child: Tooltip(
                message: '${d.day}/${d.month}: ${p.round()}٪',
                child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: (p / 100).clamp(0.03, 1.0),
                        child: Container(
                          constraints: const BoxConstraints(maxWidth: 24),
                          margin: const EdgeInsets.symmetric(horizontal: 1.5),
                          decoration: BoxDecoration(
                              color: covColor(p), borderRadius: const BorderRadius.vertical(top: Radius.circular(4))),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  SizedBox(
                    height: 15,
                    child: daily.length <= 14 || d.day % 5 == 0
                        ? FittedBox(child: Text('${d.day}', style: TextStyle(color: AppColors.muted, fontSize: AppText.xs)))
                        : null,
                  ),
                ]),
              ),
            ),
        ]),
      );

  Widget _hoodRow(String hood, double p, int n, List<int> vs) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(hood, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            Text('${p.round()}٪', style: TextStyle(color: AppColors.onTint(covColor(p)), fontWeight: FontWeight.w900)),
          ]),
          const SizedBox(height: 6),
          ProMeter(p / 100, color: covColor(p)),
          const SizedBox(height: 6),
          Row(children: [
            if (vs.isNotEmpty) ...[ProSwatch(Color(vehicleZoneColor(vs.first))), const SizedBox(width: 6)],
            Expanded(
              child: Text([_vNames(vs), '$n ڕۆژ'].where((t) => t.isNotEmpty).join(' • '),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            ),
          ]),
        ]),
      );

  Widget _repeatRow(int way, String hood, int n, int total) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.streetName(way),
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
              Text(hood, style: TextStyle(color: AppColors.muted, fontSize: AppText.sm)),
            ]),
          ),
          const SizedBox(width: 8),
          ProTag('$n جار لە $total ڕۆژ', color: AppColors.danger),
        ]),
      );
}
