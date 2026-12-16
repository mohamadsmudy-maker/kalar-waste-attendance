// lib/screens/admin/coverage_history_screen.dart
//
// 📈 مێژووی داپۆشین: ڕێژەی ڕۆژانە، گەڕەکە لاوازەکان، و ئەو کۆڵانانەی دووبارە
// هەڵنەگیراون. داتاکە لە «کۆڵانە هەڵنەگیراوەکان» پاشەکەوت دەکرێت.
import '../../theme.dart';
import 'package:flutter/material.dart';

import '../../services/missing_streets.dart';
import '../../services/ops_service.dart';
import '../../services/vehicle_zones.dart';
import '../attendance_widgets.dart';
import '../../widgets/app_sheet.dart';

Color get _ink => AppColors.fg(Color(0xFF1B2030));
const _panel = Color(0xFF232838);
const _card = Color(0xFF2A3042);
const _soft = Color(0xFFB9C0D4);
const _green = Color(0xFF34D399);
const _red = Color(0xFFFF5A5F);
const _amber = Color(0xFFFFB547);

Color _pc(double p) => p >= 90 ? _green : (p >= 60 ? _amber : _red);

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
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _ink,
      appBar: AppBar(
        backgroundColor: _panel,
        foregroundColor: Colors.white,
        title: Text('مێژووی داپۆشین • ${widget.shiftName}',
            style: const TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl)),
      ),
      body: WideBody(maxWidth: 980, child: _busy
          ? const Center(child: CircularProgressIndicator(color: _green))
          : _error
              ? Theme(data: ThemeData.dark(), child: attErrorView('بار نەکرا', _load))
              : _body(_h!)),
    );
  }

  Widget _body(CoverageHistory h) {
    final daily = h.daily;
    return ListView(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 30),
      children: [
        Center(
          child: Center(
            child: SegmentedButton<int>(
              style: SegmentedButton.styleFrom(
                backgroundColor: _card,
                foregroundColor: _soft,
                selectedBackgroundColor: const Color(0xFF4F5BD5),
                selectedForegroundColor: Colors.white,
                side: BorderSide.none,
              ),
              segments: const [
                ButtonSegment(value: 7, label: Text('٧ ڕۆژ')),
                ButtonSegment(value: 30, label: Text('٣٠ ڕۆژ')),
                ButtonSegment(value: 90, label: Text('٩٠ ڕۆژ')),
              ],
              selected: {_days},
              onSelectionChanged: (s) {
                _days = s.first;
                _load();
              },
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (daily.isEmpty)
          Container(
            padding: const EdgeInsets.all(22),
            decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(AppRadius.xl)),
            child: const Text(
              'هێشتا مێژوو نییە.\nهەر جارێک «کۆڵانە هەڵنەگیراوەکان» بۆ ڕۆژێک بکرێتەوە، ئەنجامەکەی لێرە پاشەکەوت دەبێت.',
              textAlign: TextAlign.center,
              style: TextStyle(color: _soft, height: 1.7),
            ),
          )
        else ...[
          _summary(h, daily),
          const SizedBox(height: 14),
          _chart(daily),
          const SizedBox(height: 18),
          _title(Icons.holiday_village_rounded, 'گەڕەکەکان (لاوازترین یەکەم)'),
          for (final (hood, p, n, vs) in h.hoods) _hoodRow(hood, p, n, vs),
          const SizedBox(height: 18),
          _title(Icons.repeat_rounded, 'کۆڵانە دووبارە هەڵنەگیراوەکان'),
          if (h.repeat.isEmpty)
            const Padding(
              padding: EdgeInsets.all(14),
              child: Text('هیچ کۆڵانێک دوو جار یان زیاتر هەڵنەگیراوە', style: TextStyle(color: _green)),
            ),
          for (final (way, hood, n) in h.repeat.take(30)) _repeatRow(way, hood, n, daily.length),
        ],
      ],
    );
  }

  Widget _title(IconData i, String t) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Row(children: [
          Icon(i, color: _soft, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(t,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: AppText.lg)),
          ),
        ]),
      );

  Widget _summary(CoverageHistory h, List<(DateTime, double)> daily) {
    final worst = daily.reduce((a, b) => a.$2 <= b.$2 ? a : b);
    final c = _pc(h.percent);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(AppRadius.xl)),
      child: Row(children: [
        Text('${h.percent.round()}٪',
            key: const Key('hist-percent'), style: TextStyle(color: c, fontSize: 34, fontWeight: FontWeight.w900)),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ڕێژەی هەڵگیراو لە ${daily.length} ڕۆژدا',
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text('خراپترین ڕۆژ: ${worst.$1.day}/${worst.$1.month} (${worst.$2.round()}٪)',
                style: const TextStyle(color: _soft, fontSize: AppText.sm)),
          ]),
        ),
      ]),
    );
  }

  Widget _chart(List<(DateTime, double)> daily) => Container(
        height: 170,
        padding: const EdgeInsets.fromLTRB(10, 14, 10, 8),
        decoration: BoxDecoration(color: _panel, borderRadius: BorderRadius.circular(AppRadius.xl)),
        child: Directionality(
          // کات لە چەپەوە بۆ ڕاست، وەک چارتەکانی تری ئەپ
          textDirection: TextDirection.ltr,
          child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
            for (final (d, p) in daily)
              Expanded(
                child: Tooltip(
                  message: '${d.day}/${d.month}: ${p.round()}٪',
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 1.5),
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Flexible(
                        child: FractionallySizedBox(
                          heightFactor: (p / 100).clamp(0.03, 1.0),
                          child: Container(
                            decoration: BoxDecoration(color: _pc(p), borderRadius: BorderRadius.circular(4)),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      SizedBox(
                        height: 14,
                        child: daily.length <= 14 || d.day % 5 == 0
                            ? FittedBox(child: Text('${d.day}', style: const TextStyle(color: _soft, fontSize: AppText.tiny)))
                            : null,
                      ),
                    ]),
                  ),
                ),
              ),
          ]),
        ),
      );

  Widget _hoodRow(String hood, double p, int n, List<int> vs) {
    final c = _pc(p);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(AppRadius.lg)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          if (vs.isNotEmpty)
            Container(
              width: 10,
              height: 10,
              margin: const EdgeInsetsDirectional.only(end: 8),
              decoration: BoxDecoration(color: Color(vehicleZoneColor(vs.first)), shape: BoxShape.circle),
            ),
          Expanded(
            child: Text(hood,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
          ),
          Text('${p.round()}٪', style: TextStyle(color: c, fontWeight: FontWeight.w900)),
        ]),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: LinearProgressIndicator(value: p / 100, minHeight: 6, color: c, backgroundColor: _red.withValues(alpha: .2)),
        ),
        const SizedBox(height: 4),
        Text([_vNames(vs), '$n ڕۆژ'].where((t) => t.isNotEmpty).join(' • '),
            overflow: TextOverflow.ellipsis, style: const TextStyle(color: _soft, fontSize: AppText.xs)),
      ]),
    );
  }

  Widget _repeatRow(int way, String hood, int n, int total) => Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(color: _card, borderRadius: BorderRadius.circular(AppRadius.lg)),
        child: Row(children: [
          const Icon(Icons.signpost_rounded, color: _red, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(widget.streetName(way),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
              Text(hood, style: const TextStyle(color: _soft, fontSize: AppText.sm)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(color: _red.withValues(alpha: .16), borderRadius: BorderRadius.circular(AppRadius.md)),
            child: Text('$n جار لە $total ڕۆژ',
                style: const TextStyle(color: _red, fontWeight: FontWeight.w800, fontSize: AppText.sm)),
          ),
        ]),
      );
}
