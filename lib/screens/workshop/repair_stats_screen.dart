// lib/screens/workshop/repair_stats_screen.dart
//
// 📊 ئامار و چارتی داواکاری چاککردنەوە — بۆ وەرشە و سەرپەرشتیار.
import 'package:flutter/material.dart';

import '../../services/repair_request_service.dart';
import '../../services/repair_stats.dart';
import '../../theme.dart';
import '../attendance_widgets.dart';
import 'repair_requests_screen.dart';

enum _Span { month, quarter, year, all }

String _money(num v) => v.round().toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

String _dur(int? minutes, {bool hours = false}) {
  if (minutes == null) return '—';
  final m = hours ? minutes * 60 : minutes;
  if (m < 60) return '$m خولەک';
  if (m < 60 * 48) return '${(m / 60).round()} کاتژمێر';
  return '${(m / 1440).round()} ڕۆژ';
}

class RepairStatsScreen extends StatefulWidget {
  const RepairStatsScreen({super.key});

  @override
  State<RepairStatsScreen> createState() => _RepairStatsScreenState();
}

class _RepairStatsScreenState extends State<RepairStatsScreen> {
  List<RepairRequest>? _all;
  bool _error = false;
  _Span _span = _Span.quarter;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = false);
    try {
      final r = await RepairRequestService.list();
      if (mounted) setState(() => _all = r);
    } catch (e) {
      debugPrint('⚠️ repair stats: $e');
      if (mounted) setState(() => _error = true);
    }
  }

  DateTime? get _from {
    final n = DateTime.now();
    return switch (_span) {
      _Span.month => DateTime(n.year, n.month),
      _Span.quarter => DateTime(n.year, n.month - 2),
      _Span.year => DateTime(n.year),
      _Span.all => null,
    };
  }

  Widget _kpi(String label, String value, Color c, IconData icon) => Expanded(
    child: Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(color: c.withValues(alpha: .35)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, size: 20, color: c),
        const SizedBox(height: 6),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: c)),
        ),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: AlignmentDirectional.centerStart,
          child: Text(label, maxLines: 1, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
        ),
      ]),
    ),
  );

  Widget _card(String title, IconData icon, Color color, List<Widget> children) => Container(
    margin: const EdgeInsets.only(bottom: 12),
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: AppColors.surface,
      borderRadius: BorderRadius.circular(AppRadius.xl),
      border: Border.all(color: AppColors.line),
    ),
    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(title, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.lg, color: color)),
        ),
      ]),
      const SizedBox(height: 10),
      ...children,
    ]),
  );

  Widget _bar(String label, num value, num max, Color c, {String? trailing, VoidCallback? onTap, Key? key}) => InkWell(
    key: key,
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: 96, child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(
          child: LayoutBuilder(
            builder: (_, cs) => Stack(children: [
              Container(height: 14, decoration: BoxDecoration(color: AppColors.line, borderRadius: BorderRadius.circular(7))),
              Container(
                height: 14,
                width: max <= 0 ? 0 : cs.maxWidth * (value / max).clamp(0, 1),
                decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(7)),
              ),
            ]),
          ),
        ),
        SizedBox(
          width: 84,
          child: Text(trailing ?? '$value', textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
      ]),
    ),
  );

  void _vehicle(VehicleTally v) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => RepairRequestsScreen(vehicle: v.vehicleId)));

  @override
  Widget build(BuildContext context) {
    final all = _all;
    final st = all == null ? null : RepairStats.compute(all, from: _from);
    const amber = Color(0xFFB7791F);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('ئامار و چارتی داواکاری', style: TextStyle(fontWeight: FontWeight.w900)),
          actions: [IconButton(onPressed: _load, icon: const Icon(Icons.refresh_rounded))],
        ),
        body: _error
            ? attErrorView('ئامار نەهێنرا', _load)
            : st == null
            ? const Center(child: CircularProgressIndicator())
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: RefreshIndicator(
                    onRefresh: _load,
                    child: ListView(padding: const EdgeInsets.fromLTRB(14, 12, 14, 30), children: [
                      Wrap(spacing: 8, children: [
                        for (final e in {
                          _Span.month: 'ئەم مانگە',
                          _Span.quarter: '3 مانگ',
                          _Span.year: 'ئەمساڵ',
                          _Span.all: 'هەموو',
                        }.entries)
                          ChoiceChip(
                            key: Key('rs-span-${e.key.name}'),
                            selected: _span == e.key,
                            label: Text(e.value, style: const TextStyle(fontWeight: FontWeight.w800)),
                            onSelected: (_) => setState(() => _span = e.key),
                          ),
                      ]),
                      const SizedBox(height: 12),
                      if (st.total == 0)
                        attEmptyView(Icons.insights_rounded, 'لەم ماوەیەدا هیچ داواکارییەک نییە')
                      else ...[
                        Row(children: [
                          _kpi('کۆی داواکاری', '${st.total}', AppColors.brand, Icons.inbox_rounded),
                          const SizedBox(width: 8),
                          _kpi('چاوەڕێ', '${st.pending}', amber, Icons.hourglass_top_rounded),
                          const SizedBox(width: 8),
                          _kpi('چاککراو', '${st.done}', AppColors.present, Icons.check_circle_rounded),
                        ]),
                        const SizedBox(height: 8),
                        Row(children: [
                          _kpi('ڕەتکراو', '${st.rejected}', attRed, Icons.block_rounded),
                          const SizedBox(width: 8),
                          _kpi('لە چاککردنەوەدا', '${st.accepted}', const Color(0xFF6A5ACD), Icons.build_rounded),
                          const SizedBox(width: 8),
                          _kpi('کۆی تێچوو', '${_money(st.cost)} د.', AppColors.ink, Icons.payments_rounded),
                        ]),
                        const SizedBox(height: 12),
                        _card('خێرایی وەرشە', Icons.speed_rounded, AppColors.brand, [
                          Row(children: [
                            Expanded(child: _Stat('تێکڕای بینین', _dur(st.avgSeenMinutes))),
                            Expanded(child: _Stat('تێکڕای چاککردنەوە', _dur(st.avgFixHours, hours: true))),
                          ]),
                        ]),
                        _card('زۆرترین کێشە بەپێی ئۆتۆمبێل', Icons.local_shipping_rounded, amber, [
                          for (final v in st.byVehicle.take(8))
                            _bar(v.name, v.count, st.byVehicle.first.count, amber,
                                trailing: '${v.count} کێشە', onTap: () => _vehicle(v), key: Key('rs-veh-${v.vehicleId}')),
                        ]),
                        if (st.byVehicleCost.isNotEmpty)
                          _card('نرخی چاککردنەوە بەپێی ئۆتۆمبێل', Icons.payments_rounded, AppColors.present, [
                            for (final v in st.byVehicleCost.take(8))
                              _bar(v.name, v.cost, st.byVehicleCost.first.cost, AppColors.present,
                                  trailing: '${_money(v.cost)} د.', onTap: () => _vehicle(v)),
                          ]),
                        _card('جۆری کێشە', Icons.category_rounded, const Color(0xFF6A5ACD), [
                          for (final e in (st.byTag.entries.toList()..sort((a, b) => b.value.compareTo(a.value))))
                            _bar(e.key, e.value, st.byTag.values.reduce((a, b) => a > b ? a : b), const Color(0xFF6A5ACD),
                                key: Key('rs-tag-${e.key}')),
                        ]),
                        _card('ژمارەی داواکاری بە مانگ', Icons.calendar_month_rounded, AppColors.brand, [
                          for (final e in (st.byMonth.entries.toList()..sort((a, b) => b.key.compareTo(a.key))).take(12))
                            _bar(e.key, e.value, st.byMonth.values.reduce((a, b) => a > b ? a : b), AppColors.brand),
                        ]),
                        if (st.repeats.isNotEmpty)
                          _card('کێشەی دووبارە', Icons.repeat_rounded, attRed, [
                            for (final r in st.repeats.take(8))
                              Padding(
                                padding: const EdgeInsets.symmetric(vertical: 4),
                                child: Row(children: [
                                  Expanded(child: Text('${r.vehicle} — ${r.tag}', style: const TextStyle(fontWeight: FontWeight.w700))),
                                  Text('${r.count} جار', style: TextStyle(color: attRed, fontWeight: FontWeight.w900)),
                                ]),
                              ),
                          ]),
                        if (st.rejectReasons.isNotEmpty)
                          _card('هۆی ڕەتکردنەوە', Icons.block_rounded, attRed, [
                            for (final e in st.rejectReasons.entries)
                              _bar(e.key, e.value, st.rejectReasons.values.reduce((a, b) => a > b ? a : b), attRed),
                          ]),
                      ],
                    ]),
                  ),
                ),
              ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat(this.label, this.value);

  final String label, value;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    Text(value, style: TextStyle(fontWeight: FontWeight.w900, fontSize: AppText.xl, color: AppColors.brand)),
    Text(label, style: TextStyle(fontSize: AppText.sm, color: AppColors.muted)),
  ]);
}
